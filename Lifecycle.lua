local _, NS = ...

function NS.Status(p,state,reason,deferView)
    if p.state == state and p.reason == reason then return end
    p.state, p.reason = state,reason
    NS.Emit("PLUGIN_STATUS",p)
    NS.RequestRender(deferView)
end

local function cleanup(p)
    if p.overlay then NS.ReleaseRows(p) end
    if not p.started then return true end
    p.started = nil
    if p.disable then return pcall(p.disable) end
    return true
end

function NS.Stop(p)
    if p.active then p.epoch = p.epoch+1 end
    p.active = false
    if p.picker then
        pcall(p.picker.Close)
        p.picker = nil
    end
    if p.resources then
        NS.resources.Close(p.source)
        p.resources = nil
    end
    if p.source then
        NS.engine.UnregisterTargetSource(p.source)
        p.source = nil
    end
    if InCombatLockdown() then return end
    return cleanup(p)
end

function NS.LoadedHost(p)
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if type(check)~="function" then return end
    for _, name in ipairs(p.hosts) do
        local ok,loading,loaded = pcall(check,name)
        if ok and NS.Readable(loaded) and NS.Readable(loading) then
            -- Modern clients return loadedOrLoading, loaded. A legacy
            -- single-result API can only report the first value.
            if loaded == true or (loaded == nil and loading == true) then return name end
        end
    end
end

local function prepare(p)
    if not NS.Capabilities()[p.capability] then return "UNSUPPORTED","CAPABILITY" end
    if next(p.interfaces) then
        local interface = NS.ClientInterface()
        if not interface or not p.interfaces[interface] then return "UNSUPPORTED","INTERFACE" end
    end
    p.host = NS.LoadedHost(p)
    if not p.host then return "MISSING_HOST" end
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    p.hostVersion = nil
    if get then
        local ok,v = pcall(get,p.host,"Version")
        if ok and NS.Text(v,40) then p.hostVersion = v end
    end
    if p.minimum and not NS.Meets(p.hostVersion,p.minimum) then return "UNSUPPORTED","HOST_VERSION" end
    local ok,available = pcall(p.available,{host=p.host,version=p.hostVersion,id=p.id})
    if not ok or not NS.Readable(available) or type(available) ~= "boolean" then return "ERROR","HOST_FAILED" end
    if not available then return "WAITING_UPSTREAM" end
end

local generation = 0
local function start(p)
    local state,reason = prepare(p)
    if state then return state,reason end
    generation = generation+1
    p.epoch = generation
    local context = NS.Context(p,p.epoch)
    local attached,problem = NS.Attach(p,context,p.epoch)
    if not attached then return "ERROR",problem end
    p.active, p.started = true,true
    if p.enable then
        local ok,enabled = pcall(p.enable,context)
        if not ok or enabled == false then
            NS.Stop(p)
            return "ERROR","ENABLE_FAILED"
        end
    end
    if p.picker and not pcall(p.picker.Refresh) then
        NS.Stop(p)
        return "ERROR","PICKER_FAILED"
    end
    if p.scope == "tracker" and not NS.SyncRows(p) then
        NS.Stop(p)
        return "ERROR","LAYOUT_FAILED"
    end
    return "ACTIVE"
end

local function transition(p,restart)
    if p.removed or not NS.Enabled(p) then
        local cleaned = NS.Stop(p)
        if InCombatLockdown() then return "PENDING_COMBAT" end
        if p.removed then NS.Remove(p); return "REMOVED" end
        if not cleaned then return "ERROR","CLEANUP_FAILED" end
        return "USER_DISABLED"
    end
    if NS.state ~= "READY" then return NS.state end
    if not NS.loggedIn or not NS.started then return "WAITING_LOGIN" end
    if NS.settingsError then return "UNSUPPORTED","SETTINGS_VERSION" end
    if InCombatLockdown() then
        if restart then NS.Stop(p) end
        return "PENDING_COMBAT"
    end
    if p.active and not restart then
        if p.scope == "tracker" then
            local ok,reason = NS.SyncRows(p)
            if ok then return "ACTIVE" end
            -- A post-combat host layout may finish one frame after us.
            NS.RecheckRows(p)
            return "ERROR",reason
        end
        return p.state,p.reason
    end
    if not NS.Stop(p) then return "ERROR","CLEANUP_FAILED" end
    return start(p)
end

function NS.Reconcile(p,restart,deferView)
    if p.busy then return end
    p.busy = true
    local state,reason = transition(p,restart)
    if state == "ERROR" then
        p.failures = p.failures+1
        if p.failures >= 3 then
            if p.active then NS.Stop(p) end
            state = "QUARANTINED"
        end
    elseif state == "ACTIVE" then p.failures = 0 end
    NS.Status(p,state,reason,deferView)
    p.busy = nil
end

function NS.api.RetryPlugin(handle)
    local p = NS.Owner(handle)
    if not p or p.busy or not NS.Enabled(p) then return nil,"INACTIVE" end
    NS.Reconcile(p,true)
    return true
end

function NS.Start()
    if not NS.loggedIn or InCombatLockdown() then return end
    local initial = not NS.started
    if NS.state == "READY" and not NS.started and _G.NextAPI == NS.engine then
        NS.started = true
        NS.Observe()
        NS.Emit("ENGINE_READY")
    end
    -- Keep ranking ties in registration order. Reconciliation may remove
    -- an entry that was retired in combat, so walk a stable list.
    local pending = {}
    for _,p in ipairs(NS.plugins) do
        if p.state ~= "QUARANTINED" and (p.state ~= "ERROR" or (p.active and p.scope == "tracker")) then
            pending[#pending+1] = p
        end
    end
    for _,p in ipairs(pending) do
        if NS.byId[p.id] == p then NS.Reconcile(p,false,true) end
    end
    NS.SuggestPlugins(nil, initial)
    -- A late Core handshake can change the heading even with zero plugins.
    -- Flush once after all transitions, retaining the installation snapshot.
    if not NS.page then NS.RegisterManager()
    elseif initial and NS.started then NS.RequestRender()
    else NS.FlushManager() end
end

function NS.OnEvent(_,event,name)
    if event == "ADDON_LOADED" then
        if name == "NextConnect" then
            NS.LoadPreferences()
        elseif NS.started then
            NS.SuggestPlugins(name)
            NS.CatalogChanged(name)
            for _,p in ipairs(NS.plugins) do
                if not p.active and (p.state=="MISSING_HOST" or p.state=="WAITING_UPSTREAM") then
                    for _,v in ipairs(p.hosts) do
                        if v==name then NS.Reconcile(p,false,true); break end
                    end
                end
            end
            NS.FlushManager()
        end
    elseif event == "PLAYER_LOGIN" then
        NS.loggedIn = true
        NS.Start()
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Some hosts publish their public modules after PLAYER_LOGIN.
        -- Never rescan active, disabled or quarantined adapters here.
        if not NS.started or InCombatLockdown() then return end
        for _,p in ipairs(NS.plugins) do
            if p.state == "WAITING_UPSTREAM" then NS.api.Invalidate(p.handle,"host_ready") end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        for _,p in ipairs(NS.plugins) do
            if p.active and p.scope == "tracker" then
                p.resume = p.combatEnd
                if p.combatStart and not pcall(p.combatStart) then p.combatError = true end
            end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        NS.Start()
    elseif event == "PLAYER_LOGOUT" then
        NS.loggedIn = false
    end
end
