-- Honk: says "Honk" in guild chat when Goose Guy comes online (Settings > Honk).
local _, ns = ...
local BRT = ns.BRT
local SendChat, NormName, IsGuildmate = ns.SendChat, ns.NormName, ns.IsGuildmate
local DB
ns.OnLoad(function(db) DB = db end)

local GOOSE = "Goose Guy"
local DELAY = 10    -- seconds: give him time to get through the loading screen so he sees it
local COOLDOWN = 60 -- seconds: one honk per login, even if he reconnects quickly

-- "|Hplayer:%s|h[%s]|h has come online." -> pattern capturing the name from the link.
local function BuildOnlinePattern()
    local p = ERR_FRIEND_ONLINE_SS or "|Hplayer:%s|h[%s]|h has come online."
    p = p:gsub("%%%d?%$?s", "\001")
    p = p:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    p = p:gsub("\001", "(.-)")
    return "^" .. p .. "$"
end
local ONLINE_PATTERN

local lastHonk
function BRT:OnHonkSystemMessage(msg)
    if not DB.honk or type(msg) ~= "string" then return end
    if issecretvalue and issecretvalue(msg) then return end
    ONLINE_PATTERN = ONLINE_PATTERN or BuildOnlinePattern()
    local name = msg:match(ONLINE_PATTERN)
    if not name or NormName(name) ~= NormName(GOOSE) then return end
    if not IsGuildmate(name) then return end -- the same message comes for friends
    local now = GetTime()
    if lastHonk and now - lastHonk < COOLDOWN then return end
    lastHonk = now
    C_Timer.After(DELAY, function()
        if DB.honk and IsInGuild() then pcall(SendChat, "Honk", "GUILD") end
    end)
end

ns.BuildOnlinePattern = BuildOnlinePattern
