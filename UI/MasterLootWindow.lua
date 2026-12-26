-- Master Loot window: the items on an open corpse, each with Roll and Give.
local _, ns = ...
local BRT = ns.BRT
local Button, Label, CreateWindow, Reg = ns.Button, ns.Label, ns.CreateWindow, ns.Reg
local F_TEXT, F_SMALL = ns.F_TEXT, ns.F_SMALL
local ShortName, ClassColor, Print = ns.ShortName, ns.ClassColor, ns.Print
local MasterLootItems, Candidates, ConfirmGive = ns.MasterLootItems, ns.LootCandidates, ns.ConfirmGive
local DB
ns.OnLoad(function(db) DB = db end)

local WIDTH, ROW_H = 420, 52
local win
local rows = {}

local function GiveMenu(btn)
    local item = btn.row.item
    if not (MenuUtil and MenuUtil.CreateContextMenu) then Print("Giving loot needs the game's menus.") return end
    local list = Candidates(item.slot)
    MenuUtil.CreateContextMenu(btn, function(_, root)
        root:CreateTitle("Give to:")
        if #list == 0 then root:CreateTitle("Nobody can receive this item") end
        for _, c in ipairs(list) do
            local r, g, b = ClassColor(c.class)
            root:CreateButton(("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, ShortName(c.name)),
                function() ConfirmGive(item.slot, item.link, c.name) end)
        end
    end)
end

local function RollClick(btn)
    local item = btn.row.item
    if BRT.roll and BRT.roll.item == item.link then
        BRT:FinishRoll()
    else
        BRT:StartRoll(item.link, DB.rollSec)
        BRT:OpenMain("rolls")
    end
end

local function Row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Frame", nil, win, "BackdropTemplate")
    r:SetHeight(ROW_H - 6)
    Reg(r, "panel")
    r.icon = CreateFrame("Button", nil, r)
    r.icon:SetSize(34, 34)
    r.icon:SetPoint("LEFT", 6, 0)
    r.icon.tex = r.icon:CreateTexture(nil, "ARTWORK")
    r.icon.tex:SetAllPoints()
    r.icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.icon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetLootItem then GameTooltip:SetLootItem(r.item.slot) else GameTooltip:SetText(r.item.link) end
        GameTooltip:Show()
    end)
    r.icon:SetScript("OnLeave", GameTooltip_Hide)
    r.give = Button(r, "Give", 64, 22, GiveMenu)
    r.give:SetPoint("RIGHT", -6, 0)
    r.give.row = r
    r.roll = Button(r, "Roll", 72, 22, RollClick)
    r.roll:SetPoint("RIGHT", r.give, "LEFT", -4, 0)
    r.roll.row = r
    r.name = Label(r, "", F_TEXT)
    r.name:SetPoint("TOPLEFT", 48, -8)
    r.name:SetPoint("RIGHT", r.roll, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
    r.sub = Label(r, "", F_SMALL)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
    rows[i] = r
    return r
end

local function RefreshMasterLoot()
    if not (win and win:IsShown()) then return end
    local items = MasterLootItems()
    if #items == 0 then win:Hide() return end
    win.count:SetText(#items == 1 and "1 item to hand out" or (#items .. " items to hand out"))
    local y = 56
    for i, item in ipairs(items) do
        local r = Row(i)
        r.item = item
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, -y)
        r:SetPoint("RIGHT", -12, 0)
        r.icon.tex:SetTexture(item.icon)
        r.name:SetText(item.link)
        local rolling = BRT.roll and BRT.roll.item == item.link
        if rolling then
            r.sub:SetText(("|cffffd100Rolling - %ds left|r"):format(math.max(0, math.ceil(BRT.roll.ends - GetTime()))))
        elseif BRT.lastRoll and BRT.lastRoll.item == item.link then
            r.sub:SetText("|cff66d973Roll finished - see the Loot Rolls tab|r")
        else
            r.sub:SetText("")
        end
        r.roll:SetText(rolling and "End roll" or "Roll")
        local canRoll = rolling or not BRT.roll
        r.roll:SetEnabled(canRoll)
        r.roll:SetAlpha(canRoll and 1 or 0.45)
        r:Show()
        y = y + ROW_H
    end
    for i = #items + 1, #rows do rows[i]:Hide() end
    win:SetHeight(y + 26)
end

local function CreateMasterLootWindow()
    win = CreateWindow("BurbRaidToolsMasterLoot", "Master Loot", WIDTH, 200)
    win:ClearAllPoints()
    win:SetPoint("LEFT", UIParent, "CENTER", 120, 60)
    win.count = Label(win, "", F_SMALL)
    win.count:SetPoint("TOPLEFT", 14, -36)
    local hint = Label(win, "Roll opens the Loot Rolls tab. You choose who gets each item.", F_SMALL)
    hint:SetPoint("BOTTOMLEFT", 14, 10)
    ns.mlwin = win
end

local function ShowMasterLoot()
    if not win then return end
    win:Show()
    RefreshMasterLoot()
end

local function HideMasterLoot()
    if win then win:Hide() end
end

ns.CreateMasterLootWindow = CreateMasterLootWindow
ns.RefreshMasterLoot = RefreshMasterLoot
ns.ShowMasterLoot = ShowMasterLoot
ns.HideMasterLoot = HideMasterLoot
