-- LT_Core - ZacUI Loot: GDKP auctions, multi-auctions and roll-offs, run
-- by a loot master on Gargul or on ZacUI. This file: the settings, who is
-- who (names as they travel on the wire), who may run an auction, the
-- money format, and starting and stopping the part.
-- Part of ZacUI; load order is set by the TOC.
--
-- HOW IT FITS WITH GARGUL. A loot master running Gargul broadcasts
-- auctions and roll-offs on Gargul's addon channel; LT_Comm reads and
-- writes that channel, so a raider here sees the same auction, the same
-- top bid and the same roll buttons as a raider on Gargul, and a bid made
-- here counts there. Nothing of Gargul's code is used: only how its
-- messages look on the wire (claude/gargul-wire-facts-2026-12-11.md).
--
-- GARGUL MASTER LOOT (Gargul rolling on group loot for everyone who
-- opted in) is taken part in by LT_MasterLoot: opting in, passing,
-- greeding and waiting for an assignment exactly as a raider on Gargul.
--
-- WHILE GARGUL IS TURNED ON this part stands down: both would put up a
-- window for the same auction. The Loot page offers to switch Gargul off.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
if ns.PartOff and ns.PartOff("Zacui_Loot") then return end

local LT = {}
ns.Loot = LT

local floor, format, lower = math.floor, string.format, string.lower

-- Gargul is an OptionalDep: loaded before this file when it is on
LT.standDown = ns.AddonLoaded("Gargul")

-- ============================================================
-- SETTINGS - ZacUIDB.loot (account)
-- ============================================================
local DEFAULTS = {
    enabled = true,
    auction = {
        window = true,      -- the bid window when a single auction starts
        sound = true,       -- the raid warning sound when one starts
        outbidSound = true, -- a sound when someone outbids you
    },
    multi = {
        window = true,      -- the multi-auction list when a session starts
        outbidSound = true,
    },
    rolls = {
        window = true,      -- the roll buttons when a roll-off starts
        closeAfterRoll = false,
        sound = true,
    },
    flash = true,           -- flash the game's taskbar icon on a start
    gml = {
        autoGuild = false,  -- Gargul Master Loot: opt in without asking for a guild master looter
    },
    pos = {},               -- [window key] = { point, x, y }
    size = {},              -- [window key] = { width, height }: a list window pulled to another size
}
LT.DEFAULTS = DEFAULTS

local function Fill(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            Fill(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function LT.Cfg()
    if type(ZacUIDB) ~= "table" then return nil end
    if type(ZacUIDB.loot) ~= "table" then ZacUIDB.loot = {} end
    local c = ZacUIDB.loot
    Fill(c, DEFAULTS)
    return c
end

-- this character's running state that must outlive a /reload: the
-- multi-auction a raider was in (who ran it), so the list comes back
function LT.Char()
    if type(ZacUICharDB) ~= "table" then ZacUICharDB = {} end
    local c = ZacUICharDB.loot
    if type(c) ~= "table" then c = {} ZacUICharDB.loot = c end
    return c
end

function LT.Print(msg) ns.Print("|cff33ff99Loot|r " .. msg) end

-- ============================================================
-- NAMES. On the wire a player is "Name-Realm", the realm as the game
-- names it with its spaces and hyphens taken out. On WoW Forever there
-- are no realms in names. Comparisons ignore case, and ignore the realm
-- when only one side carries it.
-- ============================================================
local FOREVER = (ns.DetectFlavor and ns.DetectFlavor() == "forever") or false
LT.forever = FOREVER

local myRealm
function LT.Realm()
    if not myRealm then
        local r = GetRealmName and GetRealmName() or ""
        myRealm = (r:gsub("%-", ""):gsub("%s+", ""))
    end
    return myRealm
end

LT.me = UnitName("player") or "?"

-- "Name" or "Name-Realm" -> "Name-Realm" (Forever: the name as it is)
function LT.Fqn(name)
    if type(name) ~= "string" or name == "" then return nil end
    if FOREVER or name:find("-", 1, true) then return name end
    return name .. "-" .. LT.Realm()
end

function LT.MyFqn() return LT.Fqn(LT.me) end

local function Split(name)
    name = lower(name)
    local n, r = name:match("^([^%-]+)%-(.+)$")
    return n or name, r
end

function LT.SameName(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    local an, ar = Split(a)
    local bn, br = Split(b)
    if an ~= bn then return false end
    if ar and br then return ar == br end
    return true
end

function LT.IsMe(name) return LT.SameName(name, LT.MyFqn()) end

-- "Name-Realm" -> "Name" when the realm is ours (for showing)
function LT.Show(name)
    if type(name) ~= "string" then return "?" end
    local n, r = name:match("^([^%-]+)%-(.+)$")
    if not n then n = name end
    n = n:sub(1, 1):upper() .. n:sub(2)
    if r and lower(r) ~= lower(LT.Realm()) and not FOREVER then return n .. "-" .. r end
    return n
end

-- the group unit for a name, or nil when they are not with us
function LT.UnitOf(name)
    if type(name) ~= "string" then return nil end
    for _, unit in ipairs(ns.Roster.Units()) do
        local n, r = UnitName(unit)
        if n and LT.SameName(name, (r and r ~= "") and (n .. "-" .. r) or n) then return unit end
    end
    return nil
end

function LT.InGroup(name) return LT.UnitOf(name) ~= nil end

-- the class colour of a name, as "|cffRRGGBB" (white when unknown)
function LT.ClassHex(name)
    local unit = LT.UnitOf(name)
    if not unit then return "|cffffffff" end
    local _, class = UnitClass(unit)
    if not class then return "|cffffffff" end
    local r, g, b = ns.ClassColor(class)
    return format("|cff%02x%02x%02x", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

function LT.Colored(name) return LT.ClassHex(name) .. LT.Show(name) .. "|r" end

-- ============================================================
-- WHO MAY RUN AN AUCTION: the master looter, the leader, or a raid
-- assistant (the rule Gargul keeps for starting one). In a party, the
-- leader or the master looter.
-- ============================================================
local function MasterLooterName()
    local method, partyID, raidID
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        method, partyID, raidID = C_PartyInfo.GetLootMethod()
    elseif GetLootMethod then
        method, partyID, raidID = GetLootMethod()
    end
    if method ~= "master" and method ~= 2 then return nil end
    local unit
    if raidID then unit = "raid" .. raidID
    elseif partyID == 0 then unit = "player"
    elseif partyID then unit = "party" .. partyID end
    if not unit then return nil end
    local n, r = UnitName(unit)
    if not n then return nil end
    return (r and r ~= "") and (n .. "-" .. r) or n
end
LT.MasterLooterName = MasterLooterName

function LT.MayRun(name)
    if type(name) ~= "string" then return false end
    if not IsInGroup() then return LT.IsMe(name) end
    local ml = MasterLooterName()
    if ml and LT.SameName(ml, name) then return true end
    local unit = LT.UnitOf(name)
    if not unit then return false end
    if UnitIsGroupLeader(unit) then return true end
    if IsInRaid() and UnitIsGroupAssistant and UnitIsGroupAssistant(unit) then return true end
    return false
end

-- ============================================================
-- MONEY. Auctions are in gold, with up to `precision` decimals.
-- ============================================================
local function Commas(s)
    local int, frac = s:match("^(%d+)(.*)$")
    if not int then return s end
    int = int:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return int .. frac
end

function LT.Floor(n, precision)
    n = tonumber(n) or 0
    precision = tonumber(precision) or 0
    local m = 10 ^ precision
    return floor(n * m + 1e-7) / m
end

function LT.Gold(n, precision)
    n = tonumber(n) or 0
    precision = floor(tonumber(precision) or 0)
    local s
    if precision > 0 and n ~= floor(n) then
        s = format("%." .. precision .. "f", n):gsub("0+$", ""):gsub("%.$", "")
    else
        s = tostring(floor(n))
    end
    local neg = s:sub(1, 1) == "-"
    if neg then s = s:sub(2) end
    return (neg and "-" or "") .. Commas(s) .. "g"
end

-- ============================================================
-- ITEMS. Links travel as "item:..." with the empty fields at the end
-- taken off; LT.Hydrate turns one back into a link, waiting for the item
-- to load when the game has not seen it yet.
-- ============================================================
function LT.Dehydrate(link)
    if type(link) ~= "string" then return nil end
    local s = link:match("|H(item[:%d%-]+)") or link:match("^(item[:%d%-]+)$")
    if not s then return nil end
    return (s:gsub(":+$", ""))
end

local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local waiting = {}   -- [itemID] = { fn, ... }
local itemEvents = CreateFrame("Frame")
itemEvents:SetScript("OnEvent", function(_, _, itemID, ok)
    local list = waiting[itemID]
    if not list then return end
    waiting[itemID] = nil
    for _, fn in ipairs(list) do fn() end
    if not next(waiting) then itemEvents:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
end)

function LT.Hydrate(short, fn)
    if type(short) == "number" then short = "item:" .. short end
    if type(short) ~= "string" then return fn(nil) end
    local s = short:match("|H(item[:%d%-]+)") or short
    if not s:match("^item:") then return fn(nil) end
    local link = select(2, GetInfo(s))
    if link then return fn(link) end
    local id = tonumber(s:match("^item:(%d+)"))
    if not id then return fn(nil) end
    local tries = 0
    local function Try()
        tries = tries + 1
        local l = select(2, GetInfo(s))
        if l then return fn(l) end
        if tries >= 3 then return fn(nil) end
        waiting[id] = waiting[id] or {}
        table.insert(waiting[id], Try)
        itemEvents:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    end
    Try()
end

function LT.ItemID(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

function LT.Icon(link)
    local id = LT.ItemID(link)
    if not id then return 134400 end
    local icon = GetItemIcon and GetItemIcon(id)
    return icon or 134400
end

-- ============================================================
-- ATTENTION. A start plays the raid warning sound and flashes the game's
-- taskbar icon (each its own setting).
-- ============================================================
function LT.Alert(sound)
    local c = LT.Cfg()
    if sound and PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
    if c and c.flash and FlashClientIcon then FlashClientIcon() end
end

function LT.OutbidSound()
    if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.UI_BNET_TOAST or SOUNDKIT.TELL_MESSAGE or 3081, "Master") end
end

-- ============================================================
-- START AND STOP
-- ============================================================
local running = false
function LT.Running() return running end

function LT.Start()
    if running or LT.standDown then return end
    local c = LT.Cfg()
    if not (c and c.enabled) then return end
    running = true
    if LT.Comm then LT.Comm.Start() end
    if LT.Multi and LT.Multi.Rejoin then LT.Multi.Rejoin() end
    if LT.MasterLoot then LT.MasterLoot.Start() end
    if LT.SoftRes then LT.SoftRes.HookTooltips() end
end

function LT.Stop()
    if not running then return end
    running = false
    if LT.MasterLoot then LT.MasterLoot.Stop() end
    if LT.Comm then LT.Comm.Stop() end
    if LT.Auction then LT.Auction.End(true) end
    if LT.Multi then LT.Multi.Clear() end
    if LT.Rolls then LT.Rolls.End() end
end

function LT.DisableGargul()
    -- the reload FIRST, then the switch (WoW Forever honours a reload only
    -- when it is asked for at the start of the click; UIF_Dialogs)
    if ns.RequestReload then ns.RequestReload() else ReloadUI() end
    local f = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
    if f then pcall(f, "Gargul") end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    LT.me = UnitName("player") or LT.me
    LT.Start()
end)

-- /zui loot (or gdkp, bid): the window for whatever is running
ns.SlashCommands = ns.SlashCommands or {}
local function OpenRunning(rest)
    rest = type(rest) == "string" and rest:lower() or ""
    if LT.standDown then
        LT.Print("Gargul is turned on, so ZacUI's loot windows are standing down. Settings > Loot can switch Gargul off.")
        return
    end
    -- which Gargul this speaks, the newest one seen, and anything not read
    if (rest == "check" or rest == "gargul" or rest == "version") and LT.Comm then
        for _, line in ipairs(LT.Comm.Status()) do LT.Print(line) end
        return
    end
    -- Gargul Master Loot: the session you are opted in to and its rules
    if (rest == "gml" or rest == "masterloot" or rest == "master loot") and LT.MasterLoot then
        for _, line in ipairs(LT.MasterLoot.Status()) do LT.Print(line) end
        return
    end
    if (rest == "run" or rest == "lead" or rest == "ml") and LT.LeadWindow then return LT.LeadWindow.Open() end
    if (rest == "log" or rest == "won" or rest == "list" or rest == "pot") and LT.AwardsWindow then
        return LT.AwardsWindow.Open()
    end
    if LT.Auction and LT.Auction.cur and LT.AuctionWindow then return LT.AuctionWindow.Open() end
    if LT.Multi and LT.Multi.session and LT.MultiWindow then return LT.MultiWindow.Open() end
    if LT.Rolls and LT.Rolls.cur and LT.RollWindow then return LT.RollWindow.Open() end
    if LT.AwardsWindow then return LT.AwardsWindow.Open() end
    LT.Print("No auction or roll-off is running.")
end
ns.SlashCommands.loot = OpenRunning
ns.SlashCommands.gdkp = OpenRunning
ns.SlashCommands.bid = function()
    if LT.Multi and LT.Multi.session and LT.MultiWindow then return LT.MultiWindow.Open() end
    OpenRunning()
end
