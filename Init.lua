local _, NS = ...
NS.api = {apiMajor=1, apiMinor=0}
NS.state = "WAITING_CORE"
NS.plugins, NS.owners, NS.byId, NS.bySource = {}, {}, {}, {}

function NS.Readable(v)
    return not (issecretvalue and issecretvalue(v))
end

function NS.Plain(v)
    return NS.Readable(v) and type(v) == "table" and getmetatable(v) == nil
end

function NS.Text(v, limit)
    return NS.Readable(v) and type(v) == "string" and #v > 0 and #v <= limit and not v:find("[%c|]")
end

function NS.Integer(v, min, max)
    return NS.Readable(v) and type(v) == "number" and v >= min and v <= max and v % 1 == 0
end

-- Read once per operation. A missing, restricted or malformed result must
-- never turn an incompatible host into a recommendation.
function NS.ClientInterface()
    if type(GetBuildInfo) ~= "function" then return end
    local ok, _, _, _, value = pcall(GetBuildInfo)
    if ok and NS.Integer(value, 1, 999999) then return value end
end

function NS.Owner(handle)
    if NS.Readable(handle) and type(handle) == "table" then return NS.owners[handle] end
end

function NS.Capabilities()
    local caps = {engineRegistration=true}
    if NS.state == "READY" then
        caps.targetSource = true
        caps.trackerOverlay = NS.overlay ~= nil
        if NS.picker then caps.launcherBridge, caps.navigation = true,true end
        caps.settingsContribution = true
        caps.diagnostics = true
    end
    return caps
end

function NS.List(t, limit)
    if not NS.Plain(t) then return end
    local count, last = 0, 0
    for i, v in next, t do
        if not NS.Integer(i, 1, limit) or not NS.Readable(v) then return end
        count = count + 1
        last = math.max(i, last)
    end
    if count == last then return count end
end

function NS.Version(s)
    if not NS.Text(s, 32) then return end
    local a, b, c = s:match("^(%d+)%.(%d+)%.(%d+)$")
    if a and #a <= 6 and #b <= 6 and #c <= 6 then return {tonumber(a), tonumber(b), tonumber(c)} end
end

function NS.Meets(version, minimum)
    local current = NS.Version(version)
    if not current then return false end
    for i=1,3 do
        if current[i] ~= minimum[i] then return current[i] > minimum[i] end
    end
    return true
end

local listeners = {}
local events = {PLUGIN_STATUS=true, SETTINGS_CHANGED=true, ENGINE_READY=true}
function NS.api.Subscribe(event, fn, handle)
    if not NS.Readable(event) or not events[event] or not NS.Readable(fn) or type(fn) ~= "function"
        or not NS.Readable(handle) or (handle ~= nil and not NS.Owner(handle)) then return nil, "INVALID_SUBSCRIPTION" end
    for i = #listeners, 1, -1 do
        if not listeners[i].fn then table.remove(listeners,i) end
    end
    if #listeners >= 128 then return nil, "LIMIT" end
    local entry = {event=event, fn=fn, handle=handle}
    listeners[#listeners+1] = entry
    return function() entry.fn = nil end
end

function NS.Detach(handle)
    for _, entry in ipairs(listeners) do
        if entry.handle == handle then entry.fn = nil end
    end
end

function NS.Emit(event, p, key)
    local batch = {}
    for _, entry in ipairs(listeners) do
        if entry.fn and entry.event == event then batch[#batch+1] = entry end
    end
    for _, entry in ipairs(batch) do
        if entry.fn then
            local ok = pcall(entry.fn, {id=p and p.id, state=p and p.state or NS.state, key=key})
            if not ok then entry.fn = nil end
        end
    end
end
