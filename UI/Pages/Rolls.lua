-- Main window: Loot Rolls tab.
local _, ns = ...
local BRT = ns.BRT
local DeepCopy, SortRolls = ns.DeepCopy, ns.SortRolls
local Button, Edit, Label, linkTargets = ns.Button, ns.Edit, ns.Label, ns.linkTargets
local F_TEXT, F_SMALL = ns.F_TEXT, ns.F_SMALL
local DB
ns.OnLoad(function(db) DB = db end)


local rollItemEdit, rollStatus, rollResults

function BRT:UpdateRollUI()
    ns.RefreshMasterLoot()
    if not rollStatus then return end
    local r = self.roll or self.lastRoll
    if self.roll then
        rollStatus:SetText(("Rolling for %s  -  %ds left"):format(self.roll.item, math.max(0, math.ceil(self.roll.ends - GetTime()))))
    elseif self.lastRoll then
        rollStatus:SetText("Last roll: " .. self.lastRoll.item)
    else
        rollStatus:SetText("No roll running.")
    end
    if not r then rollResults:SetText("") return end
    local ms, os = DeepCopy(r.MS), DeepCopy(r.OS)
    SortRolls(ms)
    SortRolls(os)
    local lines = { "|cff40d84aMain Spec (1-100)|r" }
    for i, e in ipairs(ms) do if i <= 12 then table.insert(lines, ("   %d   %s"):format(e.roll, e.name)) end end
    if #ms == 0 then table.insert(lines, "   -") end
    table.insert(lines, "|cff66ccffOff Spec (1-99)|r")
    for i, e in ipairs(os) do if i <= 12 then table.insert(lines, ("   %d   %s"):format(e.roll, e.name)) end end
    if #os == 0 then table.insert(lines, "   -") end
    rollResults:SetText(table.concat(lines, "\n"))
end

local function BuildRollsPage(page)
    Label(page, "Item (shift-click an item into this box, or leave blank)"):SetPoint("TOPLEFT", 10, -6)
    rollItemEdit = Edit(page, 360)
    rollItemEdit:SetPoint("TOPLEFT", 10, -24)
    rollItemEdit:SetMaxLetters(255)
    table.insert(linkTargets, rollItemEdit)

    Label(page, "Seconds"):SetPoint("TOPLEFT", 384, -6)
    local secEdit = Edit(page, 50, true)
    secEdit:SetPoint("TOPLEFT", 384, -24)
    secEdit:SetScript("OnShow", function(self) self:SetText(DB.rollSec) end)
    secEdit:SetScript("OnTextChanged", function(self)
        local v = tonumber(self:GetText())
        if v and v > 0 then DB.rollSec = v end
    end)

    local start = Button(page, "Start Roll", 110, 24, function() BRT:StartRoll(rollItemEdit:GetText(), DB.rollSec) end)
    start:SetPoint("TOPLEFT", 10, -56)
    local finish = Button(page, "End Now", 90, 24, function() BRT:FinishRoll() end)
    finish:SetPoint("LEFT", start, "RIGHT", 6, 0)
    local cancel = Button(page, "Cancel", 80, 24, function() BRT:CancelRoll() end)
    cancel:SetPoint("LEFT", finish, "RIGHT", 6, 0)
    local clear = Button(page, "Clear Item", 90, 24, function() rollItemEdit:SetText("") end)
    clear:SetPoint("LEFT", cancel, "RIGHT", 6, 0)

    rollStatus = Label(page, "", F_TEXT)
    rollStatus:SetPoint("TOPLEFT", 10, -94)
    rollResults = Label(page, "", F_TEXT)
    rollResults:SetPoint("TOPLEFT", 10, -116)
    rollResults:SetJustifyV("TOP")

    local rules = Label(page,
        "/roll (1-100) = main spec, /roll 99 = off spec. Highest main spec wins; off spec only wins if nobody rolled main spec.\nOnly each player's first roll counts. Ties are announced for a reroll.",
        F_SMALL)
    rules:SetPoint("BOTTOMLEFT", 10, 8)
    rules:SetWidth(540)

    page:SetScript("OnShow", function() BRT:UpdateRollUI() end)
end

-- The quick bar's Roll button uses whatever item is in this tab's box.
function ns.GetRollItemText()
    return rollItemEdit and rollItemEdit:GetText() or ""
end

ns.Pages.rolls = BuildRollsPage
