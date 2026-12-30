local _, NS = ...
local api = NS.api
local scopes = {quest=true, guide=true, personal=true, rare=true, farm=true, tracker=true, launcher=true, navigation=true}
local services = {tracker="trackerOverlay", launcher="launcherBridge", navigation="navigation"}
local function describe(m,a)
    if not NS.Plain(m) or not NS.Plain(a) or not NS.Text(m.id,96)
        or not m.id:match("^[a-z][a-z0-9._%-]*%.[a-z0-9_%-]+$") or not NS.Version(m.version)
        or not NS.Text(m.logicalSourceId,96) or (m.title ~= nil and not NS.Text(m.title,80))
        or type(a.IsAvailable) ~= "function" then return nil,"INVALID_DESCRIPTOR" end
    if m.apiMajor ~= 1 or m.minApiMinor ~= 0 then return nil,"INCOMPATIBLE" end
    local scope = m.logicalSourceId:match("^([a-z]+):[a-z][a-z0-9._%-]*$")
    if not scopes[scope] then return nil,"INVALID_SOURCE" end
    local capability = services[scope] or "targetSource"
    if NS.List(m.capabilities,1) ~= 1 or m.capabilities[1] ~= capability then return nil,"UNSUPPORTED_CAPABILITY" end
    if capability == "navigation" and type(a.Navigate) ~= "function" then return nil,"INVALID_ADAPTER" end
    if capability == "launcherBridge" and type(a.GetLaunchers) ~= "function" then return nil,"INVALID_ADAPTER" end
    if capability == "targetSource" and type(a.GetSnapshot) ~= "function" then return nil,"INVALID_ADAPTER" end
    if capability == "trackerOverlay" and (type(a.IsCurrent) ~= "function"
        or type(a.GetRows) ~= "function") then return nil,"INVALID_ADAPTER" end
    if (a.OnEnable ~= nil and type(a.OnEnable) ~= "function")
        or (a.OnDisable ~= nil and type(a.OnDisable) ~= "function") then return nil,"INVALID_ADAPTER" end
    if scope == "tracker" then
        for _, name in ipairs({"OnTargetsChanged","OnCombatStart","OnCombatEnd"}) do
            if a[name] ~= nil and type(a[name]) ~= "function" then return nil,"INVALID_ADAPTER" end
        end
    end
    if scope == "rare" or scope == "farm" then
        for _, name in ipairs({"GetHover","HoverEvent","SyncImport"}) do
            if a[name] ~= nil and type(a[name]) ~= "function" then return nil,"INVALID_ADAPTER" end
        end
    end
    local hosts, interfaces = {}, {}
    if (NS.List(m.upstream,8) or 0) == 0 then return nil,"INVALID_HOST" end
    for i, name in ipairs(m.upstream) do
        if not NS.Text(name,80) or not name:match("^[%w_%-]+$") then return nil,"INVALID_HOST" end
        hosts[i] = name
    end
    if m.interfaces ~= nil then
        if (NS.List(m.interfaces,24) or 0) == 0 then return nil,"INVALID_INTERFACE" end
        for _,id in ipairs(m.interfaces) do
            if not NS.Integer(id,1,999999) then return nil,"INVALID_INTERFACE" end
            interfaces[id] = true
        end
    end
    local minimum = NS.Version(m.minHostVersion)
    if m.minHostVersion ~= nil and not minimum then return nil,"INVALID_VERSION" end
    local schema = NS.Schema(m.settings)
    if not schema then return nil,"INVALID_SETTINGS" end
    return {id=m.id, logical=m.logicalSourceId, title=m.title or m.id, version=m.version,
        capability=capability, scope=scope, hosts=hosts, interfaces=interfaces, minimum=minimum,
        navigate=a.Navigate, launchers=a.GetLaunchers,
        settings=schema, available=a.IsAvailable, read=a.GetSnapshot, enable=a.OnEnable,
        disable=a.OnDisable, hover=a.GetHover, hoverEvent=a.HoverEvent, syncImport=a.SyncImport, targetsChanged=a.OnTargetsChanged,
        combatStart=a.OnCombatStart, combatEnd=a.OnCombatEnd, rows=a.GetRows, current=a.IsCurrent, epoch=0, failures=0}
end

function api.RegisterPlugin(metadata, adapter)
    local ok,p,why = pcall(describe,metadata,adapter)
    if not ok then return nil,"INVALID_DESCRIPTOR" end
    if not p then return nil,why end
    if #NS.plugins >= 32 then return nil,"LIMIT" end
    if NS.byId[p.id] then return nil,"DUPLICATE_ID" end
    if NS.bySource[p.logical] then return nil,"DUPLICATE_SOURCE" end
    p.handle = {}
    NS.byId[p.id], NS.bySource[p.logical], NS.owners[p.handle] = p,p,p
    NS.plugins[#NS.plugins+1] = p
    NS.Reconcile(p)
    return p.handle
end

function NS.Remove(p)
    NS.byId[p.id], NS.bySource[p.logical] = nil,nil
    for i, candidate in ipairs(NS.plugins) do
        if candidate == p then table.remove(NS.plugins,i); break end
    end
end

function api.UnregisterPlugin(handle)
    local p = NS.Owner(handle)
    if not p or p.busy then return nil,"INVALID_HANDLE" end
    NS.owners[handle], p.removed = nil, true
    NS.Detach(handle)
    NS.Reconcile(p)
    return true
end

function NS.GetPluginStatus(id)
    local p = NS.Readable(id) and NS.byId[id]
    if not p then return end
    return {id=p.id, logicalSourceId=p.logical, title=p.title, version=p.version,
        state=p.state, reason=p.reason, host=p.host or p.hosts[1], hostVersion=p.hostVersion,
        enabled=NS.Enabled(p), generation=p.epoch, revision=p.revision, failures=p.failures}
end

-- Keep status checks used by tracker plugins. Versions and host names
-- are needed only by the explicit diagnostic UI in the paired Core.
function api.GetPluginStatus(id)
    local p = NS.Readable(id) and NS.byId[id]
    if not p then return end
    return {id=p.id, state=p.state, reason=p.reason, enabled=NS.Enabled(p),
        generation=p.epoch, revision=p.revision, failures=p.failures}
end

function api.GetPluginSnapshot()
    local list = {}
    for _, plugin in ipairs(NS.plugins) do
        list[#list+1] = {id=plugin.id, state=plugin.state}
    end
    return list
end
