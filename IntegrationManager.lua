local _, NS = ...
local L = NS.L
local states = {WAITING_CORE=L.waiting, INCOMPATIBLE=L.incompatible, WAITING_LOGIN=L.starting,
    ACTIVE=L.active, USER_DISABLED=L.disabled, MISSING_HOST=L.missing, UNSUPPORTED=L.unsupported,
    PENDING_COMBAT=L.pending, DEGRADED=L.error, ERROR=L.error, QUARANTINED=L.paused, WAITING_UPSTREAM=L.unavailable}
local offset, pageSize = 0, 6

local function label(panel, x, y, width, font)
    local field = panel:CreateFontString(nil,"ARTWORK",font or "GameFontHighlight")
    field:SetPoint("TOPLEFT",panel,"TOPLEFT",x,y)
    field:SetSize(width,24)
    field:SetJustifyH("LEFT")
    return field
end

local function button(panel,x,y,width,fn)
    local control = CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
    control:SetSize(width,24)
    control:SetPoint("TOPLEFT",panel,"TOPLEFT",x,y)
    control:SetScript("OnClick",fn)
    return control
end

local function heading()
    if NS.settingsError then return L.incompatible end
    return NS.started and L.ready or states[NS.state] or L.starting
end

function NS.Render()
    local page = NS.page
    if not page or InCombatLockdown() then return end
    local count = #NS.plugins
    if offset >= count then offset = math.max(0,offset-pageSize) end
    page.status:SetText(heading())
    page.empty:SetShown(count==0 and NS.started==true)
    page.back:SetEnabled(offset>0)
    page.forward:SetEnabled(count>offset+pageSize)
    page.position:SetText((math.floor(offset/pageSize)+1).." / "..math.max(1,math.ceil(count/pageSize)))
    for i,row in ipairs(page.rows) do
        local p = NS.plugins[i+offset]
        row.handle = p and p.handle
        row.title:SetShown(p~=nil)
        row.detail:SetShown(p~=nil)
        row.toggle:SetShown(p~=nil)
        row.retry:SetShown(p~=nil)
        if p then
            local enabled = NS.Enabled(p)
            row.title:SetText(p.title.."  "..p.version)
            row.detail:SetText((states[p.state] or L.starting).." · "..(p.host or p.hosts[1])..
                (p.hostVersion and " "..p.hostVersion or ""))
            row.toggle:SetText(enabled and L.disable or L.enable)
            row.toggle:SetEnabled(NS.accounts~=nil)
            row.retry:SetEnabled(enabled and NS.started==true and p.state~="ACTIVE")
        end
    end
end

function NS.ShowManager()
    if InCombatLockdown() then return end
    if NS.page then NS.Render(); return end
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return end
    local page = CreateFrame("Frame")
    NS.page = page
    page:Hide()
    label(page,18,-12,500,"GameFontNormalLarge"):SetText(NS.title.."  ·  API 1.0")
    page.status = label(page,18,-42,550)
    page.empty = label(page,18,-98,500)
    page.empty:SetText(L.empty)
    page.rows = {}
    for i=1,pageSize do
        local row, y = {}, -82-(i-1)*60
        row.title = label(page,18,y,300,"GameFontNormal")
        row.detail = label(page,18,y-23,306,"GameFontHighlightSmall")
        row.toggle = button(page,330,y-7,112,function()
            local p = NS.Owner(row.handle)
            if p then NS.api.SetPluginEnabled(row.handle,not NS.Enabled(p)) end
        end)
        row.retry = button(page,450,y-7,115,function() NS.api.RetryPlugin(row.handle) end)
        row.retry:SetText(L.retry)
        page.rows[i] = row
    end
    page.back = button(page,18,-456,38,function() offset=math.max(0,offset-pageSize); NS.Render() end)
    page.back:SetText("<")
    page.position = label(page,70,-456,60)
    page.forward = button(page,130,-456,38,function()
        if offset+pageSize<#NS.plugins then offset=offset+pageSize; NS.Render() end
    end)
    page.forward:SetText(">")
    page:SetScript("OnShow",NS.Render)
    NS.category = Settings.RegisterCanvasLayoutCategory(page,NS.title)
    Settings.RegisterAddOnCategory(NS.category)
    NS.Render()
end

function NS.Command(input)
    if input=="" and NS.category and Settings.OpenToCategory and not InCombatLockdown() then
        Settings.OpenToCategory(NS.category:GetID())
        return
    end
    print(NS.title.." · "..heading())
    for _,p in ipairs(NS.plugins) do
        print(p.title.." "..p.version.." · "..p.state.." · "..(p.host or p.hosts[1])..
            (p.reason and " · "..p.reason or ""))
    end
end
