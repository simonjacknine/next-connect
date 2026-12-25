"""Exercise the Settings canvas with the real Connect registry and Lua 5.1."""
from pathlib import Path
import unicodedata

import pytest
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
LOCALES = "deDE enUS esES esMX frFR itIT ptBR trTR ruRU zhCN zhTW jaJP koKR".split()


def width(text):
    """Simulated UI units, including wide glyphs. Never count UTF-8 bytes."""
    return sum(16 if unicodedata.east_asian_width(c) in "WF" else
               4 if c in " iIl.,·" else 10 if c in "WM" else 7.5 for c in text)


def manager(locale="enUS", count=18, height=568):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute((ROOT / "tests/client.lua").read_text())
    lua.globals().measure = width
    lua.execute("""
        local locale, height = ...
        function GetLocale() return locale end
        local widget=getmetatable(CreateFrame()).__index
        function widget:SetPoint(_,parent,_,x,y) self.x=x; self.y=-y end
        function widget:SetSize(w,h) self.width=w; self.height=h end
        function widget:GetWidth() return self.width or 665 end
        function widget:GetHeight() return self.height or height end
        function widget:SetWordWrap(value) self.wrap=value end
        function widget:SetMaxLines(value) self.lines=value end
        function widget:GetUnboundedStringWidth() return measure(self.text) end
        function widget:GetFontString() return self end
        function widget:GetUnboundedStringWidthForText(text) return measure(text)+(extra or 0) end
        function widget:EnableMouseWheel(value) self.wheel=value end
        function widget:EnableMouse(value) self.mouse=value end
        GameTooltip={}
        function GameTooltip:SetOwner(owner) self.owner=owner end
        function GameTooltip:IsOwned(owner) return self.owner==owner end
        function GameTooltip:SetText(text) self.text=text end
        function GameTooltip:AddLine(text) self.text=self.text.." "..text end
        function GameTooltip:Show() self.shown=true end
        function GameTooltip:Hide() self.shown=false; self.owner=nil end
        private={}
    """, locale, height)
    for name in (ROOT / "NextConnect.toc").read_text().splitlines():
        if name.endswith(".lua") and not name.startswith("#"):
            lua.execute((ROOT / name).read_text(), "NextConnect", lua.globals().private, name=name)
    lua.execute("""
        api=NextConnectAPI
        assert(handshake())
        login()
        local titles={"Adventure Guide Forever","Bartender4","DaylightUI","EllesmereUI","FlareUI",
            "Follow The Arrow","Guidelime","ItemTree","OneMoreQuest","OpenXP","Polestar","Questie",
            "Queston Forever","RareScanner","RestedXP","Shortest Path Forever","SilverDragon","WoW-Pro"}
        handles={}
        for i=1,... do
            local title=titles[i] or "Plugin "..i
            local host=i==4 and "EllesmereUIQuestTracker" or title:gsub("[ %-]","")
            handles[i]=assert(api.RegisterPlugin({
                id="example.p"..i,logicalSourceId="guide:test"..i,title=title,version="1.0.0",
                apiMajor=1,minApiMinor=0,upstream={host},capabilities={"targetSource"},
            },{IsAvailable=function() return true end, GetSnapshot=function()
                return {status="ready",revision=1,candidates={}}
            end}))
        end
        page:OnShow()
    """, count)
    return lua


@pytest.mark.parametrize("locale", LOCALES)
def test_all_eighteen_titles_states_and_actions_fit(locale):
    manager(locale).execute("""
        local L=private.L
        local states={"ACTIVE","USER_DISABLED","MISSING_HOST","UNSUPPORTED","PENDING_COMBAT",
            "ERROR","QUARANTINED","WAITING_UPSTREAM","WAITING_LOGIN","WAITING_CORE","INCOMPATIBLE"}
        assert(#page.rows>=18 and page.rows[18].handle==handles[18], "missing rows on full canvas")
        assert(not page.forward.shown and not page.back.shown)
        local function fits(field, left, top, padding)
            assert(field.shown~=false and field.x>=left and field.y>=top)
            assert(field.x+field.width<=page:GetWidth() and field.y+field.height<=page:GetHeight())
            assert(measure(field.text)+padding<=field.width,field.text)
        end
        for pass=1,#states do
            for i,p in ipairs(private.plugins) do
                p.state=states[(i+pass-2)%#states+1]
                p.hostVersion="v2026.12.10.A"
            end
            private.Render()
            local top=page.status.y+page.status.height
            for i=1,18 do
                local r,p=page.rows[i],private.plugins[i]
                assert(r.handle==handles[i] and r.title.text:find(p.title,1,true)==1)
                assert(r.detail.text~="" and r.toggle.text==L.disable and r.retry.text==L.retry)
                fits(r.title,0,top,0)
                fits(r.detail,r.title.x+r.title.width,top,0)
                fits(r.toggle,r.detail.x+r.detail.width,top,16)
                fits(r.retry,r.toggle.x+r.toggle.width,top,16)
                top=r.toggle.y+r.toggle.height
            end
        end
        local last=page.rows[18]
        last.toggle:OnClick()
        assert(last.toggle.text==L.enable and measure(L.enable)+16<=last.toggle.width)
        assert(not api.GetPluginStatus("example.p18").enabled and api.GetPluginStatus("example.p17").enabled)
    """)


def test_paging_clamps_at_both_ends_and_after_removal_or_resize():
    manager(count=32, height=230).execute("""
        assert(page.wheel and page.OnMouseWheel)
        page:OnMouseWheel(1)
        assert(page.rows[1].handle==handles[1] and not page.back.enabled)
        local seen={}
        for i=1,40 do
            for _,r in ipairs(page.rows) do
                if r.handle then
                    seen[r.handle]=true
                    assert(r.toggle.y+r.toggle.height<=page:GetHeight())
                else
                    assert(not r.toggle.shown and not r.retry.shown)
                end
            end
            page:OnMouseWheel(-1)
        end
        for _,h in ipairs(handles) do assert(seen[h]) end
        assert(not page.forward.enabled and page.back.enabled)
        for i=32,19,-1 do assert(api.UnregisterPlugin(handles[i])) end
        page.height=601
        page:OnSizeChanged(665,601)
        assert(page.rows[1].handle==handles[1] and page.rows[18].handle==handles[18])
        assert(not page.forward.shown and not page.back.shown)
        page.height=230
        page:OnSizeChanged(665,230)
        assert(page.forward.enabled and page.forward.shown)
        page.forward:OnClick()
        local first=page.rows[1].handle
        assert(first~=handles[1])
        combat=true
        page.forward:OnClick()
        page:OnMouseWheel(-1)
        combat=false
        event("PLAYER_REGEN_ENABLED")
        assert(page.rows[1].handle==first)
        page.back:OnClick()
        assert(page.rows[1].handle==handles[1])
    """)


def test_metadata_on_hover_survives_reuse_and_never_steals_another_tooltip():
    manager(height=230).execute("""
        local p=private.plugins[1]
        p.title=string.rep("Ä",40)
        p.hostVersion=string.rep("9",40)
        private.Render()
        local row=page.rows[1]
        assert(row.title.wrap==false and row.detail.wrap==false)
        row.info:OnEnter()
        assert(GameTooltip.shown and GameTooltip.text:find(p.title,1,true))
        assert(GameTooltip.text:find(p.hosts[1],1,true) and GameTooltip.text:find(p.hostVersion,1,true))
        page:OnMouseWheel(-1)
        assert(not GameTooltip.shown or not GameTooltip.text:find(p.title,1,true))
        GameTooltip.owner=page
        GameTooltip.shown=true
        row.info:OnLeave()
        assert(GameTooltip.shown)
    """)


def test_turkish_disable_is_an_action():
    manager("trTR", 1).execute("assert(private.L.disable~=private.L.disabled)")


def test_measured_button_width_includes_both_toggle_states_and_retry():
    manager("trTR").execute("""
        extra=19
        page:OnShow()
        local r=page.rows[1]
        assert(r.toggle.width>=math.max(measure(private.L.enable),measure(private.L.disable))+extra+16)
        assert(r.retry.width>=measure(private.L.retry)+extra+16)
        assert(r.detail.x+r.detail.width<=r.toggle.x and r.retry.x+r.retry.width<=page:GetWidth())
    """)


def test_retry_after_paging_uses_the_displayed_handle():
    manager(height=230).execute("""
        page.forward:OnClick()
        local row=page.rows[1]
        local plugin=private.Owner(row.handle)
        assert(plugin==private.plugins[7] and row.retry.enabled)
        loaded[plugin.hosts[1]]=true
        row.retry:OnClick()
        assert(plugin.state=="ACTIVE" and not row.retry.enabled)
        assert(private.plugins[1].state=="MISSING_HOST")
    """)
