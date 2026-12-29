"""Count actual manager writes and catalog reads, not wall time in the mock client."""
import pytest

from test_ui import manager


def observed_manager(interface=16001):
    lua = manager()
    lua.execute("""
        -- Synthetic registrations live in Other. Loading a supported host
        -- also adds a separate catalog row under its official category.
        page.groups.other:OnClick()
        local pin=...
        function GetBuildInfo() return "", "", "", pin end
        local widget=getmetatable(page).__index
        local text,point,render,catalog=widget.SetText,widget.SetPoint,private.Render,private.Catalog
        function reset() writes,points,renders,reads,probes=0,0,0,0,0 end
        function widget:SetText(...) writes=writes+1;return text(self,...) end
        function widget:SetPoint(...) points=points+1;return point(self,...) end
        function private.Render(...) renders=renders+1;return render(...) end
        function private.Catalog(...) reads=reads+1;return catalog(...) end
        C_AddOns.DoesAddOnExist=function(key) probes=probes+1;return loaded[key] or false end
        function cycles()
            for i=1,100 do
                combat=true;event("PLAYER_REGEN_DISABLED")
                combat=false;event("PLAYER_REGEN_ENABLED");flush()
            end
        end
        reset()
    """, interface)
    return lua


@pytest.mark.parametrize('interface', [11509, 16001, 20506, 50504, 120107])
def test_closed_canvas_does_no_work_and_reopens_once_with_current_state(interface):
    observed_manager(interface).execute("""
        page:OnHide()
        reset()
        cycles()
        for i=1,100 do page:OnSizeChanged() end
        assert(renders==0 and reads==0 and writes==0 and points==0 and probes==0)
        local changed=0
        assert(api.Subscribe("PLUGIN_STATUS",function() changed=changed+1 end))
        for _,p in ipairs(private.plugins) do event("ADDON_LOADED",p.hosts[1]) end
        assert(api.SetPluginEnabled(handles[1],false))
        assert(changed>0 and api.GetPluginStatus("example.p1").state=="USER_DISABLED")
        -- Separate chat suggestions may inspect the host, never the hidden catalog.
        assert(not page.inventory and writes==0 and points==0 and renders==0 and reads==0)
        reset()
        page:OnShow()
        assert(reads==1 and renders==1 and probes>0 and page.inventory)
        assert(page.rows[1].handle==handles[1] and not page.rows[1].toggle.checked)
        assert(page.rows[1].pluginStatus.text==private.L.offConnect)
        assert(page.rows[2].pluginStatus.text==private.L.active)
    """)


def test_open_unchanged_canvas_skips_combat_rebuild_but_updates_visible_controls_immediately():
    observed_manager().execute("""
        local inventory=page.inventory
        cycles()
        assert(writes==0 and points==0 and probes==0 and renders==0 and reads==0)
        assert(page.inventory==inventory)
        event("ADDON_LOADED","Questie")
        assert(renders==1 and reads==1 and probes>0 and page.inventory~=inventory)
        assert(api.GetPluginStatus("example.p12").state=="ACTIVE")
        reset()
        page.rows[1].toggle:OnClick()
        assert(renders==1 and probes==0 and not page.rows[1].toggle.checked)
        page:OnMouseWheel(-1)
        assert(renders==2 and page.index==2)
        page:OnSizeChanged()
        assert(renders==3 and probes==0)
    """)


def test_one_refresh_for_a_combat_batch_without_rescanning_unchanged_installations():
    observed_manager().execute("""
        combat=true; event("PLAYER_REGEN_DISABLED")
        for _,handle in ipairs(handles) do assert(api.SetPluginEnabled(handle,false)) end
        page:OnSizeChanged()
        assert(renders==0 and writes==0 and probes==0)
        combat=false; event("PLAYER_REGEN_ENABLED")
        assert(renders==1 and reads==1 and probes==0)
        for _,p in ipairs(private.plugins) do assert(p.state=="USER_DISABLED") end
        assert(not page.rows[1].toggle.checked)
        flush()
        assert(renders==1)
    """)


def test_show_in_combat_then_close_does_not_render_at_combat_end():
    observed_manager().execute("""
        page:OnHide()
        reset()
        combat=true
        page:OnShow()
        page:OnSizeChanged()
        event("ADDON_LOADED","NextQuestie")
        page:OnHide()
        combat=false; event("PLAYER_REGEN_ENABLED")
        assert(reads==0 and renders==0 and writes==0 and probes==0)
        page:OnShow()
        assert(reads==1 and renders==1 and probes>0)
        assert(page.inventory.NextQuestie=="installed")
    """)


def test_relevant_addon_loaded_in_combat_refreshes_open_inventory_once():
    observed_manager().execute("""
        combat=true; event("PLAYER_REGEN_DISABLED")
        event("ADDON_LOADED","Questie")
        event("ADDON_LOADED","NextQuestie")
        assert(not page.inventory and renders==0 and reads==0 and probes==0)
        combat=false; event("PLAYER_REGEN_ENABLED")
        assert(reads==1 and renders==1 and page.inventory.NextQuestie=="installed")
        assert(api.GetPluginStatus("example.p12").state=="ACTIVE")
        reset()
        event("ADDON_LOADED","AnotherAddon")
        event("PLAYER_REGEN_ENABLED")
        assert(reads==0 and probes==0 and renders==0)
    """)
