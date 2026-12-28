-- Text for the Features and Changelog tabs.
local _, ns = ...


-- Add newest entries at the top. Each version is the git tag it ships as (no "v": 1.0.0, 1.1.0-beta).
-- Releasing a tag requires a matching top entry (tests/run.lua checks this on a tagged commit).
-- After editing, run `make changelog` to regenerate CHANGELOG.md for the download sites.
-- Each version has `features` (new things), `fixes`, or both.
local CHANGELOG = {
    { version = "1.3.0", features = {
        "New master loot buttons: as master looter, each item you hand out gets Roll and Give buttons in the loot window. Turn them on in Settings.",
        "They keep working with addons that loot items for you, and hide Blizzard's master loot menu while they're on.",
    } },
    { version = "1.2.0", features = {
        "Raid Groups also shows how many of each class you have, under the role counts.",
    } },
    { version = "1.1.0",
        features = {
            "Raid Groups shows the player count and how many tanks, healers, melee and ranged you have.",
            "Right-click a player in Raid Groups to set their role by hand.",
            "New Notes button in Raid Groups: keep private notes for each raid. Your note for the raid you're in is picked automatically.",
        },
        fixes = {
            "Saved messages to Guild or Say are no longer blocked by the game.",
            "Honk now pops up a button to click, since the game blocks automatic guild messages.",
            "Messages that can't be sent while the game has chat locked now say so instead of causing an error.",
            "Now listed for WoW: Forever only.",
        },
    },
    { version = "1.0.0", features = { "First release." } },
}

-- The parts of an entry that have notes, in display order: { { title, lines }, ... }
local function ChangelogSections(e)
    local out = {}
    if e.features then table.insert(out, { "Features", e.features }) end
    if e.fixes then table.insert(out, { "Fixes", e.fixes }) end
    return out
end

local FEATURES = {
    { "Quick bar", {
        "Small movable bar: ready check, pull, break, roll, Raid Groups, healthstones, message buttons and world markers.",
        "Pick which buttons show, horizontal or vertical layout, scale, lock, and an option to only show it in a raid.",
    } },
    { "Messages", {
        "Up to 12 saved messages (loot rules, Discord, etc.) sent with one click.",
        "Each message picks its channel: Auto, Raid, Raid Warning, Party, Guild or Say.",
    } },
    { "Loot rolls", {
        "Start a timed roll for an item: /roll = main spec, /roll 99 = off spec.",
        "Announces the winner (main spec beats off spec), calls ties, first roll counts.",
    } },
    { "Timers and markers", {
        "Ready check, pull timer and break timer with a countdown bar and raid announcements.",
        "Optional DBM / BigWigs break bar. World marker buttons (left-click place, right-click clear).",
    } },
    { "Raid Groups", {
        "Player count with tank, healer, melee and ranged totals, worked out from talents (right-click a player to correct one), plus a count of each class.",
        "All 8 groups with class colors, raid lead / assist / master looter icons.",
        "Raid-wide and per-group buff coverage using real spell icons (or short words).",
        "Talent-dependent buffs are confirmed through Burb Raid Tools reports, or by inspecting players who don't have the addon (like View Talents).",
        "Move and swap players live, or plan moves first and apply them all at once.",
        "Private notes for each raid in a side panel, switched automatically when you enter that raid.",
        "Preview mode with a sample raid: /brt groups preview",
    } },
    { "Invites and assists", {
        "Auto-invite anyone who whispers a keyword (default: inv, invite), optionally guild members only.",
        "Turns a full party into a raid automatically. Auto-promote a list of names to assist when they join.",
    } },
    { "Master looter", {
        "Right-click a player in Raid Groups to make them master looter (raid leader only).",
        "Master loot buttons in the loot window (turn them on in Settings): Roll opens Loot Rolls, Give lets you pick anyone who can receive the item.",
    } },
    { "Healthstones", {
        "Quiet check of who has a healthstone - runs on your ready check or when you click the button.",
        "Players need Burb Raid Tools to report; others show a grey question mark.",
    } },
    { "Totem assignments", {
        "Plan each shaman's Earth, Fire, Water and Air totem with talent-aware auto-suggest.",
        "Warnings for duplicate or missing raid-wide totems. Post to raid or whisper each shaman.",
    } },
    { "Look and feel", {
        "Modern Dark or Forever Classic theme, accent colors, minimap button.",    } },
    { "Slash commands", {
        "/brt help lists everything. Common ones: /brt, /brt groups, /brt totems, /brt hs, /brt pull, /brt break, /brt roll.",
    } },
}

ns.CHANGELOG = CHANGELOG
ns.ChangelogSections = ChangelogSections
ns.FEATURES = FEATURES
