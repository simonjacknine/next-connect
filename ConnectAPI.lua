local _, NS = ...
if _G.NextConnectAPI ~= nil then return end

function NS.api.GetAPIVersion() return 1, 0 end
function NS.api.GetCapabilities() return NS.Capabilities() end
function NS.api.GetEngineStatus() return NS.state end

_G.NextConnectAPI = NS.api
local events = CreateFrame("Frame")
for _, event in ipairs({"ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_LOGOUT"}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", NS.OnEvent)

if not SlashCmdList.NEXTCONNECT then
    SLASH_NEXTCONNECT1 = "/nextconnect"
    SlashCmdList.NEXTCONNECT = NS.Command
end
