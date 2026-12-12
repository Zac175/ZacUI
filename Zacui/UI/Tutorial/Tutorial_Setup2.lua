-- Tutorial_Setup2 - ZacUI's first-time setup: one window, three steps, in
-- the settings window's own look (UI.S: its shell, type, rows, round
-- switches and footer buttons; the gold accent; ZacUI's mark and name).
-- Part of ZacUI; load order is set by the TOC (after Tutorial_Hints and
-- Tutorial_Layouts, before Boot_Events). Tutorial_Setup.lua, the first
-- version, stays on disk, not loaded.
--
--   1. Look     the looks this game version can draw (Core_Look), each a
--               tile with its live miniature (Look.Preview); the pick is
--               staged. Left out when there is only one look to offer.
--   2. Parts    every ZacUI part installed here, in four groups, each with
--               a line on what it does and a switch; Select all / None.
--               The switches start where they are now (the AddOns list and
--               the module switches), so nothing new is on unless picked.
--   3. Motion   (2026-12-02) how ZacUI moves: Relaxed, Quick or Instant,
--               each tile playing a little window coming and going at its
--               own pace, so the pick is seen, not described.
--   4. Layout   (2026-12-02) where the frames sit: Keep mine and the
--               layouts of Tutorial_Layouts, each tile a small screen at
--               this screen's shape with every frame drawn where it would
--               land (the ones it moves lit, the rest faint).
--   5. Finish   what changes, the slash commands, and one "Apply and
--               reload" button (just "Finish" when nothing changes).
--
-- NOTHING IS WRITTEN until "Apply and reload": the look is staged in
-- Core_Look (Look.StageEverywhere), the parts in this window. The apply
-- asks for the reload FIRST, inside the click (WoW Forever turns down a
-- reload asked for after the click has saved things, build 70425;
-- UIF_Dialogs' ns.AskReload has the note), then writes: Look.Commit, the
-- AddOns list (ns.SetPartEnabled, the sidebar switches' own setter) and
-- the module switches. Closing the window any other way drops the picks.
--
-- WHO SEES IT. A fresh install, after "Reset ZacUI" (both through the
-- login popup queue, Tutorial_Core), /zui setup, the General page.
--
-- COMBAT. Opening in combat waits for the fight to end; a fight that
-- starts while it is open puts it away and brings it back afterwards, on
-- the same step with the same picks.
--
-- BOOKKEEPING (account-wide, outside every profile):
--   ZacUIDB.setup = { version = 3, done, step, applied, pending }   (applied:
--   the "you're set" line is owed at the next login; Tutorial_Core says it;
--   pending: opened by itself on a fresh install and not yet finished or
--   skipped, so it opens again at the next login)
--
--   ns.TutorialSetup.Open() / Close() / IsShown() / Busy() / Skip()
--   ns.TutorialSetup.Parts()          the part rows this install lists
--   ns.TutorialSetup.Want(id) / SetWant(id, on)   a part's staged switch
--   ns.TutorialSetup.PickLook(id) / PickedLook()  the staged look
--   ns.TutorialSetup.Changes()        { look, on = {labels}, off = {labels} }
--   ns.TutorialSetup.ReloadNeeded()   labels of what waits for the reload
--   ns.TutorialSetup.Apply()          the button's work
--   ns.TutorialSetup.PageIds() / Page() / Go(i) / Index() / Frame()   (tests)
--   ns.SetupCard(L)                   the General page's Setup card
--   ns.TutorialSetup.Uninstall()      "Reset ZacUI"

local ADDON_NAME, ns = ...

-- shared state from earlier ZacUI files
local FLAT = ns.FLAT
local GetColor = ns.GetColor
local Print = ns.Print
local UI = ns.UI

local S = UI.S

local Setup = {}
Setup.VERSION = 3
-- the first-run look popup (Config_Style) stands down: the look is step 1
Setup.OWNS_FIRST_RUN = true

-- THE NUMBERS (settings units; the window takes the settings window's
-- scale, so one unit is what it is in /zui)
local W, H = 1000, 660
local HEAD_H, FOOT_H, PAD = 104, 72, 45
local TITLE_Y, TITLE_PT, SUB_PT = -124, 26, 14
local BODY_Y = -196
local BODY_FOOT = 16                       -- room above the footer line
local DISC, STEP_GAP = 26, 120             -- the step tracker
local TILE_GAP, TILE_MAX, TILE_H = 16, 280, 286
local STAGE_H = 150
local ROW_H, COL_GAP, SECTION_H = 46, 20, 32
local FOOT_BTN_H, NEXT_W, BACK_W, SKIP_W = 36, 180, 120, 140
local SECTION_A, RULE_A = 0.41, 0.02
local TILE_BG_A, TILE_HOVER_A = 0.20, 0.30
local LIT_EDGE_A, HOVER_EDGE_A = 0.6, 0.15

local function T() return ns.Tutorial end
local function InCombat()
    return (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

local function DB()
    if type(ZacUIDB) ~= "table" then return {} end
    if type(ZacUIDB.setup) ~= "table" then ZacUIDB.setup = { version = Setup.VERSION } end
    return ZacUIDB.setup
end
Setup.DB = DB

-- ============================================================
-- THE PARTS
-- ============================================================
-- kind "addon": a part addon, on = it loads next time (the AddOns list,
-- the sidebar's switch); kind "module": a switch inside ZacUI itself
-- (ZacUIDB.modules). Both wait for the reload. needs: a part this one
-- cannot load without (switched on with it, and it goes off with that).
local GROUPS = {
    { key = "screen",  label = "On screen" },
    { key = "combat",  label = "Combat" },
    { key = "windows", label = "Bags, maps and windows" },
    { key = "loot",    label = "Loot" },
    { key = "helpers", label = "Helpers" },
}

local PARTS = {
    { id = "bars", addon = "Zacui_Bars", group = "screen", label = "Action bars",
      desc = "Ten bars plus pet, stance and bag bars, placed your way." },
    { id = "unitframes", addon = "Zacui_UnitFrames", group = "screen", label = "Unit frames",
      desc = "Player, target, party and raid frames with incoming heals." },
    { id = "nameplates", addon = "Zacui_Nameplates", group = "screen", label = "Nameplates",
      desc = "Health, casts, debuffs and threat colours over enemies." },
    { id = "hud", addon = "Zacui_HUD", group = "screen", label = "Class HUDs",
      desc = "A HUD for your class, and the drink ticker." },
    { id = "minimap", module = { "minimap" }, group = "screen", label = "Minimap",
      desc = "A square minimap with the zone, clock and coordinates." },
    { id = "chat", module = { "chat" }, group = "screen", label = "Chat",
      desc = "Dark chat panels and the bar under the chat." },
    { id = "tooltip", module = { "tooltip" }, group = "screen", label = "Tooltips",
      desc = "Every tooltip in ZacUI's look, with a movable anchor." },
    { id = "buffs", module = { "auras" }, group = "screen", label = "Buffs",
      desc = "Your buff, debuff and weapon-enchant buttons." },

    { id = "meter", addon = "Zacui_Meter", group = "combat", label = "Damage meter",
      desc = "Damage, healing and threat for you and your group." },
    { id = "sbt", addon = "Zacui_SBT", group = "combat", label = "Scrolling text",
      desc = "Damage, healing and alerts around your character." },
    { id = "raidmods", addon = "Zacui_RaidMods", group = "combat", label = "Raid mods", needs = "raidtools",
      desc = "Timers, warnings and marks for the raid bosses." },
    { id = "raidtools", addon = "Zacui_RaidTools", group = "combat", label = "Raid tools",
      desc = "/pull, /break, /range and the raid sync." },
    { id = "buffrem", addon = "Zacui_BuffReminders", group = "combat", label = "Buff reminders",
      desc = "A nudge when you or the group miss your class buff." },
    { id = "consumables", addon = "Zacui_Consumables", group = "combat", label = "Consumables",
      desc = "Flasks, food, potions and oils on one-click bars." },
    { id = "blessings", addon = "Zacui_Blessings", group = "combat", label = "Blessings",
      desc = "Who blesses which class, shared with your paladins." },
    { id = "loot", addon = "Zacui_Loot", group = "loot", label = "GDKP and loot master",
      desc = "Bid and roll windows that work with Gargul loot masters." },
    { id = "clicks", addon = "Zacui_Clicks", group = "combat", label = "Click casting",
      desc = "Spells and macros on mouse buttons over your frames." },
    { id = "auras", addon = "Zacui_Auras", group = "combat", label = "Aura engine",
      desc = "Runs custom auras and imports aura strings." },

    { id = "bags", addon = "Zacui_Bags", group = "windows", label = "Bags and auction house",
      desc = "One bag window with search, and auction house tabs." },
    { id = "maps", addon = "Zacui_Maps", group = "windows", label = "Maps",
      desc = "A movable map with flight points and dungeon entrances." },
    { id = "worldmap", addon = "Zacui_WorldMap", group = "windows", label = "Seamless world map",
      desc = "Every zone stitched into one map you can zoom across." },
    { id = "windows", addon = "Zacui_Windows", group = "windows", label = "Game windows",
      desc = "ZacUI's character sheet, spellbook, quest log, mail and more." },
    { id = "lootroll", module = { "lootroll" }, group = "loot", label = "Loot rolls",
      desc = "Group loot rolls as compact bars with live roll counts." },

    { id = "qol", addon = "Zacui_QoL", group = "helpers", label = "Quality of life",
      desc = "Sell junk, repair, skip gossip, faster looting and more." },
    { id = "tray", module = { "tray" }, group = "helpers", label = "Button tray",
      desc = "Every addon's minimap button in one bar with a flyout." },
}
Setup.PART_LIST, Setup.GROUPS = PARTS, GROUPS

-- on now (what the next load does), for one part
local function NowOn(p)
    if p.addon then
        local state, pending = ns.PartState(p.addon)
        return ((state == "on") ~= (pending and true or false)) and true or false
    end
    local mods = type(ZacUIDB) == "table" and ZacUIDB.modules or {}
    for _, k in ipairs(p.module) do
        if not mods[k] then return false end
    end
    return true
end

-- The rows this install lists: the part addon is in the AddOns folder and
-- this game version runs it (Core_Flavor); a module switch ZacUI has.
function Setup.Parts()
    local out = {}
    for _, p in ipairs(PARTS) do
        local show
        if p.addon then
            show = ns.PartState and ns.PartState(p.addon) ~= "missing"
                and not (ns.PartOff and ns.PartOff(p.addon))
        else
            show = true
            for _, k in ipairs(p.module) do
                if not (ns.MODULE_INFO and ns.MODULE_INFO[k]) then show = false end
            end
        end
        if show then out[#out + 1] = p end
    end
    return out
end

-- ============================================================
-- THE SESSION: what this opening has picked
-- ============================================================
local frame, root, pagesHost, stepper
local watch, OnWatch   -- the combat watch (made on first use, below)
local Sx            -- { parts = { rows }, byId, want, look, live, applied,
                    --   motion, motionLive, layout }
local steps, index

local function LookReady()
    local L = ns.Look
    return type(L) == "table" and type(L.Choices) == "function" and type(L.StageEverywhere) == "function"
        and type(L.Commit) == "function"
end

local function LookChoices()
    if not LookReady() then return {} end
    local ok, ch = pcall(ns.Look.Choices)
    return ok and type(ch) == "table" and ch or {}
end

local function LookName(id)
    for _, c in ipairs(LookChoices()) do if c.id == id then return c.name or id end end
    return id
end

local function LiveLook()
    local L = ns.Look
    return (L.LiveUniform and L.LiveUniform()) or (L.Active and L.Active()) or "zacui"
end

-- HOW ZACUI MOVES (ZacUIDB.motion = { enabled, speed }, the Motion page's)
local MOTIONS = {
    { id = "relaxed", name = "Relaxed", tag = "ZacUI's own", enabled = true, speed = 1,
      desc = "Windows and pieces fade and slide in at an easy pace." },
    { id = "quick", name = "Quick", tag = "Twice as fast", enabled = true, speed = 2,
      desc = "The same motion in half the time, for when you want it snappy." },
    { id = "instant", name = "Instant", tag = "No motion", enabled = false,
      desc = "Nothing animates: everything is there at once." },
}
Setup.MOTIONS = MOTIONS
local function MotionNow()
    local m = type(ZacUIDB) == "table" and ZacUIDB.motion or nil
    if m and m.enabled == false then return "instant" end
    local sp = m and tonumber(m.speed) or 1
    if math.abs(sp - 1) < 0.01 then return "relaxed" end
    if math.abs(sp - 2) < 0.01 then return "quick" end
    return "custom"
end
local function MotionSpec(id)
    for _, m in ipairs(MOTIONS) do if m.id == id then return m end end
    return nil
end

local function NewSession()
    Sx = { parts = {}, byId = {}, want = {}, applied = false }
    Sx.motionLive = MotionNow()
    Sx.motion = Sx.motionLive
    Sx.layout = "keep"
    for _, p in ipairs(Setup.Parts()) do
        local on = NowOn(p)
        local row = { spec = p, initial = on }
        Sx.parts[#Sx.parts + 1] = row
        Sx.byId[p.id] = row
        Sx.want[p.id] = on
    end
    if LookReady() then
        Sx.live = LiveLook()
        Sx.look = (ns.Look.Pending and ns.Look.Pending()) or Sx.live
        Sx.windowsLive = Setup.WindowStyleOf and Setup.WindowStyleOf(false) or nil
    end
end

function Setup.Want(id)
    return Sx and Sx.want[id]
end

local Refresh   -- repaints the page on screen (set by the builders)

function Setup.SetWant(id, on)
    if not (Sx and Sx.byId[id]) then return false end
    on = on and true or false
    Sx.want[id] = on
    -- what a part needs comes on with it; what needs a part goes off with it
    local p = Sx.byId[id].spec
    if on and p.needs and Sx.byId[p.needs] then Sx.want[p.needs] = true end
    if not on then
        for _, row in ipairs(Sx.parts) do
            if row.spec.needs == id then Sx.want[row.spec.id] = false end
        end
    end
    if Refresh then Refresh() end
    return true
end

-- the look: staged in Core_Look; the live look's tile drops the stage
function Setup.PickLook(id)
    if not (Sx and LookReady()) then return false end
    local L = ns.Look
    if id == Sx.live then
        if L.Discard then L.Discard() end
    elseif not L.StageEverywhere(id) then
        return false
    end
    Sx.look = id
    -- (a look dresses the windows with it; the window step can change that again)
    Sx.windows = nil
    if Refresh then Refresh() end
    return true
end
function Setup.PickedLook() return Sx and Sx.look end

-- THE WINDOW STYLE, ITS OWN CHOICE (2026-12-05, Zac: "what happened to the
-- window style picker in the setup? did you delete it or never build it?
-- again look at ellesmereui ... there is a window style picker as well").
-- It was never built: the look step dressed the frames, the bars and the
-- game's windows together. The windows are now their own step: ZacUI's flat
-- dark windows, or the game's own, whatever the frames and bars wear. It is
-- the Style page's per-part look for "Game windows" and "Blizzard windows"
-- (Look.StagePart), staged here and written at the reload with the rest.
local WINDOW_PARTS = { "windows", "blizzard" }
-- what the game's windows wear: staged (pending = true) or this session
function Setup.WindowStyleOf(pending)
    local L = ns.Look
    if not (LookReady() and L.LiveFor and L.EffectiveFor) then return nil end
    local id = pending and L.EffectiveFor("windows") or L.LiveFor("windows")
    -- (a client where a game look still gives ZacUI's windows: say so)
    local global = pending and ((L.Pending and L.Pending()) or (L.Active and L.Active())) or (L.Active and L.Active())
    local own = pending and (L.PendingFor and L.PendingFor("windows")) or (L.ActiveParts and L.ActiveParts().windows)
    if not own and L.OwnWindows and L.OwnWindows(global) then return "zacui" end
    return id
end
-- the styles to choose between: ZacUI's windows and the game's own. (On WoW
-- Forever a game look by itself still gives ZacUI's windows - Look.OwnWindows
-- - so "the game's windows" is offered there too, as the windows' own
-- setting: the step is on every client, not only where a look brings them.)
local function GameWindowLook()
    local L = ns.Look
    local now = Setup.WindowStyleOf(true)
    local first
    for _, c in ipairs(LookChoices()) do
        if c.id ~= "zacui" then
            if c.id == now then return c end
            first = first or c
        end
    end
    -- (the game look the frames wear, when there are several)
    local global = (L.Pending and L.Pending()) or (L.Active and L.Active())
    for _, c in ipairs(LookChoices()) do if c.id ~= "zacui" and c.id == global then return c end end
    return first
end
function Setup.WindowChoices()
    local out = {}
    local L = ns.Look
    if not (LookReady() and L.StagePart and L.SetPart) then return out end
    for _, c in ipairs(LookChoices()) do
        if c.id == "zacui" then
            out[#out + 1] = { id = c.id, name = "ZacUI windows", tag = "Flat and dark",
                short = "Flat dark windows, buttons, tabs and scroll bars.",
                desc = "The character window, bags, spellbook, quest log and the rest in ZacUI's flat dark style, with its buttons, tabs and scroll bars." }
        end
    end
    local g = GameWindowLook()
    if g then
        out[#out + 1] = { id = g.id, name = "The game's windows", tag = "Blizzard's own",
            short = "Blizzard's own windows and buttons, untouched.",
            desc = "The game's own art, untouched: its windows, its buttons and its close button as Blizzard drew them." }
    end
    return out
end
function Setup.PickWindows(id)
    local L = ns.Look
    if not (Sx and LookReady() and L.StagePart and L.SetPart) then return false end
    local global = (L.Pending and L.Pending()) or (L.Active and L.Active())
    local okAll = true
    for _, part in ipairs(WINDOW_PARTS) do
        local done
        if id ~= "zacui" and id == global and L.OwnWindows and L.OwnWindows(global) then
            -- (this client gives ZacUI's windows to a part that only follows
            -- a game look: the game's windows have to be said outright)
            done = L.SetPart(part, id)
        else
            done = L.StagePart(part, id)
        end
        if not done then okAll = false end
    end
    if not okAll then return false end
    Sx.windows = id
    if Refresh then Refresh() end
    return true
end
function Setup.PickedWindows() return Sx and (Sx.windows or Setup.WindowStyleOf(true)) end

function Setup.PickMotion(id)
    if not (Sx and MotionSpec(id)) then return false end
    Sx.motion = id
    if Refresh then Refresh() end
    return true
end
function Setup.PickedMotion() return Sx and Sx.motion end

function Setup.PickLayout(id)
    local LP = ns.LayoutPresets
    if not (Sx and LP and LP.Preset(id)) then return false end
    Sx.layout = id
    if Refresh then Refresh() end
    return true
end
function Setup.PickedLayout() return Sx and Sx.layout end

function Setup.Changes()
    local out = { on = {}, off = {} }
    if not Sx then return out end
    if LookReady() and Sx.look and Sx.look ~= Sx.live then out.look = Sx.look end
    if LookReady() and Sx.windowsLive then
        local w = Setup.WindowStyleOf(true)
        if w and w ~= Sx.windowsLive then out.windows = w end
    end
    if Sx.motion and Sx.motion ~= Sx.motionLive and MotionSpec(Sx.motion) then out.motion = Sx.motion end
    if Sx.layout and Sx.layout ~= "keep" then out.layout = Sx.layout end
    for _, row in ipairs(Sx.parts) do
        local want = Sx.want[row.spec.id]
        if want ~= row.initial then
            local list = want and out.on or out.off
            list[#list + 1] = row.spec.label
        end
    end
    return out
end

local function AnyChange(ch)
    return ch.look ~= nil or ch.windows ~= nil or ch.motion ~= nil or ch.layout ~= nil or #ch.on > 0 or #ch.off > 0
end

function Setup.ReloadNeeded()
    local ch = Setup.Changes()
    local out = {}
    if ch.look then out[#out + 1] = "The look" end
    if ch.windows then out[#out + 1] = "The window style" end
    if ch.motion then out[#out + 1] = "Motion" end
    if ch.layout then out[#out + 1] = "The layout" end
    for _, l in ipairs(ch.on) do out[#out + 1] = l .. " (on)" end
    for _, l in ipairs(ch.off) do out[#out + 1] = l .. " (off)" end
    return out
end

local function MarkDone()
    DB().done = true
    DB().pending = nil
    if T() then T().DB().setupDone = true end
end

-- THE APPLY. The reload is asked for first, inside the click; then the
-- writes, still inside it, so the reload saves them.
function Setup.Apply()
    if not Sx then return false end
    if InCombat() then Print("The setup applies after combat.") return false end
    local ch = Setup.Changes()
    MarkDone()
    if not AnyChange(ch) then
        Sx.applied = true
        Setup.Close()
        Print("Setup done - nothing to change. /zui setup brings it back any time.")
        return false
    end
    Sx.applied = true
    if ns.RequestReload then ns.RequestReload()
    elseif type(ReloadUI) == "function" then ReloadUI()
    elseif C_UI and C_UI.Reload then C_UI.Reload() end
    if (ch.look or ch.windows) and LookReady() then pcall(ns.Look.Commit) end
    -- how it moves
    if ch.motion then
        local m = MotionSpec(ch.motion)
        ZacUIDB.motion = ZacUIDB.motion or {}
        if m.enabled then ZacUIDB.motion.enabled = nil else ZacUIDB.motion.enabled = false end
        if m.enabled and m.speed ~= 1 then ZacUIDB.motion.speed = m.speed else ZacUIDB.motion.speed = nil end
        if next(ZacUIDB.motion) == nil then ZacUIDB.motion = nil end
    end
    -- where the frames sit (each through its own saved spot)
    if ch.layout and ns.LayoutPresets then
        Setup.HudForLayout()
        pcall(ns.LayoutPresets.Apply, ch.layout)
        ns.LayoutPresets.hudOff, ns.LayoutPresets.hudReserve = nil, nil
    end
    for _, row in ipairs(Sx.parts) do
        local p, want = row.spec, Sx.want[row.spec.id]
        if want ~= row.initial then
            if p.addon then
                if ns.SetPartEnabled then pcall(ns.SetPartEnabled, p.addon, want) end
            else
                ZacUIDB.modules = ZacUIDB.modules or {}
                for _, k in ipairs(p.module) do
                    ZacUIDB.modules[k] = want
                    if not want and ns.CVar and ns.CVar.RestoreOwner then pcall(ns.CVar.RestoreOwner, k) end
                end
            end
        end
    end
    -- the one line after the reload (Tutorial_Core's login check says it)
    DB().applied = true
    if ns.Profiles and ns.Profiles.WriteBack then pcall(ns.Profiles.WriteBack) end
    return true
end
-- (the name the first versions had)
Setup.ReloadNow = function() return Setup.Apply() end

-- ============================================================
-- DRAWING HELPERS (the settings window's idioms)
-- ============================================================
local function Tex(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t._zui_own = true
    t:SetTexture(FLAT)
    return t
end

-- four pixel-exact strips round a frame (ns.Pixel), tinted by the caller
local function Edge(f)
    if ns.Pixel and ns.Pixel.Border then
        local list = ns.Pixel.Border(f, 1, 1, 1, S.BORDER_A, "OVERLAY", 6)
        if list then return list end
    end
    UI.Border(f, "ui", "border")
    return f._zBorder or {}
end
local function TintEdge(list, r, g, b, a)
    for _, t in ipairs(list) do
        if t.SetColorTexture then t:SetColorTexture(r, g, b, a) else t:SetVertexColor(r, g, b, a) end
    end
end

-- an accent wash fading to the right (the sidebar's selected row)
local function Grad(tex, c, a0)
    if CreateColor and tex.SetGradient then
        tex:SetVertexColor(1, 1, 1, 1)
        tex:SetGradient("HORIZONTAL", CreateColor(c.r, c.g, c.b, a0), CreateColor(c.r, c.g, c.b, 0))
    elseif tex.SetGradientAlpha then
        tex:SetVertexColor(1, 1, 1, 1)
        tex:SetGradientAlpha("HORIZONTAL", c.r, c.g, c.b, a0, c.r, c.g, c.b, 0)
    else
        tex:SetVertexColor(c.r, c.g, c.b, a0 / 2)
    end
end

-- text at an exact size, white at alpha `a` (or a painter of its own);
-- outlined as ZacUI's font option says
local function Text(parent, size, text, a, opts)
    opts = opts or {}
    opts.text = text
    local fs = UI.SFont(parent, size, opts)
    if type(a) == "function" then
        fs._zPaint = a
    else
        fs._zPaint = function(self) self:SetTextColor(1, 1, 1, a or 1) end
    end
    fs:_zPaint()
    return fs
end
local function AccentText(self, alpha)
    local c = GetColor("ui", "accent")
    self:SetTextColor(c.r, c.g, c.b, alpha or 1)
end

-- a round disc of n units (UI.DiscArt, our own art)
local function Disc(parent, n, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t._zui_own = true
    UI.DiscArt(t, n)
    t:SetSize(n, n)
    return t
end

-- a section title and its hairline, as the settings pages draw them
local function Section(parent, label, x, y, width)
    local t = Text(parent, S.F_SECTION, label, SECTION_A)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 1, y - 10)
    local r = Tex(parent, "ARTWORK")
    if ns.Pixel and ns.Pixel.Edge then ns.Pixel.Edge(r, "TOP", parent) else r:SetHeight(1) end
    r:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - (SECTION_H - 5))
    r:SetWidth(width)
    r:SetVertexColor(1, 1, 1, RULE_A)
    return t, r
end

local function Clear(f)
    for _, c in ipairs({ f:GetChildren() }) do
        c:Hide()
        c:ClearAllPoints()
        c:SetParent(nil)
    end
    for _, r in ipairs({ f:GetRegions() }) do
        r:Hide()
        r:ClearAllPoints()
    end
end

local function PageTitle(host, title, sub)
    local t = Text(host, TITLE_PT, title, 1)
    t:SetPoint("TOPLEFT", host, "TOPLEFT", PAD, TITLE_Y)
    local s = Text(host, SUB_PT, sub, S.DIM_A, { width = W - 2 * PAD - 240 })
    s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 1, -10)
    host.titleText, host.subText = t, s
end

-- ============================================================
-- 1. THE LOOK
-- ============================================================
-- THE LOOK STEP, DRAWN AGAIN (2026-12-05, Zac: "the window skinning picker
-- etc." needs to be done better; "be creative and do zui"). It was three
-- small tiles, each with a thumbnail of a player frame and four buttons - and
-- not a hint of what a look does to the game's WINDOWS, the biggest thing it
-- changes. Now it is the layout step's shape: the looks as a list on the
-- left, and on the right one big sample of the look pointed at (or picked):
-- its frames and bars beside a game window dressed by ZacUI's own skinners
-- in that look (Look.WindowPreview). Point to compare, click to pick.
local PickTile
local LOOK_LIST_W, LOOK_ROW_H, LOOK_ROW_GAP = 300, 72, 8
local function PageLook(host)
    PageTitle(host, "Pick your look",
        "How the game's frames, bars and windows are drawn. Point at a look to see it. Every ZacUI feature works in every look.")
    local choices = LookChoices()
    local listW = LOOK_LIST_W
    local px = PAD + listW + 24
    local pw = W - PAD - px
    local ph = (H - FOOT_H - BODY_FOOT) + BODY_Y - 44
    local stage = CreateFrame("Frame", nil, host)
    stage:SetSize(pw, ph)
    stage:SetPoint("TOPLEFT", host, "TOPLEFT", px, BODY_Y)
    local sbg = Tex(stage, "BACKGROUND", -8)
    sbg:SetAllPoints()
    sbg:SetVertexColor(0, 0, 0, 0.45)
    TintEdge(Edge(stage), 1, 1, 1, 0.08)
    local cap = Text(host, 12, "", S.DIM_A, { width = pw })
    cap:SetJustifyH("LEFT")
    cap:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -10)
    if cap.SetMaxLines then cap:SetMaxLines(2) end
    host.lookStage, host.lookCaption, host.lookViews = stage, cap, {}
    -- the two samples of one look, built the first time it is shown
    local colW = math.floor((pw - 3 * 20) / 2)
    local function View(id)
        local v = host.lookViews[id]
        if v then return v end
        v = CreateFrame("Frame", nil, stage)
        v:SetAllPoints(stage)
        local l1 = Text(v, 11, "Frames and bars", SECTION_A)
        l1:SetPoint("TOPLEFT", v, "TOPLEFT", 20, -14)
        local l2 = Text(v, 11, "A game window", SECTION_A)
        l2:SetPoint("TOPLEFT", v, "TOPLEFT", 20 + colW + 20, -14)
        local sw = colW
        local sh = math.min(ph - 60, math.floor(sw * 104 / 168 + 0.5))
        local ok1, mini = pcall(ns.Look.Preview, v, id, sw, sh)
        if ok1 and mini then
            mini:SetPoint("TOPLEFT", v, "TOPLEFT", 20, -40 - math.max(0, math.floor((ph - 60 - sh) / 2)))
            if mini.EnableMouse then mini:EnableMouse(false) end
            v.frames = mini
        end
        local wh = math.min(ph - 60, 250)
        local ok2, win = false, nil
        if ns.Look.WindowPreview then ok2, win = pcall(ns.Look.WindowPreview, v, id, colW, wh) end
        if ok2 and win then
            win:SetPoint("TOPLEFT", v, "TOPLEFT", 20 + colW + 20, -40 - math.max(0, math.floor((ph - 60 - wh) / 2)))
            v.window = win
        end
        v.labels = { l1, l2 }
        host.lookViews[id] = v
        return v
    end
    local byId = {}
    for _, c in ipairs(choices) do byId[c.id] = c end
    local function Show(id)
        if not byId[id] then id = choices[1] and choices[1].id end
        if not id then return end
        for vid, v in pairs(host.lookViews) do v:SetShown(vid == id) end
        local v = View(id)
        v:Show()
        if v.frames and v.frames._zPaint then pcall(v.frames._zPaint, v.frames) end
        if v.window and v.window._zPaint then pcall(v.window._zPaint, v.window) end
        local c = byId[id]
        cap:SetText((c.name or id) .. ": " .. (c.desc or "") .. " A new look applies at the reload on the last step; "
            .. "looks can be mixed part by part later on Appearance > Style.")
        host.lookShown = id
    end
    host.lookTiles = {}
    for i, c in ipairs(choices) do
        local tile = PickTile(host, { w = listW, h = LOOK_ROW_H, stageH = 0, noStage = true, noTip = true,
            -- (a narrow row: the short line here, the whole text under the picture)
            name = c.name or c.id, tag = c.tag or "", desc = c.short or c.desc or "", lines = 2,
            picked = function() return Sx and Sx.look == c.id end,
            inUse = function() return Sx ~= nil and Sx.live == c.id end,
            pick = function() Setup.PickLook(c.id) Show(c.id) end,
            onHover = function(on) Show(on and c.id or (Sx and Sx.look) or c.id) end })
        tile:SetPoint("TOPLEFT", host, "TOPLEFT", PAD, BODY_Y - (i - 1) * (LOOK_ROW_H + LOOK_ROW_GAP))
        host.lookTiles[c.id] = tile
    end
    Show((Sx and Sx.look) or (choices[1] and choices[1].id))
    function host:Refresh()
        for _, t in pairs(self.lookTiles) do t:_zPaint() end
        Show((Sx and Sx.look) or self.lookShown)
    end
end

-- THE WINDOW STYLE STEP: the same shape as the look step - the styles as a
-- list, and beside them one big game window dressed in the style pointed at
-- (Look.WindowPreview: the game's own parts under ZacUI's own skinners), with
-- a second, smaller one beside it so a tab strip and a list can be seen too.
local function PageWindows(host)
    PageTitle(host, "Pick your window style",
        "The game's own windows: character, bags, spellbook, quest log. Separate from the look of your frames and bars.")
    local choices = Setup.WindowChoices()
    local listW = LOOK_LIST_W
    local px = PAD + listW + 24
    local pw = W - PAD - px
    local ph = (H - FOOT_H - BODY_FOOT) + BODY_Y - 44
    local stage = CreateFrame("Frame", nil, host)
    stage:SetSize(pw, ph)
    stage:SetPoint("TOPLEFT", host, "TOPLEFT", px, BODY_Y)
    local sbg = Tex(stage, "BACKGROUND", -8)
    sbg:SetAllPoints()
    sbg:SetVertexColor(0, 0, 0, 0.45)
    TintEdge(Edge(stage), 1, 1, 1, 0.08)
    local cap = Text(host, 12, "", S.DIM_A, { width = pw })
    cap:SetJustifyH("LEFT")
    cap:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -10)
    if cap.SetMaxLines then cap:SetMaxLines(2) end
    host.winStage, host.winCaption, host.winViews = stage, cap, {}
    local byId = {}
    for _, c in ipairs(choices) do byId[c.id] = c end
    local function View(id)
        local v = host.winViews[id]
        if v then return v end
        v = CreateFrame("Frame", nil, stage)
        v:SetAllPoints(stage)
        local ww = math.min(math.floor(pw * 0.62), 340)
        local wh = math.min(ph - 40, 270)
        local ok1, win = false, nil
        if ns.Look.WindowPreview then ok1, win = pcall(ns.Look.WindowPreview, v, id, ww, wh) end
        if ok1 and win then
            win:SetPoint("CENTER", v, "CENTER", 0, 0)
            v.window = win
        end
        host.winViews[id] = v
        return v
    end
    local function Show(id)
        if not byId[id] then id = choices[1] and choices[1].id end
        if not id then return end
        for vid, v in pairs(host.winViews) do v:SetShown(vid == id) end
        local v = View(id)
        v:Show()
        if v.window and v.window._zPaint then pcall(v.window._zPaint, v.window) end
        local c = byId[id]
        cap:SetText(c.name .. ": " .. c.desc .. " Applies at the reload on the last step; Appearance > Style changes it later.")
        host.winShown = id
    end
    host.winTiles = {}
    for i, c in ipairs(choices) do
        local tile = PickTile(host, { w = listW, h = LOOK_ROW_H, stageH = 0, noStage = true, noTip = true,
            name = c.name, tag = c.tag or "", desc = c.short or c.desc or "", lines = 2,
            picked = function() return Setup.PickedWindows() == c.id end,
            inUse = function() return Sx ~= nil and Sx.windowsLive == c.id end,
            pick = function() Setup.PickWindows(c.id) Show(c.id) end,
            onHover = function(on) Show(on and c.id or Setup.PickedWindows() or c.id) end })
        tile:SetPoint("TOPLEFT", host, "TOPLEFT", PAD, BODY_Y - (i - 1) * (LOOK_ROW_H + LOOK_ROW_GAP))
        host.winTiles[c.id] = tile
    end
    Show(Setup.PickedWindows() or (choices[1] and choices[1].id))
    function host:Refresh()
        for _, t in pairs(self.winTiles) do t:_zPaint() end
        Show(Setup.PickedWindows() or self.winShown)
    end
end

-- ============================================================
-- 2. THE PARTS
-- ============================================================
local function PartRow(parent, row, w, stripe)
    local p = row.spec
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(w, ROW_H)
    local bg = Tex(r, "BACKGROUND", -7)
    bg:SetAllPoints()
    bg:SetVertexColor(0, 0, 0, stripe and S.ROW_EVEN or S.ROW_ODD)
    local hl = Tex(r, "BACKGROUND", -6)
    hl:SetAllPoints()
    hl:SetVertexColor(1, 1, 1, S.NAV_HL)
    hl:Hide()
    local name = Text(r, S.F_LABEL, p.label, 1)
    name:SetPoint("TOPLEFT", r, "TOPLEFT", 14, -8)
    local desc = Text(r, S.F_HINT, p.desc, S.DIM_A, { width = w - 14 - S.TOGGLE_W - 26 })
    desc:SetPoint("TOPLEFT", r, "TOPLEFT", 14, -26)
    desc:SetWordWrap(false)
    UI.TruncTip(desc, r)
    local tg = UI.SettingsBuild(UI.Toggle, r, "", Sx.want[p.id], function(on)
        Setup.SetWant(p.id, on)
    end)
    tg:SetWidth(S.TOGGLE_W)
    tg:ClearAllPoints()
    tg:SetPoint("RIGHT", r, "RIGHT", -14, 0)
    r.toggle, r.name, r.desc = tg, name, desc
    r._zPaint = function(self)
        local on = Sx.want[p.id]
        if self.toggle:GetChecked() ~= on then self.toggle:SetChecked(on) end
        name:SetTextColor(1, 1, 1, on and 1 or S.NAV_EN)
        desc:_zPaint()
    end
    r:SetScript("OnEnter", function(self) hl:Show() end)
    r:SetScript("OnLeave", function(self) hl:Hide() end)
    r:SetScript("OnClick", function(self) self.toggle:Click() end)
    local tip = p.desc
    if p.needs and Sx.byId[p.needs] then tip = tip .. " Needs " .. Sx.byId[p.needs].spec.label .. " (switched on with it)." end
    UI.Tooltip(r, p.label, tip)
    r:_zPaint()
    return r
end

local function PageParts(host)
    PageTitle(host, "Pick your parts",
        "Each part is its own addon or switch. Off means it does not load; its settings are kept.")
    local function All(on)
        for _, row in ipairs(Sx.parts) do Sx.want[row.spec.id] = on end
        if Refresh then Refresh() end
    end
    local none = UI.SettingsBuild(UI.Button, host, "None", { width = 70, height = 28,
        tooltip = "Switches every part off. Nothing changes until Apply and reload.",
        onClick = function() All(false) end })
    none:SetPoint("TOPRIGHT", host, "TOPRIGHT", -PAD, TITLE_Y - 2)
    local all = UI.SettingsBuild(UI.Button, host, "Select all", { width = 96, height = 28,
        tooltip = "Switches every part on. Nothing changes until Apply and reload.",
        onClick = function() All(true) end })
    all:SetPoint("RIGHT", none, "LEFT", -8, 0)
    host.allButton, host.noneButton = all, none

    local scroll, child = UI.ScrollArea(host, { style = "settings" })
    local bottom = FOOT_H + BODY_FOOT
    scroll:SetPoint("TOPLEFT", host, "TOPLEFT", 0, BODY_Y)
    scroll:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -(PAD - 20), bottom)
    scroll.bar:SetPoint("TOPRIGHT", host, "TOPRIGHT", -10, BODY_Y)
    scroll.bar:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -10, bottom)
    child:SetWidth(W - PAD + 20)
    local inner = W - 2 * PAD
    local colW = math.floor((inner - COL_GAP) / 2)
    local y = 0
    host.partRows = {}
    if #Sx.parts == 0 then
        local d = Text(child, SUB_PT, "No ZacUI parts are installed. Parts are the addons named Zacui_"
            .. "something in your AddOns list.", S.DIM_A, { width = inner })
        d:SetPoint("TOPLEFT", child, "TOPLEFT", PAD, -8)
        y = -40
    end
    for _, g in ipairs(GROUPS) do
        local rows = {}
        for _, row in ipairs(Sx.parts) do if row.spec.group == g.key then rows[#rows + 1] = row end end
        if #rows > 0 then
            Section(child, g.label, PAD, y, inner)
            y = y - SECTION_H
            for i, row in ipairs(rows) do
                local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
                local r = PartRow(child, row, colW, line % 2 == 1)
                r:SetPoint("TOPLEFT", child, "TOPLEFT", PAD + col * (colW + COL_GAP), y - line * ROW_H)
                host.partRows[row.spec.id] = r
            end
            y = y - math.ceil(#rows / 2) * ROW_H - 14
        end
    end
    local h = -y + 4
    child:SetHeight(h)
    if scroll.Recalculate then scroll:Recalculate(h) end
    host.scroll = scroll
    function host:Refresh()
        for _, r in pairs(self.partRows) do r:_zPaint() end
    end
end

-- ============================================================
-- A PICK TILE (the motion and layout steps): a stage the caller draws
-- on, a radio, the name, a tag, a line or two, IN USE on the one in
-- place now. opts: { w, h, stageH, name, tag, desc, picked(), inUse(),
-- pick(), draw(stage, w, h) }
-- ============================================================
PickTile = function(parent, opts)
    local w, h = opts.w, opts.h
    local tile = CreateFrame("Button", nil, parent)
    tile:SetSize(w, h)
    local bg = Tex(tile, "BACKGROUND", -7)
    bg:SetAllPoints()
    local wash = Tex(tile, "BACKGROUND", -6)
    wash:SetAllPoints()
    local bar = Tex(tile, "OVERLAY", 7)
    bar:SetWidth(3)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    local edge = Edge(tile)
    local stage = CreateFrame("Frame", nil, tile)
    stage:SetPoint("TOPLEFT", tile, "TOPLEFT", 10, -10)
    stage:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -10, -10)
    stage:SetHeight(opts.stageH)
    if opts.noStage then
        -- (a row of a list: its picture is drawn somewhere else)
        stage:SetHeight(1)
        stage:ClearAllPoints()
        stage:SetPoint("TOPLEFT", tile, "TOPLEFT", 12, 0)
        stage:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -12, 0)
    else
        local sbg = Tex(stage, "BACKGROUND", -8)
        sbg:SetAllPoints()
        sbg:SetVertexColor(0, 0, 0, 0.45)
        TintEdge(Edge(stage), 1, 1, 1, 0.08)
    end
    if opts.draw then pcall(opts.draw, stage, w - 20, opts.stageH) end
    local ring = Disc(tile, 16, "ARTWORK", 1)
    ring:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 2, -12)
    local hole = Disc(tile, 12, "ARTWORK", 2)
    hole:SetPoint("CENTER", ring, "CENTER")
    local dot = Disc(tile, 6, "ARTWORK", 3)
    dot:SetPoint("CENTER", ring, "CENTER")
    local name = Text(tile, 15, opts.name, 1)
    name:SetPoint("LEFT", ring, "RIGHT", 9, 0)
    local tag = Text(tile, 11, (opts.tag or ""):upper(), function(self) AccentText(self, 0.8) end)
    tag:SetPoint("LEFT", name, "RIGHT", 8, -1)
    local desc = Text(tile, 12, opts.desc or "", S.DIM_A, { width = w - 24 })
    desc:SetPoint("TOPLEFT", ring, "BOTTOMLEFT", -2, -8)
    if desc.SetMaxLines then desc:SetMaxLines(opts.lines or 2) end
    local inUse = Text(tile, 11, "IN USE", function(self)
        local c = GetColor("text", "green")
        self:SetTextColor(c.r, c.g, c.b, 1)
    end)
    inUse:SetPoint("TOPRIGHT", stage, "BOTTOMRIGHT", 0, -14)
    tile.name, tile.desc, tile.inUse, tile.stage, tile.tag = name, desc, inUse, stage, tag
    -- THE HEAD ROW NEVER RUNS INTO ITSELF (2026-12-05, Zac, a picture of the
    -- window step: "FLAT AND DAR" under "IN USE" - "and still text overlap
    -- here"). The name, the tag and IN USE share one line and the tag was
    -- simply hung after the name, however much room was left. Now the row is
    -- measured each time it is painted: IN USE has its room first, the name
    -- the rest (cut with dots only if it alone is too long), and the tag is
    -- shown whole or not at all - the line under it says the same in words.
    if name.SetWordWrap then name:SetWordWrap(false) end
    if tag.SetWordWrap then tag:SetWordWrap(false) end
    local HEAD_GAP = 8
    local function FitHead()
        -- (from the name's left edge to the stage's right edge)
        local avail = w - 2 * (opts.noStage and 12 or 10) - 2 - 16 - 9
        local used = inUse:IsShown() and ((inUse:GetStringWidth() or 0) + HEAD_GAP + 2) or 0
        local room = math.max(20, avail - used)
        name:SetWidth(0)
        local nw = name:GetStringWidth() or 0
        if nw > room then name:SetWidth(room) nw = room end
        local tw = tag:GetStringWidth() or 0
        local has = (opts.tag or "") ~= ""
        tag:SetShown(has and nw + HEAD_GAP + tw <= room)
    end
    tile.FitHead = FitHead
    tile._zPaint = function(self)
        local a = GetColor("ui", "accent")
        local sel = opts.picked()
        local hot = self._zHot
        bg:SetVertexColor(0, 0, 0, hot and TILE_HOVER_A or TILE_BG_A)
        wash:SetShown(sel and true or false)
        if sel then Grad(wash, a, S.NAV_GLOW) end
        bar:SetShown(sel and true or false)
        bar:SetVertexColor(a.r, a.g, a.b, 1)
        if sel then TintEdge(edge, a.r, a.g, a.b, LIT_EDGE_A)
        elseif hot then TintEdge(edge, 1, 1, 1, HOVER_EDGE_A)
        else TintEdge(edge, 1, 1, 1, S.BORDER_A) end
        if sel then
            ring:SetVertexColor(a.r, a.g, a.b, 1)
            hole:SetVertexColor(a.r, a.g, a.b, 1)
        else
            ring:SetVertexColor(1, 1, 1, hot and 0.45 or 0.24)
            local b = S.BG
            hole:SetVertexColor(b.r, b.g, b.b, 1)
        end
        dot:SetShown(sel and true or false)
        dot:SetVertexColor(1, 1, 1, 1)
        inUse:SetShown(opts.inUse() and true or false)
        name:_zPaint() tag:_zPaint() desc:_zPaint() inUse:_zPaint()
        FitHead()
        if self.stage._zPaint then pcall(self.stage._zPaint, self.stage, sel) end
    end
    tile:SetScript("OnEnter", function(self) self._zHot = true self:_zPaint() if opts.onHover then opts.onHover(true) end end)
    tile:SetScript("OnLeave", function(self) self._zHot = nil self:_zPaint() if opts.onHover then opts.onHover(false) end end)
    tile:SetScript("OnClick", function() opts.pick() end)
    if not opts.noTip then UI.Tooltip(tile, opts.name, opts.desc) end
    tile:_zPaint()
    return tile
end

-- ============================================================
-- 3. MOTION
-- A little window on each tile comes in, waits and goes, over and over,
-- at that pick's pace (Instant: it just appears). Its own clock, not
-- ns.Motion, so each tile shows its own speed; it runs only while the
-- tile is on screen (a hidden frame gets no OnUpdate).
-- ============================================================
local MOTION_IN, MOTION_HOLD, MOTION_GAP = 0.35, 1.1, 0.5

-- FOUR THINGS YOU WILL ACTUALLY SEE MOVE (2026-12-05, Zac: "for the motion
-- stuff give better examples"; the tile used to play one grey window). Each
-- tile now runs a small scene at its own pace, the four kinds of motion the
-- setting drives, each with its name under it: a window opening, a menu
-- unrolling, a bar gliding to its new value, and icons arriving on a HUD
-- row one after another. Instant shows the same four simply appearing.
local function DrawMotion(m)
    return function(stage, w, h)
        local a0 = GetColor("ui", "accent")
        local function Cap(text, anchor, x, y)
            local fs = UI.SFont(stage, 10, { text = text })
            fs:SetPoint("TOPLEFT", stage, "TOPLEFT", x, y)
            fs:SetTextColor(1, 1, 1, 0.38)
            return fs
        end
        local colW = math.floor((w - 36) / 2)
        local lx, rx = 12, 12 + colW + 12

        -- 1. a window opening
        local win = CreateFrame("Frame", nil, stage)
        local ww, wh = colW, 54
        win:SetSize(ww, wh)
        local body = Tex(win, "ARTWORK", 0)
        body:SetAllPoints()
        body:SetVertexColor(S.BG.r, S.BG.g, S.BG.b, 1)
        TintEdge(Edge(win), 1, 1, 1, 0.18)
        local head = Tex(win, "ARTWORK", 1)
        head:SetPoint("TOPLEFT", 1, -1)
        head:SetPoint("TOPRIGHT", -1, -1)
        head:SetHeight(10)
        local lines = {}
        for i = 1, 3 do
            local l = Tex(win, "ARTWORK", 1)
            l:SetHeight(4)
            l:SetPoint("TOPLEFT", win, "TOPLEFT", 8, -10 - i * 10)
            l:SetWidth((ww - 16) * (i == 3 and 0.55 or 0.85))
            lines[i] = l
        end
        Cap("A window", nil, lx, -(12 + wh + 4))

        -- 2. a menu unrolling under its button
        local btn = CreateFrame("Frame", nil, stage)
        btn:SetSize(colW, 14)
        btn:SetPoint("TOPLEFT", stage, "TOPLEFT", rx, -12)
        local bb = Tex(btn, "ARTWORK", 0)
        bb:SetAllPoints()
        bb:SetVertexColor(1, 1, 1, 0.10)
        TintEdge(Edge(btn), 1, 1, 1, 0.16)
        local menu = CreateFrame("Frame", nil, stage)
        menu:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -1)
        menu:SetWidth(colW)
        if menu.SetClipsChildren then menu:SetClipsChildren(true) end
        local mb = Tex(menu, "ARTWORK", 0)
        mb:SetAllPoints()
        mb:SetVertexColor(S.BG.r, S.BG.g, S.BG.b, 1)
        local rows = {}
        for i = 1, 3 do
            local r = Tex(menu, "ARTWORK", 1)
            r:SetHeight(4)
            r:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -5 - (i - 1) * 12)
            r:SetWidth((colW - 12) * (i == 2 and 0.6 or 0.8))
            rows[i] = r
        end
        local MENU_H = 39
        Cap("A menu", nil, rx, -(12 + wh + 4))

        -- 3. a bar gliding to its new value
        local by = -(12 + wh + 24)
        local track = Tex(stage, "ARTWORK", 0)
        track:SetPoint("TOPLEFT", stage, "TOPLEFT", lx, by)
        track:SetSize(colW, 9)
        track:SetVertexColor(1, 1, 1, 0.08)
        local fill = Tex(stage, "ARTWORK", 1)
        fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
        fill:SetHeight(9)
        Cap("A bar", nil, lx, by - 13)

        -- 4. icons arriving on a HUD row
        local icons = {}
        local ISZ = 18
        for i = 1, 4 do
            local ic = Tex(stage, "ARTWORK", 1)
            ic.cx = rx + (i - 1) * (ISZ + 4) + ISZ / 2
            ic.cy = by + 4 - ISZ / 2 + 6
            icons[i] = ic
        end
        Cap("HUD icons", nil, rx, by - 13)

        stage._zPaint = function()
            local a = GetColor("ui", "accent")
            head:SetVertexColor(a.r, a.g, a.b, 0.85)
            for _, l in ipairs(lines) do l:SetVertexColor(1, 1, 1, 0.16) end
            for i, r in ipairs(rows) do
                if i == 2 then r:SetVertexColor(a.r, a.g, a.b, 0.8) else r:SetVertexColor(1, 1, 1, 0.2) end
            end
            fill:SetVertexColor(a.r, a.g, a.b, 0.85)
            for i, ic in ipairs(icons) do
                if i % 2 == 1 then ic:SetVertexColor(a.r, a.g, a.b, 0.75) else ic:SetVertexColor(1, 1, 1, 0.28) end
            end
        end
        stage._zPaint()
        local dur = m.enabled and (MOTION_IN / (m.speed or 1)) or 0
        local cycle = 2 * dur + MOTION_HOLD + MOTION_GAP
        local t = 0
        local function Ease(x) return 1 - (1 - x) * (1 - x) end
        local function At(p)
            -- p: 0 out of sight .. 1 in place
            win:ClearAllPoints()
            win:SetPoint("TOPLEFT", stage, "TOPLEFT", lx, -12 + 8 * (1 - p))   -- (settles down into place, clear of its caption)
            win:SetAlpha(p)
            menu:SetHeight(math.max(1, MENU_H * p))
            menu:SetAlpha(p > 0.02 and 1 or 0)
            fill:SetWidth(math.max(1, colW * (0.25 + 0.55 * p)))
            for i, ic in ipairs(icons) do
                -- each a little after the one before it
                local q = math.max(0, math.min(1, (p - (i - 1) * 0.18) / 0.46))
                local sz = ISZ * (0.55 + 0.45 * q)
                ic:SetSize(sz, sz)
                ic:ClearAllPoints()
                ic:SetPoint("CENTER", stage, "TOPLEFT", ic.cx, ic.cy)
                ic:SetAlpha(q)
            end
        end
        At(0)
        stage:SetScript("OnUpdate", function(_, elapsed)
            t = (t + (elapsed or 0)) % cycle
            if dur <= 0 then
                At(t < MOTION_HOLD + MOTION_GAP and 1 or 0)
            elseif t < dur then At(Ease(t / dur))
            elseif t < dur + MOTION_HOLD then At(1)
            elseif t < 2 * dur + MOTION_HOLD then At(1 - Ease((t - dur - MOTION_HOLD) / dur))
            else At(0) end
        end)
        stage.window, stage.menu, stage.fill, stage.icons = win, menu, fill, icons
    end
end

local function PageMotion(host)
    PageTitle(host, "Pick your motion",
        "How ZacUI's windows and pieces come and go. Watch each one; the Motion page fine-tunes it later.")
    local n = #MOTIONS
    local tw = math.min(TILE_MAX, math.floor((W - 2 * PAD - (n - 1) * TILE_GAP) / n))
    local rowW = n * tw + (n - 1) * TILE_GAP
    local x = math.floor((W - rowW) / 2)
    host.motionTiles = {}
    for _, m in ipairs(MOTIONS) do
        local tile = PickTile(host, { w = tw, h = TILE_H - 40, stageH = STAGE_H, name = m.name, tag = m.tag,
            desc = m.desc, lines = 3, draw = DrawMotion(m),
            picked = function() return Sx and Sx.motion == m.id end,
            inUse = function() return Sx and Sx.motionLive == m.id end,
            pick = function() Setup.PickMotion(m.id) end })
        tile:SetPoint("TOPLEFT", host, "TOPLEFT", x, BODY_Y - 8)
        host.motionTiles[m.id] = tile
        x = x + tw + TILE_GAP
    end
    local note = Text(host, 13, (Sx and Sx.motionLive == "custom")
        and "You have your own speed set on the Motion page: leave all three unpicked to keep it."
        or "Every animation ZacUI plays follows this, and each piece can still have its own style.",
        SECTION_A, { width = W - 2 * PAD, justify = "CENTER" })
    note:SetPoint("TOP", host, "TOP", 0, BODY_Y - 8 - (TILE_H - 40) - 20)
    function host:Refresh()
        for _, t in pairs(self.motionTiles) do t:_zPaint() end
    end
end

-- ============================================================
-- 4. LAYOUT
-- Each tile is this screen in small, at its own shape, with every frame
-- a layout can place drawn where that layout puts it: the ones it moves
-- in the accent, the ones it leaves faint. Nothing moves until Apply.
-- ============================================================

-- THE LAYOUT STEP: A LIST AND ONE BIG PICTURE (2026-12-05). Zac, with pictures
-- of the six small tiles: "the previews look like ass with things just in
-- random spots". Six thumbnails of anonymous blocks cannot be read. The
-- layouts are now a list on the left and ONE picture of the screen on the
-- right, at the screen's own shape, big enough that every block says what it
-- is (You, Target, Raid, Bar 1, Chat, Meter, Map...). Pointing at a layout
-- shows it; a click picks it. Gold is what the layout moves, grey is what
-- stays. The picture comes from LP.Boxes: the places the layout really
-- works out on this screen (Tutorial_Layouts).
local LAYOUT_LIST_W, LAYOUT_ROW_H, LAYOUT_ROW_GAP = 300, 64, 8
local LAYOUT_NAMES = {
    ["uf:player"] = "You", ["uf:target"] = "Target", ["uf:targettarget"] = "ToT", ["uf:pet"] = "Pet",
    ["uf:focus"] = "Focus", ["uf:party"] = "Party", ["uf:raid"] = "Raid", ["bar:pet"] = "Pet bar",
    ["bar:stance"] = "Stance", ["bar:bagbar"] = "Bags", ["bar:micro"] = "Menu", ["chat"] = "Chat",
    ["mover:minimap"] = "Map",
}
local function LayoutLabel(bx)
    local n = LAYOUT_NAMES[bx.key]
    if n then return n end
    local bar = bx.key:match("^bar:bar(%d+)$")
    if bar then return "Bar " .. bar end
    if bx.key:find("^meter:") then return "Meter" end
    return bx.label or ""
end

-- the picture of one layout on `stage` (w x h): redrawn whole each time
local function DrawLayout(stage, w, h, id, targets)
    local LP = ns.LayoutPresets
    Clear(stage)
    local list, sw, sh = LP.Boxes(id, targets)
    sw, sh = sw or 1920, sh or 1080
    local k = math.min(w / sw, h / sh)
    local mw, mh = math.floor(sw * k + 0.5), math.floor(sh * k + 0.5)
    local screen = CreateFrame("Frame", nil, stage)
    screen:SetSize(mw, mh)
    screen:SetPoint("TOP", stage, "TOP", 0, 0)
    local sbg = Tex(screen, "BACKGROUND", -7)
    sbg:SetAllPoints()
    sbg:SetVertexColor(0, 0, 0, 0.5)
    TintEdge(Edge(screen), 1, 1, 1, 0.14)
    local a = GetColor("ui", "accent")
    -- what stays first, what moves over it
    table.sort(list, function(x, y) if x.moves ~= y.moves then return not x.moves end return x.key < y.key end)
    local moved = 0
    local boxes = {}
    for _, bx in ipairs(list) do
        local bw, bh = math.max(4, math.floor(bx.w * k + 0.5)), math.max(3, math.floor(bx.h * k + 0.5))
        local l = math.max(0, math.min(mw - bw, math.floor(bx.l * k + 0.5)))
        local b = math.max(0, math.min(mh - bh, math.floor(bx.b * k + 0.5)))
        -- (a hair smaller than its place, so two that touch read as two)
        local t = Tex(screen, "ARTWORK", bx.moves and 3 or 1)
        t:SetSize(math.max(2, bw - 1), math.max(2, bh - 1))
        t:SetPoint("BOTTOMLEFT", screen, "BOTTOMLEFT", l, b)
        if bx.moves then
            moved = moved + 1
            t:SetVertexColor(a.r, a.g, a.b, 0.82)
        else
            t:SetVertexColor(1, 1, 1, 0.17)
        end
        local label = LayoutLabel(bx)
        if label ~= "" and bh >= 10 then
            -- PLAIN LETTERS, NO BLACK EDGE (2026-12-05, Zac, a picture of this: "this text
            -- is not readable"). ZacUI's text wears a black outline; dark letters on a
            -- gold block with a black outline round them were black blobs. A label here
            -- has no outline and no shadow: dark on gold, light on grey.
            local fs = UI.SFont(screen, (bh >= 13) and 11 or 9, { text = label, outline = "" })
            if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
            if (fs:GetStringWidth() or 999) + 6 <= bw then
                fs:SetPoint("CENTER", t, "CENTER", 0, 0)
                if bx.moves then
                    fs._zPaint = function(self) self:SetTextColor(0.07, 0.05, 0.02, 1) end
                else
                    fs._zPaint = function(self) self:SetTextColor(1, 1, 1, 0.75) end
                end
                fs:_zPaint()
            else
                fs:Hide()
            end
            boxes[#boxes + 1] = { key = bx.key .. ":label", label = fs }
        end
        boxes[#boxes + 1] = { key = bx.key, moves = bx.moves, tex = t }
    end
    stage.boxes, stage.screen, stage.moved, stage.shownId = boxes, screen, moved, id
    return moved, mw, mh
end

local function LayoutAvailable()
    local LP = ns.LayoutPresets
    return LP ~= nil and LP.Available and LP.Available() and true or false
end

-- Whether a class HUD is part of the layouts: only when the Class HUDs part is
-- picked on the parts step. Picked but not loaded yet (it was off): its room
-- is kept free. (LP.hudOff / LP.hudReserve, Tutorial_Layouts.)
function Setup.HudForLayout()
    local LP = ns.LayoutPresets
    if not LP then return end
    local want = Sx and Sx.want and Sx.want.hud
    LP.hudOff = (want == false) or nil
    LP.hudReserve = (want == true) or nil
end

local function PageLayout(host)
    local LP = ns.LayoutPresets
    PageTitle(host, "Pick your layout",
        "Where everything sits, worked out for this screen. Point at a layout to see it; gold is what it moves, grey stays.")
    Setup.HudForLayout()
    local targets = LP.Targets()
    -- THE CLASS HUD'S SWITCH, HERE (2026-12-05, Zac: "you never added the
    -- option for class hud in the setup wizard"). It has been a row on the
    -- parts step all along - one of nearly thirty, two steps back. The layouts
    -- are where it matters (the HUD stands between you and your target in
    -- every one of them), so the same switch is on this step too, at the top
    -- right: one setting, shown in both places. Not there when the Class
    -- HUDs part is not installed.
    if Sx and Sx.byId and Sx.byId.hud then
        local tg = UI.SettingsBuild(UI.Toggle, host, "Class HUD", Sx.want.hud and true or false, function(on)
            Setup.SetWant("hud", on)
        end)
        local lw = (tg._zText and tg._zText.GetStringWidth and tg._zText:GetStringWidth()) or 70
        tg:SetWidth(math.ceil(lw) + 12 + S.TOGGLE_W)
        tg:ClearAllPoints()
        tg:SetPoint("TOPRIGHT", host, "TOPRIGHT", -PAD, TITLE_Y - 4)
        UI.Tooltip(tg, "Class HUD", "A HUD for your class, in the middle between you and your target. On: every layout "
            .. "gives it that place. Off: the layouts leave it out and the part does not load. The same switch as "
            .. "\"Class HUDs\" on the parts step.")
        host.hudToggle = tg
    end
    host._hudWant = Sx and Sx.want and Sx.want.hud
    local listW = LAYOUT_LIST_W
    local px = PAD + listW + 24
    local pw = W - PAD - px
    local ph = (H - FOOT_H - BODY_FOOT) + BODY_Y - 30        -- down to the footer, less the line under the picture
    local stage = CreateFrame("Frame", nil, host)
    stage:SetSize(pw, ph)
    stage:SetPoint("TOPLEFT", host, "TOPLEFT", px, BODY_Y)
    local cap = Text(host, 12, "", S.DIM_A, { width = pw })
    cap:SetJustifyH("LEFT")
    host.layoutStage, host.layoutCaption = stage, cap
    local function Show(id)
        local p = LP.Preset(id)
        local moved, _, mh = DrawLayout(stage, pw, ph, id, targets)
        cap:ClearAllPoints()
        cap:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -(mh or ph) - 10)
        local what = (id == "keep") and "nothing moves" or (moved .. ((moved == 1) and " thing moves" or " things move"))
        -- (the whole text here: the list row has room for one short line)
        cap:SetText((p and p.name or "") .. ": " .. ((p and p.desc) and (p.desc .. " ") or "") .. "Here " .. what
            .. ". You can still drag anything afterwards in Edit Mode (/zui edit).")
        return moved
    end
    host.layoutTiles = {}
    local n = 0
    for _, p in ipairs(LP.PRESETS) do
        -- ("ZacUI default" is a reset, not an arrangement: Edit Mode has it)
        if p.id ~= "default" then
            local moves = 0
            if p.id ~= "keep" then
                for _, bx in ipairs((LP.Boxes(p.id, targets))) do if bx.moves then moves = moves + 1 end end
            end
            local tag = (p.id == "keep") and "" or (moves .. ((moves == 1) and " thing" or " things"))
            local tile = PickTile(host, { w = listW, h = LAYOUT_ROW_H, stageH = 0, noStage = true, noTip = true,
                name = p.name, tag = tag, desc = p.short or p.desc, lines = 2,
                picked = function() return Sx and Sx.layout == p.id end,
                inUse = function() return p.id == "keep" end,
                pick = function() Setup.PickLayout(p.id) Show(p.id) end,
                onHover = function(on) Show(on and p.id or (Sx and Sx.layout) or "keep") end })
            tile:SetPoint("TOPLEFT", host, "TOPLEFT", PAD, BODY_Y - n * (LAYOUT_ROW_H + LAYOUT_ROW_GAP))
            tile._zMoves = moves
            host.layoutTiles[p.id] = tile
            n = n + 1
        end
    end
    Show((Sx and Sx.layout) or "keep")
    function host:Refresh()
        -- (the class HUD switched on or off, here or on the parts step: the
        -- layouts are worked out again with or without it)
        local want = Sx and Sx.want and Sx.want.hud
        if want ~= self._hudWant then
            self._hudWant = want
            Setup.HudForLayout()
            targets = LP.Targets()
            for id, t in pairs(self.layoutTiles) do
                if id ~= "keep" then
                    local moves = 0
                    for _, bx in ipairs((LP.Boxes(id, targets))) do if bx.moves then moves = moves + 1 end end
                    t._zMoves = moves
                    t.tag:SetText(((moves .. ((moves == 1) and " thing" or " things"))):upper())
                end
            end
        end
        if self.hudToggle and self.hudToggle:GetChecked() ~= (want and true or false) then
            self.hudToggle:SetChecked(want and true or false)
        end
        for _, t in pairs(self.layoutTiles) do t:_zPaint() end
        Show((Sx and Sx.layout) or "keep")
    end
end

-- ============================================================
-- 5. FINISH
-- ============================================================
local function PageFinish(host)
    local ch = Setup.Changes()
    local any = AnyChange(ch)
    PageTitle(host, any and "Apply and reload" or "All set",
        any and "Nothing is written until you press the button. The interface reloads once."
            or "Nothing to change: ZacUI keeps what it ships. Every choice here is on the settings pages too.")
    local inner = W - 2 * PAD
    local colW = math.floor((inner - 40) / 2)
    local x1, x2 = PAD, PAD + colW + 40

    Section(host, "What changes", x1, BODY_Y, colW)
    local lines = {}
    if ch.windows then
        local function WName(id) return id == "zacui" and "ZacUI windows" or "The game's windows" end
        lines[#lines + 1] = { "Windows", WName(ch.windows) .. " (was " .. WName(Sx.windowsLive) .. ")", "ui", "accent" }
    end
    if ch.look then
        lines[#lines + 1] = { "Look", LookName(ch.look) .. " (was " .. LookName(Sx.live) .. ")", "ui", "accent" }
    end
    if ch.motion then
        local was = MotionSpec(Sx.motionLive)
        lines[#lines + 1] = { "Motion", MotionSpec(ch.motion).name .. (was and (" (was " .. was.name .. ")") or ""), "ui", "accent" }
    end
    if ch.layout and ns.LayoutPresets then
        local p = ns.LayoutPresets.Preset(ch.layout)
        lines[#lines + 1] = { "Layout", (p and p.name or ch.layout) .. ": your frames move to it", "ui", "accent" }
    end
    if #ch.on > 0 then lines[#lines + 1] = { "Turned on", table.concat(ch.on, ", "), "text", "green" } end
    if #ch.off > 0 then lines[#lines + 1] = { "Turned off", table.concat(ch.off, ", "), "text", "orange" } end
    if #lines == 0 then lines[1] = { "Nothing", "ZacUI keeps its look, parts, motion and layout.", "text", "gray" } end
    host.changeLines = {}
    local y = BODY_Y - SECTION_H
    for i, l in ipairs(lines) do
        local rowF = CreateFrame("Frame", nil, host)
        rowF:SetPoint("TOPLEFT", host, "TOPLEFT", x1, y)
        rowF:SetWidth(colW)
        local bg = Tex(rowF, "BACKGROUND", -7)
        bg:SetAllPoints()
        bg:SetVertexColor(0, 0, 0, i % 2 == 0 and S.ROW_EVEN or S.ROW_ODD)
        local dot = Disc(rowF, 8)
        dot:SetPoint("TOPLEFT", rowF, "TOPLEFT", 12, -16)
        local c = GetColor(l[3], l[4])
        dot:SetVertexColor(c.r, c.g, c.b, 1)
        local k = Text(rowF, S.F_LABEL, l[1], 1)
        k:SetPoint("TOPLEFT", rowF, "TOPLEFT", 28, -12)
        local v = Text(rowF, 13, l[2], S.DIM_A, { width = colW - 130 - 10 })
        v:SetPoint("TOPLEFT", rowF, "TOPLEFT", 130, -13)
        local hh = math.max(40, math.ceil(v:GetStringHeight() or 13) + 26)
        rowF:SetHeight(hh)
        host.changeLines[#host.changeLines + 1] = l[1] .. ": " .. l[2]
        y = y - hh
    end

    Section(host, "After the reload", x2, BODY_Y, colW)
    local cmds = {
        { "/zui", "every setting, page by page" },
        { "/zui edit", "move anything on the screen; Ctrl+Z undoes" },
        { "/zui setup", "this setup again, any time" },
        { "/zui tour", "a walk round the settings window" },
    }
    y = BODY_Y - SECTION_H
    for i, c in ipairs(cmds) do
        local rowF = CreateFrame("Frame", nil, host)
        rowF:SetPoint("TOPLEFT", host, "TOPLEFT", x2, y)
        rowF:SetSize(colW, 40)
        local bg = Tex(rowF, "BACKGROUND", -7)
        bg:SetAllPoints()
        bg:SetVertexColor(0, 0, 0, i % 2 == 0 and S.ROW_EVEN or S.ROW_ODD)
        local k = Text(rowF, S.F_LABEL, c[1], function(self) AccentText(self, 1) end)
        k:SetPoint("LEFT", rowF, "LEFT", 14, 0)
        local v = Text(rowF, 13, c[2], S.DIM_A)
        v:SetPoint("LEFT", rowF, "LEFT", 110, 0)
        y = y - 40
    end
    host.anyChange = any
end

-- ============================================================
-- THE STEPS
-- ============================================================
local ALL_STEPS = {
    { id = "look", title = "Look", build = PageLook,
      available = function() return #LookChoices() > 1 end },
    -- (only where there is a choice: a client whose game looks still give
    -- ZacUI's windows has one style, and no step)
    { id = "windows", title = "Windows", build = PageWindows,
      available = function() return #Setup.WindowChoices() > 1 end },
    { id = "parts", title = "Parts", build = PageParts },
    { id = "motion", title = "Motion", build = PageMotion },
    { id = "layout", title = "Layout", build = PageLayout, available = LayoutAvailable },
    { id = "finish", title = "Finish", build = PageFinish },
}

local function BuildSteps()
    local out = {}
    for _, st in ipairs(ALL_STEPS) do
        local ok, avail = pcall(function() return (not st.available) or st.available() end)
        if ok and avail then out[#out + 1] = st end
    end
    return out
end

-- ============================================================
-- THE WINDOW
-- ============================================================
local function PaintStepper()
    if not stepper then return end
    local a = GetColor("ui", "accent")
    local off = S.TG_OFF
    for i, s in ipairs(stepper.items) do
        local st = steps[i]
        s:SetShown(st ~= nil)
        if st then
            s.label:SetText(st.title)
            local done, cur = i < index, i == index
            s.halo:SetShown(cur)
            s.halo:SetVertexColor(a.r, a.g, a.b, 0.25)
            if cur then s.disc:SetVertexColor(a.r, a.g, a.b, 1)
            elseif done then s.disc:SetVertexColor(a.r, a.g, a.b, 0.45)
            else s.disc:SetVertexColor(off.r, off.g, off.b, S.TG_OFF_A) end
            s.num:SetText(done and "+" or tostring(i))
            if cur then s.num:SetTextColor(S.BG.r, S.BG.g, S.BG.b, 1)
            else s.num:SetTextColor(1, 1, 1, done and 1 or 0.5) end
            s.label:SetTextColor(1, 1, 1, cur and 1 or S.DIM_A)
        end
    end
    for i, line in ipairs(stepper.lines) do
        line:SetShown(steps[i + 1] ~= nil)
        if i < index then line:SetVertexColor(a.r, a.g, a.b, S.TG_ON_A)
        else line:SetVertexColor(off.r, off.g, off.b, S.TG_OFF_A) end
    end
    -- the row sits right of centre, its last disc clear of the close box
    local n = #steps
    local right = W - 130
    -- (six steps since the window style has its own: a little closer together,
    -- so the first one stays clear of the title)
    local gap = (n > 5) and (STEP_GAP - 16) or STEP_GAP
    for i, s in ipairs(stepper.items) do
        s:ClearAllPoints()
        s:SetPoint("CENTER", root, "TOPLEFT", right - (n - i) * gap, -44)
    end
end

local function ShowPage(i)
    index = math.max(1, math.min(#steps, i))
    DB().step = index
    Refresh = nil
    Clear(pagesHost)
    local host = CreateFrame("Frame", nil, pagesHost)
    host:SetAllPoints(pagesHost)
    local ok, err = pcall(UI.SettingsBuild, steps[index].build, host)
    if not ok then Print("setup: " .. steps[index].id .. ": " .. tostring(err)) end
    if host.Refresh then Refresh = function() host:Refresh() end end
    frame.page = host
    frame.pageId = steps[index].id
    frame.back:SetShown(index > 1)
    local last = index == #steps
    local label = "Next"
    if last then label = AnyChange(Setup.Changes()) and "Apply and reload" or "Finish" end
    frame.next:SetLabel(label)
    PaintStepper()
end

local function BuildStepper()
    stepper = { items = {}, lines = {} }
    local count = #ALL_STEPS
    for i = 1, count do
        local s = CreateFrame("Button", nil, root)
        s:SetSize(STEP_GAP - 20, 60)
        s.halo = Disc(s, DISC + 6, "ARTWORK", 0)
        s.halo:SetPoint("CENTER", s, "TOP", 0, -14)
        s.disc = Disc(s, DISC, "ARTWORK", 1)
        s.disc:SetPoint("CENTER", s, "TOP", 0, -14)
        s.num = UI.SFont(s, S.F_LABEL, { text = tostring(i), justify = "CENTER" })
        s.num:SetPoint("CENTER", s.disc, "CENTER", 0, 0)
        s.label = UI.SFont(s, 13, { text = "", justify = "CENTER" })
        s.label:SetPoint("TOP", s.disc, "BOTTOM", 0, -6)
        s:SetScript("OnClick", function() if steps[i] then ShowPage(i) end end)
        stepper.items[i] = s
    end
    for i = 1, count - 1 do
        local line = Tex(root, "ARTWORK", 0)
        line:SetHeight(2)
        line:SetPoint("LEFT", stepper.items[i].disc, "RIGHT", 6, 0)
        line:SetPoint("RIGHT", stepper.items[i + 1].disc, "LEFT", -6, 0)
        stepper.lines[i] = line
    end
end

local function FitScale()
    local user = (ZacUIDB and ZacUIDB.config and ZacUIDB.config.scale) or 1
    local sc = ns.ConfigExactScale and ns.ConfigExactScale(user) or user
    local sw = UIParent and UIParent:GetWidth() or 0
    local sh = UIParent and UIParent:GetHeight() or 0
    if sw > 0 and sh > 0 then sc = math.min(sc, sw * 0.94 / W, sh * 0.94 / H) end
    return sc
end

local function Build()
    local f = UI.Window("ZacUISetupFrame", W, H, "Setup", { bare = true })
    f:SetPoint("CENTER", 0, 20)
    -- everything lives on the window's drag surface (as the settings
    -- window's buttons do), so it takes the mouse over the drag
    root = f.titleBar
    f.closeButton:SetFrameLevel(root:GetFrameLevel() + 30)

    -- the header: ZacUI's mark and name, what this is, the steps
    local mark = root:CreateTexture(nil, "ARTWORK", nil, 3)
    mark._zui_own = true
    mark:SetSize(40, 40)
    mark:SetPoint("TOPLEFT", root, "TOPLEFT", 28, -30)
    mark:SetTexture(ns.TEX_ICON)
    if ns.SharpenIcon then ns.SharpenIcon(mark) end
    local first = Text(root, 26, "Zac", 1)
    first:SetPoint("TOPLEFT", mark, "TOPRIGHT", 10, 2)
    local second = Text(root, 26, "UI", function(self) AccentText(self, 1) end)
    second:SetPoint("LEFT", first, "RIGHT", 0, 0)
    local what = Text(root, 13, "First-time setup", S.DIM_A)
    what:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 1, -4)
    if UI.AnimateMark then pcall(UI.AnimateMark, mark, root, { inset = 0, idle = false }) end
    BuildStepper()
    local rule = Tex(root, "ARTWORK")
    if ns.Pixel and ns.Pixel.Edge then ns.Pixel.Edge(rule, "TOP", root) else rule:SetHeight(1) end
    rule:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -HEAD_H)
    rule:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, -HEAD_H)
    rule:SetVertexColor(1, 1, 1, S.BORDER_A)

    pagesHost = CreateFrame("Frame", nil, root)
    pagesHost:SetAllPoints(root)
    pagesHost:SetFrameLevel(root:GetFrameLevel() + 2)

    -- the footer: a band, its line, Skip on the left, Back and Next right
    local foot = CreateFrame("Frame", nil, root)
    foot:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    foot:SetHeight(FOOT_H)
    foot:SetFrameLevel(root:GetFrameLevel() + 10)
    local band = Tex(foot, "BACKGROUND", -7)
    band:SetAllPoints()
    band:SetVertexColor(0, 0, 0, S.ROW_EVEN)
    local fr = Tex(foot, "ARTWORK")
    if ns.Pixel and ns.Pixel.Edge then ns.Pixel.Edge(fr, "TOP", foot) else fr:SetHeight(1) end
    fr:SetPoint("TOPLEFT")
    fr:SetPoint("TOPRIGHT")
    fr:SetVertexColor(1, 1, 1, S.BORDER_A)
    UI.SettingsBuild(function()
        f.skip = UI.Button(foot, "Skip setup", { width = SKIP_W, height = FOOT_BTN_H, style = "footer",
            tooltip = "Closes the setup and keeps everything as it is. /zui setup brings it back any time.",
            onClick = function() Setup.Skip() end })
        f.skip:SetPoint("LEFT", foot, "LEFT", PAD, 0)
        f.next = UI.Button(foot, "Next", { width = NEXT_W, height = FOOT_BTN_H, style = "close",
            onClick = function()
                if index >= #steps then Setup.Apply() else ShowPage(index + 1) end
            end })
        f.next:SetPoint("RIGHT", foot, "RIGHT", -PAD, 0)
        f.back = UI.Button(foot, "Back", { width = BACK_W, height = FOOT_BTN_H, style = "footer",
            onClick = function() ShowPage(index - 1) end })
        f.back:SetPoint("RIGHT", f.next, "LEFT", -12, 0)
    end)

    f:HookScript("OnHide", function(self)
        UI.CloseAllDropdowns()
        -- (the layouts outside the setup go by what is on the screen)
        if ns.LayoutPresets then ns.LayoutPresets.hudOff, ns.LayoutPresets.hudReserve = nil, nil end
        if self._zCombatHide then return end
        if watch then watch:UnregisterEvent("PLAYER_REGEN_DISABLED") end
        -- closed without the apply: the staged look goes too
        if Sx and not Sx.applied and LookReady() and ns.Look.Discard
            and (Sx.look ~= Sx.live or (ns.Look.Dirty and ns.Look.Dirty())) then
            ns.Look.Discard()
        end
    end)
    frame = f
    return f
end

-- ============================================================
-- OPEN / CLOSE, COMBAT
-- ============================================================
-- the combat watch is made on first use (an open, or an open refused in
-- combat): a closed setup has no frame and no event at all
local function Watch()
    if not watch then
        watch = CreateFrame("Frame")
        watch:SetScript("OnEvent", OnWatch)
    end
    return watch
end
local pendingReopen = false

function Setup.Open()
    if InCombat() then
        Print("The setup opens after combat.")
        pendingReopen = true
        Watch():RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    if frame and frame:IsShown() and not frame._zAnim then
        frame:Raise()
        return true
    end
    if not frame then Build() end
    frame:SetScale(FitScale())
    local d = DB()
    d.version = Setup.VERSION
    NewSession()
    steps = BuildSteps()
    ShowPage(1)
    Watch():RegisterEvent("PLAYER_REGEN_DISABLED")
    UI.OpenWindow(frame)
    return true
end

function Setup.Close()
    if watch then watch:UnregisterEvent("PLAYER_REGEN_DISABLED") end
    if frame and frame:IsShown() then UI.CloseWindow(frame) end
end

-- "Skip setup": keeps everything as it is, counts as done
function Setup.Skip()
    MarkDone()
    Setup.Close()
    Print("Setup skipped - ZacUI keeps what it ships. /zui setup brings it back any time.")
end

function Setup.IsShown()
    return frame ~= nil and frame:IsShown()
end

-- open, or put away for a fight and coming back after it: the login popup
-- queue (Core_Popups) waits while this is true
function Setup.Busy()
    return (frame ~= nil and frame:IsShown()) or pendingReopen or false
end

OnWatch = function(self, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if frame and frame:IsShown() then
            frame._zCombatHide = true
            if ns.StopAnim then ns.StopAnim(frame) end
            frame:Hide()
            frame._zCombatHide = nil
            pendingReopen = true
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if pendingReopen then
            C_Timer.After(1, function()
                if InCombat() then
                    self:RegisterEvent("PLAYER_REGEN_ENABLED")
                    return
                end
                pendingReopen = false
                if frame and Sx and not Sx.applied then
                    UI.OpenWindow(frame)
                    self:RegisterEvent("PLAYER_REGEN_DISABLED")
                else
                    Setup.Open()
                end
            end)
        end
    end
end

-- for the tests: the window, the page on screen and its id
function Setup.Frame() return frame end
function Setup.Page() return frame and frame.page, frame and frame.pageId end
function Setup.Go(i) if frame and steps then ShowPage(i) end end
function Setup.PageIds()
    local out = {}
    for _, p in ipairs(steps or {}) do out[#out + 1] = p.id end
    return out
end
function Setup.Index() return index end

-- ============================================================
-- THE GENERAL PAGE'S CARD
-- ============================================================
-- Right under the Getting started card: the one-time hints and the way
-- out. Buttons only: a page build must not write anything.
function ns.SetupCard(L)
    local card = L:Card("Setup, hints and reset")
    L:Desc("The setup runs again any time with your current look and parts. One-time hints are the tips ZacUI "
        .. "shows once; Reset hints brings them (and the setup at login) back. Reset ZacUI starts over from a "
        .. "fresh install: every ZacUI setting is cleared and every game setting ZacUI changed goes back.")
    L:Gap(4)
    local run = UI.Button(card, "Run the setup", { width = 120,
        tooltip = "Your look and parts, in three steps. /zui setup does the same.",
        onClick = function() Setup.Open() end })
    local hints = UI.Button(card, "Reset hints", { width = 100,
        tooltip = "Every one-time tip shows again, and the setup comes back at your next login. /zui hints reset does the same.",
        onClick = function()
            if ns.Hints then ns.Hints.Reset() end
            Print("Hints reset - every one-time tip shows again, and the setup at your next login.")
        end })
    local uninstall = UI.Button(card, "Reset ZacUI", { width = 130,
        tooltip = "Clears every ZacUI setting (account-wide and this character's: positions, colours, "
            .. "profiles, everything) and puts back every game setting ZacUI changed (interface scale, "
            .. "nameplate and screen effect settings and the rest), then reloads into a fresh install. "
            .. "ZacUI stays on. /zui reset all does the same.",
        onClick = function() Setup.Uninstall() end })
    local remove = UI.Button(card, "Uninstall ZacUI", { width = 140,
        tooltip = "Everything Reset ZacUI does, and then ZacUI and all its parts are switched off for every "
            .. "character: after the reload the game is as it was before ZacUI. The folders stay on the disk "
            .. "until you delete them. /zui uninstall does the same.",
        onClick = function() Setup.Remove() end })
    L:Flow({ run, hints, uninstall, remove })
    L:Desc("Uninstall ZacUI does what the reset does and then switches ZacUI off for every character, so the "
        .. "game is as it was before it. To bring it back, tick ZacUI in the game's AddOns list.")
    L:EndCard()
    return card
end

-- UNINSTALL (2026-12-05, Zac: "i want an uninstall in zui as well and like a
-- reset all settings etc."). The reset was there ("Reset ZacUI": every ZacUI
-- setting cleared, every game setting ZacUI changed put back - and ZacUI
-- stays on, into a fresh install). An uninstall goes one step on: the same,
-- and then ZacUI and each of its own parts is switched off in the game's
-- AddOns list for every character, so the reload comes up without it. Only
-- ZacUI's own folders ("Zacui" and "Zacui_...") are touched; no other addon.
function Setup.OwnAddons()
    local out = {}
    local count = (C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetNumAddOns()) or (GetNumAddOns and GetNumAddOns()) or 0
    local info = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    for i = 1, count do
        local name = info and info(i)
        if type(name) == "string" and (name == "Zacui" or name:find("^Zacui_")) then out[#out + 1] = name end
    end
    return out
end
function Setup.Remove()
    if not (ns.CVar and ns.CVar.ResetAll) then Print("The reset helper did not load.") return end
    if InCombat() then Print("Uninstall cannot run in combat.") return end
    UI.Confirm({
        title = "Uninstall ZacUI",
        text = "Every ZacUI setting is cleared (account-wide and this character's), every game setting ZacUI "
            .. "changed goes back to what it was, and ZacUI and all its parts are switched off for every "
            .. "character. The interface reloads without ZacUI. This cannot be undone; export a profile first "
            .. "if you want a copy. The folders stay on your disk until you delete them; to bring ZacUI back, "
            .. "tick it in the game's AddOns list.",
        acceptText = "Uninstall and reload",
        onAccept = function()
            if InCombat() then Print("Uninstall could not run right now (in combat). Try again after the fight.") return end
            -- the reload first, then the writes (the apply's note)
            if ns.RequestReload then ns.RequestReload()
            elseif type(ReloadUI) == "function" then ReloadUI()
            elseif C_UI and C_UI.Reload then C_UI.Reload() end
            local ok = ns.CVar.ResetAll()
            if not ok then Print("Uninstall could not run right now (in combat?). Try again after the fight.") return end
            local off = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
            local n = 0
            for _, name in ipairs(Setup.OwnAddons()) do
                if off and pcall(off, name) then n = n + 1 end
            end
            Setup.removed = n
        end,
    })
end
ns.SlashCommands = ns.SlashCommands or {}
ns.SlashCommands.uninstall = function() Setup.Remove() end

function Setup.Uninstall()
    if not (ns.CVar and ns.CVar.ResetAll) then Print("The reset helper did not load.") return end
    if InCombat() then Print("Reset cannot run in combat.") return end
    UI.Confirm({
        title = "Reset ZacUI",
        text = "Every ZacUI setting is cleared (account-wide and this character's), every game setting "
            .. "ZacUI changed goes back to what it was, and the interface reloads into a fresh install with "
            .. "the setup. ZacUI stays on. This cannot be undone; export a profile first if you want a copy.",
        acceptText = "Reset and reload",
        onAccept = function()
            -- the reset refuses in combat: say so before asking for anything
            if InCombat() then Print("Reset could not run right now (in combat). Try again after the fight.") return end
            -- the reload first, then the reset's writes (the apply's note)
            if ns.RequestReload then ns.RequestReload()
            elseif type(ReloadUI) == "function" then ReloadUI()
            elseif C_UI and C_UI.Reload then C_UI.Reload() end
            local ok = ns.CVar.ResetAll()
            if not ok then Print("Reset could not run right now (in combat?). Try again after the fight.") end
        end,
    })
end

-- shared with later ZacUI files
ns.TutorialSetup = Setup
