local _, NS = ...

local function database(t)
    if not NS.Plain(t) then t = {} end
    -- Preserve newer settings on a downgrade.
    if t.schema ~= nil and t.schema ~= 1 then return end
    t.schema = 1
    if not NS.Plain(t.plugins) then t.plugins = {} end
    return t
end

function NS.LoadPreferences()
    local account, character = database(NextConnectDB), database(NextConnectCharacterDB)
    if not account or not character then NS.settingsError = true; return end
    NextConnectDB, NextConnectCharacterDB = account, character
    NS.accounts, NS.characters = account.plugins, character.plugins
end

local function valid(spec, value)
    if not NS.Readable(value) then return false end
    if spec.kind == "boolean" then return type(value) == "boolean" end
    if spec.kind == "integer" then return NS.Integer(value, spec.min, spec.max) end
    if spec.kind == "string" then return NS.Text(value, 120) end
    return false
end

function NS.Schema(settings)
    if settings == nil then return {} end
    if not NS.Plain(settings) then return end
    local result, count = {}, 0
    for key, spec in next, settings do
        count = count + 1
        if count > 32 or not NS.Text(key, 48) or not key:match("^[%a][%w_]*$")
            or not NS.Plain(spec) or (spec.scope ~= "account" and spec.scope ~= "character") then return end
        if spec.kind == "integer" and (not NS.Integer(spec.min,-1000000,1000000)
            or not NS.Integer(spec.max,spec.min,1000000)) then return end
        if not valid(spec, spec.default) then return end
        result[key] = {scope=spec.scope, kind=spec.kind, default=spec.default, min=spec.min, max=spec.max}
    end
    return result
end

local function slot(p, scope, create)
    local db = scope == "account" and NS.accounts or NS.characters
    local record = db[p.id]
    if not NS.Plain(record) then
        if not create then return end
        record = {}
        db[p.id] = record
    end
    if create and not NS.Plain(record.values) then record.values = {} end
    return record
end

-- Core may project existing options whose scope still follows the player's
-- account-sharing decision. A nil read leaves the ordinary plugin store in charge.
local function projected(p,key)
    if NS.projection then return NS.projection.Read(p.id,p.logical,key) end
end

function NS.Enabled(p)
    local enabled = projected(p,"$enabled")
    if type(enabled) == "boolean" then return enabled end
    local account = NS.accounts and slot(p,"account")
    return not account or account.enabled ~= false
end

function NS.api.GetPluginSettings(handle)
    local p = NS.Owner(handle)
    if not p or not NS.accounts then return nil, "NOT_READY" end
    local result = {}
    for key, spec in pairs(p.settings) do
        local record = slot(p,spec.scope)
        local value = projected(p,key)
        if value == nil and record and NS.Plain(record.values) then value = record.values[key] end
        if valid(spec,value) then result[key] = value else result[key] = spec.default end
    end
    return result
end

function NS.PreferenceChanged(id,key)
    local p = NS.byId[id]
    if not p or not NS.started or p.removed then return end
    if key == "$enabled" then
        NS.Reconcile(p)
        return
    end
    NS.notifying = true
    NS.Emit("SETTINGS_CHANGED",p,key)
    NS.notifying = nil
    if p.active then NS.api.Invalidate(p.handle,"setting") end
end

function NS.api.UpdatePluginSetting(handle,key,value)
    local p = NS.Owner(handle)
    if not p or not NS.accounts or p.busy or NS.notifying then return nil, "NOT_READY" end
    local spec = NS.Readable(key) and p.settings[key]
    if not spec or not valid(spec,value) then return nil, "INVALID_SETTING" end
    if NS.api.GetPluginSettings(handle)[key] == value then return true end
    if projected(p,key) ~= nil then return NS.projection.Write(p.id,p.logical,key,value) end
    slot(p,spec.scope,true).values[key] = value
    NS.PreferenceChanged(p.id,key)
    return true
end

function NS.api.SetPluginEnabled(handle,enabled)
    local p = NS.Owner(handle)
    if not p or not NS.accounts or p.busy or not NS.Readable(enabled)
        or type(enabled) ~= "boolean" then return nil, "INVALID_REQUEST" end
    if NS.Enabled(p) == enabled then return true end
    if projected(p,"$enabled") ~= nil then return NS.projection.Write(p.id,p.logical,"$enabled",enabled) end
    slot(p,"account",true).enabled = enabled
    NS.Reconcile(p)
    return true
end
