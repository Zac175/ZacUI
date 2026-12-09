-- Blz_InfoBars - bars of your own, filled with the chat bar's numbers
-- (gold, durability, bag space, latency, frames, clock, coordinates,
-- group, guild, friends and the LibDataBroker blocks Chat_LDB adds).
-- Part of ZacUI; load order is set by the TOC (after Blz_Chat and
-- Chat_LDB, whose list of numbers - ns.Chat.ITEMS - these bars read).
--
-- (2026-12-07, the EllesmereUI comparison: "do all of it") Nothing is
-- made until you add a bar on the Chat page's Info bars tab, so nobody's
-- screen changes on an update.
--
-- SAVED (ZacUIDB.infoBars, in the Chat section of a profile):
--   bars = { b1 = BAR, b3 = BAR, ... }   one per slot, b1 .. b4; the slot
--                                         is the bar's Edit Mode box
--                                         ("infobar1" .. "infobar4")
--   BAR = { name, on, blocks = { item ids in order }, width, height,
--           align ("spread" | "left" | "center" | "right"), lines,
--           font (a font spec), chrome (UIF_Custom), visibility (UIF_Custom) }
-- A field left out reads DEF below.
--
-- THE WORK: one ticker every half second, running only while a bar is
-- shown; each number is read at its own pace (the item's `every`).

local _, ns = ...

local type, pairs, ipairs, tonumber, tostring, pcall = type, pairs, ipairs, tonumber, tostring, pcall
local math_floor, math_max, math_ceil = math.floor, math.max, math.ceil

local IB = {}
ns.InfoBars = IB

local MAX = 4
IB.MAX = MAX
local STEP = 0.5

-- what a field left out means
local DEF = {
    width = 320, height = 20, align = "spread", lines = true,
}
IB.DEF = DEF
-- a new bar's numbers
local START = { "gold", "dur", "bags", "fps", "ms", "clock" }
-- its look until changed: the chat bar's dark strip with a black edge
local CHROME_DEF = {
    bgColor = { r = 0, g = 0, b = 0, a = 0.6 },
    borderSize = 1, borderColor = { r = 0, g = 0, b = 0, a = 1 },
}
IB.CHROME_DEF = CHROME_DEF
local function Code(cat, key) return "|cff" .. ns.Hex(ns.GetColor(cat, key)) end

local built = {}        -- slot -> frame
local ticker
local registered = {}   -- slot -> true once its Edit Mode box exists

-- ============================================================
-- SETTINGS
-- ============================================================
local function Root(make)
    local r = ZacUIDB.infoBars
    if type(r) ~= "table" then
        if not make then return nil end
        r = {}
        ZacUIDB.infoBars = r
    end
    if type(r.bars) ~= "table" then
        if not make then return nil end
        r.bars = {}
    end
    return r
end

local function KeyOf(slot) return "b" .. slot end

function IB.Bar(slot)
    local r = Root(false)
    local b = r and r.bars[KeyOf(slot)]
    return type(b) == "table" and b or nil
end

local function Val(bar, k)
    local v = bar and bar[k]
    if v == nil then return DEF[k] end
    return v
end
IB.Val = Val

-- the slots that hold a bar, in order
function IB.Slots()
    local out = {}
    for s = 1, MAX do if IB.Bar(s) then out[#out + 1] = s end end
    return out
end

function IB.NameOf(slot)
    local b = IB.Bar(slot)
    local n = b and type(b.name) == "string" and b.name ~= "" and b.name
    return n or ("Info bar " .. slot)
end

local function Items() return ns.Chat.ITEMS end
local function ItemById(id)
    for _, it in ipairs(Items()) do
        if it.id == id then return it end
    end
    return nil
end
IB.ItemById = ItemById
function IB.Items() return Items() end

-- ============================================================
-- DRAWING
-- ============================================================
local function StyleText(fs, bar)
    local UI = ns.UI
    local f = ZacUIDB.font
    local outline = (f and f.outline == "NONE") and "none" or "outline"
    ns.ApplyFontSpec(fs, bar and bar.font, { size = UI.F.SMALL + ((f and f.delta) or 0),
        outline = outline, shadow = true })
end

-- the upper half of the screen: tooltips open below the bar
local function TipBelow(f)
    local _, y = f:GetCenter()
    local h = UIParent and UIParent:GetHeight()
    return y and h and y > h / 2
end

local function OpenSettings(slot)
    ZacUIDB.config = ZacUIDB.config or {}
    ZacUIDB.config.tabs = ZacUIDB.config.tabs or {}
    ZacUIDB.config.tabs.chat = "infobars"
    ZacUIDB.config.infoBarPick = slot
    pcall(ns.OpenConfig, "chat")
end
IB.OpenSettings = OpenSettings

local function NewCell(f, slot)
    local c = CreateFrame("Button", nil, f)
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.text:SetPoint("CENTER", 0, 0)
    c.text:SetWordWrap(false)
    c.rule = c:CreateTexture(nil, "ARTWORK")
    c.rule._zui_own = true
    c.rule:SetTexture(ns.FLAT or "Interface\\Buttons\\WHITE8X8")
    c.rule:SetWidth(1)
    c.rule:SetPoint("TOPLEFT", 0, -4)
    c.rule:SetPoint("BOTTOMLEFT", 0, 4)
    c._now = ""
    c:SetScript("OnEnter", function(self)
        local it = self._it
        if not (it and it.tip) then return end
        self._zTipAnchor = TipBelow(f) and "ANCHOR_BOTTOM" or "ANCHOR_TOP"
        local ok = pcall(it.tip, self)
        if ok and GameTooltip:IsOwned(self) then
            if self._zTipAnchor == "ANCHOR_BOTTOM" and GameTooltip.SetAnchorType then
                GameTooltip:SetAnchorType("ANCHOR_BOTTOM")
            end
            GameTooltip:AddLine(" ")
            local g = ns.GetColor("text", "gray")
            GameTooltip:AddLine("Right-click: this bar's settings", g.r, g.g, g.b, true)
            GameTooltip:Show()
        else
            GameTooltip:Hide()
        end
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:SetScript("OnClick", function(self, button)
        if button == "RightButton" then OpenSettings(slot) return end
        local it = self._it
        if it and it.click then pcall(it.click, self, button) end
    end)
    return c
end

-- read every number now (texts only; Layout places them)
local function ReadAll(f, force)
    local changed = false
    for _, c in ipairs(f.cells) do
        local it = c._it
        if it then
            c._t = (c._t or 99) + (force and 99 or STEP)
            if c._t >= (it.every or 1) and not c._dead then
                c._t = 0
                local ok, text = pcall(it.text)
                if not ok then c._dead = tostring(text) text = "" end
                text = text or ""
                if text ~= c._now then
                    c._now = text
                    c.text:SetText(text)
                    changed = true
                end
            end
        end
    end
    return changed
end

local function Layout(f)
    local bar = f.bar
    local W, H = f:GetWidth() or 0, f:GetHeight() or 0
    local align = Val(bar, "align")
    local lines = Val(bar, "lines")
    local live = {}
    for _, c in ipairs(f.cells) do
        if c._it and c._now ~= "" then live[#live + 1] = c else c:Hide() end
    end
    local n = #live
    if n == 0 then return end
    local pad = 8
    if align == "spread" then
        local cw = W / n
        for i, c in ipairs(live) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * cw, 0)
            c:SetSize(math_max(1, cw), H)
            c.rule:SetShown(lines and i > 1)
            c:Show()
        end
        return
    end
    local widths, total = {}, 0
    for i, c in ipairs(live) do
        widths[i] = math_ceil((c.text:GetStringWidth() or 0) + 2 * pad)
        total = total + widths[i]
    end
    local x = 0
    if align == "center" then x = math_floor((W - total) / 2)
    elseif align == "right" then x = W - total end
    if x < 0 then x = 0 end
    for i, c in ipairs(live) do
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
        c:SetSize(widths[i], H)
        c.rule:SetShown(lines and i > 1)
        c:Show()
        x = x + widths[i]
    end
end

local function AnyShown()
    for _, f in pairs(built) do
        if f:IsShown() then return true end
    end
    return false
end

local function Tick()
    for _, f in pairs(built) do
        if f:IsShown() and ReadAll(f) then Layout(f) end
    end
    if not AnyShown() and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local function StartTicker()
    if ticker then return end
    ticker = C_Timer.NewTicker(STEP, Tick)
    ns.Profiler.TrackTicker(ticker, "infobars")
end

local function DefaultSpot(slot) return "TOP", 0, -2 - (slot - 1) * 24 end
local function PlaceAtDefault(f, slot)
    local p, x, y = DefaultSpot(slot)
    f:ClearAllPoints()
    f:SetPoint(p, UIParent, p, x, y)
end

local function Frame(slot)
    local f = built[slot]
    if f then return f end
    f = CreateFrame("Frame", "ZacUIInfoBar" .. slot, UIParent)
    PlaceAtDefault(f, slot)
    f:SetFrameStrata("LOW")
    f:SetClampedToScreen(true)
    f.slot = slot
    f.cells = {}
    ns.ZUI.skinned[f] = true
    f:SetScript("OnShow", StartTicker)
    built[slot] = f
    return f
end

local function Register(slot)
    if registered[slot] then return end
    registered[slot] = true
    local p, x, y = DefaultSpot(slot)
    ns.RegisterMover("infobar" .. slot, IB.NameOf(slot), function() return built[slot] end, p, x, y, nil, {
        page = "chat", tab = "infobars",
        on = function()
            local b = IB.Bar(slot)
            return (b and b.on ~= false) and true or false
        end,
        about = "A bar of numbers you filled yourself",
        find = "info bars",
    })
    pcall(ns.ApplyMover, "infobar" .. slot)
end

-- build or update one slot from its saved bar (nil: put it away)
function IB.Apply(slot)
    local bar = IB.Bar(slot)
    local f = built[slot]
    if not bar or bar.on == false then
        if f then
            f:Hide()
            ns.Visibility.Unregister(f)
        end
        return
    end
    f = Frame(slot)
    f.bar = bar
    Register(slot)
    -- the label Edit Mode shows follows a rename
    local m = ns.MOVERS["infobar" .. slot]
    if m then m.label = IB.NameOf(slot) end
    f:SetSize(tonumber(Val(bar, "width")) or DEF.width, tonumber(Val(bar, "height")) or DEF.height)
    ns.ApplyChrome(f, bar.chrome, CHROME_DEF)
    -- the numbers, in the saved order (an id no longer known is skipped)
    local list = type(bar.blocks) == "table" and bar.blocks or {}
    local i = 0
    for _, id in ipairs(list) do
        local it = ItemById(id)
        if it then
            i = i + 1
            local c = f.cells[i] or NewCell(f, slot)
            f.cells[i] = c
            if c._it ~= it then c._it, c._now, c._t, c._dead = it, "", 99, nil c.text:SetText("") end
            StyleText(c.text, bar)
            local tc = ns.GetColor("text", "normal")
            c.text:SetTextColor(tc.r, tc.g, tc.b)
            local g = ns.GetColor("text", "gray")
            c.rule:SetVertexColor(g.r, g.g, g.b, 0.35)
        end
    end
    for j = i + 1, #f.cells do
        local c = f.cells[j]
        c._it, c._now = nil, ""
        c:Hide()
    end
    f:Show()
    ns.Visibility.Register(f, function() local b = IB.Bar(slot) return b and b.visibility end,
        { control = "shown" })
    ReadAll(f, true)
    Layout(f)
    StartTicker()
end

function IB.ApplyAll()
    for s = 1, MAX do IB.Apply(s) end
end

-- ============================================================
-- MAKING, NAMING, REMOVING (the Chat page's Info bars tab)
-- ============================================================
function IB.Add()
    local r = Root(true)
    if not r then return nil end
    for s = 1, MAX do
        if not r.bars[KeyOf(s)] then
            local blocks = {}
            for _, id in ipairs(START) do
                if ItemById(id) then blocks[#blocks + 1] = id end
            end
            r.bars[KeyOf(s)] = { name = "Info bar " .. s, on = true, blocks = blocks }
            -- a slot used before starts at its own default spot
            if ZacUIDB.movers then ZacUIDB.movers["infobar" .. s] = nil end
            if built[s] then PlaceAtDefault(built[s], s) end
            IB.Apply(s)
            return s
        end
    end
    return nil
end

function IB.Remove(slot)
    local r = Root(false)
    if not r then return end
    r.bars[KeyOf(slot)] = nil
    if ZacUIDB.movers then ZacUIDB.movers["infobar" .. slot] = nil end
    IB.Apply(slot)
    if next(r.bars) == nil then ZacUIDB.infoBars = nil end
end

function IB.Rename(slot, name)
    local b = IB.Bar(slot)
    if not b then return end
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    b.name = (name ~= "") and name or nil
    IB.Apply(slot)
end

-- the numbers on a bar: add one at the end, take one off, move one along
function IB.AddBlock(slot, id)
    local b = IB.Bar(slot)
    if not (b and ItemById(id)) then return end
    if type(b.blocks) ~= "table" then b.blocks = {} end
    for _, have in ipairs(b.blocks) do if have == id then return end end
    b.blocks[#b.blocks + 1] = id
    IB.Apply(slot)
end
function IB.RemoveBlock(slot, i)
    local b = IB.Bar(slot)
    if not (b and type(b.blocks) == "table" and b.blocks[i]) then return end
    table.remove(b.blocks, i)
    IB.Apply(slot)
end
function IB.MoveBlock(slot, i, by)
    local b = IB.Bar(slot)
    local t = b and b.blocks
    local j = i + by
    if not (type(t) == "table" and t[i] and t[j]) then return end
    t[i], t[j] = t[j], t[i]
    IB.Apply(slot)
end

-- for /zui and the tests
function IB.Frame(slot) return built[slot] end
function IB.CellTexts(slot)
    local f, out = built[slot], {}
    if not f then return out end
    for _, c in ipairs(f.cells) do
        if c._it and c:IsShown() then out[#out + 1] = c._now end
    end
    return out
end

-- ============================================================
-- THE CHAT PAGE: a tab of its own (ns.AddPageTab, like the other chat
-- files). Builds on every page rebuild and once, unseen, for the search:
-- looking writes nothing.
-- ============================================================
local function InfoBarsTab(L)
    local UI, Kit = ns.UI, ns.CorePageKit
    -- (which bar the tab shows: the settings window's own bookkeeping;
    -- written only on a click, never by looking)
    local function CfgUI()
        ZacUIDB.config = ZacUIDB.config or {}
        return ZacUIDB.config
    end
    local cfgUI = ZacUIDB.config or {}
    local slots = IB.Slots()
    local pick = tonumber(cfgUI.infoBarPick)
    if not (pick and IB.Bar(pick)) then pick = slots[1] end
    local function Again() ns.RefreshConfig() end

    L:Card("Info bars")
    L:Desc("Bars of your own with the chat bar's numbers on them - gold, durability, bag space, "
        .. "latency, frames, the clock, coordinates, your group, guild and friends, and other "
        .. "addons' blocks. Up to " .. IB.MAX .. ". Move them in Edit Mode (/zui edit); right-click "
        .. "a bar for these settings.")
    for _, s in ipairs(slots) do
        local b = IB.Bar(s)
        local mark = (s == pick) and Code("text", "gold") .. "> |r" or ""
        local off = (b and b.on == false) and "  " .. Code("text", "gray") .. "(off)|r" or ""
        Kit.Buttons(L, {
            { mark .. IB.NameOf(s) .. off, 220, function() CfgUI().infoBarPick = s Again() end,
              "Pick this bar to set it up below." },
            { "Remove", 80, function()
                IB.Remove(s)
                if cfgUI.infoBarPick == s then CfgUI().infoBarPick = nil end
                Again()
            end, "Takes the bar away, with its settings and its spot." },
        })
    end
    if #slots == 0 then L:Desc(Code("text", "gray") .. "No bars yet.|r") end
    local add = Kit.Buttons(L, {
        { "Add a bar", 120, function()
            local s = IB.Add()
            if s then CfgUI().infoBarPick = s end
            Again()
        end, "A new bar at the top of the screen with gold, durability, bags, frames, latency and the clock." },
    })
    if #slots >= IB.MAX then UI.SetEnabled(add, false, "Four bars is the most.") end
    L:EndCard()

    local bar = pick and IB.Bar(pick)
    if not bar then return end
    local slot = pick
    local function T() return IB.Bar(slot) or {} end
    local function Apply() IB.Apply(slot) end

    L:Card(IB.NameOf(slot))
    L:Add(UI.Field(L.current, "Name", function(h)
        return UI.EditBox(h, { width = 220, height = 20, hint = "Name",
            text = bar.name or "", onChange = function(v) IB.Rename(slot, v) end,
            onEnter = function(v) IB.Rename(slot, v) Again() end })
    end, { width = 220 }), 6)
    Kit.Check(L, "Show this bar", T, "on", nil, { defaultOn = true, after = Apply })
    Kit.Slider(L, "Width", T, "width", { min = 80, max = 1600, step = 2,
        get = function(v) return v or IB.DEF.width end, after = Apply })
    Kit.Slider(L, "Height", T, "height", { min = 12, max = 48, step = 1,
        get = function(v) return v or IB.DEF.height end, after = Apply })
    Kit.Choice(L, "Numbers sit", T, "align", {
        { text = "Spread evenly", value = "spread" },
        { text = "From the left", value = "left" },
        { text = "In the middle", value = "center" },
        { text = "From the right", value = "right" },
    }, nil, { after = Apply })
    Kit.Check(L, "Lines between the numbers", T, "lines", nil, { defaultOn = true, after = Apply })
    Kit.Mover(L, "infobar" .. slot, IB.NameOf(slot))
    L:EndCard()

    L:Card("What it shows")
    L:Desc("Left to right. A number with nothing to say (no group, no guild, no coordinates in an "
        .. "instance) steps aside until it has. Hover one on the bar for more; click does what it "
        .. "does on the chat bar.")
    local blocks = type(bar.blocks) == "table" and bar.blocks or {}
    local have = {}
    for i, id in ipairs(blocks) do
        local it = IB.ItemById(id)
        have[id] = true
        if it then
            Kit.Buttons(L, {
                { it.label or id, 200, function() end, it.sample and ("Looks like: " .. it.sample) or nil },
                { "<", 30, function() IB.MoveBlock(slot, i, -1) Again() end, "Move left" },
                { ">", 30, function() IB.MoveBlock(slot, i, 1) Again() end, "Move right" },
                { "Remove", 80, function() IB.RemoveBlock(slot, i) Again() end },
            })
        end
    end
    local addItems = {}
    for _, it in ipairs(IB.Items()) do
        if not have[it.id] then addItems[#addItems + 1] = { text = it.label or it.id, value = it.id } end
    end
    if #addItems > 0 then
        local f = UI.Field(L.current, "Add a number", function(h)
            return UI.Dropdown(h, { width = 220,
                items = function() return addItems end,
                selected = function() return "Pick one" end,
                onSelect = function(v) IB.AddBlock(slot, v) Again() end })
        end, { width = 220 })
        L:Add(f, 6)
    end
    L:EndCard()

    L:Card("Look")
    Kit.Font(L, "Text", T, "font", { size = UI.F.SMALL }, { after = Apply,
        desc = "Every number keeps its own colours (red durability, green latency and so on)." })
    local cg, cs = ns.CustomAccess(T, "chrome", nil, Apply)
    L:Add(UI.ChromePicker(L.current, { width = UI.CardInnerWidth(L), get = cg, set = cs,
        defaults = IB.CHROME_DEF }), 6)
    L:EndCard()

    L:Card("When it shows")
    local vg, vs = ns.CustomAccess(T, "visibility", nil, Apply)
    L:Add(UI.VisibilityPicker(L.current, { width = UI.CardInnerWidth(L), get = vg, set = vs }), 6)
    L:EndCard()
end

ns.AddPageTab("chat", "infobars", "Info bars", InfoBarsTab)

-- ============================================================
-- LOAD
-- ============================================================
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    -- (after the chat and other addons' blocks are in: a tick later)
    C_Timer.After(0, function() pcall(IB.ApplyAll) end)
    -- (other addons' blocks that arrive late - Chat_LDB docks them as
    -- they register: once more when the login has settled)
    C_Timer.After(5, function() if next(IB.Slots()) then pcall(IB.ApplyAll) end end)
end)
