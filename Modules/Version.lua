-- Version check: print the version at login, and say once if another player has a newer one.
-- Every addon message carries the sender's version (see Core/Chat.lua), so any message counts.
-- On login (guild + group) and on joining a group we send VQ; players with a newer version
-- whisper back VR, so an outdated player hears about it even if nobody probes anything.
local _, ns = ...
local BRT = ns.BRT
local Print, GroupChannel = ns.Print, ns.GroupChannel
local SendComm, CommMsg = ns.SendComm, ns.CommMsg
local DB
ns.OnLoad(function(db) DB = db end)

local VERSION = ns.VERSION

-- "1.2.0" / "1.2" / "1.2.0-beta" / "1.2.0-3-gabc1234" -> { 1, 2, 0 }, isPrerelease.
-- A suffix starting with a letter (-beta, -alpha) is a prerelease; "-3-gabc1234" (a build after a
-- tag) counts as that release. Returns nil for "dev" or anything unrecognised.
local function ParseVersion(v)
    if type(v) ~= "string" then return nil end
    local a, b, c, rest = v:match("^(%d+)%.(%d+)%.?(%d*)(.*)$")
    if not a then return nil end
    return { tonumber(a), tonumber(b), tonumber(c) or 0 }, rest:find("^%-%a") ~= nil
end

-- True when someone running `have` should update to `seen`: seen is newer, and it's a full
-- release unless `have` is a prerelease too (people on stable builds aren't pushed to betas).
local function IsOutdated(have, seen)
    local h, hPre = ParseVersion(have)
    local s, sPre = ParseVersion(seen)
    if not (h and s) then return false end
    if sPre and not hPre then return false end
    for i = 1, 3 do
        if h[i] ~= s[i] then return s[i] > h[i] end
    end
    return hPre and not sPre
end

local warned = false
local function Warn(newer)
    if warned then return end
    warned = true
    Print(("|cffff5555A newer version is available:|r %s (you have %s). Please update."):format(newer, VERSION))
end

-- Called for every addon message with its sender's version.
function BRT:NoteVersion(version)
    if not IsOutdated(VERSION, version) then return end
    if not DB.newestVersion or IsOutdated(DB.newestVersion, version) then DB.newestVersion = version end
    Warn(version)
end

local answered = {}
function BRT:OnVersionQuery(version, sender)
    if answered[sender] or not IsOutdated(version, VERSION) then return end
    answered[sender] = true
    SendComm(CommMsg("VR", "-"), "WHISPER", sender)
end

local function Announce(chan)
    if chan then SendComm(CommMsg("VQ", "-"), chan) end
end

local wasGrouped
function BRT:OnLoginVersion()
    Print((VERSION == "dev" and "dev build" or "v" .. VERSION) .. " loaded. Type /brt to open.")
    -- Remembered from an earlier session; cleared once you've updated past it.
    if DB.newestVersion then
        if IsOutdated(VERSION, DB.newestVersion) then Warn(DB.newestVersion) else DB.newestVersion = nil end
    end
    wasGrouped = GroupChannel() ~= nil
    -- Guild chat isn't ready the instant you log in.
    C_Timer.After(10, function()
        if IsInGuild() then Announce("GUILD") end
        Announce(GroupChannel())
    end)
end

function BRT:OnGroupVersion()
    local chan = GroupChannel()
    if chan and not wasGrouped then Announce(chan) end
    wasGrouped = chan ~= nil
end

ns.ParseVersion = ParseVersion
ns.IsOutdated = IsOutdated
