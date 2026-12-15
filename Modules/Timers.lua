-- Ready check, pull timer and break timer.
local _, ns = ...
local BRT = ns.BRT
local Print, InLeadRole, Send = ns.Print, ns.InLeadRole, ns.Send
local Label, Reg, F_TEXT = ns.Label, ns.Reg, ns.F_TEXT
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Ready check / pull timer
------------------------------------------------------------------------
function BRT:ReadyCheck()
    if not IsInGroup() then Print("You need to be in a group.") return end
    if IsInRaid() and not InLeadRole() then Print("You need lead or assist to start a ready check.") return end
    BRT.myReadyCheckAt = GetTime()
    DoReadyCheck()
end

function BRT:Pull(sec)
    sec = tonumber(sec) or DB.pullSec
    if not IsInGroup() then Print("You need to be in a group.") return end
    if IsInRaid() and not InLeadRole() then Print("You need lead or assist to start a pull timer.") return end
    if C_PartyInfo and C_PartyInfo.DoCountdown then
        C_PartyInfo.DoCountdown(sec)
    else
        Send(("Pull in %d"):format(sec), "RAID_WARNING")
        self.pullTimers = self.pullTimers or {}
        for _, t in ipairs(self.pullTimers) do t:Cancel() end
        wipe(self.pullTimers)
        for _, n in ipairs({ 5, 3, 2, 1 }) do
            if n < sec then
                table.insert(self.pullTimers, C_Timer.NewTimer(sec - n, function() Send(tostring(n), "RAID_WARNING") end))
            end
        end
        table.insert(self.pullTimers, C_Timer.NewTimer(sec, function() Send(">> PULL <<", "RAID_WARNING") end))
    end
end

function BRT:CancelPull()
    if C_PartyInfo and C_PartyInfo.DoCountdown then C_PartyInfo.DoCountdown(0) end
    if self.pullTimers and #self.pullTimers > 0 then
        for _, t in ipairs(self.pullTimers) do t:Cancel() end
        wipe(self.pullTimers)
        Send("Pull cancelled!", "RAID_WARNING")
    end
end

------------------------------------------------------------------------
-- Break timer
------------------------------------------------------------------------
local breakBar

local function FormatTime(s)
    s = math.max(0, math.floor(s + 0.5))
    return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

local function CreateBreakBar()
    local f = CreateFrame("Frame", "BurbRaidToolsBreakBar", UIParent, "BackdropTemplate")
    f:SetSize(220, 26)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, _, x, y = self:GetPoint()
        DB.breakBar.point, DB.breakBar.x, DB.breakBar.y = p, x, y
    end)
    f:SetPoint(DB.breakBar.point, UIParent, DB.breakBar.point, DB.breakBar.x, DB.breakBar.y)
    f.sb = CreateFrame("StatusBar", nil, f)
    f.text = Label(f.sb, "", F_TEXT)
    f.text:SetPoint("CENTER")
    f:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then BRT:CancelBreak() end end)
    f:Hide()
    return Reg(f, "statusbar")
end

-- Starts (or with 0, cancels) the break bar for every raider running DBM or BigWigs.
-- Both listen for DBM's break-timer addon message: prefix "D5", text "<tab>1<tab>BT<tab><seconds>".
-- This is the same message BigWigs' own /break sends, so it doesn't matter which boss mod you run yourself.
local function BossModBreak(min)
    if not DB.bossModBreak or not IsInGroup() then return end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local seconds = math.max(0, math.floor(min * 60 + 0.5))
    if seconds > 3600 then
        Print("Boss mods only accept breaks up to 60 minutes, so DBM/BigWigs won't show this one.")
        return
    end
    local chan = (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME))
        and "INSTANCE_CHAT" or (IsInRaid() and "RAID" or "PARTY")
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, "D5", ("\t1\tBT\t%d"):format(seconds), chan)
    if not ok or res == false or (type(res) == "number" and res ~= 0) then
        Print("Couldn't send the break timer to DBM/BigWigs users (addon messages are blocked during boss encounters).")
    end
end

function BRT:StartBreak(min)
    min = tonumber(min) or DB.breakMin
    if min <= 0 then return self:CancelBreak() end
    if self.breakTicker then self.breakTicker:Cancel() end

    local total = min * 60
    self.breakEnd = GetTime() + total
    self.breakWarned = (min <= 1)

    local h, m = GetGameTime()
    local back = h * 60 + m + min
    Send(("BREAK: %d min - back at %02d:%02d server time."):format(min, math.floor(back / 60) % 24, back % 60), "RAID_WARNING")
    BossModBreak(min)

    breakBar = breakBar or CreateBreakBar()
    breakBar.sb:SetMinMaxValues(0, total)
    breakBar:Show()

    local function tick()
        local left = self.breakEnd - GetTime()
        if left <= 0 then
            self.breakTicker:Cancel()
            self.breakTicker = nil
            breakBar:Hide()
            Send("Break's over - get back to your keyboard!", "RAID_WARNING")
            return
        end
        if not self.breakWarned and left <= 60 then
            self.breakWarned = true
            Send("1 minute left on break!", "RAID")
        end
        breakBar.sb:SetValue(left)
        breakBar.text:SetText("Break  " .. FormatTime(left))
    end
    self.breakTicker = C_Timer.NewTicker(0.2, tick)
    tick()
end

function BRT:CancelBreak()
    if not self.breakTicker then return end
    self.breakTicker:Cancel()
    self.breakTicker = nil
    if breakBar then breakBar:Hide() end
    Send("Break cancelled - we're starting!", "RAID_WARNING")
    BossModBreak(0)
end
