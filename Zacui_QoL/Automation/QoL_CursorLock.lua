-- QoL_CursorLock - the mouse kept inside the game window while you are in
-- a fight, for a second monitor beside the game: a turn of the camera
-- never lands the pointer on the other screen. It is the game's own
-- "Lock Cursor to Window" setting, switched on as the fight starts and
-- put back as it ends.
-- Off by default (Quality of life > Automation).
-- Part of ZacUI; load order is set by the TOC.
--
-- ONLY WHAT IT SWITCHED IS PUT BACK. If the game's setting is already on,
-- nothing is touched, in or out of a fight. A fight that ends by logging
-- out puts it back too. A game version without the setting: the card
-- says so and nothing runs.
-- COST: nothing while off; on, the two combat events.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local QoL = ns.QoL
if not QoL then return end

local CL = {}
QoL.CursorLock = CL

local OWN_ID = "qol_cursor_lock"
CL.CVAR = "ClipCursor"

local function DB()
    local q = QoL.DB()
    if type(q.cursorLock) ~= "table" then q.cursorLock = {} end
    return q.cursorLock
end
CL.DB = DB
local function Allowed() return not (ns.FeatureOn and not ns.FeatureOn(OWN_ID)) end
local function Get(name)
    local ok, v
    if C_CVar and C_CVar.GetCVar then ok, v = pcall(C_CVar.GetCVar, name)
    elseif GetCVar then ok, v = pcall(GetCVar, name) end
    if ok then return v end
    return nil
end
local function Set(name, value)
    if C_CVar and C_CVar.SetCVar then return pcall(C_CVar.SetCVar, name, value) end
    if SetCVar then return pcall(SetCVar, name, value) end
    return false
end
-- does this game version have the setting
function CL.Offered() return Get(CL.CVAR) ~= nil end
function CL.On() return Allowed() and QoL.enabled == true and DB().enabled == true and CL.Offered() end

local mine = false           -- it was switched on by this file, for this fight
function CL.Holding() return mine end
local function Lock()
    if mine then return end
    if Get(CL.CVAR) == "0" then
        Set(CL.CVAR, "1")
        mine = true
    end
end
local function Release()
    if not mine then return end
    mine = false
    Set(CL.CVAR, "0")
end

local ev
function CL.Apply()
    if not CL.On() then
        if ev then ev:UnregisterAllEvents() end
        Release()
        return
    end
    if not ev then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then Lock() else Release() end
        end)
    end
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:RegisterEvent("PLAYER_LOGOUT")
    if InCombatLockdown and InCombatLockdown() then Lock() end
end
function CL.Registered(e) return ev ~= nil and ev:IsEventRegistered(e) or false end

if Allowed() then
    local base = QoL.EnableAutomation
    function QoL.EnableAutomation(...)
        if base then base(...) end
        pcall(CL.Apply)
    end
end

-- ============================================================
-- THE PAGE: Quality of life > Automation
-- ============================================================
local function AddTab(page, tab, label, build)
    if ns.AddPageTab then return ns.AddPageTab(page, tab, label, build) end
    ns.PageTabs = ns.PageTabs or {}
    local l = ns.PageTabs[page] or {}
    ns.PageTabs[page] = l
    l[#l + 1] = { tab = tab, label = label, build = build }
end

AddTab("qol", "auto", "Automation", function(L)
    if not Allowed() then return end
    local UI = ns.UI
    local d = DB()
    L:Card("Mouse in a fight")
    local w = UI.Checkbox(L.current, "Keep the mouse inside the game window while in combat", d.enabled == true, function(v)
        d.enabled = v and true or nil
        if QoL.enabled then CL.Apply() end
        if ns.RefreshConfig then ns.RefreshConfig() end
    end, { tooltip = "For a second monitor: the game's own \"Lock Cursor to Window\" is switched on as a fight starts and "
        .. "put back as it ends. Already on in the game's options: nothing is changed." })
    L:Row(w, 17)
    if not CL.Offered() then
        UI.SetEnabled(w, false)
        L:Desc("This game version has no \"Lock Cursor to Window\" setting, so there is nothing to switch.")
    end
    L:EndCard()
end)

if ns.AddMenuKeywords then
    ns.AddMenuKeywords("qol", "cursor lock clip mouse window second monitor combat pointer leaves the game")
end
