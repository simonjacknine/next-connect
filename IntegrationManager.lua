local _, NS = ...
local L = NS.L
local states = {WAITING_CORE=L.waitingCore, INCOMPATIBLE=L.unsupported, WAITING_LOGIN=L.starting,
    ACTIVE=L.active, USER_DISABLED=L.offConnect, MISSING_HOST=L.missing, UNSUPPORTED=L.unsupported,
    PENDING_COMBAT=L.pending, DEGRADED=L.error, ERROR=L.error, QUARANTINED=L.paused, WAITING_UPSTREAM=L.unavailable}
local filters = {"all","mine","missing","discover"}
local gold, white, muted = {1,.82,.36}, {.95,.95,.94}, {.71,.74,.78}
local green, blue, amber = {.48,.93,.69}, {.55,.81,1}, {1,.68,.27}
local edge, top, band, stride = 10, 78, 24, 50
local controls = 36

local function heading()
    if NS.settingsError or NS.state=="INCOMPATIBLE" then return L.incompatible end
    if NS.state=="WAITING_CORE" then return L.waiting end
    return NS.started and L.ready or states[NS.state] or L.starting
end

local function place(widget, parent, x, y, w, h)
    widget:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    widget:SetSize(math.max(1,w),h)
end

local function label(panel,font,align)
    local f = panel:CreateFontString(nil,"ARTWORK",font or "GameFontHighlight")
    f:SetJustifyH(align or "LEFT")
    if f.SetWordWrap then f:SetWordWrap(false) end
    return f
end

local function paint(field,color)
    field:SetTextColor(color[1],color[2],color[3])
end

local function fill(texture,color,alpha)
    texture:SetColorTexture(color[1],color[2],color[3],alpha)
end

local function button(panel,text,fn)
    local b = CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
    b:SetText(text)
    b:SetScript("OnClick",fn)
    return b
end

local function dimension(value, fallback)
    if NS.Readable(value) and type(value)=="number" and value>0 then return value end
    return fallback
end

local function measured(font,text,fallback)
    if font and font.GetUnboundedStringWidthForText then
        return math.ceil(dimension(font:GetUnboundedStringWidthForText(text),fallback))
    end
    return fallback
end

local function navigationStyle(b)
    local color = b.selected and gold or (b.hot and white or muted)
    fill(b.bg,b.selected and gold or white,b.selected and .12 or (b.hot and .09 or .035))
    b.mark:SetShown(b.selected)
    paint(b.label,color)
    if b.count then paint(b.count,color) end
end

local function leave(info)
    if GameTooltip and GameTooltip:IsOwned(info) then GameTooltip:Hide() end
end

local function navigation(page,key,tab)
    local b = CreateFrame("Button",nil,page)
    b.bg = b:CreateTexture(nil,"BACKGROUND")
    b.bg:SetAllPoints(b)
    b.mark = b:CreateTexture(nil,"ARTWORK")
    fill(b.mark,gold,.95)
    b.label = label(b,"GameFontNormal",tab and "CENTER" or "LEFT")
    if not tab then b.count=label(b,"GameFontHighlightSmall","RIGHT") end
    local help=tab and (key=="mine" and L.tipMine or key=="missing" and L.tipMissing)
    b:SetScript("OnEnter",function(self)
        self.hot=true
        navigationStyle(self)
        if help and GameTooltip then
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(key=="mine" and L.mine or L.needs)
            GameTooltip:AddLine(help,1,1,1,true)
            GameTooltip:Show()
        end
    end)
    local function reset(self)
        self.hot=nil
        navigationStyle(self)
        leave(self)
    end
    b:SetScript("OnLeave",reset)
    b:SetScript("OnHide",reset)
    b:SetScript("OnClick",function(self)
        leave(self)
        if InCombatLockdown() then return end
        if tab then page.filter=key; page.group="all" else page.group=key end
        page.index=1
        NS.Render()
    end)
    return b
end

local function tooltip(row)
    local e = row.entry
    if not GameTooltip or not e or (row.handle and not NS.Owner(row.handle)) then return end
    GameTooltip:SetOwner(row.info,"ANCHOR_RIGHT")
    GameTooltip:SetText(e.title)
    GameTooltip:AddLine(e.benefit,1,1,1,true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(e.title.." · "..row.hostText,.82,.85,.89,true)
    GameTooltip:AddLine(e.package..(row.pluginText~="" and " · "..row.pluginText or ""),1,.82,.36,true)
    if e.requirements then
        for _,line in ipairs(e.requirements) do GameTooltip:AddLine(line,1,.68,.27,true) end
    end
    local p=e.owner
    if e.host=="disabled" or e.plugin=="disabled" or e.disabledDependency then
        GameTooltip:AddLine(L.wowDisabled,.85,.85,.85,true)
    end
    if p and p.state=="USER_DISABLED" then
        GameTooltip:AddLine(L.connectDisabled,.85,.85,.85,true)
    end
    if p then
        local host=(p.host or p.hosts[1])..(p.hostVersion and " "..p.hostVersion or "")
        GameTooltip:AddLine(p.title.." "..p.version.." · "..host,.7,.74,.8,true)
    end
    GameTooltip:Show()
end

local function actionTooltip(row,control)
    local p=NS.Owner(row.handle)
    if not GameTooltip or not p or not row.entry then return end
    local action=control==row.retry and L.retry or (NS.Enabled(p) and L.disable or L.enable)
    GameTooltip:SetOwner(control,"ANCHOR_RIGHT")
    GameTooltip:SetText(row.entry.group=="other" and p.title or row.entry.package)
    GameTooltip:AddLine(action.." · "..NS.title,1,1,1,true)
    GameTooltip:Show()
end

local function bindAction(row,control)
    control:SetScript("OnEnter",function(self) actionTooltip(row,self) end)
    control:SetScript("OnLeave",leave)
    control:SetScript("OnHide",leave)
    -- A page change between pressing and releasing must never affect a new owner.
    local pressed
    control:SetScript("OnMouseDown",function() pressed=row.handle end)
    control:SetScript("OnClick",function(self)
        local p=NS.Owner(row.handle)
        local same=not pressed or pressed==row.handle
        pressed=nil
        if p and same and not InCombatLockdown() then
            if self==row.retry then
                NS.api.RetryPlugin(row.handle)
            else
                NS.api.SetPluginEnabled(row.handle,not NS.Enabled(p))
            end
        end
        -- WoW flips a CheckButton before OnClick, even if the request was rejected.
        if self==row.toggle then
            p=NS.Owner(row.handle)
            self:SetChecked(p and NS.Enabled(p) or false)
        end
    end)
end

local function makeRow(page)
    local r={}
    r.info=CreateFrame("Frame",nil,page)
    r.info:EnableMouse(true)
    r.info:SetScript("OnEnter",function() tooltip(r) end)
    r.info:SetScript("OnLeave",leave)
    r.info:SetScript("OnHide",leave)
    r.bg=page:CreateTexture(nil,"BACKGROUND")
    r.hover=r.info:CreateTexture(nil,"HIGHLIGHT")
    r.hover:SetAllPoints(r.info)
    fill(r.hover,white,.05)
    r.accent=r.info:CreateTexture(nil,"ARTWORK")
    r.title=label(r.info)
    r.detail=label(r.info,"GameFontHighlightSmall")
    r.hostStatus=label(r.info,"GameFontHighlightSmall","RIGHT")
    r.pluginStatus=label(r.info,"GameFontHighlight","RIGHT")
    r.needs=label(r.info,"GameFontHighlightSmall")
    paint(r.needs,amber)
    r.toggle=CreateFrame("CheckButton",nil,page,"UICheckButtonTemplate")
    r.retry=CreateFrame("Button",nil,page)
    r.retry:SetSize(18,18)
    r.retry:SetNormalAtlas("uitools-icon-refresh")
    r.retry:SetHighlightAtlas("uitools-icon-refresh","ADD")
    bindAction(r,r.toggle)
    bindAction(r,r.retry)
    return r
end

local function clearRow(row)
    leave(row.info)
    leave(row.toggle)
    leave(row.retry)
    row.entry,row.handle=nil,nil
    row.bg:Hide()
    row.info:Hide()
    row.toggle:Hide()
    row.retry:Hide()
end

local function present(row,e,page,x,y,w)
    local p = e.owner
    row.entry,row.handle=e,p and p.handle
    local active=p and p.state=="ACTIVE"
    local retry=p and NS.Enabled(p) and NS.started and not active and p.state~="UNSUPPORTED"
        and e.host~="disabled" and e.host~="absent" and not e.requirements
    local hostText=e.discover and L.notInstalled or e.host=="disabled" and L.offWoW or L[e.host]
    local pluginText=e.plugin=="disabled" and L.offWoW or L[e.plugin] or ""
    if e.discover and e.plugin=="absent" then pluginText=L.optional end
    if p then
        pluginText=states[p.state] or L.starting
        if p.state=="MISSING_HOST" and e.group~="other" then
            pluginText=e.host=="installed" and L.unavailable or L.installed
        end
    end
    row.hostText,row.pluginText=hostText,pluginText
    local accent=e.missing and amber or active and green or e.group=="builtin" and blue or muted
    -- Identical right edge on every page, even with no registered plugins.
    local width=w-controls
    place(row.bg,page,x,y,w,e.height-3)
    row.bg:Show()
    place(row.info,page,x,y,p and width or w,e.height-3)
    place(row.accent,row.info,0,4,2,e.height-11)
    fill(row.accent,accent,e.mine and .9 or .22)
    fill(row.bg,e.missing and amber or white,e.missing and .095 or .052)
    -- Reserve only the width each status actually needs. A long host
    -- translation must not shorten the package name on the second line.
    local function pair(name,status,text,dy)
        local right=math.min(math.max(56,measured(status,text,106)+4),math.floor(width*.46))
        place(name,row.info,11,dy,width-right-28,20)
        place(status,row.info,width-right-10,dy,right,20)
    end
    pair(row.title,row.hostStatus,hostText,3)
    pair(row.detail,row.pluginStatus,pluginText,23)
    row.needs:SetShown(e.requirements~=nil)
    if e.requirements then
        place(row.needs,row.info,11,43,width-18,18)
        row.needs:SetText(e.summary)
    end
    row.title:SetText(e.title)
    row.detail:SetText(e.package)
    row.hostStatus:SetText(hostText)
    row.pluginStatus:SetText(pluginText)
    paint(row.title,white)
    paint(row.detail,e.group=="builtin" and blue or muted)
    paint(row.hostStatus,(e.host=="absent" and e.missing or e.host=="incomplete") and amber
        or e.host=="installed" and green or muted)
    paint(row.pluginStatus,active and green or (e.missing and e.plugin=="absent") and amber
        or (p and (p.state=="ERROR" or p.state=="QUARANTINED")) and amber or muted)
    row.info:Show()
    if not p then leave(row.toggle) end
    if not retry then leave(row.retry) end
    row.toggle:SetShown(p~=nil)
    row.retry:SetShown(retry==true)
    row.retry:SetEnabled(retry==true)
    if p then
        place(row.toggle,page,x+w-31,y+20,26,26)
        place(row.retry,page,x+w-27,y+2,18,18)
        row.toggle:SetChecked(NS.Enabled(p))
        row.toggle:SetEnabled(NS.accounts~=nil and not NS.settingsError)
    end
    if GameTooltip then
        if GameTooltip:IsOwned(row.info) then tooltip(row)
        elseif GameTooltip:IsOwned(row.toggle) then actionTooltip(row,row.toggle)
        elseif GameTooltip:IsOwned(row.retry) then actionTooltip(row,row.retry) end
    end
end

-- Keep section headers with their first row, including after a page break.
local function paginate(groups,group,height)
    local pages,entries,y = {},{},0
    for _,key in ipairs(NS.groupOrder) do
        if group=="all" or group==key then
            for i,e in ipairs(groups[key]) do
                local header=i==1
                e.height=stride+(e.requirements and 18 or 0)
                if #entries>0 and y+e.height+(header and band or 0)>height then
                    pages[#pages+1]=entries
                    entries,y,header={},0,true
                end
                if header then y=y+band end
                e.y,e.header=y,header
                entries[#entries+1]=e
                y=y+e.height
            end
        end
    end
    pages[#pages+1]=entries
    return pages
end

local function navigationLayout(page,groups,w,h,sidebar)
    local unit=math.floor((w-2*edge-9)/4)
    for i,key in ipairs(filters) do
        local b=page.filters[key]
        local title=key=="missing" and L.needs or L[key]
        b.selected=page.filter==key
        place(b,page,edge+(i-1)*(unit+3),36,unit,31)
        place(b.mark,b,0,29,unit,2)
        place(b.label,b,1,0,unit-2,29)
        local text=title.."  "..page.counts[key]
        b.label:SetText(measured(b.label,text,1)>unit-6 and title or text)
        navigationStyle(b)
    end
    local total=page.counts[page.filter]
    local function groupButton(key,i,n)
        local b=page.groups[key]
        b:SetShown(sidebar>0 and (key=="all" or n>0))
        b.selected=page.group==key
        place(b,page,edge,top+band+i*33,sidebar,30)
        place(b.mark,b,0,0,2,30)
        place(b.label,b,9,0,sidebar-36,30)
        place(b.count,b,sidebar-28,0,20,30)
        b.label:SetText(L[key])
        b.count:SetText(tostring(n))
        navigationStyle(b)
    end
    page.sections:SetShown(sidebar>0)
    place(page.sections,page,edge+8,top,sidebar,band)
    groupButton("all",0,total)
    local index=1
    for _,key in ipairs(NS.groupOrder) do
        groupButton(key,index,#groups[key])
        if #groups[key]>0 then index=index+1 end
    end
    place(page.hint,page,edge,h-32,w-2*edge-152,24)
    page.hint:SetShown(measured(page.hint,L.hover,400)<=w-2*edge-152)
    place(page.back,page,w-edge-134,h-33,34,24)
    place(page.position,page,w-edge-99,h-33,64,24)
    place(page.forward,page,w-edge-34,h-33,34,24)
end

-- Only the settings canvas can wait. Plugin events and tracker geometry
-- stay synchronous even when the canvas is closed or combat blocks drawing.
function NS.FlushManager()
    local page=NS.page
    if page and page.dirty and page.open and not InCombatLockdown() then NS.Render() end
end

function NS.RequestRender(defer)
    local page=NS.page
    if not page then return end
    page.dirty=true
    if not defer then NS.FlushManager() end
end

function NS.Render()
    local page=NS.page
    if not page or not page.open or InCombatLockdown() then return end
    page.dirty=nil
    page.status:SetText(heading())
    local w=dimension(page:GetWidth(),665)
    local h=dimension(page:GetHeight(),568)
    local sidebar=w>=645 and h>=410 and 156 or 0
    local x=edge+(sidebar>0 and sidebar+14 or 0)
    local width=w-x-edge
    local groups,counts=NS.Catalog(page)
    page.counts=counts
    if sidebar==0 or (page.group~="all" and #groups[page.group]==0) then page.group="all" end
    local pages=paginate(groups,page.group,h-top-39)
    page.index=math.min(page.index,#pages)
    local entries=pages[page.index]
    place(page.status,page,edge+173,3,w-2*edge-173,25)
    paint(page.status,NS.started and not NS.settingsError and green or amber)
    navigationLayout(page,groups,w,h,sidebar)
    page.empty:SetShown(#entries==0)
    page.empty:SetText(NS.started and not NS.settingsError and L.noResults or heading())
    place(page.empty,page,x,top,width,36)
    page.back:SetShown(#pages>1)
    page.position:SetShown(#pages>1)
    page.forward:SetShown(#pages>1)
    page.back:SetEnabled(page.index>1)
    page.forward:SetEnabled(page.index<#pages)
    page.position:SetText(page.index.." / "..#pages)
    page.last=#pages
    for _,header in pairs(page.headers) do header:Hide() end
    for i,e in ipairs(entries) do
        if e.header then
            local header=page.headers[e.group]
            place(header,page,x+10,top+e.y-band,width-20,band)
            header:SetText(L[e.group].."  ·  "..#groups[e.group])
            header:Show()
        end
        local r=page.rows[i] or makeRow(page)
        page.rows[i]=r
        present(r,e,page,x,top+e.y,width)
    end
    for i=#entries+1,#page.rows do clearRow(page.rows[i]) end
end

local function turn(direction)
    local page=NS.page
    if not page.open or InCombatLockdown() then return end
    local target=page.index+direction
    if target>=1 and target<=(page.last or 1) then page.index=target; NS.Render() end
end

function NS.RegisterManager()
    if NS.page or InCombatLockdown() then return end
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return end
    local page=CreateFrame("Frame")
    NS.page=page
    page:Hide()
    local shade=page:CreateTexture(nil,"BACKGROUND",nil,-1)
    shade:SetAllPoints(page)
    shade:SetColorTexture(.04,.055,.075,.68)
    local title=label(page,"GameFontNormalLarge")
    title:SetText(NS.title)
    place(title,page,edge,3,173,25)
    page.status=label(page,"GameFontHighlight","RIGHT")
    page.sections=label(page,"GameFontNormal")
    page.sections:SetText(L.categories)
    page.empty=label(page)
    page.hint=label(page,"GameFontHighlightSmall")
    page.hint:SetText(L.hover)
    paint(page.hint,muted)
    page.rows,page.filters,page.groups,page.headers={},{},{},{}
    page.filter,page.group,page.index="all","all",1
    for _,key in ipairs(filters) do page.filters[key]=navigation(page,key,true) end
    page.groups.all=navigation(page,"all",false)
    for _,key in ipairs(NS.groupOrder) do
        page.groups[key]=navigation(page,key,false)
        page.headers[key]=label(page,"GameFontNormal")
    end
    page.back=button(page,"<",function() turn(-1) end)
    page.position=label(page,"GameFontHighlight","CENTER")
    page.forward=button(page,">",function() turn(1) end)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel",function(_,delta)
        if delta~=0 then turn(delta>0 and -1 or 1) end
    end)
    page:SetScript("OnShow",function()
        page.open=true
        page.inventory=nil
        NS.RequestRender()
    end)
    page:SetScript("OnHide",function()
        page.open,page.inventory=nil,nil
        for _,r in ipairs(page.rows) do clearRow(r) end
    end)
    page:SetScript("OnSizeChanged",function() NS.RequestRender() end)
    NS.category=Settings.RegisterCanvasLayoutCategory(page,NS.title)
    Settings.RegisterAddOnCategory(NS.category)
end

function NS.Command(input)
    if NS.HintCommand(input or "") then return end
    if input=="" and NS.category and Settings.OpenToCategory and not InCombatLockdown() then
        Settings.OpenToCategory(NS.category:GetID())
        return
    end
    print(NS.title.." · "..heading())
    -- A typo or an unknown host must never expand a focused request to
    -- the complete list. Only an explicit unfiltered status asks for it.
    local command = (input or ""):lower():match("^%s*(.-)%s*$")
    local query = command:match("^status%s+(.+)$")
    if command ~= "status" and not query then return end
    for _,p in ipairs(NS.plugins) do
        local matches = not query or query == p.id:lower() or query == p.title:lower()
        if not matches then
            for _,host in ipairs(p.hosts) do
                if query == host:lower() then matches = true; break end
            end
        end
        if matches then
            print(p.title.." "..p.version.." · "..p.state.." · "..(p.host or p.hosts[1])..
                (p.reason and " · "..p.reason or ""))
        end
    end
end
