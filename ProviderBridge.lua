local _, NS = ...
local function compatible(descriptor)
    if not NS.Plain(descriptor) or descriptor.apiMajor ~= 1
        or not NS.Integer(descriptor.apiMinor, 0, 65535) then return end
    local api = descriptor.api
    if not NS.Plain(api) or api.apiMajor ~= 1 or api.apiMinor ~= descriptor.apiMinor then return end
    for name in ("GetAPIVersion GetCapabilities RegisterTargetSource UnregisterTargetSource InvalidateSource " ..
        "GetTargetSnapshot Subscribe GetIntegrationStatus RegisterUIContribution RegisterActionContribution"):gmatch("%S+") do
        if type(api[name]) ~= "function" then return end
    end
    local major, minor = api.GetAPIVersion()
    local caps = api.GetCapabilities()
    if major ~= 1 or minor ~= descriptor.apiMinor or not NS.Plain(caps) or caps.targetSource ~= true
        or not NS.Plain(descriptor.capabilities) or descriptor.capabilities.targetSource ~= true then return end
    local preferences = descriptor.preferences
    if NS.Plain(preferences) and preferences.schema == 1 and type(preferences.Read) == "function"
        and type(preferences.Write) == "function" then
        NS.projection = preferences
        preferences.Changed = NS.PreferenceChanged
    end
    if type(descriptor.registerSource) == "function" then NS.registerSource = descriptor.registerSource end
    local resources = descriptor.resources
    if NS.Plain(resources) and type(resources.Open)=="function" and type(resources.Close)=="function" then
        NS.resources = resources
    end
    local queries = descriptor.guideQueries
    if NS.Plain(queries) and type(queries.GetQuestTargets) == "function"
        and type(queries.ResolveQuestNPC) == "function" then NS.guideQueries = queries end
    local picker = descriptor.picker
    if NS.Plain(picker) and type(picker.Open)=="function" then NS.picker = picker end
    local overlays = descriptor.overlays
    if NS.Plain(overlays) and type(overlays.Open)=="function" and type(overlays.Update)=="function"
        and type(overlays.Close)=="function" then NS.overlay = overlays end
    -- Only the first compatible Core receives these local readers.
    if type(descriptor.acceptReaders) == "function" then
        descriptor.acceptReaders({GetPluginStatus=NS.GetPluginStatus,
            GetIntegrationInventory=NS.GetIntegrationInventory})
    end
    return api
end

function NS.api.RegisterEngine(descriptor)
    if NS.engine then return nil, "DUPLICATE_ENGINE" end
    if NS.state ~= "WAITING_CORE" then return nil, "INCOMPATIBLE" end
    NS.state = "INCOMPATIBLE"
    local ok, api = pcall(compatible, descriptor)
    if not ok or not api then
        -- A waiting canvas may be open before Core loads, even without plugins.
        NS.RequestRender()
        return nil, NS.state
    end
    NS.engine, NS.state = api, "READY"
    -- Core publishes NextAPI only after this call returns.
    if NS.loggedIn then C_Timer.After(0, NS.Start) end
    return true
end

function NS.Current(p,epoch)
    return p.active and not p.removed and p.epoch == epoch and NS.loggedIn and NS.Enabled(p)
end

function NS.Context(p,epoch)
    local function live() return NS.Current(p,epoch) end
    local ctx = {host=p.host, version=p.hostVersion, id=p.id, generation=epoch,
        GetSettings=function()
            if live() then return NS.api.GetPluginSettings(p.handle) end
        end,
        Invalidate=function(reason,revision)
            if live() then return NS.api.Invalidate(p.handle,reason,revision) end
            return nil,"STALE_GENERATION"
        end,
        SyncRows=function()
            if live() and p.rows then return NS.SyncRows(p) end
            return nil,"STALE_GENERATION"
        end}
    if p.scope == "tracker" and NS.overlay and type(NS.overlay.HasTarget)=="function" then
        ctx.HasTarget=function(id,turnIn)
            if not live() or not NS.Integer(id,1,2147483647) or not NS.Readable(turnIn)
                or (turnIn~=nil and type(turnIn)~="boolean") then return false end
            return NS.overlay.HasTarget(id,turnIn==true) == true
        end
    end
    if p.scope == "guide" and NS.guideQueries then
        local function guard(query)
            return function(...)
                if not live() or InCombatLockdown() or not p.remaining then return end
                if p.remaining == 0 then error("Quest query limit") end
                p.remaining = p.remaining - 1
                return query(...)
            end
        end
        ctx.GetQuestTargets = guard(NS.guideQueries.GetQuestTargets)
        ctx.ResolveQuestNPC = guard(NS.guideQueries.ResolveQuestNPC)
    end
    return ctx
end

-- Only the engine can grant access to data associated with a source handle.
-- No host frames or SavedVariables cross this boundary.
local function attachResources(p,ctx,epoch)
    local function live()
        return NS.Current(p,epoch) and not InCombatLockdown()
    end
    local function call(fn)
        if fn then
            return function(...)
                if live() then return fn(ctx,...) end
            end
        end
    end
    local hooks = {GetHover=call(p.hover), HoverEvent=call(p.hoverEvent), SyncImport=call(p.syncImport)}
    local service = NS.resources.Open(p.logical,p.id,p.source,hooks)
    if not service then return end
    p.resources = true
    ctx.IsCurrent = function() return NS.Current(p,epoch) end
    local function guard(fn)
        return function(...)
            if live() then return fn(...) end
        end
    end
    local keys = p.scope == "farm" and {"Import","ImportLabel"} or
        {"ZoneMode","GetMarks","SaveMarks","ProviderRevision","NpcMapPoints","Hover"}
    for _, key in ipairs(keys) do
        if type(service[key]) == "function" then ctx[key] = guard(service[key]) end
    end
end

-- Only Core receives the route callback. The plugin cannot initiate a picker
-- click, write a secure attribute or keep a service alive after disable/retry.
local function attachPicker(p,ctx,epoch)
    ctx.IsCurrent = function() return NS.Current(p,epoch) end
    local function live() return NS.Current(p,epoch) and not InCombatLockdown() end
    local hooks = {}
    if p.scope == "launcher" then
        hooks.GetLaunchers = function()
            if live() then return p.launchers(ctx) end
        end
        ctx.SyncLaunchers = function(reason)
            if live() and p.picker then return p.picker.Refresh(NS.Readable(reason) and reason=="move") end
        end
    else
        hooks.Available = function()
            if live() then return p.available({host=p.host, version=p.hostVersion, id=p.id}) end
        end
        hooks.Navigate = function(request)
            if live() then return p.navigate(ctx,request) end
        end
    end
    local ok,service = pcall(NS.picker.Open,p.logical,p.id,hooks)
    if not ok or not NS.Plain(service) or type(service.Refresh)~="function"
        or type(service.Close)~="function" then return nil,"PICKER_UNAVAILABLE" end
    p.picker = service
    return true
end

function NS.Attach(p,context,epoch)
    if p.scope == "navigation" or p.scope == "launcher" then return attachPicker(p,context,epoch) end
    if p.scope == "tracker" then return NS.AttachRows(p,epoch) end
    local register = NS.registerSource or NS.engine.RegisterTargetSource
    local source, reason = register(p.id,{
        scope=p.scope, logicalSourceId=p.logical, apiMajor=1, minApiMinor=0,
        capabilities={"targetSource"},
        IsAvailable=function()
            if not NS.Current(p,epoch) or InCombatLockdown() then return false end
            return p.available(context)
        end,
        GetSnapshot=function(request)
            if not NS.Current(p,epoch) or InCombatLockdown() then return {status="unavailable", revision=0} end
            if not context.GetQuestTargets then return p.read(context,request) end
            -- Never leave the query window open after an adapter exception.
            p.remaining = 192
            local ok, snapshot = pcall(p.read,context,request)
            p.remaining = nil
            if not ok then error("Guide snapshot failed") end
            return snapshot
        end,
    })
    if not source then return nil,reason end
    p.source = source
    if NS.resources and (p.scope == "rare" or p.scope == "farm") then
        attachResources(p,context,epoch)
    end
    NS.engine.RegisterUIContribution(source,{id="title",slot="status",label=p.title})
    return true
end

function NS.api.Invalidate(handle,reason,revision)
    local p = NS.Owner(handle)
    if p and not p.active and not p.busy and (p.state=="WAITING_UPSTREAM" or p.state=="MISSING_HOST") then
        NS.Reconcile(p)
        return p.active or nil,p.reason
    end
    if not p or not p.active then return nil,"INACTIVE" end
    if p.picker then return nil,"NOT_A_SOURCE" end
    if p.scope == "tracker" then return NS.SyncRows(p) end
    return NS.engine.InvalidateSource(p.source,reason,revision)
end

function NS.Observe()
    if NS.stopObserving then return end
    NS.stopObserving = NS.engine.Subscribe("SOURCE_CHANGED",function(info)
        local p = NS.byId[info.sourceId]
        if not p or not p.active or not p.source then return end
        p.revision = info.revision
        if info.status == "error" or info.status == "quarantined" then
            p.failures = p.failures+1
            if info.status == "quarantined" then
                NS.Stop(p)
                NS.Status(p,"QUARANTINED",info.error)
            else
                NS.Status(p,"ERROR",info.error)
            end
        else
            p.failures = 0
            local states = {ready="ACTIVE", unsupported="UNSUPPORTED", degraded="DEGRADED"}
            NS.Status(p,states[info.status] or "WAITING_UPSTREAM",info.status)
        end
    end)
end
