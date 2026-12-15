local _, ns = ...
local BRT = ns.BRT
local Print, Send = ns.Print, ns.Send
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Loot rolls: 1-100 = main spec, 1-99 = off spec
------------------------------------------------------------------------
local function BuildRollPattern()
    local p = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    p = p:gsub("%%%d?%$?s", "\001")
    p = p:gsub("%%%d?%$?d", "\002")
    p = p:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    p = p:gsub("\001", "(.+)")
    p = p:gsub("\002", "(%%d+)")
    return "^" .. p .. "$"
end
local ROLL_PATTERN

local function SortRolls(t)
    table.sort(t, function(a, b) return a.roll > b.roll end)
end

function BRT:StartRoll(item, sec)
    if self.roll then Print("A roll is already running. Click Roll again (or /brt endroll) to finish it.") return end
    item = item and item:gsub("^%s+", ""):gsub("%s+$", "") or ""
    sec = tonumber(sec) or DB.rollSec
    local label = item ~= "" and item or "the item"
    self.roll = { item = label, MS = {}, OS = {}, seen = {}, ends = GetTime() + sec }
    self.lastRoll = nil

    Send(("ROLL for %s: /roll = MAIN SPEC, /roll 99 = OFF SPEC. %d seconds!"):format(label, sec), "RAID_WARNING")

    local warned = sec < 10
    self.rollTicker = C_Timer.NewTicker(0.2, function()
        local left = self.roll and (self.roll.ends - GetTime()) or 0
        if not warned and left <= 5 then
            warned = true
            Send(("5 seconds left to roll on %s"):format(label), "RAID")
        end
        if left <= 0 then self:FinishRoll() end
        self:UpdateRollUI()
    end)
    self:UpdateRollUI()
end

function BRT:CancelRoll()
    if not self.roll then return end
    if self.rollTicker then self.rollTicker:Cancel() self.rollTicker = nil end
    Send(("Roll for %s cancelled."):format(self.roll.item), "RAID")
    self.roll = nil
    self:UpdateRollUI()
end

function BRT:FinishRoll()
    local r = self.roll
    if not r then return end
    if self.rollTicker then self.rollTicker:Cancel() self.rollTicker = nil end
    self.roll = nil
    SortRolls(r.MS)
    SortRolls(r.OS)

    local pool, kind = r.MS, "Main Spec"
    if #pool == 0 then pool, kind = r.OS, "Off Spec" end

    if #pool == 0 then
        Send(("No rolls for %s."):format(r.item), "RAID")
    else
        local top = pool[1].roll
        local tied = {}
        for _, e in ipairs(pool) do if e.roll == top then table.insert(tied, e.name) end end
        if #tied > 1 then
            Send(("TIE on %s (%s %d): %s - reroll!"):format(r.item, kind, top, table.concat(tied, ", ")), "RAID_WARNING")
        else
            Send(("%s wins %s with a %s roll of %d"):format(tied[1], r.item, kind, top), "RAID_WARNING")
        end
    end
    self.lastRoll = r
    self:UpdateRollUI()
end

function BRT:OnSystemMessage(msg)
    local r = self.roll
    if not r or type(msg) ~= "string" then return end
    if issecretvalue and issecretvalue(msg) then return end
    ROLL_PATTERN = ROLL_PATTERN or BuildRollPattern()
    local name, roll, lo, hi = msg:match(ROLL_PATTERN)
    if not name then return end
    roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
    if lo ~= 1 then return end
    local kind = (hi == 100 and "MS") or (hi == 99 and "OS")
    if not kind then return end
    if r.seen[name] then return end
    r.seen[name] = true
    table.insert(r[kind], { name = name, roll = roll })
    self:UpdateRollUI()
end

ns.BuildRollPattern = BuildRollPattern
ns.SortRolls = SortRolls
