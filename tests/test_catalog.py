"""Read-only discovery and dependency checks in the actual Settings canvas."""
import pytest
from test_ui import manager, LOCALES


def catalog(locale="enUS", setup="", height=568, count=0):
    lua = manager(locale, count, height)
    lua.execute("""
        calls=0
        installed,disabled={},{}
        C_AddOns.DoesAddOnExist=function(folder)
            calls=calls+1
            if unknown==folder then error("metadata unavailable") end
            return installed[folder]==true
        end
        UnitGUID=function() return "Player-1" end
        C_AddOns.GetAddOnEnableState=function(folder,who)
            assert(who=="Player-1")
            return disabled[folder] and 0 or 2
        end
        function selectFilter(name) page.filters[name]:OnClick() end
        function find(title)
            for _,r in ipairs(page.rows) do
                if r.entry and r.entry.title==title then return r end
            end
        end
        function group(key) page.groups[key]:OnClick() end
    """ + setup + "\n page:OnShow()")
    return lua


def test_catalog_is_complete_without_any_plugins_and_has_benefits():
    catalog().execute("""
        assert(page.counts.all==20 and page.counts.discover==20 and page.counts.missing==0)
        local before=calls
        local seen={}
        for _,k in ipairs({"guides","trackers","rares","bars","navigation","builtin"}) do
            group(k)
            for _,r in ipairs(page.rows) do
                if r.entry then
                    local e=r.entry
                    assert(not seen[e.title] and e.group==k)
                    seen[e.title]=true
                    r.info:OnEnter()
                    assert(#e.benefit>12 and GameTooltip.text:find(e.benefit,1,true))
                    assert(not r.toggle.shown and not r.retry.shown)
                    if k~="builtin" then
                        assert(r.detail.text=="NEXT! for "..e.title)
                        assert(GameTooltip.text:find(r.detail.text,1,true))
                    end
                end
            end
        end
        local n=0 for _ in pairs(seen) do n=n+1 end
        assert(n==20 and seen["QuestieDB"] and seen["Addon Gazette"])
        assert(calls==before and #messages==0)
    """)


def test_missing_pair_both_ways_disabled_and_unknown_are_not_downloads():
    catalog(setup="""
        installed={RXPGuides=true,NextQuestie=true,RareScanner=true,NextRareScanner=true,
            QuestieDB=true,AddonGazette=true,Polestar=true,NextPolestar=true,OpenXP=true}
        disabled={NextRareScanner=true,Polestar=true}
        unknown="NextOpenXP"
    """).execute("""
        local L=private.L
        assert(page.counts.mine==7 and page.counts.discover==13 and page.counts.missing==2)
        selectFilter("missing")
        local rxp,questie=assert(find("RestedXP")),assert(find("Questie"))
        assert(rxp.detail.text=="NEXT! for RestedXP" and rxp.pluginStatus.text==L.absent)
        assert(questie.hostStatus.text==L.absent and questie.pluginStatus.text==L.installed)
        selectFilter("mine")
        group("guides")
        assert(find("Polestar").hostStatus.text==L.offWoW)
        assert(find("OpenXP").pluginStatus.text==L.unknown)
        group("rares")
        assert(find("RareScanner").pluginStatus.text==L.offWoW)
        group("builtin")
        assert(find("QuestieDB").detail.text==L.included and not find("QuestieDB").toggle.shown)
        assert(find("Addon Gazette").detail.text==L.included)
        assert(#private.GetIntegrationInventory()==6)
    """)


def test_unsupported_client_no_false_missing_plugin_or_duplicate_aliases():
    catalog(setup="""
        installed={DaylightUI=true,DaylightUI_Quests=true,WoWPro=true,WoWPro_Leveling=true}
        GetBuildInfo=function() return "", "", "", 120107 end
    """).execute("""
        assert(page.counts.mine==2 and page.counts.missing==1)
        selectFilter("mine")
        assert(find("DaylightUI").pluginStatus.text==private.L.absent)
        assert(find("WoW-Pro Guides").pluginStatus.text==private.L.unsupported)
        selectFilter("missing")
        assert(find("DaylightUI") and not find("WoW-Pro Guides"))
    """)


def test_modules_and_only_confirmed_missing_requirements_are_shown():
    catalog(setup="""
        installed={DaylightUI=true,NextDaylightUI=true,WoWPro=true,NextWoWPro=true}
    """).execute("""
        selectFilter("missing")
        assert(page.counts.missing==2)
        local wow=assert(find("WoW-Pro Guides"))
        wow.info:OnEnter()
        assert(GameTooltip.text:find("QuestieDB") and GameTooltip.text:find("Leveling"))
        assert(find("DaylightUI").hostStatus.text==private.L.incomplete)
        installed.DaylightUI_Quests=true
        event("ADDON_LOADED","DaylightUI_Quests")
        assert(page.counts.missing==1 and not find("DaylightUI"))
    """)


def test_snapshot_refreshes_when_needed_and_never_while_hidden_or_in_combat():
    catalog(setup="installed.Questie=true").execute("""
        local before=calls
        assert(before>0)
        selectFilter("missing")
        assert(find("Questie"))
        page:OnMouseWheel(-1); page:OnSizeChanged()
        private.Render()
        event("ADDON_LOADED","Unrelated")
        assert(before==calls)
        page:OnHide()
        event("ADDON_LOADED","NextQuestie")
        assert(calls==before)
        combat=true; page:OnShow()
        assert(calls==before)
        combat=false;event("PLAYER_REGEN_ENABLED")
        assert(calls>before and page.counts.missing==0)
    """)


@pytest.mark.parametrize("locale", LOCALES)
def test_filters_and_benefits_have_localized_text(locale):
    lua=catalog(locale)
    lua.execute("""
        for _,key in ipairs({"all","mine","missing","discover"}) do
            local tab=page.filters[key]
            assert(tab.label.text~="" and measure(tab.label.text)<=tab.label.width,tab.label.text)
        end
        group("navigation")
        local nav=assert(find("Shortest Path Forever"))
        nav.info:OnEnter()
        assert(GameTooltip.text:find(nav.entry.benefit,1,true))
        if GetLocale()~="enUS" then assert(nav.entry.benefit~=private.Locale("enUS").tipNav) end
    """)


def test_registered_plugin_precedes_metadata_and_retains_native_actions():
    catalog(setup="""
        installed.Questie=true
        loaded.Questie=true
        handle=assert(api.RegisterPlugin({
            id="jacknine.next.questie", logicalSourceId="guide:test",title="Questie",
            version="1.0.0", apiMajor=1,minApiMinor=0,upstream={"Questie"},capabilities={"targetSource"},
        },{IsAvailable=function() return true end, GetSnapshot=function()
            return {status="ready",revision=1,candidates={}}
        end}))
    """).execute("""
        assert(page.counts.all==20 and page.counts.missing==0)
        group("trackers")
        local q=assert(find("Questie"))
        assert(q.handle==handle and q.pluginStatus.text==private.L.active and q.toggle.shown)
        combat=true; q.toggle:OnClick()
        assert(api.GetPluginStatus("jacknine.next.questie").enabled)
        combat=false; q.toggle:OnClick()
        assert(not api.GetPluginStatus("jacknine.next.questie").enabled)
        assert(find("Questie").pluginStatus.text==private.L.offConnect)
        assert(api.UnregisterPlugin(handle))
        assert(find("Questie").handle==nil and not find("Questie").toggle.shown)
        assert(page.counts.missing==1)
    """)


def test_discovery_and_character_disabled_are_clear_without_an_active_plugin():
    catalog(setup="installed.NextPolestar=true; installed.Polestar=true; disabled.NextPolestar=true").execute("""
        local r=find("Polestar")
        r.info:OnEnter()
        assert(GameTooltip.text:find(private.L.wowDisabled,1,true) and not r.toggle.shown)
        selectFilter("discover")
        assert(find("OpenXP").hostStatus.text==private.L.notInstalled)
        assert(find("OpenXP").pluginStatus.text==private.L.optional)
    """)


def test_empty_settings_without_core_does_not_inspect_other_addons():
    lua=manager(count=0)
    lua.execute("""
        calls=0
        C_AddOns.DoesAddOnExist=function() calls=calls+1 end
        private.state="WAITING_CORE";private.started=false
        page:OnShow()
        assert(page.empty.shown and page.status.text==private.L.waiting and calls==0)
        assert(page.counts.all==0 and page.rows[1].entry==nil)
    """)


def test_long_package_name_keeps_its_own_line_when_other_rows_have_controls():
    catalog("deDE", setup="""
        installed.RXPGuides=true;loaded.RXPGuides=true
        assert(api.RegisterPlugin({id="jacknine.next.restedxp",logicalSourceId="guide:test",title="RestedXP",version="1.0.0",
            apiMajor=1,minApiMinor=0,upstream={"RXPGuides"},capabilities={"targetSource"}},
            {IsAvailable=function() return true end,GetSnapshot=function() return {} end}))
    """).execute("""
        local bar=getmetatable(page).__index
        local measureText=bar.GetUnboundedStringWidthForText
        function bar:GetUnboundedStringWidthForText(text)
            if text==private.L.notInstalled then return 120 end
            return measureText(self,text)
        end
        page.width=620
        selectFilter("all")
        local entry=assert(find("Adventure Guide Forever"))
        assert(entry.detail.width>=183 and entry.detail.x+entry.detail.width<=entry.pluginStatus.x)
    """)


@pytest.mark.parametrize("locale", LOCALES)
def test_openxp_keeps_all_seven_guide_rows_aligned_and_dependencies_legible(locale):
    catalog(locale, setup="""
        for _,name in ipairs({"NextGuidelime","WoWPro","WoWPro_Leveling","QuestieDB","AdventureGuideForever",
            "NextAdventureGuide","FollowTheArrow","NextFollowTheArrow","OpenXP","NextOpenXP","Polestar",
            "NextPolestar","RXPGuides","NextRestedXP"}) do
            installed[name]=true;disabled[name]=true
        end
    """).execute("""
        local L=private.L
        selectFilter("mine"); group("guides")
        local function right(field) return field.x+field.width end
        local x=right(find("Guidelime").hostStatus)
        local width=find("WoW-Pro Guides").needs.width
        local function stable()
            local count=0
            for _,r in ipairs(page.rows) do
                if r.entry then
                    count=count+1
                    assert(right(r.hostStatus)==x and right(r.pluginStatus)==x,r.entry.title)
                    assert(measure(r.hostStatus.text)<=r.hostStatus.width,r.hostStatus.text)
                    assert(measure(r.pluginStatus.text)<=r.pluginStatus.width,r.pluginStatus.text)
                    assert(measure(r.detail.text)<=r.detail.width,r.detail.text)
                end
            end
            assert(count==7)
            local w=find("WoW-Pro Guides")
            assert(w.needs.width==width and measure(w.needs.text)<=width)
            assert(w.needs.text:find("3") and not w.needs.text:find("QuestieDB"))
            w.info:OnEnter()
            for _,name in ipairs({"WoW-Pro","WoW-Pro Leveling","QuestieDB"}) do
                assert(GameTooltip.text:find(name.." · "..L.offWoW,1,true))
            end
            w.info:OnLeave()
        end
        stable()
        assert(not find("OpenXP").toggle.shown and find("OpenXP").pluginStatus.text==L.offWoW)
        disabled.OpenXP=nil;disabled.NextOpenXP=nil
        event("ADDON_LOADED","OpenXP");event("ADDON_LOADED","NextOpenXP")
        local handle=assert(api.RegisterPlugin({id="jacknine.next.openxp",logicalSourceId="guide:test",
            title="OpenXP",version="1.0.0",apiMajor=1,minApiMinor=0,upstream={"OpenXP"},capabilities={"targetSource"}},
            {IsAvailable=function() return true end,GetSnapshot=function() return {} end}))
        stable()
        local r=find("OpenXP")
        assert(r.toggle.shown and r.toggle.checked and r.pluginStatus.text==L.active)
        r.toggle:OnClick()
        assert(not r.toggle.checked and r.pluginStatus.text==L.offConnect)
        stable()
        selectFilter("missing")
        assert(right(find("Guidelime").hostStatus)==x and not find("OpenXP"))
        selectFilter("mine");group("guides")
        assert(api.UnregisterPlugin(handle))
        stable()
    """)


def test_dependency_summary_mixed_states_and_filter_explanations():
    catalog(setup="""
        installed={WoWPro=true,NextWoWPro=true,QuestieDB=true}
        disabled={QuestieDB=true}
    """).execute("""
        assert(page.filters.mine.label.text=="My Addons  2" and page.filters.missing.label.text=="Incomplete  1")
        page.filters.missing:OnEnter()
        assert(GameTooltip.shown and GameTooltip.text:find(private.L.tipMissing,1,true))
        page.filters.missing:OnLeave()
        assert(not GameTooltip.shown)
        local w=find("WoW-Pro Guides")
        assert(w.needs.text:find("1 missing") and w.needs.text:find("1 disabled"))
        w.info:OnEnter()
        assert(GameTooltip.text:find("QuestieDB · Disabled in WoW",1,true))
        assert(GameTooltip.text:find("WoW-Pro Leveling · Missing",1,true))
        installed.WoWPro_Leveling=true
        event("ADDON_LOADED","WoWPro_Leveling")
        assert(page.counts.missing==0 and not find("WoW-Pro Guides").needs.text:find("missing"))
    """)


@pytest.mark.parametrize("locale", LOCALES)
def test_mixed_dependency_counts_fit_across_sidebar_boundary(locale):
    catalog(locale, setup="""
        installed={WoWPro=true,NextWoWPro=true,QuestieDB=true}
        disabled={QuestieDB=true}
    """).execute("""
        local L=private.L
        for _,w in ipairs({420,495,620,644,645,665,790}) do
            page.width=w
            page:OnSizeChanged()
            local r=assert(find("WoW-Pro Guides"))
            assert(measure(r.needs.text)<=r.needs.width,r.needs.text)
            assert(r.needs.text:find(L.missingCount:format(1),1,true))
            assert(r.needs.text:find(L.disabledCount:format(1),1,true))
            assert(r.needs.x+r.needs.width<=r.info.width)
            assert(r.needs.y+r.needs.height<=r.info.height)
        end
    """)


def test_failed_preference_write_restores_native_checkbox():
    catalog(setup="""
        installed.OpenXP=true;loaded.OpenXP=true
        handle=assert(api.RegisterPlugin({id="jacknine.next.openxp",logicalSourceId="guide:test",
            title="OpenXP",version="1.0.0",apiMajor=1,minApiMinor=0,upstream={"OpenXP"},capabilities={"targetSource"}},
            {IsAvailable=function() return true end,GetSnapshot=function() return {} end}))
    """).execute("""
        local r=find("OpenXP")
        local p=private.Owner(handle)
        p.busy=true
        r.toggle.checked=false
        r.toggle:OnClick()
        assert(r.toggle.checked and private.Enabled(p))
        p.busy=nil
        r.toggle:OnClick()
        assert(not r.toggle.checked and not private.Enabled(p))
        assert(r.pluginStatus.text=="Disabled in Connect")
    """)


def test_unsupported_installed_package_is_not_an_actionable_download():
    catalog(setup="""
        installed={Questie=true,NextQuestie=true}
        GetBuildInfo=function() return "", "", "", 120107 end
        private.byId["jacknine.next.questie"]={state="USER_DISABLED"}
    """).execute("""
        assert(page.counts.mine==1 and page.counts.missing==0)
        selectFilter("mine")
        local row=assert(find("Questie"))
        assert(row.pluginStatus.text==private.L.unsupported)
        assert(not row.toggle.shown and not row.retry.shown)
        selectFilter("discover")
        group("trackers")
        assert(not find("FlareUI") and find("DaylightUI"))
    """)
