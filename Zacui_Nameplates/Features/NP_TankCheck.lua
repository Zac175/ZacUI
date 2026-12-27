-- NP_TankCheck - who has the mob, and is that a tank (2026-12-21).
-- Zac: "a way on nameplates or something that confirms if a tank is
-- tanking a mob or another dps warrior is tanking the mob/boss i lost
-- buffs this week during 1 raid because i was hitting a mob that was
-- tanked by a dps warrior and not a tank."
-- Part of ZacUI; load order is set by the TOC.
--
-- The plate already names who each mob is on, under the bar, in their
-- class colour (NP_Extras) - and a tank warrior and a damage warrior are
-- the same colour. This says which it is, on that same name:
--   * a tank has it:        a shield before the name;
--   * anyone else in your group has it: a sword before the name and the
--     name in the warning colour; on YOUR target it also says NOT A TANK
--     and pulses;
--   * it is on you, on a pet, on someone outside the group, or nothing
--     here can tell: the name as it always was.
--
-- WHO COUNTS AS A TANK (each a switch; T.State), the surest first:
--   * never - the names the player lists as never a tank: not one,
--     whatever else says so;
--   * flags - the raid's own Main Tank mark, or the tank role where the
--     game has roles;
--   * names - the names the player lists (/zui tank adds or removes the
--     target);
--   * told  - what the player's OWN addon says: ZacUI and Readycheck each
--     say on the group's addon channel whether their player is a tank (by
--     talents; ZacRole below). It is taken both ways: one who says "not a
--     tank" is not one tonight, Revenge or no Revenge;
--   * seen  - anyone in the group seen tanking in the last SEEN_FOR
--     seconds: a warrior's Revenge, Shield Block or Shield Slam (in the
--     combat log, ns.CLEU), a druid in bear form or a paladin under
--     Righteous Fury (their buffs, looked at when a mob is on them) - unless
--     their Whirlwinds (a druid's cat attacks) this session outnumber it
--     three to one: a damage warrior who put a shield on for a pull;
--   * learned - what earlier nights showed (LEARNING below).
-- A class that cannot tank is "not a tank" at once. So is anyone told or
-- learned not to be one. A warrior, druid or paladin with nothing known
-- either way is "not a tank" only once at least one tank in the group IS
-- known - in a group where nobody is marked, listed, told, seen or
-- learned, nothing is said rather than a warning put on every mob.
--
-- LEARNING (2026-12-21, Zac: "any way we could make this smart and learn
-- over time?" / "you can use readycheck raid profiles etc. if that
-- helps"). What a raid profile holds is the player's own gear and
-- consumables; what Readycheck KNOWS that nothing on a plate can see is its
-- own player's talents - so every Readycheck (and every ZacUI) says it.
-- And each night is remembered per player, account-wide and outside every
-- profile (ZacUIDB.tankLearn, never exported):
--   * what their own addon said, and when (trusted for TOLD_DAYS);
--   * a night they were marked Main Tank;
--   * a night the combat log made plain: NIGHT_MIN tank moves and three
--     times their damage-stance moves is a tank night, the reverse a
--     damage night.
-- The last NIGHTS such nights inside NIGHT_DAYS vote. So a tank met before
-- is a tank from the first second of the pull, before he has pressed
-- anything, and a damage warrior met before is flagged at once. Players
-- not seen for 120 days are forgotten, the oldest first past KEEP.
--
-- ONLY THE ONE WHO REALLY HAS IT IS CALLED "NOT A TANK". A boss turns to
-- a player for as long as an ability on them takes - often with no cast
-- bar - and the name under the bar follows it (2026-12-02, of the threat
-- alert: "it alerts me about threat every time the boss uses an ability on
-- a person it swaps targets to cast on them"). So the warning is given
-- only when the game's own threat list also names that player as the one
-- tanking the mob; a look that is not that says nothing. A shield needs
-- no such check: a tank the mob looks at is a tank either way.
--
-- COST. The roster is read again only after it changes (a flag set by
-- the roster's events). The combat log listener is one sub-event and two
-- table lookups a line, on only while the check is on and you are in a
-- group. A plate asks once when its mob turns (UNIT_TARGET) and on the
-- plates' own half-second sweep in a fight. One short addon message when
-- you join a group or your talents change, and one in answer to a
-- newcomer's question.

local ns = _G.ZacUI
if not ns then return end

-- shared state from earlier ZacUI files
local NP = ns.Nameplates
local DB = NP.DB

local T = { SEEN_FOR = 300, TOLD_DAYS = 45, NIGHT_DAYS = 60, NIGHTS = 8, NIGHT_MIN = 10, KEEP = 400 }
NP.Tanks = T

local CAN_TANK = { WARRIOR = true, DRUID = true, PALADIN = true,
    DEATHKNIGHT = true, MONK = true, DEMONHUNTER = true }
-- seen in the combat log: Revenge, Shield Block, Shield Slam; Swipe, Growl,
-- Maul, Mangle (Bear), Lacerate; Holy Shield, Avenger's Shield
local CAST_IDS = { 6572, 2565, 23922, 779, 6795, 6807, 33878, 33745, 20925, 31935 }
-- the other way: Whirlwind; a cat's Shred, Claw, Rake, Ferocious Bite
local DPS_IDS = { 1680, 5221, 1082, 1822, 22568 }
-- worn: Bear Form, Dire Bear Form, Righteous Fury
local AURA_IDS = { 5487, 9634, 25780 }
local castNames, dpsNames, auraNames    -- [the spell's name on this client] = true

local function Names(ids)
    local out = {}
    for _, id in ipairs(ids) do
        local name = GetSpellInfo and GetSpellInfo(id)
        if name then out[name] = true end
    end
    return out
end

-- ============================================================
-- THE ROSTER
-- ============================================================
local member = {}               -- [guid] = their unit in your group ("raid7", "party2", "player")
local keyOf, classOf = {}, {}   -- [guid] = their name as the learning keeps it, and their class
local byShort = {}              -- [name, lowercased, no realm] = guid (who an addon message is from)
local flagged = {}              -- [guid] = "flag" | "name"
local knownN = 0                -- tanks known in the group: marked, listed, told or learned
local listed, listedSrc = {}, nil   -- the player's names, lowercased
local never, neverSrc = {}, nil     -- ... and the ones that are never one
local flagsSrc, toldSrc, learnedSrc
local dirty = true
local seenAt = {}               -- [guid] = when last seen tanking (the combat log)
local lastSeen                  -- when anyone in the group last was
local tk, dp = {}, {}           -- [guid] = tank moves / damage-stance moves seen this session
local toldNow = {}              -- [guid] = "T" | "D": what their own addon said this session
local auraAt, auraSays = {}, {} -- [guid] = when its buffs were last read, and the answer

local function Cfg()
    local d = DB()
    return d and d.tankCheck
end

local function Short(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("%-.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    return name:lower()
end

local function ReadList(text)
    local out = {}
    for n in tostring(text or ""):gmatch("[^,\n]+") do
        local s = Short(n)
        if s then out[s] = true end
    end
    return out
end

-- ============================================================
-- LEARNING: what earlier nights showed (ZacUIDB.tankLearn)
--   [name] = { c = class, s = the day last seen, told = "T" | "D",
--     toldDay = day, n = { [day] = "M" (marked Main Tank) | "T" | "D" } }
-- ============================================================
local function Today() return math.floor((time and time() or 0) / 86400) end
local function Store()
    ZacUIDB.tankLearn = ZacUIDB.tankLearn or {}
    return ZacUIDB.tankLearn
end
-- "T", "D" or nil
local function Learned(key)
    local rec = key and ZacUIDB and ZacUIDB.tankLearn and ZacUIDB.tankLearn[key]
    if not rec then return nil end
    local today = Today()
    if rec.told and rec.toldDay and today - rec.toldDay <= T.TOLD_DAYS then return rec.told end
    local t, d = 0, 0
    for day, v in pairs(rec.n or {}) do
        if today - day <= T.NIGHT_DAYS then
            if v == "D" then d = d + 1 else t = t + 1 end
        end
    end
    if t > d then return "T" elseif d > t then return "D" end
    return nil
end
-- how: "told" (their own addon), "mark" (Main Tank tonight), "log" (the combat log)
local function Learn(guid, verdict, how)
    local key = keyOf[guid]
    if not key then return end
    local store = Store()
    local today = Today()
    local rec = store[key]
    if not rec then
        rec = {}
        store[key] = rec
    end
    rec.c, rec.s = classOf[guid], today
    if how == "told" then
        if rec.told ~= verdict or rec.toldDay ~= today then dirty = true end
        rec.told, rec.toldDay = verdict, today
        return
    end
    rec.n = rec.n or {}
    local was = rec.n[today]
    local now = (how == "mark") and "M" or verdict
    if was == "M" or was == now then return end
    rec.n[today] = now
    dirty = true
    -- the oldest nights past NIGHTS go
    local days = {}
    for day in pairs(rec.n) do days[#days + 1] = day end
    if #days > T.NIGHTS then
        table.sort(days)
        for i = 1, #days - T.NIGHTS do rec.n[days[i]] = nil end
    end
end
-- once a session: players not met for 120 days go, the oldest first past KEEP
local pruned = false
local function Prune()
    if pruned or not (ZacUIDB and ZacUIDB.tankLearn) then return end
    pruned = true
    local store, today, list = ZacUIDB.tankLearn, Today(), {}
    for key, rec in pairs(store) do
        if type(rec) ~= "table" or today - (rec.s or 0) > 120 then
            store[key] = nil
        else
            list[#list + 1] = key
        end
    end
    if #list > T.KEEP then
        table.sort(list, function(a, b) return (store[a].s or 0) < (store[b].s or 0) end)
        for i = 1, #list - T.KEEP do store[list[i]] = nil end
    end
end
function T.Forget()
    if ZacUIDB then ZacUIDB.tankLearn = nil end
    dirty = true
end

local function Take(unit, tc, mainTank, role)
    local guid = ns.SafeGUID(unit)
    if not guid then return end
    member[guid] = unit
    local name, realm = UnitName(unit)
    local _, class = UnitClass(unit)
    local short = Short(name)
    if short then byShort[short] = guid end
    keyOf[guid] = name and ((realm and realm ~= "") and (name .. "-" .. realm) or name) or nil
    classOf[guid] = class
    local marked = tc.flags ~= false and (mainTank or role == "TANK")
    if mainTank then Learn(guid, "T", "mark") end
    if short and never[short] then return end
    local why
    if marked then why = "flag" end
    if not why and short and listed[short] then why = "name" end
    if why then
        flagged[guid] = why
        knownN = knownN + 1
    elseif tc.told ~= false and toldNow[guid] then
        if toldNow[guid] == "T" then knownN = knownN + 1 end
    elseif tc.learned ~= false and Learned(keyOf[guid]) == "T" then
        knownN = knownN + 1
    end
end

local function Rebuild(tc)
    dirty = false
    flagsSrc, toldSrc, learnedSrc = tc.flags, tc.told, tc.learned
    listedSrc, listed = tc.names, ReadList(tc.names)
    neverSrc, never = tc.never, ReadList(tc.never)
    Prune()
    wipe(member)
    wipe(keyOf)
    wipe(classOf)
    wipe(byShort)
    wipe(flagged)
    knownN = 0
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
            local _, _, _, _, _, _, _, _, _, role, _, combatRole = GetRaidRosterInfo(i)
            Take("raid" .. i, tc, role == "MAINTANK", combatRole)
        end
    elseif IsInGroup and IsInGroup() then
        for i = 0, 4 do
            local unit = i == 0 and "player" or ("party" .. i)
            if UnitExists(unit) then
                local mt = false
                if GetPartyAssignment then
                    local ok, says = pcall(GetPartyAssignment, "MAINTANK", unit)
                    mt = ok and says and true or false
                end
                Take(unit, tc, mt, UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) or nil)
            end
        end
    end
end

local function Fresh(tc)
    if dirty or tc.names ~= listedSrc or tc.never ~= neverSrc or tc.flags ~= flagsSrc
        or tc.told ~= toldSrc or tc.learned ~= learnedSrc then
        Rebuild(tc)
    end
end

-- ============================================================
-- SEEN TANKING
-- ============================================================
-- a damage dealer who put a shield on: three times as much the other way
local function MostlyDamage(guid)
    local d = dp[guid] or 0
    return d >= 6 and d >= 3 * (tk[guid] or 0)
end
-- a night the combat log has made plain, looked at every fifth move
local function Tally(guid)
    local t, d = tk[guid] or 0, dp[guid] or 0
    if (t + d) % 5 ~= 0 then return end
    if t >= T.NIGHT_MIN and t >= 3 * d then
        Learn(guid, "T", "log")
    elseif d >= T.NIGHT_MIN and d >= 3 * t then
        Learn(guid, "D", "log")
    end
end
local function OnLog(_, _, _, src, _, _, _, _, _, _, _, _, spellName)
    -- (the roster changed since it was last read: once, then not again)
    if dirty then
        local tc = Cfg()
        if tc then Rebuild(tc) end
    end
    if not spellName or not member[src] then return end
    if castNames[spellName] then
        tk[src] = (tk[src] or 0) + 1
        -- (a tank is "seen" only when it is not a damage dealer's odd Revenge)
        if not MostlyDamage(src) then
            local now = GetTime()
            seenAt[src] = now
            lastSeen = now
        end
        Tally(src)
    elseif dpsNames[spellName] then
        dp[src] = (dp[src] or 0) + 1
        Tally(src)
    end
end

-- the listener is there only while it can matter
local listening = false
local function Listen()
    local tc = Cfg()
    local want = tc and tc.enabled and (tc.seen ~= false or tc.learned ~= false) and NP.enabled
        and ((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup())) and true or false
    if want == listening then return end
    listening = want
    if want then
        castNames = castNames or Names(CAST_IDS)
        dpsNames = dpsNames or Names(DPS_IDS)
        ns.CLEU.On("npTankCheck", "SPELL_CAST_SUCCESS", OnLog)
    else
        ns.CLEU.Off("npTankCheck")
    end
end
T.Listen = Listen

-- bear form or Righteous Fury on them now (read at most every 2 s each)
local function WearsTank(unit, guid, now)
    if auraAt[guid] and now - auraAt[guid] < 2 then return auraSays[guid] end
    auraNames = auraNames or Names(AURA_IDS)
    local says = false
    if UnitBuff then
        for i = 1, 40 do
            local name = UnitBuff(unit, i)
            if not name then break end
            if auraNames[name] then says = true break end
        end
    end
    auraAt[guid], auraSays[guid] = now, says
    if says then lastSeen = now end
    return says
end

-- ============================================================
-- THE ANSWER
-- ============================================================
-- the game's threat list names this group member as the one tanking mob
local function ReallyHas(groupUnit, mob)
    if not UnitDetailedThreatSituation then return true end
    local tanking = UnitDetailedThreatSituation(groupUnit, mob)
    if ns.Hidden and ns.Hidden(tanking) then return false end
    return tanking and true or false
end

-- what is known of a group member: "tank" / "not" / nil, and why ("never",
-- "flag", "name", "told", "seen", "learned")
local function Known(tc, unit, guid, class, now)
    local short = Short(UnitName(unit))
    if short and never[short] then return "not", "never" end
    if flagged[guid] then return "tank", flagged[guid] end
    local told = tc.told ~= false and toldNow[guid] or nil
    if told == "T" then return "tank", "told" end
    if told == "D" then return "not", "told" end
    if tc.seen ~= false and not MostlyDamage(guid) then
        local at = seenAt[guid]
        if at and now - at < T.SEEN_FOR then return "tank", "seen" end
        if (class == "DRUID" or class == "PALADIN") and WearsTank(unit, guid, now) then return "tank", "seen" end
    end
    local learned = tc.learned ~= false and Learned(keyOf[guid]) or nil
    if learned == "T" then return "tank", "learned" end
    if learned == "D" then return "not", "learned" end
    return nil
end

-- unit: who a mob is on; mob: that mob's unit (nil = only "is this player
-- a tank" is asked). "tank", "not", or nil when nothing is said (you, a
-- pet, someone outside your group, a look that is not the mob's real
-- target, or nobody known to compare with yet).
function T.State(unit, mob)
    local tc = Cfg()
    if not (tc and tc.enabled) then return nil end
    if not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return nil end
    Fresh(tc)
    local guid = ns.SafeGUID(unit)
    if not guid or not member[guid] then return nil end
    local _, class = UnitClass(unit)
    local now = GetTime()
    local says = Known(tc, unit, guid, class, now)
    if says == "tank" then return "tank" end
    if says ~= "not" and CAN_TANK[class] then
        -- nothing known of this one: a tank has to be known to compare with
        local any = knownN > 0 or (tc.seen ~= false and lastSeen and now - lastSeen < T.SEEN_FOR)
        if not any then return nil end
    end
    if mob and not ReallyHas(member[guid], mob) then return nil end
    return "not"
end

-- what is known of a group member and why: "tank" / "not" / nil, then
-- "never", "flag", "name", "told", "seen" or "learned"
function T.Why(unit)
    local tc = Cfg()
    if not tc then return nil end
    Fresh(tc)
    local guid = ns.SafeGUID(unit)
    if not guid or not member[guid] then return nil end
    local _, class = UnitClass(unit)
    return Known(tc, unit, guid, class, GetTime())
end

-- ============================================================
-- ON THE PLATE
-- ============================================================
-- The icons are the game's own (Interface\Icons), in their own colours and
-- cut inside their border: a shield for a tank, a sword for anyone else.
-- (2026-12-23, Zac: "it should use an actual shield and sword icon not
-- some drawn in paint garbage") The first of each list is the default.
T.TANK_ICONS = {
    { "INV_Shield_06", "Shield" },
    { "Ability_Defend", "Shield Block" },
    { "Ability_Warrior_DefensiveStance", "Defensive Stance" },
}
T.NOT_ICONS = {
    { "INV_Sword_27", "Sword" },
    { "Ability_DualWield", "Two swords" },
    { "Ability_Warrior_OffensiveStance", "Battle Stance" },
}
T.ICON_SIZE = 12
local MARK = "|TInterface\\Icons\\%s:%d:%d:0:0:64:64:5:59:5:59|t"
-- (an icon name that is not a plain file name - a hand-edited or imported
-- setting - falls back to the list's first)
function T.Icon(name, list, size)
    if type(name) ~= "string" or not name:find("^[%w_]+$") then name = list[1][1] end
    size = math.floor(math.max(6, math.min(32, tonumber(size) or T.ICON_SIZE)) + 0.5)
    return MARK:format(name, size, size)
end
T.WORDS = "NOT A TANK"

-- The words under the bar and their colour, from the facts: the name of
-- who the mob is on (nil = the plate does not show names), their colour,
-- what T.State said and whether the plate is your target. Returns text,
-- r, g, b, and whether it pulses. The switches are read here, so the
-- settings preview's samples obey them exactly as a live plate does.
function T.Dress(tn, r, g, b, state, isTarget, d)
    local tc = d.tankCheck
    local name = d.extras.targetName and tn or nil
    if not (tc and tc.enabled and state) then return name or "", r, g, b, false end
    if state == "tank" then
        if not tc.mark then return name or "", r, g, b, false end
        local m = T.Icon(tc.tankIcon, T.TANK_ICONS, tc.iconSize)
        return name and (m .. " " .. name) or m, r, g, b, false
    end
    if not tc.warn then return name or "", r, g, b, false end
    local c = tc.notColor
    local text = T.Icon(tc.notIcon, T.NOT_ICONS, tc.iconSize)
    if name then text = text .. " " .. name end
    if isTarget and tc.words then text = text .. "  " .. T.WORDS end
    return text, c[1], c[2], c[3], (isTarget and tc.pulse) and true or false
end

-- the pulse: the names that are warning on your target breathe, by hand,
-- on one OnUpdate that is there only while one of them is
local pulsing = {}
local pulseF = CreateFrame("Frame")
pulseF:Hide()
pulseF:SetScript("OnUpdate", function(self)
    local a = 0.45 + 0.55 * math.abs(math.sin(GetTime() * 4.2))
    local any = false
    for f in pairs(pulsing) do
        if f:IsVisible() then
            f.targetName:SetAlpha(a)
            any = true
        else
            pulsing[f] = nil
            f.targetName:SetAlpha(1)
        end
    end
    if not any then self:Hide() end
end)
function T.Pulse(f, on)
    if on and ns.Motion and ns.Motion.Enabled and not ns.Motion.Enabled() then on = false end
    if on then
        if not pulsing[f] then
            pulsing[f] = true
            pulseF:Show()
        end
    elseif pulsing[f] then
        pulsing[f] = nil
        f.targetName:SetAlpha(1)
    end
end

-- ============================================================
-- ZACROLE: each player's own addon says whether its player is a tank
-- ============================================================
-- One addon message prefix, shared with Readycheck (Systems/Sync/
-- RoleAnnounce.lua sends the same three words): "T" I am a tank, "D" I am
-- not, "?" a newcomer asking everyone to say. Sent to the group's own
-- channel when you join a group, when your talents change, and in answer
-- to a "?" (a few seconds later, each at its own moment). With Readycheck
-- loaded it does the saying - it reads the talents more closely - and this
-- only listens.
local PREFIX = "ZacRole"
local OK_DIST = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

-- this player: "T", "D", or nil when the talents do not say
function T.Mine()
    local d = DB()
    local role = d and d.threat and d.threat.role
    if role == "TANK" then return "T" elseif role == "DPS" then return "D" end
    if not (GetNumTalents and GetTalentInfo) then return nil end
    local _, class = UnitClass("player")
    local tab = (class == "WARRIOR" and 3) or (class == "PALADIN" and 2) or nil
    if not tab then return nil end
    local pts, most = {}, 0
    for t = 1, 3 do
        local n = 0
        for i = 1, (GetNumTalents(t) or 0) do
            local _, _, _, _, rank = GetTalentInfo(t, i)
            n = n + (tonumber(rank) or 0)
        end
        pts[t] = n
        if n > most then most = n end
    end
    if most == 0 then return nil end
    -- a warrior with Defiance's worth of Protection tanks (deep
    -- Protection, or Fury with Protection); a paladin whose deepest tree it is
    if class == "WARRIOR" then return pts[3] >= 14 and "T" or "D" end
    return (pts[2] == most and pts[2] >= 21) and "T" or "D"
end

local function Says()
    local tc = Cfg()
    return tc and tc.enabled and tc.told ~= false and NP.enabled and true or false
end
local function Send(word)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    if ns.AddonMessagesBlocked and ns.AddonMessagesBlocked() then return end
    local ch = ns.GroupChannel and ns.GroupChannel()
    if ch then C_ChatInfo.SendAddonMessage(PREFIX, word, ch) end
end
local lastSaid, sayPending = -100, false
local function Say()
    sayPending = false
    if not Says() then return end
    local RC = _G.Readycheck
    if RC and RC.RoleAnnounce then return end
    local now = GetTime()
    if now - lastSaid < 10 then return end
    local mine = T.Mine()
    if not mine then return end
    lastSaid = now
    Send(mine)
end
local function SaySoon(base)
    if sayPending or not (C_Timer and C_Timer.After) then return end
    sayPending = true
    C_Timer.After((base or 1) + math.random() * 3, Say)
end
T.Say = Say
local lastAsked = -100
local function Ask()
    if not Says() then return end
    local now = GetTime()
    if now - lastAsked < 30 then return end
    lastAsked = now
    Send("?")
    SaySoon(1)
end
local function Heard(word, dist, sender)
    if not OK_DIST[dist] then return end
    if word == "?" then
        SaySoon(1)
        return
    end
    if word ~= "T" and word ~= "D" then return end
    local tc = Cfg()
    if not (tc and tc.enabled) then return end
    Fresh(tc)
    local guid = byShort[Short(sender) or ""]
    if not guid then return end
    if toldNow[guid] ~= word then
        toldNow[guid] = word
        dirty = true
    end
    Learn(guid, word, "told")
end

-- ============================================================
-- EVENTS, THE COMMAND
-- ============================================================
local ev = CreateFrame("Frame")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("CHAT_MSG_ADDON")
pcall(ev.RegisterEvent, ev, "PLAYER_ROLES_ASSIGNED")    -- (not an event on every client)
pcall(ev.RegisterEvent, ev, "CHARACTER_POINTS_CHANGED")
local wasGrouped = false
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "CHAT_MSG_ADDON" then
        if a1 == PREFIX then Heard(a2, a3, a4) end
        return
    end
    if event == "CHARACTER_POINTS_CHANGED" then
        SaySoon(2)
        return
    end
    dirty = true
    Listen()
    if event == "PLAYER_REGEN_DISABLED" then return end
    local grouped = ((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup())) and true or false
    -- (joining a group, or a login or reload inside one: ask who is what)
    if grouped and (not wasGrouped or event == "PLAYER_ENTERING_WORLD") then
        if C_Timer and C_Timer.After then C_Timer.After(4 + math.random() * 3, Ask) end
    end
    if not grouped then wipe(toldNow) end
    wasGrouped = grouped
end)
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
end
-- (a setting changed: the names are read again when next asked; the
-- listener follows the switches)
function T.Changed()
    dirty = true
    Listen()
end

local WHY = { never = "on your never list", flag = "marked Main Tank", name = "on your list", told = "their own addon says so",
    seen = "seen tanking just now", learned = "from earlier nights" }
-- /zui tank [name]: your target (or the name) on or off the list of tanks
-- /zui tank learned: what is known of everyone in the group, and why
-- /zui tank forget: everything learned on earlier nights goes
ns.SlashCommands.tank = function(rest)
    local tc = Cfg()
    if not tc then return end
    local name = type(rest) == "string" and rest:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if name:lower() == "forget" then
        T.Forget()
        ns.Print("Forgotten: what the tank check had learned on earlier nights. Your own lists are kept.")
        return
    end
    if name:lower() == "learned" then
        Fresh(tc)
        local tanks, nots = {}, {}
        for guid, unit in pairs(member) do
            if not UnitIsUnit(unit, "player") then
                local says, why = T.Why(unit)
                local who = UnitName(unit)
                if says == "tank" then tanks[#tanks + 1] = who .. " (" .. (WHY[why] or why) .. ")"
                elseif says == "not" then nots[#nots + 1] = who .. " (" .. (WHY[why] or why) .. ")" end
            end
        end
        table.sort(tanks) table.sort(nots)
        ns.Print("Tanks in this group: " .. (#tanks > 0 and table.concat(tanks, ", ") or "none known yet") .. ".")
        if #nots > 0 then ns.Print("Known not to be tanks: " .. table.concat(nots, ", ") .. ".") end
        return
    end
    if name == "" and UnitExists("target") and UnitIsPlayer("target") then name = UnitName("target") or "" end
    if name == "" then
        local list = (tc.names or "") ~= "" and tc.names or "nobody"
        ns.Print("Tanks you have listed: " .. list .. ". Target a player and type /zui tank, or /zui tank Name, to add or remove one. "
            .. "/zui tank learned shows what is known of this group.")
        return
    end
    local want, kept, found = Short(name), {}, false
    for n in tostring(tc.names or ""):gmatch("[^,\n]+") do
        local s = Short(n)
        if s == want then found = true elseif s then kept[#kept + 1] = (n:gsub("^%s+", ""):gsub("%s+$", "")) end
    end
    if not found then kept[#kept + 1] = name end
    tc.names = table.concat(kept, ", ")
    T.Changed()
    ns.Print(found and (name .. " is off your list of tanks.") or (name .. " is on your list of tanks."))
    if NP.RefreshAll then NP.RefreshAll() end
    if ns.RefreshConfig and ns.ConfigIsOpen and ns.ConfigIsOpen() then ns.RefreshConfig() end
end
