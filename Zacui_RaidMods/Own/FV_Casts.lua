-- FV_Casts - telling a WoW Forever boss's abilities apart without the
-- combat log. Part of ZacUI (Zacui_RaidMods); load order is set by the
-- TOC (after TBC_Kit, before Forever's raid files).
--
-- Forever gives addons no combat log, and in a fight it hides WHICH spell
-- an enemy casts. What it never hides (Blizzard's API documentation,
-- 1.60.1: castBarID is NeverSecret on every UNIT_SPELLCAST_* event and on
-- UnitCastingInfo) is THAT a cast bar started and when it ended. So an
-- ability is told by its shape, which its raid's facts state:
--
--   shape = { cast = { lo, hi } }   its cast bar runs lo..hi seconds (hi
--                                   left out: lo or longer); len = the
--                                   cast's stated length, for its bar;
--                                   aimed = true: the cast is at someone
--                                   (it has a spell target), false: it is
--                                   at nobody - whether a cast has a
--                                   target is open, who it is is not asked
--   shape.max = n                   it comes at most n times a fight
--   shape.after = { "Ability", n }  it only comes once that ability of the
--                                   same boss has been seen n times
--   shape = { channel = secs }      a channel (true when its length is not known)
--   shape = { yell = true }         the boss yells when it comes
--   shape = { plates = true }       new enemies appear when it comes
--
-- Of the boss's abilities with a fitting shape that are not on their own
-- minimum gap (gap, else six tenths of "every"), the one that fits is the
-- one seen; two that fit alike: the one whose countdown is nearest its
-- end. A long cast is known before it ends: once the bar has outlasted
-- every shorter shape, only the long one is left. A yell or new plates
-- count only near the countdown's end (window, seconds either side; a
-- cast or channel that states a window is held to it too).
--
--   WA_FV_SEEN  key, seconds since it began, seconds its cast still runs
--   WA_FV_WENT  key, seconds since it began    (the controllers: TBC_Kit)
--   WA_FV_CASTEND key                          (its cast was cut short)
--
-- Nothing here reads a hidden value: unit tokens, the cast bar's id, the
-- unit's level and whether it can be attacked are all open.
local ns = _G.ZacUI
local RM = ns and ns.RaidMods
local T = RM and RM.Own and RM.Own.TBC
if not (T and T.fv) then return end

local GetTime, pairs, ipairs, type, next, strbyte = GetTime, pairs, ipairs, type, next, string.byte
local UnitCanAttack, UnitLevel, UnitCastingInfo = UnitCanAttack, UnitLevel, UnitCastingInfo
local UnitSpellTargetName = UnitSpellTargetName
local Hidden = issecretvalue or function() return false end

local F = {}
T.Casts_FV = F

local SAME = 0.8          -- two bars starting this close are one cast (one boss, several unit tokens)
local EARLY = 0.08        -- how far past a shape's start the "still casting?" look is taken
local YELL_WINDOW, PLATE_WINDOW = 4, 6

local shapes              -- the running encounter's abilities, or nil
local due, last = {}, {}  -- [key] = when its countdown ends / when it was last seen
local times = {}          -- [key] = how often it was seen this fight
local group               -- the cast being watched: { start, ids = { [castBarID] = unit }, key, timers = {} }
local frame = CreateFrame("Frame")

local CAST_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }

-- a boss's unit: not a raid member's token, hostile, skull level
local function BossUnit(unit)
    if type(unit) ~= "string" then return false end
    local b = strbyte(unit)
    if b == 114 or b == 112 then return false end        -- raidN / partyN / player / pet
    if not UnitCanAttack("player", unit) then return false end
    local lvl = UnitLevel(unit)
    if Hidden(lvl) then return false end
    return lvl == -1
end

local function MinGap(a)
    return a.gap or (a.every and a.every * 0.6) or 5
end
local function Ready(a, now)
    local sh = a.shape
    if sh.max and (times[a.key] or 0) >= sh.max then return false end
    if a.need and (times[a.need] or 0) < a.needTimes then return false end
    local l = last[a.key]
    return l == nil or now - l >= MinGap(a)
end
-- how far the ability's countdown is from its end (nil: no countdown)
local function Off(a, when)
    local d = due[a.key]
    return d and math.abs(d - when) or nil
end
-- of several that fit, the one nearest its countdown's end
local function Nearest(list, when)
    local best, bestOff
    for i = 1, #list do
        local o = Off(list[i], when)
        if o and (bestOff == nil or o < bestOff) then best, bestOff = list[i], o end
    end
    return best or list[1]
end

local function Seen(a, began, left)
    local now = GetTime()
    last[a.key] = began
    times[a.key] = (times[a.key] or 0) + 1
    local elapsed = now - began
    RM.Fire("WA_FV_SEEN", a.key, elapsed, left)
    RM.Fire("WA_FV_WENT", a.key, elapsed)
end

local function CancelLooks(g)
    for i = 1, #g.timers do g.timers[i]:Cancel() end
    wipe(g.timers)
end

-- is one of the watched bars still running?
local function StillCasting(g)
    for id, unit in pairs(g.ids) do
        -- (the tenth value is the bar's id, the one value of a cast that is never hidden)
        local _, _, _, _, _, _, _, _, _, running = UnitCastingInfo(unit)
        if running == id then return true end
    end
    return false
end

-- is this unit's cast at someone? true / false, nil where the client
-- cannot say (a hidden name is still a name)
local function Aimed(unit)
    if not UnitSpellTargetName then return nil end
    local who = UnitSpellTargetName(unit)
    if Hidden(who) then return true end
    return who ~= nil
end

-- the shapes a cast of this length (so far) can still be; aimed: whether
-- the cast is at someone (nil: not known, every shape stays possible)
local function Fits(now, elapsed, done, aimed)
    local out = {}
    local began = now - elapsed
    for i = 1, #shapes do
        local a = shapes[i]
        local c = a.shape.cast
        local o = c and a.window and Off(a, began)
        local wrongAim = aimed ~= nil and a.shape.aimed ~= nil and a.shape.aimed ~= aimed
        if c and not wrongAim and Ready(a, now) and not (o and o > a.window) then
            local lo, hi = c[1], c[2]
            if done then
                if elapsed >= lo and (hi == nil or elapsed < hi) then out[#out + 1] = a end
            elseif hi == nil or elapsed < hi then
                out[#out + 1] = a
            end
        end
    end
    return out
end

-- the bar has run past one shape's start: if nothing longer is left, it is that one
local function Look(g)
    if group ~= g or g.key then return end
    if not StillCasting(g) then return end
    local now = GetTime()
    local elapsed = now - g.start
    local fits = Fits(now, elapsed, false, g.aimed)
    local sure
    for i = 1, #fits do
        local a = fits[i]
        if elapsed >= a.shape.cast[1] then
            if sure then return end          -- two shapes this long: wait for its end
            sure = a
        else
            return                           -- a longer shape is still possible
        end
    end
    if not sure then return end
    g.key = sure.key
    -- (what is left of the bar: its stated length, else the middle of the shape's band)
    local lo, hi = sure.shape.cast[1], sure.shape.cast[2]
    local len = sure.shape.len or (hi and (lo + hi) / 2)
    Seen(sure, g.start, len and (len - elapsed) or nil)
end

local function CastStart(unit, castBarID)
    local now = GetTime()
    if group and group.ids[castBarID] then return end
    if group and now - group.start < SAME then
        group.ids[castBarID] = unit
        return
    end
    if group then CancelLooks(group) end
    local g = { start = now, ids = { [castBarID] = unit }, timers = {}, aimed = Aimed(unit) }
    group = g
    -- a look just past each shape's start (the shortest is known only at its end)
    local asked = {}
    for i = 1, #shapes do
        local c = shapes[i].shape.cast
        if c and c[1] > 0 and not asked[c[1]] then
            asked[c[1]] = true
            g.timers[#g.timers + 1] = C_Timer.NewTimer(c[1] + EARLY, function() Look(g) end)
        end
    end
end

local function CastDone(castBarID)
    local g = group
    if not (g and g.ids[castBarID]) then return end
    local now = GetTime()
    CancelLooks(g)
    group = nil
    if g.key then return end                 -- known already, while it ran
    local elapsed = now - g.start
    local fits = Fits(now, elapsed, true, g.aimed)
    if #fits == 0 then return end
    Seen(#fits == 1 and fits[1] or Nearest(fits, g.start), g.start, nil)
end

local function CastCut(castBarID)
    local g = group
    if not (g and g.ids[castBarID]) then return end
    g.ids[castBarID] = nil
    if next(g.ids) then return end
    CancelLooks(g)
    group = nil
    if g.key then RM.Fire("WA_FV_CASTEND", g.key) end
end

local function ChannelStart()
    local now = GetTime()
    local fits = {}
    for i = 1, #shapes do
        local a = shapes[i]
        local o = a.shape.channel and a.window and Off(a, now)
        if a.shape.channel and Ready(a, now) and not (o and o > a.window) then fits[#fits + 1] = a end
    end
    if #fits == 0 then return end
    local a = #fits == 1 and fits[1] or Nearest(fits, now)
    Seen(a, now, type(a.shape.channel) == "number" and a.shape.channel or nil)
end

-- a yell, or new enemies: only near a countdown's end
local function Sign(kind, window)
    local now = GetTime()
    local fits = {}
    for i = 1, #shapes do
        local a = shapes[i]
        if a.shape[kind] and Ready(a, now) then
            local o = Off(a, now)
            if o and o <= (a.window or window) then fits[#fits + 1] = a end
        end
    end
    if #fits == 0 then return end
    Seen(#fits == 1 and fits[1] or Nearest(fits, now), now, nil)
end

frame:SetScript("OnEvent", function(_, event, unit, _, _, a4, a5)
    if not shapes then return end
    if event == "CHAT_MSG_MONSTER_YELL" then return Sign("yell", YELL_WINDOW) end
    if event == "NAME_PLATE_UNIT_ADDED" then
        if type(unit) == "string" and UnitCanAttack("player", unit) then Sign("plates", PLATE_WINDOW) end
        return
    end
    -- (the cast bar's id is the last thing each event carries)
    local castBarID = (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_CHANNEL_STOP") and a5 or a4
    if event == "UNIT_SPELLCAST_START" then
        if castBarID and BossUnit(unit) then CastStart(unit, castBarID) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if castBarID then CastDone(castBarID) end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        if castBarID and BossUnit(unit) then ChannelStart() end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        -- (a channel's end sets nothing: its length is in the facts)
    elseif castBarID then
        CastCut(castBarID)
    end
end)

local function Listen(on, list)
    for _, ev in ipairs(CAST_EVENTS) do
        if on then frame:RegisterEvent(ev) else frame:UnregisterEvent(ev) end
    end
    local yell, plates = false, false
    for _, a in ipairs(list or {}) do
        if a.shape.yell then yell = true end
        if a.shape.plates then plates = true end
    end
    if on and yell then frame:RegisterEvent("CHAT_MSG_MONSTER_YELL") else frame:UnregisterEvent("CHAT_MSG_MONSTER_YELL") end
    if on and plates then frame:RegisterEvent("NAME_PLATE_UNIT_ADDED") else frame:UnregisterEvent("NAME_PLATE_UNIT_ADDED") end
end

local function Stop(keepDue)
    if group then CancelLooks(group) end
    group, shapes = nil, nil
    wipe(last)
    wipe(times)
    if not keepDue then wipe(due) end
    Listen(false)
end

-- the controllers' countdowns: when each ability is due (kept whether or
-- not a fight is being watched yet: the controllers hear of the pull
-- before this file does)
RM.Hook("WA_NUMEN_TIMER", function(key, secs)
    if type(key) ~= "string" then return end
    if secs == nil then due[key] = nil
    elseif secs > 0 then due[key] = GetTime() + secs end
end)

-- (ns.Encounter: "start", "end", and "reset" for a fight that ended
-- without the game saying so)
ns.Encounter.On("RaidMods.fvcasts", function(event, id)
    if event == "start" then
        Stop(true)
        local list = T.shapes[id]
        if list and #list > 0 then
            shapes = list
            Listen(true, list)
        end
    else
        Stop()
    end
end)

-- (tests)
F._Event = function(...) frame:GetScript("OnEvent")(frame, ...) end
F._State = function() return shapes, due, last, group end
