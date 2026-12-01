-- NP_CrosshairHandoff - the crosshair's settings handed between ZacUI and
-- the standalone crosshair (Zac's Crosshair, which is built from
-- Crosshair_Core.lua). Part of ZacUI; load order is set by the TOC.
--
-- Only one of the two runs: the standalone sleeps while ZacUI is switched
-- on. Whichever ran last holds the newer settings, so:
--   * the standalone, at logout, stamps the time (handoff.out);
--   * ZacUI, at login, takes the standalone's crosshair when that stamp is
--     newer than the last one it took;
--   * ZacUI, at logout, leaves a copy of its own (handoff.give) for the
--     standalone to take the same way the next time it runs.
-- All of it sits in the standalone's saved variable, the only one both
-- can see: the game loads a saved variable only for an addon that is
-- switched on, so nothing is handed over while the standalone is unticked.
-- What a take replaces is kept in ZacUIDB.crosshairBackup.

local ADDON_NAME = ...
-- Zacui_Nameplates is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end
local CH, NP = ns.Crosshair, ns.Nameplates
if not (CH and NP and NP.DB) then return end

local BOX = "ZacCrosshairDB"

local function Copy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, x in pairs(v) do out[Copy(k, seen)] = Copy(x, seen) end
    return out
end

-- At login, before the crosshair is first drawn. True when it came over.
function CH.HandoffTake()
    if type(ZacUIDB) ~= "table" then return false end
    local box = _G[BOX]
    local slot = type(box) == "table" and box.handoff
    if type(slot) ~= "table" or type(box.crosshair) ~= "table" then return false end
    local stamp = tonumber(slot.out)
    if not stamp or stamp <= (tonumber(ZacUIDB.crosshairTaken) or 0) then return false end
    local d = NP.DB()
    if type(d) ~= "table" then return false end

    ZacUIDB.crosshairBackup = { t = time(), data = Copy(d.crosshair) }
    d.crosshair = Copy(box.crosshair)
    ZacUIDB.crosshairTaken = stamp
    CH.Refresh()

    if C_Timer and C_Timer.After and ns.Print then
        C_Timer.After(6, function() ns.Print("Your crosshair came over from Zac's Crosshair.") end)
    end
    return true
end

-- At logout.
function CH.HandoffLeave()
    if type(ZacUIDB) ~= "table" then return end
    local box = _G[BOX]
    if type(box) ~= "table" then return end
    local d = NP.DB()
    if type(d) ~= "table" or type(d.crosshair) ~= "table" then return end
    if type(box.handoff) ~= "table" then box.handoff = {} end
    box.handoff.give = { at = time(), data = Copy(d.crosshair) }
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then pcall(CH.HandoffTake) else pcall(CH.HandoffLeave) end
end)
