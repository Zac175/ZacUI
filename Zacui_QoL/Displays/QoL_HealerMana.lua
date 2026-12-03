-- QoL_HealerMana - the group's healers and their mana, as a small list on
-- the screen, lowest first:
--     Healers          64%
--     Supacoffi        31%
--     Airheart         88%
-- for the question asked before every pull: do the healers have mana.
-- Off by default (Quality of life > On screen).
-- Part of ZacUI; load order is set by the TOC.
--
-- WHO IS A HEALER. Where the group has roles set (anyone marked as a
-- healer), those players. Otherwise every member of a class that can heal
-- (priest, druid, shaman, paladin; on Retail monk and evoker too) whose
-- power right now is mana - so a druid in cat or bear form is left out
-- while it is in that form. A class can be left off on the page.
--
-- COST: nothing while off, alone, or (if set) outside a raid. On: one look
-- at the group a second (three reads a member), no power events at all.
-- A value the game hides (WoW Forever, in a fight) reads "?".

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local QoL = ns.QoL
if not QoL then return end

local HM = {}
QoL.HealerMana = HM

local OWN_ID = "qol_healer_mana"
local MOVER = "qolhealermana"
local TICK = 1
local MANA = 0
HM.FONT_DEFAULTS = { size = 12, outline = "outline", shadow = false }
HM.ROWS, HM.WIDTH = 8, 150
HM.CLASSES = { "PRIEST", "DRUID", "SHAMAN", "PALADIN", "MONK", "EVOKER" }
HM.CLASS_LABEL = { PRIEST = "Priests", DRUID = "Druids", SHAMAN = "Shamans", PALADIN = "Paladins", MONK = "Monks", EVOKER = "Evokers" }
HM.COLORS = { plenty = { 0.35, 0.9, 0.35 }, low = { 1, 0.85, 0.3 }, empty = { 1, 0.3, 0.3 }, gone = { 0.55, 0.55, 0.55 } }
HM.LOW, HM.EMPTY = 50, 20

local function Hidden(v) return ns.IsSecret and ns.IsSecret(v) or false end

-- ============================================================
-- SETTINGS (qol.healerMana; nothing saved = off)
-- ============================================================
local function DB()
    local q = QoL.DB()
    if type(q.healerMana) ~= "table" then q.healerMana = {} end
    return q.healerMana
end
HM.DB = DB
local function Allowed() return not (ns.FeatureOn and not ns.FeatureOn(OWN_ID)) end
function HM.On() return Allowed() and QoL.enabled == true and DB().enabled == true end
function HM.Rows() return math.max(1, math.min(20, tonumber(DB().rows) or HM.ROWS)) end
function HM.Width() return math.max(90, math.min(300, tonumber(DB().width) or HM.WIDTH)) end
function HM.ClassOn(class)
    local c = DB().classes
    return not (type(c) == "table" and c[class] == false)
end
-- the classes this game version has
function HM.Classes()
    local out = {}
    for _, c in ipairs(HM.CLASSES) do
        if RAID_CLASS_COLORS == nil or RAID_CLASS_COLORS[c] then out[#out + 1] = c end
    end
    return out
end
function HM.Color(key)
    local c = DB()["c_" .. key]
    if type(c) == "table" and ns.ColorOf then return ns.ColorOf(c) end
    local d = HM.COLORS[key] or HM.COLORS.plenty
    return d[1], d[2], d[3]
end
function HM.Key(pct)
    if pct >= HM.LOW then return "plenty" end
    if pct >= HM.EMPTY then return "low" end
    return "empty"
end

-- ============================================================
-- THE HEALERS
-- ============================================================
local CAN_HEAL = {}
for _, c in ipairs(HM.CLASSES) do CAN_HEAL[c] = true end
local found, pool = {}, {}

-- the list: { name, class, pct | nil (hidden), state = nil | "dead" | "off" },
-- lowest mana first, the dead and the offline last. Shared, read-only.
function HM.Scan()
    local units = ns.Roster and ns.Roster.Units and ns.Roster.Units() or {}
    local roles = false
    if UnitGroupRolesAssigned then
        for i = 1, #units do
            if UnitGroupRolesAssigned(units[i]) == "HEALER" then roles = true break end
        end
    end
    local n = 0
    for i = 1, #units do
        local u = units[i]
        local _, class = UnitClass(u)
        local take
        if roles then take = UnitGroupRolesAssigned(u) == "HEALER"
        else take = class and CAN_HEAL[class] and HM.ClassOn(class) end
        if take then
            local state = (UnitIsConnected and not UnitIsConnected(u)) and "off"
                or (UnitIsDeadOrGhost and UnitIsDeadOrGhost(u)) and "dead" or nil
            local pct
            local kind = UnitPowerType and UnitPowerType(u)
            if not state and not roles and kind ~= nil and not Hidden(kind) and kind ~= MANA then
                take = false                 -- (a druid in a form: not healing right now)
            elseif not state then
                local cur, max = UnitPower(u, MANA), UnitPowerMax(u, MANA)
                if not (Hidden(cur) or Hidden(max)) and max and max > 0 then pct = cur / max * 100 end
            end
            if take then
                n = n + 1
                local e = pool[n]
                if not e then e = {} pool[n] = e end
                e.name = (ns.ShortName and ns.ShortName(UnitName(u))) or UnitName(u) or "?"
                e.class, e.pct, e.state = class, pct, state
                found[n] = e
            end
        end
    end
    for i = #found, n + 1, -1 do found[i] = nil end
    table.sort(found, HM.Before)
    return found
end
function HM.Before(a, b)
    if (a.state ~= nil) ~= (b.state ~= nil) then return b.state ~= nil end
    local pa, pb = a.pct or 101, b.pct or 101
    if pa ~= pb then return pa < pb end
    return a.name < b.name
end
-- the average of the healers who are alive, online and readable (nil: none)
function HM.Average(list)
    local sum, n = 0, 0
    for i = 1, #list do
        local e = list[i]
        if not e.state and e.pct then sum, n = sum + e.pct, n + 1 end
    end
    if n == 0 then return nil end
    return sum / n
end

-- ============================================================
-- THE LIST ON SCREEN
-- ============================================================
local frame, ticker
local lines = {}
local function Frame()
    if frame then return frame end
    frame = CreateFrame("Frame", "ZacUIHealerMana", UIParent)
    frame:SetSize(HM.WIDTH, 20)
    frame:SetFrameStrata("MEDIUM")
    frame:EnableMouse(false)
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", -320, 60)
    if ns.ApplyMover then ns.ApplyMover(MOVER) end
    return frame
end
HM.Frame = function() return frame end

local function FontOf(fs)
    if ns.ApplyFontSpec then ns.ApplyFontSpec(fs, DB().font, HM.FONT_DEFAULTS)
    elseif ns.HouseFont then ns.HouseFont(fs, 12, "OUTLINE")
    else fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE") end
end
local function Line(i)
    local l = lines[i]
    if l then return l end
    l = { left = frame:CreateFontString(nil, "OVERLAY"), right = frame:CreateFontString(nil, "OVERLAY") }
    l.left:SetJustifyH("LEFT")
    l.right:SetJustifyH("RIGHT")
    if l.left.SetWordWrap then l.left:SetWordWrap(false) end
    FontOf(l.left)
    FontOf(l.right)
    lines[i] = l
    return l
end
local function Style()
    if not frame then return end
    for i = 1, #lines do FontOf(lines[i].left) FontOf(lines[i].right) end
end
local function RowHeight()
    local f = DB().font
    return ((type(f) == "table" and tonumber(f.size)) or HM.FONT_DEFAULTS.size) + 3
end

-- draws a list (the live one, or the Test button's); returns the rows drawn
function HM.Paint(list)
    if not frame then return 0 end
    local w, h = HM.Width(), RowHeight()
    local row = 0
    local function Put(leftText, lr, lg, lb, rightText, rr, rg, rb)
        row = row + 1
        local l = Line(row)
        l.left:ClearAllPoints()
        l.left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(row - 1) * h)
        l.left:SetWidth(w - 44)
        l.right:ClearAllPoints()
        l.right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -(row - 1) * h)
        l.left:SetText(leftText)
        l.left:SetTextColor(lr, lg, lb)
        l.right:SetText(rightText)
        l.right:SetTextColor(rr, rg, rb)
        l.left:Show()
        l.right:Show()
    end
    if DB().header ~= false then
        local avg = HM.Average(list)
        local r, g, b = 1, 1, 1
        if avg then r, g, b = HM.Color(HM.Key(avg)) end
        Put("Healers", 1, 1, 1, avg and string.format("%d%%", avg + 0.5) or "--", r, g, b)
    end
    local max = HM.Rows()
    for i = 1, math.min(#list, max) do
        local e = list[i]
        local cr, cg, cb = ns.ClassColor(e.class)
        if e.state then
            local r, g, b = HM.Color("gone")
            Put(e.name, r, g, b, e.state, r, g, b)
        elseif e.pct then
            Put(e.name, cr, cg, cb, string.format("%d%%", e.pct + 0.5), HM.Color(HM.Key(e.pct)))
        else
            Put(e.name, cr, cg, cb, "?", HM.Color("gone"))
        end
    end
    for i = row + 1, #lines do lines[i].left:Hide() lines[i].right:Hide() end
    frame:SetSize(w, math.max(h, row * h))
    return row
end

local function StopTick() if ticker then ticker:Cancel() ticker = nil end end
function HM.Ticking() return ticker ~= nil end

local testing = false
local function Wanted()
    if not HM.On() then return false end
    if not (IsInGroup and IsInGroup()) then return false end
    if DB().raidOnly and not (IsInRaid and IsInRaid()) then return false end
    return true
end
local function Tick()
    if testing or not frame then return end
    local list = HM.Scan()
    if #list == 0 then frame:Hide() return end
    HM.Paint(list)
    frame:Show()
end
function HM.Update()
    if testing then return true end
    if not Wanted() then
        StopTick()
        if frame then frame:Hide() end
        return false
    end
    Frame()
    Tick()
    if not ticker then
        ticker = C_Timer.NewTicker(TICK, Tick)
        if ns.Profiler and ns.Profiler.TrackTicker then ns.Profiler.TrackTicker(ticker, "qol.healermana") end
    end
    return true
end

HM.SAMPLE = {
    { name = "Supacoffi", class = "PRIEST", pct = 31 }, { name = "Airheart", class = "DRUID", pct = 64 },
    { name = "Totemgang", class = "SHAMAN", pct = 88 }, { name = "Trydying", class = "PRIEST", state = "dead" },
}
function HM.Test()
    Frame() Style()
    testing = true
    HM.Paint(HM.SAMPLE)
    frame:Show()
    C_Timer.After(6, function()
        if HM._sampling then return end
        testing = false
        HM.Update()
    end)
end

-- EDIT MODE (2026-12-02): the sample healers stay on screen while Edit
-- Mode is open, so its box shows what is being placed
function HM.Sample(on)
    if on then
        if not HM.On() then return end
        Frame() Style()
        testing, HM._sampling = true, true
        HM.Paint(HM.SAMPLE)
        frame:Show()
    elseif HM._sampling then
        testing, HM._sampling = false, nil
        HM.Update()
    end
end

local ev
function HM.Apply()
    if not HM.On() then
        if ev then ev:UnregisterAllEvents() end
        if ns.Roster and ns.Roster.On then ns.Roster.On("QoL.healerMana", nil) end
        HM.Update()
        return
    end
    if not ev then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function() HM.Update() end)
    end
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    if ns.Roster and ns.Roster.On then ns.Roster.On("QoL.healerMana", function() HM.Update() end) end
    if not frame then Frame() frame:Hide() end
    Style()
    HM.Update()
end
function HM.Registered(e) return ev ~= nil and ev:IsEventRegistered(e) or false end

local function Live() if QoL.enabled then HM.Apply() end end
HM.Live = Live
if Allowed() then
    if ns.RegisterMover then
        ns.RegisterMover(MOVER, "Healer mana", function() return frame end, "CENTER", -320, 60, nil, { own = true,
            on = HM.On, sample = HM.Sample, about = "Your healers' mana",
            sizes = function()
                return { { label = "Text size", unit = "px", min = 8, max = 28, step = 1, fine = 1, def = HM.FONT_DEFAULTS.size,
                    get = function()
                        local f = DB().font
                        return (type(f) == "table" and tonumber(f.size)) or HM.FONT_DEFAULTS.size
                    end,
                    set = function(v)
                        local d = DB()
                        if type(d.font) ~= "table" then d.font = {} end
                        d.font.size = v
                        HM.Apply()
                    end } }
            end })
    end
    local base = QoL.EnableAutomation
    function QoL.EnableAutomation(...)
        if base then base(...) end
        pcall(HM.Apply)
    end
end

-- ============================================================
-- THE PAGE: Quality of life > On screen
-- ============================================================
local function AddTab(page, tab, label, build)
    if ns.AddPageTab then return ns.AddPageTab(page, tab, label, build) end
    ns.PageTabs = ns.PageTabs or {}
    local l = ns.PageTabs[page] or {}
    ns.PageTabs[page] = l
    l[#l + 1] = { tab = tab, label = label, build = build }
end

local view = setmetatable({}, {
    __index = function(_, k) return DB()[k] end,
    __newindex = function(_, k, v) DB()[k] = v end,
})

AddTab("qol", "onscreen", "On screen", function(L)
    if not Allowed() then return end
    local UI = ns.UI
    local Kit = ns.CorePageKit
    local d = DB()
    local function Changed()
        Live()
        if ns.RefreshConfig then ns.RefreshConfig() end
    end
    L:Card("Healer mana")
    local on = UI.Checkbox(L.current, "Show the group's healers and their mana", d.enabled == true, function(v)
        d.enabled = v and true or nil
        Changed()
    end, { tooltip = "A small list, lowest mana first. Where the group has roles set, the players marked as healers; "
        .. "otherwise the healing classes, a druid only while it is not in a form." })
    L:Row(on, 17)
    local kids = {}
    kids[#kids + 1] = UI.Checkbox(L.current, "Only in a raid", d.raidOnly == true, function(v)
        d.raidOnly = v and true or nil
        Live()
    end)
    kids[#kids + 1] = UI.Checkbox(L.current, "A first line with their average", d.header ~= false, function(v)
        d.header = (not v) and false or nil
        Live()
    end)
    for _, class in ipairs(HM.Classes()) do
        kids[#kids + 1] = UI.Checkbox(L.current, HM.CLASS_LABEL[class], HM.ClassOn(class), function(v)
            if v then
                if type(d.classes) == "table" then
                    d.classes[class] = nil
                    if next(d.classes) == nil then d.classes = nil end
                end
            else
                if type(d.classes) ~= "table" then d.classes = {} end
                d.classes[class] = false
            end
            Live()
        end)
    end
    kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = 1, max = 20, step = 1,
        value = HM.Rows(), label = "Healers listed",
        onChange = function(v) d.rows = (v ~= HM.ROWS) and v or nil Live() end })
    kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = 90, max = 300, step = 5,
        value = HM.Width(), label = "Width",
        onChange = function(v) d.width = (v ~= HM.WIDTH) and v or nil Live() end })
    for _, k in ipairs({ { "plenty", "Half or more" }, { "low", "Under half" }, { "empty", "Under a fifth" }, { "gone", "Dead or offline" } }) do
        kids[#kids + 1] = UI.ColorPicker(L.current, { label = k[2],
            get = function() local r, g, b = HM.Color(k[1]) return r, g, b, 1 end,
            set = function(r, g, b) d["c_" .. k[1]] = { r = r, g = g, b = b, a = 1 } Live() end })
    end
    kids[#kids + 1] = UI.Button(L.current, "Test", { width = 80,
        tooltip = "Shows the list with made-up healers for a few seconds.", onClick = function() HM.Test() end })
    L:Dependent(kids, d.enabled == true, 1, nil, "Show the group's healers and their mana")
    if Kit then
        Kit.Font(L, "Text", function() return view end, "font", HM.FONT_DEFAULTS,
            { sample = "Healers 64%", after = function() Live() end })
        if Kit.Mover and ns.MOVERS and ns.MOVERS[MOVER] then Kit.Mover(L, MOVER, "the list") end
    end
    L:EndCard()
end)

if ns.AddMenuKeywords then
    ns.AddMenuKeywords("qol", "healer mana healers list oom out of mana raid mana priest druid shaman paladin")
end
