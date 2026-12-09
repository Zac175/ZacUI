-- ============================================================
-- Core_Backups - AUTOMATIC BACKUPS OF YOUR SETTINGS (2026-12-06, Zac: "do all
-- of it" after the side by side with EllesmereUI, which keeps a daily backup
-- and ZacUI kept none).
-- Part of ZacUI; load order is set by the TOC (after Core_Profiles).
--
-- A backup is what a profile is (Core_Profiles' Snapshot: every setting
-- ZacUI keeps, nothing gathered), with the day, the character and the
-- profile it was taken from. One is taken at the first login of a day,
-- BEFORE anything is changed that day, so it holds the settings as the last
-- session left them; the newest KEEP of them stay (ZacUIDB.backups, newest
-- first). Restoring one puts it on this character like wearing a profile
-- and needs a reload (the caller asks for it). Nothing here touches a
-- profile, and a restore first writes what the character has now back into
-- its profile's own backup slot ("before restore"), so it can be undone.
--
-- OFF on a setup that exists (ZacUIDB.backupCfg = nil): nothing is taken and
-- the saved file does not grow. ON for a brand-new install
-- (ns.freshInstall), which starts with it ticked. Profiles > Automatic
-- backups switches it and sets how many to keep.
--
--   ns.Backups.On() / .SetOn(v)      .Keep() / .SetKeep(n)
--   .List()                          the backups, newest first
--   .Make(note)                      one now (a second one on the same day replaces the day's automatic one)
--   .Restore(i)                      true, or false and why (the caller reloads)
--   .Delete(i)
-- ============================================================
local ADDON, ns = ...

local B = { KEEP = 5, KEEP_MIN = 1, KEEP_MAX = 14 }
ns.Backups = B

local function Cfg() return type(ZacUIDB) == "table" and type(ZacUIDB.backupCfg) == "table" and ZacUIDB.backupCfg or nil end
function B.On() local c = Cfg() return (c and c.on == true) or false end
function B.Keep()
    local c = Cfg()
    local n = math.floor(tonumber(c and c.keep) or B.KEEP)
    return math.max(B.KEEP_MIN, math.min(B.KEEP_MAX, n))
end
function B.SetOn(v)
    ZacUIDB.backupCfg = Cfg() or {}
    ZacUIDB.backupCfg.on = v and true or nil
end
function B.SetKeep(n)
    ZacUIDB.backupCfg = Cfg() or {}
    ZacUIDB.backupCfg.keep = math.max(B.KEEP_MIN, math.min(B.KEEP_MAX, math.floor(tonumber(n) or B.KEEP)))
    B.Trim()
end

function B.List()
    if type(ZacUIDB.backups) ~= "table" then return {} end
    return ZacUIDB.backups
end
local function Day(t) return date and date("%Y-%m-%d", t) or tostring(t) end
B.Day = Day

-- the newest Keep() automatic ones stay; one made by hand or before a
-- restore is kept on top of that count until it is the oldest
function B.Trim()
    local list = B.List()
    while #list > B.Keep() do table.remove(list) end
end

function B.Make(note)
    local P = ns.Profiles
    if not (P and P.Snapshot) then return false, "profiles are not loaded" end
    ZacUIDB.backups = type(ZacUIDB.backups) == "table" and ZacUIDB.backups or {}
    local list = ZacUIDB.backups
    local now = (time and time()) or 0
    local day = Day(now)
    local entry = { at = now, day = day, note = note, v = ns.ZUI and ns.ZUI.VERSION or nil,
        char = (P.CharKey and P.CharKey()) or (UnitName and UnitName("player")) or "?",
        profile = (P.Current and P.Current()) or nil, snap = P.Snapshot() }
    -- the day's automatic one is replaced, not doubled
    if not note then
        for i = #list, 1, -1 do
            if list[i].day == day and not list[i].note and list[i].char == entry.char then table.remove(list, i) end
        end
    end
    table.insert(list, 1, entry)
    B.Trim()
    return true
end

-- is today's automatic backup of this character already there
function B.HasToday()
    local P = ns.Profiles
    local me = (P and P.CharKey and P.CharKey()) or nil
    local day = Day((time and time()) or 0)
    for _, e in ipairs(B.List()) do
        if e.day == day and not e.note and e.char == me then return true end
    end
    return false
end

function B.Restore(i)
    local P = ns.Profiles
    local e = B.List()[i]
    if not (e and type(e.snap) == "table") then return false, "no such backup" end
    if not (P and P.Apply and P.Snapshot) then return false, "profiles are not loaded" end
    -- what is on screen now, kept first so the restore itself can be taken back
    local snap = e.snap
    B.Make("before restoring " .. tostring(e.day))
    local ok, err = P.Apply(snap)
    if not ok then return false, err end
    if P.WriteBack then pcall(P.WriteBack) end
    return true
end

function B.Delete(i)
    local list = B.List()
    if not list[i] then return false end
    table.remove(list, i)
    if #list == 0 then ZacUIDB.backups = nil end
    return true
end

-- a line for the list: "2026-12-06  Zac Warrior, profile Default  (before restoring ...)"
function B.Describe(e)
    if type(e) ~= "table" then return "?" end
    local who = tostring(e.char or "?"):match("^(.-) %- ") or tostring(e.char or "?")
    local s = tostring(e.day or "?") .. "   " .. who
    if e.profile then s = s .. ", profile " .. tostring(e.profile) end
    if e.note then s = s .. "   (" .. tostring(e.note) .. ")" end
    return s
end

-- the first login of a day: one backup, before anything changes
local w = CreateFrame("Frame")
w:RegisterEvent("PLAYER_LOGIN")
w:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if type(ZacUIDB) ~= "table" then return end
    -- (a brand-new install starts with it on; a setup that exists is never switched on for you)
    if ZacUIDB.backupCfg == nil and ns.freshInstall == true then ZacUIDB.backupCfg = { on = true } end
    if not B.On() then return end
    if not B.HasToday() then pcall(B.Make) end
end)
