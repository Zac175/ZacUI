-- LT_Rolls - a roll-off: the loot master puts an item up with the rolls
-- it takes (MS 1-100, OS 1-99 ...); a button per roll does the /roll, and
-- every roll in the group is read from chat into a standings list.
-- Part of ZacUI; load order is set by the TOC.
--
-- ON THE WIRE (facts, not Gargul's code):
--   start (10)  content = { item = "item:..." link, time = seconds,
--               note, SupportedRolls = list of { name, low, high,
--               priority }, b = { i = boosted roll name, R = { [name-realm
--               in lower case] = "low-high" } } }
--   stop (11)   no content; only whoever started it.
-- A roll is the game's own "X rolls N (low-high)" line; a roll counts
-- toward the bracket with the same low and high. A lower priority number
-- sorts first.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
if not Comm then return end
local A = Comm.A

local Rolls = {}
LT.Rolls = Rolls

local floor, lower = math.floor, string.lower

Rolls.cur = nil   -- { item, icon, initiator, note, brackets, rolls, endsAt, running }

local function Changed()
    if LT.RollWindow and LT.RollWindow.Refresh then LT.RollWindow.Refresh() end
end
Rolls.Changed = Changed

-- the game's roll line ("%s rolls %d (%d-%d)") as a pattern
local rollPattern
do
    local s = _G.RANDOM_ROLL_RESULT
    if type(s) == "string" then
        local p = s:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
        p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
        rollPattern = "^" .. p .. "$"
    else
        rollPattern = "^(.+) rolls (%d+) %((%d+)%-(%d+)%)$"
    end
end
Rolls._pattern = rollPattern

function Rolls.Running() return Rolls.cur and Rolls.cur.running or false end

function Rolls.TimeLeft()
    local r = Rolls.cur
    if not (r and r.running) then return 0 end
    return math.max(0, r.endsAt - GetTime())
end

-- roll for bracket i (its own low-high)
function Rolls.Roll(i)
    local r = Rolls.cur
    local b = r and r.brackets[i]
    if not b then return end
    RandomRoll(b.low, b.high)
    r.iRolled = true
    local c = LT.Cfg()
    if c and c.rolls.closeAfterRoll and LT.RollWindow then LT.RollWindow.Close() end
    Changed()
end

-- the rolls, best first: bracket priority, then the roll
function Rolls.Sorted()
    local r = Rolls.cur
    local out = {}
    if not r then return out end
    for _, x in ipairs(r.rolls) do out[#out + 1] = x end
    table.sort(out, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        if a.roll ~= b.roll then return a.roll > b.roll end
        return a.at < b.at
    end)
    return out
end

-- ============================================================
-- READING ROLLS
-- ============================================================
local events = CreateFrame("Frame")
local function Heard(message)
    local r = Rolls.cur
    if not (r and r.running) or type(message) ~= "string" then return end
    local who, roll, low, high = message:match(rollPattern)
    roll, low, high = tonumber(roll), tonumber(low), tonumber(high)
    if not (who and roll and low and high) then return end
    if not LT.InGroup(who) then return end
    local bracket
    for _, b in ipairs(r.brackets) do
        if b.low == low and b.high == high then bracket = b break end
    end
    local times = 0
    for _, x in ipairs(r.rolls) do if LT.SameName(x.player, who) then times = times + 1 end end
    r.rolls[#r.rolls + 1] = {
        player = LT.Fqn(who),
        roll = roll, low = low, high = high,
        bracket = bracket and bracket.name or (low .. "-" .. high),
        priority = bracket and bracket.priority or 10,
        again = times > 0,
        at = GetTime(),
    }
    Changed()
end
Rolls._Heard = Heard   -- (tests)
events:SetScript("OnEvent", function(_, _, message) Heard(message) end)

-- ============================================================
-- THE LOOT MASTER'S MESSAGES
-- ============================================================
local endTimer
function Rolls.End()
    local r = Rolls.cur
    if endTimer then endTimer:Cancel() endTimer = nil end
    events:UnregisterAllEvents()
    if not r then return end
    r.running = false
    Changed()
end

local function Brackets(list, boost)
    local out = {}
    if type(list) == "table" then
        for i, b in ipairs(list) do
            if type(b) == "table" and b[1] and tostring(b[1]) ~= "" then
                local low, high = floor(tonumber(b[2]) or 0), floor(tonumber(b[3]) or 0)
                if high >= low and high > 0 then
                    out[#out + 1] = { name = tostring(b[1]), low = low, high = high,
                        priority = tonumber(b[4]) or i }
                end
            end
        end
    end
    -- the boosted roll, when this player has a range of their own
    if type(boost) == "table" and type(boost.i) == "string" and boost.i ~= "" and type(boost.R) == "table" then
        local mine = boost.R[lower(LT.MyFqn() or "")]
        local low, high
        if type(mine) == "string" then low, high = mine:match("^(%d+)-(%d+)$") end
        if low then
            local seen = false
            for _, b in ipairs(out) do if lower(b.name) == lower(boost.i) then seen = true end end
            if not seen then
                out[#out + 1] = { name = boost.i, low = tonumber(low), high = tonumber(high), priority = 1, boosted = true }
            end
        end
    end
    return out
end
Rolls._Brackets = Brackets   -- (tests)

Comm.On(A.startRollOff, function(msg)
    local c = msg.content
    if type(c) ~= "table" or type(c.time) ~= "number" or not c.item then return end
    if not LT.MayRun(msg.sender) then return end
    LT.Hydrate(c.item, function(link)
        if not link then return end
        local t = floor(tonumber(c.time) or 0)
        local r = Rolls.cur
        local same = r and r.item == link and LT.SameName(r.initiator, msg.sender)
        if not same then
            r = { item = link, icon = LT.Icon(link), itemID = LT.ItemID(link), initiator = msg.sender, rolls = {} }
            Rolls.cur = r
        end
        r.note = type(c.note) == "string" and c.note ~= "" and c.note or nil
        r.brackets = Brackets(c.SupportedRolls, c.b)
        r.time = t
        r.endsAt = GetTime() + t
        r.running = true
        events:RegisterEvent("CHAT_MSG_SYSTEM")
        if endTimer then endTimer:Cancel() end
        endTimer = C_Timer.NewTimer(t, function() endTimer = nil Rolls.End() end)
        local cfg = LT.Cfg()
        LT.Alert(cfg and cfg.rolls.sound)
        if cfg and cfg.rolls.window and LT.RollWindow then LT.RollWindow.Open() end
        Changed()
    end)
end)

Comm.On(A.stopRollOff, function(msg)
    local r = Rolls.cur
    if not (r and r.running) then return end
    if not LT.SameName(msg.sender, r.initiator) then return end
    Rolls.End()
end)
