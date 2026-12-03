-- QoL_EnemySwing - your target's next swing ON YOU, as a thin bar that
-- fills from one of its swings to the next. For the moments a boss
-- turns to you: how long until it hits again.
-- Off by default (Quality of life > On screen).
-- Part of ZacUI; load order is set by the TOC.
--
-- WHERE THE TIMING COMES FROM.
--   * Each melee swing the target makes at you (a hit, a miss, your
--     dodge, parry or block) starts the bar again; its length is the
--     target's own attack speed, asked from the game (UnitAttackSpeed).
--   * Parry haste: when the target parries anybody's attack, its swing
--     in flight comes 40% of its speed sooner, but never with less than
--     20% of it left - the same rule your own swing follows.
--   * Era and TBC: read off the combat log, through ZacUI's one reader
--     (ns.CLEU), only while you are in a fight; a line that is not about
--     your target costs two compares.
--   * WoW Forever and Retail (no combat log for addons): the game's
--     "you were hit" event for yourself and "it parried" for the target
--     stand in; a physical spell that hits you starts the bar too there.
-- The bar shows only while the target is attackable and (unless that is
-- unticked) is looking at you. No swing seen yet: nothing to show.
-- COST: nothing while off or out of a fight. In a fight: the reader
-- above, and an OnUpdate on the bar only while a swing is running.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local QoL = ns.QoL
if not QoL then return end

local ES = {}
QoL.EnemySwing = ES

local OWN_ID = "qol_enemy_swing"
local MOVER = "qolenemyswing"
ES.WIDTH, ES.HEIGHT = 229, 4
ES.COLOR = { 1, 0.3, 0.25 }
ES.FONT_DEFAULTS = { size = 11, outline = "outline", shadow = false }
ES.HASTE, ES.FLOOR = 0.4, 0.2

local function Hidden(v) return ns.IsSecret and ns.IsSecret(v) or false end

-- ============================================================
-- SETTINGS (qol.enemySwing; nothing saved = off)
-- ============================================================
local function DB()
    local q = QoL.DB()
    if type(q.enemySwing) ~= "table" then q.enemySwing = {} end
    return q.enemySwing
end
ES.DB = DB
local function Allowed() return not (ns.FeatureOn and not ns.FeatureOn(OWN_ID)) end
function ES.On() return Allowed() and QoL.enabled == true and DB().enabled == true end
function ES.OnlyOnMe() return DB().always ~= true end
function ES.Size()
    local d = DB()
    return math.max(60, math.min(500, tonumber(d.w) or ES.WIDTH)), math.max(2, math.min(24, tonumber(d.h) or ES.HEIGHT))
end
function ES.Color()
    local c = DB().color
    if type(c) == "table" and ns.ColorOf then return ns.ColorOf(c) end
    return ES.COLOR[1], ES.COLOR[2], ES.COLOR[3]
end

-- ============================================================
-- THE SWING (one mob at a time: your target)
-- ============================================================
local swing = { guid = nil, start = nil, dur = nil }
ES.swing = swing

-- the rule on its own (tests): where the swing's start moves to when the
-- mob parries at `now`
function ES.Hasten(start, dur, now)
    if not (start and dur and dur > 0) then return start end
    local left = start + dur - now
    if left > ES.FLOOR * dur then
        local newLeft = left - ES.HASTE * dur
        if newLeft < ES.FLOOR * dur then newLeft = ES.FLOOR * dur end
        return start - (left - newLeft)
    end
    return start
end

local function Speed(unit)
    if not UnitAttackSpeed then return nil end
    local s = UnitAttackSpeed(unit)
    if Hidden(s) or type(s) ~= "number" or s <= 0 then return nil end
    return s
end

local Show                      -- (the bar, below)
-- the target swung at you
function ES.Swung(guid, now)
    local dur = Speed("target")
    if not dur then return end
    swing.guid, swing.start, swing.dur = guid, now, dur
    if Show then Show() end
end
-- the target parried somebody
function ES.Parried(guid, now)
    if swing.guid ~= guid or not swing.start then return end
    swing.start = ES.Hasten(swing.start, swing.dur, now)
end
-- seconds left on the swing in flight (nil: none known, or it is overdue)
function ES.Left(now)
    if not swing.start then return nil end
    local left = swing.start + swing.dur - now
    if left < -1 then return nil end
    return left
end

-- ============================================================
-- THE BAR
-- ============================================================
local frame
local function Frame()
    if frame then return frame end
    frame = CreateFrame("Frame", "ZacUIEnemySwing", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:EnableMouse(false)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg._zui_own = true
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    local fill = frame:CreateTexture(nil, "ARTWORK")
    fill._zui_own = true
    fill:SetTexture(ns.FLAT or "Interface\\Buttons\\WHITE8X8")
    fill:SetPoint("TOPLEFT")
    fill:SetPoint("BOTTOMLEFT")
    frame.fill = fill
    local fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("LEFT", frame, "RIGHT", 4, 0)
    frame.text = fs
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, -170)
    if ns.ApplyMover then ns.ApplyMover(MOVER) end
    return frame
end
ES.Frame = function() return frame end

local function Style()
    if not frame then return end
    local w, h = ES.Size()
    frame:SetSize(w, h)
    frame.fill:SetVertexColor(ES.Color())
    if ns.ApplyFontSpec then ns.ApplyFontSpec(frame.text, DB().font, ES.FONT_DEFAULTS)
    elseif ns.HouseFont then ns.HouseFont(frame.text, 11, "OUTLINE")
    else frame.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE") end
    frame.text:SetShown(DB().time ~= false)
end

local function OnMe()
    if not (UnitExists("target") and UnitCanAttack("player", "target")) then return false end
    if not ES.OnlyOnMe() then return true end
    local on = UnitIsUnit("targettarget", "player")
    if Hidden(on) then return true end
    return on and true or false
end

local lastText
local function Paint(now)
    local left = ES.Left(now)
    if not left or swing.guid ~= ns.SafeGUID("target") or not OnMe() then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
        return false
    end
    local w = frame:GetWidth()
    local done = 1 - math.max(0, left) / swing.dur
    frame.fill:SetWidth(math.max(0.001, w * math.max(0, math.min(1, done))))
    if DB().time ~= false then
        local t = string.format("%.1f", math.max(0, left))
        if t ~= lastText then lastText = t frame.text:SetText(t) end
    end
    return true
end
local function OnUpdate() Paint(GetTime()) end
Show = function()
    if not ES.On() then return end
    Frame()
    if not frame._zStyled then frame._zStyled = true Style() end
    lastText = nil
    if Paint(GetTime()) then
        frame:Show()
        frame:SetScript("OnUpdate", OnUpdate)
    end
end
function ES.Running() return frame ~= nil and frame:GetScript("OnUpdate") ~= nil end

function ES.Test()
    Frame() Style()
    local now = GetTime()
    swing.guid, swing.start, swing.dur = ns.SafeGUID("target") or "test", now, 2.4
    lastText = nil
    frame:Show()
    frame:SetScript("OnUpdate", function()
        local left = swing.start + swing.dur - GetTime()
        if left <= 0 then
            frame:SetScript("OnUpdate", nil)
            frame:Hide()
            swing.start = nil
            return
        end
        frame.fill:SetWidth(math.max(0.001, frame:GetWidth() * (1 - left / swing.dur)))
        frame.text:SetText(string.format("%.1f", left))
    end)
end

-- EDIT MODE (2026-12-02): a still bar part way through a swing is held
-- while Edit Mode is open, so its box shows what is being placed (a real
-- swing that comes along draws over it as usual)
local sampling = false
function ES.Sample(on)
    if on then
        if not ES.On() then return end
        Frame() Style()
        frame._zStyled = true
        if ES.Running() then return end
        frame.fill:SetWidth(math.max(0.001, frame:GetWidth() * 0.6))
        frame.text:SetText("1.0")
        lastText = nil
        frame:Show()
        sampling = true
    elseif sampling then
        sampling = false
        if frame and not ES.Running() then frame:Hide() end
    end
end

-- ============================================================
-- LISTENING (in a fight only)
-- ============================================================
local MISS = { SWING_MISSED = 12, SPELL_MISSED = 15, RANGE_MISSED = 15 }
local playerGUID
local function OnLog(_, sub, _, sourceGUID, _, _, _, destGUID, _, _, _, a12, _, _, a15)
    if sub == "SWING_DAMAGE" or sub == "SWING_MISSED" then
        if destGUID == playerGUID and sourceGUID == ns.SafeGUID("target") then
            ES.Swung(sourceGUID, GetTime())
            return
        end
    end
    -- it parried somebody
    if destGUID == swing.guid and swing.guid then
        local at = MISS[sub]
        if at and ((at == 12 and a12 == "PARRY") or (at == 15 and a15 == "PARRY")) then
            ES.Parried(destGUID, GetTime())
        end
    end
end
ES.OnLog = OnLog

local HIT = { WOUND = true, MISS = true, DODGE = true, PARRY = true, BLOCK = true, DEFLECT = true, ABSORB = true,
    IMMUNE = true, EVADE = true, RESIST = false }
local function NoLog() return (_G.ZACUI_MODERN or (ns.NoCombatLog and ns.NoCombatLog())) and true or false end
ES.NoLog = NoLog

local ev, unitEv
local function Listen(on)
    if NoLog() then
        if not unitEv then
            unitEv = CreateFrame("Frame")
            unitEv:SetScript("OnEvent", function(_, _, unit, action, _, _, school)
                if Hidden(action) then return end
                if unit == "player" then
                    if HIT[action] and (school == nil or Hidden(school) or school == 1) and OnMe() then
                        local g = ns.SafeGUID("target")
                        if g then ES.Swung(g, GetTime()) end
                    end
                elseif action == "PARRY" then
                    local g = ns.SafeGUID("target")
                    if g then ES.Parried(g, GetTime()) end
                end
            end)
        end
        unitEv:UnregisterAllEvents()
        if on then
            if unitEv.RegisterUnitEvent then unitEv:RegisterUnitEvent("UNIT_COMBAT", "player", "target")
            else unitEv:RegisterEvent("UNIT_COMBAT") end
        end
        return
    end
    if not (ns.CLEU and ns.CLEU.On) then return end
    if on then ns.CLEU.On("QoL.enemySwing", { "SWING_DAMAGE", "SWING_MISSED", "SPELL_MISSED", "RANGE_MISSED" }, OnLog)
    else ns.CLEU.Off("QoL.enemySwing") end
end
function ES.Listening()
    if NoLog() then return unitEv ~= nil and unitEv:IsEventRegistered("UNIT_COMBAT") or false end
    return ns.CLEU and ns.CLEU.Has and ns.CLEU.Has("QoL.enemySwing") or false
end

function ES.Apply()
    if not ES.On() then
        if ev then ev:UnregisterAllEvents() end
        Listen(false)
        swing.guid, swing.start = nil, nil
        if frame then frame:SetScript("OnUpdate", nil) frame:Hide() end
        return
    end
    playerGUID = playerGUID or ns.SafeGUID("player")
    if not ev then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                playerGUID = playerGUID or ns.SafeGUID("player")
                Listen(true)
            elseif event == "PLAYER_REGEN_ENABLED" then
                Listen(false)
                swing.guid, swing.start = nil, nil
                if frame then frame:SetScript("OnUpdate", nil) frame:Hide() end
            else
                -- another target: its swing is not known yet
                if swing.guid ~= ns.SafeGUID("target") then
                    swing.guid, swing.start = nil, nil
                    if frame then frame:SetScript("OnUpdate", nil) frame:Hide() end
                end
            end
        end)
    end
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:RegisterEvent("PLAYER_TARGET_CHANGED")
    if not frame then Frame() frame:Hide() end
    Style()
    if InCombatLockdown and InCombatLockdown() then Listen(true) end
end
function ES.Registered(e) return ev ~= nil and ev:IsEventRegistered(e) or false end

local function Live() if QoL.enabled then ES.Apply() end end
ES.Live = Live
if Allowed() then
    if ns.RegisterMover then
        ns.RegisterMover(MOVER, "Target's swing on you", function() return frame end, "CENTER", 0, -170, nil, { own = true,
            on = ES.On, sample = ES.Sample, about = "Time to your target's next swing",
            sizes = function()
                local function Entry(label, key, lo, hi, def)
                    return { label = label, unit = "px", min = lo, max = hi, step = 1, fine = 1, def = def,
                        get = function() return tonumber(DB()[key]) or def end,
                        set = function(v) DB()[key] = (v ~= def) and v or nil ES.Apply() end }
                end
                return { Entry("Width", "w", 60, 500, ES.WIDTH), Entry("Height", "h", 2, 24, ES.HEIGHT) }
            end })
    end
    local base = QoL.EnableAutomation
    function QoL.EnableAutomation(...)
        if base then base(...) end
        pcall(ES.Apply)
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
    L:Card("Target's swing on you")
    local on = UI.Checkbox(L.current, "Show my target's next swing on me", d.enabled == true, function(v)
        d.enabled = v and true or nil
        Changed()
    end, { tooltip = "A thin bar that fills from one of the target's swings at you to the next, with parry haste. "
        .. "It starts with the first swing it makes at you." })
    L:Row(on, 17)
    local kids = {}
    kids[#kids + 1] = UI.Checkbox(L.current, "Only while it is looking at me", ES.OnlyOnMe(), function(v)
        d.always = (not v) and true or nil
        Live()
    end)
    kids[#kids + 1] = UI.Checkbox(L.current, "The seconds left beside the bar", d.time ~= false, function(v)
        d.time = (not v) and false or nil
        Live()
    end)
    kids[#kids + 1] = UI.ColorPicker(L.current, { label = "Bar colour",
        get = function() local r, g, b = ES.Color() return r, g, b, 1 end,
        set = function(r, g, b) d.color = { r = r, g = g, b = b, a = 1 } Live() end })
    kids[#kids + 1] = UI.Button(L.current, "Test", { width = 80,
        tooltip = "Runs the bar once with a made-up 2.4 s swing.", onClick = function() ES.Test() end })
    L:Dependent(kids, d.enabled == true, 1, nil, "Show my target's next swing on me")
    if Kit then
        Kit.Font(L, "Seconds", function() return view end, "font", ES.FONT_DEFAULTS,
            { sample = "1.2", after = function() Live() end })
        if Kit.Mover and ns.MOVERS and ns.MOVERS[MOVER] then Kit.Mover(L, MOVER, "the bar") end
    end
    if NoLog() then
        L:Desc("This game version hides the combat log from addons: the bar goes by the game's \"you were hit\" event, "
            .. "so a physical spell that hits you starts it too.")
    end
    L:EndCard()
end)

if ns.AddMenuKeywords then
    ns.AddMenuKeywords("qol", "enemy swing timer boss swing target swing parry haste next hit on me tank")
end
