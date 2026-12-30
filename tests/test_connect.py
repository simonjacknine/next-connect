"""Run the product's actual TOC in Lua 5.1 with a minimal WoW client."""
from pathlib import Path
import unittest

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


class ConnectTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().SlashCmdList = self.lua.table()
        self.lua.execute((ROOT / "tests/client.lua").read_text())
        self.lua.execute("private={}")
        for line in (ROOT / 'NextConnect.toc').read_text().splitlines():
            if line.endswith('.lua') and not line.startswith('#'):
                self.lua.execute('assert(loadstring(...))("NextConnect",private)', (ROOT / line).read_text())
        self.lua.execute('api=NextConnectAPI')

    def test_private_inventory_and_coarse_public_status(self):
        self.plugin()
        self.lua.execute("""
            local readers
            meta.upstream={"SampleHost","SecondHost"}
            register()
            assert(api.RegisterEngine({apiMajor=1,apiMinor=0,api=engine,
                capabilities=engine.GetCapabilities(),acceptReaders=function(r) readers=r end}))
            NextAPI=engine
            loaded.SampleHost=true
            login()
            assert(readers and not api.GetIntegrationInventory and not api.GetSuggestedPlugins)
            local st=api.GetPluginStatus("sample.guide")
            assert(st and st.state and not st.host and not st.hostVersion and not st.version)
            assert(not api.GetPluginSnapshot()[1].host)
            assert(readers.GetPluginStatus("sample.guide").host=="SampleHost")
            assert(type(readers.GetIntegrationInventory())=="table")
            local n=#messages
            private.Command("status nonexistent")
            assert(#messages==n+1)
            private.Command("status sample.guide")
            assert(#messages==n+3)
            private.Command("status   SecondHost   ")
            assert(#messages==n+5)
            private.Command("stats SecondHost")
            assert(#messages==n+6)
        """)

    def test_picker_bridges_are_private_and_revoke_callbacks(self):
        self.lua.execute("""
            local service, current, previous, nav, count, refresh = {},nil,nil,nil,0,0
            local hooks = {}
            function service.Open(key,id,bound)
                hooks[key]=bound
                return {Refresh=function() refresh=refresh+1 end, Close=function() hooks[key]=nil end}
            end
            assert(api.RegisterEngine({apiMajor=1, apiMinor=0, api=engine,
                capabilities=engine.GetCapabilities(), picker=service}))
            NextAPI=engine
            loaded.Host=true
            login()
            assert(api.GetCapabilities().navigation and api.GetCapabilities().launcherBridge)
            local function register(kind,cap,adapter)
                adapter.IsAvailable=function() return true end
                return api.RegisterPlugin({
                    id="example."..kind,logicalSourceId=kind..":one",apiMajor=1,minApiMinor=0,
                    version="1.0.0",upstream={"Host"},capabilities={cap}
                },adapter)
            end
            assert(not register("launcher","launcherBridge",{GetSnapshot=function() end}))
            assert(not register("navigation","navigation",{}))
            local handle=assert(register("launcher","launcherBridge",{
                OnEnable=function(ctx) current=ctx end,
                GetLaunchers=function(ctx) assert(ctx==current); return {} end,
            }))
            local old=hooks["launcher:one"]
            assert(old.GetLaunchers() and not old.Navigate and current.IsCurrent())
            assert(register("navigation","navigation",{
                OnEnable=function(ctx) nav=ctx end,
                Navigate=function(ctx,r) assert(ctx==nav and r.mapID==1); count=count+1; return true end,
            }))
            local route=hooks["navigation:one"]
            assert(not nav.SyncLaunchers and not api.Navigate and not route.GetLaunchers)
            assert(route.Navigate({mapID=1}) and count==1)
            local calls=refresh
            current.SyncLaunchers()
            assert(refresh==calls+1)
            combat=true
            assert(not route.Navigate({mapID=1}) and not old.GetLaunchers())
            current.SyncLaunchers()
            assert(api.SetPluginEnabled(handle,false))
            assert(not current.IsCurrent() and not hooks["launcher:one"])
            combat=false
            previous=current
            assert(api.SetPluginEnabled(handle,true) and current~=previous)
            local n=refresh
            previous.SyncLaunchers()
            assert(not old.GetLaunchers() and count==1 and refresh==n)
            assert(hooks["launcher:one"].GetLaunchers())
        """)

    def test_resource_callbacks_are_bound_to_live_owners(self):
        self.lua.execute("""
            local rs, farm, called
            local resources={
                Open=function(logical,id,source,hooks)
                    if id=="example.one" then return end
                    return {
                        ZoneMode=function() return true end,
                        Import=function() called=true end
                    }
                end,
                Close=function() end
            }
            assert(api.RegisterEngine({apiMajor=1, apiMinor=0, api=engine,
                capabilities=engine.GetCapabilities(), resources=resources}))
            NextAPI=engine
            loaded.Host=true
            login()
            local function register(id,key)
                return assert(api.RegisterPlugin({
                    id=id,logicalSourceId=key,apiMajor=1,minApiMinor=0,
                    version="1.0.0",upstream={"Host"},capabilities={"targetSource"}
                },{
                    IsAvailable=function() return true end,
                    OnEnable=function(ctx)
                        if id=="jacknine.next.itemtree" then farm=ctx else rs=ctx end
                    end,
                    GetSnapshot=function() return {status="ready",revision=1,candidates={}} end
                }))
            end
            register("example.one","rare:example")
            assert(not rs.ZoneMode and not rs.Import)
            register("jacknine.next.rarescanner","rare:rarescanner")
            assert(rs.ZoneMode() and not rs.Import)
            local h=register("jacknine.next.itemtree","farm:itemtree")
            assert(farm.IsCurrent() and not farm.ZoneMode)
            combat=true
            farm.Import()
            assert(not called)
            combat=false
            farm.Import()
            assert(called)
            called=nil
            assert(api.SetPluginEnabled(h,false))
            farm.Import()
            assert(not farm.IsCurrent() and not called)
        """)

    def test_guide_queries_require_a_live_snapshot_and_generation(self):
        self.lua.execute("""
            local queries = {
                GetQuestTargets=function(id,role) return {role..id} end,
                ResolveQuestNPC=function(id,name) return name,id end
            }
            assert(api.RegisterEngine({apiMajor=1, apiMinor=0, api=engine,
                capabilities=engine.GetCapabilities(), guideQueries=queries}))
            NextAPI=engine
            loaded.Host=true
            login()
            local old
            local handle=assert(api.RegisterPlugin({
                id="example.one",logicalSourceId="guide:example",apiMajor=1,minApiMinor=0,
                version="1.0.0",upstream={"Host"},capabilities={"targetSource"}
            }, {IsAvailable=function() return true end, GetSnapshot=function(ctx)
                if old then assert(old.GetQuestTargets(42,"objective")==nil) end
                old=ctx
                assert(ctx.GetQuestTargets(42,"objective")[1]=="objective42")
                local name,id=ctx.ResolveQuestNPC(42,"Wolf","objective")
                assert(name=="Wolf" and id==42)
                combat=true
                assert(ctx.ResolveQuestNPC(42,"Wolf","objective")==nil)
                combat=false
                return true
            end}))
            assert(sources["example.one"].GetSnapshot({}))
            assert(not old.GetQuestTargets(42,"pickup"))
            assert(api.SetPluginEnabled(handle,false))
            assert(api.SetPluginEnabled(handle,true))
            assert(sources["example.one"].GetSnapshot({}))
        """)

    def test_projection_preserves_false_and_notifies_in_both_directions(self):
        self.lua.execute("""
            local saved={["$enabled"]=false, offset=-19}
            local bridge={schema=1}
            function bridge.Read(id,logical,key)
                if id=="example.one" and logical=="guide:example" then return saved[key] end
            end
            function bridge.Write(id,logical,key,value)
                saved[key]=value
                bridge.Changed(id,key)
                return true
            end
            assert(api.RegisterEngine({apiMajor=1,apiMinor=0,api=engine,
                capabilities=engine.GetCapabilities(),preferences=bridge}))
            NextAPI=engine
            loaded.Host=true
            login()
            local h=assert(api.RegisterPlugin({
                id="example.one",logicalSourceId="guide:example",apiMajor=1,minApiMinor=0,
                version="1.0.0",upstream={"Host"},capabilities={"targetSource"},
                settings={offset={kind="integer",min=-240,max=240,scope="account",default=35}}
            }, {IsAvailable=function() return true end, GetSnapshot=function() end}))
            local function state() return api.GetPluginStatus("example.one").state end
            assert(state()=="USER_DISABLED", state())
            assert(api.GetPluginSettings(h).offset==-19)
            assert(api.SetPluginEnabled(h,true) and saved["$enabled"] and state()=="ACTIVE")
            local events=0
            api.Subscribe("SETTINGS_CHANGED",function() events=events+1 end)
            assert(api.UpdatePluginSetting(h,"offset",0) and saved.offset==0 and events==1)
            assert(not api.UpdatePluginSetting(h,"offset",241) and saved.offset==0)
            saved["$enabled"]=false
            bridge.Changed("example.one","$enabled")
            assert(state()=="USER_DISABLED" and not next(NextConnectDB.plugins))
            assert(not next(NextConnectCharacterDB.plugins))
        """)

    def test_waiting_without_core_or_saved_variables(self):
        self.lua.execute("""
            assert(not NextConnectDB and not NextConnectCharacterDB)
            assert(api.GetEngineStatus()=="WAITING_CORE" and not api.GetCapabilities().targetSource)
            assert(api.GetCapabilities().engineRegistration and #timers==0)
            login()
            assert(api.GetEngineStatus()=="WAITING_CORE" and not NextAPI and #timers==0)
            assert(page and #api.GetPluginSnapshot()==0)
        """)

    def test_handshake_capabilities_and_duplicates(self):
        self.lua.execute("""
            local major,minor=api.GetAPIVersion()
            assert(major==1 and minor==0 and handshake())
            assert(api.GetEngineStatus()=="READY" and api.GetCapabilities().targetSource)
            local copy=api.GetCapabilities()
            copy.targetSource=false
            local ok,reason=handshake()
            assert(not ok and reason=="DUPLICATE_ENGINE" and api.GetCapabilities().targetSource)
            login()
            assert(#timers==0 and next(sources)==nil)
        """)

    def test_visible_manager_receives_late_incompatible_engine_without_a_plugin_event(self):
        self.lua.execute("""
            login()
            page:OnShow()
            assert(page.status.text==private.L.waiting)
            engine.GetAPIVersion=function() return 2,0 end
            assert(not handshake())
            assert(page.status.text==private.L.incompatible and page.counts.all==0)
        """)

    def test_incompatible_engine(self):
        self.lua.execute("""
            engine.GetAPIVersion=function() return 2,0 end
            assert(not handshake() and api.GetEngineStatus()=="INCOMPATIBLE")
            assert(not api.GetCapabilities().targetSource)
        """)

    def plugin(self):
        self.lua.execute("""
            probes,enables,disables,reads=0,0,0,0
            meta={id="sample.guide",logicalSourceId="guide:sample",title="Sample",
                apiMajor=1,minApiMinor=0,version="1.0.0",upstream={"SampleHost"},
                minHostVersion="2.9.9",interfaces={16001},capabilities={"targetSource"},
                settings={zone={kind="boolean",scope="character",default=true},
                    size={kind="integer",scope="account",default=4,min=1,max=7}}}
            adapter={
                IsAvailable=function(ctx)
                    assert(not combat and ctx.host=="SampleHost")
                    probes=probes+1
                    return supported~=false
                end,
                OnEnable=function(ctx)
                    assert(not combat)
                    enables=enables+1
                    context=ctx
                end,
                OnDisable=function() assert(not combat); disables=disables+1 end,
                GetSnapshot=function(ctx)
                    reads=reads+1
                    return {revision=1,status="ready",candidates={}}
                end,
            }
            function register() handle=assert(api.RegisterPlugin(meta,adapter)) end
            function status() return api.GetPluginStatus("sample.guide").state end
        """)

    def test_registration_late_host_and_disable(self):
        self.plugin()
        self.lua.execute("""
            register()
            assert(status()=="WAITING_CORE" and probes==0)
            assert(handshake())
            assert(not api.RegisterPlugin(meta,adapter))
            meta.id="other.guide"
            assert(not api.RegisterPlugin(meta,adapter))
            login()
            assert(status()=="MISSING_HOST" and probes==0)
            event("ADDON_LOADED","Unrelated")
            assert(probes==0)
            event("ADDON_LOADED","SampleHost")
            assert(status()=="ACTIVE" and enables==1 and reads==0)
            local read=sources["sample.guide"].GetSnapshot
            assert(read({}).status=="ready" and reads==1)
            assert(context.Invalidate("step",2) and invalidations==1)
            local stale=context
            assert(api.SetPluginEnabled(handle,false))
            assert(status()=="USER_DISABLED" and not sources["sample.guide"] and disables==1)
            assert(not stale.Invalidate("old") and read({}).status~="ready" and reads==1)
            assert(api.SetPluginEnabled(handle,true) and status()=="ACTIVE")
            assert(enables==2 and not stale.Invalidate("old"))
            assert(api.UnregisterPlugin(handle) and not api.UnregisterPlugin(handle))
            assert(not api.GetPluginStatus("sample.guide") and not api.Invalidate(handle,"late"))
        """)

    def test_waiting_core_never_probes_and_late_engine_starts_once(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            register()
            login()
            assert(probes==0 and status()=="WAITING_CORE")
            assert(handshake() and probes==0)
            flush()
            assert(status()=="ACTIVE" and enables==1)
        """)

    def test_version_capability_and_flavor_rejections(self):
        self.plugin()
        self.lua.execute("""
            assert(handshake())
            loaded.SampleHost=true
            login()
            for k,bad in pairs({apiMajor=2,minApiMinor=1,capabilities={"scripts"},version="1x",id="bad id"}) do
                local previous=meta[k]
                meta[k]=bad
                assert(not api.RegisterPlugin(meta,adapter),k)
                meta[k]=previous
            end
            meta.interfaces={11509}
            register()
            assert(status()=="UNSUPPORTED" and probes==0)
            assert(api.UnregisterPlugin(handle))
            meta.interfaces={16001}
            hostVersion="2.9.8"
            register()
            assert(status()=="UNSUPPORTED" and probes==0)
            hostVersion="2.10.0"
            assert(api.RetryPlugin(handle))
            assert(status()=="ACTIVE" and enables==1)
        """)

    def test_combat_disable_and_delayed_unregister(self):
        self.plugin()
        self.lua.execute("""
            assert(handshake())
            loaded.SampleHost=true
            login()
            combat=true
            register()
            assert(status()=="PENDING_COMBAT" and enables==0)
            combat=false
            event("PLAYER_REGEN_ENABLED")
            assert(status()=="ACTIVE" and enables==1)
            local old=context
            combat=true
            assert(api.SetPluginEnabled(handle,false))
            assert(status()=="PENDING_COMBAT" and not old.Invalidate("stale"))
            assert(not next(sources) and disables==0)
            combat=false
            event("PLAYER_REGEN_ENABLED")
            assert(disables==1 and status()=="USER_DISABLED")
            assert(api.SetPluginEnabled(handle,true))
            combat=true
            local oldHandle=handle
            assert(api.UnregisterPlugin(handle))
            assert(not api.RegisterPlugin(meta,adapter) and not next(sources))
            combat=false
            event("PLAYER_REGEN_ENABLED")
            assert(disables==2)
            register()
            assert(not api.UnregisterPlugin(oldHandle) and enables==3)
        """)

    def test_scoped_settings_and_callback_isolation(self):
        self.plugin()
        self.lua.execute("""
            local changes=0
            assert(handshake())
            loaded.SampleHost=true
            register()
            assert(not api.GetPluginSettings(handle) and not NextConnectDB)
            login()
            api.Subscribe("SETTINGS_CHANGED",function() error("broken consumer") end)
            local cancel=api.Subscribe("SETTINGS_CHANGED",function(info)
                changes=changes+1; info.id="modified"
            end,handle)
            local settings=api.GetPluginSettings(handle)
            assert(settings.size==4 and settings.zone)
            settings.size=99
            assert(api.GetPluginSettings(handle).size==4)
            assert(not api.UpdatePluginSetting({},"zone",true))
            assert(not api.UpdatePluginSetting(handle,"unknown",7))
            assert(not api.UpdatePluginSetting(handle,"size",8))
            assert(not api.UpdatePluginSetting(handle,"zone",0))
            assert(api.UpdatePluginSetting(handle,"zone",false))
            assert(api.UpdatePluginSetting(handle,"size",7))
            assert(changes==2 and not api.GetPluginSettings(handle).zone)
            assert(NextConnectDB.plugins["sample.guide"].values.size==7)
            assert(NextConnectCharacterDB.plugins["sample.guide"].values.zone==false)
            cancel()
            assert(api.UpdatePluginSetting(handle,"size",6) and changes==2)
            local snap=api.GetPluginSnapshot()
            snap[1].state="bad"
            assert(status()=="ACTIVE" and invalidations==3)
        """)

    def test_failed_enable_cleans_up_and_retries(self):
        self.plugin()
        self.lua.execute("""
            assert(handshake())
            loaded.SampleHost=true
            login()
            local healthy=adapter.OnEnable
            adapter.OnEnable=function() error("private detail") end
            register()
            assert(status()=="ERROR" and not next(sources) and disables==1)
            assert(api.GetPluginStatus("sample.guide").reason=="ENABLE_FAILED")
            assert(api.UnregisterPlugin(handle))
            adapter.OnEnable=healthy
            register()
            assert(status()=="ACTIVE")
        """)

    def test_manager_controls_paging_and_waiting_help(self):
        self.plugin()
        self.lua.execute("""
            login()
            assert(private.page==page and page.status.text==nil)
            SlashCmdList.NEXTCONNECT("")
            assert(opened==5)
            page:OnShow()
            assert(page.status.text==private.L.waiting and page.counts.all==0)
            assert(handshake())
            flush()
            assert(page.status.text==private.L.ready and page.counts.all==20)
            page.filters.mine:OnClick()
            assert(page.empty.shown)
            loaded.SampleHost=true
            for i=1,9 do
                meta.id="sample.guide"..i
                meta.logicalSourceId="guide:sample"..i
                register()
            end
            assert(not page.empty.shown and page.rows[1].title.text:find("Sample",1,true))
            page.rows[1].toggle:OnClick()
            assert(api.GetPluginStatus("sample.guide1").state=="USER_DISABLED")
            page.forward:OnClick()
            assert(page.rows[1].handle==handle)
            page.rows[1].toggle:OnClick()
            assert(api.GetPluginStatus(meta.id).state=="USER_DISABLED")
            page.back:OnClick()
            page.rows[1].toggle:OnClick()
            assert(api.GetPluginStatus("sample.guide1").state=="ACTIVE")
            SlashCmdList.NEXTCONNECT("status")
            assert(#messages>0)
        """)

    def test_locale_keys_and_unavailable_manager(self):
        self.lua.execute("""
            for _,locale in ipairs({"deDE","enUS","esES","esMX","frFR","itIT","ptBR","trTR",
                                    "ruRU","zhCN","zhTW","jaJP","koKR"}) do
                local l=private.Locale(locale)
                for k,v in pairs(private.Locale("enUS")) do assert(type(l[k])=="string" and #l[k]>0,k) end
            end
            Settings=nil
            login()
            SlashCmdList.NEXTCONNECT("")
            assert(#messages>0)
        """)

    def test_late_initialization_retries_only_waiting_hosts_on_entering_world(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            supported=false
            assert(handshake())
            login()
            register()
            assert(status()=="WAITING_UPSTREAM")
            supported=true
            event("PLAYER_ENTERING_WORLD")
            assert(status()=="ACTIVE" and enables==1)
            event("PLAYER_ENTERING_WORLD")
            assert(enables==1 and invalidations==0)
            api.SetPluginEnabled(handle,false)
            event("PLAYER_ENTERING_WORLD")
            assert(enables==1 and status()=="USER_DISABLED")
        """)

    def test_waiting_host_refreshes_when_it_signals_ready(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            supported=false
            assert(handshake())
            login()
            register()
            assert(status()=="WAITING_UPSTREAM")
            supported=true
            assert(api.Invalidate(handle,"host_ready"))
            assert(status()=="ACTIVE" and enables==1)
        """)

    def test_reentrant_and_retired_callbacks_cannot_duplicate_ownership(self):
        self.plugin()
        self.lua.execute("""
            assert(handshake())
            loaded.SampleHost=true
            login()
            register()
            assert(enables==1)
            local read=sources["sample.guide"].GetSnapshot
            assert(api.RetryPlugin(handle))
            assert(read({}).status~="ready" and reads==0)
            assert(api.UnregisterPlugin(handle))
            register()
            assert(api.GetPluginStatus(meta.id).generation>1)
        """)

    def test_prelogin_activation_preserves_registration_order(self):
        self.plugin()
        self.lua.execute("""
            local order={}
            adapter.OnEnable=function(ctx) order[#order+1]=ctx.id end
            loaded.SampleHost=true
            assert(handshake())
            for i=1,3 do
                meta.id="demo.guide"..i
                meta.logicalSourceId="guide:demo"..i
                register()
            end
            login()
            assert(table.concat(order,",")=="demo.guide1,demo.guide2,demo.guide3")
        """)

    def test_alias_locales_and_newer_settings_are_preserved(self):
        self.lua.execute("""
            assert(private.Locale("ptPT").empty==private.Locale("ptBR").empty)
            NextConnectDB={schema=2,plugins="future"}
            assert(handshake())
            login()
            assert(NextConnectDB.schema==2 and NextConnectDB.plugins=="future")
        """)

    def test_loading_is_not_loaded(self):
        self.plugin()
        self.lua.execute("""
            assert(handshake())
            C_AddOns.IsAddOnLoaded=function(name) return true,loaded[name] or false end
            login()
            register()
            assert(status()=="MISSING_HOST" and probes==0)
            event("ADDON_LOADED","SampleHost")
            assert(probes==1 and status()=="ACTIVE")
        """)

    def test_manager_noop_in_combat_and_source_statuses(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            assert(handshake())
            register()
            login()
            combat=true
            assert(api.SetPluginEnabled(handle,true))
            combat=false
            event("PLAYER_REGEN_ENABLED")
            assert(status()=="ACTIVE" and enables==1)
            function report(state)
                deliver("SOURCE_CHANGED",{sourceId=meta.id,status=state})
            end
            report("unsupported")
            assert(status()=="UNSUPPORTED")
            report("degraded")
            assert(status()=="DEGRADED")
            report("error");report("error");report("quarantined")
            assert(status()=="QUARANTINED" and api.GetPluginStatus(meta.id).failures==3)
        """)

    def test_target_filter_lifecycle_and_current_layout(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            meta.logicalSourceId="tracker:sample"
            meta.capabilities={"trackerOverlay"}
            local targets,old,ctx
            local calls={}
            local function note(s) calls[#calls+1]=s end
            adapter.OnEnable=function(c) ctx=c end
            adapter.IsCurrent=function() return true end
            adapter.GetRows=function() note("read");return {} end
            adapter.OnTargetsChanged=function() note("changed"); ctx.SyncRows() end
            adapter.OnCombatStart=function() note("enter") end
            adapter.OnCombatEnd=function() note("leave");ctx.SyncRows() end
            local service={
                Open=function(_,valid,id,fn) targets=fn; return {} end,
                Update=function() return true end,Close=function() end,
                HasTarget=function(id,ready) return id==17 and ready==true end
            }
            assert(api.RegisterEngine({api=engine,apiMajor=1,apiMinor=0,
                capabilities=engine.GetCapabilities(),overlays=service}))
            NextAPI=engine
            login()
            register()
            assert(ctx.HasTarget(17,true) and not ctx.HasTarget(17,false))
            calls={}
            targets()
            combat=true;event("PLAYER_REGEN_DISABLED")
            assert(not ctx.SyncRows())
            combat=false;event("PLAYER_REGEN_ENABLED")
            assert(table.concat(calls,",")=="changed,read,enter,leave,read",table.concat(calls,","))
            old=ctx
            assert(api.SetPluginEnabled(handle,false))
            calls={}
            targets()
            assert(#calls==0 and not old.HasTarget(17,true))
            assert(api.SetPluginEnabled(handle,true))
            assert(ctx~=old and ctx.HasTarget(17,true) and not old.HasTarget(17,true))
        """)

    def test_failed_combat_recovery_retries_the_layout_hook_before_reading(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            meta.logicalSourceId="tracker:sample"
            meta.capabilities={"trackerOverlay"}
            local paused,resumes,updates=false,0,0
            adapter.OnCombatStart=function() paused=true end
            adapter.OnCombatEnd=function()
                resumes=resumes+1
                if resumes==1 then error("host refreshing") end
                paused=false
            end
            adapter.IsCurrent=function() return true end
            adapter.GetRows=function()
                assert(not paused,"stale layout")
                return {{rowId="a",questID=7,x=90,y=150,size=16}}
            end
            local service={Open=function() return {} end,
                Update=function(_,rows) updates=#rows;return true end,Close=function() end}
            assert(api.RegisterEngine({api=engine,apiMajor=1,apiMinor=0,
                capabilities=engine.GetCapabilities(),overlays=service}))
            NextAPI=engine
            login()
            register()
            assert(updates==1)
            combat=true;event("PLAYER_REGEN_DISABLED")
            combat=false;event("PLAYER_REGEN_ENABLED")
            assert(updates==0 and status()=="ERROR" and resumes==1)
            flush()
            assert(updates==1 and status()=="ACTIVE" and resumes==2)
        """)

    def test_tracker_recovery_after_recycling_and_combat_is_bounded(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            meta.logicalSourceId="tracker:sample"
            meta.capabilities={"trackerOverlay"}
            local check, bad, reads = nil,false,0
            adapter.IsCurrent=function() return false end
            adapter.GetRows=function()
                reads=reads+1
                if bad then error("host") end
                return {}
            end
            local service={Open=function(_,valid) check=valid; return {} end,
                           Update=function() return true end,Close=function() end}
            assert(api.RegisterEngine({api=engine,apiMajor=1,apiMinor=0,
                capabilities=engine.GetCapabilities(),overlays=service}))
            NextAPI=engine
            login()
            register()
            local prior=reads
            assert(not check("a",1) and not check("a",1) and #timers==1 and prior==reads)
            flush()
            assert(reads==prior+1 and #timers==0)
            bad=true
            event("PLAYER_REGEN_ENABLED")
            assert(status()=="ERROR" and #timers==1)
            bad=false
            flush()
            assert(status()=="ACTIVE")
            bad=true
            event("PLAYER_REGEN_ENABLED")
            flush()
            assert(status()=="ERROR" and #timers==0)
            event("PLAYER_REGEN_ENABLED")
            assert(status()=="QUARANTINED" and disables==1)
            prior=reads
            flush()
            assert(prior==reads and #timers==0)
        """)

    def test_repeated_layout_errors_quarantine_and_cleanup(self):
        self.plugin()
        self.lua.execute("""
            loaded.SampleHost=true
            meta.logicalSourceId="tracker:sample"
            meta.capabilities={"trackerOverlay"}
            adapter.IsCurrent=function() return true end
            local bad=false
            adapter.GetRows=function()
                if bad then error("host") end
                return {}
            end
            local closed=0
            local service={Open=function() return {} end, Update=function() return true end,
                           Close=function() closed=closed+1 end}
            assert(api.RegisterEngine({api=engine,apiMajor=1,apiMinor=0,
                capabilities=engine.GetCapabilities(),overlays=service}))
            NextAPI=engine
            login()
            register()
            bad=true
            assert(not context.SyncRows() and status()=="ERROR")
            assert(not context.SyncRows())
            assert(not context.SyncRows() and status()=="QUARANTINED" and closed==1)
            assert(disables==1 and not context.SyncRows())
            bad=false
            assert(api.RetryPlugin(handle) and status()=="ACTIVE")
        """)

    def test_inventory_includes_installed_disabled_and_muted_hosts_without_writes(self):
        self.lua.execute("""
            local installed={Questie=true,NextQuestie=true, RXPGuides=true, Polestar=true,
                NextPolestar=true, RareScanner=true, NextRareScanner=true, AddonGazette=true, QuestieDB=true,
                WoWPro=true, WoWPro_Leveling=true, DaylightUI=true, DaylightUI_Quests=true}
            C_AddOns.DoesAddOnExist=function(n) return installed[n]==true end
            UnitGUID=function(u) assert(u=="player"); return "Player-1" end
            C_AddOns.GetAddOnEnableState=function(n,who)
                assert(who=="Player-1")
                return n=="NextQuestie" and 0 or 2
            end
            loaded.RXPGuides=true
            assert(type(private.GetIntegrationInventory)=="function" and not private.GetIntegrationInventory())
            assert(handshake());login()
            SlashCmdList.NEXTCONNECT("mute RestedXP")
            local before=#messages
            private.byId["jacknine.next.rarescanner"]={state="ACTIVE"}
            local rows=private.GetIntegrationInventory()
            assert(#rows==8)
            local byTitle={}
            for _,r in ipairs(rows) do assert(not byTitle[r.title]); byTitle[r.title]=r.status end
            assert(byTitle.Questie=="disabled")
            assert(byTitle.RestedXP=="missing" and byTitle.Polestar=="installed")
            assert(byTitle.RareScanner=="active" and byTitle["WoW-Pro Guides"]=="missing")
            assert(byTitle.DaylightUI=="missing" and byTitle["Addon Gazette"]=="builtin")
            assert(byTitle.QuestieDB=="builtin")
            assert(#messages==before and NextConnectDB.hints.RXPGuides=="muted")
            rows[1].title="modified"
            assert(private.GetIntegrationInventory()[1].title~="modified")
            combat=true;assert(not private.GetIntegrationInventory())
        """)

    def test_inventory_no_false_downloads_with_missing_api_unreadable_values_or_other_flavors(self):
        self.lua.execute("""
            loaded.Questie=true
            assert(handshake());login()
            local function status()
                local rows=assert(private.GetIntegrationInventory())
                assert(#rows==1 and rows[1].title=="Questie")
                return rows[1].status
            end
            assert(status()=="unknown")
            C_AddOns.DoesAddOnExist=function() error("unknown") end
            assert(status()=="unknown")
            C_AddOns.DoesAddOnExist=function(n) return n=="Questie" end
            assert(status()=="missing")
            GetBuildInfo=function() return "", "", "", 120107 end
            assert(status()=="unavailable")
            loaded.NextQuestie=true
            assert(status()=="unavailable")
            GetBuildInfo=function() return "", "", "", 11509 end
            assert(status()=="installed")
            private.byId["jacknine.next.questie"]={state="UNSUPPORTED",reason="INTERFACE"}
            assert(status()=="unavailable")
            private.byId["jacknine.next.questie"]={state="USER_DISABLED"}
            assert(status()=="disabled")
        """)

    def test_read_only_welcome_suggestions_match_downloadable_plugins(self):
        self.lua.execute("""
            loaded.Questie,loaded.RXPGuides,loaded.RareScanner=true,true,true
            loaded.WoWPro,loaded.WoWPro_Leveling=true,true
            C_AddOns.DoesAddOnExist=function(n) return n=="NextRareScanner" end
            assert(not private.GetSuggestedPlugins())
            assert(handshake());login()
            SlashCmdList.NEXTCONNECT("mute RestedXP")
            local before=#messages
            local titles=private.GetSuggestedPlugins()
            assert(#titles==2 and titles[1]=="Questie" and titles[2]=="WoW-Pro Guides")
            titles[1]="changed"
            assert(private.GetSuggestedPlugins()[1]=="Questie" and #messages==before)
            assert(NextConnectDB.hints.Questie=="seen" and NextConnectDB.hints.RXPGuides=="muted")
            combat=true; assert(not private.GetSuggestedPlugins()); combat=false
            GetBuildInfo=function() return "", "", "", 120107 end
            assert(#private.GetSuggestedPlugins()==0)
        """)

    def test_missing_plugins_once_per_account_only_after_handshake_and_login(self):
        self.lua.execute("""
            loaded.Questie,loaded.RXPGuides,loaded.NextRestedXP=true,true,true
            login(); assert(#messages==0)
            combat=true; assert(handshake()); flush(); assert(#messages==0)
            combat=false; event("PLAYER_REGEN_ENABLED"); flush()
            assert(#messages==1 and messages[1]:find("Next! for Questie",1,true))
            event("PLAYER_ENTERING_WORLD"); event("PLAYER_REGEN_ENABLED")
            event("ADDON_LOADED","Questie"); flush(); assert(#messages==1)
            event("ADDON_LOADED","WoWPro_Leveling"); event("ADDON_LOADED","WoWPro"); flush()
            assert(#messages==2 and messages[2]:find("Next! for WoW-Pro Guides",1,true))
            assert(NextConnectDB.hints.Questie=="seen" and NextConnectDB.hints.WoWPro=="seen")
        """)

    def test_silence_per_host_and_ignore_disabled_plugins_and_unknown_hints(self):
        self.lua.execute("""
            NextConnectDB={schema=1,plugins={},hints={Questie="seen"}}
            loaded.Questie=true
            assert(handshake()); login(); assert(#messages==0)
            SlashCmdList.NEXTCONNECT("mute RXPGuides")
            assert(NextConnectDB.hints.RXPGuides=="muted")
            local before=#messages
            event("ADDON_LOADED","RXPGuides"); flush()
            assert(#messages==before)
            SlashCmdList.NEXTCONNECT("unmute RestedXP")
            assert(NextConnectDB.hints.RXPGuides==nil)
            C_AddOns.DoesAddOnExist=function(n) return n=="NextRareScanner" end
            before=#messages
            event("ADDON_LOADED","RareScanner"); flush()
            assert(#messages==before)
            combat=true; event("ADDON_LOADED","FlareUI"); flush(); assert(#messages==before)
            combat=false; event("PLAYER_REGEN_ENABLED"); flush(); assert(#messages==before+1)
            assert(NextConnectDB.hints.Questie=="seen")
        """)

    def test_suggestions_cover_eighteen_hosts_and_skip_unavailable_or_nonfinal_data(self):
        self.lua.execute("""
            C_AddOns.IsAddOnLoaded=function(n) return true,false end
            assert(handshake()); login(); assert(#messages==0)
            C_AddOns.IsAddOnLoaded=function(n) return true,not n:match("^Next") end
            for _,name in ipairs({"Questie","OpenXP","RXPGuides","WoWPro","DaylightUI","WoWPro_Leveling",
               "ItemTree","Polestar","RareScanner","SilverDragon","FlareUI","QuestonForever",
               "OneMoreQuest","DaylightUI_Quests","Bartender4","ShortestPathForever","FollowTheArrow",
               "AdventureGuideForever","EllesmereUIQuestTracker","Guidelime","QuestieDB","AddonGazette"}) do
                event("ADDON_LOADED",name)
            end
            flush(); assert(#messages==18)
        """)

    def test_no_hints_before_start_for_newer_settings_or_unsupported_flavors(self):
        self.lua.execute("""
            loaded.Questie=true
            GetBuildInfo=function() return "", "", "", 120107 end
            assert(handshake());login()
            assert(#messages==0)
            GetBuildInfo=function() return "", "", "", 16001 end
            NextConnectDB={schema=2,plugins="future"}
            event("ADDON_LOADED","NextConnect");event("ADDON_LOADED","Questie")
            assert(not NextConnectDB.hints and NextConnectDB.plugins=="future" and #messages==0)
        """)

    def test_inventory_chat_and_downloads_use_the_same_client_set(self):
        self.lua.execute("""
            local clients = {[11509]=9, [20506]=7, [50504]=7, [16001]=18, [120107]=6, [99999]=0}
            C_AddOns.IsAddOnLoaded=function(n) return true, not n:match("^Next") end
            C_AddOns.DoesAddOnExist=function(n) return not n:match("^Next") end
            assert(handshake());login()
            for pin,expected in pairs(clients) do
                GetBuildInfo=function() return "", "", "", pin end
                local hints=private.GetSuggestedPlugins() or {}
                local missing={}
                for _,row in ipairs(private.GetIntegrationInventory()) do
                    if row.status=="missing" then missing[row.title]=true end
                end
                assert(#hints==expected, pin)
                for _,title in ipairs(hints) do assert(missing[title]); missing[title]=nil end
                assert(not next(missing))
            end
            GetBuildInfo=function() error("unknown client") end
            assert(not private.GetSuggestedPlugins())
            for _,row in ipairs(private.GetIntegrationInventory()) do
                assert(row.status=="builtin" or row.status=="unavailable")
            end
        """)
