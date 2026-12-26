local _, NS = ...
local L = NS.L
local states = {WAITING_CORE=L.waitingCore, INCOMPATIBLE=L.unsupported, WAITING_LOGIN=L.starting,
    ACTIVE=L.active, USER_DISABLED=L.disabled, MISSING_HOST=L.missing, UNSUPPORTED=L.unsupported,
    PENDING_COMBAT=L.pending, DEGRADED=L.error, ERROR=L.error, QUARANTINED=L.paused, WAITING_UPSTREAM=L.unavailable}
local offset, pageSize = 0, 6
local top, stride, margin, gap = 58, 28, 12, 6

local function label(panel, x, y, width, font)
    local field = panel:CreateFontString(nil,"ARTWORK",font or "GameFontHighlight")
    field:SetPoint("TOPLEFT",panel,"TOPLEFT",x,y)
    field:SetSize(width,24)
    field:SetJustifyH("LEFT")
    if field.SetWordWrap then field:SetWordWrap(false) end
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
    if NS.settingsError or NS.state=="INCOMPATIBLE" then return L.incompatible end
    if NS.state=="WAITING_CORE" then return L.waiting end
    return NS.started and L.ready or states[NS.state] or L.starting
end

-- Prefer complete metadata. Drop optional suffixes before the client truncates
-- the plugin name or translated state. The hover text always includes both versions.
local function tooWide(field, width)
    if not field.GetUnboundedStringWidth then return false end
    local size = field:GetUnboundedStringWidth()
    return NS.Readable(size) and type(size)=="number" and size>width
end

local function fit(field, width, text, short, brief)
    field:SetText(text)
    if tooWide(field,width) then
        field:SetText(short)
        if brief and tooWide(field,width) then field:SetText(brief) end
    end
end

local function buttonWidth(font, text)
    if font and font.GetUnboundedStringWidthForText then
        local size = font:GetUnboundedStringWidthForText(text)
        if NS.Readable(size) and type(size)=="number" and size>0 then
            return math.max(88,math.ceil(size)+20)
        end
    end
    return 132
end

local function tooltip(row)
    if not GameTooltip or not NS.Owner(row.handle) then return end
    GameTooltip:SetOwner(row.info,"ANCHOR_RIGHT")
    GameTooltip:SetText(row.name)
    GameTooltip:AddLine(row.description,1,1,1,true)
    GameTooltip:Show()
end

local function leave(info)
    if GameTooltip and GameTooltip:IsOwned(info) then GameTooltip:Hide() end
end

local function createRow(page, i)
    local row, y = {}, -top-(i-1)*stride
    row.title = label(page,margin,y,1,"GameFontNormal")
    row.detail = label(page,margin,y,1,"GameFontHighlightSmall")
    row.info = CreateFrame("Frame",nil,page)
    row.info:SetPoint("TOPLEFT",page,"TOPLEFT",margin,y)
    if row.info.EnableMouse then row.info:EnableMouse(true) end
    row.info:SetScript("OnEnter",function() tooltip(row) end)
    row.info:SetScript("OnLeave",leave)
    row.info:SetScript("OnHide",leave)
    row.toggle = button(page,margin,y,1,function()
        local p = NS.Owner(row.handle)
        if p then NS.api.SetPluginEnabled(row.handle,not NS.Enabled(p)) end
    end)
    row.retry = button(page,margin,y,1,function() NS.api.RetryPlugin(row.handle) end)
    row.retry:SetText(L.retry)
    page.rows[i] = row
end

local function layout(page, row, i, width, toggle, retry)
    if row.width==width and row.toggleWidth==toggle and row.retryWidth==retry then return end
    row.width, row.toggleWidth, row.retryWidth = width, toggle, retry
    local y = -top-(i-1)*stride
    local column = math.floor((width-2*margin-3*gap-toggle-retry)/2)
    row.column = column
    row.info:SetSize(2*column+gap,24)
    row.title:SetSize(column,24)
    row.detail:SetSize(column,24)
    row.detail:SetPoint("TOPLEFT",page,"TOPLEFT",margin+column+gap,y)
    row.toggle:SetSize(toggle,24)
    row.toggle:SetPoint("TOPLEFT",page,"TOPLEFT",width-margin-retry-toggle-gap,y)
    row.retry:SetSize(retry,24)
    row.retry:SetPoint("TOPLEFT",page,"TOPLEFT",width-margin-retry,y)
end

function NS.Render()
    local page = NS.page
    if not page or InCombatLockdown() then return end
    local count = #NS.plugins
    -- Settings anchors its canvas only when the category is opened.
    local width = page.GetWidth and page:GetWidth()
    local height = page.GetHeight and page:GetHeight()
    if not NS.Readable(width) or type(width)~="number" or width<100 then width = 600 end
    if NS.Readable(height) and type(height)=="number" and height>0 then
        pageSize = math.max(1,math.floor((height-top)/stride))
    end
    local pages = math.max(1,math.ceil(count/pageSize))
    offset = math.min(math.floor(offset/pageSize),pages-1)*pageSize
    page.status:SetText(heading())
    page.empty:SetShown(count==0 and NS.started==true)
    page.back:SetShown(pages>1)
    page.position:SetShown(pages>1)
    page.forward:SetShown(pages>1)
    page.back:SetEnabled(offset>0)
    page.forward:SetEnabled(count>offset+pageSize)
    page.position:SetText((offset/pageSize+1).." / "..pages)
    -- All controls use the same template. Measure once for the whole list,
    -- keeping columns stable when a plugin is toggled.
    local font = page.back.GetFontString and page.back:GetFontString()
    local limit = math.floor((width-2*margin-3*gap)/4)
    local toggle = math.min(limit,math.max(buttonWidth(font,L.enable),buttonWidth(font,L.disable)))
    local retry = math.min(limit,buttonWidth(font,L.retry))
    for i=#page.rows+1,math.min(pageSize,count) do createRow(page,i) end
    for i,row in ipairs(page.rows) do
        local p = i<=pageSize and NS.plugins[i+offset] or nil
        row.handle = p and p.handle
        row.title:SetShown(p~=nil)
        row.detail:SetShown(p~=nil)
        row.info:SetShown(p~=nil)
        row.toggle:SetShown(p~=nil)
        row.retry:SetShown(p~=nil)
        if p then
            layout(page,row,i,width,toggle,retry)
            local enabled = NS.Enabled(p)
            local state = states[p.state] or L.starting
            local host = state.." · "..(p.host or p.hosts[1])
            row.name = p.title.."  "..p.version
            row.description = host..(p.hostVersion and " "..p.hostVersion or "")
            fit(row.title,row.column,row.name,p.title)
            fit(row.detail,row.column,row.description,host,state)
            row.toggle:SetText(enabled and L.disable or L.enable)
            row.toggle:SetEnabled(NS.accounts~=nil)
            row.retry:SetEnabled(enabled and NS.started==true and p.state~="ACTIVE")
            if GameTooltip and GameTooltip:IsOwned(row.info) then tooltip(row) end
        else
            leave(row.info)
        end
    end
end

local function turn(direction)
    if InCombatLockdown() then return end
    local target = offset + pageSize*direction
    if target>=0 and target<#NS.plugins then
        offset = target
        NS.Render()
    end
end

function NS.ShowManager()
    if InCombatLockdown() then return end
    if NS.page then NS.Render(); return end
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return end
    local page = CreateFrame("Frame")
    NS.page = page
    page:Hide()
    label(page,margin,-4,300,"GameFontNormalLarge"):SetText(NS.title.."  ·  API 1.0")
    page.status = label(page,margin,-28,550)
    page.empty = label(page,margin,-top,500)
    page.empty:SetText(L.empty)
    page.rows = {}
    page.back = button(page,410,-4,38,function() turn(-1) end)
    page.back:SetText("<")
    page.position = label(page,460,-4,60)
    page.forward = button(page,520,-4,38,function() turn(1) end)
    page.forward:SetText(">")
    if page.EnableMouseWheel then
        page:EnableMouseWheel(true)
        page:SetScript("OnMouseWheel",function(_,delta)
            if delta~=0 then turn(delta>0 and -1 or 1) end
        end)
    end
    page:SetScript("OnShow",NS.Render)
    page:SetScript("OnSizeChanged",NS.Render)
    NS.category = Settings.RegisterCanvasLayoutCategory(page,NS.title)
    Settings.RegisterAddOnCategory(NS.category)
    NS.Render()
end

-- Only Blizzard's addon metadata is read. No calls into third-party addons,
-- no forced loads, and no recurring checks on zone or quest events.
local suggestions = {
    {hosts={"OpenXP"}, title="OpenXP", folder="NextOpenXP", id="jacknine.next.openxp"},
    {hosts={"Questie"}, title="Questie", folder="NextQuestie", id="jacknine.next.questie"},
    {hosts={"RXPGuides"}, title="RestedXP", folder="NextRestedXP", id="jacknine.next.restedxp"},
    {hosts={"Polestar"}, title="Polestar", folder="NextPolestar", id="jacknine.next.polestar"},
    {hosts={"FollowTheArrow"}, title="Follow The Arrow", folder="NextFollowTheArrow", id="jacknine.next.followthearrow"},
    {hosts={"Guidelime"}, title="Guidelime", folder="NextGuidelime", id="jacknine.next.guidelime"},
    {hosts={"AdventureGuideForever"}, title="Adventure Guide Forever", folder="NextAdventureGuide", id="jacknine.next.adventureguide"},
    {hosts={"WoWPro","WoWPro_Leveling"}, title="WoW-Pro Guides", folder="NextWoWPro", id="jacknine.next.wowpro"},
    {hosts={"EllesmereUIQuestTracker"}, title="EllesmereUI", folder="NextEllesmere", id="jacknine.next.ellesmere"},
    {hosts={"FlareUI"}, title="FlareUI", folder="NextFlareUI", id="jacknine.next.flareui"},
    {hosts={"OneMoreQuest"}, title="OneMoreQuest", folder="NextOneMoreQuest", id="jacknine.next.onemorequest"},
    {hosts={"DaylightUI_Quests","DaylightUI"}, title="DaylightUI", folder="NextDaylightUI", id="jacknine.next.daylightui"},
    {hosts={"QuestonForever"}, title="Queston Forever", folder="NextQueston", id="jacknine.next.queston"},
    {hosts={"RareScanner"}, title="RareScanner", folder="NextRareScanner", id="jacknine.next.rarescanner"},
    {hosts={"SilverDragon"}, title="SilverDragon", folder="NextSilverDragon", id="jacknine.next.silverdragon"},
    {hosts={"ItemTree"}, title="ItemTree", folder="NextItemTree", id="jacknine.next.itemtree"},
    {hosts={"Bartender4"}, title="Bartender4", folder="NextBartender4", id="jacknine.next.bartender4"},
    {hosts={"ShortestPathForever"}, title="Shortest Path Forever", folder="NextShortestPathForever", id="jacknine.next.shortestpathforever"},
}
local byHost = {}
for _,item in ipairs(suggestions) do
    for _,name in ipairs(item.hosts) do byHost[name] = item end
end

local function hints()
    if not NS.accounts or NS.settingsError then return end
    if not NS.Plain(NextConnectDB.hints) then NextConnectDB.hints = {} end
    return NextConnectDB.hints
end

local function downloadable(item)
    if NS.byId[item.id] or not NS.LoadedHost(item) then return end
    -- A disabled or incompatible installed plugin isn't a missing download.
    if C_AddOns and type(C_AddOns.DoesAddOnExist)=="function" then
        local ok,exists = pcall(C_AddOns.DoesAddOnExist,item.folder)
        if not ok or not NS.Readable(exists) or exists ~= false then return end
    elseif NS.LoadedHost({hosts={item.folder}}) then
        return
    end
    return true
end

-- The optional packages currently advertise only the Forever interface.
local function supported()
    if type(GetBuildInfo) ~= "function" then return end
    local interface = select(4, GetBuildInfo())
    return NS.Readable(interface) and interface == 16001
end

-- Only the explicit 2.0 checklist includes disabled addons and muted hosts.
-- Chat suggestions still use the loaded-host and per-account mute rules.
local function query(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and NS.Readable(value) then return value end
end

local function installed(folder)
    local exists = query(C_AddOns and C_AddOns.DoesAddOnExist, folder)
    if exists == true or NS.LoadedHost({hosts={folder}}) then return true end
    -- A failed or unavailable installation check cannot prove absence.
    if exists == false then return false end
end

local function pluginStatus(item, character, available)
    local plugin = NS.byId[item.id]
    if plugin and plugin.state == "ACTIVE" then return "active" end
    if plugin and plugin.state == "USER_DISABLED" then return "disabled" end
    local present = plugin ~= nil or installed(item.folder)
    if present == nil then return "unknown" end
    if not present then return available and "missing" or "unavailable" end
    if character and query(C_AddOns and C_AddOns.GetAddOnEnableState, item.folder, character) == 0 then
        return "disabled"
    end
    return "installed"
end

function NS.api.GetIntegrationInventory()
    if not NS.started or not NS.loggedIn or NS.state ~= "READY" or InCombatLockdown() then return end
    local character = query(UnitGUID, "player")
    if type(character) ~= "string" or character == "" then character = nil end
    local rows, available = {}, supported()
    for _, item in ipairs(suggestions) do
        for _, name in ipairs(item.hosts) do
            if installed(name) then
                rows[#rows + 1] = {title=item.title, status=pluginStatus(item, character, available)}
                break
            end
        end
    end
    for folder, title in pairs({QuestieDB="QuestieDB", AddonGazette="Addon Gazette"}) do
        if installed(folder) then rows[#rows + 1] = {title=title, status="builtin"} end
    end
    table.sort(rows, function(a,b)
        if (a.status == "missing") ~= (b.status == "missing") then return a.status == "missing" end
        return a.title < b.title
    end)
    return rows
end

-- Keep the original suggestion API for older Core packages. A previous
-- chat hint is useful here too, but an explicit mute remains in force.
function NS.api.GetSuggestedPlugins()
    if not NS.started or not NS.loggedIn or NS.state ~= "READY" or InCombatLockdown()
        or not NS.accounts or NS.settingsError or not supported() then return end
    local seen = NS.Plain(NextConnectDB.hints) and NextConnectDB.hints or {}
    local titles = {}
    for _, item in ipairs(suggestions) do
        if seen[item.hosts[1]] ~= "muted" and downloadable(item) then
            titles[#titles + 1] = item.title
        end
    end
    return titles
end

local function suggest(item, seen)
    local key = item.hosts[1]
    if seen[key] or not downloadable(item) then return end
    seen[key] = "seen"
    print("|cffffd100[Next! Connect]|r "..L.suggest:format(item.title,item.title)..
        "  "..L.mute.." · /nextconnect mute "..key)
end

local pending = {}
function NS.SuggestPlugins(name, initial)
    if not name and not initial and not next(pending) then return end
    if not NS.started or not NS.loggedIn or NS.state~="READY" then return end
    local item = name and byHost[name]
    if name and not item then return end
    if InCombatLockdown() then
        if item then pending[item] = true end
        return
    end
    local queue = pending
    if not name then pending = {} end
    if not supported() then return end
    local seen = hints()
    if not seen then return end
    if item then suggest(item,seen); return end
    for _,candidate in ipairs(suggestions) do
        if initial or queue[candidate] then suggest(candidate,seen) end
    end
end

local function hintCommand(input)
    local action, name = input:match("^(%a+)%s+(.+)$")
    if action~="mute" and action~="unmute" then return false end
    local seen = hints()
    if not seen then return false end
    for _,item in ipairs(suggestions) do
        if byHost[name]==item or item.title==name then
            local mute = action=="mute"
            seen[item.hosts[1]] = mute and "muted" or nil
            print("[Next! Connect] "..item.title.." · "..(mute and L.mute or L.unmute))
            return true
        end
    end
    return false
end

function NS.Command(input)
    if hintCommand(input or "") then return end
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
