local _, NS = ...
local L = NS.L

-- Only Blizzard's addon metadata is read. No calls into third-party addons,
-- no forced loads, and no recurring checks on zone or quest events.
-- Keep these sets in sync with the plugin manifests. The distribution
-- checks the inventory and the registered descriptors on every client.
local eraAndForever = {[16001]=true, [11509]=true}
local classicAndForever = {[16001]=true, [11509]=true, [20506]=true, [50504]=true}
local allClients = {[16001]=true, [11509]=true, [20506]=true, [50504]=true, [120107]=true}
local forever = {[16001]=true}
local retailAndForever = {[16001]=true, [120107]=true}
local suggestions = {
    {group="guides", tip="tipGuide", hosts={"OpenXP"}, title="OpenXP", clients=eraAndForever, folder="NextOpenXP", id="jacknine.next.openxp"},
    {group="trackers", tip="tipTracker", hosts={"Questie"}, title="Questie", clients=classicAndForever, folder="NextQuestie", id="jacknine.next.questie"},
    {group="guides", tip="tipGuide", hosts={"RXPGuides"}, title="RestedXP", clients=allClients, folder="NextRestedXP", id="jacknine.next.restedxp"},
    {group="guides", tip="tipGuide", hosts={"Polestar"}, title="Polestar", clients=forever, folder="NextPolestar", id="jacknine.next.polestar"},
    {group="guides", tip="tipGuide", hosts={"FollowTheArrow"}, title="Follow The Arrow", clients=eraAndForever, folder="NextFollowTheArrow", id="jacknine.next.followthearrow"},
    {group="guides", tip="tipGuide", hosts={"Guidelime"}, title="Guidelime", clients=classicAndForever, folder="NextGuidelime", id="jacknine.next.guidelime"},
    {group="guides", tip="tipAdventure", hosts={"AdventureGuideForever"}, title="Adventure Guide Forever", clients=forever, folder="NextAdventureGuide", id="jacknine.next.adventureguide"},
    {group="guides", tip="tipPro", hosts={"WoWPro","WoWPro_Leveling"}, title="WoW-Pro Guides", clients=classicAndForever, folder="NextWoWPro", id="jacknine.next.wowpro", needs={{"WoWPro","WoW-Pro"},{"WoWPro_Leveling","WoW-Pro Leveling"},{"QuestieDB","QuestieDB"}}},
    {group="trackers", tip="tipEllesmere", hosts={"EllesmereUIQuestTracker"}, title="EllesmereUI", clients=retailAndForever, folder="NextEllesmere", id="jacknine.next.ellesmere"},
    {group="trackers", tip="tipTracker", hosts={"FlareUI"}, title="FlareUI", clients=forever, folder="NextFlareUI", id="jacknine.next.flareui"},
    {group="trackers", tip="tipTracker", hosts={"OneMoreQuest"}, title="OneMoreQuest", clients=forever, folder="NextOneMoreQuest", id="jacknine.next.onemorequest"},
    {group="trackers", tip="tipTracker", hosts={"DaylightUI_Quests","DaylightUI"}, title="DaylightUI", clients=retailAndForever, folder="NextDaylightUI", id="jacknine.next.daylightui", needs={{"DaylightUI","DaylightUI"},{"DaylightUI_Quests","DaylightUI Quests"}}},
    {group="trackers", tip="tipTracker", hosts={"QuestonForever"}, title="Queston Forever", clients=forever, folder="NextQueston", id="jacknine.next.queston"},
    {group="rares", tip="tipRare", hosts={"RareScanner"}, title="RareScanner", clients=allClients, folder="NextRareScanner", id="jacknine.next.rarescanner"},
    {group="rares", tip="tipSilver", hosts={"SilverDragon"}, title="SilverDragon", clients=allClients, folder="NextSilverDragon", id="jacknine.next.silverdragon"},
    {group="rares", tip="tipItem", hosts={"ItemTree"}, title="ItemTree", clients=forever, folder="NextItemTree", id="jacknine.next.itemtree"},
    {group="bars", tip="tipBar", hosts={"Bartender4"}, title="Bartender4", clients=allClients, folder="NextBartender4", id="jacknine.next.bartender4"},
    {group="navigation", tip="tipNav", hosts={"ShortestPathForever"}, title="Shortest Path Forever", clients=forever, folder="NextShortestPathForever", id="jacknine.next.shortestpathforever"},
}
local builtins = {
    {group="builtin", tip="tipGazette", hosts={"AddonGazette"}, title="Addon Gazette"},
    {group="builtin", tip="tipDB", hosts={"QuestieDB"}, title="QuestieDB"},
}
local byHost, byId, relevant = {}, {}, {}
for _,item in ipairs(builtins) do relevant[item.hosts[1]] = true end
for _,item in ipairs(suggestions) do
    byId[item.id], relevant[item.folder] = item, true
    for _,name in ipairs(item.hosts) do byHost[name], relevant[name] = item, true end
end

local function hints()
    if not NS.accounts or NS.settingsError then return end
    if not NS.Plain(NextConnectDB.hints) then NextConnectDB.hints = {} end
    return NextConnectDB.hints
end

local function downloadable(item, interface)
    if not item.clients[interface] then return end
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

-- Explicit views include disabled addons and muted hosts.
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

local function player()
    local guid = query(UnitGUID, "player")
    if type(guid) == "string" and guid ~= "" then return guid end
end

local function disabled(folder, character)
    return character and query(C_AddOns and C_AddOns.GetAddOnEnableState,folder,character) == 0
end

-- A loaded plugin can predate the catalog or already support a newer client.
-- Honor its actual descriptor, including a disabled plugin with a known build list.
local function supported(item, interface)
    local p = NS.byId[item.id]
    if p then
        if p.state == "ACTIVE" then return true end
        if p.state == "UNSUPPORTED" and p.reason == "INTERFACE" then return false end
        if p.interfaces and next(p.interfaces) then return p.interfaces[interface] end
    end
    return item.clients[interface]
end

local function pluginStatus(item, character, available)
    if not available then return "unavailable" end
    local plugin = NS.byId[item.id]
    if plugin and plugin.state == "ACTIVE" then return "active" end
    if plugin and plugin.state == "USER_DISABLED" then return "disabled" end
    local present = plugin ~= nil or installed(item.folder)
    if present == nil then return "unknown" end
    if not present then return "missing" end
    if disabled(item.folder, character) then
        return "disabled"
    end
    return "installed"
end

function NS.api.GetIntegrationInventory()
    if not NS.started or not NS.loggedIn or NS.state ~= "READY" or InCombatLockdown() then return end
    local character = player()
    local rows, interface = {}, NS.ClientInterface()
    for _, item in ipairs(suggestions) do
        for _, name in ipairs(item.hosts) do
            if installed(name) then
                rows[#rows + 1] = {title=item.title, status=pluginStatus(item, character, supported(item, interface))}
                break
            end
        end
    end
    for _, item in ipairs(builtins) do
        if installed(item.hosts[1]) then rows[#rows + 1] = {title=item.title, status="builtin"} end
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
        or not NS.accounts or NS.settingsError then return end
    local interface = NS.ClientInterface()
    if not allClients[interface] then return end
    local seen = NS.Plain(NextConnectDB.hints) and NextConnectDB.hints or {}
    local titles = {}
    for _, item in ipairs(suggestions) do
        if seen[item.hosts[1]] ~= "muted" and downloadable(item, interface) then
            titles[#titles + 1] = item.title
        end
    end
    return titles
end

local function suggest(item, seen, interface)
    local key = item.hosts[1]
    if seen[key] or not downloadable(item, interface) then return end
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
    local interface = NS.ClientInterface()
    if not allClients[interface] then return end
    local seen = hints()
    if not seen then return end
    if item then suggest(item,seen,interface); return end
    for _,candidate in ipairs(suggestions) do
        if initial or queue[candidate] then suggest(candidate,seen,interface) end
    end
end

function NS.HintCommand(input)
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

-- Only cache Blizzard's installation data while the Settings canvas is open.
-- Registration, errors and enable switches are read live, without probing hosts.
function NS.CatalogChanged(folder)
    if relevant[folder] and NS.page and NS.page.open then
        NS.page.inventory = nil
        NS.RequestRender(true)
    end
end

local function snapshot()
    local character, info = player(), {}
    local function read(folder)
        if info[folder] then return end
        local present = installed(folder)
        local status = "unknown"
        if present then status = disabled(folder,character) and "disabled" or "installed"
        elseif present == false then status = "absent" end
        info[folder] = status
    end
    for folder in pairs(relevant) do read(folder) end
    return info
end

local function present(value)
    return value == "installed" or value == "disabled"
end

local function hostState(item, info)
    local result = "absent"
    for _,folder in ipairs(item.hosts) do
        local state = info[folder]
        if state == "installed" then return state end
        if state == "disabled" or result == "absent" then result = state end
    end
    return result
end

local function describe(item, info, available)
    local p = NS.byId[item.id]
    local host = hostState(item,info)
    local plugin = item.folder and info[item.folder]
    if p then
        plugin = "installed"
        if p.state=="ACTIVE" then host = "installed" end
    end
    local hasHost, hasPlugin = present(host), present(plugin)
    local e = {title=item.title, group=item.group, benefit=L[item.tip]:format(item.title),
        package=item.folder and "NEXT! for "..item.title or L.included,
        host=host, plugin=plugin, owner=p, mine=hasHost or hasPlugin,
        discover=host=="absent" and (not item.folder or plugin=="absent")}
    if not item.folder then return e end
    if not available then
        e.plugin, e.discover, e.owner = "unsupported", false, nil
        return e
    end
    e.missing = (hasHost and plugin=="absent") or (hasPlugin and host=="absent")
    -- Some aliases are separate modules. An alias alone identifies the host
    -- for discovery but does not prove that the integration can run.
    if item.needs and hasHost then
        local notes, absent, disabledCount = {}, 0, 0
        for _,dependency in ipairs(item.needs) do
            local state = info[dependency[1]]
            if state=="absent" or state=="disabled" then
                if state=="absent" then
                    absent=absent+1
                    e.missing=true
                else
                    disabledCount=disabledCount+1
                end
                notes[#notes+1] = dependency[2].." · "..(state=="disabled" and L.offWoW or L.absent)
            end
        end
        if #notes>0 then
            e.requirements = notes
            e.disabledDependency = disabledCount>0
            local summary = {L.dependencies}
            if absent>0 then summary[#summary+1]=L.missingCount:format(absent) end
            if disabledCount>0 then summary[#summary+1]=L.disabledCount:format(disabledCount) end
            e.summary = table.concat(summary,"   ·   ")
            if host~="disabled" then e.host="incomplete" end
        end
    end
    return e
end

NS.groupOrder = {"guides","trackers","rares","bars","navigation","builtin","other"}

function NS.Catalog(page)
    local groups,counts = {},{all=0,mine=0,missing=0,discover=0}
    for _,key in ipairs(NS.groupOrder) do groups[key]={} end
    local function add(e)
        for key,n in pairs(counts) do
            if key=="all" or e[key] then counts[key]=n+1 end
        end
        if page.filter=="all" or e[page.filter] then
            local group=groups[e.group]
            group[#group+1]=e
        end
    end
    if NS.loggedIn and NS.started and NS.state=="READY" and not NS.settingsError then
        page.inventory=page.inventory or snapshot()
        local interface = NS.ClientInterface()
        for _,item in ipairs(suggestions) do add(describe(item,page.inventory,supported(item,interface))) end
        for _,item in ipairs(builtins) do add(describe(item,page.inventory,true)) end
    end
    -- Independently registered plugins keep their controls and host metadata.
    for _,p in ipairs(NS.plugins) do
        if not byId[p.id] then
            add({title=p.title,package=p.host or p.hosts[1],group="other",mine=true,owner=p,
                host=p.host and "installed" or "unknown",plugin="installed",benefit=L.tipOther:format(p.host or p.hosts[1])})
        end
    end
    for key,rows in pairs(groups) do
        if key~="other" then
            table.sort(rows,function(a,b)
                if (not a.missing)~=(not b.missing) then return a.missing end
                return a.title<b.title
            end)
        end
    end
    return groups,counts
end
