-- QoL_CombatTimer - how long this fight has run, as a small text on the
-- screen: "1:23". It starts when you enter combat, stops when you leave
-- it, stays for a few seconds in its "after" colour so the fight's
-- length can be read, then goes.
-- Off by default (Quality of life > On screen).
-- Part of ZacUI; load order is set by the TOC.
--
-- COST: nothing while off. On: two combat events, and one 0.25 s ticker
-- only while a fight runs (the text is rewritten when the second moves).

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local QoL = ns.QoL
if not QoL then return end

local CT = {}
QoL.CombatTimer = CT

local OWN_ID = "qol_combat_timer"
local MOVER = "qolcombattimer"
local TICK = 0.25
CT.FONT_DEFAULTS = { size = 18, outline = "outline", shadow = false }
CT.HOLD = 5            -- seconds the fight's length stays after it ends
CT.COLORS = { fight = { 1, 0.82, 0.3 }, after = { 0.7, 0.7, 0.7 } }

-- ============================================================
-- SETTINGS (qol.combatTimer; nothing saved = off)
-- ============================================================
local function DB()
    local q = QoL.DB()
    if type(q.combatTimer) ~= "table" then q.combatTimer = {} end
    return q.combatTimer
end
CT.DB = DB
local function Allowed() return not (ns.FeatureOn and not ns.FeatureOn(OWN_ID)) end
function CT.On() return Allowed() and QoL.enabled == true and DB().enabled == true end
function CT.Hold() return math.max(0, math.min(60, tonumber(DB().hold) or CT.HOLD)) end

-- "0:07", "12:34", "1:02:03"
function CT.Text(seconds)
    local s = math.floor(math.max(0, seconds or 0))
    local h, m = math.floor(s / 3600), math.floor(s % 3600 / 60)
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s % 60) end
    return string.format("%d:%02d", m, s % 60)
end
function CT.Color(key)
    local c = DB()["c_" .. key]
    if type(c) == "table" and ns.ColorOf then return ns.ColorOf(c) end
    local d = CT.COLORS[key] or CT.COLORS.fight
    return d[1], d[2], d[3]
end

-- ============================================================
-- THE TEXT ON SCREEN
-- ============================================================
local frame, ticker
local startAt, lastShown, endToken = nil, nil, 0
local function Frame()
    if frame then return frame end
    frame = CreateFrame("Frame", "ZacUICombatTimer", UIParent)
    frame:SetSize(80, 24)
    frame:SetFrameStrata("MEDIUM")
    frame:EnableMouse(false)
    local fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("CENTER")
    frame.text = fs
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, -140)
    if ns.ApplyMover then ns.ApplyMover(MOVER) end
    return frame
end
CT.Frame = function() return frame end

local function Style()
    if not frame then return end
    if ns.ApplyFontSpec then ns.ApplyFontSpec(frame.text, DB().font, CT.FONT_DEFAULTS)
    elseif ns.HouseFont then ns.HouseFont(frame.text, 18, "OUTLINE")
    else frame.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 18, "OUTLINE") end
end

local function Paint(seconds, key)
    local s = math.floor(seconds)
    if s == lastShown and key == frame._zKey then return end
    lastShown, frame._zKey = s, key
    frame.text:SetText(CT.Text(s))
    frame.text:SetTextColor(CT.Color(key))
end

local function StopTick() if ticker then ticker:Cancel() ticker = nil end end
function CT.Ticking() return ticker ~= nil end
-- seconds this fight has run (nil out of a fight)
function CT.Elapsed() return startAt and (GetTime() - startAt) or nil end

local function Tick()
    if startAt and frame then Paint(GetTime() - startAt, "fight") end
end

local function Begin()
    endToken = endToken + 1
    startAt, lastShown = GetTime(), nil
    Frame()
    Style()
    Paint(0, "fight")
    frame:Show()
    if not ticker then
        ticker = C_Timer.NewTicker(TICK, Tick)
        if ns.Profiler and ns.Profiler.TrackTicker then ns.Profiler.TrackTicker(ticker, "qol.combattimer") end
    end
end

local function Finish()
    StopTick()
    if not (startAt and frame) then return end
    local ran = GetTime() - startAt
    startAt, lastShown = nil, nil
    CT.last = ran
    local hold = CT.Hold()
    if hold <= 0 then frame:Hide() return end
    Paint(ran, "after")
    endToken = endToken + 1
    local mine = endToken
    C_Timer.After(hold, function()
        if mine == endToken and frame and not startAt then frame:Hide() end
    end)
end

function CT.Test()
    Frame() Style()
    endToken = endToken + 1
    local mine = endToken
    lastShown = nil
    Paint(83, "fight")
    frame:Show()
    C_Timer.After(5, function()
        if mine == endToken and frame and not startAt then frame:Hide() end
    end)
end

-- EDIT MODE (2026-12-02, Zac: "a bunch of empty boxes that dont show
-- previews"): held on screen as a running fight while Edit Mode is open,
-- so its box shows what is being placed; a real fight is left alone
local sampling = false
function CT.Sample(on)
    if on then
        if not CT.On() or startAt then return end
        Frame() Style()
        endToken = endToken + 1
        lastShown = nil
        Paint(83, "fight")
        frame:Show()
        sampling = true
    elseif sampling then
        sampling = false
        endToken = endToken + 1
        if frame and not startAt then frame:Hide() end
    end
end

local ev
function CT.Apply()
    if not CT.On() then
        if ev then ev:UnregisterAllEvents() end
        StopTick()
        startAt = nil
        endToken = endToken + 1
        if frame then frame:Hide() end
        return
    end
    if not ev then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then Begin() else Finish() end
        end)
    end
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- switched on = there is a frame (Edit Mode places what exists)
    if not frame then Frame() frame:Hide() end
    Style()
    lastShown = nil
    -- switched on in the middle of a fight: it counts from now
    if not startAt and InCombatLockdown and InCombatLockdown() then Begin() end
end
function CT.Registered(e) return ev ~= nil and ev:IsEventRegistered(e) or false end

local function Live() if QoL.enabled then CT.Apply() end end
CT.Live = Live
if Allowed() then
    if ns.RegisterMover then
        ns.RegisterMover(MOVER, "Combat timer", function() return frame end, "CENTER", 0, -140, nil, { own = true,
            on = CT.On, sample = CT.Sample, about = "How long the fight has run",
            sizes = function()
                return { { label = "Text size", unit = "px", min = 8, max = 48, step = 1, fine = 1, def = CT.FONT_DEFAULTS.size,
                    get = function()
                        local f = DB().font
                        return (type(f) == "table" and tonumber(f.size)) or CT.FONT_DEFAULTS.size
                    end,
                    set = function(v)
                        local d = DB()
                        if type(d.font) ~= "table" then d.font = {} end
                        d.font.size = v
                        CT.Apply()
                    end } }
            end })
    end
    local base = QoL.EnableAutomation
    function QoL.EnableAutomation(...)
        if base then base(...) end
        pcall(CT.Apply)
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
    L:Card("Combat timer")
    local on = UI.Checkbox(L.current, "Show how long the fight has run", d.enabled == true, function(v)
        d.enabled = v and true or nil
        Changed()
    end, { tooltip = "A small text, \"1:23\", from the moment you enter combat until you leave it." })
    L:Row(on, 17)
    local kids = {}
    kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = 0, max = 30, step = 1,
        value = CT.Hold(), label = "Stays after the fight",
        format = function(v) return v == 0 and "goes at once" or (v .. " s") end,
        onChange = function(v) d.hold = (v ~= CT.HOLD) and v or nil end })
    for _, k in ipairs({ { "fight", "In the fight" }, { "after", "After it" } }) do
        kids[#kids + 1] = UI.ColorPicker(L.current, { label = k[2],
            get = function() local r, g, b = CT.Color(k[1]) return r, g, b, 1 end,
            set = function(r, g, b) d["c_" .. k[1]] = { r = r, g = g, b = b, a = 1 } Live() end })
    end
    kids[#kids + 1] = UI.Button(L.current, "Test", { width = 80,
        tooltip = "Shows the text with a made-up time for a few seconds.", onClick = function() CT.Test() end })
    L:Dependent(kids, d.enabled == true, 1, nil, "Show how long the fight has run")
    if Kit then
        Kit.Font(L, "Text", function() return view end, "font", CT.FONT_DEFAULTS,
            { sample = "1:23", after = function() Live() end })
        if Kit.Mover and ns.MOVERS and ns.MOVERS[MOVER] then Kit.Mover(L, MOVER, "the text") end
    end
    L:EndCard()
end)

if ns.AddMenuKeywords then
    ns.AddMenuKeywords("qol", "combat timer fight length how long encounter time in combat stopwatch")
end
