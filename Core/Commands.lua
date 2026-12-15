local _, ns = ...
local BRT = ns.BRT
local Print, Send, InLeadRole = ns.Print, ns.Send, ns.InLeadRole
local IsModern, THEME_NAMES, G = ns.IsModern, ns.THEME_NAMES, ns.G
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
local function Help()
    Print("commands:")
    print("  /brt - open/close the window")
    print("  /brt options - open this addon's page in the game's Options > AddOns")
    print("  /brt bar - show/hide the quick bar")
    print("  /brt lock - lock/unlock the quick bar")
    print("  /brt raidonly - only show the quick bar in a raid")
    print("  /brt minimap - show/hide the minimap icon")
    print("  /brt theme - switch between Modern Dark and Forever Classic")
    print("  /brt groups - raid groups and buff coverage (/brt groups preview for a sample raid)")
    print("  /brt ml <name> - make someone master looter")
    print("  /brt hs - check healthstones (players need Burb Raid Tools to report)")
    print("  /brt totems - open totem assignments")
    print("  /brt talents - show which totem/buff talents are detected on you")
    print("  /brt rc - ready check")
    print("  /brt pull [sec] | /brt cancelpull")
    print("  /brt break [min] | /brt cancelbreak")
    print("  /brt roll [item link] | /brt endroll | /brt cancelroll")
    print("  /brt send <message name> - send a saved message")
    print("  /brt reset - reset all settings (asks first)")
end

SLASH_BURBRAIDTOOLS1 = "/brt"
SLASH_BURBRAIDTOOLS2 = "/burbraid"
SlashCmdList.BURBRAIDTOOLS = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" then BRT:ToggleMain()
    elseif cmd == "help" then Help()
    elseif cmd == "reset" then ns.ResetAllSettings()
    elseif cmd == "options" or cmd == "config" then
        if not BRT:OpenGameOptions() then BRT:OpenMain("settings") end
    elseif cmd == "bar" then
        DB.bar.shown = not DB.bar.shown
        BRT:LayoutBar()
        if DB.bar.shown and DB.bar.leadOnly and not (IsInGroup() and InLeadRole()) then
            Print("Quick bar is on, but only shows when you're raid lead or assist (change this in Settings).")
        end
    elseif cmd == "raidonly" then
        DB.bar.raidOnly = not DB.bar.raidOnly
        BRT:LayoutBar()
        Print(DB.bar.raidOnly and "Quick bar will only show in a raid." or "Quick bar shows everywhere.")
    elseif cmd == "lock" then
        DB.bar.locked = not DB.bar.locked
        BRT:LayoutBar()
        Print(DB.bar.locked and "Bar locked." or "Bar unlocked.")
    elseif cmd == "minimap" then DB.minimap.hide = not DB.minimap.hide BRT:UpdateMinimapButton()
    elseif cmd == "theme" then
        DB.theme = IsModern() and "forever" or "modern"
        BRT:ApplyTheme()
        Print("Theme: " .. THEME_NAMES[DB.theme])
    elseif cmd == "groups" or cmd == "g" then
        if rest == "preview" then BRT:ToggleGroups("preview") else BRT:ToggleGroups() end
    elseif cmd == "ml" then BRT.SetMasterLooterByName(rest)
    elseif cmd == "hs" or cmd == "stones" then BRT:OpenHealthstones()
    elseif cmd == "talents" then BRT:PrintMyTalents()
    elseif cmd == "totems" then
        DB.totemsShow = true
        BRT:ToggleGroups(G.preview and "preview" or "live")
        BRT:ProbeTotemTalents()
    elseif cmd == "rc" or cmd == "ready" then BRT:ReadyCheck()
    elseif cmd == "pull" then BRT:Pull(rest ~= "" and rest or nil)
    elseif cmd == "cancelpull" then BRT:CancelPull()
    elseif cmd == "break" then BRT:StartBreak(rest ~= "" and rest or nil)
    elseif cmd == "cancelbreak" then BRT:CancelBreak()
    elseif cmd == "roll" then BRT:StartRoll(rest, DB.rollSec)
    elseif cmd == "endroll" then BRT:FinishRoll()
    elseif cmd == "cancelroll" then BRT:CancelRoll()
    elseif cmd == "send" then
        for _, m in ipairs(DB.messages) do
            if m.name:lower() == rest:lower() then Send(m.text, m.channel) return end
        end
        Print("No message named \"" .. rest .. "\".")
    else Help() end
end
