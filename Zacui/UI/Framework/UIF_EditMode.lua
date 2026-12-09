-- UIF_EditMode - one button that puts EVERY ZacUI placeholder on screen
-- at once over a dimmed, gridded world. A bar at the top of the screen
-- finds elements, turns the grid and snapping on and off, undoes a move
-- and leaves (keeping the changes or putting everything back); the box
-- you click wears its own actions (attach, match size, reset, settings,
-- hide); the Elements panel lists every element with its tick.
-- (2026-11-09 redesign, Zac: the bar and the actions on the box replace
-- the floating control box as the way in; that box is the Frames panel.)
-- (2026-11-10 tidy, Zac: "keep the top bar ... there was some text
-- overlap on that top bar ... clean it up make it more user friendly")
--   * the top bar lays itself out from what its texts measure: the
--     status line shortens, then goes, then the search box goes, before
--     anything can run into anything else; a button that is not there
--     (Raid mods) leaves no hole
--   * a line under the bar says how to use it (drag, arrows, right-click,
--     Escape); the "click another frame" prompt takes its place while
--     picking instead of sitting on top of the bar
--   * one word for the things you move: "frame" (was "element" in some
--     places and "frame" in others)
--   * the Frames panel lists what can be placed first and what cannot
--     (switched off, Blizzard's, not on this version) under a heading
--   * the picked box shows only what can be done with it, the common
--     things first (Reset, Settings, Hide)
-- Part of ZacUI; load order is set by the TOC (after UIF_EditSession).
--
-- WHAT IT MOVES. Everything with a ZacUI-owned position:
--   * the mover registry: loot rolls, buffs, minimap (each greyed, with
--     the reason, when Blizzard's Edit Mode or the client owns it) and
--     every class HUD anchor and the drink ticker
--   * the tooltip anchor (Blz_Tooltip's, shown silently)
--   * whatever the parts contribute through ns.EditModeProviders: the
--     action bars, the scrolling text areas and the unit frames (player,
--     target, party, raid - their own move mode, with the previews)
--   * the open meter windows, unlocked for the duration and put back to
--     whatever lock state they had (and told through ns.WatchEditMode)
--   Readycheck's frames are NOT part of this: it has an Edit Mode of its
--   own, and the two on screen at once was one pile of boxes too many.
--
-- A MOVABLE is a table: key, label, show(), hide(), and optionally
--   reset(silent)        back to its default spot
--   frames() / content() the boxes to outline / the real frames (faded
--                        while it is hidden here; what a link follows)
--   blocked()            Blizzard's Edit Mode or the client owns it
--   offscreen()          pushed off the screen (the list says so)
--   snapshot() / restore(v)   its spot of record, for undo and Cancel
--   size = { set(w, h) }      Match width / height can set its size
--   scale = { get() -> k, set(k) -> ok, why, limits() -> lo, hi }
--                        its own size (Smaller / Bigger on the picked box)
--   sizes()              -> its other sizes, a row each under the picked box:
--                        { { label, unit, min, max, step, fine, def, get,
--                        set }, ... } (width, height, icon size, spacing)
--   setSize(i, v)        sets the i-th (optional: else the entry's own set)
--   page                 the settings page that styles it
--   state()              -> tag, reason when it is off here (greyed)
--   follower             a ZacUI mover: it can be attached to another
--
-- LEAVING. Save & Exit keeps everything (it is written as it happens);
-- Cancel puts back every frame moved in this pass (UIF_EditSession);
-- the X and Escape are Save & Exit, so a stray key never throws work
-- away. Ctrl+Z undoes the last move. A pull ends the pass (keeping it):
-- frames that hold secure buttons cannot move in a fight, and Edit Mode
-- will not open in one.
--
-- SNAPPING. While a box is dragged its edges and centre snap to the
-- nearest other element's edges and centres and to the screen's middle
-- and edges (within a few units), live: the guide line that matched turns
-- green and the element it snapped to lights. Shift keeps one direction,
-- Alt places freely, the box's own toggle turns snapping off.
--
-- HIDING. Untick an element (or Hide all) and it is out of the way for
-- the pass: its box goes and, where the movable names them through
-- `content`, the real frames are faded to nothing. The ticks are
-- remembered (editMode.parked). The filter box hides, for the moment,
-- every element whose name does not hold what was typed.
--
-- THE OVERLAY is BACKGROUND strata: it dims the world and draws the grid
-- UNDER every UI frame, one physical pixel wide. Mouse stays off on it,
-- so the camera still turns.

local ADDON_NAME, ns = ...

-- shared state from earlier ZacUI files
local Col = ns.Col
local FLAT = ns.FLAT
local HideMover = ns.HideMover
local MOVERS = ns.MOVERS
local MoverBlocked = ns.MoverBlocked
local Print = ns.Print
local ResetMover = ns.ResetMover
local ShowMover = ns.ShowMover
local UI = ns.UI
local Kit = ns.MoverKit
local ES = ns.EditSession

local M, F = UI.M, UI.F
local ICONS = (ns.MEDIA or "Interface\\AddOns\\ZacUI\\Media\\") .. "Icons\\"

-- ============================================================
-- SETTINGS (written only once Edit Mode has been opened)
-- ============================================================
local function DB()
    ZacUIDB.editMode = ZacUIDB.editMode or {}
    local d = ZacUIDB.editMode
    if d.dim == nil then d.dim = 55 end       -- overlay darkness, percent
    if d.grid == nil then d.grid = true end
    if d.snap == nil then d.snap = true end
    d.parked = d.parked or {}                 -- [key] = true: hidden in edit mode
    if d.previews == nil then d.previews = true end   -- what is under the boxes is drawn
    d.noPreview = d.noPreview or {}           -- [key] = true: this one's is not
    d.locked = d.locked or {}                 -- [key] = true: locked by the player (2026-12-02)
    -- d.coords: true = every box shows where it is (nil = only the picked one)
    return d
end

-- ============================================================
-- MOVABLES - gathered fresh on every entry: which meter windows are
-- open changes, and a mover the client took over since login should
-- drop out rather than error.
-- ============================================================
ns.EditModeProviders = ns.EditModeProviders or {}

-- a registry mover that is off here: why, in a few words and a sentence
local function RegistryState(m)
    local f = m.getFrame()
    if f and MoverBlocked(m.key, f) then
        return "Blizzard's Edit Mode",
            "On this game version Blizzard's own Edit Mode places this. Move it there: Esc > Edit Mode."
    end
    if m.off then
        local ok, why = pcall(m.off)
        if ok and why then return "off", tostring(why) end
    end
    -- (a piece that says whether it is on: off is off, whatever frames it
    -- has; on, with a sample, it has something to show even before its
    -- frame is made - the sample makes it)
    if m.on then
        local ok, on = pcall(m.on)
        if ok and not on then
            return "off", "It is switched off, so there is nothing on screen to place. Turn it on in its settings, then it can be moved here."
        end
        if ok and on and m.sample then return nil end
    end
    if not f then
        return "off", "It is switched off, so there is nothing on screen to place. Turn it on in its settings, then it can be moved here."
    end
    return nil
end

local function MeterWin(w)
    local Meter = ns.Meter
    for _, win in ipairs(Meter and Meter.windowFrames or {}) do
        if win.settings == w then return win end
    end
    return nil
end

local function PlaceMeter(w)
    local win = MeterWin(w)
    local f = win and win.frame
    if not f then return end
    f:ClearAllPoints()
    f:SetPoint(w.point or "CENTER", UIParent, w.point or "CENTER", w.x or 0, w.y or 0)
    if w.w and w.h then f:SetSize(w.w, w.h) end
    local Meter = ns.Meter
    if Meter.LayoutRows then pcall(Meter.LayoutRows, win) end
    if Meter.RefreshWindow then pcall(Meter.RefreshWindow, win, true) end
end

local function Movables()
    local list = {}
    if ns.MoversAsk then ns.MoversAsk() end
    for _, m in ipairs(MOVERS) do
        local key = m.key
        list[#list + 1] = {
            key = key, label = m.label, follower = true,
            blocked = function() return MoverBlocked(key, m.getFrame()) end,
            show = function() ShowMover(key) end,
            hide = function() HideMover(key) end,
            reset = function(silent) ResetMover(key, silent) end,
            offscreen = function() return ns.MoverOffScreen and ns.MoverOffScreen(key) end,
            frames = function() local p = ns.MoverProxy and ns.MoverProxy(key) return p and { p } or nil end,
            content = function()
                local f = m.getFrame()
                if not f or MoverBlocked(key, f) then return nil end
                return { f }
            end,
            snapshot = function() return ns.MoverSnapshot(key) end,
            restore = function(v) ns.MoverRestore(key, v) end,
            size = m.size,
            -- (2026-11-19) its own size, where it has one (UIF_Movers)
            scale = (ns.MoverScale and ns.MoverScale(key) ~= nil) and {
                get = function() return ns.MoverScale(key) end,
                set = function(v) return ns.SetMoverScale(key, v) end,
                limits = function() return ns.MoverScaleLimits(key) end,
            } or nil,
            -- (2026-11-19) its other sizes, where its part names them
            sizes = (ns.MoverSizes and m.sizes) and function() return ns.MoverSizes(key) end or nil,
            setSize = function(i, v) return ns.SetMoverSize(key, i, v) end,
            page = m.page,
            state = function() return RegistryState(m) end,
            -- (2026-12-02) a sample of itself while the pass is open
            sample = m.sample,
            sampleSpills = m.sampleSpills,
        }
    end
    if ns.SetTipMover then
        list[#list + 1] = {
            key = "tooltip", label = "Tooltip anchor",
            show = function() ns.SetTipMover(true, true) end,
            hide = function() ns.SetTipMover(false) end,
            frames = function() local p = _G.ZacUITooltipMover return p and { p } or nil end,
            reset = function(silent)
                if ns.ResetTipPos then ns.ResetTipPos() else ZacUIDB.tooltipPos = nil end
                if not silent then Print("Tooltip position reset to Blizzard default.") end
            end,
            snapshot = function() return ES.Copy(ZacUIDB.tooltipPos) or false end,
            restore = function(v)
                ZacUIDB.tooltipPos = v or nil
                local p = _G.ZacUITooltipMover
                if p and p._zPlace then p._zPlace() end
            end,
        }
    end
    -- other systems (the action bars) contribute their own movables
    for _, provider in ipairs(ns.EditModeProviders or {}) do
        local ok, extra = pcall(provider)
        if ok and type(extra) == "table" then
            for _, e in ipairs(extra) do list[#list + 1] = e end
        end
    end
    local Meter = ns.Meter
    local md = Meter and Meter.DB and Meter.DB()
    for i, w in ipairs(md and md.windows or {}) do
        if w.open then
            list[#list + 1] = {
                key = "meter" .. i,
                label = "Meter window " .. i
                    .. (w.display == "threat" and " (threat)" or ""),
                -- unlock for the pass, restore the exact flag after -
                -- both ship locked, and an unlocked window eats drags
                -- meant for the world
                show = function()
                    if w._zEditWasLocked == nil then w._zEditWasLocked = w.locked end
                    w.locked = false
                end,
                hide = function()
                    if w._zEditWasLocked ~= nil then
                        w.locked = w._zEditWasLocked
                        w._zEditWasLocked = nil
                    end
                end,
                frames = function() local p = _G["ZacUIMeterWindow" .. i] return p and { p } or nil end,
                content = function() local p = _G["ZacUIMeterWindow" .. i] return p and { p } or nil end,
                snapshot = function()
                    local sc = tonumber(w.scale) or 1
                    return { point = w.point, x = w.x, y = w.y, w = w.w, h = w.h,
                        scale = (math.abs(sc - 1) >= 0.005) and sc or nil }
                end,
                restore = function(v)
                    if type(v) ~= "table" then return end
                    w.point, w.x, w.y, w.w, w.h = v.point, v.x, v.y, v.w, v.h
                    local sc = tonumber(v.scale) or 1
                    if math.abs((tonumber(w.scale) or 1) - sc) >= 0.0005 then
                        w.scale = (sc ~= 1) and sc or nil
                        local win = MeterWin(w)
                        local M = ns.Meter
                        if win and win.frame then win.frame:SetScale((M and M.WinScale and M.WinScale(w)) or sc) end
                    end
                    PlaceMeter(w)
                end,
                -- (2026-11-19) its width and height, a row each under the
                -- picked box (what dragging its corner sets)
                sizes = function()
                    local function E(label, field, lo, def, step)
                        return { label = label, unit = "px", min = lo, max = 1200, step = step, fine = 1, def = def,
                            get = function() return math.floor((tonumber(w[field]) or def) + 0.5) end,
                            set = function(v)
                                w[field] = v
                                PlaceMeter(w)
                                if ns.SettingsChanged then ns.SettingsChanged("meter.size") end
                                return true
                            end }
                    end
                    return { E("Width", "w", 100, 226, 10), E("Height", "h", 50, 222, 10) }
                end,
                -- (2026-11-19) its own size: the window's Scale (its header
                -- menu's), any value from 50 to 200 % here. A window's spot
                -- is in its own scaled units, so it is rewritten to stay put.
                scale = {
                    get = function() return tonumber(w.scale) or 1 end,
                    limits = function() return 0.5, 2 end,
                    set = function(v)
                        v = tonumber(v)
                        if not v then return false end
                        v = math.max(0.5, math.min(2, math.floor(v * 100 + 0.5) / 100))
                        local old = tonumber(w.scale) or 1
                        if math.abs(old - v) < 0.0005 then return true end
                        w.scale = v
                        if w.x and w.y then w.x, w.y = w.x * old / v, w.y * old / v end
                        local win = MeterWin(w)
                        -- (the pieces' one scale is on the window too: Meter.WinScale)
                        local M = ns.Meter
                        if win and win.frame then win.frame:SetScale((M and M.WinScale and M.WinScale(w)) or v) end
                        PlaceMeter(w)
                        if ns.SettingsChanged then ns.SettingsChanged("meter.scale") end
                        return true
                    end,
                },
                size = { set = function(nw, nh)
                    local win = MeterWin(w)
                    local f = win and win.frame
                    local k = 1
                    if f and f.GetEffectiveScale then
                        k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
                        if k <= 0 then k = 1 end
                    end
                    if nw then w.w = math.max(100, nw / k) end
                    if nh then w.h = math.max(50, nh / k) end
                    PlaceMeter(w)
                end },
                page = "meter",
            }
        end
    end
    -- a movable whose page this game version does not run says so
    for _, m in ipairs(list) do
        if not m.state then
            local page = ES.PageFor(m)
            local offId = page and ns.FeatureOffForPage and ns.FeatureOffForPage(page)
            if offId then
                local note = ns.FeatureOffNote and ns.FeatureOffNote(offId) or "Not on this game version."
                m.state = function() return "not on this version", note end
            end
        end
    end
    table.sort(list, function(a, b) return tostring(a.label):lower() < tostring(b.label):lower() end)
    return list
end

local function StateOf(m)
    if m.blocked and m.blocked() then
        local tag, why = m.state and m.state()
        return tag or "Blizzard's Edit Mode", why
            or "On this game version Blizzard's own Edit Mode places this. Move it there: Esc > Edit Mode."
    end
    if m.state then
        local ok, tag, why = pcall(m.state)
        if ok and tag then return tag, why end
    end
    return nil
end

-- ============================================================
-- OVERLAY
-- ============================================================
local overlay
local GRID = 50

-- UI units in one physical pixel, so the lines are one pixel on any scale
local function Px()
    if not GetPhysicalScreenSize then return 1 end
    local _, ph = GetPhysicalScreenSize()
    local uh = UIParent:GetHeight()
    if ph and ph > 0 and uh and uh > 0 then return uh / ph end
    return 1
end

local function BuildGrid()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local px = Px()
    if overlay._gridW == w and overlay._gridH == h and overlay._gridPx == px then return end
    overlay._gridW, overlay._gridH, overlay._gridPx = w, h, px
    overlay.lines = overlay.lines or {}
    local n = 0
    local function line()
        n = n + 1
        local t = overlay.lines[n]
        if not t then
            t = overlay:CreateTexture(nil, "ARTWORK")
            t._zui_own = true
            t:SetTexture(FLAT)
            overlay.lines[n] = t
        end
        t:ClearAllPoints()
        return t
    end
    -- from the middle out, so the centre lines sit exactly on the centre
    local cx, cy = w / 2, h / 2
    local cols = math.ceil(cx / GRID)
    local rows = math.ceil(cy / GRID)
    overlay._centreV, overlay._centreH = nil, nil
    for i = -cols, cols do
        local x = cx + i * GRID
        if x >= 0 and x <= w then
            local t = line()
            t:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", x - px / 2, 0)
            t:SetSize(px, h)
            t._zCentre = (i == 0)
        end
    end
    for i = -rows, rows do
        local y = cy + i * GRID
        if y >= 0 and y <= h then
            local t = line()
            t:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 0, y - px / 2)
            t:SetSize(w, px)
            t._zCentre = (i == 0)
        end
    end
    overlay._nLines = n
    for i = n + 1, #overlay.lines do overlay.lines[i]:Hide() end
end

local function PaintOverlay()
    if not overlay then return end
    local d = DB()
    overlay.bg:SetVertexColor(0, 0, 0, (d.dim or 55) / 100)
    -- the centre lines a touch brighter, so the middle of the screen is
    -- findable at a glance
    for i = 1, overlay._nLines or 0 do
        local t = overlay.lines[i]
        t:SetVertexColor(1, 1, 1, t._zCentre and 0.18 or 0.07)
        t:SetShown(d.grid and true or false)
    end
end

local function ShowOverlay()
    if not overlay then
        overlay = CreateFrame("Frame", "ZacUIEditOverlay", UIParent)
        overlay:SetAllPoints(UIParent)
        overlay:SetFrameStrata("BACKGROUND")
        overlay:EnableMouse(false)
        local bg = overlay:CreateTexture(nil, "BACKGROUND")
        bg._zui_own = true
        bg:SetAllPoints()
        bg:SetTexture(FLAT)
        overlay.bg = bg
    end
    BuildGrid()
    PaintOverlay()
    overlay:Show()
end

-- ============================================================
-- STATE
-- ============================================================
local active = false
local current = {}          -- the movables of this pass
local byKey = {}            -- [key] = movable
local reopenConfig = false
local openPage              -- a page to open on the way out (its settings)
local bar
local top                   -- the bar across the top of the screen
local acts                  -- the picked box's actions
local filterText = ""
local filtered = {}         -- [key] = true: hidden by the filter just now
local focusKeys, focusUntil = {}, nil  -- what a page sent us to, and its flash

local function IsParked(key) return DB().parked[key] == true end
local function IsGrey(m) return StateOf(m) ~= nil end

-- (2026-11-10, Zac: "the move ui is still kinda confusing to use
-- especially with the raid mods") The raid mods add some twenty boxes of
-- their own, most of them in the middle of the screen where the HUD is
-- placed. They are out of the way until the top bar's "Raid mods" button
-- brings them in (remembered); a settings page that sends one of them
-- here brings them in too.
local function IsRaidMod(m)
    local k = m and m.key
    return type(k) == "string" and (k:find("^raidmods_") ~= nil or k == "rmRazTarget")
end
local function Matches(m)
    if IsRaidMod(m) and not DB().showRaidMods then return false end
    if filterText == "" then return true end
    local label = tostring(m.label or ""):lower()
    for word in filterText:gmatch("%S+") do
        if not label:find(word, 1, true) then return false end
    end
    return true
end

local function ShowMovable(m)
    if IsGrey(m) or filtered[m.key] then return end
    m.show()
end

-- FADING. A hidden element's real frames go to alpha 0 for the pass (not
-- Hide: their owners show and hide them, some are secure). Owners that
-- fade their own frames would bring them back, so the guide tick, which
-- runs every frame while Edit Mode is open, puts the fade back.
local faded = {}             -- [frame] = the alpha it had before

local function ContentOf(m)
    if not m.content then return {} end
    local ok, list = pcall(m.content)
    if not (ok and type(list) == "table") then return {} end
    local out = {}
    for _, item in ipairs(list) do
        if type(item) == "table" and rawget(item, "union") then
            for _, f in ipairs(item.union) do out[#out + 1] = f end
        elseif item then
            out[#out + 1] = item
        end
    end
    return out
end

local function FadeContent(m)
    for _, f in ipairs(ContentOf(m)) do
        if f.SetAlpha and f.GetAlpha then
            if faded[f] == nil then faded[f] = f:GetAlpha() or 1 end
            f:SetAlpha(0)
        end
    end
end

local function UnfadeFrame(f)
    local a = faded[f]
    if a == nil then return end
    faded[f] = nil
    f:SetAlpha(a)
end

local function UnfadeContent(m)
    for _, f in ipairs(ContentOf(m)) do UnfadeFrame(f) end
end

local function UnfadeAll()
    local list = {}
    for f in pairs(faded) do list[#list + 1] = f end
    for _, f in ipairs(list) do UnfadeFrame(f) end
end

local function KeepFaded()
    for f in pairs(faded) do
        if f:GetAlpha() ~= 0 then f:SetAlpha(0) end
    end
end

local PreviewHidden   -- forward: this frame's preview is switched off (PREVIEWS below)
local FadeHiddenParts -- forward: fades the parts of a box switched off one by one (PARTS below)

-- One element out of the way, or back. Remembered for the next pass.
local function SetParked(m, park)
    local d = DB()
    if park then
        d.parked[m.key] = true
        SampleOn(m, false)
        m.hide()
        FadeContent(m)
    else
        d.parked[m.key] = nil
        UnfadeContent(m)
        ShowMovable(m)
        ApplyPreview(m)
    end
end

-- PREVIEWS (2026-11-10, Zac: "with the edit mode can we have the ability
-- to show previews or hide them and for each individual thing"). What is
-- drawn under a box - the real frame, or the sample a part shows while
-- Edit Mode is open (a HUD with every icon on) - is its preview. The top
-- bar's "Previews" button switches all of them (off: just the boxes), a
-- picked box's "Hide preview" / "Show preview" switches that one; both
-- are remembered. A hidden preview is the same fade a hidden frame gets,
-- with its box left up, so it can still be dragged. Parts that only show
-- a sample for the pass (ns.WatchEditPreviews) are told when the switch
-- for all changes.
local previewWatchers = {}
function ns.WatchEditPreviews(fn) previewWatchers[#previewWatchers + 1] = fn end
local function NotifyPreviews(on)
    for _, fn in ipairs(previewWatchers) do pcall(fn, on and true or false) end
end
local function HasPreview(m) return m.sample ~= nil or #ContentOf(m) > 0 end
-- SAMPLES (2026-12-02, Zac: "a bunch of empty boxes that dont show
-- previews of stuff"). A piece that draws nothing until it has something
-- to say (a timer with no fight, a list with nobody on it) shows a sample
-- of itself for the pass (its movable's sample(on)): asked when it comes
-- out, and put away when it is hidden here, its preview is switched off,
-- or the pass ends. Its box then turns see-through (UIF_Movers).
local sampled = {}           -- [key] = the movable showing its sample
local function RefreshBoxes(m)
    if ns.MoverRefit and MOVERS[m.key] then ns.MoverRefit(m.key) end
    local ok, list = pcall(m.frames or function() end)
    if ok and type(list) == "table" then
        for _, h in ipairs(list) do if Kit.IsDressed(h) then Kit.Refresh(h) end end
    end
end
local function SampleOn(m, on)
    if not m.sample then return end
    if on then
        if sampled[m.key] then return end
        sampled[m.key] = m
    else
        if not sampled[m.key] then return end
        sampled[m.key] = nil
    end
    local ok, err = pcall(m.sample, on and true or false)
    if not ok and geterrorhandler then geterrorhandler()(err) end
    RefreshBoxes(m)
end
local function SampleOffAll()
    local list = {}
    for _, m in pairs(sampled) do list[#list + 1] = m end
    for _, m in ipairs(list) do SampleOn(m, false) end
end
ns.EditSampled = function(key) return sampled[key] ~= nil end
PreviewHidden = function(m)
    local d = DB()
    return d.previews == false or d.noPreview[m.key] == true
end
-- PARTS (2026-11-11). One box can stand for several things with a sample
-- each - the unit frames' box holds the party's and the raid's samples -
-- and "for each individual thing" means each of those. A movable may list
-- them: previewParts = { { key = , label = , content = function } }. Each
-- gets its own "Hide ... / Show ..." on the picked box, remembered under
-- "<movable>:<part>"; the box's own Hide preview still hides all of it.
local function PartsOf(m)
    return type(m.previewParts) == "table" and m.previewParts or {}
end
local function PartKey(m, part) return m.key .. ":" .. tostring(part.key) end
local function PartFrames(part)
    local ok, list = pcall(part.content)
    if not (ok and type(list) == "table") then return {} end
    local out = {}
    for _, item in ipairs(list) do
        if type(item) == "table" and rawget(item, "union") then
            for _, f in ipairs(item.union) do out[#out + 1] = f end
        elseif item then
            out[#out + 1] = item
        end
    end
    return out
end
local function PartHidden(m, part)
    return DB().noPreview[PartKey(m, part)] == true
end
FadeHiddenParts = function(m)
    for _, part in ipairs(PartsOf(m)) do
        if PartHidden(m, part) then
            for _, f in ipairs(PartFrames(part)) do
                if f.SetAlpha and f.GetAlpha then
                    if faded[f] == nil then faded[f] = f:GetAlpha() or 1 end
                    f:SetAlpha(0)
                end
            end
        end
    end
end
-- A HIDDEN PREVIEW KEEPS ITS SHAPE (2026-12-05, Zac: "it needs to reflect
-- better when i have previews enabled or not ... the class huds when
-- preview is hidden its not fully reflective of what its actually going to
-- look like"). Hiding a preview used to put the piece's sample away, so its
-- box shrank to the bare holder: a row of twelve icons became a 26-wide
-- square. Now a hidden preview is the same piece, laid out the same, just
-- not drawn: the sample stays up and is faded with the rest, so the box
-- (a dark card with the piece's name) is exactly the room the piece takes,
-- and its sizes still change it. The one exception is a piece whose sample
-- draws outside its own frame (m.sampleSpills: the raid mods' test mode puts
-- things on nameplates and unit frames too): that sample is put away, as
-- before.
local function ApplyPreview(m)
    if IsParked(m.key) then SampleOn(m, false) return end      -- (hidden altogether: already faded)
    if IsGrey(m) or filtered[m.key] then SampleOn(m, false) return end
    if PreviewHidden(m) then
        SampleOn(m, not m.sampleSpills)
        FadeContent(m)
    else
        SampleOn(m, true)
        UnfadeContent(m)
        FadeHiddenParts(m)
    end
    RefreshBoxes(m)
end
local function SetPartPreview(m, part, on)
    DB().noPreview[PartKey(m, part)] = (not on) and true or nil
    ApplyPreview(m)
end
local function ApplyPreviews()
    for _, m in ipairs(current) do ApplyPreview(m) end
end
local function SetPreviews(on)
    DB().previews = on and true or false
    -- (the parts that lay themselves out for the pass - the class HUDs with
    -- every icon on - stay laid out: off only stops them being drawn)
    NotifyPreviews(true)
    ApplyPreviews()
end
local function SetPreview(m, on)
    DB().noPreview[m.key] = (not on) and true or nil
    ApplyPreview(m)
end
ns.EditPreviewsOn = function() return active and DB().previews ~= false end
-- the Previews switch, from outside (the button on the top bar does the same)
ns.SetEditPreviews = function(on)
    if active then SetPreviews(on and true or false) else DB().previews = on and true or false end
end

local BuildTop   -- forward: the bar across the top (built on first entry)
local LayoutTop  -- forward: what fits on it, measured (status, search box)
local Select     -- forward: pick a box, with its actions
local Exit       -- forward: the bar's OnHide calls it
local FillBar    -- forward: Show all / Hide all refill the list
local RefreshBar -- forward: the count, the undo button, the moved dots
local ScaleTo, ScaleStep -- forward: a picked box's own size
local SizeTo, SizeStep   -- forward: its other sizes (width, height ...)
local sizeBox            -- the rows for them, under the picked box's actions
local BuildSizeBox       -- forward: makes them
local posBox             -- X, Y and Center for the picked box (2026-12-02)
local BuildPosBox        -- forward: makes it
local SetLocked          -- forward: lock / unlock a box (2026-12-02)
local ClearGroup         -- forward: drop the boxes picked together (2026-12-02)
local LayoutsMenu        -- forward: the Layouts button's menu (2026-12-02)
local NamesOf            -- forward: keys -> "Combat timer, Loot feed" (2026-12-02)
local entryScreen          -- the pieces' one size when this pass opened

-- ============================================================
-- OUTLINES, GUIDES AND SNAPPING
-- ============================================================
--   OUTLINES  a one-pixel box round everything that can be moved, with a
--             tick at the middle of each side. A party or raid block gets
--             ONE box round the whole block. The box being dragged or
--             pointed at is white; the one a drag snapped to, green.
--   GUIDES    point at an element (or drag it) and six lines run the width
--             and height of the screen from its left edge, centre and
--             right edge, and its top, centre and bottom. A line turns
--             green the moment it lies on the same edge or centre of any
--             other element, or on the centre of the screen.
-- Nothing is anchored to anybody's frame - the boxes are placed from each
-- frame's rect, read every frame while Edit Mode is open (it cannot be
-- open in combat).
local guides, lines, readout, chip
local outlines, targets = {}, {}
local activeId
local GOOD = { 0.3, 1, 0.4 }
local SNAP = 8               -- UI units: how close counts as "on"
local snapState = {}         -- [handle] = the target it snapped to (or nil)
local picking                -- { kind = "attach" | "w" | "h", m = movable }
local underTarget            -- the target under the cursor this frame

-- left, right, top, bottom of a frame in UIParent units; nil when it is
-- not on screen
local function RectOf(f)
    if not (f and f.IsVisible and f:IsVisible() and f.GetRect) then return nil end
    local l, b, w, h = f:GetRect()
    if not (l and b and w and h) or w <= 0 or h <= 0 then return nil end
    local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return l * s, (l + w) * s, (b + h) * s, b * s
end

local function RectOfTarget(t)
    if not t.union then return RectOf(t.frame) end
    local l, r, top, b
    for _, f in ipairs(t.union) do
        local fl, fr, ft, fb = RectOf(f)
        if fl then
            if not l or fl < l then l = fl end
            if not r or fr > r then r = fr end
            if not top or ft > top then top = ft end
            if not b or fb < b then b = fb end
        end
    end
    return l, r, top, b
end

local function CollectTargets()
    wipe(targets)
    for _, m in ipairs(current) do
        if m.frames and not IsParked(m.key) and not filtered[m.key] and not IsGrey(m) then
            local ok, list = pcall(m.frames)
            if ok and type(list) == "table" then
                for _, item in ipairs(list) do
                    if type(item) == "table" and rawget(item, "union") then
                        -- a union is known by its first frame, so it is
                        -- the same target from one collection to the next
                        targets[#targets + 1] = { union = item.union, id = item.union[1], key = m.key }
                    elseif item then
                        targets[#targets + 1] = { frame = item, id = item, key = m.key }
                    end
                end
            end
        end
    end
end

-- the movable a drag handle belongs to
local function MovableOf(h)
    for _, t in ipairs(targets) do
        if t.frame == h then return byKey[t.key] end
    end
    for _, m in ipairs(current) do
        local ok, list = pcall(m.frames or function() end)
        if ok and type(list) == "table" then
            for _, f in ipairs(list) do if f == h then return m end end
        end
    end
    return nil
end

-- Kit.edit.snap: the dragged box's left / bottom (UIParent units), moved
-- onto the nearest edge or centre within SNAP on each axis
local function Snap(h, l, b, w, ht)
    snapState[h] = nil
    rawset(h, "_zSnapped", nil)
    if not DB().snap or (IsAltKeyDown and IsAltKeyDown()) then return l, b end
    local own = MovableOf(h)
    local skip = {}
    if own then
        skip[own.key] = true
        for _, k in ipairs(ES.FollowersOf(own.key)) do skip[k] = true end
    end
    local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local mx = { l, l + w / 2, l + w }
    local my = { b, b + ht / 2, b + ht }
    local bestX, bestY = SNAP + 0.001, SNAP + 0.001
    local dxBest, dyBest, tx, ty = 0, 0, nil, nil
    local function TryX(v, t)
        for i = 1, 3 do
            local d = v - mx[i]
            if math.abs(d) < bestX then bestX, dxBest, tx = math.abs(d), d, t end
        end
    end
    local function TryY(v, t)
        for i = 1, 3 do
            local d = v - my[i]
            if math.abs(d) < bestY then bestY, dyBest, ty = math.abs(d), d, t end
        end
    end
    -- the screen: edges and middle
    TryX(0, false) TryX(sw / 2, false) TryX(sw, false)
    TryY(0, false) TryY(sh / 2, false) TryY(sh, false)
    for _, t in ipairs(targets) do
        if t.frame ~= h and not skip[t.key] then
            local tl, tr, tt, tb = RectOfTarget(t)
            if tl then
                TryX(tl, t) TryX((tl + tr) / 2, t) TryX(tr, t)
                TryY(tb, t) TryY((tt + tb) / 2, t) TryY(tt, t)
            end
        end
    end
    if bestX <= SNAP then l = l + dxBest end
    if bestY <= SNAP then b = b + dyBest end
    local hit = (bestX <= SNAP and tx) or (bestY <= SNAP and ty) or nil
    if bestX <= SNAP or bestY <= SNAP then
        rawset(h, "_zSnapped", true)
        snapState[h] = hit or "screen"
    end
    return l, b
end

local function Outline(i)
    local o = outlines[i]
    if o then return o end
    o = CreateFrame("Frame", nil, guides)
    o.edges, o.ticks = {}, {}
    for n = 1, 4 do
        local e = o:CreateTexture(nil, "OVERLAY")
        e._zui_own = true
        e:SetTexture(FLAT)
        o.edges[n] = e
        local t = o:CreateTexture(nil, "OVERLAY")
        t._zui_own = true
        t:SetTexture(FLAT)
        o.ticks[n] = t
    end
    function o:Dress(px, r, g, b, a, thick)
        local w = px * (thick or 1)
        local top, bottom, left, right = self.edges[1], self.edges[2], self.edges[3], self.edges[4]
        top:ClearAllPoints() top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(w)
        bottom:ClearAllPoints() bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT") bottom:SetHeight(w)
        left:ClearAllPoints() left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT") left:SetWidth(w)
        right:ClearAllPoints() right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT") right:SetWidth(w)
        -- the middle of each side, as a short stroke across the edge
        local len = px * 7
        local tt, tb, tl, tr = self.ticks[1], self.ticks[2], self.ticks[3], self.ticks[4]
        tt:ClearAllPoints() tt:SetPoint("CENTER", self, "TOP", 0, 0) tt:SetSize(px, len)
        tb:ClearAllPoints() tb:SetPoint("CENTER", self, "BOTTOM", 0, 0) tb:SetSize(px, len)
        tl:ClearAllPoints() tl:SetPoint("CENTER", self, "LEFT", 0, 0) tl:SetSize(len, px)
        tr:ClearAllPoints() tr:SetPoint("CENTER", self, "RIGHT", 0, 0) tr:SetSize(len, px)
        for n = 1, 4 do
            self.edges[n]:SetVertexColor(r, g, b, a)
            self.ticks[n]:SetVertexColor(r, g, b, a)
        end
    end
    outlines[i] = o
    return o
end

local function LeftDown() return IsMouseButtonDown ~= nil and IsMouseButtonDown("LeftButton") and true or false end

local function Near(a, b, tol) return a and b and math.abs(a - b) <= tol end

-- the handle a drag is happening on (the kit's own drag), if any
local function Dragged()
    for h in pairs(snapState) do
        if rawget(h, "_zDragging") then return h end
    end
    return nil
end

local checkAcc = 0
local function GuideTick(_, dt)
    if next(faded) then KeepFaded() end
    guides._acc = (guides._acc or 1) + dt
    if guides._acc >= 0.5 then
        guides._acc = 0
        CollectTargets()
    end
    -- frames attached to a moving frame follow it, live
    ES.FollowAll()
    -- frames that drag themselves (unit frames, meter windows) and the
    -- list's own buttons are noticed here, between moves
    checkAcc = checkAcc + dt
    if checkAcc >= 0.25 and not LeftDown() then
        checkAcc = 0
        ES.Check()
    end
    local px = Px()
    -- "on" means on the same pixel: half a pixel either way, so green is
    -- exact and one pixel out is not
    local tol = px * 0.55
    local us = UIParent:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    mx, my = mx / us, my / us
    local a = Col("accent")
    local now = GetTime and GetTime() or 0

    -- place every box; find what the cursor is on (the smallest, so an
    -- element inside a bigger one can still be picked)
    local under, underArea, held
    local selected = Kit.selected
    local selT
    for i, t in ipairs(targets) do
        local l, r, top, b = RectOfTarget(t)
        t.l, t.r, t.t, t.b = l, r, top, b
        local o = Outline(i)
        if l then
            o:ClearAllPoints()
            o:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
            o:SetSize(r - l, top - b)
            o:Show()
            if t.id == activeId then held = t end
            if selected and t.frame == selected then selT = t end
            if mx >= l and mx <= r and my >= b and my <= top then
                local area = (r - l) * (top - b)
                if not underArea or area < underArea then under, underArea = t, area end
            end
        else
            o:Hide()
        end
    end
    for i = #targets + 1, #outlines do outlines[i]:Hide() end
    underTarget = under

    -- while the button is down the element being dragged keeps the guides,
    -- even if the cursor crosses something else on the way
    local active = (held and LeftDown()) and held or under
    if picking then active = nil end
    activeId = active and active.id or nil

    local dragging = Dragged()
    local snappedTo = dragging and snapState[dragging]
    local pulse = (focusUntil and now < focusUntil) and (0.5 + 0.5 * math.abs(math.sin(now * 6))) or nil
    for i, t in ipairs(targets) do
        if t.l then
            local o = outlines[i]
            if picking and t == under and t.key ~= picking.m.key then
                o:Dress(px, GOOD[1], GOOD[2], GOOD[3], 1, 2)
            elseif type(snappedTo) == "table" and t == snappedTo then
                o:Dress(px, GOOD[1], GOOD[2], GOOD[3], 1, 2)
            elseif pulse and focusKeys[t.key] then
                o:Dress(px, 1, 1, 1, pulse, 2)
            elseif t == active or t == selT then
                o:Dress(px, 1, 1, 1, 1)
            else
                o:Dress(px, a.r, a.g, a.b, 0.9)
            end
        end
    end

    -- the snap chip: what the dragged box landed on
    if dragging and snappedTo then
        local name = (snappedTo == "screen") and "the screen" or (byKey[snappedTo.key] and byKey[snappedTo.key].label) or ""
        chip.text:SetText("Snapped to " .. name)
        chip:SetWidth(chip.text:GetStringWidth() + 12)
        chip:ClearAllPoints()
        chip:SetPoint("LEFT", dragging, "RIGHT", 8, 0)
        chip:Show()
    else
        chip:Hide()
    end

    if not active then
        for n = 1, 6 do lines[n]:Hide() end
        readout:Hide()
        return
    end

    local l, r, top, b = active.l, active.r, active.t, active.b
    local cx, cy = (l + r) / 2, (top + b) / 2
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local vx = { l, cx, r }          -- the three vertical lines
    local hy = { top, cy, b }        -- the three horizontal lines
    local vOn, hOn = {}, {}
    for n = 1, 3 do
        if Near(vx[n], sw / 2, tol) then vOn[n] = true end
        if Near(hy[n], sh / 2, tol) then hOn[n] = true end
    end
    for _, t in ipairs(targets) do
        if t ~= active and t.l then
            local ox = { t.l, (t.l + t.r) / 2, t.r }
            local oy = { t.t, (t.t + t.b) / 2, t.b }
            for n = 1, 3 do
                for k = 1, 3 do
                    if Near(vx[n], ox[k], tol) then vOn[n] = true end
                    if Near(hy[n], oy[k], tol) then hOn[n] = true end
                end
            end
        end
    end
    for n = 1, 3 do
        local v, h = lines[n], lines[n + 3]
        v:ClearAllPoints()
        v:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", vx[n] - px / 2, 0)
        v:SetSize(px, sh)
        if vOn[n] then v:SetVertexColor(GOOD[1], GOOD[2], GOOD[3], 1)
        else v:SetVertexColor(a.r, a.g, a.b, 0.45) end
        v:Show()
        h:ClearAllPoints()
        h:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, hy[n] - px / 2)
        h:SetSize(sw, px)
        if hOn[n] then h:SetVertexColor(GOOD[1], GOOD[2], GOOD[3], 1)
        else h:SetVertexColor(a.r, a.g, a.b, 0.45) end
        h:Show()
    end

    -- a ZacUI handle shows its own readout (its spot in its own numbers,
    -- the same ones its settings show); this one is for everything else
    if active.frame and Kit.IsDressed(active.frame) then
        readout:Hide()
        return
    end
    -- offset of the element's centre from the centre of the screen, and
    -- its size, just above its top-left corner (below it at the screen top)
    readout:SetText(("%+d, %+d    %d x %d"):format(
        math.floor(cx - sw / 2 + 0.5), math.floor(cy - sh / 2 + 0.5),
        math.floor(r - l + 0.5), math.floor(top - b + 0.5)))
    readout:ClearAllPoints()
    if top + 16 < sh then
        readout:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, top + 3)
    else
        readout:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, b - 3)
    end
    readout:Show()
end

local function ShowGuides()
    if not guides then
        guides = CreateFrame("Frame", "ZacUIEditGuides", UIParent)
        guides:SetAllPoints(UIParent)
        -- above every element being placed, below the control box
        guides:SetFrameStrata("FULLSCREEN_DIALOG")
        guides:EnableMouse(false)
        lines = {}
        for n = 1, 6 do
            local t = guides:CreateTexture(nil, "BACKGROUND")
            t._zui_own = true
            t:SetTexture(FLAT)
            t:Hide()
            lines[n] = t
        end
        readout = UI.Font(guides, F.SMALL, { text = "", cat = "text", key = "normal" })
        readout:Hide()
        chip = CreateFrame("Frame", nil, guides)
        chip:SetHeight(16)
        UI.Fill(chip, "tooltip", "bg")
        chip.text = UI.Font(chip, F.SMALL, { text = "", cat = "text", key = "green" })
        chip.text:SetPoint("LEFT", 6, 0)
        chip:Hide()
        guides:SetScript("OnUpdate", GuideTick)
    end
    guides._acc = 1          -- collect on the first tick
    activeId = nil
    guides:Show()
end

local function HideGuides()
    if guides then guides:Hide() end
    wipe(targets)
    wipe(snapState)
    activeId = nil
    underTarget = nil
end

-- ============================================================
-- PICKING ANOTHER FRAME (Attach to... / Match width... / Match height...)
-- A click anywhere is caught; the element under the cursor (lit green)
-- is the one picked. Right-click or Escape gives up.
-- ============================================================
local catcher, banner

local function StopPick()
    picking = nil
    if catcher then catcher:Hide() end
    if banner then banner:Hide() end
    if top and top.hint then top.hint:SetShown(active) end
end

local PICK_TEXT = {
    attach = "Click the frame %s should follow.",
    w = "Click the frame whose width %s should take.",
    h = "Click the frame whose height %s should take.",
}

local function FinishPick()
    local p = picking
    local t = underTarget
    StopPick()
    if not (p and t) then return end
    local other = byKey[t.key]
    if not other or other.key == p.m.key then return end
    local ok, why
    if p.kind == "attach" then
        ok, why = ES.Attach(p.m.key, other)
        if ok then Print(p.m.label .. " now follows " .. other.label .. ".") end
    else
        ok, why = ES.Match(p.m, other, p.kind)
        if ok then ES.Check() end
    end
    if not ok and why then Print(p.m.label .. ": " .. why .. ".") end
    ES.Check()
    if RefreshBar then RefreshBar() end
end

local function StartPick(kind, m)
    if not catcher then
        catcher = CreateFrame("Frame", "ZacUIEditPick", UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN_DIALOG")
        catcher:SetFrameLevel(50)
        catcher:EnableMouse(true)
        catcher:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" then StopPick() else FinishPick() end
        end)
        banner = CreateFrame("Frame", nil, UIParent)
        banner:SetFrameStrata("TOOLTIP")
        banner:SetHeight(28)
        UI.Fill(banner, "tooltip", "bg")
        UI.Border(banner, "ui", "accent")
        -- (a fill is white until its box is painted)
        banner._zPaint = UI.PaintBox
        banner:_zPaint()
        banner.text = UI.Font(banner, F.LABEL, { text = "", cat = "text", key = "normal" })
        banner.text:SetPoint("CENTER", 0, 0)
        -- under the top bar, where the how-to line is (it steps aside
        -- while a frame is being picked), never on the bar's own text
        banner:SetPoint("TOP", UIParent, "TOP", 0, -50)
    end
    picking = { kind = kind, m = m }
    banner.text:SetText(PICK_TEXT[kind]:format(m.label) .. "  |cff999999Right-click or Escape: never mind.|r")
    banner:SetWidth((banner.text:GetStringWidth() or 300) + 28)
    if top and top.hint then top.hint:Hide() end
    catcher:Show()
    banner:Show()
end

-- ============================================================
-- SETTINGS LINK and THE MOVER'S MENU
-- ============================================================
-- (2026-12-04, Zac: "idk what to do about the settings menu staying open
-- in edit mode i dont really like it can we do something like with edit
-- mode open click for settings in closes edit mode opens settings then if
-- i close settings it opens edit mode again") The two are never up
-- together. A box's Settings: Edit Mode steps aside (everything kept, as
-- Save & Exit keeps it) and the settings window opens on the page that
-- styles the box, scrolled to its part (ns.OpenConfigAt, 2026-12-02).
-- Closing that window brings Edit Mode back with the same box picked, and
-- the trip is one pass: Undo, Redo and Cancel still reach what was done
-- before it (ES.Keep / ES.Resume). The same when the settings are opened
-- any other way while Edit Mode is up (/zui, the minimap button).
-- Not brought back: the window only folded to its badge, a fight (it
-- closed the window, and Edit Mode cannot open in one), Edit Mode opened
-- again by hand meanwhile.
local backTo            -- { key, kept, screen }: waiting for the settings window to close
local function StepAside(key)
    if not active then return end
    local back = { key = key, kept = ES.Keep and ES.Keep() or nil, screen = entryScreen }
    -- (the window is about to open on the box's page: not the one it was on)
    openPage, reopenConfig = nil, false
    Exit("save")
    backTo = back
end
-- The words a box's part of its page is found by: its own (opts.find),
-- else its name without what only Edit Mode's list needs ("Raid mods: ",
-- "Warrior HUD", a part's name in brackets) and with "&" said as the pages
-- say it.
local function SettingsWords(m)
    local reg = ns.MOVERS and ns.MOVERS[m.key]
    if m.find or (reg and reg.find) then return m.find or reg.find end
    local w = tostring(m.label or "")
    w = w:gsub("^Raid mods:%s*", ""):gsub("^Warrior HUD%s*%-?%s*", ""):gsub("%s*%b()%s*$", ""):gsub("%s&%s", " and ")
    return w
end
local ComeBack          -- forward: Edit Mode again (after Enter, below)
local function OpenSettings(m)
    local page = ES.PageFor(m)
    if not page then return end
    StepAside(m.key)
    if ns.OpenConfigAt then ns.OpenConfigAt(page, SettingsWords(m)) elseif ns.OpenConfig then ns.OpenConfig(page) end
    -- (the settings could not open - their folder missing or switched off:
    -- nothing to wait for, Edit Mode again)
    if backTo and not (ns.ConfigIsOpen and ns.ConfigIsOpen()) then ComeBack() end
end

-- Its own size (m.scale), set and noticed by the session (Undo, Cancel).
ScaleTo = function(m, v)
    if not (m and m.scale and m.scale.set) then return false end
    local ok, why = m.scale.set(v)
    if ok == false then
        if why then Print((m.label or m.key) .. ": " .. tostring(why)) end
        return false
    end
    ES.Check()
    RefreshBar()
    if acts and acts:IsShown() then acts:Fill() end
    return true
end
-- One step smaller (dir -1) or bigger (+1): to the next 5 %, Shift 1 %.
ScaleStep = function(m, dir)
    if not (m and m.scale and m.scale.get) then return false end
    local k = m.scale.get() or 1
    local step = (IsShiftKeyDown and IsShiftKeyDown()) and 1 or 5
    local pct = k * 100
    local to
    if dir > 0 then to = math.floor(pct / step + 1.0001) * step
    else to = math.ceil(pct / step - 1.0001) * step end
    return ScaleTo(m, to / 100)
end

-- A piece's other sizes (m.sizes): one of them to a value, and a step on
-- its own grid (Shift: its fine step). Noticed by the session like a move.
local function SizeList(m)
    if not (m and m.sizes) then return nil end
    local ok, list = pcall(m.sizes)
    return (ok and type(list) == "table" and #list > 0) and list or nil
end
SizeTo = function(m, i, v)
    local list = SizeList(m)
    local size = list and list[i]
    v = tonumber(v)
    if not (size and v) then return false end
    local ok, why
    if m.setSize then
        ok, why = m.setSize(i, v)
    else
        v = ns.MoverSizeClamp and ns.MoverSizeClamp(size, v) or v
        local done, a, b = pcall(size.set, v)
        if done then ok, why = a, b else ok, why = false, a end
        if ok == nil then ok = true end
    end
    if ok == false then
        if why then Print((m.label or m.key) .. ": " .. tostring(why)) end
        return false
    end
    ES.Check()
    RefreshBar()
    if acts and acts:IsShown() then acts:Fill() end
    return true
end
SizeStep = function(m, i, dir)
    local list = SizeList(m)
    local size = list and list[i]
    if not size then return false end
    local step = tonumber(size.step) or 1
    if IsShiftKeyDown and IsShiftKeyDown() then step = tonumber(size.fine) or step end
    local ok, cur = pcall(size.get)
    cur = ok and tonumber(cur) or 0
    local n = cur / step
    local to
    if dir > 0 then to = math.floor(n + 1.0001) * step else to = math.ceil(n - 1.0001) * step end
    return SizeTo(m, i, to)
end
local function SizeText(size, v)
    if size.unit == "%" then return math.floor(v * 100 + 0.5) .. "%" end
    return math.floor(v + 0.5) .. (size.unit and (" " .. size.unit) or "")
end

local function Menu(m, anchor)
    if not (m and UI.ContextMenu) then return false end
    local page = ES.PageFor(m)
    local link = ES.LinkOf(m.key)
    local items = { { text = m.label, isTitle = true } }
    items[#items + 1] = { text = "Open its settings", disabled = page == nil,
        tooltip = page == nil and "It has no settings page of its own." or nil,
        func = function() OpenSettings(m) end }
    if link then
        local to = byKey[link.to]
        items[#items + 1] = { text = "Detach from " .. (to and to.label or link.to),
            func = function() ES.Detach(m.key) ES.Check() RefreshBar() end }
    elseif m.follower then
        items[#items + 1] = { text = "Attach to...",
            tooltip = "Click another frame: this one then follows it wherever it goes.",
            func = function() StartPick("attach", m) end }
    else
        items[#items + 1] = { text = "Attach to...", disabled = true,
            tooltip = "This one keeps its spot in its own settings, so it cannot follow another frame." }
    end
    local canSize = m.size and m.size.set
    local sizeWhy = (not canSize) and "Its size comes from its own settings." or nil
    items[#items + 1] = { text = "Match width...", disabled = not canSize, tooltip = sizeWhy,
        func = function() StartPick("w", m) end }
    items[#items + 1] = { text = "Match height...", disabled = not canSize, tooltip = sizeWhy,
        func = function() StartPick("h", m) end }
    do
        local k = m.scale and m.scale.get and m.scale.get() or nil
        local pct = k and math.floor(k * 100 + 0.5) or 100
        items[#items + 1] = { text = k and ("Size: " .. pct .. "%  (back to 100%)") or "Size: its own settings",
            disabled = (k == nil) or pct == 100,
            tooltip = (k == nil) and "This one's size is set on its settings page."
                or "Smaller and Bigger are on the picked box. This puts it back to 100%; it stays where it is.",
            func = function() ScaleTo(m, 1) end }
    end
    local followers = ES.FollowersOf(m.key)
    if #followers > 0 then
        local names = {}
        for _, k in ipairs(followers) do names[#names + 1] = byKey[k] and byKey[k].label or k end
        items[#items + 1] = { text = (#followers == 1 and "1 frame follows it" or (#followers .. " frames follow it")),
            disabled = true, tooltip = table.concat(names, ", ") }
    end
    items[#items + 1] = { separator = true }
    local locked = DB().locked[m.key] == true
    items[#items + 1] = { text = locked and "Unlock" or "Lock",
        tooltip = locked and "Let it be dragged, nudged and reset again."
            or "Keep it where it is: it cannot be dragged, nudged or reset by accident. Remembered.",
        func = function() SetLocked(m, not locked) end }
    items[#items + 1] = { text = "Reset to its default spot", disabled = m.reset == nil or locked,
        tooltip = locked and "It is locked." or nil,
        func = function() if m.reset then m.reset(true) ES.Check() end end }
    items[#items + 1] = { text = "Hide while editing",
        func = function() SetParked(m, true) FillBar() end }
    -- (2026-11-11) its preview, and each thing in it with a sample of its
    -- own: here as well as on a picked box, because some frames (the unit
    -- frames) are picked through their own handles and never get that bar
    if HasPreview(m) and DB().previews ~= false and not IsParked(m.key) then
        if DB().noPreview[m.key] then
            items[#items + 1] = { text = "Show preview", func = function() SetPreview(m, true) end }
        else
            items[#items + 1] = { text = "Hide preview",
                tooltip = "What is under its box is not drawn while Edit Mode is open; the box stays. Remembered.",
                func = function() SetPreview(m, false) end }
            for _, part in ipairs(PartsOf(m)) do
                local label = tostring(part.label or part.key)
                if PartHidden(m, part) then
                    items[#items + 1] = { text = "Show " .. label, func = function() SetPartPreview(m, part, true) end }
                else
                    items[#items + 1] = { text = "Hide " .. label,
                        tooltip = "The " .. label .. " is not drawn while Edit Mode is open; the rest is. Remembered.",
                        func = function() SetPartPreview(m, part, false) end }
                end
            end
        end
    end
    UI.ContextMenu(items, anchor and { anchor = anchor } or nil)
    return true
end

-- ============================================================
-- CONTROL BOX
-- ============================================================
local W = 320
local ROW = 24

local function IconButton(parent, icon, tip, body, onClick)
    local b = UI.Button(parent, "", { width = 18, height = 18, size = F.SMALL, onClick = onClick })
    local t = b:CreateTexture(nil, "OVERLAY")
    t._zui_own = true
    t:SetSize(14, 14)
    t:SetPoint("CENTER", 0, 0)
    t:SetTexture(ICONS .. icon)
    local function Tint(on)
        local c = on and Col("accent") or ns.GetColor("text", "normal")
        t:SetVertexColor(c.r, c.g, c.b, 1)
    end
    Tint(false)
    b:HookScript("OnEnter", function() Tint(true) end)
    b:HookScript("OnLeave", function() Tint(false) end)
    UI.Tooltip(b, tip, body)
    return b
end

local function ShowTip(owner, title, body)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local t, c = ns.GetColor("tooltip", "title"), ns.GetColor("tooltip", "body")
    GameTooltip:AddLine(title, t.r, t.g, t.b)
    if body then GameTooltip:AddLine(body, c.r, c.g, c.b, true) end
    GameTooltip:Show()
end

local function ApplyFilter()
    for _, m in ipairs(current) do
        local want = Matches(m)
        if not want and not filtered[m.key] then
            filtered[m.key] = true
            if not IsParked(m.key) then m.hide() end
            -- (2026-12-02) out of the list: its sample goes too
            ApplyPreview(m)
        elseif want and filtered[m.key] then
            filtered[m.key] = nil
            if not IsParked(m.key) then ShowMovable(m) end
            -- (back in the list: its sample comes back)
            ApplyPreview(m)
        end
    end
    if guides then guides._acc = 1 end
end

-- THE SEARCH (2026-11-10). Both boxes (the top bar's and the panel's)
-- come here. The top bar's used to pass its text to the panel's box and
-- rely on that box's own change handler, which a text set by code does
-- not fire; and every key refilled the whole list, making a new tick box
-- for every row. Now: one function, applied a beat after the last key.
local filterSerial = 0
local function SetFilter(text, now)
    local t = (tostring(text or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
    filterSerial = filterSerial + 1
    local mine = filterSerial
    local function Apply()
        if mine ~= filterSerial or not active then return end
        if t == filterText then return end
        filterText = t
        ApplyFilter()
        FillBar()
    end
    if now or not (C_Timer and C_Timer.After) then Apply() else C_Timer.After(0.12, Apply) end
end

local function BuildBar()
    -- (2026-11-08) the popup shell (UIF_Dialogs UI.Popup), its margin the
    -- bar's own so the title lines up with the list
    bar = UI.Popup("ZacUIEditModeBar", W, 200, "Frames", { pad = M.CARD_PAD })
    bar:SetFrameStrata("TOOLTIP")
    bar:SetClampedToScreen(true)
    bar._zOnMoved = function()
        local point, _, _, x, y = bar:GetPoint(1)
        local d = DB()
        d.barPoint, d.barX, d.barY = point, x, y
    end
    local pad = M.CARD_PAD
    local iw = W - 2 * pad

    -- how many frames this pass has moved, beside the close
    bar.count = UI.Font(bar.titleBar or bar, F.SMALL, { text = "", cat = "text", key = "gray" })
    if bar.closeButton then
        bar.count:SetPoint("RIGHT", bar.closeButton, "LEFT", -6, 0)
    else
        bar.count:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -34, -10)
    end

    local desc = UI.Font(bar, F.DESC, {
        text = "Drag to place. Shift keeps one direction, Alt places freely. "
            .. "Right-click a frame for more.",
        cat = "text", key = "gray", width = iw })
    desc:SetPoint("TOPLEFT", bar, "TOPLEFT", pad, -bar.headerHeight)
    bar.desc = desc

    -- the filter: hides every element whose name lacks what is typed
    bar.filter = UI.EditBox(bar, { width = iw, hint = "Find a frame...", onChange = function(text)
        SetFilter(text, true)
    end })
    bar.filter:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -8)

    local d = DB()
    bar.snap = UI.Checkbox(bar, "Snap to frames", d.snap, function(v)
        DB().snap = v and true or false
    end)
    bar.snap:SetPoint("TOPLEFT", bar.filter, "BOTTOMLEFT", 0, -8)
    UI.Tooltip(bar.snap, "Snap to frames",
        "A dragged frame's edges and centre snap to the nearest other frame's, and to the middle and edges "
            .. "of the screen. Hold Alt while dragging to place one freely.")
    bar.grid = UI.Checkbox(bar, "Grid", d.grid, function(v)
        DB().grid = v and true or false
        PaintOverlay()
    end)
    bar.grid:SetPoint("TOPLEFT", bar.filter, "BOTTOMLEFT", 150, -8)

    bar.dim = UI.Slider(bar, { width = iw, min = 0, max = 90,
        step = 5, value = d.dim, label = "Dim the world",
        format = function(v) return v .. "%" end,
        onChange = function(v)
            DB().dim = v
            PaintOverlay()
        end })
    bar.dim:SetPoint("TOPLEFT", bar.snap, "BOTTOMLEFT", 0, -8)

    -- The element list scrolls. A class HUD alone is seven rows and the
    -- bars, meter windows and tooltip add more; the box has a ceiling and
    -- the list scrolls inside it.
    bar.rows = {}
    bar.scroll, bar.list, bar.scrollBar = UI.ScrollArea(bar)
    bar.scroll:SetPoint("TOPLEFT", bar.dim, "BOTTOMLEFT", 0, -6)
    bar.scrollBar:SetPoint("TOPLEFT", bar.scroll, "TOPRIGHT", 4, 0)
    bar.scrollBar:SetPoint("BOTTOMLEFT", bar.scroll, "BOTTOMRIGHT", 4, 0)

    local half = math.floor((iw - 6) / 2)
    local third = math.floor((iw - 12) / 3)
    bar.cancel = UI.Button(bar, "Cancel", { width = half,
        tooltip = "Put back every frame moved since Edit Mode opened, and leave.",
        onClick = function() Exit("cancel") end })
    bar.save = UI.Button(bar, "Save & Exit", { width = iw - half - 6,
        tooltip = "Keep everything where it is now, and leave. (The X and Escape do the same.)",
        onClick = function() Exit("save") end })
    bar.save:SetActive(true)
    bar.cancel:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", pad, pad)
    bar.save:SetPoint("LEFT", bar.cancel, "RIGHT", 6, 0)

    bar.undo = UI.Button(bar, "Undo  Ctrl+Z", { width = third, height = M.BUTTON_H, size = F.SMALL,
        tooltip = "Put back the last move.",
        onClick = function() ES.Undo() RefreshBar() end })
    bar.showHide = UI.Button(bar, "Hide all", { width = third, height = M.BUTTON_H, size = F.SMALL,
        onClick = function()
            local anyShown = false
            for _, m in ipairs(current) do
                if not IsParked(m.key) and not IsGrey(m) then anyShown = true break end
            end
            for _, m in ipairs(current) do
                if not IsGrey(m) then
                    if anyShown and not IsParked(m.key) then SetParked(m, true)
                    elseif not anyShown and IsParked(m.key) then SetParked(m, false) end
                end
            end
            FillBar()
        end })
    UI.Tooltip(bar.showHide, "Hide all / Show all",
        "Every frame out of the way while you place the rest, or all of them back.")
    bar.resetAll = UI.Button(bar, "Reset all", { width = iw - 2 * third - 12, height = M.BUTTON_H, size = F.SMALL,
        tooltip = "Every frame back to its default spot. Cancel or Ctrl+Z puts them back.",
        onClick = function()
            for _, m in ipairs(current) do
                if m.reset and not IsGrey(m) then m.reset(true) end
            end
            ES.Check()
            Print("every frame back to its default spot (Ctrl+Z or Cancel puts them back).")
        end })
    bar.undo:SetPoint("BOTTOMLEFT", bar.cancel, "TOPLEFT", 0, 6)
    bar.showHide:SetPoint("LEFT", bar.undo, "RIGHT", 6, 0)
    bar.resetAll:SetPoint("LEFT", bar.showHide, "RIGHT", 6, 0)

    bar.rule = bar:CreateTexture(nil, "ARTWORK")
    bar.rule._zui_own = true
    bar.rule:SetTexture(FLAT)
    bar.rule:SetHeight(1) if ZacUI and ZacUI.Pixel then ZacUI.Pixel.Edge(bar.rule, "TOP") end
    bar.rule:SetPoint("BOTTOMLEFT", bar.undo, "TOPLEFT", -pad + 1, 8)
    bar.rule:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
    local bc = ns.GetColor("ui", "border")
    bar.rule:SetVertexColor(bc.r, bc.g, bc.b, 1)

    -- (2026-11-09) the panel is the element list now: closing it only
    -- closes it. The top bar's buttons and Escape leave Edit Mode.
    bar:HookScript("OnHide", function() if RefreshBar then RefreshBar() end end)

    -- what the top bar does is not shown twice: the filter, the two
    -- toggles, Undo, Cancel and Save & Exit stay built (the top bar and
    -- the tests drive them) and out of sight
    bar.desc:SetText("Untick a frame to hide it while you place the rest. The buttons beside a name reset it "
        .. "or open its settings.")
    for _, w in ipairs({ bar.filter, bar.snap, bar.grid, bar.undo, bar.cancel, bar.save }) do w:Hide() end
    bar.dim:ClearAllPoints()
    bar.dim:SetPoint("TOPLEFT", bar.desc, "BOTTOMLEFT", 0, -8)
    -- (2026-11-19, Zac: "i want sizing and stuff in both the addons moveui
    -- as well") the one size for the pieces on the screen, here too: the
    -- same number as the Movers page's "Size on screen" (ns.Screen). Each
    -- piece's own size is on its picked box. Cancel puts this back.
    if ns.Screen and ns.Screen.Set then
        local S = ns.Screen
        bar.size = UI.Slider(bar, { width = iw, min = math.floor(S.MIN * 100 + 0.5), max = math.floor(S.MAX * 100 + 0.5),
            step = 5, value = math.floor(S.Scale() * 100 + 0.5), label = "Size of the pieces on screen",
            format = function(v) return v .. "%" end,
            onChange = function(v)
                S.Set(v / 100)
                -- (the boxes follow their pieces)
                if ns.MoverRefitAll then ns.MoverRefitAll() end
                if acts and acts:IsShown() then acts:Fill() end
            end })
        bar.size:SetPoint("TOPLEFT", bar.dim, "BOTTOMLEFT", 0, -8)
        UI.Tooltip(bar.size, "Size of the pieces on screen",
            "The class HUD, the trackers, timers, alerts and consumable bars, all together. A piece's own size "
                .. "is on its box when you click it (Smaller / Bigger). The unit frames, the action bars and the "
                .. "meter have their own sizes.")
        bar.scroll:ClearAllPoints()
        bar.scroll:SetPoint("TOPLEFT", bar.size, "BOTTOMLEFT", 0, -6)
    end
    bar.showHide:ClearAllPoints()
    bar.showHide:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", pad, pad)
    bar.resetAll:ClearAllPoints()
    bar.resetAll:SetPoint("LEFT", bar.showHide, "RIGHT", 6, 0)
    bar.rule:ClearAllPoints()
    bar.rule:SetPoint("BOTTOMLEFT", bar.showHide, "TOPLEFT", -pad + 1, 8)
    bar.rule:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
end

local function NewRow(i)
    local row = CreateFrame("Frame", nil, bar.list)
    row:SetHeight(ROW)
    row:EnableMouse(true)
    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl._zui_own = true
    row.hl:SetPoint("TOPLEFT", -4, 0)
    row.hl:SetPoint("BOTTOMRIGHT", 0, 0)
    row.hl:SetTexture(FLAT)
    row.hl:Hide()
    row.reset = IconButton(row, "reset", "Reset", "Back to its default spot.", nil)
    row.reset:SetPoint("RIGHT", 0, 0)
    row.cog = IconButton(row, "settings", "Open its settings", "Edit Mode steps aside and the page that styles it opens at the part about this frame. Closing the settings brings Edit Mode back.", nil)
    row.cog:SetPoint("RIGHT", row.reset, "LEFT", -4, 0)
    row.dot = row:CreateTexture(nil, "ARTWORK")
    row.dot._zui_own = true
    row.dot:SetTexture(FLAT)
    row.dot:SetSize(5, 5)
    row.grey = UI.Font(row, F.LABEL, { text = "", cat = "text", key = "disabled" })
    row.grey:SetPoint("LEFT", M.CHECK + 7, 0)
    row.tag = UI.Font(row, F.SMALL, { text = "", cat = "text", key = "disabled" })
    row.tag:SetPoint("LEFT", row.grey, "RIGHT", 6, 0)
    row.box = row:CreateTexture(nil, "ARTWORK")
    row.box._zui_own = true
    row.box:SetTexture(FLAT)
    row.box:SetSize(M.CHECK, M.CHECK)
    row.box:SetPoint("LEFT", 0, 0)
    local bg = ns.GetColor("checkbox", "bg")
    row.box:SetVertexColor(bg.r, bg.g, bg.b, 0.6)
    row:SetScript("OnEnter", function(self)
        if self.why then ShowTip(self, self.movable and self.movable.label or "", self.why) end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and self.movable and not self.why then Menu(self.movable) end
    end)
    bar.rows[i] = row
    return row
end

local function PaintRow(row)
    local m = row.movable
    if not m then return end
    local moved = ES.Moved(m.key)
    row.dot:SetShown(moved and not row.why)
    if moved then
        local a = Col("accent")
        row.dot:SetVertexColor(a.r, a.g, a.b, 1)
    end
    local focus = focusKeys[m.key] and true or false
    row.hl:SetShown(focus)
    if focus then
        local c = ns.GetColor("button", "hover")
        row.hl:SetVertexColor(c.r, c.g, c.b, 1)
    end
end

local function BarHeight(listH)
    local descH = math.max(12, (bar.desc and bar.desc:GetStringHeight()) or 24)
    -- (the hidden filter, toggles and second button row take no room)
    -- (the size slider under "Dim the world": its row and the gap over it)
    local sizeH = bar.size and (8 + 30) or 0
    return bar.headerHeight + descH + 8 + 30 + sizeH + 6 + listH
        + 8 + 9 + M.BUTTON_H + M.CARD_PAD
end

FillBar = function()
    local d = DB()
    local y = 0
    local iw = W - 2 * M.CARD_PAD
    local shown = {}
    for _, m in ipairs(current) do
        if Matches(m) then shown[#shown + 1] = m end
    end
    -- (2026-11-10) what can be placed comes first; what cannot (switched
    -- off, Blizzard's own, not on this version) follows under a heading,
    -- so the list reads top to bottom as "these you can move"
    local firstGrey
    do
        local live, grey = {}, {}
        for _, m in ipairs(shown) do
            if StateOf(m) then grey[#grey + 1] = m else live[#live + 1] = m end
        end
        if #grey > 0 then firstGrey = #live + 1 end
        shown = live
        for _, m in ipairs(grey) do shown[#shown + 1] = m end
    end
    if firstGrey and not bar.offHead then
        bar.offHead = UI.Font(bar.list, F.SMALL, { text = "Can't be placed right now  (hover a name for why)",
            cat = "text", key = "disabled" })
    end
    if bar.offHead then bar.offHead:SetShown(firstGrey ~= nil) end
    for i, m in ipairs(shown) do
        if i == firstGrey then
            bar.offHead:ClearAllPoints()
            bar.offHead:SetPoint("BOTTOMLEFT", bar.list, "TOPLEFT", 0, -(y + ROW) + 5)
            y = y + ROW
        end
        local row = bar.rows[i] or NewRow(i)
        row.movable = m
        -- (2026-11-10) one tick box per row for the row's life: its
        -- callback reads the row's movable when clicked. It was rebuilt
        -- on every refill, a new frame each time for every row (frames
        -- are never given back), which is what made the search crawl.
        local tag, why = StateOf(m)
        row.why = tag and why or nil
        -- a frame pushed off the screen says so (its Reset brings it back)
        local off = not tag and m.offscreen and m.offscreen()
        if tag then
            -- greyed: no tick, no buttons; hovering says why
            row.grey:SetText(m.label)
            row.tag:SetText(tag)
            row.grey:Show() row.tag:Show() row.box:Show()
            row.cog:Hide() row.reset:Hide()
            if row.check then row.check:Hide() end
            row.dot:ClearAllPoints()
        else
            row.grey:Hide() row.tag:Hide() row.box:Hide()
            local label = m.label .. (off and " |cffff9933(off screen)|r" or "")
                .. (ES.LinkOf(m.key) and " |cff999999(attached)|r" or "")
            if not row.check then
                row.check = UI.Checkbox(row, label, true, function(v)
                    local mv = row.movable
                    if mv then SetParked(mv, not v) end
                end)
                row.check:SetPoint("LEFT")
            end
            row.check._zText:SetText(label)
            row.check:SetChecked(not IsParked(m.key))
            local textW = row.check._zText and row.check._zText:GetStringWidth() or 0
            row.check:SetWidth(M.CHECK + 7 + math.max(10, textW))
            row.check:Show()
            row.dot:ClearAllPoints()
            row.dot:SetPoint("LEFT", row, "LEFT", M.CHECK + 7 + textW + 6, 0)
            row.reset:SetScript("OnClick", function()
                if m.reset then m.reset(true) ES.Check() RefreshBar() end
            end)
            row.reset:SetShown(m.reset ~= nil)
            row.cog:SetScript("OnClick", function() OpenSettings(m) end)
            row.cog:SetShown(ES.PageFor(m) ~= nil)
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", bar.list, "TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", bar.list, "RIGHT", 0, 0)
        row._zY = y
        PaintRow(row)
        y = y + ROW
        row:Show()
    end
    for i = #shown + 1, #bar.rows do
        bar.rows[i]:Hide()
        bar.rows[i].movable = nil
    end

    -- the list gets what the screen allows, up to a ceiling; past that
    -- it scrolls, and the scrollbar takes its width from the rows
    local fixed = BarHeight(0)
    local room = (UIParent:GetHeight() or 768) - 80 - fixed
    local listH = math.max(ROW, math.min(math.max(y, ROW), room, 14 * ROW))
    local scrolls = y > listH + 1
    local listW = iw - (scrolls and (M.SCROLL_W + 4) or 0)
    bar.scroll:SetSize(listW, listH)
    bar.list:SetSize(listW, math.max(1, y))
    bar.scroll:Recalculate(y)
    if not scrolls then bar.scrollBar:SetValue(0) end
    bar._rowCount = #shown

    bar:SetHeight(fixed + listH)

    bar:ClearAllPoints()
    if d.barPoint then
        bar:SetPoint(d.barPoint, UIParent, d.barPoint, d.barX or 0, d.barY or 0)
    else
        -- top left, under the top bar: the middle of the screen is where
        -- the HUD is placed
        bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -60)
    end
    RefreshBar()
end

RefreshBar = function()
    if not bar then return end
    local n = ES.MovedCount()
    bar.count:SetText(n == 0 and "" or (n == 1 and "1 moved" or (n .. " moved")))
    bar.undo:SetDisabled(not ES.CanUndo())
    local anyShown = false
    for _, m in ipairs(current) do
        if not IsParked(m.key) and not IsGrey(m) then anyShown = true break end
    end
    bar.showHide:SetLabel(anyShown and "Hide all" or "Show all")
    if top then
        local live = 0
        for _, m in ipairs(current) do
            if not IsGrey(m) and not (IsRaidMod(m) and not DB().showRaidMods) then live = live + 1 end
        end
        -- the status line, long and short (LayoutTop takes what fits)
        if n > 0 then
            top._status = { n .. (n == 1 and " frame moved" or " frames moved"), n .. " moved" }
        else
            top._status = { live .. (live == 1 and " frame" or " frames"), "" }
        end
        top.undo:SetDisabled(not ES.CanUndo())
        top.redo:SetDisabled(not ES.CanRedo())
        -- (what the two would do, named)
        UI.Tooltip(top.undo, "Undo  (Ctrl+Z)", ES.CanUndo() and ("Put back: " .. NamesOf(ES.PeekUndo())) or "Nothing to put back yet.")
        UI.Tooltip(top.redo, "Redo  (Ctrl+Y)", ES.CanRedo() and ("Do again: " .. NamesOf(ES.PeekRedo())) or "Nothing to do again.")
        top.coords:SetActive(DB().coords == true)
        top.grid:SetActive(DB().grid and true or false)
        top.snap:SetActive(DB().snap and true or false)
        if top.prev then top.prev:SetActive(DB().previews ~= false) end
        top.list:SetActive(bar:IsShown() and true or false)
        local anyRM = false
        for _, m in ipairs(current) do if IsRaidMod(m) then anyRM = true break end end
        top.rm:SetShown(anyRM)
        top.rm:SetActive(DB().showRaidMods and true or false)
        LayoutTop()
    end
    if acts and acts:IsShown() and acts.Fill then acts:Fill() end
    for _, row in ipairs(bar.rows) do
        if row:IsShown() and row.movable then PaintRow(row) end
    end
end

-- the list scrolled so a row is in view
local function ScrollTo(key)
    for i, row in ipairs(bar.rows) do
        if row:IsShown() and row.movable and row.movable.key == key then
            local top = (i - 1) * ROW
            if row._zY then top = row._zY end
            local h = bar.scroll:GetHeight() or 0
            local _, max = bar.scrollBar:GetMinMaxValues()
            local v = math.max(0, math.min(max or 0, top - h / 2 + ROW / 2))
            bar.scrollBar:SetValue(v)
            return
        end
    end
end

-- ============================================================
-- THE TOP BAR (2026-11-09)
-- One strip at the top of the screen: what Edit Mode is, how many
-- elements and how many moved, the filter, Grid, Snap, the Elements
-- panel, Undo, Cancel, Save & Exit.
-- ============================================================
local TOP_H = 44
local HINT_H = 22
local FILTER_MIN, FILTER_MAX = 120, 240
local HINT_TEXT = "Drag a box to move it.     Arrows nudge (Shift: 10).     Double-click: its settings.     "
    .. "Ctrl+click: pick several.     Alt+click: the box underneath.     Ctrl+Z / Ctrl+Y: undo / redo.     Escape saves."

-- What fits, from what the texts measure (2026-11-10). Right to left:
-- Save & Exit, Cancel, Undo | Frames, Raid mods (only when there are
-- any), Snap, Grid | the search box. Left: the title and a status line.
-- The search box gets what is left between the two, between FILTER_MIN
-- and FILTER_MAX. When that is too little the status line shortens, then
-- goes; then the search box goes. Nothing is ever laid over anything.
LayoutTop = function()
    if not top then return end
    local width = top:GetWidth() or 640
    local x = 12
    local function Put(b, gap)
        b:ClearAllPoints()
        b:SetPoint("RIGHT", top, "RIGHT", -x, 0)
        x = x + (b:GetWidth() or 0) + gap
    end
    Put(top.save, 6) Put(top.cancel, 6) Put(top.redo, 4) Put(top.undo, 16)
    Put(top.list, 6) Put(top.layouts, 6)
    if top.rm:IsShown() then Put(top.rm, 6) end
    Put(top.snap, 6) Put(top.grid, 6) Put(top.prev, 6) Put(top.coords, 16)
    local left = 14 + 3 + 9 + math.ceil(top.title:GetStringWidth() or 80)
    local st = top._status or { "", "" }
    local tries = { { st[1], true }, { st[2], true }, { "", true }, { st[2], false }, { "", false } }
    for _, t in ipairs(tries) do
        local status, withFilter = t[1], t[2]
        local sw = 0
        if status ~= "" then
            top.count:SetText(status)
            sw = 10 + math.ceil(top.count:GetStringWidth() or (#status * 6))
        end
        local room = width - x - left - sw - 16
        if room >= (withFilter and FILTER_MIN or 0) then
            top.count:SetText(status)
            top.count:SetShown(status ~= "")
            top.filter:SetShown(withFilter)
            if withFilter then
                top.filter:SetWidth(math.min(FILTER_MAX, room))
                top.filter:ClearAllPoints()
                top.filter:SetPoint("RIGHT", top, "RIGHT", -x, 0)
            end
            top._layout = { status = status, filter = withFilter, room = room }
            return
        end
    end
    top.count:SetText("")
    top.count:Hide()
    top.filter:Hide()
    top._layout = { status = "", filter = false, room = 0 }
end

BuildTop = function()
    top = CreateFrame("Frame", "ZacUIEditModeTop", UIParent)
    top:SetFrameStrata("TOOLTIP")
    top:SetHeight(TOP_H)
    local sw = UIParent:GetWidth() or 1024
    top:SetWidth(math.max(640, math.min(1040, sw - 40)))
    top:SetPoint("TOP", UIParent, "TOP", 0, 0)
    top:EnableMouse(true)
    UI.Fill(top, "ui", "windowBg", 0.97)
    UI.Border(top, "ui", "border")
    -- (2026-11-10, Zac: "moveui header is white and no texture") a fill
    -- is white until its box is painted
    top._zPaint = UI.PaintBox
    top:_zPaint()
    top:Hide()

    local tick = top:CreateTexture(nil, "ARTWORK")
    tick._zui_own = true
    tick:SetTexture(FLAT)
    tick:SetSize(3, 20)
    tick:SetPoint("LEFT", top, "LEFT", 14, 0)
    local a = Col("accent")
    tick:SetVertexColor(a.r, a.g, a.b, 1)
    top.title = UI.Font(top, F.TITLE, { text = "Edit Mode", cat = "text", key = "normal" })
    top.title:SetPoint("LEFT", tick, "RIGHT", 9, 0)
    -- the status line: how many frames moved in this pass (LayoutTop
    -- shortens or drops it when the bar is narrow)
    top.count = UI.Font(top, F.SMALL, { text = "", cat = "text", key = "gray" })
    top.count:SetPoint("LEFT", top.title, "RIGHT", 10, -1)
    top.count:SetWordWrap(false)

    local function Btn(label, w, tip, body, fn)
        local b = UI.Button(top, label, { width = w, height = 24, size = F.LABEL, onClick = fn })
        if tip then UI.Tooltip(b, tip, body) end
        return b
    end
    top.save = Btn("Save & Exit", 96, "Save & Exit",
        "Keep everything where it is now, and leave. (Escape does the same.)", function() Exit("save") end)
    top.save:SetActive(true)
    top.cancel = Btn("Cancel", 64, "Cancel",
        "Put back every frame moved since Edit Mode opened, and leave.", function() Exit("cancel") end)
    top.undo = Btn("Undo", 56, "Undo  (Ctrl+Z)", "Put back the last move.", function() ES.Undo() RefreshBar() end)
    top.redo = Btn("Redo", 56, "Redo  (Ctrl+Y)", "Do again what Undo took back.", function() ES.Redo() RefreshBar() end)
    top.layouts = Btn("Layouts", 70, "Layouts",
        "Save where everything is under a name, and put it all back in one click later: a raid layout, a "
            .. "solo one, one for streaming. Loading one is a single Ctrl+Z.", function(self) LayoutsMenu(self or top.layouts) end)
    top.coords = Btn("Numbers", 70, "Numbers",
        "Every box shows where it is, not just the one you picked.", function()
            local d = DB()
            d.coords = (not d.coords) or nil
            CollectTargets()
            for _, t in ipairs(targets) do
                if t.frame and Kit.IsDressed(t.frame) then Kit.UpdateReadout(t.frame) end
            end
            RefreshBar()
        end)
    top.list = Btn("Frames", 66, "Frames",
        "The list of everything that can be moved: untick one to hide it while you place the rest, "
            .. "reset one or all of them, open a frame's settings, dim the world.", function()
            if bar:IsShown() then bar:Hide() else UI.OpenWindow(bar) end
            RefreshBar()
        end)
    top.snap = Btn("Snap", 52, "Snap to frames",
        "A dragged frame's edges and centre snap to the nearest other frame's, and to the middle and edges "
            .. "of the screen. Hold Alt while dragging to place one freely.", function()
            local d = DB()
            d.snap = not d.snap
            bar.snap:SetChecked(d.snap)
            RefreshBar()
        end)
    top.rm = Btn("Raid mods", 78, "Raid mods",
        "The raid mods' own boxes (timers, warnings, icons, lists): out of the way until you ask for them, "
            .. "so the rest is easier to place.", function()
            local d = DB()
            d.showRaidMods = not d.showRaidMods
            ApplyFilter()
            FillBar()
        end)
    top.prev = Btn("Previews", 72, "Previews",
        "What is under the boxes: the real frames, and the samples drawn while Edit Mode is open (a HUD with "
            .. "every icon on). Off stops drawing them and leaves the boxes, each still the size and shape of "
            .. "its frame. One frame's own can be switched from its actions.", function()
            SetPreviews(DB().previews == false)
            if Kit.selected then Select(Kit.selected) end
            RefreshBar()
        end)
    top.grid = Btn("Grid", 52, "Grid", "The grid under everything, one pixel wide.", function()
        local d = DB()
        d.grid = not d.grid
        bar.grid:SetChecked(d.grid)
        PaintOverlay()
        RefreshBar()
    end)

    top.filter = UI.EditBox(top, { width = FILTER_MIN, hint = "Find a frame...", onChange = function(text)
        local t = tostring(text or "")
        -- (the panel's hidden box keeps the same text; the filtering is
        -- done here, a beat after the last key)
        if bar and bar.filter and bar.filter.editBox and bar.filter.editBox:GetText() ~= t then
            bar.filter:SetText(t)
        end
        SetFilter(t)
    end })

    -- HOW TO USE IT, in one line under the bar. It steps aside for the
    -- "click another frame" prompt while one is being picked.
    local hint = CreateFrame("Frame", "ZacUIEditModeHint", top)
    hint:SetFrameStrata("TOOLTIP")
    hint:SetHeight(HINT_H)
    hint:EnableMouse(false)
    UI.Fill(hint, "ui", "windowBg", 0.80)
    hint._zPaint = UI.PaintBox
    hint:_zPaint()
    hint.text = UI.Font(hint, F.SMALL, { text = HINT_TEXT, cat = "text", key = "gray" })
    hint.text:SetPoint("CENTER", 0, 0)
    hint.text:SetWordWrap(false)
    hint:SetPoint("TOP", top, "BOTTOM", 0, 0)
    -- as wide as its text, never wider than the bar (a short version
    -- when even that is too much)
    local tw = math.ceil(hint.text:GetStringWidth() or 560) + 28
    if tw > top:GetWidth() then
        hint.text:SetText("Drag to move.   Double-click: settings.   Ctrl+click: several.   Alt+click: underneath.   Ctrl+Z / Y.   Escape saves.")
        tw = math.min(top:GetWidth(), math.ceil(hint.text:GetStringWidth() or 400) + 28)
    end
    hint:SetWidth(tw)
    top.hint = hint

    LayoutTop()
end

-- ============================================================
-- THE PICKED BOX'S ACTIONS (2026-11-09)
-- Click a box and what can be done with it is written on it (under it
-- when the box is too small): attach / detach, match width, match
-- height, reset, its settings, hide. The same things the right-click
-- menu holds, with nothing to go looking for.
-- ============================================================
local function ActsFor(m)
    local link = ES.LinkOf(m.key)
    local canSize = m.size and m.size.set and true or false
    local out = {}
    -- (2026-12-02) locked: it says so first, and nothing here moves it
    local locked = DB().locked[m.key] == true
    if locked then
        out[#out + 1] = { "Unlock", true, function() SetLocked(m, false) end,
            "Let it be dragged, nudged and reset again." }
        if ES.PageFor(m) ~= nil then
            out[#out + 1] = { "Settings", true, function() OpenSettings(m) end,
                "Edit Mode steps aside and the page that styles it opens at the part about this frame. Closing the settings brings Edit Mode back." }
        end
        out[#out + 1] = { "Hide", true, function() SetParked(m, true) FillBar() end,
            "Out of the way while you place the rest. The Frames button on the top bar brings it back." }
        return out
    end
    -- (2026-11-10) only what can be done with this frame, the common
    -- things first; what it cannot do (and why) is in its right-click menu
    if m.reset ~= nil then
        out[#out + 1] = { "Reset", true, function() if m.reset then m.reset(true) ES.Check() RefreshBar() end end,
            "Back to its default spot. Ctrl+Z puts it back." }
    end
    out[#out + 1] = { "Lock", true, function() SetLocked(m, true) end,
        "Keep it where it is: it cannot be dragged, nudged or reset by accident until you unlock it. Remembered." }
    if ES.PageFor(m) ~= nil then
        out[#out + 1] = { "Settings", true, function() OpenSettings(m) end,
            "Edit Mode steps aside and the page that styles it opens at the part about this frame. Closing the settings brings Edit Mode back." }
    end
    out[#out + 1] = { "Hide", true, function() SetParked(m, true) FillBar() end,
        "Out of the way while you place the rest. The Frames button on the top bar brings it back." }
    if HasPreview(m) and DB().previews ~= false then
        if DB().noPreview[m.key] then
            out[#out + 1] = { "Show preview", true, function() SetPreview(m, true) Select(Kit.selected) end,
                "Draw what is under this box again." }
        else
            out[#out + 1] = { "Hide preview", true, function() SetPreview(m, false) Select(Kit.selected) end,
                "Just this frame's box: what is under it is not drawn while Edit Mode is open. Remembered." }
            -- each thing in the box that has a sample of its own
            for _, part in ipairs(PartsOf(m)) do
                local label = tostring(part.label or part.key)
                if PartHidden(m, part) then
                    out[#out + 1] = { "Show " .. label, true, function() SetPartPreview(m, part, true) Select(Kit.selected) end,
                        "Draw the " .. label .. " again." }
                else
                    out[#out + 1] = { "Hide " .. label, true, function() SetPartPreview(m, part, false) Select(Kit.selected) end,
                        "The " .. label .. " is not drawn while Edit Mode is open; the rest of the box is. Remembered." }
                end
            end
        end
    end
    if link then
        out[#out + 1] = { "Detach", true, function() ES.Detach(m.key) ES.Check() RefreshBar() end,
            "It stops following the frame it is attached to." }
    elseif m.follower then
        out[#out + 1] = { "Attach to", true, function() StartPick("attach", m) end,
            "Click another frame: this one then follows it wherever it goes." }
    end
    if canSize then
        out[#out + 1] = { "Match width", true, function() StartPick("w", m) end,
            "Click the frame whose width this one should take." }
        out[#out + 1] = { "Match height", true, function() StartPick("h", m) end,
            "Click the frame whose height this one should take." }
    end
    -- (2026-11-19) its own size, where it has one: Smaller, what it is
    -- now (a click: back to 100 %), Bigger
    if m.scale and m.scale.get then
        local k = m.scale.get() or 1
        local lo, hi = 0.5, 2
        if m.scale.limits then
            local a, b = m.scale.limits()
            lo, hi = a or lo, b or hi
        end
        local pct = math.floor(k * 100 + 0.5)
        out[#out + 1] = { "Smaller", k > lo + 0.001, function() ScaleStep(m, -1) end,
            "5% smaller (hold Shift: 1%). It stays where it is. Ctrl+Z puts it back." }
        out[#out + 1] = { pct .. "%", pct ~= 100, function() ScaleTo(m, 1) end,
            "This one's own size. Click: back to 100%." }
        out[#out + 1] = { "Bigger", k < hi - 0.001, function() ScaleStep(m, 1) end,
            "5% bigger (hold Shift: 1%). It stays where it is. Ctrl+Z puts it back." }
    end
    return out
end

local function BuildActs()
    acts = CreateFrame("Frame", "ZacUIEditModeActs", UIParent)
    acts:SetFrameStrata("FULLSCREEN_DIALOG")
    acts:SetHeight(18)
    acts:EnableMouse(true)
    UI.Fill(acts, "ui", "windowBg", 0.92)
    acts._zPaint = UI.PaintBox
    acts:_zPaint()
    acts.items, acts.rules = {}, {}
    acts:Hide()
    local function Item(i)
        local b = acts.items[i]
        if b then return b end
        b = CreateFrame("Button", nil, acts)
        b:SetHeight(18)
        b.text = UI.Font(b, F.SMALL, { text = "", cat = "text", key = "gold" })
        b.text:SetPoint("CENTER", 0, 0)
        b:SetScript("OnEnter", function(self)
            self.hot = true
            acts:Tint(self)
            if self.tip then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                local t, c = ns.GetColor("tooltip", "title"), ns.GetColor("tooltip", "body")
                GameTooltip:AddLine(self.text:GetText() or "", t.r, t.g, t.b)
                GameTooltip:AddLine(self.tip, c.r, c.g, c.b, true)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self) self.hot = nil acts:Tint(self) GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) if self.on and self.fn then self.fn() end end)
        local r = acts:CreateTexture(nil, "ARTWORK")
        r._zui_own = true
        r:SetTexture(FLAT)
        r:SetSize(1, 10)
        acts.rules[i] = r
        acts.items[i] = b
        return b
    end
    function acts:Tint(b)
        local c
        if not b.on then c = ns.GetColor("text", "disabled")
        elseif b.hot then c = ns.GetColor("text", "normal")
        else c = Col("accent") end
        b.text:SetTextColor(c.r, c.g, c.b, 1)
    end
    function acts:Fill()
        local h = self.h
        local m = h and MovableOf(h)
        if not (m and h:IsShown()) then self:Hide() return end
        local list = ActsFor(m)
        local x = 6
        local bc = ns.GetColor("text", "disabled")
        for i, it in ipairs(list) do
            local b = Item(i)
            b.text:SetText(it[1])
            b.on, b.fn, b.tip = it[2], it[3], it[4]
            local w = math.floor((b.text:GetStringWidth() or 40) + 12.5)
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("LEFT", self, "LEFT", x, 0)
            b:Show()
            self:Tint(b)
            local r = self.rules[i]
            r:ClearAllPoints()
            r:SetPoint("LEFT", self, "LEFT", x - 1, 0)
            r:SetVertexColor(bc.r, bc.g, bc.b, 0.6)
            r:SetShown(i > 1)
            x = x + w
        end
        for i = #list + 1, #self.items do self.items[i]:Hide() self.rules[i]:Hide() end
        self:SetWidth(x + 6)
        -- on the box, under its name, when there is room; else under the
        -- box (above it at the bottom of the screen)
        self:ClearAllPoints()
        local bw, bh = h:GetWidth() or 0, h:GetHeight() or 0
        local follows = rawget(h, "_zFollows")
        if bw >= x + 16 and bh >= (follows and 62 or 50) then
            self:SetPoint("TOP", h, "CENTER", 0, follows and -18 or -8)
            self._zFill:Hide()
        else
            self._zFill:Show()
            -- WHERE IT COVERS THE LEAST (2026-12-05, Zac, a picture: a HUD's
            -- thin swing bar picked, and its actions, X / Y and three size
            -- rows lay over the cooldown grid under it). It always went under
            -- the box. Now the four sides are weighed - under, over, right,
            -- left - by how much of the other boxes each would cover, and the
            -- clearest that fits the screen is taken; under it when all are
            -- the same.
            local rows = SizeList(m)
            local hasPos = ns.MoverXY and MOVERS[m.key] and ns.MoverXY(m.key) and not DB().locked[m.key]
            local stackH = 18 + (hasPos and 28 or 0) + (rows and (8 + #rows * 18) or 0)
            local stackW = x + 6
            local side, dx, dy = "under", 0, 0
            local l, b, w, ht = h:GetLeft(), h:GetBottom(), h:GetWidth(), h:GetHeight()
            if l and b and Kit.BoxRects then
                local us = UIParent:GetEffectiveScale() or 1
                local k = (h:GetEffectiveScale() or us) / (us > 0 and us or 1)
                l, b, w, ht = l * k, b * k, w * k, ht * k
                local sw, sh = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768
                local others = Kit.BoxRects(h)
                local mid = l + w / 2
                local spots = {
                    { "under", mid - stackW / 2, b - 16 - stackH },
                    { "over",  mid - stackW / 2, b + ht + 18 },
                    { "right", l + w + 12, b + ht - stackH },
                    { "left",  l - 12 - stackW, b + ht - stackH },
                }
                local bestCost
                for i, sp in ipairs(spots) do
                    local rl, rb = sp[2], sp[3]
                    -- (slid along the box's edge to stay on the screen)
                    local sx, sy = 0, 0
                    if i <= 2 then sx = math.max(0, math.min(sw - stackW, rl)) - rl
                    else sy = math.max(0, math.min(sh - stackH, rb)) - rb end
                    rl, rb = rl + sx, rb + sy
                    -- (a thumb on the scale for the usual side: another is
                    -- taken only when it is clearer by a good part of the strip)
                    local cost = (i - 1) * 0.08 * stackW * stackH
                    -- (off the screen: the part that would be lost counts double)
                    local lost = math.max(0, -rl) + math.max(0, rl + stackW - sw)
                    local lostV = math.max(0, -rb) + math.max(0, rb + stackH - sh)
                    cost = cost + (lost * stackH + lostV * stackW) * 2
                    for _, o in ipairs(others) do
                        local ow = math.min(rl + stackW, o.l + o.w) - math.max(rl, o.l)
                        local oh = math.min(rb + stackH, o.b + o.h) - math.max(rb, o.b)
                        if ow > 0 and oh > 0 then cost = cost + ow * oh end
                    end
                    if not bestCost or cost < bestCost then bestCost, side, dx, dy = cost, sp[1], sx / k, sy / k end
                end
            elseif (h:GetBottom() or 100) < 40 then
                side = "over"
            end
            self.side, self.slideX, self.slideY = side, dx, dy
            if side == "over" then
                self:SetPoint("BOTTOM", h, "TOP", dx, 18)
            elseif side == "right" then
                self:SetPoint("TOPLEFT", h, "TOPRIGHT", 12, dy)
            elseif side == "left" then
                self:SetPoint("TOPRIGHT", h, "TOPLEFT", -12, dy)
            else
                self:SetPoint("TOP", h, "BOTTOM", dx, -16)
            end
        end
        self:Show()
        -- (where it is, typed: X, Y and Center - a piece of the registry)
        if ns.MoverXY and MOVERS[m.key] and ns.MoverXY(m.key) and not DB().locked[m.key] then
            if not posBox then BuildPosBox() end
            posBox:Fill(h)
        elseif posBox then
            posBox:Hide()
        end
        -- (its other sizes, a row each)
        if SizeList(m) then
            if not sizeBox then BuildSizeBox() end
            sizeBox:Fill(h)
        elseif sizeBox then
            sizeBox:Hide()
        end
    end
    acts:HookScript("OnHide", function()
        if sizeBox then sizeBox:Hide() end
        if posBox then posBox:Hide() end
    end)
    -- the box went (hidden, filtered, another picked): so do its actions
    acts:SetScript("OnUpdate", function(self, dt)
        self._acc = (self._acc or 0) + dt
        if self._acc < 0.15 then return end
        self._acc = 0
        local h = self.h
        if not (active and h and Kit.selected == h and h:IsShown()) or picking then self:Hide() end
    end)
end

-- ============================================================
-- THE PICKED BOX'S SIZES (2026-11-19)
-- Under the actions: a row for each size the piece has beside its scale -
-- "Width  -  316 px  +". The minus and plus step on the size's own grid
-- (Shift: finer); a click on the value puts its default back when it has
-- one. Each is the same setting the piece's own page shows.
-- ============================================================
local SIZE_ROW = 18
BuildSizeBox = function()
    sizeBox = CreateFrame("Frame", "ZacUIEditModeSizes", UIParent)
    sizeBox:SetFrameStrata("FULLSCREEN_DIALOG")
    sizeBox:EnableMouse(true)
    UI.Fill(sizeBox, "ui", "windowBg", 0.92)
    sizeBox._zPaint = UI.PaintBox
    sizeBox:_zPaint()
    sizeBox.rows = {}
    sizeBox:Hide()
    local function Tint(b)
        local c
        if not b.on then c = ns.GetColor("text", "disabled")
        elseif b.hot then c = ns.GetColor("text", "normal")
        else c = Col("accent") end
        b.text:SetTextColor(c.r, c.g, c.b, 1)
    end
    local function Btn(parent, tipFn, onClick)
        local b = CreateFrame("Button", nil, parent)
        b:SetHeight(SIZE_ROW)
        b.text = UI.Font(b, F.SMALL, { text = "", cat = "text", key = "gold" })
        b.text:SetPoint("CENTER", 0, 0)
        b.on = true
        b:SetScript("OnEnter", function(self)
            self.hot = true
            Tint(self)
            local title, body = tipFn(self)
            if title then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                local t, c = ns.GetColor("tooltip", "title"), ns.GetColor("tooltip", "body")
                GameTooltip:AddLine(title, t.r, t.g, t.b)
                if body then GameTooltip:AddLine(body, c.r, c.g, c.b, true) end
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self) self.hot = nil Tint(self) GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) if self.on then onClick(self) end end)
        b.Tint = Tint
        return b
    end
    local function Row(i)
        local row = sizeBox.rows[i]
        if row then return row end
        row = CreateFrame("Frame", nil, sizeBox)
        row:SetHeight(SIZE_ROW)
        row.label = UI.Font(row, F.SMALL, { text = "", cat = "text", key = "gray" })
        row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
        local function M() return sizeBox.picked and MovableOf(sizeBox.picked) end
        local function Size()
            local list = SizeList(M())
            return list and list[i]
        end
        local function StepText(size)
            local step = tonumber(size.step) or 1
            if size.unit == "%" then return math.floor(step * 100 + 0.5) .. "%" end
            return step .. (size.unit and (" " .. size.unit) or "")
        end
        row.minus = Btn(row, function()
            local size = Size()
            if size then return "Smaller", StepText(size) .. " less (hold Shift for a finer step). Ctrl+Z puts it back." end
        end, function() SizeStep(M(), i, -1) end)
        row.value = Btn(row, function()
            local size = Size()
            if not size then return nil end
            local body = size.tip or "The same number its settings page has."
            if size.def ~= nil then body = body .. " Click: back to " .. SizeText(size, size.def) .. "." end
            return size.label, body
        end, function()
            local size = Size()
            if size and size.def ~= nil then SizeTo(M(), i, size.def) end
        end)
        row.plus = Btn(row, function()
            local size = Size()
            if size then return "Bigger", StepText(size) .. " more (hold Shift for a finer step). Ctrl+Z puts it back." end
        end, function() SizeStep(M(), i, 1) end)
        row.minus.text:SetText("-")
        row.plus.text:SetText("+")
        row.minus:SetWidth(20)
        row.plus:SetWidth(20)
        row.value:SetWidth(62)
        sizeBox.rows[i] = row
        return row
    end
    -- h: the picked box; under (or over) the actions strip
    function sizeBox:Fill(h)
        self.picked = h
        local m = h and MovableOf(h)
        local list = m and SizeList(m)
        if not (list and acts and acts:IsShown()) then self:Hide() return end
        local labelW = 0
        for i, size in ipairs(list) do
            local row = Row(i)
            row.label:SetText(tostring(size.label or ""))
            local w = math.ceil(row.label:GetStringWidth() or 40)
            if w > labelW then labelW = w end
        end
        local width = 8 + labelW + 8 + 20 + 62 + 20 + 6
        for i, size in ipairs(list) do
            local row = Row(i)
            local ok, cur = pcall(size.get)
            cur = ok and tonumber(cur) or 0
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -3 - (i - 1) * SIZE_ROW)
            row:SetWidth(width - 14)
            row.minus:ClearAllPoints()
            row.minus:SetPoint("LEFT", row, "LEFT", labelW + 8, 0)
            row.value:ClearAllPoints()
            row.value:SetPoint("LEFT", row.minus, "RIGHT", 0, 0)
            row.plus:ClearAllPoints()
            row.plus:SetPoint("LEFT", row.value, "RIGHT", 0, 0)
            row.value.text:SetText(SizeText(size, cur))
            row.minus.on = not (tonumber(size.min) and cur <= size.min + 0.0005)
            row.plus.on = not (tonumber(size.max) and cur >= size.max - 0.0005)
            row.value.on = size.def ~= nil and math.abs(cur - size.def) >= 0.0005
            row.minus:Tint() row.value:Tint() row.plus:Tint()
            row:Show()
        end
        for i = #list + 1, #self.rows do self.rows[i]:Hide() end
        self:SetSize(width, 6 + #list * SIZE_ROW)
        self:ClearAllPoints()
        -- (the strip sits over the box when the box is at the screen's
        -- bottom: the rows go over the strip then)
        local over = select(1, acts:GetPoint(1)) == "BOTTOM"
        local under = (posBox and posBox:IsShown()) and posBox or acts
        if over then self:SetPoint("BOTTOM", under, "TOP", 0, 2)
        else self:SetPoint("TOP", under, "BOTTOM", 0, -2) end
        self:Show()
    end
end

-- ============================================================
-- THE PICKED BOX'S POSITION, TYPED (2026-12-02, Zac: "take the good
-- stuff" from EllesmereUI's and NaowhForever's editors)
-- Under the actions: "X [ 120 ]  Y [ -45 ]  Center". A number typed and
-- Enter moves the box there (Escape leaves it as it was); Center puts it
-- across the middle of the screen at the same height. The numbers are the
-- piece's own (its box's readout); each move is one Ctrl+Z.
-- ============================================================
BuildPosBox = function()
    posBox = CreateFrame("Frame", "ZacUIEditModePos", UIParent)
    posBox:SetFrameStrata("FULLSCREEN_DIALOG")
    posBox:EnableMouse(true)
    UI.Fill(posBox, "ui", "windowBg", 0.92)
    posBox._zPaint = UI.PaintBox
    posBox:_zPaint()
    posBox:SetHeight(26)
    posBox:Hide()
    local function Key() local m = posBox.picked and MovableOf(posBox.picked) return m and m.key end
    local function Field(label, axis)
        local l = UI.Font(posBox, F.SMALL, { text = label, cat = "text", key = "gray" })
        local box = UI.EditBox(posBox, { width = 58, height = 18, onEnter = function(text)
            local key = Key()
            local v = tonumber(text)
            if key and v then
                if axis == "x" then ns.MoverMoveTo(key, v, nil) else ns.MoverMoveTo(key, nil, v) end
                RefreshBar()
            end
            posBox:Fill(posBox.picked)
        end })
        local eb = box.editBox
        if eb then
            -- (Escape: back to where it is, nothing moved)
            eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() posBox:Fill(posBox.picked) end)
            -- (Tab: to the other field)
            eb:SetScript("OnTabPressed", function(self)
                local other = (axis == "x") and posBox.y or posBox.x
                if other and other.editBox then other.editBox:SetFocus() end
            end)
        end
        return l, box
    end
    posBox.xl, posBox.x = Field("X", "x")
    posBox.yl, posBox.y = Field("Y", "y")
    posBox.xl:SetPoint("LEFT", posBox, "LEFT", 8, 0)
    posBox.x:SetPoint("LEFT", posBox.xl, "RIGHT", 4, 0)
    posBox.yl:SetPoint("LEFT", posBox.x, "RIGHT", 8, 0)
    posBox.y:SetPoint("LEFT", posBox.yl, "RIGHT", 4, 0)
    local c = CreateFrame("Button", nil, posBox)
    c:SetHeight(18)
    c.text = UI.Font(c, F.SMALL, { text = "Center", cat = "text", key = "gold" })
    c.text:SetPoint("CENTER", 0, 0)
    c:SetWidth(math.floor((c.text:GetStringWidth() or 40) + 14.5))
    c:SetPoint("LEFT", posBox.y, "RIGHT", 6, 0)
    local function Tint(hot)
        local col = hot and ns.GetColor("text", "normal") or Col("accent")
        c.text:SetTextColor(col.r, col.g, col.b, 1)
    end
    Tint(false)
    c:SetScript("OnEnter", function(self)
        Tint(true)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        local t, b = ns.GetColor("tooltip", "title"), ns.GetColor("tooltip", "body")
        GameTooltip:AddLine("Center", t.r, t.g, t.b)
        GameTooltip:AddLine("Across the middle of the screen, at the same height. Ctrl+Z puts it back.", b.r, b.g, b.b, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() Tint(false) GameTooltip:Hide() end)
    c:SetScript("OnClick", function()
        local key = Key()
        if key then ns.MoverCenterX(key) RefreshBar() end
        posBox:Fill(posBox.picked)
    end)
    posBox.center = c
    posBox:SetWidth(8 + 10 + 4 + 58 + 8 + 10 + 4 + 58 + 6 + c:GetWidth() + 8)
    -- h: the picked box; its numbers now, unless one is being typed
    function posBox:Fill(h)
        self.picked = h
        local m = h and MovableOf(h)
        local _, x, y
        if m and ns.MoverXY then _, x, y = ns.MoverXY(m.key) end
        if not (x and acts and acts:IsShown()) then self:Hide() return end
        for _, pair in ipairs({ { self.x, x }, { self.y, y } }) do
            local eb = pair[1].editBox
            if eb and not eb:HasFocus() then eb:SetText(tostring(pair[2])) end
        end
        self:ClearAllPoints()
        local over = select(1, acts:GetPoint(1)) == "BOTTOM"
        if over then self:SetPoint("BOTTOM", acts, "TOP", 0, 2)
        else self:SetPoint("TOP", acts, "BOTTOM", 0, -2) end
        self:Show()
    end
    -- (the numbers follow a drag or a nudge; 0.2 s, only while it is up)
    posBox:SetScript("OnUpdate", function(self, dt)
        self._acc = (self._acc or 0) + dt
        if self._acc < 0.2 then return end
        self._acc = 0
        if self.picked then self:Fill(self.picked) end
    end)
end

Select = function(h)
    Kit.Select(h)
    if not active then return end
    if not acts then BuildActs() end
    acts.h = h
    if h then acts:Fill() else acts:Hide() end
end

-- ============================================================
-- NAMES, LOCKS (2026-12-02)
-- ============================================================
NamesOf = function(keys)
    local names = {}
    for i, key in ipairs(keys or {}) do
        if i > 3 then names[#names + 1] = "and " .. (#keys - 3) .. " more" break end
        if key == "_links" then names[#names + 1] = "what follows what"
        else names[#names + 1] = (byKey[key] and byKey[key].label) or tostring(key) end
    end
    return #names > 0 and table.concat(names, ", ") or "a move"
end

-- every box of a movable, repainted (its name says "locked")
local function RefreshBoxesOf(m)
    local ok, list = pcall(m.frames or function() end)
    if ok and type(list) == "table" then
        for _, h in ipairs(list) do
            if type(h) == "table" and Kit.IsDressed(h) then Kit.Refresh(h) end
        end
    end
end

SetLocked = function(m, on)
    if not m then return end
    DB().locked[m.key] = on and true or nil
    RefreshBoxesOf(m)
    if acts and acts:IsShown() and acts.Fill then acts:Fill() end
    if posBox and on then posBox:Hide() end
    RefreshBar()
end

-- ============================================================
-- LAYOUTS (2026-12-02): the top bar's Layouts button
-- ============================================================
local function Ask(title, text, default, onAccept)
    if not UI.Prompt then return end
    -- (the shared dialogs sit over Edit Mode's boxes already: FULLSCREEN_DIALOG)
    local w = UI.Prompt({ title = title, text = text, default = default, onAccept = onAccept })
    if w and w.Raise then w:Raise() end
end
local function Sure(text, onAccept)
    if not UI.Confirm then onAccept() return end
    local w = UI.Confirm({ title = "Layouts", text = text, onAccept = onAccept })
    if w and w.Raise then w:Raise() end
end

local function SaveAs(name, over)
    name = ES.CleanLayoutName(name)
    if name == "" then Print("A layout needs a name.") return end
    local function Do()
        local ok, n = ES.SaveLayout(name)
        if ok then Print("Layout \"" .. name .. "\" saved (" .. tostring(n) .. " frames).")
        else Print("Layout not saved: " .. tostring(n) .. ".") end
    end
    if ES.HasLayout(name) and not over then
        Sure("There is already a layout called \"" .. name .. "\". Save over it?", Do)
    else
        Do()
    end
end

LayoutsMenu = function(anchor)
    if not UI.ContextMenu then return end
    local names = ES.LayoutNames()
    local items = { { text = "Layouts", isTitle = true } }
    if #names == 0 then
        items[#items + 1] = { text = "No layouts yet", disabled = true,
            tooltip = "Place everything the way you like it, then \"Save as a new layout\"." }
    end
    for _, name in ipairs(names) do
        items[#items + 1] = { text = name, tooltip = "Put every frame where this layout has it. Ctrl+Z puts them back.",
            func = function()
                local n, why = ES.LoadLayout(name)
                if n == false then Print("Layout not loaded: " .. tostring(why) .. ".") return end
                Print(n == 0 and ("\"" .. name .. "\": everything is already there.")
                    or ("\"" .. name .. "\" loaded: " .. n .. (n == 1 and " frame moved." or " frames moved.")))
                if Kit.selected then Select(Kit.selected) end
                RefreshBar()
            end }
    end
    items[#items + 1] = { separator = true }
    items[#items + 1] = { text = "Save as a new layout...", func = function()
        Ask("Save as a new layout", "A name for where everything is now:", "Layout " .. (#names + 1),
            function(text) SaveAs(text, false) end)
    end }
    if #names > 0 then
        local over, ren, del = {}, {}, {}
        for _, name in ipairs(names) do
            over[#over + 1] = { text = name, func = function() SaveAs(name, true) end }
            ren[#ren + 1] = { text = name, func = function()
                Ask("Rename layout", "A new name for \"" .. name .. "\":", name, function(text)
                    local ok, why = ES.RenameLayout(name, text)
                    if not ok then Print("Not renamed: " .. tostring(why) .. ".") end
                end)
            end }
            del[#del + 1] = { text = name, func = function()
                Sure("Delete the layout \"" .. name .. "\"? Your frames stay where they are.", function()
                    ES.DeleteLayout(name)
                end)
            end }
        end
        items[#items + 1] = { text = "Save over", children = over,
            tooltip = "Replace a layout with where everything is now." }
        items[#items + 1] = { text = "Rename", children = ren }
        items[#items + 1] = { text = "Delete", children = del }
    end
    UI.ContextMenu(items, anchor and { anchor = anchor } or nil)
end

-- ============================================================
-- SEVERAL BOXES AT ONCE (2026-12-02, from NaowhForever's HUD Editor)
-- Ctrl+click boxes to pick them together. Dragging one of them moves them
-- all. The bar under the top bar lines them up on the first one picked
-- (left, centre, right, top, middle, bottom), spaces them evenly, gives
-- them the first one's width or height, and locks or unlocks them all.
-- Every one of these is one Ctrl+Z. Only ZacUI's own boxes take part
-- (their spots are in the mover registry); a locked one stays put.
-- ============================================================
local group, groupOrder = {}, {}
local groupBar
local groupDrag             -- { h, l, b }: a grouped box being dragged

local function GroupKey(h)
    local m = MovableOf(h)
    if m and MOVERS[m.key] and ns.MoverProxy and ns.MoverProxy(m.key) == h then return m.key, m end
    return nil
end

local function GroupList()
    local out = {}
    for _, h in ipairs(groupOrder) do
        if group[h] and h:IsShown() then
            local key, m = GroupKey(h)
            if key then out[#out + 1] = { h = h, key = key, m = m } end
        end
    end
    return out
end

local function RepaintGroup(list)
    for _, h in ipairs(list) do if Kit.IsDressed(h) then Kit.Refresh(h) end end
end

local FillGroupBar   -- forward

ClearGroup = function()
    if #groupOrder == 0 then return end
    local was = groupOrder
    wipe(group)
    groupOrder = {}
    groupDrag = nil
    RepaintGroup(was)
    if groupBar then groupBar:Hide() end
end

local function GroupAdd(h)
    if group[h] then return end
    group[h] = true
    groupOrder[#groupOrder + 1] = h
end
local function GroupRemove(h)
    if not group[h] then return end
    group[h] = nil
    for i = #groupOrder, 1, -1 do if groupOrder[i] == h then table.remove(groupOrder, i) end end
end

local function GroupClick(h)
    if not active then return false end
    if not GroupKey(h) then
        Print("Only ZacUI's own boxes can be picked together; this one moves on its own.")
        return true
    end
    -- the box picked before the first Ctrl+click joins too
    local sel = Kit.selected
    if #groupOrder == 0 and sel and sel ~= h and GroupKey(sel) then GroupAdd(sel) end
    if group[h] then GroupRemove(h) else GroupAdd(h) end
    local list = GroupList()
    if #list <= 1 then
        local only = list[1] and list[1].h
        ClearGroup()
        if only then Select(only) else Select(nil) end
        return true
    end
    Select(nil)
    RepaintGroup(groupOrder)
    RepaintGroup({ h })
    FillGroupBar()
    return true
end

-- each box moved by (dx, dy) UI units, locked ones left; -> how many
local function ShiftGroup(list, fn)
    local n = 0
    for _, it in ipairs(list) do
        if not DB().locked[it.key] then
            local dx, dy = fn(it)
            if (dx and math.abs(dx) > 0.01) or (dy and math.abs(dy) > 0.01) then
                if ns.MoverShift(it.key, dx or 0, dy or 0) then n = n + 1 end
            end
        end
    end
    ES.Check()
    RepaintGroup(groupOrder)
    RefreshBar()
    return n
end

local function RectsOf(list)
    for _, it in ipairs(list) do
        local l, b, r, t = ES.Rect(it.h)
        it.l, it.b, it.r, it.t = l, b, r, t
    end
    local ok = {}
    for _, it in ipairs(list) do if it.l then ok[#ok + 1] = it end end
    return ok
end

local function Align(how)
    local list = RectsOf(GroupList())
    if #list < 2 then return end
    local first = list[1]
    local cx, cy = (first.l + first.r) / 2, (first.b + first.t) / 2
    ShiftGroup(list, function(it)
        if it == first then return 0, 0 end
        if how == "left" then return first.l - it.l, 0
        elseif how == "right" then return first.r - it.r, 0
        elseif how == "center" then return cx - (it.l + it.r) / 2, 0
        elseif how == "top" then return 0, first.t - it.t
        elseif how == "bottom" then return 0, first.b - it.b
        else return 0, cy - (it.b + it.t) / 2 end
    end)
end

-- the same gap between each; the two outermost stay
local function Space(axis)
    local list = RectsOf(GroupList())
    if #list < 3 then
        Print("Pick three or more boxes to space them evenly.")
        return
    end
    local lo = axis == "x" and "l" or "b"
    local hi = axis == "x" and "r" or "t"
    table.sort(list, function(a, b) return (a[lo] + a[hi]) < (b[lo] + b[hi]) end)
    local total = list[#list][hi] - list[1][lo]
    local used = 0
    for _, it in ipairs(list) do used = used + (it[hi] - it[lo]) end
    local gap = (total - used) / (#list - 1)
    local at = list[1][hi] + gap
    local want = {}
    for i = 2, #list - 1 do
        want[list[i]] = at
        at = at + (list[i][hi] - list[i][lo]) + gap
    end
    ShiftGroup(list, function(it)
        local w = want[it]
        if not w then return 0, 0 end
        if axis == "x" then return w - it.l, 0 end
        return 0, w - it.b
    end)
end

local function SameSize(axis)
    local list = GroupList()
    if #list < 2 then return end
    local first, n, skipped = list[1].m, 0, 0
    for i = 2, #list do
        local m = list[i].m
        if DB().locked[m.key] then skipped = skipped + 1
        elseif ES.Match(m, first, axis) then n = n + 1
        else skipped = skipped + 1 end
    end
    ES.Check()
    RepaintGroup(groupOrder)
    RefreshBar()
    if skipped > 0 then
        Print(skipped .. (skipped == 1 and " box keeps its size" or " boxes keep their size")
            .. " (locked, or sized on its own settings page).")
    end
end

local function LockGroup(on)
    for _, it in ipairs(GroupList()) do DB().locked[it.key] = on and true or nil end
    RepaintGroup(groupOrder)
    FillGroupBar()
end

local function BuildGroupBar()
    groupBar = CreateFrame("Frame", "ZacUIEditModeGroup", UIParent)
    groupBar:SetFrameStrata("TOOLTIP")
    groupBar:SetHeight(22)
    groupBar:EnableMouse(true)
    UI.Fill(groupBar, "ui", "windowBg", 0.94)
    UI.Border(groupBar, "ui", "border")
    groupBar._zPaint = UI.PaintBox
    groupBar:_zPaint()
    groupBar:Hide()
    groupBar.count = UI.Font(groupBar, F.SMALL, { text = "", cat = "text", key = "normal" })
    groupBar.count:SetPoint("LEFT", groupBar, "LEFT", 8, 0)
    groupBar.items = {}
    local function Item(i)
        local b = groupBar.items[i]
        if b then return b end
        b = CreateFrame("Button", nil, groupBar)
        b:SetHeight(20)
        b.text = UI.Font(b, F.SMALL, { text = "", cat = "text", key = "gold" })
        b.text:SetPoint("CENTER", 0, 0)
        local function Tint(hot)
            local c = hot and ns.GetColor("text", "normal") or Col("accent")
            b.text:SetTextColor(c.r, c.g, c.b, 1)
        end
        b:SetScript("OnEnter", function(self)
            Tint(true)
            if self.tip then ShowTip(self, self.text:GetText() or "", self.tip) end
        end)
        b:SetScript("OnLeave", function() Tint(false) GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
        Tint(false)
        groupBar.items[i] = b
        return b
    end
    groupBar.Item = Item
end

FillGroupBar = function()
    local list = GroupList()
    if not active or #list < 2 then
        if groupBar then groupBar:Hide() end
        return
    end
    if not groupBar then BuildGroupBar() end
    local anyLocked, allLocked = false, true
    for _, it in ipairs(list) do
        if DB().locked[it.key] then anyLocked = true else allLocked = false end
    end
    local first = list[1].m.label
    local defs = {
        { "Left", function() Align("left") end, "Left edges on " .. first .. "'s." },
        { "Center", function() Align("center") end, "Centered under " .. first .. "." },
        { "Right", function() Align("right") end, "Right edges on " .. first .. "'s." },
        { "Top", function() Align("top") end, "Tops on " .. first .. "'s." },
        { "Middle", function() Align("middle") end, "Middles level with " .. first .. "'s." },
        { "Bottom", function() Align("bottom") end, "Bottoms on " .. first .. "'s." },
        { "Space across", function() Space("x") end, "The same gap between each, left to right. The two outermost stay." },
        { "Space down", function() Space("y") end, "The same gap between each, top to bottom. The two outermost stay." },
        { "Same width", function() SameSize("w") end, "Each takes " .. first .. "'s width, where its size can be set here." },
        { "Same height", function() SameSize("h") end, "Each takes " .. first .. "'s height, where its size can be set here." },
        { allLocked and "Unlock all" or "Lock all", function() LockGroup(not allLocked) end,
            allLocked and "Let them all move again." or "None of them can be moved by accident until unlocked." },
        { "Done", function() ClearGroup() end, "Stop picking these together (a click on any box does the same)." },
    }
    groupBar.count:SetText(#list .. " picked, lined up on " .. first .. (anyLocked and " (locked ones stay)" or "") .. ":")
    local x = 8 + math.ceil(groupBar.count:GetStringWidth() or 120) + 6
    for i, d in ipairs(defs) do
        local b = groupBar.Item(i)
        b.text:SetText(d[1])
        b.fn, b.tip = d[2], d[3]
        local w = math.floor((b.text:GetStringWidth() or 40) + 12.5)
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("LEFT", groupBar, "LEFT", x, 0)
        b:Show()
        x = x + w
    end
    for i = #defs + 1, #groupBar.items do groupBar.items[i]:Hide() end
    groupBar:SetWidth(x + 8)
    groupBar:ClearAllPoints()
    local under = (top and top.hint and top.hint:IsShown()) and top.hint or top
    groupBar:SetPoint("TOP", under, "BOTTOM", 0, -4)
    groupBar:Show()
end

-- a grouped box picked up: the others come along when it is put down
local function GroupDragStart(h)
    local l, b = ES.Rect(h)
    groupDrag = l and { h = h, l = l, b = b } or nil
end
local function GroupDropped(h)
    local g = groupDrag
    groupDrag = nil
    if not (g and g.h == h and group[h]) then return end
    local l, b = ES.Rect(h)
    if not l then return end
    local dx, dy = l - g.l, b - g.b
    if math.abs(dx) < 0.01 and math.abs(dy) < 0.01 then return end
    for _, it in ipairs(GroupList()) do
        if it.h ~= h and not DB().locked[it.key] then ns.MoverShift(it.key, dx, dy) end
    end
end

-- ============================================================
-- THE BOX UNDERNEATH (2026-12-02, from EllesmereUI's editor): Alt+click
-- picks the next box under the cursor, Alt+wheel goes through them; the
-- one picked comes to the top so the next drag takes it.
-- ============================================================
local function BoxesUnderCursor()
    CollectTargets()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale() or 1
    if s <= 0 then s = 1 end
    x, y = (x or 0) / s, (y or 0) / s
    local out = {}
    for _, t in ipairs(targets) do
        local f = t.frame
        if f and Kit.IsDressed(f) and f:IsVisible() then
            local l, r, tp, b = RectOf(f)
            if l and x >= l and x <= r and y >= b and y <= tp then out[#out + 1] = f end
        end
    end
    table.sort(out, function(a, b) return (a:GetFrameLevel() or 0) > (b:GetFrameLevel() or 0) end)
    return out
end

local function Beneath(h, dir)
    if not active then return false end
    local list = BoxesUnderCursor()
    if #list < 2 then return false end
    local cur = Kit.selected
    local at
    for i, f in ipairs(list) do if f == cur then at = i break end end
    if not at then for i, f in ipairs(list) do if f == h then at = i break end end end
    at = at or 1
    local step = (dir or -1) < 0 and 1 or -1
    local nxt = list[((at - 1 + step) % #list) + 1]
    ClearGroup()
    Kit.Raise(nxt)
    Select(nxt)
    if GameTooltip and nxt then
        local m = MovableOf(nxt)
        ShowTip(nxt, (m and m.label or "Box") .. "  (" .. (((at - 1 + step) % #list) + 1) .. " of " .. #list .. " here)",
            "Alt+click or Alt+wheel again for the next one under the cursor.")
    end
    return true
end

-- ============================================================
-- KEYS (through the handle kit's keyboard frame, up for the pass)
-- ============================================================
local function Key(key)
    if picking and key == "ESCAPE" then StopPick() return true end
    -- Escape: the Frames panel first when it is open, else leave,
    -- keeping the changes (a stray key never throws work away)
    if key == "ESCAPE" and active then
        if bar and bar:IsShown() then
            bar:Hide()
        else
            Exit("save")
        end
        return true
    end
    if key == "Z" and IsControlKeyDown() then
        if IsShiftKeyDown() then
            if ES.Redo() then RefreshBar() end
        elseif ES.Undo() then
            RefreshBar()
        end
        return true
    end
    if key == "Y" and IsControlKeyDown() then
        if ES.Redo() then RefreshBar() end
        return true
    end
    return false
end

-- ============================================================
-- ENTER / EXIT
-- ============================================================
-- PREVIEW WATCHERS: things with nothing to move but something to show
-- while the HUD is being arranged (the crosshair, the meter windows'
-- lock state) register a function here and are told on every enter
-- (true) and exit (false).
local watchers = {}
local function WatchEditMode(fn)
    watchers[#watchers + 1] = fn
end
local function NotifyWatchers(on)
    for _, fn in ipairs(watchers) do pcall(fn, on) end
end

local KIT_HOOKS = {
    snap = Snap,
    select = function(h)
        -- (a grouped box picked up: the group goes with it; a plain click
        -- on any box ends the group and picks that one)
        if group[h] and #groupOrder > 1 and LeftDown() then
            GroupDragStart(h)
            return
        end
        if #groupOrder > 0 then ClearGroup() end
        Select(h)
    end,
    pinned = function(h)
        local m = MovableOf(h)
        return m ~= nil and DB().locked[m.key] == true
    end,
    coords = function() return DB().coords == true end,
    groupClick = function(h) return GroupClick(h) end,
    beneath = function(h, dir) return Beneath(h, dir) end,
    follows = function(h)
        local m = MovableOf(h)
        local link = m and ES.LinkOf(m.key)
        if not link then return nil end
        local to = byKey[link.to]
        return to and to.label or link.to
    end,
    changed = function() ES.Check() end,
    -- a double click on a box: its settings
    open = function(h)
        local m = MovableOf(h)
        if m and ES.PageFor(m) then OpenSettings(m) end
    end,
    dropped = function(h) GroupDropped(h) end,
    menu = function(h)
        local m = MovableOf(h)
        if not m then return false end
        Select(h)
        return Menu(m)
    end,
    key = Key,
}

-- opts.focus: a key (or list of keys) to pick out - a settings page's
-- "Move in Edit Mode" sends its frame here
local function Enter(opts)
    if InCombatLockdown and InCombatLockdown() then
        Print("Edit Mode can't open in combat - frames that hold secure buttons can't move in a fight. Try again when it ends.")
        return
    end
    local focus = opts and opts.focus
    if active then
        if focus then ns.EditModeFocus(focus) end
        return
    end
    -- back from a box's settings (ComeBack, or Edit Mode asked for by hand
    -- with that window still up): the same pass carries on
    local back = backTo
    backTo = nil
    if back and not focus then focus = back.key end
    active = true
    openPage = nil
    filterText = ""
    filterSerial = filterSerial + 1   -- (a search still waiting on its beat is dropped)
    wipe(filtered)

    -- the config window gets out of the way and comes back on the way out
    -- (not when this is the way back from a box's settings: that window
    -- was the trip, it does not open again after Edit Mode)
    local open = ns.ConfigIsOpen and ns.ConfigIsOpen() or false
    reopenConfig = open and not back
    if open and ZacUIConfigFrame then UI.CloseWindow(ZacUIConfigFrame) end

    current = Movables()
    wipe(byKey)
    for _, m in ipairs(current) do byKey[m.key] = m end
    ES.SetMovables(current)
    ShowOverlay()
    for _, m in ipairs(current) do
        if IsParked(m.key) then FadeContent(m) else ShowMovable(m) end
    end
    ShowGuides()
    ES.Begin()
    -- (the pieces' one size as it is now: Cancel puts it back)
    entryScreen = ns.Screen and ns.Screen.Scale and ns.Screen.Scale() or nil
    if back then
        if back.kept and ES.Resume then ES.Resume(back.kept) end
        if back.screen then entryScreen = back.screen end
    end
    if bar and bar.size and entryScreen and bar.size.slider then
        bar.size.slider:SetValue(math.floor(entryScreen * 100 + 0.5))
    end
    ES.OnChange = function() RefreshBar() end
    Kit.edit = KIT_HOOKS
    Kit.grouped = group
    Kit.EditKeys(true)

    if not bar then BuildBar() end
    if not top then BuildTop() end
    bar.filter:SetText("")
    top.filter:SetText("")
    ApplyFilter()       -- (the raid mods' boxes stay out unless asked for)
    FillBar()
    bar.dim:SetValue(DB().dim)
    bar.grid:SetChecked(DB().grid)
    bar.snap:SetChecked(DB().snap)
    -- (the screen may have changed size since the bar was built)
    top:SetWidth(math.max(640, math.min(1040, (UIParent:GetWidth() or 1024) - 40)))
    top:Show()
    if top.hint then top.hint:Show() end
    RefreshBar()
    NotifyWatchers(true)
    -- (laid out for the pass whatever the Previews switch says: with it
    -- off they are faded, not put away - A HIDDEN PREVIEW KEEPS ITS SHAPE)
    NotifyPreviews(true)
    ApplyPreviews()
    if focus then ns.EditModeFocus(focus) end
end

-- pick one element out: shown, selected, its row in view, a short flash
function ns.EditModeFocus(keys)
    if not active then return end
    if type(keys) ~= "table" then keys = { keys } end
    local first
    for _, key in ipairs(keys) do
        local m = byKey[key]
        if m and not IsGrey(m) then
            if IsParked(key) then SetParked(m, false) end
            first = first or m
        end
    end
    if not first then return end
    -- (a raid mods page sent one of its boxes here: they come in)
    for _, key in ipairs(keys) do
        if byKey[key] and IsRaidMod(byKey[key]) and not DB().showRaidMods then
            DB().showRaidMods = true
            ApplyFilter()
            break
        end
    end
    if filterText ~= "" then
        filterText = ""
    filterSerial = filterSerial + 1   -- (a search still waiting on its beat is dropped)
        bar.filter:SetText("")
        if top then top.filter:SetText("") end
        ApplyFilter()
    end
    wipe(focusKeys)
    for _, key in ipairs(keys) do if byKey[key] then focusKeys[key] = true end end
    focusUntil = (GetTime and GetTime() or 0) + 1.6
    local ok, list = pcall(first.frames or function() end)
    local h = ok and type(list) == "table" and list[1]
    if h and Kit.IsDressed(h) then Select(h) end
    FillBar()
    ScrollTo(first.key)
    if guides then guides._acc = 1 end
end

-- mode: "save" keeps everything (the default), "cancel" puts back every
-- frame moved in this pass
Exit = function(mode)
    if not active then return end
    StopPick()
    if UI.CloseAllDropdowns then UI.CloseAllDropdowns() end
    local undone
    if mode == "cancel" then
        undone = ES.Cancel()
        if entryScreen and ns.Screen and math.abs(ns.Screen.Scale() - entryScreen) > 0.0005 then
            ns.Screen.Set(entryScreen)
        end
    else
        ES.Check()
    end
    ClearGroup()
    if groupBar then groupBar:Hide() end
    if Kit.Raise then Kit.Raise(nil) end
    active = false
    ES.OnChange = nil
    Kit.edit = nil
    Kit.grouped = nil
    Kit.Select(nil)
    Kit.EditKeys(false)
    HideGuides()
    SampleOffAll()
    for _, m in ipairs(current) do m.hide() end
    UnfadeAll()
    ES.End()
    current = {}
    wipe(byKey)
    wipe(filtered)
    filterText = ""
    filterSerial = filterSerial + 1   -- (a search still waiting on its beat is dropped)
    wipe(focusKeys)
    focusUntil = nil
    if overlay then overlay:Hide() end
    if acts then acts:Hide() end
    if sizeBox then sizeBox:Hide() end
    if posBox then posBox:Hide() end
    if top then
        top:Hide()
        if top.hint then top.hint:Hide() end
    end
    if bar and bar:IsShown() then bar:Hide() end
    if undone and undone > 0 then
        Print(undone == 1 and "1 frame put back where it was." or (undone .. " frames put back where they were."))
    end
    local page = openPage
    openPage = nil
    if page and ns.OpenConfig then
        reopenConfig = false
        ns.OpenConfig(page)
    elseif reopenConfig and ns.OpenConfig then
        reopenConfig = false
        ns.OpenConfig()
    end
    NotifyWatchers(false)
    NotifyPreviews(false)
end

local function Toggle()
    if active then Exit("save") else Enter() end
end

-- THE WAY BACK from a box's settings (StepAside, above)
ComeBack = function()
    if not backTo or active then return end
    if InCombatLockdown and InCombatLockdown() then backTo = nil return end
    Enter()
end
-- the settings window closed for real (Config_Window's OnWindowHide)
function ns.EditModeConfigClosed()
    if not backTo then return end
    -- (hidden with the whole interface, Alt+Z: not closed)
    if ns.ConfigIsOpen and ns.ConfigIsOpen() then return end
    if active or (InCombatLockdown and InCombatLockdown()) then backTo = nil return end
    -- the next frame: the window is done closing first
    local function Go()
        if ns.ConfigIsOpen and ns.ConfigIsOpen() then return end
        ComeBack()
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, Go) else Go() end
end
-- the settings window is about to open while Edit Mode is up (/zui, the
-- minimap button): Edit Mode steps aside for it the same way
function ns.EditModeAside()
    if not active then return end
    local h = Kit.selected
    local m = h and MovableOf(h)
    StepAside(m and m.key or nil)
end

-- combat: secure frames cannot move in a fight, the meter unlock and the
-- config reopen are not worth the lockdown errors - a pull ends the pass,
-- keeping what was done
local guard = CreateFrame("Frame")
guard:RegisterEvent("PLAYER_REGEN_DISABLED")
guard:SetScript("OnEvent", function()
    if active then
        Exit("save")
        Print("Edit Mode closed for combat - your changes are kept.")
    end
end)

-- shared with later ZacUI files
ns.EnterEditMode = Enter
ns.ExitEditMode = Exit
ns.CancelEditMode = function() Exit("cancel") end
ns.ToggleEditMode = Toggle
ns.IsEditMode = function() return active end
-- the bar and the list repainted and laid out again (after the bar's
-- width or the UI scale changed)
ns.EditModeRefresh = function() if active and RefreshBar then RefreshBar() end end
ns.WatchEditMode = WatchEditMode
ns.EditModeMovables = Movables
-- the movable frames a settings page styles that can be moved here now
-- (its "Move in Edit Mode" button; Config_EditLinks)
ns.EditModeKeysForPage = function(pageId)
    local out = {}
    for _, m in ipairs(Movables()) do
        if ES.PageFor(m) == pageId then
            -- asked quietly: a page build never prints the "managed by
            -- Edit Mode" note a real move would
            local reg = MOVERS[m.key]
            local f = reg and reg.getFrame()
            local grey
            if reg then
                grey = (not f) or MoverBlocked(m.key, f, true)
            else
                grey = (m.blocked and m.blocked()) or (m.state and m.state() ~= nil)
            end
            if not grey then out[#out + 1] = m.key end
        end
    end
    return out
end
-- Attach to... / Match width... / Match height... for `key` (the menu's
-- items; tests drive the pick through this)
ns.EditModeStartPick = function(kind, key)
    if active and byKey[key] then StartPick(kind, byKey[key]) end
end

-- ============================================================
-- CLICK A PIECE TO OPEN ITS SETTINGS (2026-12-07; the EllesmereUI
-- comparison, area 4). Edit Mode opens a box's page on a double click;
-- this is the same without Edit Mode: /zui pick (or its key, Key
-- Bindings > ZacUI settings) puts a pick layer over the screen, the piece
-- under the cursor - and the part of it, where the piece names its parts
-- (a unit frame's name, cast bar, power bar, buffs) - is outlined with its
-- name, and a click opens the settings window on its page, at its part.
-- Right-click or Escape: never mind. A fight ends it.
-- A piece hands over its parts through ns.ClickEditParts[key] =
-- function(frame) -> { label, open, parts = { { region | regions, label,
-- open } } } (the unit frames: OptionsLink.lua). A region tagged with
-- ns.TagElement (the meter's title, the minimap's texts...) is a part too:
-- it opens the piece's page and flashes that part's controls when the
-- page has them.
-- ============================================================
do
    local CE = { on = false, targets = {}, acc = 1 }
    ns.ClickEditParts = ns.ClickEditParts or {}

    -- the region tagged parts under a frame (a few levels, a few hundred
    -- regions at most: asked once each time the cursor reaches a new piece)
    function CE.Tagged(f, out, depth, seen)
        if not f or depth > 6 or seen.n > 300 then return end
        seen.n = seen.n + 1
        if depth > 0 and rawget(f, "_zElement") then out[#out + 1] = { region = f, tag = f._zElement } end
        if f.GetRegions then
            for _, r in ipairs({ f:GetRegions() }) do
                if rawget(r, "_zElement") then out[#out + 1] = { region = r, tag = r._zElement } end
            end
        end
        if f.GetChildren then
            for _, c in ipairs({ f:GetChildren() }) do CE.Tagged(c, out, depth + 1, seen) end
        end
    end
    -- "meter.threatName" -> "Threat name"
    function CE.TagLabel(tag)
        local s = tostring(tag):match("([^%.]+)$") or tostring(tag)
        s = s:gsub("(%l)(%u)", "%1 %2"):lower()
        return (s:gsub("^%l", string.upper))
    end
    function CE.Rect(r)
        if type(r) == "table" and not r.GetRect then
            local l, rr, t, b
            for _, x in ipairs(r) do
                local a, c, d, e = CE.Rect(x)
                if a then
                    if not l or a < l then l = a end
                    if not rr or c > rr then rr = c end
                    if not t or d > t then t = d end
                    if not b or e < b then b = e end
                end
            end
            return l, rr, t, b
        end
        return RectOf(r)
    end

    -- every piece on screen now that has a page or names its parts
    function CE.Collect()
        wipe(CE.targets)
        local ok, list = pcall(Movables)
        if not ok or type(list) ~= "table" then return end
        for _, m in ipairs(list) do
            local partsFn = ns.ClickEditParts[m.key]
            local page = ES.PageFor(m)
            local off = m.state and m.state()
            if (page or partsFn) and not off and m.content and not (m.blocked and m.blocked()) then
                local okc, frames = pcall(m.content)
                if okc and type(frames) == "table" then
                    for _, item in ipairs(frames) do
                        -- a block (party, raid): each of its frames on its own
                        local each = (type(item) == "table" and rawget(item, "union")) or { item }
                        for _, f in ipairs(each) do
                            if f and f.IsVisible and f:IsVisible() then
                                CE.targets[#CE.targets + 1] = { frame = f, m = m, page = page, partsFn = partsFn }
                            end
                        end
                    end
                end
            end
        end
    end

    -- what one piece says about itself (its name, its parts), asked once per piece
    function CE.Info(t)
        if t.info then return t.info end
        local info
        if t.partsFn then
            local ok, v = pcall(t.partsFn, t.frame)
            if ok and type(v) == "table" then info = v end
        end
        info = info or {}
        info.label = info.label or SettingsWords(t.m)
        info.parts = info.parts or {}
        local tags = {}
        CE.Tagged(t.frame, tags, 0, { n = 0 })
        for _, x in ipairs(tags) do
            local tag = x.tag
            info.parts[#info.parts + 1] = { region = x.region, label = CE.TagLabel(tag), tag = tag }
        end
        t.info = info
        return info
    end

    function CE.Paint()
        local box = CE.box
        if not box then
            box = CreateFrame("Frame", nil, UIParent)
            box:SetFrameStrata("TOOLTIP")
            box:EnableMouse(false)
            UI.Border(box, "ui", "accent")
            box._zPaint = UI.PaintBox
            box:_zPaint()
            local tag = CreateFrame("Frame", nil, box)
            tag:SetHeight(20)
            UI.Fill(tag, "tooltip", "bg")
            UI.Border(tag, "ui", "accent")
            tag._zPaint = UI.PaintBox
            tag:_zPaint()
            tag.text = UI.Font(tag, F.LABEL, { text = "", cat = "text", key = "normal" })
            tag.text:SetPoint("CENTER", 0, 0)
            box.tag = tag
            CE.box = box
        end
        return box
    end

    -- the piece (and part) under the cursor, outlined with its name
    function CE.Tick(_, dt)
        CE.acc = CE.acc + (dt or 0)
        if CE.acc >= 0.5 then
            CE.acc = 0
            CE.Collect()
        end
        local us = UIParent:GetEffectiveScale()
        local mx, my = GetCursorPosition()
        mx, my = mx / us, my / us
        local under, area
        for _, t in ipairs(CE.targets) do
            local l, r, top, b = RectOf(t.frame)
            if l and mx >= l and mx <= r and my >= b and my <= top then
                local a = (r - l) * (top - b)
                if not area or a < area then under, area = t, a end
            end
        end
        local part
        if under then
            local pa
            for _, p in ipairs(CE.Info(under).parts) do
                local shown = true
                if p.region and p.region.IsVisible then shown = p.region:IsVisible() end
                if shown then
                    local l, r, top, b = CE.Rect(p.region)
                    if l and mx >= l and mx <= r and my >= b and my <= top then
                        local a = (r - l) * (top - b)
                        if not pa or a < pa then part, pa = p, a end
                    end
                end
            end
        end
        CE.under, CE.part = under, part
        local box = CE.Paint()
        if not under then box:Hide() return end
        local l, r, top, b
        if part then l, r, top, b = CE.Rect(part.region) else l, r, top, b = RectOf(under.frame) end
        if not l then box:Hide() return end
        box:ClearAllPoints()
        box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l - 1, b - 1)
        box:SetSize(r - l + 2, top - b + 2)
        local name = tostring(CE.Info(under).label or "")
        if part then name = name .. ": " .. tostring(part.label) end
        box.tag.text:SetText(name)
        box.tag:SetWidth((box.tag.text:GetStringWidth() or 100) + 16)
        box.tag:ClearAllPoints()
        -- above the outline, or under it at the top of the screen
        if top + 24 < UIParent:GetHeight() then
            box.tag:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 2)
        else
            box.tag:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
        end
        box:Show()
    end

    function CE.Stop()
        if not CE.on then return end
        CE.on = false
        if CE.layer then CE.layer:Hide() end
        if CE.box then CE.box:Hide() end
        if CE.banner then CE.banner:Hide() end
        if CE.watch then CE.watch:UnregisterAllEvents() end
        wipe(CE.targets)
        CE.under, CE.part = nil, nil
    end

    -- the click: the settings window, on the piece's page, at its part
    -- (an error opening is the game's error, not lost)
    function CE.Call(fn)
        local ok, err = pcall(fn)
        if not ok and geterrorhandler then geterrorhandler()(err) end
    end
    function CE.Open(t, part)
        local info = CE.Info(t)
        if part and part.open then CE.Call(part.open) return end
        if part and part.tag then
            if t.page then ns.OpenConfigAt(t.page, SettingsWords(t.m)) end
            local tag = part.tag
            C_Timer.After(0.3, function()
                if ns.CustomPick and ns.CustomPick.Pick then ns.CustomPick.Pick(nil, tag) end
            end)
            return
        end
        if info.open then CE.Call(info.open) return end
        if t.page then
            ns.OpenConfigAt(t.page, SettingsWords(t.m))
        else
            Print(tostring(info.label) .. " has no settings page.")
        end
    end

    function CE.Start()
        if CE.on then return end
        if InCombatLockdown and InCombatLockdown() then
            Print("Not in a fight: try again when it ends.")
            return
        end
        if active then
            Print("Edit Mode is open: double-click a box there for its settings.")
            return
        end
        -- (the settings window would sit over the pieces: put away for the pick)
        if ns.ConfigIsOpen and ns.ConfigIsOpen() and ns.ToggleConfig then ns.ToggleConfig() end
        if not CE.layer then
            local layer = CreateFrame("Frame", "ZacUIClickEdit", UIParent)
            layer:SetAllPoints(UIParent)
            layer:SetFrameStrata("FULLSCREEN_DIALOG")
            layer:SetFrameLevel(60)
            layer:EnableMouse(true)
            layer:SetScript("OnUpdate", CE.Tick)
            layer:SetScript("OnMouseUp", function(_, button)
                local t, part = CE.under, CE.part
                CE.Stop()
                if button ~= "RightButton" and t then CE.Open(t, part) end
            end)
            if layer.EnableKeyboard then
                layer:EnableKeyboard(true)
                layer:SetScript("OnKeyDown", function(self, key)
                    local esc = (key == "ESCAPE")
                    if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, not esc) end
                    if esc then CE.Stop() end
                end)
            end
            local banner = CreateFrame("Frame", nil, layer)
            banner:SetFrameStrata("TOOLTIP")
            banner:SetHeight(28)
            UI.Fill(banner, "tooltip", "bg")
            UI.Border(banner, "ui", "accent")
            banner._zPaint = UI.PaintBox
            banner:_zPaint()
            banner.text = UI.Font(banner, F.LABEL, { text = "", cat = "text", key = "normal" })
            banner.text:SetPoint("CENTER", 0, 0)
            banner.text:SetText("Click a piece to open its settings.  |cff999999Right-click or Escape: never mind.|r")
            banner:SetWidth((banner.text:GetStringWidth() or 300) + 28)
            banner:SetPoint("TOP", UIParent, "TOP", 0, -50)
            CE.layer, CE.banner = layer, banner
            local watch = CreateFrame("Frame")
            watch:SetScript("OnEvent", function() CE.Stop() end)
            CE.watch = watch
        end
        CE.on = true
        CE.acc = 1
        CE.under, CE.part = nil, nil
        CE.watch:RegisterEvent("PLAYER_REGEN_DISABLED")
        CE.layer:Show()
        CE.banner:Show()
    end

    function CE.Toggle() if CE.on then CE.Stop() else CE.Start() end end

    -- shared with later ZacUI files (and tests)
    ns.ClickEdit = CE
    ns.EditModeSettingsWords = SettingsWords
    -- the key binding (Bindings.xml)
    BINDING_HEADER_ZACUISETTINGS = "ZacUI settings"
    BINDING_NAME_ZACUI_CLICKEDIT = "Click a piece on screen to open its settings"
    function ZacUI_ClickEdit() CE.Toggle() end
end
