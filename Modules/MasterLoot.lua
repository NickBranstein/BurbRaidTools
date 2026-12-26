-- Master loot: the items on an open corpse you can hand out, and giving them away.
-- Each call names its loot slot, so this keeps working when another addon loots slots
-- directly (Blizzard's own window then loses track of which item was clicked).
local _, ns = ...
local BRT = ns.BRT
local Print, ShortName = ns.Print, ns.ShortName
local DB
ns.OnLoad(function(db) DB = db end)

local MAX_CANDIDATES = 40
local ITEM_SLOT = (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or 1

-- Candidates are only listed for the master looter, and only for items at the loot threshold.
local function HasCandidates(slot)
    for i = 1, MAX_CANDIDATES do
        if GetMasterLootCandidate(slot, i) then return true end
    end
    return false
end

-- { { slot = 2, link = "|cff...|r", icon = 133000 }, ... } for the open corpse.
local function MasterLootItems()
    local out = {}
    if not (GetNumLootItems and GetLootSlotType and GetMasterLootCandidate) then return out end
    for slot = 1, GetNumLootItems() or 0 do
        if GetLootSlotType(slot) == ITEM_SLOT and HasCandidates(slot) then
            local icon = GetLootSlotInfo and GetLootSlotInfo(slot)
            table.insert(out, { slot = slot, link = GetLootSlotLink(slot) or "?", icon = icon })
        end
    end
    return out
end

-- Everyone the game allows to receive this item, sorted by class then name.
local function Candidates(slot)
    local out = {}
    for i = 1, MAX_CANDIDATES do
        local name, _, class = GetMasterLootCandidate(slot, i)
        if name then table.insert(out, { index = i, name = name, class = class }) end
    end
    table.sort(out, function(a, b)
        if (a.class or "") ~= (b.class or "") then return (a.class or "") < (b.class or "") end
        return a.name < b.name
    end)
    return out
end

-- Gives the item in `slot` to `name`, if both are still there.
local function GiveLoot(slot, link, name)
    if GetLootSlotLink(slot) ~= link then
        Print("That item isn't in the loot window anymore.")
        return false
    end
    for _, c in ipairs(Candidates(slot)) do
        if c.name == name then
            GiveMasterLoot(slot, c.index)
            return true
        end
    end
    Print(ShortName(name) .. " can't receive that item.")
    return false
end

local function ConfirmGive(slot, link, name)
    StaticPopupDialogs.BURBRAIDTOOLS_GIVE_LOOT = StaticPopupDialogs.BURBRAIDTOOLS_GIVE_LOOT or {
        text = "Give %s to %s?", button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function(self, data)
            data = data or self.data
            GiveLoot(data.slot, data.link, data.name)
        end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    local data = { slot = slot, link = link, name = name }
    local dlg = StaticPopup_Show("BURBRAIDTOOLS_GIVE_LOOT", link, ShortName(name), data)
    if dlg then dlg.data = data end
end

-- With our window on, Blizzard's master loot menu and player list close as soon as they open.
local function HookBlizzardMasterLoot()
    if Menu and Menu.ModifyMenu then
        Menu.ModifyMenu("MENU_GROUP_LOOT", function(_, root)
            if not DB.masterLootWindow then return end
            root:AddMenuAcquiredCallback(function()
                C_Timer.After(0, function()
                    local manager = Menu.GetManager and Menu.GetManager()
                    if manager and manager.CloseMenus then manager:CloseMenus() end
                end)
            end)
        end)
    end
    if MasterLooterFrame and _G.MasterLooterFrame_Show then
        hooksecurefunc("MasterLooterFrame_Show", function()
            if DB.masterLootWindow then MasterLooterFrame:Hide() end
        end)
    end
end

function BRT:OnLootEvent(event)
    if event == "LOOT_CLOSED" then ns.HideMasterLoot() return end
    if event == "LOOT_OPENED" and DB.masterLootWindow and #MasterLootItems() > 0 then ns.ShowMasterLoot() end
    ns.RefreshMasterLoot()
end

ns.MasterLootItems = MasterLootItems
ns.LootCandidates = Candidates
ns.GiveLoot = GiveLoot
ns.ConfirmGive = ConfirmGive
ns.HookBlizzardMasterLoot = HookBlizzardMasterLoot
