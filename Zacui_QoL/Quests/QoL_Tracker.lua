-- QoL_Tracker - a quest tracker of ZacUI's own (2026-12-07, the
-- EllesmereUI comparison: "do all of it"). Classic Era and TBC, whose
-- tracker is QuestWatchFrame - a stack of text with no sort, no filter
-- and nothing to click. Off by default (Quality of life > Quests).
-- Part of ZacUI; load order is set by the TOC (after QoL_TrackerVis).
--
-- WHAT IT DOES, while on
--   the game's tracker is faded away (kept faded: the game shows it again
--   on every quest change) and this one shows instead: a title with the
--   count (click to fold it), then each quest - its level, its name in the
--   colour of how hard it is, "done" when it is, and the objectives under
--   it with what is still to do
--   which quests  the ones you watch (shift-click in the quest log, as
--                 always), or every quest in your log
--   order         as the log has them, by level, by zone (under the
--                 zone's name), or the done ones first
--   only here     only the quests of the zone you are in
--   click         a quest opens the quest log on it; shift-click stops
--                 watching it
--   where         its own box in Edit Mode; the hide rules of "Hide the
--                 quest tracker" (raids, dungeons, ...) hide this one too
-- SAVED: qol.tracker = { enabled, which ("watched" | "all"), sort ("log" |
-- "level" | "zone" | "done"), zoneOnly, width, maxQuests, font (a font
-- spec), bgAlpha, folded }; nothing saved = off.
-- COST: nothing while off. On: the quest log is read a fifth of a second
-- after the last QUEST_LOG_UPDATE of a burst, and on zone changes; never
-- per frame.

local ns = _G.ZacUI
if not ns then return end
local QoL = ns.QoL
if not QoL then return end

local QT = {}
QoL.Tracker = QT

local MOVER = "qoltracker"
local OWN_ID = "tracker_vis"      -- (the same rows of the flavor table: old tracker clients)
local DEF = { width = 240, maxQuests = 25, bgAlpha = 0.35, which = "watched", sort = "log" }
QT.DEF = DEF
local LINE_H = 14
local PAD = 6
local function Code(cat, key) return "|cff" .. ns.Hex(ns.GetColor(cat, key)) end

local function DB()
    local q = QoL.DB()
    local t = q.tracker
    return type(t) == "table" and t or nil
end
local function Make()
    local q = QoL.DB()
    if type(q.tracker) ~= "table" then q.tracker = {} end
    return q.tracker
end
QT.DB = DB
QT.Make = Make
local function Val(k)
    local d = DB()
    local v = d and d[k]
    if v == nil then return DEF[k] end
    return v
end
QT.Val = Val

-- only where the tracker is the old one (Classic Era, TBC)
function QT.Offered()
    return ns.FeatureOn(OWN_ID) and _G.QuestWatchFrame ~= nil
end
function QT.On()
    local d = DB()
    return QT.Offered() and QoL.enabled == true and d ~= nil and d.enabled == true
end

-- ============================================================
-- READING THE QUEST LOG
-- ============================================================
local quests = {}       -- the list shown, rebuilt in place
local pool = {}         -- spare quest tables

local function Take()
    local q = table.remove(pool) or { obj = {} }
    q.nObj = 0
    return q
end

-- GetQuestLogTitle(i): title, level, groupOrTag, isHeader, isCollapsed, isComplete, frequency, questID
local Title = GetQuestLogTitle

local function ReadQuest(i, zone)
    local title, level, _, isHeader, _, isComplete, _, questID = Title(i)
    if not title or isHeader then return nil end
    local q = Take()
    q.index, q.title, q.level, q.zone, q.id = i, title, tonumber(level) or 0, zone or "", questID
    q.done = (isComplete == 1 or isComplete == true)
    q.failed = (isComplete == -1)
    -- (the objective tables are kept with the quest table and filled again)
    local n, all = GetNumQuestLeaderBoards(i), true
    for j = 1, n do
        local text, _, finished = GetQuestLogLeaderBoard(j, i)
        if text then
            local k = q.nObj + 1
            q.nObj = k
            local o = q.obj[k] or {}
            q.obj[k] = o
            o.text, o.finished = text, finished and true or false
            if not finished then all = false end
        end
    end
    if q.nObj > 0 and all then q.done = true end
    return q
end

-- the zone header above a quest's line in the log
local function ZoneOf(i)
    for k = i, 1, -1 do
        local title, _, _, isHeader = Title(k)
        if isHeader then return title end
    end
    return ""
end

local SORTS = {
    level = function(a, b) if a.level ~= b.level then return a.level < b.level end return a.index < b.index end,
    zone = function(a, b) if a.zone ~= b.zone then return a.zone < b.zone end return a.index < b.index end,
    done = function(a, b) if a.done ~= b.done then return a.done end return a.index < b.index end,
    log = function(a, b) return a.index < b.index end,
}

function QT.Read()
    for i = #quests, 1, -1 do pool[#pool + 1] = quests[i] quests[i] = nil end
    local here = GetRealZoneText() or ""
    local zoneOnly = Val("zoneOnly")
    if Val("which") == "all" then
        local zone = ""
        local n = GetNumQuestLogEntries()
        for i = 1, n do
            local title, _, _, isHeader = Title(i)
            if isHeader then zone = title or ""
            else
                local q = ReadQuest(i, zone)
                if q then quests[#quests + 1] = q end
            end
        end
    else
        local n = GetNumQuestWatches()
        for w = 1, n do
            local i = GetQuestIndexForWatch(w)
            if i then
                local q = ReadQuest(i, ZoneOf(i))
                if q then quests[#quests + 1] = q end
            end
        end
    end
    if zoneOnly and here ~= "" then
        for i = #quests, 1, -1 do
            if quests[i].zone ~= here then pool[#pool + 1] = table.remove(quests, i) end
        end
    end
    table.sort(quests, SORTS[Val("sort")] or SORTS.log)
    return quests
end
QT.Quests = function() return quests end

-- ============================================================
-- THE WINDOW
-- ============================================================
local win
local lines = {}        -- buttons, reused

local function Font(fs, size)
    local d = DB()
    ns.ApplyFontSpec(fs, d and d.font, { size = size, outline = "outline", shadow = true })
end

local function OpenInLog(i)
    if not i then return end
    local f = _G.QuestLogFrame
    -- (the quest log is one of the game's panels: an addon cannot open it
    -- in combat, its key can. With the log open the quest is picked in it.)
    if f and not f:IsShown() and not ns.NotInCombat() then return end
    QuestLog_SetSelection(i)
    if f and not f:IsShown() then
        ShowUIPanel(f)
    end
    QuestLog_Update()
end

local function Line(k)
    local b = lines[k]
    if b then return b end
    b = CreateFrame("Button", nil, win)
    b:RegisterForClicks("LeftButtonUp")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("LEFT", 0, 0)
    b.text:SetPoint("RIGHT", 0, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
        local q = self.q
        if not q then return end
        if IsShiftKeyDown() then
            RemoveQuestWatch(q.index)
            QuestWatch_Update()
            QT.Soon()
        else
            OpenInLog(q.index)
        end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.q then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local t = ns.GetColor("tooltip", "title")
        GameTooltip:SetText(self.q.title, t.r, t.g, t.b)
        local g = ns.GetColor("text", "gray")
        GameTooltip:AddLine("Click: open it in the quest log", g.r, g.g, g.b)
        GameTooltip:AddLine("Shift-click: stop watching it", g.r, g.g, g.b)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    lines[k] = b
    return b
end

local function Window()
    if win then return win end
    win = CreateFrame("Frame", "ZacUIQuestTracker", UIParent)
    win:SetSize(DEF.width, 40)
    win:SetFrameStrata("LOW")
    win:SetClampedToScreen(true)
    win:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -60, -260)
    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg._zui_own = true
    bg:SetTexture(ns.FLAT or "Interface\\Buttons\\WHITE8X8")
    bg:SetAllPoints()
    win.bg = bg
    local head = CreateFrame("Button", nil, win)
    head:SetPoint("TOPLEFT", PAD, -PAD)
    head:SetPoint("TOPRIGHT", -PAD, -PAD)
    head:SetHeight(LINE_H + 2)
    head.text = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head.text:SetPoint("LEFT")
    head:SetScript("OnClick", function()
        local d = Make()
        d.folded = (not d.folded) and true or nil
        QT.Draw()
    end)
    win.head = head
    ns.RegisterMover(MOVER, "Quest tracker", function() return win end, "TOPRIGHT", -60, -260, nil, {
        own = true, page = "qol", on = QT.On, about = "Your watched quests and what is left to do",
        find = "quest tracker",
    })
    ns.ApplyMover(MOVER)
    return win
end


function QT.Draw()
    if not win then return end
    local width = tonumber(Val("width")) or DEF.width
    local a = tonumber(Val("bgAlpha")) or DEF.bgAlpha
    local bg = ns.GetColor("tooltip", "bg")
    win.bg:SetVertexColor(bg.r, bg.g, bg.b, a)
    win:SetWidth(width)
    Font(win.head.text, 13)
    local d = DB()
    local folded = d and d.folded
    win.head.text:SetText((folded and "+ " or "- ") .. "Quests  " .. Code("text", "gray") .. #quests .. "|r")
    local y = PAD + LINE_H + 6
    local k = 0
    local lastZone
    local maxQ = tonumber(Val("maxQuests")) or DEF.maxQuests
    local byZone = Val("sort") == "zone"
    if not folded then
        for qi, q in ipairs(quests) do
            if qi > maxQ then break end
            if byZone and q.zone ~= lastZone then
                lastZone = q.zone
                k = k + 1
                local zl = Line(k)
                zl.q = nil
                Font(zl.text, 11)
                zl.text:SetText(Code("text", "gray") .. (q.zone ~= "" and q.zone or "Other"))
                zl:ClearAllPoints()
                zl:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -y)
                zl:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, -y)
                zl:SetHeight(LINE_H)
                zl:Show()
                y = y + LINE_H + 2
            end
            k = k + 1
            local b = Line(k)
            b.q = q
            Font(b.text, 12)
            local c = GetQuestDifficultyColor(q.level)
            local tail = ""
            if q.done then tail = "  " .. Code("text", "green") .. "(done)|r"
            elseif q.failed then tail = "  " .. Code("text", "red") .. "(failed)|r" end
            b.text:SetText("|cff" .. ns.Hex(c) .. "[" .. q.level .. "] " .. q.title .. "|r" .. tail)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -y)
            b:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, -y)
            b:SetHeight(LINE_H)
            b:Show()
            y = y + LINE_H + 1
            if not q.done then
                for oi = 1, q.nObj do
                    local o = q.obj[oi]
                    k = k + 1
                    local ol = Line(k)
                    ol.q = q
                    Font(ol.text, 11)
                    local col = o.finished and Code("text", "gray") or Code("text", "normal")
                    ol.text:SetText("   " .. col .. o.text .. "|r")
                    ol:ClearAllPoints()
                    ol:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -y)
                    ol:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, -y)
                    ol:SetHeight(LINE_H - 1)
                    ol:Show()
                    y = y + LINE_H
                end
            end
            y = y + 3
        end
    end
    for j = k + 1, #lines do lines[j]:Hide() lines[j].q = nil end
    win:SetHeight(y + PAD - 3)
    -- nothing to show: no box at all (folded still shows its title)
    local want = (#quests > 0) and not QT.HiddenByRules()
    win:SetShown(want)
end

function QT.HiddenByRules()
    local TV = QoL.TrackerVis
    return (TV.On() and TV.Want()) and true or false
end

-- ============================================================
-- THE GAME'S TRACKER, kept faded while this one is on
-- ============================================================
-- (anything that shows it again - the hide rules lifting, another addon -
-- does so through SetAlpha, which is answered at once while this is on)
local fadeHooked, fading, faded = false, false, false
local function KeepFaded()
    local old = QuestWatchFrame
    if not fadeHooked then
        fadeHooked = true
        hooksecurefunc(old, "SetAlpha", function(self, a)
            if fading or not faded or a == 0 then return end
            fading = true
            self:SetAlpha(0)
            fading = false
        end)
    end
    faded = true
    old:SetAlpha(0)
end
-- back as the hide rules want it, only if this faded it
local function Unfade()
    if not faded then return end
    faded = false
    if not QoL.TrackerVis.HiddenByUs() then QuestWatchFrame:SetAlpha(1) end
end

-- ============================================================
-- WHEN IT READS: bursts of QUEST_LOG_UPDATE become one read
-- ============================================================
local ev
local pending = false
local function Run()
    pending = false
    if not QT.On() then return end
    QT.Read()
    QT.Draw()
end
function QT.Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.2, Run)
end

function QT.Apply()
    if not QT.On() then
        if ev then ev:UnregisterAllEvents() end
        if win then win:Hide() end
        Unfade()
        return
    end
    Window()
    KeepFaded()
    if not ev then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function() QT.Soon() end)
    end
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    QT.Read()
    QT.Draw()
end

local function Live() if QoL.enabled then QT.Apply() end end
QT.Live = Live
if QT.Offered() then
    local base = QoL.EnableAutomation
    function QoL.EnableAutomation(...)
        if base then base(...) end
        pcall(QT.Apply)
    end
end

-- ============================================================
-- THE CARD: Quality of life > Quests
-- ============================================================
ns.AddPageTab("qol", "quests", "Quests", function(L)
    if not QT.Offered() then return end
    local UI, Kit = ns.UI, ns.CorePageKit
    local d = DB()
    -- (read through, written only when something is changed: looking
    -- writes nothing)
    local proxy = setmetatable({}, {
        __index = function(_, k) local x = DB() return x and x[k] or nil end,
        __newindex = function(_, k, v) Make()[k] = v end })
    local function T() return proxy end
    local function After() Live() end
    L:Card("ZacUI's quest tracker")
    local on = UI.Checkbox(L.current, "Use ZacUI's quest tracker", (d and d.enabled) == true, function(v)
        Make().enabled = v and true or nil
        Live()
        ns.RefreshConfig()
    end, { tooltip = "Puts the game's tracker away and shows this one in its place." })
    L:Row(on, 17)
    L:Desc("Your quests with their levels, what is left to do, and done when they are. Click one to open it "
        .. "in the quest log; shift-click to stop watching it; click the title to fold it. Move it in Edit Mode.")
    local en = (d and d.enabled) == true
    local items = {}
    local function Choice(label, key, list)
        local f = Kit.Choice(L, label, T, key, list, nil, { after = After })
        items[#items + 1] = f
    end
    Choice("Which quests", "which", { { text = "The ones you watch", value = "watched" },
        { text = "Every quest in your log", value = "all" } })
    Choice("Order", "sort", { { text = "As in the quest log", value = "log" }, { text = "By level", value = "level" },
        { text = "By zone, under the zone's name", value = "zone" }, { text = "Done ones first", value = "done" } })
    items[#items + 1] = Kit.Check(L, "Only the quests of the zone you are in", T, "zoneOnly", nil, { after = After })
    items[#items + 1] = Kit.Slider(L, "Width", T, "width", { min = 160, max = 420, step = 2,
        get = function(v) return v or DEF.width end, after = After })
    items[#items + 1] = Kit.Slider(L, "Most quests shown", T, "maxQuests", { min = 3, max = 40, step = 1,
        get = function(v) return v or DEF.maxQuests end, after = After })
    items[#items + 1] = Kit.Slider(L, "Background", T, "bgAlpha", { min = 0, max = 100, step = 5,
        get = function(v) return math.floor((v or DEF.bgAlpha) * 100 + 0.5) end,
        set = function(v) return v / 100 end, format = function(v) return v .. "%" end, after = After })
    items[#items + 1] = Kit.Font(L, "Text", T, "font", { size = 12 }, { after = After })
    for _, w in ipairs(items) do UI.SetEnabled(w, en, 'Needs "Use ZacUI\'s quest tracker" ticked.') end
    L:Desc("The hide rules above (raids, dungeons, fights) hide this tracker too.")
    if not QoL.enabled then L:Desc("The Quality of life part is not running, so this is not either.") end
    L:EndCard()
end)

ns.AddMenuKeywords("qol", "quest tracker own tracker sort by level zone watched quests objectives")
