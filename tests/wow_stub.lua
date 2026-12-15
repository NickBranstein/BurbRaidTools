-- Minimal fake WoW environment, enough to load the addon and build its UI outside the game.
-- Not a simulation: widgets accept any method call, and game state comes from `stub.state`.
local stub = {}

stub.state = {
    now = 1000, inGroup = false, inRaid = false, leader = false, assist = false,
    playerName = "Burb Tester", playerClass = "SHAMAN", inGuild = true,
}
stub.sent = {}      -- chat messages: { text, channel, target }
stub.addonSent = {} -- addon messages: { prefix, text, channel, target }
stub.frames = {}    -- every frame CreateFrame made
local timers = {}

------------------------------------------------------------------------
-- Widgets
------------------------------------------------------------------------
-- Method names start upper-case (SetSize, GetWidth); data fields start lower-case.
-- Unknown methods are no-ops so the addon can call any widget API.
local NUMERIC = {
    GetWidth = 100, GetHeight = 20, GetStringWidth = 40, GetStringHeight = 12, GetLeft = 100,
    GetTop = 500, GetEffectiveScale = 1, GetScale = 1, GetFrameLevel = 1, GetVerticalScroll = 0,
    GetVerticalScrollRange = 0, GetNumPoints = 1,
}

local Widget = {}
local function NewWidget(kind)
    local w = setmetatable({ __kind = kind, __scripts = {}, __shown = true, __text = "" }, Widget)
    return w
end

local methods = {}
function methods:Show()
    if self.__shown then return end
    self.__shown = true
    local fn = self.__scripts.OnShow
    if fn then fn(self) end
end
function methods:Hide()
    if not self.__shown then return end
    self.__shown = false
    local fn = self.__scripts.OnHide
    if fn then fn(self) end
end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return self.__shown end
function methods:IsVisible() return self.__shown end
function methods:SetText(t) self.__text = t end
function methods:GetText() return self.__text end
function methods:Insert(t) self.__text = self.__text .. t end
function methods:SetScript(name, fn) self.__scripts[name] = fn end
function methods:GetScript(name) return self.__scripts[name] end
function methods:HookScript(name, fn)
    local old = self.__scripts[name]
    self.__scripts[name] = old and function(...) old(...) fn(...) end or fn
end
function methods:CreateTexture() return NewWidget("Texture") end
function methods:CreateFontString() return NewWidget("FontString") end
function methods:GetFontString()
    self.__fs = self.__fs or NewWidget("FontString")
    return self.__fs
end
function methods:SetFontString(fs) self.__fs = fs end
function methods:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function methods:GetFrameStrata() return "HIGH" end
function methods:GetCenter() return 100, 100 end
function methods:RegisterEvent(e) self.__events = self.__events or {} self.__events[e] = true end
function methods:Fire(script, ...)
    local fn = self.__scripts[script]
    if fn then return fn(self, ...) end
end

Widget.__index = function(_, k)
    if methods[k] then return methods[k] end
    if NUMERIC[k] then local v = NUMERIC[k] return function() return v end end
    if type(k) == "string" and k:match("^[A-Z]") then
        if k:match("^Is") or k:match("^Has") or k:match("^Can") then return function() return false end end
        return function() end
    end
    return nil
end

stub.NewWidget = NewWidget

------------------------------------------------------------------------
-- Globals
------------------------------------------------------------------------
local G = _G
local S = stub.state

G.CreateFrame = function(kind, name, _parent, _template)
    local f = NewWidget(kind)
    f.__name = name
    if name then G[name] = f end
    table.insert(stub.frames, f)
    return f
end
G.CreateFont = function(name) local f = NewWidget("Font") G[name] = f return f end
G.UIParent = NewWidget("Frame")
G.Minimap = NewWidget("Frame")
G.GameTooltip = NewWidget("GameTooltip")
G.GameTooltip_Hide = function() end
G.GameFontNormal, G.GameFontHighlight = NewWidget("Font"), NewWidget("Font")
G.GameFontDisableSmall, G.ChatFontNormal = NewWidget("Font"), NewWidget("Font")
G.UISpecialFrames = {}
-- The game's Options > AddOns list; stub.settingsCategories records what registered.
stub.settingsCategories = {}
G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name)
        return { frame = frame, name = name, GetID = function() return name end }
    end,
    RegisterAddOnCategory = function(cat) table.insert(stub.settingsCategories, cat) end,
    OpenToCategory = function(id) stub.openedCategory = id end,
}
G.StaticPopupDialogs = {}
G.StaticPopup_Show = function(which) stub.popup = which end
G.ReloadUI = function() stub.reloaded = true end
G.SlashCmdList = {}
G.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
G.LOCALIZED_CLASS_NAMES_MALE = setmetatable({}, { __index = function(_, k) return k end })
G.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
G.YES, G.NO, G.CANCEL = "Yes", "No", "Cancel"
G.LE_PARTY_CATEGORY_HOME, G.LE_PARTY_CATEGORY_INSTANCE = 1, 2
G.NUM_BAG_SLOTS = 4

G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
G.tinsert = table.insert
G.strsplit = function(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
    return unpack(out)
end
G.date, G.time = os.date, os.time
G.hooksecurefunc = function() end
stub.printed = {}
G.print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    table.insert(stub.printed, table.concat(parts, " "))
end

G.GetTime = function() return S.now end
G.GetGameTime = function() return 20, 15 end
G.InCombatLockdown = function() return false end
G.IsInGroup = function(cat) if cat == G.LE_PARTY_CATEGORY_INSTANCE then return false end return S.inGroup end
G.IsInRaid = function() return S.inRaid end
G.IsInGuild = function() return S.inGuild end
G.UnitIsGroupLeader = function() return S.leader end
G.UnitIsGroupAssistant = function() return S.assist end
G.GetNumGroupMembers = function() return S.inGroup and 5 or 0 end
G.GetRaidRosterInfo = function() end
G.UnitName = function() return S.playerName end
G.GetUnitName = function() return S.playerName end
G.UnitClass = function() return "Shaman", S.playerClass end
G.UnitExists = function(u) return u == "player" end
G.UnitIsConnected = function() return true end
G.UnitIsUnit = function(a, b) return a == b end
G.DoReadyCheck = function() stub.readyCheck = true end

G.C_Timer = {
    After = function(_, fn) table.insert(timers, fn) end,
    NewTimer = function(_, fn) local t = { Cancel = function() end } table.insert(timers, fn) return t end,
    NewTicker = function() return { Cancel = function() end } end,
}
-- Runs the callbacks queued so far (not ones they queue themselves).
function stub.flushTimers()
    local pending = timers
    timers = {}
    for _, fn in ipairs(pending) do fn() end
end

G.C_ChatInfo = {
    SendChatMessage = function(text, chan, _, target) table.insert(stub.sent, { text, chan, target }) end,
    SendAddonMessage = function(prefix, text, chan, target)
        table.insert(stub.addonSent, { prefix, text, chan, target })
        return true
    end,
    RegisterAddonMessagePrefix = function() end,
}
G.C_AddOns = {
    GetAddOnMetadata = function(_, field) return stub.meta and stub.meta[field] end,
}

------------------------------------------------------------------------
-- Loading
------------------------------------------------------------------------
function stub.ReadToc(path)
    local files, meta = {}, {}
    for line in io.lines(path) do
        local k, v = line:match("^##%s*([%w%-]+):%s*(.-)%s*$")
        if k then meta[k] = v
        elseif line:match("%.lua%s*$") and not line:match("^#") then
            table.insert(files, (line:gsub("\\", "/"):gsub("%s+$", "")))
        end
    end
    return files, meta
end

function stub.LoadAddon(root, name)
    local files, meta = stub.ReadToc(root .. "/" .. name .. ".toc")
    stub.meta = meta
    local ns = {}
    for _, f in ipairs(files) do
        local chunk = assert(loadfile(root .. "/" .. f))
        chunk(name, ns)
    end
    return ns, files, meta
end

function stub.FireEvent(frame, event, ...)
    frame:Fire("OnEvent", event, ...)
end

return stub
