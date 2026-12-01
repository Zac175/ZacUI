-- CB_Handoff - the bars' settings handed between ZacUI and the standalone
-- consumable bars (Zac's Consumable Bars, which is built from this part).
-- Part of ZacUI; load order is set by the TOC.
--
-- Only one of the two runs: the standalone sleeps while ZacUI is switched
-- on. Whichever ran last holds the newer settings, so:
--   * the standalone, at logout, stamps the time (handoff.out);
--   * ZacUI, at login, takes the standalone's bars (their settings and
--     their places) when that stamp is newer than the last one it took;
--   * ZacUI, at logout, leaves a copy of its own (handoff.give) for the
--     standalone to take the same way the next time it runs.
-- All of it sits in the standalone's saved variable, the only one both
-- can see: the game loads a saved variable only for an addon that is
-- switched on, so nothing is handed over while the standalone is unticked.
-- What a take replaces is kept in <saved variable>.consbarsBackup.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local CB = ns.ConsBars
if not CB then return end

local BOX = "ZacConsumableBarsDB"
local MOVERS = { "consbars_main", "consbars_potions", "consbars_weapons" }

local function Copy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, x in pairs(v) do out[Copy(k, seen)] = Copy(x, seen) end
    return out
end

local function Box(make)
    local box = _G[BOX]
    if type(box) ~= "table" then return nil end
    if type(box.handoff) ~= "table" then
        if not make then return nil end
        box.handoff = {}
    end
    return box.handoff, box
end

-- what a side holds: the bars' settings and where each bar sits
local function Read(db)
    local out = { consbars = Copy(db.consbars), movers = {} }
    for _, k in ipairs(MOVERS) do
        if type(db.movers) == "table" and db.movers[k] ~= nil then out.movers[k] = Copy(db.movers[k]) end
    end
    return out
end

-- At login, before the bars read their settings. True when they came over.
function CB.HandoffTake()
    if type(ZacUIDB) ~= "table" then return false end
    local slot, box = Box(false)
    if not slot then return false end
    local stamp, from
    if ns.STANDALONE then
        if type(slot.give) ~= "table" then return false end
        stamp, from = tonumber(slot.give.at), slot.give.data
    else
        stamp, from = tonumber(slot.out), box
    end
    if type(from) ~= "table" or type(from.consbars) ~= "table" or not stamp then return false end
    if stamp <= (tonumber(ZacUIDB.consbarsTaken) or 0) then return false end

    ZacUIDB.consbarsBackup = { t = time(), data = Read(ZacUIDB) }
    ZacUIDB.consbars = Copy(from.consbars)
    ZacUIDB.movers = ZacUIDB.movers or {}
    for _, k in ipairs(MOVERS) do
        if type(from.movers) == "table" and from.movers[k] ~= nil then ZacUIDB.movers[k] = Copy(from.movers[k]) end
    end
    ZacUIDB.consbarsTaken = stamp
    CB._filled = nil            -- (CB.Cfg fills the new table's defaults)

    local other = ns.STANDALONE and "ZacUI" or "Zac's Consumable Bars"
    if C_Timer and C_Timer.After and ns.Print then
        C_Timer.After(6, function() ns.Print("Your consumable bars came over from " .. other .. ".") end)
    end
    return true
end

-- At logout.
function CB.HandoffLeave()
    if type(ZacUIDB) ~= "table" then return end
    local slot = Box(true)
    if not slot then return end
    if ns.STANDALONE then
        slot.out = time()
        return
    end
    if type(ZacUIDB.consbars) ~= "table" then return end
    slot.give = { at = time(), data = Read(ZacUIDB) }
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function() pcall(CB.HandoffLeave) end)
