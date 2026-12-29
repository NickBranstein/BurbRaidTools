-- Roll and Give buttons inside Blizzard's loot window, for items you hand out as master looter.
-- While there is something to hand out, the window is widened so the buttons fit beside the
-- item names; Blizzard resizes it on every open, so normal loot looks as it always did.
local _, ns = ...
local BRT = ns.BRT
local Button = ns.Button
local ShortName, ClassColor, Print = ns.ShortName, ns.ClassColor, ns.Print
local IsMasterLootSlot, MasterLootItems, Candidates, ConfirmGive =
    ns.IsMasterLootSlot, ns.MasterLootItems, ns.LootCandidates, ns.ConfirmGive
local DB
ns.OnLoad(function(db) DB = db end)

local EXTRA_WIDTH = 104 -- room for the two buttons
local BTN_W, BTN_H = 46, 20
local hooked, warned = false, false
local rows = {} -- every loot row we've seen (Blizzard reuses them)

local function Active() return DB.masterLootButtons and #MasterLootItems() > 0 end

-- The row's loot slot, or nil when the scroll list has released the row (its element data is gone then).
local function RowSlot(row)
    local data = row.GetElementData and row:GetElementData()
    return type(data) == "table" and data.slotIndex or nil
end

local function GiveMenu(btn)
    local slot = RowSlot(btn.row)
    if not slot then return end
    local link = GetLootSlotLink(slot)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then Print("Giving loot needs the game's menus.") return end
    local list = Candidates(slot)
    MenuUtil.CreateContextMenu(btn, function(_, root)
        root:CreateTitle("Give to:")
        if #list == 0 then root:CreateTitle("Nobody can receive this item") end
        for _, c in ipairs(list) do
            local r, g, b = ClassColor(c.class)
            root:CreateButton(("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, ShortName(c.name)),
                function() ConfirmGive(slot, link, c.name) end)
        end
    end)
end

local function RollClick(btn)
    local slot = RowSlot(btn.row)
    local link = slot and GetLootSlotLink(slot)
    if not link then return end
    if BRT.roll and BRT.roll.item == link then
        BRT:FinishRoll()
    else
        BRT:StartRoll(link, DB.rollSec)
        BRT:OpenMain("rolls")
    end
end

-- Shows, hides and labels one row's buttons.
local function UpdateRow(row)
    rows[row] = true
    local b = row.brtLoot
    local slot = RowSlot(row)
    local show = DB.masterLootButtons and slot and IsMasterLootSlot(slot)
    if not show then
        if b then b.roll:Hide() b.give:Hide() end
        return
    end
    if not b then
        b = {}
        b.give = Button(row, "Give", BTN_W, BTN_H, GiveMenu)
        b.give:SetPoint("BOTTOMRIGHT", -6, 5)
        b.roll = Button(row, "Roll", BTN_W, BTN_H, RollClick)
        b.roll:SetPoint("RIGHT", b.give, "LEFT", -4, 0)
        for _, btn in pairs(b) do
            btn.row = row
            btn:SetFrameLevel(row:GetFrameLevel() + 10) -- above the row's own click area
        end
        row.brtLoot = b
    end
    local link = GetLootSlotLink(slot)
    local rolling = BRT.roll and BRT.roll.item == link
    b.roll:SetText(rolling and ("End %d"):format(math.max(0, math.ceil(BRT.roll.ends - GetTime()))) or "Roll")
    local canRoll = rolling or not BRT.roll
    b.roll:SetEnabled(canRoll and true or false)
    b.roll:SetAlpha(canRoll and 1 or 0.45)
    b.roll:Show()
    b.give:Show()
end

local function RefreshLootButtons()
    for row in pairs(rows) do UpdateRow(row) end
end

-- Runs after Blizzard sizes the loot window, which it does every time loot opens.
local function Widen(frame)
    if not Active() then return end
    frame:SetWidth(frame:GetWidth() + EXTRA_WIDTH)
    if frame.ScrollBox then frame.ScrollBox:SetWidth(frame.ScrollBox:GetWidth() + EXTRA_WIDTH) end
end

local function HookLootFrame()
    if hooked then return true end
    local f = LootFrame
    if not (f and f.ScrollBox and f.Resize and ScrollUtil and ScrollUtil.AddInitializedFrameCallback)
        or (f.IsForbidden and f:IsForbidden()) then
        return false
    end
    hooked = true
    hooksecurefunc(f, "Resize", Widen)
    ScrollUtil.AddInitializedFrameCallback(f.ScrollBox, function(_, row) UpdateRow(row) end, BRT, true)
    return true
end

-- On every loot event: make sure the hooks are in, then refresh the buttons.
function BRT:OnLootEvent(event)
    if event == "LOOT_OPENED" and DB.masterLootButtons and not HookLootFrame() and not warned and #MasterLootItems() > 0 then
        warned = true
        Print("Can't add master loot buttons to this loot window. Use Blizzard's loot window for now.")
    end
    if event ~= "LOOT_CLOSED" then RefreshLootButtons() end
end

ns.HookLootFrame = HookLootFrame
ns.RefreshMasterLoot = RefreshLootButtons
ns.UpdateLootRow = UpdateRow
