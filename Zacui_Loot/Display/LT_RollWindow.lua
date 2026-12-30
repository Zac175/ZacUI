-- LT_RollWindow - a roll-off: the item, the loot master's note, the time
-- left, a button for each roll it takes (MS, OS ... each its own range),
-- and the rolls so far, best first.
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Rolls = LT and LT.Rolls
local W = LT and LT.W
if not (Rolls and W) then return end

local UI = ns.UI
local M, F = UI.M, UI.F

local Win = {}
LT.RollWindow = Win

local WIDTH = 380
local PAD = 12
local LINES = 8        -- standings shown
local LINE_H = 16
local frame

local function Build()
    local height = 30 + 10 + 38 + 10 + 16 + 10 + 22 + 10 + LINE_H + 6 + LINES * LINE_H + 14
    local f = UI.Window("ZacUILootRoll", WIDTH, height, "Roll-off")
    f._height, f._extra = height, 0
    local top = f.headerHeight + 10

    f.icon = W.ItemIcon(f, 38)
    f.icon:SetPoint("TOPLEFT", PAD, -top)
    f.name = UI.Font(f, F.CARD, { width = WIDTH - PAD * 2 - 48 })
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -1)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.note = UI.Font(f, F.DESC, { width = WIDTH - PAD * 2 - 48 })
    f.note:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -5)
    f.note:SetJustifyH("LEFT")
    W.Tint(f.note, "gray")

    f.clock = W.Countdown(f, 16)
    f.clock:SetPoint("TOPLEFT", f.icon, "BOTTOMLEFT", 0, -10)
    f.clock:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)

    f.buttons = {}
    f.pass = UI.Button(f, "Pass", { width = 60,
        tooltip = "Closes this window without rolling.",
        onClick = function() UI.CloseWindow(f) end })
    f.pass:SetPoint("TOPRIGHT", f.clock, "BOTTOMRIGHT", 0, -10)

    -- who soft-reserved it
    f.sr = UI.Font(f, F.DESC, { width = WIDTH - PAD * 2 })
    f.sr:SetPoint("TOPLEFT", f.clock, "BOTTOMLEFT", 2, -(10 + 22 + 10))
    f.sr:SetJustifyH("LEFT")
    f.sr:SetWordWrap(false)

    f.lines = {}
    for i = 1, LINES do
        local line = UI.Font(f, F.LABEL, { width = WIDTH - PAD * 2 })
        line:SetPoint("TOPLEFT", f.clock, "BOTTOMLEFT", 2, -(10 + 22 + 10 + LINE_H + 6) - (i - 1) * LINE_H)
        line:SetJustifyH("LEFT")
        f.lines[i] = line
    end

    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 0.1 then return end
        acc = 0
        local r = Rolls.cur
        if r and r.running then
            f.clock:Set(Rolls.TimeLeft(), math.max(r.time or 1, 1))
        elseif r and r.endedAt and GetTime() - r.endedAt > 8 and not f:IsMouseOver() then
            UI.CloseWindow(f)
        end
    end)
    return f
end

-- the roll buttons, four to a row beside Pass (a loot master on Gargul
-- can hand out six: main spec, off spec and up to three bonus rolls).
-- Returns how far the rows after the first push the rest down.
local PER_ROW, BUTTON_W, BUTTON_GAP, ROW_H = 4, 70, 4, 26
local function Buttons(f, r)
    for _, b in ipairs(f.buttons) do b:Hide() end
    for i, bk in ipairs(r.brackets) do
        local b = f.buttons[i]
        if not b then
            b = UI.Button(f, "", { width = BUTTON_W, onClick = function(self) Rolls.Roll(self._zIndex) end })
            f.buttons[i] = b
        end
        b._zIndex = i
        b:SetLabel(bk.name)
        UI.Tooltip(b, bk.name, "Rolls " .. bk.low .. "-" .. bk.high .. ".")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f.clock, "BOTTOMLEFT", ((i - 1) % PER_ROW) * (BUTTON_W + BUTTON_GAP),
            -10 - math.floor((i - 1) / PER_ROW) * ROW_H)
        UI.SetEnabled(b, r.running, "The roll-off has ended.")
        b:Show()
    end
    return math.max(0, math.ceil(#r.brackets / PER_ROW) - 1) * ROW_H
end

-- everything under the buttons, moved down by the extra button rows
local function Below(f, extra)
    if f._extra == extra then return end
    f._extra = extra
    f.sr:ClearAllPoints()
    f.sr:SetPoint("TOPLEFT", f.clock, "BOTTOMLEFT", 2, -(10 + 22 + 10) - extra)
    for i, line in ipairs(f.lines) do
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", f.clock, "BOTTOMLEFT", 2, -(10 + 22 + 10 + LINE_H + 6) - (i - 1) * LINE_H - extra)
    end
    f:SetHeight(f._height + extra)
end

local function Paint()
    local f, r = frame, Rolls.cur
    if not (f and r) then return end
    f.icon:SetItem(r.item, r.icon)
    f.name:SetText(r.item)
    f.note:SetText((r.note and (r.note .. "  -  ") or "") .. "run by " .. LT.Colored(r.initiator))
    Below(f, Buttons(f, r))
    local list, hard
    if LT.SoftRes then list, hard = LT.SoftRes.ForItem(r.itemID) end
    if hard then
        f.sr:SetText(W.Hex("red") .. "Hard-reserved" .. (hard.who ~= "" and (" for " .. hard.who) or "") .. "|r")
    elseif list then
        f.sr:SetText(W.Hex("gold") .. "Soft-reserved by|r " .. LT.SoftRes.Names(list))
    elseif LT.SoftRes and LT.SoftRes.Hidden() then
        f.sr:SetText(W.Hex("gray") .. "Soft reserves are hidden until the loot master locks them|r")
    else
        f.sr:SetText(W.Hex("gray") .. "No soft reserves on it|r")
    end
    if r.running then
        f.clock:Set(Rolls.TimeLeft(), math.max(r.time or 1, 1))
    else
        r.endedAt = r.endedAt or GetTime()
        f.clock:Set(0, 1)
        f.clock.text:SetText("Rolling has ended")
    end
    local list = Rolls.Sorted()
    for i = 1, LINES do
        local x = list[i]
        local line = f.lines[i]
        if x then
            local who = LT.IsMe(x.player) and (W.Hex("green") .. "you|r") or LT.Colored(x.player)
            line:SetText(i .. ".  " .. who .. "  " .. W.Hex("coin") .. x.roll .. "|r  "
                .. W.Hex("gray") .. x.bracket .. (x.again and "  (rolled again)" or "") .. "|r")
        elseif i == 1 then
            line:SetText(W.Hex("gray") .. "No rolls yet.|r")
        else
            line:SetText("")
        end
    end
end

function Win.Open()
    if not Rolls.cur then return end
    if not frame then frame = Build() end
    if not frame:IsShown() then W.Place(frame, "rolls", "CENTER", 0, 120) end
    Rolls.cur.endedAt = nil
    Paint()
    UI.OpenWindow(frame)
end

function Win.Close()
    if frame and frame:IsShown() then UI.CloseWindow(frame) end
end

function Win.Refresh()
    if frame and frame:IsShown() then Paint() end
end

Win._Frame = function() return frame end   -- (tests)
