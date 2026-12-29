local frame = {}
function frame:RegisterEvent(event) self.events[event]=true end
function frame:SetScript(name,script) self[name]=script end
function frame:CreateFontString() return CreateFrame() end
function frame:SetText(text) self.text=text end
function frame:SetSize(w,h) self.width=w; self.height=h end
function frame:GetWidth() return self.width or 665 end
function frame:GetHeight() return self.height or 568 end
function frame:SetWordWrap(value) self.wrap=value end
function frame:EnableMouseWheel(v) self.wheel=v end
function frame:EnableMouse(v) self.mouse=v end
function frame:SetTextColor(...) self.color={...} end
function frame:SetColorTexture(...) self.color={...} end
function frame:CreateTexture() return CreateFrame() end
function frame:SetAllPoints() end
function frame:SetPoint() end
function frame:SetJustifyH() end
function frame:SetShown(value) self.shown=value end
function frame:SetEnabled(value) self.enabled=value end
function frame:Hide() self.shown=false end
function frame:Show() self.shown=true end
frames, timers, loaded, messages={}, {}, {}, {}
function frame:SetChecked(value) self.checked=value end
function frame:SetNormalAtlas(name) self.normalAtlas=name end
function frame:SetHighlightAtlas(name) self.highlightAtlas=name end
function CreateFrame(kind,_,parent,template)
    local f=setmetatable({events={},kind=kind,template=template}, {__index=frame})
    frames[#frames+1]=f
    return f
end
function event(e,arg)
    if e=="ADDON_LOADED" then loaded[arg]=true end
    for _,f in ipairs(frames) do
        if f.events[e] and f.OnEvent then f:OnEvent(e,arg) end
    end
end
function flush()
    local pending=timers
    timers={}
    for _,fn in ipairs(pending) do fn() end
end
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
function GetBuildInfo() return "","","",16001 end
function GetLocale() return "enUS" end
function GetTime() return 5 end
function InCombatLockdown() return combat or false end
C_AddOns={IsAddOnLoaded=function(name) return loaded[name] end,
    GetAddOnMetadata=function(name,key) if key=="Version" then return hostVersion or "2.10.0" end end}
Settings={RegisterCanvasLayoutCategory=function(panel) return {panel=panel,GetID=function() return 5 end} end,
    RegisterAddOnCategory=function(category) page=category.panel end, OpenToCategory=function(id) opened=id end}
function print(s) messages[#messages+1]=s end
function login()
    event("ADDON_LOADED","NextConnect")
    event("PLAYER_LOGIN")
    flush()
end

local callbacks={}
sources,removals,invalidations={},0,0
engine={apiMajor=1, apiMinor=0}
function engine.GetAPIVersion() return 1,0 end
function engine.GetCapabilities() return {targetSource=true,statusContribution=true,masterAction=true} end
function engine.GetIntegrationStatus() return {state="READY",sources={}} end
function engine.RegisterTargetSource(id,d)
    assert(not combat and not sources[id])
    sources[id]=d
    return {id=id}
end
function engine.UnregisterTargetSource(h) removals=removals+1; sources[h.id]=nil; return true end
function engine.InvalidateSource(h,reason,rev)
    assert(sources[h.id]); invalidations=invalidations+1; return true
end
function engine.Subscribe(eventName,fn)
    callbacks[eventName]=fn
    return function() callbacks[eventName]=nil end
end
function engine.RegisterUIContribution() return true end
function engine.RegisterActionContribution() return true end
function engine.GetTargetSnapshot() return {sources={},candidates={}} end
function handshake()
    local ok,reason=NextConnectAPI.RegisterEngine({apiMajor=1,apiMinor=0,api=engine,
        capabilities=engine.GetCapabilities()})
    if ok then NextAPI=engine end
    return ok,reason
end
function deliver(event, data) return callbacks[event](data) end
