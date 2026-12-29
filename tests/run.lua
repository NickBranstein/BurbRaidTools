-- Test runner: `luajit tests/run.lua` from the repo root (or `make test`).
-- Loads the addon against tests/wow_stub.lua, then runs smoke tests (build every window,
-- run every slash command) and unit tests for the logic that doesn't need the game.
package.path = "./tests/?.lua;" .. package.path
local stub = require("wow_stub")
local S = stub.state
local function say(s) io.write(s, "\n") end

local passed, failed = 0, 0
local function test(name, fn)
    stub.sent, stub.printed = {}, {}
    S.inGroup, S.inRaid, S.leader, S.assist = false, false, false, false
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        say("FAIL " .. name .. "\n  " .. tostring(err):gsub("\n", "\n  "))
    end
end
local function eq(a, b, msg)
    if a ~= b then error(("%s: expected %s, got %s"):format(msg or "eq", tostring(b), tostring(a)), 2) end
end
local function sentText()
    local t = {}
    for _, s in ipairs(stub.sent) do t[#t + 1] = s[1] end
    return table.concat(t, "\n")
end

------------------------------------------------------------------------
-- Load
------------------------------------------------------------------------
local ns, files, meta = stub.LoadAddon(".", "BurbRaidTools")
local BRT = ns.BRT

test("every TOC file exists and loads", function()
    assert(#files > 0, "no files in TOC")
    for _, f in ipairs(files) do assert(io.open(f), "missing " .. f):close() end
end)

test("every Lua file in the addon folders is listed in the TOC", function()
    local listed = {}
    for _, f in ipairs(files) do listed[f] = true end
    local p = io.popen("find Core Data Modules UI -name '*.lua'")
    for f in p:lines() do assert(listed[f], f .. " is not in the TOC (WoW won't load it)") end
    p:close()
end)

test("only the intended globals are set", function()
    local allowed = {
        BurbRaidTools = true, BurbRaidTools_OnAddonCompartmentClick = true,
        SLASH_BURBRAIDTOOLS1 = true, SLASH_BURBRAIDTOOLS2 = true,
    }
    for k in pairs(_G) do
        if type(k) == "string" and k:match("^BurbRaidTools") and not allowed[k] then
            -- named frames and fonts are fine; anything else is a leaked global
            local v = _G[k]
            assert(type(v) == "table" and v.__kind, "unexpected global " .. k)
        end
    end
end)

test("login builds every window", function()
    stub.FireEvent(BRT, "ADDON_LOADED", "BurbRaidTools")
    stub.FireEvent(BRT, "PLAYER_LOGIN")
    stub.FireEvent(BRT, "PLAYER_ENTERING_WORLD")
end)
if failed > 0 then say("Login failed; skipping the rest.") os.exit(1) end
local DB = BurbRaidToolsDB

------------------------------------------------------------------------
-- Versioning
------------------------------------------------------------------------
-- Built in two halves so the packager can't replace it if this file is ever packaged.
local VERSION_TOKEN = "@" .. "project-version" .. "@"

test("TOC version is the packager token", function()
    eq(meta.Version, VERSION_TOKEN, "## Version")
end)

-- Loads Core/Core.lua on its own with a given "## Version" value; returns ns.VERSION.
local function VersionFor(tocValue)
    local savedMeta, savedBRT = stub.meta, _G.BurbRaidTools
    stub.meta = { Version = tocValue }
    local coreNs = {}
    assert(loadfile("Core/Core.lua"))("BurbRaidTools", coreNs)
    stub.meta, _G.BurbRaidTools = savedMeta, savedBRT
    return coreNs.VERSION
end

test("saved settings: schema version and migrations", function()
    eq(DB.schema, ns.SCHEMA, "login sets the current schema")
    local M = ns.MigrateDB
    local fresh = {} M(fresh, 3, {}) eq(fresh.schema, 3, "new install starts current")

    local ran = {}
    local migrations = {
        [2] = function(db) table.insert(ran, 2) db.newName, db.oldName = db.oldName, nil end,
        [3] = function() table.insert(ran, 3) end,
    }
    local old = { oldName = "x" } -- saved before versioning = layout 1
    M(old, 3, migrations)
    eq(table.concat(ran, ","), "2,3", "runs each step in order") eq(old.newName, "x") eq(old.schema, 3)

    ran = {}
    local mid = { schema = 2 } M(mid, 3, migrations)
    eq(table.concat(ran, ","), "3", "only the steps it hasn't had")
    M(mid, 3, migrations) eq(#ran, 1, "never twice")

    local newer = { schema = 5 } M(newer, 3, migrations)
    eq(newer.schema, 5, "a downgrade doesn't lower it") eq(#ran, 1, "and runs nothing")
end)

test("reset all settings: asks first, then wipes, reloads and starts from defaults", function()
    DB.theme, DB.messages[1].text = "forever", "changed"
    stub.popup, stub.reloaded = nil, nil
    SlashCmdList.BURBRAIDTOOLS("reset")
    eq(stub.popup, "BURBRAIDTOOLS_RESET", "confirmation shown")
    eq(stub.reloaded, nil, "nothing happens before confirming")
    eq(DB.theme, "forever", "still set before confirming")

    StaticPopupDialogs.BURBRAIDTOOLS_RESET.OnAccept()
    eq(next(BurbRaidToolsDB), nil, "saved settings wiped")
    eq(stub.reloaded, true, "UI reloaded")

    ns.InitDB() -- what the reload does
    eq(DB, BurbRaidToolsDB, "same table")
    eq(DB.theme, "modern", "default theme back")
    assert(DB.messages[1].text ~= "changed", "default messages back")
    eq(DB.schema, ns.SCHEMA, "current schema")
end)

test("migration 2: vertical marker bar becomes a column count", function()
    local function Migrated(vertical)
        local db = { bar = { markersVertical = vertical }, markerBar = { point = "TOP", x = 1, y = 2 } }
        ns.MigrateDB(db)
        return db
    end
    local v, h = Migrated(true), Migrated(false)
    eq(v.markerBar.cols, 1, "vertical -> one column") eq(h.markerBar.cols, 9, "horizontal -> one row")
    eq(v.bar.markersVertical, nil, "old key removed") eq(v.markerBar.point, "TOP", "position kept")
    eq(v.schema, 2)
    local noMarkerBar = { bar = { markersVertical = true } } ns.MigrateDB(noMarkerBar)
    eq(noMarkerBar.markerBar.cols, 1, "works without a saved marker bar")
    local untouched = { bar = {} } ns.MigrateDB(untouched)
    eq(untouched.markerBar, nil, "nothing to migrate")
end)

test("unpackaged builds show dev; packaged builds show the tag", function()
    eq(ns.VERSION, "dev", "loaded from the repo")
    eq(VersionFor(nil), "dev", "no version")
    eq(VersionFor("1.0.0"), "1.0.0", "tag")
    eq(VersionFor("1.1.0-beta"), "1.1.0-beta", "beta tag")
    eq(VersionFor("1.0.0-3-gabc1234"), "1.0.0-3-gabc1234", "untagged commit after a tag")
end)

test("changelog versions are unique, newest first, without a leading v", function()
    local seen = {}
    for i, e in ipairs(ns.CHANGELOG) do
        assert(type(e.version) == "string" and e.version ~= "", "entry " .. i .. " has no version")
        assert(not e.version:find("^v"), e.version .. ": write versions as the tag, without a leading v")
        assert(not seen[e.version], "duplicate changelog version " .. e.version)
        local sections = ns.ChangelogSections(e)
        assert(#sections > 0, e.version .. " has no notes")
        for _, sec in ipairs(sections) do assert(#sec[2] > 0, e.version .. ": " .. sec[1] .. " is empty") end
        seen[e.version] = true
    end
end)

-- On a tagged commit (a release), the tag must have a changelog entry at the top.
test("release tag matches the top changelog entry", function()
    local p = io.popen("git describe --tags --exact-match 2>/dev/null")
    local tag = p:read("*l")
    p:close()
    if not tag or tag == "" then return end -- not a release commit
    local st = io.popen("git status --porcelain --untracked-files=no")
    local dirty = st:read("*a") ~= ""
    st:close()
    if dirty then return end -- work in progress on top of a release (a release build is a clean checkout)
    eq(ns.CHANGELOG[1].version, tag, "CHANGELOG[1].version for tag " .. tag)
end)

test("CHANGELOG.md is up to date (run `make changelog`)", function()
    local gen = io.popen("luajit scripts/changelog.lua")
    local want = gen:read("*a")
    gen:close()
    local f = assert(io.open("CHANGELOG.md"), "CHANGELOG.md missing")
    local have = f:read("*a")
    f:close()
    assert(have == want, "CHANGELOG.md differs from Data/Changelog.lua - run `make changelog`")
end)

local function RunNotes(args)
    local p = io.popen("luajit scripts/changelog.lua --notes " .. args .. " 2>/dev/null; echo \"EXIT=$?\"")
    local out = p:read("*a")
    p:close()
    local body, code = out:match("^(.-)EXIT=(%d+)%s*$")
    return body, tonumber(code)
end

test("release notes cover exactly one version", function()
    local top = ns.CHANGELOG[1]
    for _, args in ipairs({ "", top.version }) do
        local body, code = RunNotes(args)
        eq(code, 0, "exit code for --notes " .. args)
        local _, headings = ("\n" .. body):gsub("\n## ", "")
        eq(headings, 1, "version headings in notes")
        assert(body:find("## Burb Raid Tools " .. top.version, 1, true), body)
        for _, sec in ipairs(ns.ChangelogSections(top)) do
            assert(body:find("### " .. sec[1], 1, true), "missing section: " .. sec[1])
            for _, line in ipairs(sec[2]) do assert(body:find("- " .. line, 1, true), "missing note: " .. line) end
        end
        for i = 2, #ns.CHANGELOG do
            assert(not body:find(ns.CHANGELOG[i].version, 1, true), "older version in notes: " .. ns.CHANGELOG[i].version)
        end
    end
end)

test("release notes fail for a version with no changelog entry", function()
    local _, code = RunNotes("9.9.9")
    eq(code, 1, "exit code")
end)

------------------------------------------------------------------------
-- Saved variables
------------------------------------------------------------------------
test("defaults are filled in", function()
    eq(DB.pullSec, 10)
    eq(DB.bar.show.markers, true)
    eq(#DB.messages, 2, "default messages")
end)

test("existing settings survive and missing ones are added", function()
    local saved = { pullSec = 15, bar = { scale = 1.5 }, messages = {} }
    ns.CopyDefaults(ns.DEFAULTS, saved)
    eq(saved.pullSec, 15)
    eq(saved.bar.scale, 1.5)
    eq(saved.bar.locked, false)
    eq(#saved.messages, 0, "user deleted all messages")
end)

------------------------------------------------------------------------
-- Smoke: windows, tooltips, slash commands
------------------------------------------------------------------------
test("main window tabs open", function()
    for _, tab in ipairs({ "messages", "rolls", "timers", "settings", "features", "changelog" }) do
        BRT:ToggleMain(tab)
        eq(BRT.currentTab, tab)
    end
end)

test("every frame's OnShow / OnEnter / OnLeave runs", function()
    BRT:ToggleGroups("preview")
    for _, f in ipairs(stub.frames) do
        f:Fire("OnShow")
        f:Fire("OnEnter")
        f:Fire("OnLeave")
    end
end)

test("both themes and accents apply", function()
    for _, theme in ipairs({ "forever", "modern" }) do
        DB.theme = theme
        for _, a in ipairs(ns.ACCENTS) do DB.accent = a.key BRT:ApplyTheme() end
    end
end)

test("quick bar lays out in every mode", function()
    S.inGroup, S.leader = true, true
    for _, vertical in ipairs({ false, true }) do
        for _, sep in ipairs({ false, true }) do
            for _, locked in ipairs({ false, true }) do
                DB.bar.vertical, DB.bar.markersSeparate, DB.bar.locked = vertical, sep, locked
                BRT:LayoutBar()
            end
        end
    end
    S.inGroup, S.leader = false, false
end)

test("every slash command runs", function()
    S.inGroup, S.inRaid, S.leader = true, true, true
    local cmds = { "", "", "help", "options", "bar", "bar", "lock", "lock", "raidonly", "raidonly", "minimap", "minimap",
        "theme", "theme", "groups", "groups preview", "ml Thorgrim", "hs", "totems", "talents", "rc",
        "pull", "pull 5", "cancelpull", "break 5", "cancelbreak", "roll Sword", "endroll",
        "roll", "cancelroll", "send Discord", "send nope", "nonsense" }
    for _, c in ipairs(cmds) do SlashCmdList.BURBRAIDTOOLS(c) end
    stub.flushTimers()
    S.inGroup, S.inRaid, S.leader = false, false, false
end)

test("options panel: registered, opens from /brt options, buttons open our windows", function()
    eq(#stub.settingsCategories, 1, "registered once")
    local cat = stub.settingsCategories[1]
    eq(cat.name, "Burb Raid Tools")
    SlashCmdList.BURBRAIDTOOLS("options")
    eq(stub.openedCategory, "Burb Raid Tools", "/brt options")

    ns.main:Hide()
    local clicked = 0
    for _, f in ipairs(stub.frames) do
        if f.__kind == "Button" and f.__text == "Open Settings" then
            f:Fire("OnClick")
            clicked = clicked + 1
        end
    end
    eq(clicked, 1, "Open Settings button")
    assert(ns.main:IsShown(), "main window opened")
    eq(BRT.currentTab, "settings", "on the Settings tab")
    BRT:OpenMain("settings")
    assert(ns.main:IsShown(), "OpenMain never hides")
    ns.main:Hide()
end)

test("marker bar: lays out at any column count, and dragging the corner sets the columns", function()
    local mb = _G.BurbRaidToolsMarkerBar
    DB.bar.markersSeparate, DB.bar.show.markers, DB.bar.locked = true, true, false
    for _, cols in ipairs({ 1, 2, 3, 4, 9, 0, 99 }) do
        DB.markerBar.cols = cols
        BRT:LayoutBar()
    end
    DB.bar.locked = true BRT:LayoutBar()
    mb.resizer:Fire("OnMouseDown", "LeftButton")
    eq(mb.userSizing, nil, "locked: no resizing")
    DB.bar.locked = false BRT:LayoutBar()

    DB.markerBar.cols = 9
    mb.resizer:Fire("OnMouseDown", "LeftButton")
    assert(mb.userSizing, "resize started")
    mb:Fire("OnSizeChanged", 100, 60) -- live preview
    mb.resizer:Fire("OnMouseUp", "LeftButton")
    eq(mb.userSizing, false, "resize ended")
    eq(DB.markerBar.cols, 4, "100 wide fits 4 columns")
    eq(DB.markerBar.point, "TOPLEFT", "position saved from the top-left")
    DB.bar.markersSeparate, DB.markerBar.cols = false, 9
    BRT:LayoutBar()
end)

test("auto-promote: party members on the list are promoted when the party becomes a raid", function()
    local roster = { { "Burb Tester", 2 }, { "Thorgrim Stone", 0 }, { "Mira Vale", 0 }, { "Kael Dusk", 1 } }
    local savedInfo, savedNum = GetRaidRosterInfo, GetNumGroupMembers
    _G.GetRaidRosterInfo = function(i) local r = roster[i] if r then return r[1], r[2] end end
    _G.GetNumGroupMembers = function() return #roster end
    local promoted = {}
    _G.PromoteToAssistant = function(unit) table.insert(promoted, unit) end
    DB.autoPromote.enabled, DB.autoPromote.names = true, "Thorgrim Stone\nKael\nNobody Here"
    S.inGroup, S.leader = true, true

    -- Still a party: nothing to promote (parties have no assists).
    S.inRaid = false
    stub.FireEvent(BRT, "GROUP_ROSTER_UPDATE")
    stub.flushTimers()
    eq(#promoted, 0, "party")

    -- Converted to a raid: the roster update promotes listed members who aren't assist yet.
    S.inRaid = true
    stub.FireEvent(BRT, "GROUP_ROSTER_UPDATE")
    stub.flushTimers()
    eq(table.concat(promoted, ","), "raid2", "Thorgrim promoted; Kael already assist; Mira not listed")

    _G.GetRaidRosterInfo, _G.GetNumGroupMembers, _G.PromoteToAssistant = savedInfo, savedNum, nil
    DB.autoPromote.enabled, DB.autoPromote.names = false, ""
    S.inGroup, S.inRaid, S.leader = false, false, false
end)

test("raid groups preview: plan, move, swap, apply, totems", function()
    BRT:ToggleGroups("preview")
    local G = ns.G
    assert(#G.members == 38, "preview roster size " .. #G.members)
    G.plan = {}
    ns.MovePlayer(G.members[1], 8)
    ns.SwapPlayers(G.members[2], G.members[10])
    assert(ns.PendingMoves() > 0, "pending moves")
    ns.ApplyPlan()
    eq(ns.PendingMoves(), 0, "after apply")
    ns.AutoSuggestTotems()
    ns.PostTotems()
    ns.WhisperTotems()
    BRT:ProbeHealthstones(true)
    stub.flushTimers()
    BRT:ToggleGroups("live")
end)

------------------------------------------------------------------------
-- Chat
------------------------------------------------------------------------
test("addon messages use KIND|nonce|version|payload and round-trip", function()
    local P, them = ns.COMM_PREFIX, "Other-Realm"
    ns.G.preview = false
    S.inGroup, S.now = true, (S.now or 0) + 100
    stub.addonSent = {}

    -- Queries carry the header and go to the group.
    BRT:ProbeHealthstones(true)
    BRT:ProbeTalents(true)
    eq(#stub.addonSent, 2, "queries sent")
    local hq, tq = stub.addonSent[1], stub.addonSent[2]
    eq(hq[1], P, "prefix")
    local hNonce = hq[2]:match("^HQ|(%d+)|dev$")
    local tNonce = tq[2]:match("^TQ|(%d+)|dev$")
    assert(hNonce, "healthstone query: " .. hq[2])
    assert(tNonce, "talent query: " .. tq[2])
    eq(hq[3], "PARTY", "query channel")

    -- Answering someone else's queries: a whisper with the same header, once per nonce.
    stub.addonSent = {}
    BRT:OnAddonMessage(P, "HQ|123|1.2.0", "PARTY", them)
    BRT:OnAddonMessage(P, "HQ|123|1.2.0", "PARTY", them)
    BRT:OnAddonMessage(P, "TQ|456|1.2.0", "PARTY", them)
    eq(#stub.addonSent, 2, "one reply per query")
    assert(stub.addonSent[1][2]:match("^HR|123|dev|%d+$"), stub.addonSent[1][2])
    assert(stub.addonSent[2][2]:match("^TR|456|dev|"), stub.addonSent[2][2])
    eq(stub.addonSent[1][3], "WHISPER", "reply channel")
    eq(stub.addonSent[1][4], them, "reply target")

    -- Our own queries echoed back are not answered.
    stub.addonSent = {}
    BRT:OnAddonMessage(P, hq[2], "PARTY", ns.UnitFullName("player"))
    eq(#stub.addonSent, 0, "no reply to self")

    -- Replies: matching nonce is stored; stale nonce dropped; extra trailing fields ignored.
    BRT:OnAddonMessage(P, "HR|" .. hNonce .. "|1.3.0|2|future", "WHISPER", them)
    eq(ns.HS.results[them].count, 2, "healthstone count")
    BRT:OnAddonMessage(P, "TR|000000|1.3.0|stale", "WHISPER", them)
    assert(not DB.reportedTalents[them], "stale talent reply stored")
    BRT:OnAddonMessage(P, "TR|" .. tNonce .. "|1.3.0|a,b|future", "WHISPER", them)
    assert(DB.reportedTalents[them].a and DB.reportedTalents[them].b, "talent flags")

    -- Unknown kinds, old-format and malformed messages are ignored without errors.
    BRT:OnAddonMessage(P, "ZZ|1|9.9.9|x", "PARTY", "Someone-Else")
    BRT:OnAddonMessage(P, "Q1|123", "PARTY", "Someone-Else")
    BRT:OnAddonMessage(P, "HQ", "PARTY", "Someone-Else")
    stub.flushTimers()
end)

test("version comparison", function()
    local P = ns.ParseVersion
    local v, pre = P("1.2.3")
    eq(v[1] .. "." .. v[2] .. "." .. v[3], "1.2.3") eq(pre, false)
    v, pre = P("1.2-beta") eq(v[3], 0) eq(pre, true)
    _, pre = P("1.2.0-3-gabc1234") eq(pre, false, "build after a tag")
    eq(P("dev"), nil) eq(P(nil), nil)

    local O = ns.IsOutdated
    eq(O("1.0.0", "1.0.1"), true, "patch")
    eq(O("1.9.0", "1.10.0"), true, "numeric, not string, compare")
    eq(O("1.1.0", "1.0.9"), false, "older seen")
    eq(O("1.0.0", "1.0.0"), false, "same")
    eq(O("1.1.0-beta", "1.1.0"), true, "beta -> its release")
    eq(O("1.0.0", "1.1.0-beta"), false, "stable users aren't pushed to betas")
    eq(O("1.0.0-beta", "1.1.0-beta"), true, "beta users are")
    eq(O("1.0.0", "1.0.0-2-gabc"), false, "build after the same tag")
    eq(O("dev", "9.9.9"), false, "dev never outdated")
    eq(O("1.0.0", "dev"), false, "dev never counts as newer")
end)

test("version check: announce, reply only when newer, warn once", function()
    local P, them = ns.COMM_PREFIX, "Other-Realm"
    S.inGroup, S.inGuild = true, true
    stub.addonSent, stub.printed = {}, {}

    BRT:OnLoginVersion()
    assert(stub.printed[1]:find("dev build loaded", 1, true), stub.printed[1])
    stub.flushTimers()
    eq(#stub.addonSent, 2, "announced to guild and group")
    eq(stub.addonSent[1][2], "VQ|-|dev", "announce") eq(stub.addonSent[1][3], "GUILD")
    eq(stub.addonSent[2][3], "PARTY")

    -- Joining a group announces once; staying grouped doesn't.
    stub.addonSent = {}
    S.inGroup = false BRT:OnGroupVersion()
    S.inGroup = true BRT:OnGroupVersion() BRT:OnGroupVersion()
    eq(#stub.addonSent, 1, "one announce per group join")

    -- A dev build never warns or answers.
    stub.addonSent, stub.printed = {}, {}
    BRT:OnAddonMessage(P, "VQ|-|0.1.0", "GUILD", them)
    BRT:OnAddonMessage(P, "VR|-|9.0.0", "WHISPER", them)
    eq(#stub.addonSent + #stub.printed, 0, "dev build is silent")
end)

test("version check as a release build", function()
    -- Load Modules/Version.lua again as if packaged as 1.0.0, with its own BRT and saved variables.
    local rbrt, rdb = {}, {}
    local rns = setmetatable({
        VERSION = "1.0.0", BRT = rbrt,
        OnLoad = function(fn) fn(rdb) end,
        CommMsg = function(kind, nonce) return kind .. "|" .. nonce .. "|1.0.0" end,
    }, { __index = ns })
    assert(loadfile("Modules/Version.lua"))("BurbRaidTools", rns)
    S.inGroup, S.inGuild = true, true
    stub.addonSent, stub.printed = {}, {}

    rbrt:OnLoginVersion()
    assert(stub.printed[1]:find("v1.0.0 loaded", 1, true), stub.printed[1])

    -- Older player asks: whisper back once. Same or newer player asks: stay quiet.
    stub.addonSent = {}
    rbrt:OnVersionQuery("0.9.0", "Old-Realm")
    rbrt:OnVersionQuery("0.9.0", "Old-Realm")
    rbrt:OnVersionQuery("1.0.0", "Same-Realm")
    rbrt:OnVersionQuery("1.1.0", "New-Realm")
    eq(#stub.addonSent, 1, "one reply, only to the older player")
    eq(stub.addonSent[1][2], "VR|-|1.0.0") eq(stub.addonSent[1][3], "WHISPER") eq(stub.addonSent[1][4], "Old-Realm")

    -- Seeing newer versions: warn once, remember the newest.
    stub.printed = {}
    rbrt:NoteVersion("1.0.0")
    rbrt:NoteVersion("1.1.0-beta")
    eq(#stub.printed, 0, "same version / beta: no warning")
    rbrt:NoteVersion("1.1.0")
    rbrt:NoteVersion("1.2.0")
    eq(#stub.printed, 1, "warned once")
    assert(stub.printed[1]:find("1.1.0 (you have 1.0.0)", 1, true), stub.printed[1])
    eq(rdb.newestVersion, "1.2.0", "newest remembered")

    -- Next login: warn straight away from the saved version; once updated past it, forget it.
    local function Login(version)
        local b = {}
        local n = setmetatable({ VERSION = version, BRT = b, OnLoad = function(fn) fn(rdb) end }, { __index = rns })
        assert(loadfile("Modules/Version.lua"))("BurbRaidTools", n)
        stub.printed = {}
        b:OnLoginVersion()
        stub.flushTimers()
        return table.concat(stub.printed, "\n")
    end
    assert(Login("1.0.0"):find("1.2.0 (you have 1.0.0)", 1, true), "saved warning")
    assert(not Login("1.2.0"):find("newer version", 1, true), "no warning once updated")
    eq(rdb.newestVersion, nil, "cleared after updating")
end)

test("honk: Goose Guy coming online in the guild gets one Honk", function()
    local function Online(name) return ("|Hplayer:%s|h[%s]|h has come online."):format(name, name) end
    local guild = { ["Goose Guy"] = true, ["Other Guy"] = true }
    _G.IsGuildMember = function(n) return guild[n] or false end
    S.inGuild, S.now = true, (S.now or 0) + 1000
    local function Honks()
        stub.popup = nil
        stub.flushTimers()
        eq(#stub.sent, 0, "never sent from a timer (the game blocks automated guild messages)")
        if stub.popup == "BURBRAIDTOOLS_HONK" then StaticPopupDialogs.BURBRAIDTOOLS_HONK.OnAccept() end
        local n = 0
        for _, m in ipairs(stub.sent) do if m[1] == "Honk" and m[2] == "GUILD" then n = n + 1 end end
        stub.sent = {}
        return n
    end

    DB.honk = false
    BRT:OnHonkSystemMessage(Online("Goose Guy"))
    eq(Honks(), 0, "setting off")

    DB.honk = true
    BRT:OnHonkSystemMessage(Online("Other Guy"))
    BRT:OnHonkSystemMessage("Goose Guy has gone offline.")
    eq(Honks(), 0, "someone else / not an online message")
    BRT:OnHonkSystemMessage(Online("Goose Guy"))
    eq(Honks(), 1, "honk")
    BRT:OnHonkSystemMessage(Online("Goose Guy"))
    eq(Honks(), 0, "once per login (cooldown)")

    S.now = S.now + 120
    guild["Goose Guy"] = nil
    BRT:OnHonkSystemMessage(Online("Goose Guy"))
    eq(Honks(), 0, "a friend called Goose Guy, not in the guild")

    S.now = S.now + 120
    guild["Goose Guy"] = true
    BRT:OnHonkSystemMessage(Online("Goose Guy"))
    DB.honk = false -- turned off during the delay
    eq(Honks(), 0, "setting off before it fires")

    _G.IsGuildMember = nil
    DB.honk = false
end)

test("guild messages are sent during the click, not from a timer", function()
    S.inGuild = true
    stub.sent = {}
    ns.Send("one\ntwo", "GUILD")
    eq(#stub.sent, 2, "both lines sent immediately")
    stub.flushTimers()
    eq(#stub.sent, 2, "nothing left on a timer")
end)

test("chat lockdown: nothing is sent, and Send says why", function()
    S.inGuild = true
    stub.sent, stub.printed = {}, {}
    _G.C_ChatInfo.InChatMessagingLockdown = function() return true end
    ns.Send("hello", "GUILD")
    stub.flushTimers()
    eq(#stub.sent, 0, "message not attempted")
    eq(#stub.printed, 1, "user is told")
    _G.C_ChatInfo.InChatMessagingLockdown = function() return false end
    ns.Send("hello", "GUILD")
    stub.flushTimers()
    eq(#stub.sent, 1, "sends again afterwards")
    _G.C_ChatInfo.InChatMessagingLockdown = nil
end)

test("Chunk splits lines and wraps at 255 characters", function()
    local parts = ns.Chunk("one\n  two  \n\n" .. ("word "):rep(100))
    eq(parts[1], "one")
    eq(parts[2], "two")
    eq(#parts, 4)
    for _, p in ipairs(parts) do assert(#p <= 255, "line too long: " .. #p) end
end)

test("ResolveChannel picks the right channel", function()
    eq(ns.ResolveChannel("AUTO"), nil, "solo")
    eq(ns.ResolveChannel("SAY"), "SAY")
    S.inGroup = true
    eq(ns.ResolveChannel("AUTO"), "PARTY")
    eq(ns.ResolveChannel("RAID_WARNING"), "PARTY", "raid warning in party")
    S.inRaid = true
    eq(ns.ResolveChannel("AUTO"), "RAID")
    eq(ns.ResolveChannel("RAID_WARNING"), "RAID", "raid warning without assist")
    S.assist = true
    eq(ns.ResolveChannel("RAID_WARNING"), "RAID_WARNING")
    S.inGroup, S.inRaid, S.assist = false, false, false
end)

test("Send prints a preview when solo instead of sending", function()
    ns.Send("hello", "AUTO")
    stub.flushTimers()
    eq(#stub.sent, 0)
    assert(stub.printed[1]:find("hello", 1, true), "preview printed")
end)

------------------------------------------------------------------------
-- Loot rolls
------------------------------------------------------------------------
local function roll(name, value, hi) BRT:OnSystemMessage(("%s rolls %d (1-%d)"):format(name, value, hi)) end

test("main spec beats off spec; first roll counts", function()
    S.inGroup, S.inRaid, S.assist = true, true, true
    BRT:StartRoll("[Sword]", 20)
    roll("Alice", 40, 100)
    roll("Bob", 99, 99)
    roll("Alice", 100, 100) -- reroll ignored
    roll("Carl", 50, 50)    -- not a valid range
    BRT:FinishRoll()
    stub.flushTimers()
    assert(sentText():find("Alice wins [Sword] with a Main Spec roll of 40", 1, true), sentText())
    S.inGroup, S.inRaid, S.assist = false, false, false
end)

test("highest main spec roll wins", function()
    S.inGroup, S.inRaid = true, true
    BRT:StartRoll("Helm", 20)
    roll("Low", 12, 100)
    roll("High", 97, 100)
    roll("Mid", 55, 100)
    BRT:FinishRoll()
    stub.flushTimers()
    assert(sentText():find("High wins Helm with a Main Spec roll of 97", 1, true), sentText())
end)

test("off spec wins when nobody rolls main spec; ties call a reroll", function()
    S.inGroup, S.inRaid = true, true
    BRT:StartRoll("Ring", 20)
    roll("Bob", 70, 99)
    BRT:FinishRoll()
    BRT:StartRoll("Cloak", 20)
    roll("Dee", 88, 100)
    roll("Eve", 88, 100)
    BRT:FinishRoll()
    stub.flushTimers()
    local out = sentText()
    assert(out:find("Bob wins Ring with a Off Spec roll of 70", 1, true), out)
    assert(out:find("TIE on Cloak (Main Spec 88): Dee, Eve - reroll!", 1, true), out)
    S.inGroup, S.inRaid = false, false
end)

------------------------------------------------------------------------
-- Talents and totems
------------------------------------------------------------------------
test("MatchTalents flags tracked talents with points in them", function()
    local t = ns.MatchTalents({
        { name = "Restorative Totems", rank = 5 },
        { name = "Guardian Totems", rank = 0 },
        { name = "Leader of the Pack", rank = 1 },
    })
    eq(t.resto, true)
    eq(t.guard, nil)
    eq(t.lotp, true)
end)

test("roles: talents, game assignment, manual pick, then a class guess", function()
    local prot = { { name = "Shield Slam", rank = 1 }, { name = "Defiance", rank = 5 }, { name = "Cruelty", rank = 5 } }
    eq(ns.RoleFromTalents(prot, "WARRIOR"), "tank", "most points win")
    eq(ns.RoleFromTalents({ { name = "Toughness", rank = 5 } }, "SHAMAN"), "melee", "same talent name, other class")
    eq(ns.RoleFromTalents({ { name = "Shadowform", rank = 0 } }, "PRIEST"), nil, "no points")
    eq(ns.MatchTalents(prot, nil, "WARRIOR").role_tank, true, "role flag travels with the talents")

    local function Is(m, role, source, msg)
        local r, s = ns.RoleOf(m)
        eq(r, role, msg) eq(s, source, msg)
    end
    ns.G.preview = false
    local w = { name = "Wally", class = "WARRIOR", unit = "raid9", online = true }
    Is({ name = "Maggie", class = "MAGE" }, "ranged", "class", "one-role class")
    Is(w, "melee", "guess", "talents unknown")
    Is({ name = "Pia", class = "PRIEST" }, "ranged", "guess", "unknown priest counts as dps")
    Is({ name = "Sam", class = "SHAMAN" }, "melee", "guess", "unknown shaman counts as dps")
    DB.reportedTalents[ns.NormName("Wally")] = { trueshot = true }
    Is(w, "melee", "guess", "report from before 1.1.0")
    DB.inspectedTalents[ns.NormName("Wally")] = { role_tank = true, at = os.time() }
    Is(w, "tank", "talents", "inspect fills in for an old report")
    _G.UnitGroupRolesAssigned = function() return "DAMAGER" end
    Is(w, "melee", "guess", "the game says damage")
    _G.UnitGroupRolesAssigned = function() return "HEALER" end
    Is(w, "healer", "game", "assigned in game")
    _G.UnitGroupRolesAssigned = nil
    ns.SetRoleOverride(w, "ranged")
    Is(w, "ranged", "manual", "manual pick wins")
    ns.SetRoleOverride(w, nil)
    Is(w, "tank", "talents", "back to automatic")
    DB.reportedTalents[ns.NormName("Wally")], DB.inspectedTalents[ns.NormName("Wally")] = nil, nil
end)

test("role counts in the preview raid add up", function()
    BRT:ToggleGroups("preview")
    local c = ns.CountRoles(ns.G.members)
    eq(c.total, 38, "total")
    eq(c.tank + c.healer + c.melee + c.ranged, 38, "everyone has a role")
    eq(c.tank, 3, "tanks")
    eq(c.healer, 6, "healers: only known ones, unknown players count as dps")
    local text = ns.gwin.roleCounts:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    eq(text, "Players: 38     Tanks: 3     Healers: 6     Melee: 13     Ranged: 16", "summary line")
    local classes = ns.gwin.classCounts:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    eq(classes, "WARRIOR 5    PALADIN 3    SHAMAN 3    DRUID 4    PRIEST 5    ROGUE 5    HUNTER 4    MAGE 4    WARLOCK 5", "class line")
    local list = ns.CountClasses({ { class = "MAGE" }, { class = "MAGE" }, { class = "DEATHKNIGHT" }, {} })
    eq(#list, #ns.CLASSES + 1, "missing classes show 0, unknown ones go last")
    eq(list[8].class .. list[8].count, "MAGE2") eq(list[2].count, 0, "no paladins")
    eq(list[#list].class, "DEATHKNIGHT")
    ns.SetRoleOverride(ns.G.members[2], "tank")
    eq(ns.CountRoles(ns.G.members).tank, 4, "override counts")
    eq(next(DB.roleOverrides), nil, "preview picks aren't saved")
    BRT:ToggleGroups("live")
end)

test("raid notes: saved per raid, switched by instance ID", function()
    local function Enter(kind, id)
        _G.GetInstanceInfo = function() return "Some name", kind, 1, "", 40, 0, false, id end
        stub.FireEvent(BRT, "PLAYER_ENTERING_WORLD")
    end
    local edit = ns.notesPanel.edit
    local function Type(text) edit:SetText(text) edit:Fire("OnTextChanged", true) end
    eq(ns.SelectedNote().name, "General", "starts on General")
    Type("bring flasks")
    Enter("raid", 2981)
    eq(ns.SelectedNote().name, "Hyjal Summit", "switches in a listed raid")
    eq(edit:GetText(), "", "empty note")
    Type("disease totem")
    Enter("raid", 2832)
    eq(ns.SelectedNote().name, "Hyjal Summit", "an unlisted raid changes nothing")
    Enter("none", 249)
    eq(ns.SelectedNote().name, "Hyjal Summit", "only raids count")
    Enter("raid", 249)
    eq(ns.SelectedNote().name, "Onyxia's Lair")
    ns.SelectNote(ns.NOTES[1])
    eq(edit:GetText(), "bring flasks", "General kept its text")
    eq(DB.raidNotes[2981], "disease totem", "Hyjal kept its text")
    Type(" \n")
    eq(DB.raidNotes.general, nil, "blank notes aren't stored")
    DB.selectedNote = 99999
    eq(ns.SelectedNote().name, "General", "unknown selection falls back")
    _G.GetInstanceInfo = nil
    DB.raidNotes, DB.selectedNote = {}, "general"
end)

test("raid notes panel stays closed until opened, and remembers it", function()
    BRT:ToggleGroups("live")
    eq(ns.notesPanel:IsShown(), false, "closed by default")
    ns.gwin.notesBtn:Fire("OnClick")
    eq(ns.notesPanel:IsShown(), true, "button opens it")
    ns.notesPanel:Hide() ns.gwin:Hide() -- what Escape does
    ns.gwin:Show()
    eq(ns.notesPanel:IsShown(), true, "reopens with the window")
    ns.notesPanel.close:Fire("OnClick")
    eq(DB.notesShown, false, "X closes it for good")
    ns.gwin:Hide()
end)

test("master loot buttons: in the loot window rows, roll and give by slot", function()
    local LINK1, LINK2 = "|cffa335ee|Hitem:1|h[Crown]|h|r", "|cffff8000|Hitem:2|h[Band]|h|r"
    local loot = { { link = LINK1, ml = true }, { link = "|cff1eff00|Hitem:3|h[Boots]|h|r", ml = false }, { link = LINK2, ml = true } }
    local raid = { { "Gruk", "WARRIOR" }, { "Lightbeard", "PALADIN" }, { "Arrowind", "HUNTER" } }
    local given
    _G.GetNumLootItems = function() return #loot end
    _G.GetLootSlotType = function(s) return loot[s] and loot[s].link and 1 or 0 end
    _G.GetLootSlotLink = function(s) return loot[s] and loot[s].link end
    _G.GetMasterLootCandidate = function(s, i)
        if not (loot[s] and loot[s].ml and raid[i]) then return nil end
        return raid[i][1], raid[i][2], raid[i][2]
    end
    _G.GiveMasterLoot = function(s, i) given = { s, i } loot[s] = {} end

    -- A stand-in for Blizzard's loot window: its rows and the resize it runs on every open.
    local rowFrames, initCb = {}, nil
    local box = stub.NewWidget("Frame")
    box.ForEachFrame = function(_, fn) for _, r in ipairs(rowFrames) do fn(r) end end
    local lf = stub.NewWidget("Frame")
    lf.ScrollBox, lf.width = box, 220
    function lf:Resize() self.width = 220 end
    lf.GetWidth = function(self) return self.width end
    lf.SetWidth = function(self, w) self.width = w end
    _G.LootFrame = lf
    local hooks = {}
    _G.hooksecurefunc = function(t, name, fn)
        if type(t) == "table" then local old = t[name] t[name] = function(...) old(...) fn(...) end hooks[name] = true end
    end
    _G.ScrollUtil = { AddInitializedFrameCallback = function(_, cb, _, existing)
        initCb = cb
        if existing then for _, r in ipairs(rowFrames) do cb(nil, r) end end
    end }
    local function NewRow(slot)
        local r = stub.NewWidget("Frame")
        r.GetElementData = function() return { slotIndex = slot } end
        table.insert(rowFrames, r)
        if initCb then initCb(nil, r) end
        return r
    end
    assert(ns.HookLootFrame(), "hooks the loot window")
    assert(hooks.Resize, "widens after Blizzard's resize")

    DB.masterLootButtons = false
    local r1, r2, r3 = NewRow(1), NewRow(2), NewRow(3)
    lf:Resize()
    eq(lf.width, 220, "off: normal width")
    eq(r1.brtLoot, nil, "off: no buttons")

    DB.masterLootButtons = true
    lf:Resize()
    eq(lf.width, 324, "widened while there's loot to hand out")
    stub.FireEvent(BRT, "LOOT_OPENED")
    assert(r1.brtLoot and r1.brtLoot.roll:IsShown() and r1.brtLoot.give:IsShown(), "buttons on a master loot item")
    eq(r2.brtLoot, nil, "no buttons on other loot")
    eq(ns.LootCandidates(3)[1].name, "Arrowind", "sorted by class")

    S.inGroup, S.inRaid = true, true
    r1.brtLoot.roll:Fire("OnClick")
    eq(BRT.roll.item, LINK1, "Roll uses the row's item")
    eq(BRT.currentTab, "rolls", "and opens Loot Rolls")
    ns.RefreshMasterLoot()
    eq(r1.brtLoot.roll:GetText():match("^End") ~= nil, true, "the rolling row can end it")
    ns.UpdateLootRow(r3)
    eq(r3.brtLoot.roll:GetText(), "Roll", "other rows wait")
    BRT:CancelRoll()

    ns.ConfirmGive(3, LINK2, "Lightbeard")
    eq(stub.popup, "BURBRAIDTOOLS_GIVE_LOOT", "asks first")
    eq(given, nil, "nothing given before Yes")
    StaticPopupDialogs.BURBRAIDTOOLS_GIVE_LOOT.OnAccept(nil, { slot = 3, link = LINK2, name = "Lightbeard" })
    eq(given[1], 3, "gives that slot") eq(given[2], 2, "to that player's candidate index")
    eq(ns.GiveLoot(3, LINK2, "Lightbeard"), false, "a looted slot can't be given twice")
    stub.FireEvent(BRT, "LOOT_SLOT_CLEARED")
    eq(r3.brtLoot.roll:IsShown(), false, "given item loses its buttons")

    -- A row the scroll list released has no element data method (Blizzard's GetSlotIndex errors then).
    r1.GetElementData = nil
    r1.GetSlotIndex = function() error("released row") end
    stub.FireEvent(BRT, "LOOT_SLOT_CLEARED")
    eq(r1.brtLoot.roll:IsShown(), false, "released row: buttons hidden, no error")

    loot = { { link = "|cff1eff00|Hitem:3|h[Boots]|h|r", ml = false } }
    lf:Resize()
    eq(lf.width, 220, "normal loot keeps the normal width")

    local menuFn
    _G.Menu = { ModifyMenu = function(tag, fn) if tag == "MENU_GROUP_LOOT" then menuFn = fn end end }
    ns.HookBlizzardMasterLoot()
    local acquired
    menuFn(nil, { AddMenuAcquiredCallback = function(_, cb) acquired = cb end })
    assert(acquired, "Blizzard's master loot menu is closed while the buttons are on")
    DB.masterLootButtons, acquired = false, nil
    menuFn(nil, { AddMenuAcquiredCallback = function(_, cb) acquired = cb end })
    eq(acquired, nil, "and left alone when they're off")

    _G.hooksecurefunc = function() end
    _G.Menu, _G.LootFrame, _G.ScrollUtil = nil, nil, nil
    _G.GetNumLootItems, _G.GetLootSlotType, _G.GetLootSlotLink, _G.GetMasterLootCandidate, _G.GiveMasterLoot = nil, nil, nil, nil, nil
end)

------------------------------------------------------------------------
-- Auto-invite / auto-promote parsing
------------------------------------------------------------------------
test("invite keywords and promote names parse", function()
    DB.autoInvite.keywords = " Inv , invite,, 123 "
    local k = ns.Keywords()
    assert(k.inv and k.invite and k["123"], "keywords")
    DB.autoPromote.names = "Alice Smith\n bob ,carl\n\n"
    local p = ns.PromoteList()
    assert(p["alice smith"] and p.bob and p.carl, "names")
end)

------------------------------------------------------------------------
say(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
