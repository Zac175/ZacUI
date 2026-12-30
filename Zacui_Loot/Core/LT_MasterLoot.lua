-- LT_MasterLoot - the raider's side of Gargul Master Loot (2026-12-12,
-- Zac: "the thing about gargul just make it work").
-- Part of ZacUI; load order is set by the TOC.
--
-- WHAT IT IS. Gargul 8.1.6 added "master loot via group loot": the raid
-- stays on group loot, a leader or assistant (the master looter) asks
-- everyone to opt in, and from then on each raider's addon answers every
-- group loot roll for them the way the master looter set it, per item
-- quality, or per item where the master looter made a rule for one:
--   random   everyone with bag space Greeds
--   self     everyone passes, the master looter Needs and hands it out
--   assign   everyone waits; the master looter names who Needs, the rest
--            pass. Items the master looter could not trade on (bind on
--            pickup outside a raid, legendaries, a short list) are
--            assigned unless they have an item rule (before Gargul 9.0.0:
--            always).
-- This file does that for a raider on ZacUI, message for message what a
-- raider on Gargul sends and does (facts read from Gargul's behaviour,
-- none of its code; claude/gargul-master-loot-2026-12-12 and
-- claude/gargul-900-check-2026-12-29).
-- Running a session as the master looter is not here: that still takes
-- Gargul.
--
-- WHAT THE MASTER LOOTER'S GARGUL SEES. A raider counts only when the
-- answer carries a Gargul version at least the session's minimum and the
-- same "coverage" fingerprint (which items the rules reach). So these
-- messages carry LT.Comm.BUILT_FOR as their version - the release this
-- file follows - and the fingerprint is worked out here from the same
-- lists that release ships. Gargul numbers its rules and raises the
-- number when a rule changes which item gets which answer; the rule
-- sets followed here are in RULE_SETS, and a session runs on the one the
-- master looter's Gargul asked with, so a master looter on 8.1.6 - 8.1.9
-- and one on 9.0.0 both get a raider who answers their way. A number
-- that is not there stays honest: the master looter is shown "covers
-- different items" (or "outdated"), the player is told to update ZacUI,
-- and nothing is rolled for them. tools/gargul/check.sh compares these
-- numbers and lists with a new Gargul release.
--
-- NO WAY OUT WHILE IT RUNS, as on Gargul: a session ends when the master
-- looter (or the leader) ends it, when the loot method or the master
-- looter's rank changes, or when you leave the group. Switching the Loot
-- part off mid-session tells the master looter so.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
if not Comm then return end

local ML = {}
LT.MasterLoot = ML

local A = Comm.A
local floor, max, lower, fmod, byte = math.floor, math.max, string.lower, math.fmod, string.byte

-- ============================================================
-- GARGUL's NUMBERS AND LISTS (facts; checked against each new release
-- by tools/gargul/check.sh)
-- ============================================================
-- its numbers for "which item gets which answer", and what each means
-- here. A session keeps the one it was started with (session.cover).
ML.RULE_SETS = {
    -- 8.1.6 - 8.1.9: a legendary, or an item the master looter cannot
    -- trade on, is held whatever its item rule says; a rule is for the
    -- one item id
    [3] = {},
    -- 9.0.0: an item rule is a choice, so it comes first and beats those
    -- two checks; it also counts for another item of the same name; and
    -- a session picked up after a /reload ends when the master looter's
    -- Gargul no longer covers the same items
    [5] = { ruleFirst = true, byName = true, syncCoverage = true },
}
ML.COVERAGE_RULES = 5        -- the newest of them (Gargul 9.0.0)
ML.HEARTBEAT = 15            -- seconds between "still here" messages
ML.HOLD_MARGIN = 4           -- a held roll is passed this long before it ends
ML.UNCONFIRMED = 300         -- opted in but never confirmed: give up after
ML.DEFAULT_ROLL = 60         -- a roll that does not say how long it runs
ML.MAX_RULES = 500           -- item rules kept (the lowest item ids)
ML.RESUME_AFTER = 10         -- after a reload: wait for the group to load
ML.ACTION_KEYS = { "poor", "common", "uncommon", "rare", "epic", "recipe" }
ML.QUALITY_KEY = { [0] = "poor", [1] = "common", [2] = "uncommon", [3] = "rare", [4] = "epic" }
-- items the master looter can always trade on
ML.TRADABLE = {
    19716, 19717, 19718, 19719, 19720, 19721, 19722, 19723, 19724, 20926, 20927, 20928, 20929, 20930, 20931,
    20932, 20933, 20887, 20883, 20884, 20889, 20886, 21220, 220636, 220637, 233367, 233365, 233368, 233370,
    233363, 233369, 233371, 233362, 234435, 234239, 234241, 235049,
}
-- items that cannot be traded on whatever they bind as
ML.UNTRADABLE = {
    209035, 50226, 50231, 52019, 22726, 30183, 23572, 12662, 20400, 33117, 21524, 21525, 19132, 18541, 19130,
    18202, 17070, 18542, 19131, 18547, 18208, 18545, 18546, 17113, 17111, 19134, 19135, 18204, 18543, 18544,
    17112, 19133, 20578, 20635, 20636, 20637, 20638, 20639, 20634, 20631, 20632, 20577, 20633, 20625, 20626,
    20627, 20628, 20630, 20621, 20623, 20622, 20599, 20624, 20615, 20616, 20617, 20618, 20619, 20579, 20581,
    20582, 20580, 20644, 30732, 30733, 30734, 30735, 30736, 30737, 30738, 30739, 30740, 30741, 30722, 30723,
    30724, 30725, 30726, 30727, 30728, 30729, 30730, 30731, 71141,
}
-- item classes never handled by quality: recipes (9) and quest items (12)
ML.IGNORED_CLASSES = { 9, 12 }
local CLASS_RECIPE, CLASS_QUEST, CLASS_MISC, SUB_PET = 9, 12, 15, 2
local BIND_PICKUP, BIND_QUEST = 1, 4
local LEGENDARY = 5
local ROLL_PASS, ROLL_NEED, ROLL_GREED, ROLL_TRANSMOG = 0, 1, 2, 4
local RANDOM, SELF, ASSIGN = "random", "self", "assign"

local function Has(list, v)
    for _, x in ipairs(list) do
        if x == v then return true end
    end
    return false
end

-- ============================================================
-- FINGERPRINTS. Gargul's text hash (three characters a step, two primes
-- under 2^32), so a fingerprint made here equals one made there.
-- ============================================================
function ML.Hash(text)
    text = tostring(text)
    local counter, len = 1, #text
    for i = 1, len, 3 do
        counter = fmod(counter * 8161, 4294967279)
            + (byte(text, i) * 16776193)
            + ((byte(text, i + 1) or (len - i + 256)) * 8372226)
            + ((byte(text, i + 2) or (len - i + 256)) * 3932164)
    end
    return fmod(counter, 4294967291)
end

local function Sorted(list)
    local out = {}
    for _, v in ipairs(list) do out[#out + 1] = tonumber(v) or 0 end
    table.sort(out)
    return table.concat(out, ",")
end

-- which items the rules reach, for one of Gargul's rule numbers: the
-- same on both ends or no session
local coverage = {}
function ML.Coverage(rules)
    rules = rules or ML.COVERAGE_RULES
    if not coverage[rules] then
        coverage[rules] = tostring(ML.Hash(table.concat({ tostring(rules), Sorted(ML.TRADABLE),
            Sorted(ML.UNTRADABLE), Sorted(ML.IGNORED_CLASSES) }, ";")))
    end
    return coverage[rules]
end
-- the rule number a master looter's fingerprint stands for; nil: rules
-- this file does not follow
function ML.RulesOf(fingerprint)
    if type(fingerprint) ~= "string" then return nil end
    for rules in pairs(ML.RULE_SETS) do
        if ML.Coverage(rules) == fingerprint then return rules end
    end
    return nil
end

-- only the qualities and answers known here
local function IsAction(a) return a == RANDOM or a == SELF or a == ASSIGN end
function ML.CleanActions(actions)
    local out = {}
    if type(actions) ~= "table" then return out end
    for _, key in ipairs(ML.ACTION_KEYS) do
        if IsAction(actions[key]) then out[key] = actions[key] end
    end
    return out
end
-- only whole, positive item ids with a known answer; past MAX_RULES the
-- highest ids go (the same ones on both ends)
function ML.CleanRules(rules)
    local out = {}
    if type(rules) ~= "table" then return out end
    local ids = {}
    for key, action in pairs(rules) do
        local id = tonumber(key)
        if id and id > 0 and id == floor(id) and IsAction(action) then
            ids[#ids + 1] = id
            out[id] = action
        end
    end
    if #ids <= ML.MAX_RULES then return out end
    table.sort(ids)
    for i = ML.MAX_RULES + 1, #ids do out[ids[i]] = nil end
    return out
end

-- ============================================================
-- THE SESSION
-- ============================================================
-- { id, ml = "Name-Realm" of the master looter, confirmed, startedAt,
--   passes, actions = { quality key = answer }, rules = { itemID = answer },
--   cover = Gargul's rule number the session runs on (RULE_SETS) }
-- kept in this character's saved variables so a /reload stays opted in.
-- (a session kept from before 9.0.0 was followed has no cover: it is 3)
ML.session = nil
local armed = false
local resumePending = false
local lastSent = 0
local told = {}        -- one line per thing, a session of the game
local pending = {}     -- [sessionID] = true: the opt-in question is up
local refused = {}     -- [sessionID] = true: said no once already
local held = {}        -- [tostring(rollID)] = { rollID, link, itemID, heldAt, timer }
local autoRolled = {}  -- [rollID] = the roll made here (its bind confirm is ours)
local reportedTamper
local beat, unconfirmedTimer, resumeTimer, validateTimer, loadedTimer

function ML.Active() return ML.session ~= nil end
local function Cover(s) return (s and ML.RULE_SETS[s.cover] and s.cover) or 3 end
function ML.Armed() return armed end

local function Persist()
    local c = LT.Char()
    c.gml = ML.session
end

local function Clean(text, cap)
    if type(text) ~= "string" then return nil end
    text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", ""):gsub("|", ""):gsub("[\r\n]+", " ")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if cap and #text > cap then text = text:sub(1, cap):gsub("[\192-\255][\128-\191]*$", "") .. "..." end
    return text ~= "" and text or nil
end

-- names: Forever writes one "First Last" here and "First-Last" there
local function NameKey(s) return lower((s:gsub("[%s%-]", ""))) end
local function Same(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    if LT.forever then return NameKey(a) == NameKey(b) end
    return LT.SameName(a, b)
end
local function IsMe(name) return Same(name, LT.MyFqn()) end

local function IsManager(name)
    local unit = LT.UnitOf(name)
    if not unit then return false end
    if UnitIsGroupLeader(unit) then return true end
    return (UnitIsGroupAssistant and UnitIsGroupAssistant(unit)) and true or false
end
local function IsLeader(name)
    local unit = LT.UnitOf(name)
    return unit ~= nil and UnitIsGroupLeader(unit) and true or false
end
local function FromMasterLooter(msg)
    return ML.session ~= nil and Same(msg.sender, ML.session.ml) and LT.InGroup(msg.sender)
end

local METHODS = { [0] = "freeforall", [1] = "roundrobin", [2] = "master", [3] = "group", [4] = "needbeforegreed",
    [5] = "personalloot" }
local function LootMethod()
    local method
    if GetLootMethod then
        method = GetLootMethod()
    elseif C_PartyInfo and C_PartyInfo.GetLootMethod then
        method = C_PartyInfo.GetLootMethod()
    end
    if type(method) == "number" then method = METHODS[method] end
    return method
end

-- ============================================================
-- WHAT HAPPENS TO AN ITEM (Gargul's rules, in its order)
-- ============================================================
local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local RequestItem = C_Item and C_Item.RequestLoadItemDataByID

-- the master looter's rule for an item: its own, or (byName) the rule of
-- the lowest other item id that carries the same name - the same drop
-- under two ids. A name the game has not loaded yet matches nothing, so
-- the rules' items are asked for as soon as the rules arrive.
local function RuleFor(rules, itemID, byName)
    if not rules then return nil end
    local rule = rules[itemID]
    if rule or not byName then return rule end
    local name = GetInfo(itemID)
    if not name then return nil end
    local best
    for id in pairs(rules) do
        if id ~= itemID and (not best or id < best) and GetInfo(id) == name then best = id end
    end
    return best and rules[best] or nil
end
local function LoadRuleNames(rules)
    if not RequestItem then return end
    for id in pairs(rules) do
        if not GetInfo(id) then RequestItem(id) end
    end
end
local function SetRules(s, rules)
    s.rules = ML.CleanRules(rules)
    if ML.RULE_SETS[Cover(s)].byName then LoadRuleNames(s.rules) end
end

-- can the master looter trade it on?  recipes are judged as under master
-- loot (bind on pickup or not), everything else as under group loot
local function Tradable(d, itemID, recipe)
    local bop = d.bind == BIND_PICKUP or d.bind == BIND_QUEST
    if Has(ML.TRADABLE, itemID) then return true end
    if d.quality >= LEGENDARY then return false end
    if not recipe then
        if d.class == CLASS_MISC and d.sub == SUB_PET then return false end
        if Has(ML.IGNORED_CLASSES, d.class) then return false end
    end
    if Has(ML.UNTRADABLE, itemID) then return false end
    if not bop then return true end
    if Has(ML.IGNORED_CLASSES, d.class) then return false end
    -- bind on pickup can only be traded on from a raid (or a heroic)
    if IsInRaid() then return true end
    local _, _, difficulty = GetInstanceInfo()
    return difficulty == 2 or difficulty == 174
end

local function Excluded(d, itemID)
    if Has(ML.TRADABLE, itemID) then return false end
    if d.class == CLASS_MISC and d.sub == SUB_PET then return true end
    return d.class == CLASS_QUEST
end

-- d = { quality, class, sub, bind }; nil: the rules do not reach it
function ML.ItemAction(d, itemID)
    local s = ML.session
    if not s or type(d) ~= "table" or not itemID or type(d.quality) ~= "number" then return nil end
    local threshold = GetLootThreshold and tonumber(GetLootThreshold())
    if threshold and d.quality < threshold then return nil end
    if Excluded(d, itemID) then return nil end
    local set = ML.RULE_SETS[Cover(s)]
    local recipe = d.class == CLASS_RECIPE
    -- the master looter cannot trade it on: the winner has to win the roll
    local byHand = d.quality >= LEGENDARY or not Tradable(d, itemID, recipe)
    if byHand and not set.ruleFirst then return ASSIGN end
    local rule = RuleFor(s.rules, itemID, set.byName)
    if rule then return rule end
    if byHand then return ASSIGN end
    local actions = s.actions or {}
    if recipe then return actions.recipe or ASSIGN end
    return actions[ML.QUALITY_KEY[d.quality]] or SELF
end

-- the master looter's rules as one short text, so the master looter can
-- tell a raider who missed a change (and send them again)
function ML.ActionsPrint()
    local s = ML.session
    local actions, rules = s and s.actions or {}, s and s.rules or {}
    local parts = {}
    for _, key in ipairs(ML.ACTION_KEYS) do parts[#parts + 1] = actions[key] or "-" end
    local ids = {}
    for id in pairs(rules) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do parts[#parts + 1] = id .. rules[id] end
    return tostring(ML.Hash(table.concat(parts, ",")))
end

-- the item's quality, class and binding, once the game knows the item
local function Details(link, fn)
    LT.Hydrate(link, function(full)
        if not full then return fn(nil) end
        local _, _, quality, _, _, _, _, _, _, _, _, class, sub, bind = GetInfo(full)
        if type(quality) ~= "number" then return fn(nil) end
        fn({ quality = quality, class = class, sub = sub, bind = bind or 0 })
    end)
end

-- is this roll one the session answers?  (told at once, without the
-- item's binding: for ZacUI's own auto-roll, which stands aside for it)
local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
function ML.Covers(rollID)
    if not (armed and ML.session and rollID) then return false end
    local _, name, _, quality = GetLootRollItemInfo(rollID)
    local link = GetLootRollItemLink(rollID)
    local itemID = LT.ItemID(link)
    if not (name and itemID and type(quality) == "number") then return false end
    local threshold = GetLootThreshold and tonumber(GetLootThreshold())
    if threshold and quality < threshold then return false end
    local class, sub
    if GetInstant then
        local _, _, _, _, _, c, sc = GetInstant(itemID)
        class, sub = c, sc
    end
    return not Excluded({ class = class, sub = sub }, itemID)
end

-- ============================================================
-- TO THE MASTER LOOTER
-- ============================================================
local function Say(action, content, extra)
    local s = ML.session
    if not s or IsMe(s.ml) then return false end
    content.sessionID = s.id
    local msg = { action = action, content = content, channel = "WHISPER", recipient = s.ml, asGargul = true,
        prio = "NORMAL" }
    if extra then
        for k, v in pairs(extra) do msg[k] = v end
    end
    Comm.Send(msg)
    lastSent = GetTime()
    return true
end

-- the fingerprint goes back in the rule number the session runs on, or
-- the one the request was made with; rules not followed here get the
-- newest, which the master looter's Gargul shows as "covers different items"
local function Answer(msg, sessionID, state, extra)
    local content = extra or {}
    content.sessionID = sessionID
    content.state = state
    local s = ML.session
    content.coverage = ML.Coverage((s and s.id == sessionID and Cover(s))
        or ML.RulesOf(type(msg.content) == "table" and msg.content.coverage or nil))
    if state == "accepted" and ML.session then content.actionsFingerprint = ML.ActionsPrint() end
    Comm.Respond(msg, content, true)
end

local function FreeBagSlots()
    local get = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    if not get then return 1 end
    local free = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local slots, family = get(bag)
        -- (ordinary bags only: no quivers or soul bags)
        if (tonumber(family) or 0) == 0 then free = free + (tonumber(slots) or 0) end
    end
    return free
end
ML.FreeBagSlots = FreeBagSlots

-- ============================================================
-- ROLLING
-- ============================================================
-- the roll boxes (Zacui, Blz_LootRoll): taking one down, holding one back
local function Boxes() return ns.LootRoll end

-- Need when wanted and offered, else Greed (Transmog where the client
-- has that instead)
local function BestRoll(rollID, need)
    local _, _, _, _, _, canNeed, canGreed, _, _, _, _, _, canTransmog = GetLootRollItemInfo(rollID)
    if need and canNeed then return ROLL_NEED end
    if need and canTransmog then return ROLL_TRANSMOG end
    if canGreed then return ROLL_GREED end
    if canTransmog then return ROLL_TRANSMOG end
    return nil
end

local function Dismiss(rollID)
    local LR = Boxes()
    if LR and LR.Dismiss then LR.Dismiss(rollID) end
end

local function Pass(rollID, link)
    RollOnLoot(rollID, ROLL_PASS)
    Dismiss(rollID)
    Say(A.gmlPassReport, { rollID = rollID, itemLink = link })
    local s = ML.session
    if not s then return end
    s.passes = (tonumber(s.passes) or 0) + 1
    -- the first one explained: the roll boxes now go by themselves
    if s.passes == 1 then
        LT.Print("Gargul Master Loot passed on " .. tostring(link) .. " for you: " .. LT.Colored(s.ml)
            .. " is the master looter and hands it out. /zui loot gml shows the session.")
    end
end

local function RollRandom(rollID)
    local roll = FreeBagSlots() > 0 and BestRoll(rollID, false) or nil
    roll = roll or ROLL_PASS
    autoRolled[rollID] = roll
    RollOnLoot(rollID, roll)
    Dismiss(rollID)
end

local function Unhold(h, back)
    if h.timer then h.timer:Cancel() h.timer = nil end
    local LR = Boxes()
    local came = LR and LR.Release and LR.Release(h.rollID, back) or false
    if held[h.key] == h then held[h.key] = nil end
    return came
end

-- Need when the item was given to us, pass otherwise
local function Resolve(h, won)
    Unhold(h)
    if not won then return Pass(h.rollID, h.link) end
    local roll = BestRoll(h.rollID, true)
    if not roll then
        LT.Print(tostring(h.link) .. " was assigned to you, but the game does not let you roll on it.")
        return
    end
    autoRolled[h.rollID] = roll
    RollOnLoot(h.rollID, roll)
    Dismiss(h.rollID)
    LT.Print("Gargul Master Loot: " .. tostring(h.link) .. " was assigned to you.")
end

-- wait for the master looter to say who gets it: no roll buttons meanwhile
local function Hold(rollID, link, itemID, timeout)
    local key = tostring(rollID)
    local h = { key = key, rollID = rollID, link = link, itemID = itemID, heldAt = GetTime() }
    held[key] = h
    local LR = Boxes()
    if LR and LR.Hold then LR.Hold(rollID) end
    h.timer = C_Timer.NewTimer(max(timeout, 0.1), function()
        h.timer = nil
        if held[key] == h then Resolve(h, false) end
    end)
    Say(A.gmlRollReceived, { rollID = rollID, itemLink = link, bagSpace = FreeBagSlots() > 0 })
end
ML._Held = function() return held end   -- (tests)

-- Everyone passing while the master looter cannot roll (offline, out of
-- range) would leave the item on the corpse for whoever loots first
local function MasterLooterCanRoll()
    local s = ML.session
    local unit = s and LT.UnitOf(s.ml)
    if not unit then return false, "the master looter is not in the group" end
    if UnitIsConnected and not UnitIsConnected(unit) then return false, "the master looter is offline" end
    if UnitIsVisible and not UnitIsVisible(unit) then return false, "the master looter is out of range" end
    return true
end

-- is everything this file relies on to pass still in place?
local function Integrity()
    if not ML.session then return false, "The Gargul Master Loot session is missing" end
    if not armed then return false, "The auto-pass listener is not running" end
    if not beat then return false, "The heartbeat was stopped" end
    if not resumePending and not LT.InGroup(ML.session.ml) then return false, "The master looter is not in the group" end
    return true
end

local function ReportTamper(reason)
    if reportedTamper == reason then return end
    reportedTamper = reason
    Say(A.gmlStateChange, { event = "tamper", reason = reason })
end

local function RollSeconds(rollTime)
    rollTime = tonumber(rollTime)
    if not rollTime or rollTime <= 0 then return ML.DEFAULT_ROLL end
    return rollTime >= 1000 and rollTime / 1000 or rollTime
end
local function HoldSeconds(secs) return max(secs - ML.HOLD_MARGIN, secs * 0.75) end

local function OnStartRoll(rollID, rollTime)
    local s = ML.session
    if not (armed and s and rollID) or IsMe(s.ml) then return end
    local fine, why = Integrity()
    if not fine then ReportTamper(why) end
    local link = GetLootRollItemLink(rollID)
    local itemID = LT.ItemID(link)
    if not itemID then return end
    local secs = RollSeconds(rollTime)
    local startedAt = GetTime()
    Details(link, function(d)
        if not (armed and ML.session == s and d) then return end
        local action = ML.ItemAction(d, itemID)
        if not action then return end
        -- nobody depends on the master looter for this one
        if action == RANDOM then return RollRandom(rollID) end
        local can, skip = MasterLooterCanRoll()
        if not can then
            LT.Print("Gargul Master Loot did not pass on " .. tostring(link) .. ": " .. skip .. ". Roll as you normally would.")
            Say(A.gmlStateChange, { event = "skipped", itemLink = link, reason = skip })
            -- (as you normally would: ZacUI's own auto-roll, when it is set up)
            local AR = ns.QoL and ns.QoL.AutoRoll
            if AR and AR.Roll then AR.Roll(rollID) end
            return
        end
        if action == ASSIGN then
            return Hold(rollID, link, itemID, startedAt + HoldSeconds(secs) - GetTime())
        end
        Pass(rollID, link)
    end)
end

local function Heartbeat()
    if not armed then return end
    local fine, why = Integrity()
    if not fine then ReportTamper(why) else reportedTamper = nil end
    -- (skipped when something else went out just now)
    if GetTime() - lastSent < ML.HEARTBEAT - 1 then return end
    Say(A.gmlHeartbeat, { ok = fine, reason = why, actionsFingerprint = ML.ActionsPrint() })
end
ML._Heartbeat = Heartbeat   -- (tests)

-- ============================================================
-- ARMED: answering rolls, the heartbeat, saying when we come and go
-- ============================================================
local events = CreateFrame("Frame")
local ARMED_EVENTS = { "START_LOOT_ROLL", "CONFIRM_LOOT_ROLL", "CANCEL_LOOT_ROLL", "PLAYER_LOGOUT",
    "PLAYER_ENTERING_WORLD" }

local function Arm()
    if armed then return end
    armed = true
    reportedTamper = nil
    held, autoRolled = {}, {}
    for _, e in ipairs(ARMED_EVENTS) do events:RegisterEvent(e) end
    beat = C_Timer.NewTicker(ML.HEARTBEAT, Heartbeat)
end

local function Disarm()
    if not armed then return end
    armed = false
    for _, e in ipairs(ARMED_EVENTS) do events:UnregisterEvent(e) end
    if beat then beat:Cancel() beat = nil end
    if loadedTimer then loadedTimer:Cancel() loadedTimer = nil end
    -- the rolls being held are the player's again
    for _, h in pairs(held) do
        if not Unhold(h, true) then
            LT.Print("Gargul Master Loot ended before " .. tostring(h.link) .. " was assigned: roll on it yourself if "
                .. "you still can.")
        end
    end
    held, autoRolled = {}, {}
end

local Finish
local function Validate()
    local s = ML.session
    if not s or resumePending then return end
    local reason
    if not IsInGroup() then
        reason = "you are no longer in a group"
    else
        local method = LootMethod()
        if method and method ~= "group" and method ~= "needbeforegreed" then
            reason = "the loot method changed"
        elseif not LT.InGroup(s.ml) then
            reason = "the master looter left the group"
        elseif not IsManager(s.ml) then
            reason = "the master looter no longer has lead or assist"
        end
    end
    if reason then Finish(reason) end
end
ML._Validate = Validate   -- (tests)

local function ValidateSoon()
    if validateTimer or not ML.session then return end
    -- (the loot method and the roster can lag behind their events)
    validateTimer = C_Timer.NewTimer(1, function()
        validateTimer = nil
        Validate()
    end)
end

function Finish(reason)
    local s = ML.session
    if unconfirmedTimer then unconfirmedTimer:Cancel() unconfirmedTimer = nil end
    if resumeTimer then resumeTimer:Cancel() resumeTimer = nil end
    resumePending = false
    ML.session = nil
    refused = {}
    Persist()
    Disarm()
    if s then
        LT.Print("Gargul Master Loot ended: " .. tostring(reason or "") .. ". Your loot rolls are yours to click again.")
        if LT.MasterLootWindow and LT.MasterLootWindow.Changed then LT.MasterLootWindow.Changed() end
    end
end
ML._Finish = Finish   -- (tests)

-- after a /reload or a login: is the session we kept still running?
local function RequestSync()
    local s = ML.session
    if not s then return end
    local id = s.id
    Say(A.gmlSyncRequest, { sessionID = id }, { onResponse = function(reply)
        local c = reply.content
        if type(c) ~= "table" or c.sessionID ~= id or not ML.session or ML.session.id ~= id then return end
        if not Same(reply.sender, ML.session.ml) then return end
        local cover = Cover(ML.session)
        if c.active == false then
            Finish("the master looter ended it while you were away")
        elseif c.active == true and (ML.RULE_SETS[cover].syncCoverage or c.coverage ~= nil)
            and c.coverage ~= ML.Coverage(cover) then
            -- one of the two updated in the meantime: the same check as at the opt-in
            Finish("the master looter's Gargul now covers different items than when you opted in")
        elseif c.active == true and c.actions ~= nil then
            ML.session.actions = ML.CleanActions(c.actions)
            SetRules(ML.session, c.itemRules)
            Persist()
        end
    end })
end

local function Resume()
    resumeTimer = nil
    resumePending = false
    if not ML.session then return end
    Validate()
    if ML.session then RequestSync() end
end

events:SetScript("OnEvent", function(_, event, a, b)
    if event == "START_LOOT_ROLL" then
        OnStartRoll(tonumber(a), b)
    elseif event == "CONFIRM_LOOT_ROLL" then
        -- bind on pickup asks "are you sure": only for the rolls made here
        local rollID = tonumber(a)
        if not rollID or autoRolled[rollID] == nil then return end
        ConfirmLootRoll(rollID, b)
        if StaticPopup_Hide then StaticPopup_Hide("CONFIRM_LOOT_ROLL") end
        Dismiss(rollID)
    elseif event == "CANCEL_LOOT_ROLL" then
        -- the roll ended early: nothing left to wait for
        local h = held[tostring(tonumber(a) or "")]
        if h then Unhold(h) end
        autoRolled[tonumber(a) or 0] = nil
    elseif event == "PLAYER_LOGOUT" then
        -- best effort; a reload shows up as "loaded" soon after
        Say(A.gmlStateChange, { event = "loggingOut" }, { prio = "ALERT" })
    elseif event == "PLAYER_ENTERING_WORLD" then
        if loadedTimer then loadedTimer:Cancel() end
        loadedTimer = C_Timer.NewTimer(3, function()
            loadedTimer = nil
            -- (the fingerprint lets the master looter send again whatever
            -- was missed behind the loading screen)
            if armed then Say(A.gmlStateChange, { event = "loaded", actionsFingerprint = ML.ActionsPrint() }) end
        end)
    end
end)

-- the group and the loot method, watched whenever a session is on
local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event)
    if not ML.session then return end
    if event == "GROUP_LEFT" then return Finish("you left the group") end
    ValidateSoon()
end)

-- ============================================================
-- FROM THE MASTER LOOTER
-- ============================================================
local function InGuildWithMe(name)
    local unit = LT.UnitOf(name)
    if not (unit and GetGuildInfo) then return false end
    local mine, _, _, mineRealm = GetGuildInfo("player")
    local theirs, _, _, theirRealm = GetGuildInfo(unit)
    return mine ~= nil and theirs == mine and theirRealm == mineRealm
end

local function Accept(msg)
    local c = msg.content
    if ML.session then
        Answer(msg, c.sessionID, "busy", { masterLooter = LT.Show(ML.session.ml) })
        LT.Print("You are already in " .. LT.Colored(ML.session.ml) .. "'s Gargul Master Loot session.")
        return
    end
    ML.session = {
        active = true,
        confirmed = false,
        id = c.sessionID,
        ml = msg.sender,
        startedAt = GetServerTime and GetServerTime() or 0,
        passes = 0,
        actions = ML.CleanActions(c.actions),
        cover = ML.RulesOf(c.coverage),
    }
    SetRules(ML.session, c.itemRules)
    Persist()
    Arm()
    Answer(msg, c.sessionID, "accepted")
    LT.Print("You opted in to Gargul Master Loot: ZacUI now answers loot rolls for you the way " .. LT.Colored(msg.sender)
        .. " set them.")
    -- never confirmed: not stuck passing on everything for ever
    local id = c.sessionID
    if unconfirmedTimer then unconfirmedTimer:Cancel() end
    unconfirmedTimer = C_Timer.NewTimer(ML.UNCONFIRMED, function()
        unconfirmedTimer = nil
        if ML.session and ML.session.id == id and ML.session.confirmed == false then
            Finish("the master looter never confirmed the start")
        end
    end)
    if LT.MasterLootWindow and LT.MasterLootWindow.Changed then LT.MasterLootWindow.Changed() end
end

-- the master looter asks us to opt in
Comm.On(A.gmlOptInRequest, function(msg)
    local c = msg.content
    if msg.isSelf or not IsInGroup() or not IsManager(msg.sender) then return end
    local s = ML.session

    -- already in this session: confirm (the rules may have changed)
    if s and s.id == c.sessionID then
        if FromMasterLooter(msg) then
            -- (the master looter updated Gargul and came back to the session)
            s.cover = ML.RulesOf(c.coverage) or s.cover
            s.actions = ML.CleanActions(c.actions)
            -- (after the master looter's reload the item rules come on their own)
            if c.itemRules ~= nil then SetRules(s, c.itemRules) end
            Persist()
        end
        return Answer(msg, c.sessionID, "accepted")
    end
    -- our master looter starting over: we missed the end of the last one
    if s and FromMasterLooter(msg) then
        Finish("the master looter started a new session")
        s = nil
    end
    -- one session a group: whoever runs ours has to stop it first
    if s then
        Answer(msg, c.sessionID, "busy", { masterLooter = LT.Show(s.ml) })
        refused[c.sessionID] = true
        return
    end

    local who = LT.Colored(msg.sender)
    -- a session that needs a newer Gargul than this file follows: the
    -- answer carries our version, so the master looter sees "outdated"
    if type(c.minimumVersion) == "string" and Comm.Newer(c.minimumVersion, Comm.BUILT_FOR) then
        Answer(msg, c.sessionID, "prompted")
        if not told["min" .. c.minimumVersion] then
            told["min" .. c.minimumVersion] = true
            LT.Print(who .. " wants to start Gargul Master Loot, which now needs Gargul " .. c.minimumVersion
                .. "; ZacUI follows Gargul " .. Comm.BUILT_FOR .. ". Update ZacUI to take part. Until then your loot "
                .. "rolls stay yours to click.")
        end
        return
    end
    -- rules that reach different items: passing would not match
    if not ML.RulesOf(c.coverage) then
        Answer(msg, c.sessionID, "mismatch")
        if not refused[c.sessionID] then
            refused[c.sessionID] = true
            LT.Print(who .. " wants to start Gargul Master Loot, but their Gargul covers different items than the "
                .. Comm.BUILT_FOR .. " ZacUI follows. Update ZacUI (and they their Gargul) to take part. Until then "
                .. "your loot rolls stay yours to click.")
        end
        return
    end

    Answer(msg, c.sessionID, "prompted")
    if pending[c.sessionID] then return end
    local cfg = LT.Cfg()
    local guild = InGuildWithMe(msg.sender)
    if guild and cfg and cfg.gml and cfg.gml.autoGuild then
        Accept(msg)
        LT.Print("Opted in without asking because " .. who .. " is in your guild (Settings > Loot).")
        return
    end
    if not LT.MasterLootWindow then return end
    pending[c.sessionID] = true
    LT.Alert(true)
    LT.MasterLootWindow.Ask({ sessionID = c.sessionID, masterLooter = msg.sender, guild = guild }, function(yes)
        pending[c.sessionID] = nil
        if not yes then return Answer(msg, c.sessionID, "declined") end
        Accept(msg)
    end)
end)

-- the roster check passed: the master looter made it official
Comm.On(A.gmlActivate, function(msg)
    local s = ML.session
    if msg.isSelf or not s or s.id ~= msg.content.sessionID or not FromMasterLooter(msg) or s.confirmed == true then
        return
    end
    s.confirmed = true
    if unconfirmedTimer then unconfirmedTimer:Cancel() unconfirmedTimer = nil end
    Persist()
    LT.Print("Gargul Master Loot is active: " .. LT.Colored(s.ml) .. " is the master looter.")
    if LT.MasterLootWindow and LT.MasterLootWindow.Changed then LT.MasterLootWindow.Changed() end
end)

-- the master looter (or the leader) ended it
Comm.On(A.gmlEnd, function(msg)
    local c = msg.content
    if msg.isSelf then return end
    if LT.MasterLootWindow then LT.MasterLootWindow.Hide(c.sessionID) end
    pending[c.sessionID] = nil
    local s = ML.session
    if not s or s.id ~= c.sessionID then return end
    if not FromMasterLooter(msg) and not IsLeader(msg.sender) then return end
    Finish(Clean(c.reason, 120) or "ended by the master looter")
end)

-- the master looter changed what happens to a quality or an item
Comm.On(A.gmlActions, function(msg)
    local s = ML.session
    if msg.isSelf or not s or s.id ~= msg.content.sessionID or not FromMasterLooter(msg) then return end
    s.actions = ML.CleanActions(msg.content.actions)
    SetRules(s, msg.content.itemRules)
    Persist()
end)

-- the master looter gave a held item to someone
Comm.On(A.gmlAssign, function(msg)
    local c = msg.content
    local s = ML.session
    if not armed or msg.isSelf or not s or s.id ~= c.sessionID or not FromMasterLooter(msg) then return end
    local itemID = LT.ItemID(c.itemLink) or tonumber(c.itemLink)
    local h = held[tostring(tonumber(c.rollID) or "")]
    -- the roll numbers should match; if not, the oldest held copy of the item
    if not h or h.itemID ~= itemID then
        h = nil
        for _, x in pairs(held) do
            if x.itemID == itemID and (not h or x.heldAt < h.heldAt) then h = x end
        end
    end
    if h then Resolve(h, IsMe(c.winner)) end
end)

-- ============================================================
-- START AND STOP (with the Loot part), AND WHAT IS SAID ABOUT IT
-- ============================================================
function ML.Start()
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "GROUP_LEFT" }) do
        watch:RegisterEvent(e)
    end
    if ML.session then return end
    -- a session kept through a /reload or a short disconnect
    local saved = LT.Char().gml
    if type(saved) == "table" and saved.active and type(saved.id) == "string" and type(saved.ml) == "string" then
        saved.actions = ML.CleanActions(saved.actions)
        SetRules(saved, saved.rules)
        ML.session = saved
        -- the group is not known yet right after a login: checking now
        -- could end a session that is perfectly fine
        resumePending = true
        Arm()
        resumeTimer = C_Timer.NewTimer(ML.RESUME_AFTER, Resume)
    else
        LT.Char().gml = nil
    end
end

function ML.Stop()
    watch:UnregisterAllEvents()
    if validateTimer then validateTimer:Cancel() validateTimer = nil end
    if not ML.session then return end
    -- switched off mid-session: the master looter is told, not left to
    -- find out from a roll
    Say(A.gmlStateChange, { event = "tamper", reason = "ZacUI's loot part was switched off" }, { prio = "ALERT" })
    Finish("ZacUI's loot part was switched off")
end

-- (tests: what a /reload leaves behind - nothing running, the saved copy)
function ML._Reloaded()
    if armed then
        armed = false
        for _, e in ipairs(ARMED_EVENTS) do events:UnregisterEvent(e) end
    end
    if beat then beat:Cancel() end
    if unconfirmedTimer then unconfirmedTimer:Cancel() end
    if resumeTimer then resumeTimer:Cancel() end
    if validateTimer then validateTimer:Cancel() end
    if loadedTimer then loadedTimer:Cancel() end
    beat, unconfirmedTimer, resumeTimer, validateTimer, loadedTimer = nil, nil, nil, nil, nil
    for _, h in pairs(held) do Unhold(h) end
    held, autoRolled, pending, refused = {}, {}, {}, {}
    resumePending = false
    ML.session = nil
end

local ACTION_WORDS = {
    [RANDOM] = "everyone Greeds",
    [SELF] = "everyone passes, the master looter takes it",
    [ASSIGN] = "held until the master looter picks who gets it",
}
local KEY_WORDS = { poor = "Poor", common = "Common", uncommon = "Uncommon", rare = "Rare", epic = "Epic",
    recipe = "Recipes" }

-- for /zui loot gml and the Loot page
function ML.Status()
    local s = ML.session
    if not s then
        return { "Gargul Master Loot: not in a session. When a leader or assistant on Gargul starts one, ZacUI asks "
            .. "whether you opt in." }
    end
    local lines = {}
    lines[#lines + 1] = "Gargul Master Loot: opted in, " .. LT.Colored(s.ml) .. " is the master looter"
        .. (s.confirmed and "." or " (waiting for them to confirm the start).")
    local n = 0
    for _ in pairs(s.rules or {}) do n = n + 1 end
    for _, key in ipairs(ML.ACTION_KEYS) do
        local a = (s.actions or {})[key] or (key == "recipe" and ASSIGN or SELF)
        lines[#lines + 1] = "  " .. KEY_WORDS[key] .. ": " .. ACTION_WORDS[a]
    end
    lines[#lines + 1] = "  Legendaries and items the master looter could not trade on: held until they pick"
        .. (ML.RULE_SETS[Cover(s)].ruleFirst and ", unless they have a rule of their own." or ".")
    if n > 0 then lines[#lines + 1] = "  " .. n .. " item" .. (n == 1 and " has" or "s have") .. " a rule of their own." end
    lines[#lines + 1] = "  Passed for you so far: " .. (tonumber(s.passes) or 0) .. ". It ends when they stop it or you "
        .. "leave the group."
    return lines
end
