-- ============================================================================
-- Zacui_UnitFrames - UnitAuras.lua
-- ONE AURA READ FOR THE UNIT FRAMES (2026-12-18, Zac: "is there anymore more
-- bullshit that uses 5 different systems trying to all work together in my
-- addons?").
--
-- A frame's buff and debuff icons, its dispel tint and glow (Elements.lua),
-- its effects (Effects.lua), buff spots (Spots.lua) and missing buffs
-- (MissingBuffs.lua) all want one thing: what one unit wears. Each used to
-- read it on its own - four readers with four ideas of what the game hides
-- on WoW Forever, and three more UNIT_AURA listeners for every unit in
-- sight, each with its own list of who changed. Now one listener counts the
-- changes of each unit token, and a unit's auras are read at most once per
-- change, for all of them:
--
--   UA.Serial(unit)         a number that moves on every aura change of that
--                           unit token: a reader that kept what it painted
--                           compares it to know whether to paint again
--   UA.List(unit, harmful)  the unit's debuffs (harmful) or buffs, in the
--                           game's order: a list of records shared by every
--                           reader. Read the list where you get it - the
--                           records are refilled on the next change.
--
-- A record holds the aura's values as the game gives them - on WoW Forever,
-- in a fight, some can be hidden values, which may be shown (a texture, a
-- timer) but not compared:
--   name, icon, count, source, spellId, dispelType, duration, expires
--   mine        from you (the game's never-hidden flag when the caster is hidden)
--   data        the game's own aura table (the clients that have one): a
--               hidden aura's icon and timer are shown straight from it
--   hidden      its name, type or spell number is hidden (on the hiding client
--               also its stacks or caster): it can't be matched to anything
--   nameHidden  its name is hidden
--   anyHidden   its name, spell number, icon, stacks or times are hidden
--   refused     the game would not read it at all (no data either)
--
-- A list is kept for its unit token while the token's change count and the
-- unit's GUID stay the same: a raid token that now means someone else (the
-- roster moved) is read again. A unit whose GUID the game hides is read every
-- time it is asked for.
--
-- COST: one table write per UNIT_AURA. The reads happen when a reader asks.
--
-- Part of ZacUI. Loaded before Elements.lua (TOC).
-- ============================================================================
local _, ns = ...

local UA = {}
ns.UnitAuras = UA

local isSecret = issecretvalue
local hiddenClient = _G.ZACUI_MODERN and true or false
local pcall, type = pcall, type

local function Secret(v) return isSecret ~= nil and isSecret(v) and true or false end

-- ----------------------------------------------------------------------------
-- What changed
-- ----------------------------------------------------------------------------
local serial = {}
function UA.Serial(unit) return serial[unit] or 0 end

local ev = CreateFrame("Frame")
ev:RegisterEvent("UNIT_AURA")
ev:SetScript("OnEvent", function(_, _, unit)
    -- (a count and nothing else: this fires many times a second in a raid)
    if unit then serial[unit] = (serial[unit] or 0) + 1 end
end)

-- ----------------------------------------------------------------------------
-- The read
-- ----------------------------------------------------------------------------
-- fills r with aura `index`; false at the end of the list. getData: the
-- newer clients' C_UnitAuras.GetAuraDataByIndex, else the older UnitAura.
local function Fill(r, getData, unit, index, filter)
    if getData then
        local a
        if hiddenClient then
            local ok, got = pcall(getData, unit, index, filter)
            if not ok then
                r.name, r.icon, r.count, r.source, r.spellId, r.dispelType, r.duration, r.expires = nil, nil, nil, nil, nil, nil, nil, nil
                r.mine, r.data, r.hidden, r.nameHidden, r.anyHidden, r.refused = false, nil, true, true, true, true
                return true
            end
            a = got
        else
            a = getData(unit, index, filter)
        end
        if not a then return false end
        local hidden = Secret(a.name) or Secret(a.dispelName) or Secret(a.spellId)
            or (hiddenClient and (Secret(a.applications) or Secret(a.sourceUnit)))
        -- (a client that hides values but is not the hiding client itself
        -- has no way to show one: the aura reads as the end of the list, as
        -- it always did there)
        if hidden and not hiddenClient then return false end
        r.name, r.icon, r.count = a.name, a.icon, a.applications
        r.source, r.spellId, r.dispelType = a.sourceUnit, a.spellId, a.dispelName
        r.duration, r.expires = a.duration, a.expirationTime
        r.data, r.hidden, r.refused = a, hidden, false
        r.nameHidden = Secret(a.name)
        r.anyHidden = r.nameHidden or Secret(a.spellId) or Secret(a.icon) or Secret(a.duration)
            or Secret(a.expirationTime) or Secret(a.applications)
        if Secret(a.sourceUnit) then r.mine = a.isFromPlayerOrPlayerPet == true
        else r.mine = a.sourceUnit == "player" end
        return true
    else
        local name, icon, count, dispelType, duration, expires, source, _, _, spellId = UnitAura(unit, index, filter)
        if name == nil then return false end
        r.name, r.icon, r.count, r.source, r.spellId, r.dispelType = name, icon, count, source, spellId, dispelType
        r.duration, r.expires, r.mine = duration, expires, source == "player"
        r.data, r.hidden, r.nameHidden, r.anyHidden, r.refused = nil, false, false, false, false
        return true
    end
end

local lists = {}       -- [unit] = { [true] = debuffs, [false] = buffs }
local EMPTY = { n = 0 }

function UA.List(unit, harmful)
    local getData = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not unit or not (getData or UnitAura) then return EMPTY end
    harmful = harmful and true or false
    local byUnit = lists[unit]
    if not byUnit then byUnit = {} lists[unit] = byUnit end
    local list = byUnit[harmful]
    if not list then list = { n = 0 } byUnit[harmful] = list end
    local guid = UnitGUID(unit)
    if Secret(guid) then guid = nil end
    local s = serial[unit] or 0
    if guid ~= nil and list.guid == guid and list.serial == s then return list end
    local filter = harmful and "HARMFUL" or "HELPFUL"
    local n = 0
    for index = 1, 40 do
        local r = list[index]
        if not r then r = {} list[index] = r end
        if not Fill(r, getData, unit, index, filter) then break end
        n = index
    end
    for i = #list, n + 1, -1 do list[i] = nil end
    list.n, list.guid, list.serial = n, guid, s
    return list
end
