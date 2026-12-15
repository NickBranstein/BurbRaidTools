-- Raid Groups window: the totem assignment rows.
local _, ns = ...
local Button, Label, Reg, IsModern, F_TEXT = ns.Button, ns.Label, ns.Reg, ns.IsModern, ns.F_TEXT
local ShortName, ClassColor, SpellIcon = ns.ShortName, ns.ClassColor, ns.SpellIcon
local G, GStatus, EG = ns.G, ns.GStatus, ns.EG
local TotemStore, TalentStore, HasTalent, TalentReport, Shamans = ns.TotemStore, ns.TalentStore, ns.HasTalent, ns.TalentReport, ns.Shamans
local TotemWarnings, SetTotem = ns.TotemWarnings, ns.SetTotem
local ELEMENTS, ELEMENT_COLOR, TOTEMS, TOTEM_BY_KEY, NONE_TOTEM, TOTEM_TALENTS =
    ns.ELEMENTS, ns.ELEMENT_COLOR, ns.TOTEMS, ns.TOTEM_BY_KEY, ns.NONE_TOTEM, ns.TOTEM_TALENTS
local DB
ns.OnLoad(function(db) DB = db end)
local function Render() ns.Render() end


local function TotemMenu(btn)
    local m, el = btn.member, btn.element
    if not m then return end
    local cur = (TotemStore()[m.name] or {})[el] or "none"
    local options = {}
    for _, t in ipairs(TOTEMS[el]) do table.insert(options, t) end
    table.insert(options, NONE_TOTEM)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(btn, function(_, root)
            root:CreateTitle(ShortName(m.name) .. " - " .. el)
            for _, t in ipairs(options) do
                local label = ("|T%s:14:14|t %s%s"):format(t.key == "none" and "Interface\\Buttons\\UI-GroupLoot-Pass-Up" or SpellIcon(t.id, t.icon),
                    t.name, t.raid and " |cff3fc7eb(raid)|r" or "")
                if root.CreateRadio then
                    root:CreateRadio(label, function() return cur == t.key end, function() SetTotem(m, el, t.key) end)
                else
                    root:CreateButton(label, function() SetTotem(m, el, t.key) end)
                end
            end
        end)
    else
        local idx = 1
        for i, t in ipairs(options) do if t.key == cur then idx = i end end
        SetTotem(m, el, options[idx % #options + 1].key)
    end
end

local totemRows = {}
local function TotemRow(i)
    local r = totemRows[i]
    if r then return r end
    local gwin = ns.gwin
    r = CreateFrame("Frame", nil, gwin, "BackdropTemplate")
    r:SetHeight(26)
    Reg(r, "panel")
    r.name = Label(r, "", F_TEXT)
    r.name:SetPoint("LEFT", 6, 0)
    r.name:SetWidth(100)
    r.name:SetWordWrap(false)
    r.slots = {}
    for _, el in ipairs(ELEMENTS) do
        local b = Button(r, "", 90, 20)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 3, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local fs = b:GetFontString()
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", 22, 0)
        fs:SetPoint("RIGHT", -3, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        b.element = el
        b:SetScript("OnClick", TotemMenu)
        b:HookScript("OnEnter", function(self)
            local m = self.member
            if not m then return end
            local key = (TotemStore()[m.name] or {})[self.element] or "none"
            local t = TOTEM_BY_KEY[key] or NONE_TOTEM
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.element .. ": " .. t.name, 1, 1, 1)
            if t.raid then GameTooltip:AddLine("Raid-wide", 0.25, 0.78, 0.92)
                if t.key == "windfury" then GameTooltip:AddLine("Doesn't stack with Flametongue Totem.", 1, 0.7, 0.3)
                elseif t.key == "flametongue" then GameTooltip:AddLine("Doesn't stack with Windfury Totem.", 1, 0.7, 0.3) end
            elseif t.key ~= "none" then GameTooltip:AddLine("Affects only group " .. m.group, 0.7, 0.7, 0.7) end
            GameTooltip:AddLine("Click to change", 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", GameTooltip_Hide)
        r.slots[el] = b
    end
    r.tags = {}
    for _, tl in ipairs(TOTEM_TALENTS) do
        local tag = Button(r, tl.short, 40, 18)
        tag.talent = tl
        tag:SetScript("OnClick", function(self)
            local m = self.member
            if not m then return end
            if TalentReport(m) and not G.preview then
                GStatus(ShortName(m.name) .. "'s talents come from their addon, so they can't be changed here.")
                return
            end
            local store = TalentStore()
            store[m.name] = store[m.name] or {}
            store[m.name][tl.key] = not store[m.name][tl.key] or nil
            Render()
        end)
        tag:HookScript("OnEnter", function(self)
            local m = self.member
            if not m then return end
            local has, known = HasTalent(m, tl.key)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tl.name, 1, 1, 1)
            GameTooltip:AddLine(tl.tip, 0.8, 0.8, 0.8)
            if known then
                local _, src = TalentReport(m)
                local who = (src == "you" and "your talents") or (src == "inspect" and "inspecting them") or "their Burb Raid Tools"
                if has then GameTooltip:AddLine("Has it (from " .. who .. ")", 0.45, 0.95, 0.5)
                else GameTooltip:AddLine("Doesn't have it (from " .. who .. ")", 0.9, 0.45, 0.45) end
            elseif has then
                GameTooltip:AddLine("Marked by you (no addon report) - click to unmark", 0.8, 0.8, 0.5, true)
            else
                GameTooltip:AddLine("No addon report - click to mark it yourself", 0.5, 0.5, 0.5, true)
            end
            GameTooltip:Show()
        end)
        tag:HookScript("OnLeave", GameTooltip_Hide)
        r.tags[tl.key] = tag
    end
    totemRows[i] = r
    return r
end

-- Lays out the totem section starting at y; returns the new y.
local function RenderTotems(y, W)
    local gwin = ns.gwin
    for _, r in ipairs(totemRows) do r:Hide() end
    local sec = gwin.totemSec
    if not DB.totemsShow then sec:Hide() return y end
    sec:Show()
    sec:ClearAllPoints()
    sec:SetPoint("TOPLEFT", gwin, "TOPLEFT", 12, -y)
    sec:SetWidth(W)
    y = y + 28

    local sh = Shamans()
    local nameW, tagsW, gap = 104, 4 * 42, 4
    local slotW = math.floor((W - nameW - tagsW - 12 - 4 * gap) / 4)

    gwin.totemHdr:ClearAllPoints()
    gwin.totemHdr:SetPoint("TOPLEFT", gwin, "TOPLEFT", 12, -y)
    gwin.totemHdr:SetWidth(W)
    for i, el in ipairs(ELEMENTS) do
        local fs = gwin.totemHdr.cols[el]
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", gwin.totemHdr, "LEFT", 6 + nameW + (i - 1) * (slotW + gap), 0)
    end
    gwin.totemHdr.tal:ClearAllPoints()
    gwin.totemHdr.tal:SetPoint("LEFT", gwin.totemHdr, "LEFT", 6 + nameW + 4 * (slotW + gap) + 4, 0)
    gwin.totemHdr:Show()
    y = y + 16

    if #sh == 0 then
        gwin.totemWarn:ClearAllPoints()
        gwin.totemWarn:SetPoint("TOPLEFT", gwin, "TOPLEFT", 14, -y)
        gwin.totemWarn:SetText("No shamans in the raid.")
        return y + 20
    end

    local store = TotemStore()
    for i, m in ipairs(sh) do
        local r = TotemRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", gwin, "TOPLEFT", 12, -y)
        r:SetWidth(W)
        r:Show()
        r.name:SetText(ShortName(m.name) .. " |cff777777G" .. EG(m) .. "|r")
        r.name:SetTextColor(ClassColor("SHAMAN"))
        local a = store[m.name]
        for idx, el in ipairs(ELEMENTS) do
            local b = r.slots[el]
            b.member = m
            b:SetWidth(slotW)
            b:ClearAllPoints()
            b:SetPoint("LEFT", r, "LEFT", 6 + nameW + (idx - 1) * (slotW + gap), 0)
            local t = TOTEM_BY_KEY[(a and a[el]) or "none"] or NONE_TOTEM
            if not a then
                b:SetText("|cff777777not set|r")
                b.icon:SetTexture(nil)
            else
                b:SetText(t.short .. (t.raid and " |cff3fc7ebR|r" or ""))
                if t.key == "none" then b.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
                else b.icon:SetTexture(SpellIcon(t.id, t.icon)) end
            end
            local c = ELEMENT_COLOR[el]
            if IsModern() then b:SetBackdropBorderColor(c[1] * 0.5, c[2] * 0.5, c[3] * 0.5, 1) end
        end
        local tx = 6 + nameW + 4 * (slotW + gap) + 4
        for _, tl in ipairs(TOTEM_TALENTS) do
            local tag = r.tags[tl.key]
            local has = HasTalent(m, tl.key)
            tag.member = m
            tag:ClearAllPoints()
            tag:SetPoint("LEFT", r, "LEFT", tx, 0)
            tag:SetSelected(has)
            tag:SetAlpha(1)
            -- Make "has this talent" unmistakable: green tag + green text; otherwise grey.
            tag:SetText(has and ("|cff8dff8d" .. tl.short .. "|r") or ("|cff7a7a7a" .. tl.short .. "|r"))
            if IsModern() then
                if has then
                    tag:SetBackdropColor(0.12, 0.30, 0.15, 1)
                    tag:SetBackdropBorderColor(0.30, 0.75, 0.35, 1)
                else
                    tag:SetBackdropColor(0.09, 0.09, 0.10, 1)
                    tag:SetBackdropBorderColor(0, 0, 0, 1)
                end
            end
            tx = tx + 42
        end
        y = y + 28
    end

    gwin.totemWarn:ClearAllPoints()
    gwin.totemWarn:SetPoint("TOPLEFT", gwin, "TOPLEFT", 14, -(y + 2))
    gwin.totemWarn:SetWidth(W - 4)
    gwin.totemWarn:SetText(TotemWarnings(sh))
    return y + gwin.totemWarn:GetStringHeight() + 8
end

ns.RenderTotems = RenderTotems
