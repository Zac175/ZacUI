-- Tutorial_Layouts - named layouts for the setup's Layout step: a few
-- arrangements of the frames, bars, meter windows, minimap and chat for
-- this screen, previewed as ghost boxes over the world before anything
-- moves, then applied through each frame's own position storage.
-- Part of ZacUI; load order is set by the TOC (after Tutorial_Hints,
-- before Tutorial_Setup2, which draws the step from BuildStep).
--
-- TARGETS. Everything with a ZacUI-owned position that the setup can
-- place, found when the step builds (parts that are not loaded are simply
-- not there):
--   * the mover registry (UIF_Movers): the minimap, the buffs, the loot
--     rolls, every class HUD anchor, through their own saved spot
--   * the unit frames (Zacui_UnitFrames): player, target, target of
--     target, pet, party, raid, through their own point / x / y and
--     ApplySettings
--   * the action bars (Zacui_Bars): every bar header, through its cfg and
--     AB.Place
--   * the meter windows (Zacui_Meter): point / x / y of each open window
--   * the chat (ChatFrame1, the game's own window, which Blz_Chat records)
-- A part may add one of its own: ns.RegisterLayoutTarget(key, spec) with
-- spec = { label, size = fn() -> w, h, place = fn(point, x, y, scale),
-- reset = fn(), group = "frames" | "bars" | "windows" }.
--
-- A PLACEMENT is resolution-aware: { point, fx, fy, scale }, x and y as
-- FRACTIONS of the screen's width and height from the anchor point, so a
-- layout lands the same on a 1080p and a 4K screen. "Keep mine" is always
-- offered and selected first; "ZacUI default" puts every target back to
-- its own default. Nothing moves until Apply.
--
--   ns.LayoutPresets.Available()        a target exists on this install
--   ns.LayoutPresets.Targets()          the targets, discovered now
--   ns.LayoutPresets.PRESETS            the presets, in order
--   ns.LayoutPresets.Resolve(place)     point, x, y for this screen
--   ns.LayoutPresets.Preview(id)        the ghost overlay (false: nothing to show)
--   ns.LayoutPresets.EndPreview()
--   ns.LayoutPresets.Apply(id)          moves everything; returns how many
--   ns.LayoutPresets.BuildStep(host, y, ctx)   the setup's step

local ADDON_NAME, ns = ...

local FLAT = ns.FLAT
local GetColor = ns.GetColor
local Print = ns.Print
local UI = ns.UI
local M, F = UI.M, UI.F

local LP = {}
local extra = {}        -- [key] = spec, from ns.RegisterLayoutTarget

function ns.RegisterLayoutTarget(key, spec)
    if type(key) ~= "string" or type(spec) ~= "table" then return end
    extra[key] = spec
end

local function InCombat()
    return (InCombatLockdown and InCombatLockdown()) or false
end

local function Loaded(addon)
    return ns.AddonLoaded and ns.AddonLoaded(addon) or false
end

local function Screen()
    local w = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 0
    local h = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 0
    if not (w and w > 0) then w = 1920 end
    if not (h and h > 0) then h = 1080 end
    return w, h
end

-- (defined with the pictures further down; the bars' placing needs them too)
local RectOf, Anchored, Out

-- ============================================================
-- TARGETS
-- ============================================================
local function FrameSize(f)
    if not (f and f.GetWidth) then return 100, 30 end
    local w, h = f:GetWidth(), f:GetHeight()
    if type(w) ~= "number" or w < 2 then w = 100 end
    if type(h) ~= "number" or h < 2 then h = 30 end
    return w, h
end

local function CurrentPoint(f)
    if not (f and f.GetPoint) then return nil end
    local ok, point, rel, relPoint, x, y = pcall(f.GetPoint, f, 1)
    if ok and point and (rel == nil or rel == UIParent) then return point, x or 0, y or 0 end
    return nil
end

-- a unit frame of ZacUI's as something a layout places
local function UFTarget(Z, key, label, cfgFn)
    local cfg = cfgFn()
    if type(cfg) ~= "table" then return nil end
    local f = Z.frames and Z.frames[key]
    return {
        key = "uf:" .. key, label = label, group = "frames", cfg = cfgFn,
        size = function() return FrameSize(f) end,
        current = function()
            local c = cfgFn()
            if c and c.point then return c.point, c.x or 0, c.y or 0 end
            return CurrentPoint(f)
        end,
        place = function(point, x, y, cell)
            local c = cfgFn()
            c.point, c.x, c.y = point, x, y
            -- (the raid frames' cell, when the layout sizes them)
            if type(cell) == "table" and cell.width and cell.height and c.width and c.height then
                c.width, c.height = cell.width, cell.height
            end
            if Z.ApplySettings then pcall(Z.ApplySettings) end
        end,
    }
end

-- THE RAID FRAMES THAT ARE REALLY DRAWN (2026-12-05). Under Classic WoW
-- UI the raid is the old raid frames (OldRaid.lua): ZacUI's own raid
-- header is not even made there, and the layout was measuring and
-- moving that one all the same - a block nobody sees, which the
-- player and target frames were then stood either side of.
local function RaidTarget(Z)
    local OR = Z.OldRaid
    local oldOn = Z.OldRaidActive and Z.OldRaidActive()
    if oldOn and Z._oldRaidOurs and OR and OR.Started and OR.Started() and type(Z.db.oldRaid) == "table" then
        local function Cfg() return Z.db.oldRaid end
        local function K() return ((Z.ScreenK and Z.ScreenK()) or 1) end
        local function Scale(cell)
            local s = tonumber((cell and cell.scale) or Cfg().scale) or 1
            if not (s >= 0.3 and s <= 2) then s = 1 end
            return s
        end
        -- a full raid's block, as the old frames lay it out (their own sums)
        local function Block(cell)
            local c = Cfg()
            local cw = tonumber((cell and cell.width) or c.width) or 72
            local ch = tonumber((cell and cell.height) or c.height) or 36
            local rows = math.max(1, math.min(8, tonumber((cell and cell.rows) or c.rows) or 2))
            local cols = math.ceil(8 / rows)
            local gapX = tonumber(c.groupGap) or 4
            local gapY, fg = gapX + 4, tonumber(c.frameGap) or 2
            local blockH = 14 + 5 * ch + 4 * fg
            local perCol = math.max(1, math.min(40, tonumber(c.perColumn) or 5))
            local n = (c.displayTanks and 1 or 0) + (c.grouped and cols or math.ceil(40 / perCol)) + (c.displayPets and 1 or 0)
            local k = K() * Scale(cell)
            return (n * (cw + gapX) - gapX) * k,
                math.max(rows * (blockH + gapY) - gapY, 14 + perCol * (ch + fg)) * k
        end
        return {
            key = "uf:raid", label = "Raid frames", group = "frames", cfg = Cfg,
            -- (secure group headers: never moved or sized in a fight)
            secure = true,
            frame = function() return _G.OldRF_Container end,
            block = Block,
            -- (the lowest the old frames' own size sliders go; under that
            -- the whole block is made smaller instead)
            cellMin = { width = 40, height = 24 }, hasRows = true, hasScale = true,
            -- (their shipped size: OldRaid.lua's own defaults)
            full = function()
                local D = OR.DEFAULTS
                return { width = (D and D.width) or 72, height = (D and D.height) or 36 }
            end,
            size = function() return Block() end,
            current = function()
                local c = Cfg()
                if not c.point then return nil end
                local k = K() * Scale()
                return c.point, (c.x or 0) * k, (c.y or 0) * k
            end,
            place = function(point, x, y, cell)
                local c = Cfg()
                if type(cell) == "table" then
                    if cell.width and cell.height then c.width, c.height = cell.width, cell.height end
                    if cell.rows then c.rows = cell.rows end
                    if cell.scale then c.scale = (math.abs(cell.scale - 1) > 0.001) and cell.scale or nil end
                end
                local k = K() * Scale()
                c.point, c.x, c.y = point, math.floor(x / k + 0.5), math.floor(y / k + 0.5)
                if Z.ApplyScreenScale then pcall(Z.ApplyScreenScale) end
                if OR.ApplyAll then pcall(OR.ApplyAll) end
            end,
        }
    elseif not oldOn then
        local t = UFTarget(Z, "raid", "Raid frames", function() return Z.db.raid end)
        -- (the lowest the raid's size sliders go: Unit Frames > Raid; their
        -- shipped size is the defaults' as this style has them)
        if t then
            t.cellMin = { width = 30, height = 14 }
            t.full = function() return Z.defaults and Z.defaults.raid end
        end
        return t
    end
    -- (Classic WoW UI with the OldRaidFrames addon loaded: the frames are
    -- that addon's own, and no layout moves or sizes them)
    return nil
end

function LP.Targets()
    local out = {}
    local function Add(t) if t then out[#out + 1] = t end end

    -- the mover registry
    if ns.MoversAsk then ns.MoversAsk() end
    -- (a class HUD's pieces are one block: see "hud:" below)
    local HUD = ns.HUD
    local inHud = (HUD and HUD.GroupMembers and HUD.GroupMembers()) or {}
    for _, m in ipairs(ns.MOVERS or {}) do
        local key = m.key
        local f = m.getFrame and m.getFrame()
        if f and not inHud[key] and not (ns.MoverBlocked and ns.MoverBlocked(key, f)) then
            Add({
                key = "mover:" .. key, label = m.label or key, group = "frames",
                size = function() return FrameSize(f) end,
                current = function() return CurrentPoint(f) end,
                default = function() return m.defPoint, m.defX, m.defY end,
                place = function(point, x, y)
                    if m.set then m.set(point, x, y)
                    else
                        ZacUIDB.movers = ZacUIDB.movers or {}
                        ZacUIDB.movers[key] = { point = point, x = x, y = y }
                    end
                    if ns.ApplyMover then ns.ApplyMover(key) end
                end,
                reset = function() if ns.ResetMover then ns.ResetMover(key, true) end end,
            })
        end
    end

    -- the unit frames
    local Z = _G.ZacUF
    if Z and type(Z.db) == "table" and Loaded("Zacui_UnitFrames") then
        local function UF(key, label, cfgFn) Add(UFTarget(Z, key, label, cfgFn)) end
        UF("player", "Player frame", function() return Z.db.frames and Z.db.frames.player end)
        UF("target", "Target frame", function() return Z.db.frames and Z.db.frames.target end)
        UF("targettarget", "Target of target", function() return Z.db.frames and Z.db.frames.targettarget end)
        UF("pet", "Pet frame", function() return Z.db.frames and Z.db.frames.pet end)
        if Z.frames and Z.frames.focus then
            UF("focus", "Focus frame", function() return Z.db.frames and Z.db.frames.focus end)
        end
        UF("party", "Party frames", function() return Z.db.party end)
        Add(RaidTarget(Z))
    end

    -- the action bars
    local AB = ns.Bars
    if AB and type(AB.headers) == "table" and Loaded("Zacui_Bars") then
        local keys = {}
        for k in pairs(AB.headers) do keys[#keys + 1] = k end
        table.sort(keys)
        -- BAR 1 AS TALL AS THE GAME'S ROW (2026-12-26, Zac, the 2004 look on
        -- WoW Forever: "compared to the rest of the ui on the bottom the
        -- classic action bar is a bit small"). Where the game keeps its own
        -- menu and bags, bar 1 is part of their row, and the game's bag
        -- slots are bigger than a 36-unit button. Under the Forever look the
        -- bar's frame art makes up the difference; a look that draws no
        -- frame round the bar left the bare buttons a fifth shorter than
        -- the row. So bar 1's size for a layout is never under the one at
        -- which it is DRAWN as tall as a bag slot (`tall`: its buttons, or
        -- the look's frame round them). "Bigger" and "smaller" are then
        -- measured from that. The bar's own size is still what is kept for
        -- later (cfg.layoutScale.base), so another look gets it back.
        local function RowSlot()
            if not (AB.GameExtras and AB.GameExtraRows and AB.GameExtras()) then return nil end
            local rows = AB.GameExtraRows()
            local hs = {}
            for _, btn in ipairs((rows and rows[2]) or {}) do
                local _, _, _, bh = RectOf(btn)
                if bh and bh > 0 then hs[#hs + 1] = bh end
            end
            if #hs == 0 then return nil end
            table.sort(hs)
            return hs[math.ceil(#hs / 2)]      -- (the usual slot, not the backpack)
        end
        for _, k in ipairs(keys) do
            local h = AB.headers[k]
            if h and h.cfg then
                -- THE BAR'S OWN SIZE (what "bigger" and "smaller" are measured
                -- from): the size it has, unless a layout sized it - then the
                -- size it had before that (cfg.layoutScale = { base, to },
                -- kept only while the bar is still at `to`: a size set by hand
                -- afterwards is the bar's own again). Not the shipped number:
                -- a look's starting layout sizes the bars for that look.
                local function OwnScale()
                    local cur = h.cfg.scale or 1
                    local r = h.cfg.layoutScale
                    if type(r) == "table" and tonumber(r.base) and tonumber(r.to) and math.abs(cur - r.to) < 0.005 then
                        return tonumber(r.base)
                    end
                    return cur
                end
                Add({
                    key = "bar:" .. k, label = h.label or k, group = "bars", scalable = true, secure = true,
                    scale = function() return h.cfg.scale or 1 end,
                    ownScale = OwnScale,
                    rowSlot = (k == "bar1") and RowSlot or nil,
                    -- how tall the bar is drawn at size 1: its buttons, or the
                    -- look's frame art round them while that is shown
                    tall = function()
                        local _, _, _, bh = RectOf(AB.BoxOf and AB.BoxOf(h) or h)
                        local st = rawget(h, "_zChrome")
                        if type(st) == "table" and st.under and st.frame and st.under.IsShown and st.under:IsShown() then
                            local _, _, _, fh = RectOf(st.frame)
                            if fh and fh > (bh or 0) then bh = fh end
                        end
                        local cur = h.cfg.scale or 1
                        if not bh or cur <= 0 then return nil end
                        return bh / cur
                    end,
                    -- IS THE BAR ON THE SCREEN? (2026-12-26, Zac after picking Big
                    -- screen: "it looks nothing like the picture".) What a layout
                    -- measures is the bar's box of buttons, a child of the bar -
                    -- and a child of a hidden bar still says it is shown. So every
                    -- bar that is switched off (bars 7 to 10 as shipped; ZacUI's
                    -- own menu and bags where the game's are kept) was given a
                    -- place, drawn in the picture, and stood in the way: under Big
                    -- screen the micro menu was pushed across the whole screen by
                    -- a bar nobody can see. The bar itself answers.
                    shown = function() return (h.IsShown and h:IsShown()) and true or false end,
                    -- (the XP / reputation bar seated on bar 1 under a game look:
                    -- the strip itself, for the room it takes over bar 1)
                    -- (and how much of that room is the lift over a row taller
                    -- than bar 1, as it stands now: the bars' own number)
                    band = (k == "status") and function()
                        if not (h.IsShown and h:IsShown() and rawget(h, "owned") and h.content) then return nil end
                        local l, b, w, hh = RectOf(h.content)
                        local st = AB.headers.bar1 and rawget(AB.headers.bar1, "_zChrome")
                        local up = 0
                        if l and type(st) == "table" and tonumber(st.stripRise) and st.host then
                            local us = UIParent:GetEffectiveScale() or 1
                            up = st.stripRise * ((st.host:GetEffectiveScale() or us) / ((us > 0) and us or 1))
                        end
                        return l, b, w, hh, up
                    end or nil,
                    -- THE MAIN BAR'S END CAPS ARE PART OF IT (2026-12-05, Zac's
                    -- Healer picture: bar 1's gryphon lying over the raid
                    -- frames). Under a game look bar 1 wears a cap at each end,
                    -- drawn outside its buttons; the layouts measured the
                    -- buttons alone. How far a cap that stands at the bar's
                    -- own end reaches past the buttons, left and right (a cap
                    -- that has gone to the end of the game's row is not this
                    -- bar's width).
                    pad = function()
                        local caps = rawget(h, "_zGryphons")
                        if type(caps) ~= "table" then return 0, 0 end
                        local box = AB.BoxOf and AB.BoxOf(h) or h.overlay or h
                        local l, _, w = RectOf(box)
                        if not l then return 0, 0 end
                        local pl, pr = 0, 0
                        for _, c in ipairs(caps) do
                            if type(c) == "table" and c.IsVisible and c:IsVisible() then
                                local cl, _, cw = RectOf(c)
                                if cl and cl < l and cl + cw > l - cw then pl = math.max(pl, l - cl) end
                                if cl and cl + cw > l + w and cl < l + w + cw then pr = math.max(pr, cl + cw - (l + w)) end
                            end
                        end
                        return pl, pr
                    end,
                    size = function()
                        -- (the buttons themselves, as they are drawn)
                        local box = AB.BoxOf and AB.BoxOf(h) or h.overlay or h
                        local _, _, bw, bh = RectOf(box)
                        if bw then return bw, bh end
                        local ov = h.overlay or h
                        local w, hh = FrameSize(ov)
                        local s = h.cfg.scale or 1
                        return w * s, hh * s
                    end,
                    current = function()
                        if h.cfg.point then return h.cfg.point, h.cfg.x or 0, h.cfg.y or 0 end
                        return CurrentPoint(h)
                    end,
                    -- THE BUTTONS GO ON THE SPOT, NOT THE BAR'S CORNER (2026-12-05). A
                    -- bar's frame is the corner its buttons grow from: put "at the
                    -- bottom, in the middle" its buttons started at the middle of the
                    -- screen and ran off to the right, their lower half under the
                    -- screen's edge - every layout threw the bars half off the screen.
                    -- The bar is seated, its buttons are measured, and it is moved by
                    -- what they are off. A bar that is switched off is left alone.
                    place = function(point, x, y, scale)
                        if not (h.IsShown and h:IsShown()) then return end
                        if scale then
                            local own = OwnScale()
                            h.cfg.scale = scale
                            h.cfg.layoutScale = (math.abs(scale - own) >= 0.005) and { base = own, to = scale } or nil
                        end
                        h.cfg.point, h.cfg.x, h.cfg.y = point, x, y
                        if not AB.Place then return end
                        LP.barsPlaced = true         -- (the bars redraw once when the layout is done: LP.Apply)
                        pcall(AB.Place, h, h.cfg)
                        local box = AB.BoxOf and AB.BoxOf(h) or h.overlay or h
                        local l, b, bw, bh = RectOf(box)
                        if not l then return end
                        local sw, sh = Screen()
                        local wl, wb = Anchored(point, x, y, bw, bh, sw, sh)
                        local dx, dy = wl - l, wb - b
                        if math.abs(dx) > 0.5 or math.abs(dy) > 0.5 then
                            local k = AB.ScreenK and AB.ScreenK() or 1
                            if not (k and k > 0) then k = 1 end
                            h.cfg.x, h.cfg.y = x + dx / k, y + dy / k
                            pcall(AB.Place, h, h.cfg)
                        end
                    end,
                    reset = function()
                        h.cfg.point, h.cfg.x, h.cfg.y = nil, nil, nil
                        if AB.Place then pcall(AB.Place, h, h.cfg) end
                    end,
                })
            end
        end
    end

    -- the meter windows
    local Meter = ns.Meter
    if Meter and Meter.Windows and Meter.Windows.Each and Loaded("Zacui_Meter") then
        pcall(Meter.Windows.Each, function(win)
            local s = win.settings
            if type(s) == "table" and s.open ~= false and win.frame then
                Add({
                    key = "meter:" .. tostring(win.id), group = "windows",
                    label = "Meter window " .. tostring(win.id) .. (s.display == "threat" and " (threat)" or ""),
                    size = function() return s.w or 200, s.h or 150 end,
                    current = function() return s.point or "CENTER", s.x or 0, s.y or 0 end,
                    place = function(point, x, y)
                        s.point, s.x, s.y = point, x, y
                        win.frame:ClearAllPoints()
                        win.frame:SetPoint(point, UIParent, point, x, y)
                    end,
                })
            end
        end)
    end

    -- the chat
    local cf = _G.ChatFrame1
    if cf and ns.Chat and ns.Chat.DB then
        Add({
            key = "chat", label = "Chat", group = "windows",
            -- (2026-12-26, Zac's picture after Big screen: the stance bar lying on
            -- the chat. Where the game's own position manager holds the chat, a
            -- place given to it lasts a moment and the game puts it back - after
            -- the layout has measured it and gone on. The chat says so
            -- beforehand (Blz_Chat): it is then furniture that stays, in the
            -- picture and in the working-out.)
            game = (ns.Chat.GameHolds and ns.Chat.GameHolds()) or nil,
            size = function() return FrameSize(cf) end,
            current = function()
                local l, b = cf:GetLeft(), cf:GetBottom()
                if l and b then return "BOTTOMLEFT", l, b end
                return nil
            end,
            place = function(point, x, y)
                cf:ClearAllPoints()
                cf:SetPoint(point, UIParent, point, x, y)
                if FCF_SavePositionAndDimensions then pcall(FCF_SavePositionAndDimensions, cf) end
                local d = ns.Chat.DB()
                if d.sameSpot then
                    local l, b = cf:GetLeft(), cf:GetBottom()
                    if l and b then
                        d.spot = { x = math.floor(l * 100 + 0.5) / 100, y = math.floor(b * 100 + 0.5) / 100,
                                   w = math.floor(cf:GetWidth() * 100 + 0.5) / 100, h = math.floor(cf:GetHeight() * 100 + 0.5) / 100 }
                    end
                end
            end,
        })
    end

    -- THE GAME'S OWN MICRO MENU AND BAG BAR (2026-12-05, Zac, a picture of
    -- Healer on WoW Forever: the raid frames and bar 4 lying over the micro
    -- menu and the bags - "overlap and shit on this healer hud now"). On WoW
    -- Forever under a game look ZacUI leaves the game's micro menu and bag bar
    -- to the game (AB.GameExtras): they are not bars of ZacUI's, so no layout
    -- knew they were there. They are furniture that cannot be moved: each row
    -- the game shows is in the way where it stands, for the bars too, and is
    -- drawn in the setup's pictures.
    if AB and AB.GameExtras and AB.GameExtraRows and AB.GameExtras() then
        for i, label in ipairs({ "Micro menu", "Bags" }) do
            local function Rect()
                local rows = AB.GameExtraRows()
                local l, b, r, t
                for _, btn in ipairs((rows and rows[i]) or {}) do
                    local bl, bb, bw, bh = RectOf(btn)
                    if bl then
                        l, b = math.min(l or bl, bl), math.min(b or bb, bb)
                        r, t = math.max(r or (bl + bw), bl + bw), math.max(t or (bb + bh), bb + bh)
                    end
                end
                if not l then return nil end
                return l, b, r - l, t - b
            end
            Add({
                key = "bar:game" .. i, label = label, group = "bars", game = true,
                rect = Rect,
                size = function() local _, _, w, h = Rect() return w or 0, h or 0 end,
                current = function() local l, b = Rect() if l then return "BOTTOMLEFT", l, b end return nil end,
            })
        end
    end

    -- THE CLASS HUD (2026-12-05, Zac: "the layout need to incorperate the hud
    -- if users decide to use the class huds as well"): each HUD that is on is
    -- one block the size of a usual fight (HUD.Blocks). A layout keeps it
    -- where it is unless its bars or raid frames need the room, and puts the
    -- unit frames round it, never on it.
    -- (2026-12-05, Zac: "why does it say warrior hud in the setup should say
    -- class huds ... and the huds should only show up there if the user
    -- selected class hud in the setup wizard". The setup says whether the
    -- Class HUDs part is picked: LP.hudOff = it is not, so no HUD is drawn or
    -- moved; LP.hudReserve = it is picked but not loaded yet, so the room it
    -- will take after the reload is kept free and the frames go round it.)
    local hudCount = 0
    if HUD and HUD.Blocks and HUD.ShiftGroup and not LP.hudOff then
        local okB, blocks = pcall(HUD.Blocks)
        for _, blk in ipairs(okB and blocks or {}) do
            hudCount = hudCount + 1
            local gkey = blk.key
            local function Now()
                for _, e in ipairs(HUD.Blocks()) do if e.key == gkey then return e end end
                return nil
            end
            Add({
                key = "hud:" .. gkey, label = "Class HUD", group = "frames",
                rect = function() local e = Now() if e then return e.l, e.b, e.w, e.h end return nil end,
                size = function() local e = Now() if e then return e.w, e.h end return 0, 0 end,
                current = function() local e = Now() if e then return "BOTTOMLEFT", e.l, e.b end return nil end,
                shift = function(dx, dy) return HUD.ShiftGroup(gkey, dx, dy) end,
            })
        end
    end
    if hudCount == 0 and LP.hudReserve and not LP.hudOff then
        -- (where a class HUD stands when it is first switched on: under the
        -- character, its buff row over its cooldown grid)
        local function Spot()
            local sw, sh = Screen()
            return sw / 2 + 7 - 170, sh / 2 - 265, 340, 160
        end
        Add({
            key = "hud:reserve", label = "Class HUD", group = "frames",
            rect = Spot,
            size = function() local _, _, w, h = Spot() return w, h end,
            current = function() local l, b = Spot() return "BOTTOMLEFT", l, b end,
        })
    end

    -- the parts' own
    local keys = {}
    for k in pairs(extra) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local s = extra[k]
        Add({ key = k, label = s.label or k, group = s.group or "frames", size = s.size or function() return 100, 30 end,
              current = s.current, place = s.place, reset = s.reset, scalable = s.scalable, secure = s.secure })
    end
    return out
end

function LP.Available()
    if (ns.MOVERS and #ns.MOVERS > 0) then return true end
    if _G.ZacUF and Loaded("Zacui_UnitFrames") then return true end
    if ns.Bars and Loaded("Zacui_Bars") then return true end
    if next(extra) ~= nil then return true end
    return false
end

-- ============================================================
-- PRESETS
-- ============================================================
-- places[key] = { point, fx, fy, scale }; a key not listed is left as it
-- is. "reset = true" puts every target at its own default first.
local function P(point, fx, fy, scale) return { point = point, fx = fx, fy = fy, scale = scale } end

-- LAYOUTS ARE WORKED OUT, NOT TYPED IN (2026-12-05). Zac, with a picture of
-- Edit Mode after picking Healer: "things are overlapping all over the place
-- ... wtf is this healer layout looks so fucking ugly". Each layout used to
-- be a table of fractions of the screen, one per frame, typed in blind: no
-- account of how big a frame really is, of where its anchor sits in it (the
-- raid block hangs from its top-left: "bottom, middle" ran it off the
-- screen), or of anything the layout leaves where it is. A layout is now a
-- handful of choices (`arrange`) and LP.Arrange works the places out on this
-- screen from every frame's measured size, one after another, sliding a
-- frame on until it touches nothing already placed and nothing that stays.
LP.PRESETS = {
    -- (`short`: one line for a narrow list row; `desc` is the whole text)
    { id = "keep", name = "Keep mine", short = "Nothing moves.", desc = "Nothing moves. Every frame stays exactly where it is." },
    { id = "default", name = "ZacUI default", reset = true,
      desc = "Every bar, the minimap and every HUD piece back at its own default spot. Unit frames, meter windows and chat stay where they are." },
    { id = "minimal", name = "Classic", arrange = { raid = "left", raidFit = { w = 0.24, h = 0.265, rows = 2 } },
      short = "Bars at the bottom, group frames down the left.",
      desc = "Bars stacked at the bottom, you and your target either side above them, group frames down the left, chat and meter in the corners." },
    { id = "healer", name = "Healer", -- (a healer's raid frames are the main thing on the screen: a bigger
      -- box than the other layouts give them - Zac: "for a healer you want
      -- bigger raid frames but not too big like why is the class hud almost
      -- bigger than the raid frames")
      -- (20:09: "make the raid frames bigger for healers" - a bigger box
      -- again, and `max`: up to 15% over their shipped size where it fits)
      -- (20:22: "the healer frames could be even bigger and maybe move the
      -- action bars somewhere else so you can move the raid frames down more
      -- and then the class hud above that" - `bars = "sides"`, a bigger box)
      arrange = { raid = "center", bars = "sides", raidFit = { w = 0.40, h = 0.22, rows = 1, max = 1.3 },
                  raidFitStack = { w = 0.30, h = 0.16, rows = 1 } },
      short = "Big raid frames at the bottom, bars either side.",
      desc = "Big raid frames at the bottom in the middle, the action bars either side of them, the class HUD and you and your target just above, the party on the left." },
    { id = "big", name = "Big screen", arrange = { raid = "left", inset = 0.07, barScale = 1.15, raidFit = { w = 0.24, h = 0.265, rows = 2 } },
      short = "Pulled in from the sides, bigger bars.",
      desc = "For a large or distant screen: everything pulled in from the left and right edges and the bars a little bigger." },
    { id = "small", name = "Small screen", arrange = { raid = "left", inset = 0.002, barScale = 0.9, tight = true, raidFit = { w = 0.24, h = 0.265, rows = 2 } },
      short = "Tight to the edges, smaller bars.",
      desc = "For a small screen: everything tight to the edges and the bars a little smaller, so the middle stays clear." },
}

function LP.Preset(id)
    for _, p in ipairs(LP.PRESETS) do if p.id == id then return p end end
    return nil
end

-- a placement for this screen: point, x, y (UIParent units), scale
function LP.Resolve(place)
    local w, h = Screen()
    return place.point or "CENTER", math.floor((place.fx or 0) * w + 0.5), math.floor((place.fy or 0) * h + 0.5), place.scale
end

-- ============================================================
-- GHOSTS: where each target would land
-- ============================================================
-- For a preset: every target with a placement (or, for the default, its
-- default spot where known; else its current spot). Returns a list of
-- { target, point, x, y, w, h, moves }.
function LP.Ghosts(id, targets)
    local preset = LP.Preset(id)
    if not preset then return {} end
    targets = targets or LP.Targets()
    local out = {}
    for _, t in ipairs(targets) do
        local pl = preset.places and preset.places[t.key]
        local point, x, y, scale
        local moves = false
        if pl then
            point, x, y, scale = LP.Resolve(pl)
            moves = true
        elseif preset.reset then
            if t.default then point, x, y = t.default() end
            if point then moves = true end
        end
        if not point and t.current then point, x, y = t.current() end
        if point then
            local w, h = t.size()
            if scale and t.scalable then
                -- size() is at the current scale: show it at the preset's
                local cur = (t.scale and t.scale()) or 1
                if cur <= 0 then cur = 1 end
                w, h = w / cur * scale, h / cur * scale
            end
            out[#out + 1] = { target = t, point = point, x = x or 0, y = y or 0, w = w, h = h, moves = moves }
        end
    end
    -- a worked-out layout: its own places
    local arr = LP.Arrange and LP.Arrange(id, targets)
    if arr then
        local seen = {}
        for _, g in ipairs(out) do
            local ar = arr[g.target.key]
            if ar then
                g.point, g.x, g.y, g.w, g.h, g.moves = "BOTTOMLEFT", ar.l, ar.b, ar.w, ar.h, true
                seen[g.target.key] = true
            end
        end
        for _, t in ipairs(targets) do
            local ar = arr[t.key]
            if ar and not seen[t.key] then
                out[#out + 1] = { target = t, point = "BOTTOMLEFT", x = ar.l, y = ar.b, w = ar.w, h = ar.h, moves = true }
            end
        end
    end
    return out
end

-- ============================================================
-- BOXES: the layout as a picture of the screen (2026-12-05)
-- ============================================================
-- Zac, on the setup's layout step: "the layout picker is just fucked
-- completely in zui and the previews are weird". The small screens were
-- drawn from each frame's FIRST ANCHOR and its width in its own units: a
-- frame hung on a holder had no place at all, a scaled one the wrong size,
-- thirty small pieces (timers, alert spots) crowded every picture, and a
-- preset that moved none of them looked exactly like "Keep mine".
--
-- A picture is now made of RECTANGLES ON THE SCREEN, in the screen's own
-- units: where the frame really is (its drawn rectangle, scale and all),
-- and for a layout that places it, that same rectangle moved to the
-- layout's spot. Only the furniture is drawn - bars, unit frames, group
-- frames, meter, chat, minimap, and any piece big enough to matter - so a
-- picture reads as a screen; a small piece shows only when the layout
-- moves it. LP.Boxes(id) -> { { key, group, l, b, w, h, moves, kind } }.

-- a frame's drawn rectangle in UIParent's units (nil when it has none)
function RectOf(f)
    if not (f and f.GetLeft) then return nil end
    local ok, l, b, w, h = pcall(function() return f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight() end)
    if not ok or not (l and b and w and h) or w < 1 or h < 1 then return nil end
    local us = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    -- (a texture has no scale of its own: its numbers are in its owner's
    -- units. Read as the screen's they were off by the bar's Scale for a
    -- bar's caps - how far the caps reach past and hang below the buttons.)
    local fs = f.GetEffectiveScale and f:GetEffectiveScale()
    if not fs then
        local owner = f.GetParent and f:GetParent()
        fs = owner and owner.GetEffectiveScale and owner:GetEffectiveScale() or us
    end
    local k = (us > 0) and (fs / us) or 1
    return l * k, b * k, w * k, h * k
end
LP.RectOf = RectOf

-- the frame a target stands for (what is measured for the picture)
local function TargetFrame(t)
    local key = t.key
    if t.frame then return t.frame() end
    local kind, id = key:match("^(%a+):(.+)$")
    if kind == "mover" then
        for _, m in ipairs(ns.MOVERS or {}) do
            if m.key == id then return m.getFrame and m.getFrame() end
        end
    elseif kind == "uf" then
        local Z = _G.ZacUF
        return Z and Z.frames and Z.frames[id]
    elseif kind == "bar" then
        local AB = ns.Bars
        local h = AB and AB.headers and AB.headers[id]
        if h and AB.BoxOf then return (AB.BoxOf(h)) end
        return h and (h.overlay or h)
    elseif kind == "meter" then
        local found
        local Meter = ns.Meter
        if Meter and Meter.Windows and Meter.Windows.Each then
            pcall(Meter.Windows.Each, function(win) if tostring(win.id) == id then found = win.frame end end)
        end
        return found
    elseif key == "chat" then
        return _G.ChatFrame1
    end
    return nil
end

LP.TargetFrame = TargetFrame

-- a rectangle from an anchor point and offsets (the frame's own point on the screen's)
function Anchored(point, x, y, w, h, sw, sh)
    point = point or "CENTER"
    local ax = point:find("LEFT") and 0 or point:find("RIGHT") and sw or sw / 2
    local ay = point:find("TOP") and sh or point:find("BOTTOM") and 0 or sh / 2
    local px, py = ax + (x or 0), ay + (y or 0)
    local l = point:find("LEFT") and px or point:find("RIGHT") and (px - w) or (px - w / 2)
    local b = point:find("TOP") and (py - h) or point:find("BOTTOM") and py or (py - h / 2)
    return l, b
end

-- what kind of furniture a target is ("bar", "unit", "group", "window", "map", "piece")
local function KindOf(t)
    local key = t.key
    if key:find("^bar:") then return "bar" end
    if key == "uf:party" or key == "uf:raid" then return "group" end
    if key:find("^uf:") then return "unit" end
    if key:find("^meter:") or key == "chat" then return "window" end
    if key == "mover:minimap" then return "map" end
    if key:find("^hud:") then return "hud" end
    return "piece"
end

-- the whole block of group frames (alone, only one small frame of it is out)
-- `cell`: { width =, height = } in place of the saved cell size (a layout that
-- makes the raid frames smaller works its picture out before anything is saved)
local function GroupSize(t, cell)
    if t.block then return t.block(cell) end
    local w, h = t.size()
    local c = t.cfg and t.cfg()
    if type(c) ~= "table" or not (c.width and c.height) then return w, h end
    local cw, ch = (cell and cell.width) or c.width, (cell and cell.height) or c.height
    local k = ((ns.ScreenK and ns.ScreenK()) or 1) * (c.scale or 1)
    local rows = 5
    local gh = (rows * ch + (rows - 1) * (c.spacing or 0)) * k
    if t.key == "uf:party" then
        -- (a party in a row is five wide and one high)
        if c.growth == "RIGHT" then return (rows * cw + (rows - 1) * (c.spacing or 0)) * k, ch * k end
        return cw * k, gh
    end
    local cols = math.max(1, math.min(8, c.maxColumns or 8))
    -- (ZacUI's own raid drawn at another size for a small raid: Groups.lua's ns.RaidSizeScale)
    local UFZ = _G.ZacUF
    local rs = (t.key == "uf:raid" and UFZ and UFZ.RaidSizeScale and UFZ.RaidSizeScale()) or 1
    return (cols * cw + (cols - 1) * (c.columnSpacing or 0)) * k * rs, gh * rs
end

-- THE RAID FRAMES SIZED TO THE SCREEN (2026-12-05, Zac, a picture after
-- Healer: you and your target at the two far ends of the screen with nothing
-- between - "do you need to make the raid frames smaller by default or
-- something", then "the raid frames are just fucking huge overall i feel like
-- they could be legit half the size even more and still be good"; given half,
-- the same evening: "now on the right track with the raid frames but they are
-- way too tiny now"). So: about three quarters of their shipped size on his
-- screen, text at full size.
-- Every layout gives the raid frames a box, a share of the screen
-- (`raidFit`), and sets the size at which a FULL raid fits it. The size is
-- worked out from the frames' SHIPPED size (`t.full`), never from what they
-- happen to be: the same layout on the same screen always gives the same raid
-- frames, bigger or smaller than they were, and never bigger than shipped
-- (Healer alone may go a little over: `raidFit.max`).
--   1. the cells get smaller, keeping their shape, down to the lowest their
--      own size sliders go (`cellMin`) - and, where the text keeps its size
--      (ZacUI's own raid frames), never under about 54 x 24 pixels
--   2. frames with a size of their own on top (the old raid frames,
--      `hasScale`) then shrink as a whole, text and all - only when the cells
--      alone do not get there, and never so far that their names would be
--      under about 12 pixels on this screen
-- The old raid frames also take the layout's shape (`rows`: one row of
-- groups in the middle of the screen, two down its side).
-- Returns the new cell { width, height, rows?, scale? }, the block's size
-- with it and the change in words - or nil when they are that size already.
-- Nothing is saved here.
local function FitRaid(t, fit, sw, sh)
    local c = t and t.cfg and t.cfg()
    if not (fit and type(c) == "table" and c.width and c.height) then return nil end
    local boxW, boxH = fit.w * sw, fit.h * sh
    -- (how many pixels a unit is here: the floors below are in pixels,
    -- because a share of a small screen is not many of them)
    local physH
    if GetPhysicalScreenSize then physH = select(2, GetPhysicalScreenSize()) end
    local pxPerUnit = (type(physH) == "number" and physH > 0 and sh > 0) and (physH / sh) or 1.4
    local lim = t.cellMin or { width = 40, height = 18 }
    if not t.hasScale then
        -- (cells whose text does not shrink with them: never under about
        -- 54 x 24 pixels, room for six letters of a name)
        lim = { width = math.max(lim.width, math.ceil(54 / pxPerUnit)), height = math.max(lim.height, math.ceil(24 / pxPerUnit)) }
    end
    local full = t.full and t.full() or nil
    local fw = (full and tonumber(full.width)) or c.width
    local fh = (full and tonumber(full.height)) or c.height
    -- (a layout whose raid frames are its main thing may go over the shipped size: `max`)
    local grow = tonumber(fit.max) or 1
    if grow > 1 then fw, fh = math.floor(fw * grow + 0.5), math.floor(fh * grow + 0.5) end
    local cell = { width = fw, height = fh }
    if t.hasScale then cell.scale = 1 end
    if t.hasRows and fit.rows and c.grouped ~= false then cell.rows = fit.rows end
    local w, h = GroupSize(t, cell)
    if w > boxW + 0.5 or h > boxH + 0.5 then
        for pct = 99, 1, -1 do
            local nw = math.min(fw, math.max(lim.width, math.floor(fw * pct / 100 + 0.5)))
            local nh = math.min(fh, math.max(lim.height, math.floor(fh * pct / 100 + 0.5)))
            cell.width, cell.height = nw, nh
            w, h = GroupSize(t, cell)
            -- (done when it fits - or when the side that is still too long
            -- cannot get any shorter: the other side is then not shrunk for nothing)
            local wOver, hOver = w > boxW + 0.5, h > boxH + 0.5
            if (not wOver or nw <= lim.width) and (not hOver or nh <= lim.height) then break end
        end
    end
    if t.hasScale and (w > boxW + 0.5 or h > boxH + 0.5) then
        -- (a name is 10 units tall at full size: 12 pixels of it is the floor)
        local floorS = math.max(0.5, math.min(1, 1.2 / pxPerUnit))
        local want = math.floor(math.min(boxW / w, boxH / h) * 100) / 100
        local to = math.min(1, math.max(floorS, want))
        if to < 0.999 then
            cell.scale = to
            w, h = GroupSize(t, cell)
        end
    end
    -- what would change, against what is saved
    local nowS = tonumber(c.scale) or 1
    if not (nowS >= 0.3 and nowS <= 2) then nowS = 1 end
    local sameSize = cell.width == c.width and cell.height == c.height
    local sameScale = (not t.hasScale) or math.abs((cell.scale or 1) - nowS) < 0.005
    local sameRows = (not cell.rows) or (tonumber(c.rows) or 0) == cell.rows
    if sameRows then cell.rows = nil end
    if sameScale then cell.scale = nil end
    if sameSize and sameScale and sameRows then return nil end
    local how = ("cells %dx%d -> %dx%d"):format(c.width, c.height, cell.width, cell.height)
    if cell.rows then how = how .. (", %d row%s of groups"):format(cell.rows, cell.rows == 1 and "" or "s") end
    if cell.scale then how = how .. (", the whole block at %d%% (was %d%%)"):format(math.floor(cell.scale * 100 + 0.5), math.floor(nowS * 100 + 0.5)) end
    return cell, w, h, how
end

-- A BRAND-NEW SAVE'S RAID FRAMES (the unit frames call this once, for a save
-- made this login: Zacui_UnitFrames/Core/Core.lua). They start at the size
-- the Classic layout would give them on this screen, where they are; a save
-- that exists is never touched. `which`: "own" ZacUI's raid frames (whatever
-- the style is now: they are what another style draws later), "old" the old
-- raid frames of Classic WoW UI. Returns the change in words, or nil.
function LP.FreshRaid(which)
    local Z = _G.ZacUF
    if not (Z and type(Z.db) == "table") then return nil end
    local t
    if which == "old" then
        t = RaidTarget(Z)
        if not (t and t.block) then return nil end
    else
        t = UFTarget(Z, "raid", "Raid frames", function() return Z.db.raid end)
        if t then
            t.cellMin = { width = 30, height = 14 }
            t.full = function() return Z.defaults and Z.defaults.raid end
        end
    end
    local preset = LP.Preset("minimal")
    local fit = preset and preset.arrange and preset.arrange.raidFit
    if not (t and fit) then return nil end
    local sw, sh = Screen()
    local cell, _, _, how = FitRaid(t, { w = fit.w, h = fit.h }, sw, sh)
    if not cell then return nil end
    local c = t.cfg()
    c.width, c.height = cell.width, cell.height
    if cell.scale then c.scale = (math.abs(cell.scale - 1) > 0.001) and cell.scale or nil end
    return how
end

local function Hits(a, o, g)
    return a.l < o.l + o.w + g and o.l < a.l + a.w + g and a.b < o.b + o.h + g and o.b < a.b + a.h + g
end

-- The places of a worked-out layout on this screen: { [key] = { l, b, w, h,
-- scale } } in the screen's units (nil for a layout that is not worked out).
-- FRAMES THE GAME KEEPS IN ITS OWN HANDS (2026-12-05, Zac, a picture after
-- Healer on WoW Forever: "why is my player frame over my chat"). The chat
-- window was asked to the bottom corner and the game kept it where it was
-- (it clamps the chat clear of the edge; on some clients its own Edit Mode
-- owns the chat, the minimap, the buffs). The layout had worked the rest out
-- round the place it ASKED the chat to, so the player frame landed on the
-- real one. Now: after placing, every frame is measured; one that is not
-- where it was asked is remembered as staying put (LP.stubborn, for the
-- session), the layout is worked out again round where it really is, and
-- applied again. The chat is also taken with its tabs above and its edit box
-- below, not just the text area. A piece the movers say is the game's
-- (ns.MoverBlocked) is in the way where it stands.
LP.stubborn = {}
local CHAT_TOP, CHAT_BOT = 28, 34

function LP.Arrange(id, targets, fixed)
    local preset = LP.Preset(id)
    local A = preset and preset.arrange
    if not A then return nil end
    targets = targets or LP.Targets()
    fixed = fixed or LP.stubborn
    local sw, sh = Screen()
    local gap = math.max(4, math.floor(sh * (A.tight and 0.004 or 0.007) + 0.5))
    -- THE MARGIN AT THE SIDES, AND THE ONE AT THE BOTTOM AND TOP (2026-12-26).
    -- `inset` was one number for all four edges, a share of the screen's
    -- WIDTH: Big screen's 7% stood the bars an eighth of the way up a 16:9
    -- screen (more on a wider one), with you and your target on top of
    -- that, a third of the way up. Pulled in means from the SIDES - what a
    -- big screen needs is less far to look. The bottom and the top keep the
    -- usual margin, or a layout's own when that is smaller (Small screen).
    local edge = math.max(2, math.floor(sw * (A.inset or 0.006) + 0.5))
    local edgeY = math.max(2, math.floor(sw * math.min(A.inset or 0.006, 0.006) + 0.5))
    -- LESS AIR (2026-12-05, Zac: "and maybe just less space between things in
    -- general"). Between two things that are not bars there were three gaps;
    -- now two (`far`). The room kept under a unit frame for its cast bar was
    -- 2.8% of the screen's height, now 2.2%; you and your target stood 8.5%
    -- of the screen's width either side of the middle, now 7%.
    local far = gap * 2
    local CAST = math.floor(sh * 0.022 + 0.5)        -- room under a unit frame for its cast bar
    local byKey, taken, out = {}, {}, {}
    local log = {}
    LP.lastLog = log
    -- A SMALL PIECE NEVER PUSHES A FRAME AWAY (2026-12-05, Zac, a picture after
    -- "Classic": "why the fuck are my player and target frames like half way
    -- up my screen"). Every piece that was "out" counted as solid, and a piece
    -- is out whenever its holder is shown - the scrolling combat text's
    -- column beside the character is, with nothing to see in it. Your frame
    -- was asked beside the HUD, found that unseen column there, and was slid
    -- up until it was clear of it: half way up the screen. A piece is no
    -- longer in a frame's way at all: the frames go where the layout wants
    -- them and the piece steps aside (below).
    local outPieces = {}
    for _, t in ipairs(targets) do
        local kind = KindOf(t)
        local f = TargetFrame(t)
        local shown = f and f.IsShown and f:IsShown() or false
        local l, b, w, h = RectOf(f)
        if t.rect then l, b, w, h = t.rect() shown = l ~= nil end
        if t.shown then shown = t.shown() end           -- (a bar: the bar itself, not its box of buttons)
        if kind == "group" then w, h = GroupSize(t)
        elseif not w then w, h = t.size() end
        -- (a bar's end caps: its width with them, see `pad` on the bar targets)
        local padL, padR
        if t.pad and w and shown then
            local okP, pl, pr = pcall(t.pad)
            if okP and type(pl) == "number" and type(pr) == "number" and (pl > 0.5 or pr > 0.5) then
                padL, padR = pl, pr
                w = w + pl + pr
                if l then l = l - pl end
            end
        end
        local e = { t = t, kind = kind, shown = shown, w = w, h = h, l = l, b = b, padL = padL, padR = padR }
        -- (where it stands now; group frames by their whole block, hung from the top)
        if l then
            local _, _, _, fh = RectOf(f)
            e.cur = { l = l, b = (kind == "group" and fh) and (b + fh - h) or b, w = w, h = h }
        end
        -- BIGGER AND SMALLER ARE MEASURED FROM EACH BAR'S OWN SIZE (2026-12-26).
        -- `barScale` was the size itself, the same for every bar: under Big
        -- screen ("bigger bars") the stance bar, at 1.5, came out SMALLER at
        -- 1.15, and the micro menu, at 0.8, nearly half as big again. It is a
        -- factor on the bar's own size (`ownScale` on the bar targets), so
        -- every bar keeps its proportion to the others, picking a layout
        -- twice changes nothing the second time, and a layout with no factor
        -- (Classic, Healer) gives the bars their own size back after Big or
        -- Small - each layout is the same picture whatever was picked before.
        if kind == "bar" and t.scalable and t.ownScale and w and shown then
            local cur = (t.scale and t.scale()) or 1
            if cur <= 0 then cur = 1 end
            local own = t.ownScale()
            if t.rowSlot and t.tall then
                -- (bar 1 beside the game's menu and bags: see RowSlot)
                local okS, slot = pcall(t.rowSlot)
                local okT, tall = pcall(t.tall)
                if okS and okT and type(slot) == "number" and type(tall) == "number" and tall > 0
                    and slot / tall > own + 0.02 then
                    own = slot / tall
                end
            end
            local to = own * (A.barScale or 1)
            if math.abs(to - cur) >= 0.005 or A.barScale then
                e.w, e.h, e.scale = w / cur * to, h / cur * to, to
                if padL then e.padL, e.padR = padL / cur * to, padR / cur * to end
            end
        end
        byKey[t.key] = e
        if t.key == "chat" and e.h then e.h = e.h + CHAT_TOP end
        -- what the layout leaves alone and is out right now stays in the way
        if kind == "piece" and l and Out(f) then outPieces[#outPieces + 1] = { l = l, b = b, w = w, h = h, key = t.key } end
        -- ...and so does a frame the game would not let go of
        if (fixed[t.key] or t.game or (kind == "hud" and not t.shift)) and l then
            local r = { l = l, b = b, w = w, h = h }
            if t.key == "chat" then r.b, r.h = b - CHAT_BOT, h + CHAT_BOT + CHAT_TOP end
            r.key = t.key
            -- (the game's own rows hold their place against everything, bars too)
            r.held = (kind == "window" or kind == "map" or t.game) or nil
            taken[#taken + 1] = r
            e.fixed = { l = l, b = b, w = w, h = h }
        end
    end
    -- the game's own pieces (the movers leave them alone on this client)
    for _, m in ipairs(ns.MOVERS or {}) do
        local f = m.getFrame and m.getFrame()
        if f and ns.MoverBlocked and ns.MoverBlocked(m.key, f) and Out(f) then
            local l, b, w, h = RectOf(f)
            -- (a frame of the game's that says it covers a great part of the
            -- screen is a holder, not something that is drawn there)
            if l and w * h <= sw * sh * 0.12 then taken[#taken + 1] = { l = l, b = b, w = w, h = h } end
        end
    end
    -- one frame onto its spot; `dir` is the way it gives when something is there
    local function Put(key, l, b, dir, padB)
        local e = byKey[key]
        if not (e and e.w and e.h) then return nil end
        if e.fixed then return e.fixed end           -- (stays where the game has it)
        if e.kind == "bar" and not e.shown then return nil end
        padB = padB or 0
        local r = { l = l, b = b - padB, w = e.w, h = e.h + padB, key = key }
        -- A BAR ONLY GIVES WAY TO ANOTHER BAR (2026-12-05, Zac, two pictures
        -- after "Classic": the player and target frames, then the HUD, more
        -- than half way up the screen). The bars are stacked first and the
        -- top of their stack is what the HUD and the frames are stood on. A
        -- bar slid "up" clear of anything in its way - and an unseen piece
        -- counted as in its way - so one empty bar ended half way up the
        -- screen, and the stack's "top" with it. A bar now gives way only to
        -- another bar, or to a window the game itself is holding in place
        -- (the chat that would not move: seen, and no taller than itself).
        local isBar = e.kind == "bar"
        local function InWay(o) return not isBar or o.held or (o.key and tostring(o.key):find("^bar:")) end
        local asked = { l = r.l, b = r.b }
        local function Clamp()
            r.l = math.max(0, math.min(sw - r.w, r.l))
            r.b = math.max(0, math.min(sh - r.h, r.b))
        end
        Clamp()
        for _ = 1, 60 do
            local hit
            for _, o in ipairs(taken) do if InWay(o) and Hits(r, o, gap - 0.5) then hit = o break end end
            if not hit then break end
            r.hit = r.hit or tostring(hit.key or "something of the game's")
            if dir == "up" then r.b = hit.b + hit.h + gap
            elseif dir == "down" then r.b = hit.b - r.h - gap
            elseif dir == "left" then r.l = hit.l - r.w - gap
            else r.l = hit.l + hit.w + gap end
            -- (run out of screen that way: the other way up instead)
            if r.l < 0 or r.l + r.w > sw then r.l = math.max(0, math.min(sw - r.w, r.l)) dir = "up" end
            if r.b < 0 or r.b + r.h > sh then Clamp() break end
        end
        -- no room for it anywhere that way: it stays where it is rather than on top of something
        for _, o in ipairs(taken) do
            if InWay(o) and Hits(r, o, -0.5) then
                log[#log + 1] = ("%s: no room (asked %.0f,%.0f going %s; in its way: %s)"):format(key, asked.l, asked.b, tostring(dir), tostring(o.key or "something of the game's"))
                return nil
            end
        end
        taken[#taken + 1] = r
        local res = { l = r.l, b = r.b + padB, w = e.w, h = e.h, scale = e.scale, cell = e.cell, padL = e.padL, padR = e.padR }
        out[key] = res
        log[#log + 1] = ("%s: %.0f,%.0f %.0fx%.0f%s"):format(key, res.l, res.b, res.w, res.h,
            r.hit and (" (asked %.0f,%.0f; moved %s off %s)"):format(asked.l, asked.b + padB, tostring(dir), r.hit) or "")
        return res
    end
    local function Wd(key) local e = byKey[key] return e and e.w or 0 end
    local function Ht(key) local e = byKey[key] return e and e.h or 0 end
    -- is this spot free as it stands (nothing to slide away from)?
    local function Clear(key, l, b, padB)
        local e = byKey[key]
        if not (e and e.w and e.h) or e.fixed then return true end
        padB = padB or 0
        local r = { l = l, b = b - padB, w = e.w, h = e.h + padB }
        if r.l < edge or r.l + r.w > sw - edge or r.b < 0 or r.b + r.h > sh then return false end
        for _, o in ipairs(taken) do if Hits(r, o, gap - 0.5) then return false end end
        return true
    end
    -- the first of several spots that works: { l, b, dir, padB }; a spot with
    -- no `dir` is taken only when it is free as it stands
    -- sp[5]: no higher than this (a spot that ends above it is not taken)
    local function PutFirst(key, spots)
        for _, sp in ipairs(spots) do
            if sp[3] or Clear(key, sp[1], sp[2], sp[4]) then
                local n = #taken
                local r = Put(key, sp[1], sp[2], sp[3] or "up", sp[4])
                if r and sp[5] and not r.fixed and r.b + r.h > sp[5] and #taken == n + 1 then
                    table.remove(taken)
                    out[key] = nil
                    r = nil
                end
                if r then return r end
            end
        end
        return nil
    end
    local cx = sw / 2

    -- (`bars = "sides"`: do the flat bars fit in a column either side of raid
    -- frames this wide, standing at the bottom in the middle - between them
    -- and the screen's edge on the left, the micro menu and the bags on the
    -- right? See THE RAID FRAMES AT THE BOTTOM below.)
    local function SidesFit(rw)
        -- (each column by its own widest bar: three to the left, three to
        -- the right, the next three left again - as they are then stood)
        local wL, wR, n = 0, 0, 0
        for i = 1, 10 do
            local e = byKey["bar:bar" .. i]
            if e and e.shown and e.w and e.w >= e.h then
                n = n + 1
                if math.floor((n - 1) / 3) % 2 == 0 then wL = math.max(wL, e.w) else wR = math.max(wR, e.w) end
            end
        end
        if n == 0 or not (rw and rw > 0) then return false end
        local corner = 0
        for _, k in ipairs({ "bar:bagbar", "bar:micro" }) do
            local e = byKey[k]
            if e and e.shown and e.w then corner = corner + e.w + gap end
        end
        return cx + rw / 2 + gap * 2 + wR + corner + edge <= sw and cx - rw / 2 - gap * 2 - wL >= edge
    end
    -- the raid frames sized to the screen (FitRaid, above)
    do
        local re = byKey["uf:raid"]
        if A.raidFit and re and re.w and re.h and not re.fixed then
            local fit = A.raidFit
            local cell, w, h, how = FitRaid(re.t, fit, sw, sh)
            -- (the big raid frames are for the bottom of the screen with the
            -- bars beside them; where the bars do not fit there the raid
            -- frames stand on the bars, and take the smaller box for that)
            if A.bars == "sides" and A.raidFitStack and not SidesFit(cell and w or re.w) then
                fit = A.raidFitStack
                cell, w, h, how = FitRaid(re.t, fit, sw, sh)
            end
            if cell then
                re.cell, re.w, re.h = cell, w, h
                log[#log + 1] = ("uf:raid: %s, so a full raid takes %.0fx%.0f (its box here: %.0fx%.0f)"):format(
                    how, w, h, fit.w * sw, fit.h * sh)
            end
        end
    end

    local function Unput(key)
        for i = #taken, 1, -1 do if taken[i].key == key then table.remove(taken, i) break end end
        out[key] = nil
    end
    -- the bars: the flat ones in up to three columns from the bottom (three high
    -- in the middle, then three to its right, three to its left, the rest on
    -- top), the tall ones in from the right edge
    -- THE BARS' BOTTOM ROW (`barY`): the margin - one line for the whole row
    -- (the columns, the stance bar, the menu and the bags) - and never so
    -- low that a bar's own art (button borders, the bar's frame) is cut by
    -- the screen's edge (ROW_FLOOR, times the bar's size). The row is NOT
    -- placed by the caps any more (2026-12-26): three tries at moving the
    -- bar to make the gryphons meet the edge gave a gap, then sunk
    -- gryphons, then buttons off the screen. The caps stand on the edge by
    -- themselves now (AB.KitSeatCaps), whatever line the bar is on.
    local ROW_FLOOR = 5
    local barY = math.max(edgeY, ROW_FLOOR)
    local flat, y, stackTop, stackW, rightX = {}, barY, barY, 0, sw - edge
    for n = 1, 10 do
        local key = "bar:bar" .. n
        local e = byKey[key]
        if e and e.shown and e.w then
            if e.w >= e.h then flat[#flat + 1] = key
            else
                local r = Put(key, rightX - e.w, sh / 2 - e.h / 2, "left")
                if r then rightX = r.l - gap end
            end
        end
    end
    -- THE RAID FRAMES AT THE BOTTOM, THE BARS EITHER SIDE (`bars = "sides"`,
    -- Healer; 2026-12-05, Zac: "maybe move the action bars somewhere else so
    -- you can move the raid frames down more and then the class hud above
    -- that"). The raid frames take the bars' place at the bottom in the
    -- middle; the flat bars go in two columns beside them, three and three,
    -- the rest on top of those; the pet bar and the stance bar over the right
    -- column. Only when both columns fit between the raid frames
    -- and the screen's corners (the micro menu and the bags keep theirs):
    -- on a narrower screen the bars stay in the middle and the raid frames
    -- stand on them, as before.
    local sideRaid
    if A.bars == "sides" and byKey["uf:raid"] and not byKey["uf:raid"].fixed and #flat > 0 then
        local rw = Wd("uf:raid")
        if SidesFit(rw) then
            -- (at the bottom, or just over what the game keeps there - its
            -- micro menu and bags on WoW Forever - but never lifted far)
            local r = Put("uf:raid", cx - rw / 2, edgeY, "up")
            if r and r.b <= sh * 0.09 and math.abs(r.l - (cx - rw / 2)) < 1 then sideRaid = r
            elseif r then Unput("uf:raid") end
        end
    end
    local sideY
    if sideRaid then
        sideY = { barY, barY }
        for i, key in ipairs(flat) do
            local e = byKey[key]
            local side = (math.floor((i - 1) / 3) % 2 == 0) and 1 or 2
            local x = (side == 1) and (sideRaid.l - gap * 2 - e.w) or (sideRaid.l + sideRaid.w + gap * 2)
            local r = Put(key, x, sideY[side], "up")
            if r then sideY[side] = r.b + r.h + gap end
        end
        flat = {}
        stackTop = sideRaid.b + sideRaid.h
        log[#log + 1] = ("bars either side of the raid frames (%.0f wide, at the bottom)"):format(sideRaid.w)
    end
    -- BAR 1 IN THE GAME'S OWN ROW (2026-12-26, Zac, two pictures after Big and
    -- Small screen on WoW Forever: "why isnt this shit all within the blizzard
    -- art? also why does 1 bar have to be above the stance icon"). Where the
    -- game keeps its own micro menu and bags (AB.GameExtras) they stand in a
    -- row at the bottom that nothing can move, and the game's own main bar
    -- hangs off that row's left end: bar, menu and bags are ONE strip, a cap
    -- at each end (the bars' starting layout puts bar 1 there, AB.DockRow).
    -- The layouts built their block of bars in the middle of the screen as
    -- if the row were not there: bar 1 ran into it, was lifted over it with
    -- its own two caps, and the stance bar was left on the bottom line
    -- below. Now, with that row on the bars' bottom line, bar 1 is seated
    -- against the menu (AB.ROW_GAP clear, as the game has its own), its far
    -- cap is the strip's (AB.KitStripEnd carries it to the row's end once
    -- the bars are applied), the stance bar stands on the same line at bar
    -- 1's other end, bars 2 and 3 go up from bar 1 and the next column up
    -- from the menu.
    -- ON THE ROW'S OWN LINE (the same day, Zac's next pictures: "almost just
    -- some overlap issues now and the artwork not connected to the bottom of
    -- the screen"). Bar 1 was seated on the layout's bottom margin - under
    -- Small screen 5 off the screen's edge, with the game's menu 11 off it:
    -- two heights in one strip, each piece's frame art cutting into the
    -- next. The row is the game's and its line is the game's: bar 1's
    -- buttons stand on the menu's own bottom line (as the game hangs its own
    -- bar on it), whatever the layout's margin is.
    local dock
    do
        local g, e1 = byKey["bar:game1"], byKey["bar:bar1"]
        if not sideRaid and flat[1] == "bar:bar1" and g and g.fixed and e1 and e1.w and not e1.fixed then
            local ABk = ns.Bars
            local padL = e1.padL or 0
            local bw = e1.w - padL - (e1.padR or 0)                  -- (the buttons)
            local l = g.fixed.l - ((ABk and ABk.ROW_GAP) or 4.5) - bw
            -- The row's line for bar 1: the menu's own bottom line, and never
            -- lower than keeps the bar's own art on the screen (some looks'
            -- menu buttons measure down to the screen's edge).
            local line = math.max(g.fixed.b, ROW_FLOOR * (tonumber(e1.scale) or 1))
            -- (a row at the bottom of the screen: one the player has put
            -- somewhere else in the game's Edit Mode is not the bars' row)
            if l - padL >= 0 and g.fixed.b < sh * 0.12 then
                e1.padR, e1.w = nil, bw + padL
                local r = { l = l - padL, b = line, w = e1.w, h = e1.h, key = "bar:bar1" }
                taken[#taken + 1] = r
                out["bar:bar1"] = { l = r.l, b = r.b, w = r.w, h = r.h, scale = e1.scale, padL = e1.padL }
                local gb = byKey["bar:game2"]
                local rowR = (gb and gb.fixed) and math.max(g.fixed.l + g.fixed.w, gb.fixed.l + gb.fixed.w) or (g.fixed.l + g.fixed.w)
                dock = { l = l, bw = bw, left = r.l, b = line, top = line + e1.h, menuL = g.fixed.l, right = rowR }
                barY = line
                stackTop = math.max(stackTop, dock.top)
                log[#log + 1] = ("bar:bar1: %.0f,%.0f %.0fx%.0f, in the game's row (against the menu at %.0f, on its line at %.0f)"):format(r.l, r.b, r.w, r.h, g.fixed.l, line)
            end
        end
    end
    -- THE XP BAR OVER BAR 1 IS IN THE WAY TOO (2026-12-26). Under a game look
    -- the game's XP / reputation bar is seated on bar 1, over the whole row
    -- where there is one (AB_Extras' seat), and goes where bar 1 goes. The
    -- layouts stood bar 2 straight on bar 1's top: on the XP bar. The room
    -- it takes over bar 1 (how far above bar 1's buttons it ends, as it
    -- stands now) is kept clear over bar 1's new place, across the row.
    local xpRoom
    do
        local xs, e1 = byKey["bar:status"], byKey["bar:bar1"]
        if xs and xs.t.band and e1 and e1.cur and e1.shown then
            local okB, bl, bb, bwid, bh, upNow = pcall(xs.t.band)
            local f1 = TargetFrame(e1.t)
            local _, b1, _, h1 = RectOf(f1)
            if okB and bl and b1 and bb >= b1 + h1 - 1 and bb - (b1 + h1) < h1 * 2 then
                local k1 = (h1 > 0) and (e1.h / h1) or 1               -- (bar 1's size after the layout)
                -- (its seat over bar 1 grows with bar 1; its lift over a
                -- taller row is that row's, worked out for bar 1's new place)
                local seat = math.max(0, bb - (b1 + h1) - (upNow or 0)) * k1
                local up = 0
                if dock then
                    local g, gb = byKey["bar:game1"], byKey["bar:game2"]
                    local rowTop = g.fixed.b + g.fixed.h
                    if gb and gb.fixed then rowTop = math.max(rowTop, gb.fixed.b + gb.fixed.h) end
                    up = math.max(0, rowTop - (dock.b + e1.h))
                end
                xpRoom = seat + up + bh
            end
        end
    end
    local function XpBand(r1, right)
        if not (xpRoom and r1) then return 0 end
        local band = { l = r1.l, b = r1.b + r1.h, w = math.max(r1.w, (right or 0) - r1.l), h = xpRoom, key = "bar:status", held = true }
        taken[#taken + 1] = band
        stackTop = math.max(stackTop, band.b + band.h)
        log[#log + 1] = ("the XP bar over bar 1: %.0f,%.0f %.0fx%.0f kept clear"):format(band.l, band.b, band.w, band.h)
        return xpRoom
    end
    if dock then dock.top = dock.top + XpBand(out["bar:bar1"], dock.right) end
    -- (the columns stand side by side as one block in the middle of the screen,
    -- each as wide as its own widest bar)
    local nc = math.max(1, math.min(3, math.ceil(#flat / 3)))
    local function ColOf(i) return (nc == 1) and 1 or math.min(nc, math.floor((i - 1) / 3) + 1) end
    local colW = { 0, 0, 0 }
    for i, key in ipairs(flat) do local c = ColOf(i) colW[c] = math.max(colW[c], byKey[key].w) end
    local total = 0
    for c = 1, nc do total = total + colW[c] + (c > 1 and gap or 0) end
    if nc > 1 and total > sw - 2 * edge then
        nc, total, colW[1] = 1, math.max(colW[1], colW[2], colW[3]), math.max(colW[1], colW[2], colW[3])
    end
    local colX, x0 = {}, cx - total / 2
    for c = 1, nc do colX[c] = x0 x0 = x0 + colW[c] + gap end
    local colY = { barY, barY, barY }
    if dock then
        -- (the first column over bar 1's buttons, the next ones from the menu's left end on)
        colW[1], colX[1], colY[1] = dock.bw, dock.l, dock.top + gap
        local x2 = dock.menuL
        for c = 2, nc do colX[c] = x2 x2 = x2 + colW[c] + gap end
    end
    for i, key in ipairs(flat) do
        local e = byKey[key]
        local col = ColOf(i)
        local r = not (dock and i == 1) and Put(key, colX[col] + (colW[col] - e.w) / 2, colY[col], "up")
        if r then
            colY[col] = r.b + r.h + gap
            stackTop = math.max(stackTop, r.b + r.h)
            if key == "bar:bar1" and not r.fixed then colY[col] = colY[col] + XpBand(r) end
        end
    end
    stackW = total
    colY[1] = stackTop + gap
    y = colY[1]
    local pet
    if sideRaid then
        -- (the pet bar and the stance bar side by side over the right column:
        -- over the left one they would lift the chat half way up the screen)
        stackW = sideRaid.w
        local rx = sideRaid.l + sideRaid.w + gap * 2
        local pr = Put("bar:pet", rx, sideY[2], "up")
        Put("bar:stance", pr and (pr.l + pr.w + gap) or rx, sideY[2], "up")
    else
        pet = Put("bar:pet", cx - Wd("bar:pet") / 2, y, "up")
    end
    if pet then stackTop = math.max(stackTop, pet.b + pet.h) end
    -- (what the HUD and your frames stand on. Ten bars in three columns are
    -- four high at the most, a fifth of the screen: a "top" above a third of
    -- the screen is a bar that is somewhere it should not be, and nothing is
    -- stood on that)
    local base = math.min(stackTop, sh * 0.34)
    log[#log + 1] = ("screen %.0fx%.0f, bars' top %.0f, base %.0f, gap %.0f, edge %.0f at the sides, %.0f at the bottom and top"):format(sw, sh, stackTop, base, gap, edge, edgeY)
    if dock then
        Put("bar:stance", dock.left - gap * 2 - Wd("bar:stance"), dock.b, "left")
    elseif not sideRaid then
        Put("bar:stance", cx - stackW / 2 - gap * 2 - Wd("bar:stance"), barY, "left")
    end
    -- the corners
    local bag = Put("bar:bagbar", sw - edge - Wd("bar:bagbar"), barY, "left")
    local micro = Put("bar:micro", (bag and bag.l or (sw - edge)) - gap - Wd("bar:micro"), barY, "left")
    Put("mover:minimap", sw - edge - Wd("mover:minimap"), sh - edgeY - Ht("mover:minimap"), "down")
    local chat = Put("chat", edge, edgeY + CHAT_BOT, "up", CHAT_BOT)
    local chatTop = edgeY
    if chat then
        if not (byKey.chat and byKey.chat.fixed) then chat.h = chat.h - CHAT_TOP end   -- (the window itself, under its tabs)
        chatTop = chat.b + chat.h + CHAT_TOP
    end
    local my = barY + math.max(bag and bag.h or 0, micro and micro.h or 0) + gap
    local meters = {}
    for key in pairs(byKey) do if key:find("^meter:") then meters[#meters + 1] = key end end
    table.sort(meters)
    local function PutMeters()
        for _, key in ipairs(meters) do
            if not out[key] then
                local r = Put(key, sw - edge - Wd(key), my, "up")
                if r then my = r.b + r.h + gap end
            end
        end
    end
    -- (Healer with a class HUD: the row along the bottom is laid first and
    -- the meter goes up above its right end, see THE ROW below)
    local hasHud = false
    for _, e in pairs(byKey) do if e.kind == "hud" and e.l and not e.fixed then hasHud = true end end
    local meterLater = (A.raid == "center") and hasHud
    if not meterLater then PutMeters() end
    -- a class HUD keeps its place unless something already put down needs the
    -- room (then it goes up, clear of it); the frames after it go round it
    local huds = {}
    for key, e in pairs(byKey) do if e.kind == "hud" and e.l then huds[#huds + 1] = key end end
    table.sort(huds)
    local hud
    local function PutHuds()
        for _, key in ipairs(huds) do
          if not out[key] then
            local e = byKey[key]
            -- IN THE MIDDLE, BETWEEN YOU AND YOUR TARGET (Zac: "for the most
            -- part it should be inbetween player and target frame like how i
            -- have it setup on era"). It keeps its place when that is already
            -- about the middle, over the bars and under the character; else
            -- it goes to the middle just over the bars. Something in its way
            -- (the healer's raid frames): up clear of it, else down.
            local l, b = e.l, e.b
            local limit = (A.raid ~= "center") and sh * 0.5 or nil
            if not hud and sideRaid then
                -- (the raid frames at the bottom: the HUD right over them, in the middle)
                l, b = cx - e.w / 2, sideRaid.b + sideRaid.h + far
            elseif not hud then
                if math.abs((l + e.w / 2) - cx) > sw * 0.04 then l = cx - e.w / 2 end
                -- (it has to move: back under the character, where a HUD
                -- stands when it is first switched on - not down on the bars)
                if b < base + far or b + e.h > sh * 0.5 - sh * 0.03 then
                    b = math.max(base + far + gap, sh * 0.255)
                    if b + e.h > sh * 0.47 then b = math.max(base + far + gap, sh * 0.47 - e.h) end
                end
            end
            -- (never up over the middle of the screen in the layouts with the
            -- raid on the left; with nowhere to go it stays where it is and
            -- the frames still go round it)
            local r = PutFirst(key, { { l, b, nil, nil, limit }, { l, b, "up", nil, limit }, { l, b, "down", nil, limit } })
            if not r and e.cur then
                r = { l = e.cur.l, b = e.cur.b, w = e.cur.w, h = e.cur.h }
                taken[#taken + 1] = { l = r.l, b = r.b, w = r.w, h = r.h, key = key }
                log[#log + 1] = key .. ": stays where it is"
            end
            if r and not hud then hud = r end
          end
        end
    end
    -- the group frames, then you and your target round them
    local raid
    local frameY = base + far + CAST
    local spread = sw * 0.07                   -- you and your target: this far either side of the middle
    -- YOU AND YOUR TARGET ARE A PAIR (2026-12-05, Zac's Healer picture: his
    -- target just over the raid frames and himself at the left edge of the
    -- screen, half as high again - something stood in his spot, so he alone
    -- was slid away, into the chat and up over it). Both spots are tried
    -- together: at the height asked, then at each height that clears what is
    -- in the way of either, up to `top`. Returns both, or nothing (then each
    -- finds a place on its own, as before).
    local function PutPair(px, tx, y, top)
        if not (byKey["uf:player"] and byKey["uf:target"]) then return nil end
        if byKey["uf:player"].fixed or byKey["uf:target"].fixed then return nil end
        local pw, ph = Wd("uf:player"), Ht("uf:player")
        local tw, th = Wd("uf:target"), Ht("uf:target")
        local tries = { y }
        for _, o in ipairs(taken) do
            local over = (o.l < px + pw + gap and px < o.l + o.w + gap) or (o.l < tx + tw + gap and tx < o.l + o.w + gap)
            local up = o.b + o.h + gap + CAST
            if over and up > y and up + math.max(ph, th) <= top then tries[#tries + 1] = up end
        end
        table.sort(tries)
        for _, ty in ipairs(tries) do
            if Clear("uf:player", px, ty, CAST) and Clear("uf:target", tx, ty + (ph - th) / 2, CAST) then
                local p = Put("uf:player", px, ty, "up", CAST)
                local t = p and Put("uf:target", tx, ty + (ph - th) / 2, "up", CAST)
                if p and t then return p, t end
                if p then Unput("uf:player") end
                return nil
            end
        end
        return nil
    end
    if A.raid == "center" then
        -- THE ROW (2026-12-05, Zac: "for the healer ui the player and target
        -- frames are just way too high up", and a class HUD over a 40-man
        -- block stood over the character). When the HUD cannot go above the
        -- raid frames without passing the middle of the screen, the raid
        -- frames and the HUD share the row along the bottom: the raid
        -- frames, the HUD on their right, your target beyond it - the pair
        -- in the middle of the screen, moved right clear of the chat when it
        -- reaches under them. It is used only when all three fit; the meter
        -- is then stood above the row's right end.
        local hudSide
        raid = sideRaid
        do
            local hk = huds[1]
            local e = hk and byKey[hk]
            local rw, rh = Wd("uf:raid"), Ht("uf:raid")
            if not raid and e and not e.fixed and rw > 0 and stackTop + far + rh + far + e.h > sh * 0.55 then
                local rowW = rw + far + e.w
                local r = Put("uf:raid", cx - rowW / 2, stackTop + far, "right")
                local okRow = false
                if r and math.abs(r.b - (stackTop + far)) < 1 then
                    local hx = r.l + r.w + far
                    local hy = math.max(r.b, r.b + (r.h - e.h) / 2)
                    local tx = hx + e.w + far
                    local ty = hy + e.h / 2 - Ht("uf:target") / 2
                    if Clear(hk, hx, hy) then
                        local h2 = Put(hk, hx, hy, "up")
                        if h2 and (byKey["uf:target"] == nil or Clear("uf:target", tx, ty, CAST)) then
                            raid, hud, hudSide, okRow = r, h2, "right", true
                        elseif h2 then
                            Unput(hk)
                        end
                    end
                end
                if r and not okRow then Unput("uf:raid") end
            end
        end
        if not raid then raid = Put("uf:raid", cx - Wd("uf:raid") / 2, stackTop + far, "up") end
        -- A CLASS HUD AND A TALL RAID BLOCK (2026-12-05: over a 40-man block
        -- the HUD stood above the middle of the screen, on the character).
        -- When "above the raid frames" would be that high, the HUD goes
        -- BESIDE them instead - on their right, else their left, level with
        -- their middle - so the row along the bottom reads: you, the raid
        -- frames, the HUD, your target. Only with no room beside (a raid
        -- block nearly as wide as the screen) is it still put above.
        do
            local key = huds[1]
            local e = key and byKey[key]
            if raid and not hudSide and e and not e.fixed and raid.b + raid.h + far + e.h > sh * 0.55 then
                -- (only when the whole row fits as it stands: the HUD at one
                -- end of the raid frames AND the frame that then goes beyond
                -- it. An end with a meter or the chat on it: the HUD goes
                -- above the raid frames after all, and you and your target
                -- keep the two ends, low)
                local by = math.max(raid.b, raid.b + (raid.h - e.h) / 2)
                local mid = by + e.h / 2
                for _, side in ipairs({ "right", "left" }) do
                    local x = (side == "right") and (raid.l + raid.w + far) or (raid.l - far - e.w)
                    local frame = (side == "right") and "uf:target" or "uf:player"
                    local fx = (side == "right") and (x + e.w + far) or (x - far - Wd(frame))
                    if not hud and Clear(key, x, by) then
                        local n = #taken
                        local r = Put(key, x, by, "up")
                        if r and Clear(frame, fx, mid - Ht(frame) / 2, CAST) then
                            hud, hudSide = r, side
                        elseif r and #taken == n + 1 then
                            table.remove(taken)
                            out[key] = nil
                        end
                    end
                end
            end
        end
        PutHuds()
        local ly = (raid and raid.b or frameY) + CAST
        local pl = (raid and raid.l or cx - spread) - far - Wd("uf:player")
        local tl = (raid and (raid.l + raid.w) or cx + spread) + far
        local player, target
        -- (a class HUD pushed up over the raid frames can stand high: you and
        -- your target go beside it only while that keeps them in the lower
        -- half of the screen, else beside the raid frames as without a HUD)
        -- YOU AND YOUR TARGET STAY LOW (2026-12-05, Zac: "for the healer ui the
        -- player and target frames are just way too high up tbh"). They stand
        -- at the two ends of the row along the bottom. An end that is taken
        -- (the chat reaches under it): UP beside the raid frames until it is
        -- clear, no higher than the raid frames' own top. Only with no room
        -- beside at all do they go above the raid frames.
        local function Flank(leftEnd, rightEnd, py, ty)
            local top = raid.b + raid.h
            local ay = top + far + CAST
            local px, tx = leftEnd - far - Wd("uf:player"), rightEnd + far
            player = PutFirst("uf:player", { { px, py, nil, CAST }, { px, py, "up", CAST, top },
                { cx - spread - Wd("uf:player"), ay, "left", CAST } })
            -- (the two at one height: your target where you ended up, when that is free)
            if player and math.abs(player.b - py) > 1 and player.b + player.h <= top then
                ty = player.b + (Ht("uf:player") - Ht("uf:target")) / 2
            end
            target = PutFirst("uf:target", { { tx, ty, nil, CAST }, { tx, ty, "up", CAST, top },
                { cx + spread, ay, "right", CAST } })
            -- (...and you where your target ended up, when it was the one that had to go up)
            if player and target and target.b > player.b + 1 and target.b + target.h <= top
                and math.abs(player.l - px) < 1 then
                local n
                for i, o in ipairs(taken) do if o.key == "uf:player" then n = i end end
                if n then
                    table.remove(taken, n)
                    out["uf:player"] = nil
                    local wantB = target.b + (Ht("uf:target") - Ht("uf:player")) / 2
                    player = PutFirst("uf:player", { { px, wantB, nil, CAST }, { px, py, nil, CAST }, { px, py, "up", CAST, top } })
                end
            end
        end
        if hud and hudSide then
            -- (the HUD beside the raid frames: the row is you, the raid
            -- frames and the HUD, your target - level with the HUD's middle)
            Flank(math.min(raid.l, hud.l), math.max(raid.l + raid.w, hud.l + hud.w),
                hud.b + hud.h / 2 - Ht("uf:player") / 2, hud.b + hud.h / 2 - Ht("uf:target") / 2)
        elseif hud and hud.b + hud.h / 2 + Ht("uf:player") / 2 <= sh * 0.5 then
            -- (a class HUD: you on its left, your target on its right, level with its middle)
            -- (something already there - the chat on a narrow screen: up beside the HUD, not off to the edge)
            -- (in Healer the HUD stands over the raid frames: you and your
            -- target at its foot, as low as they go beside it)
            local px, py = hud.l - far - Wd("uf:player"), hud.b + CAST
            local tx, ty = hud.l + hud.w + far, hud.b + CAST
            -- (never up past the middle of the screen: outward instead)
            local top = sh * 0.5
            player, target = PutPair(px, tx, py, top)
            if not player then
            player = PutFirst("uf:player", { { px, py, nil, CAST }, { px, py, "up", CAST, top }, { px, py, "left", CAST, top },
                { cx - spread - Wd("uf:player"), frameY, "left", CAST } })
            -- (the two at one height: your target where you ended up, when that is free)
            if player and math.abs(player.b - py) > 1 then ty = player.b + (Ht("uf:player") - Ht("uf:target")) / 2 end
            target = PutFirst("uf:target", { { tx, ty, nil, CAST }, { tx, ty, "up", CAST, top }, { tx, ty, "right", CAST, top },
                { cx + spread, frameY, "right", CAST } })
            end
        elseif raid and raid.b + raid.h + far + CAST + math.max(Ht("uf:player"), Ht("uf:target")) <= sh * 0.45 then
            -- (just over the raid frames, either side of the middle: the
            -- usual healer's row, now that the raid frames leave the room)
            local ay = raid.b + raid.h + far + CAST
            player, target = PutPair(cx - spread - Wd("uf:player"), cx + spread, ay, sh * 0.5)
            if not player then
                player = PutFirst("uf:player", { { cx - spread - Wd("uf:player"), ay, nil, CAST }, { cx - spread - Wd("uf:player"), ay, "left", CAST } })
                target = PutFirst("uf:target", { { cx + spread, ay, nil, CAST }, { cx + spread, ay, "right", CAST } })
            end
        elseif raid then
            Flank(raid.l, raid.l + raid.w, ly, ly)
        else
            player = Put("uf:player", pl, ly, "left", CAST)
            target = Put("uf:target", tl, ly, "right", CAST)
        end
        -- (your pet beside you as your target's target is beside it: outside, at the top edge)
        if player then
            PutFirst("uf:pet", {
                { player.l - gap * 2 - Wd("uf:pet"), player.b + player.h - Ht("uf:pet") },
                { player.l, player.b + player.h + gap * 2, "up" } })
        end
        if target then
            -- (2026-12-05, Zac, the Healer picture with both stacked over the
            -- target: "tot should be to the right of the target frame and
            -- focus can be over". Beside the target, at its top edge - where
            -- ZacUI's own default has it; over it only when the side is taken.)
            local tw, th = Wd("uf:targettarget"), Ht("uf:targettarget")
            local tx, ty = target.l + target.w + gap * 2, target.b + target.h - th
            PutFirst("uf:targettarget", { { tx, ty }, { tx, ty, "right" }, { target.l, target.b + target.h + gap * 2, "up" } })
            Put("uf:focus", target.l, target.b + target.h + far + CAST, "up", CAST)
        end
        if meterLater then PutMeters() end
        PutFirst("uf:party", {
            { edge, math.max(chatTop + far, sh * 0.42), "up" },
            { edge, sh - edgeY - Ht("uf:party"), "right" } })
    else
        -- (the group frames are the biggest thing on the screen: the top-left
        -- corner, out of the way of everything round your character)
        raid = Put("uf:raid", edge, sh - edgeY - Ht("uf:raid"), "down")
        -- (the party under the raid frames; no room down there: beside them,
        -- then over the chat - never left lying where it was, under the raid)
        local pTop = (raid and raid.b or (sh - edgeY)) - far
        PutFirst("uf:party", {
            { edge, pTop - Ht("uf:party") },
            { (raid and (raid.l + raid.w) or edge) + far, sh - edgeY - Ht("uf:party"), "right" },
            { edge, chatTop + far, "up" } })
        PutHuds()
        local player, target
        if hud then
            -- (a class HUD: you on its left, your target on its right, level with its middle)
            -- (something already there - the chat on a narrow screen: up beside the HUD, not off to the edge)
            local px, py = hud.l - far - Wd("uf:player"), hud.b + hud.h / 2 - Ht("uf:player") / 2
            local tx, ty = hud.l + hud.w + far, hud.b + hud.h / 2 - Ht("uf:target") / 2
            -- (never up past the middle of the screen: outward instead)
            local top = sh * 0.5
            player, target = PutPair(px, tx, py, top)
            if not player then
            player = PutFirst("uf:player", { { px, py, nil, CAST }, { px, py, "up", CAST, top }, { px, py, "left", CAST, top },
                { cx - spread - Wd("uf:player"), frameY, "left", CAST } })
            -- (the two at one height: your target where you ended up, when that is free)
            if player and math.abs(player.b - py) > 1 then ty = player.b + (Ht("uf:player") - Ht("uf:target")) / 2 end
            target = PutFirst("uf:target", { { tx, ty, nil, CAST }, { tx, ty, "up", CAST, top }, { tx, ty, "right", CAST, top },
                { cx + spread, frameY, "right", CAST } })
            end
        else
            player = Put("uf:player", cx - spread - Wd("uf:player"), frameY, "left", CAST)
            target = Put("uf:target", cx + spread, frameY, "right", CAST)
        end
        -- (your pet beside you, on the outside; above you when that room is taken)
        if player then
            PutFirst("uf:pet", {
                { player.l - gap * 2 - Wd("uf:pet"), player.b + player.h - Ht("uf:pet") },
                { player.l, player.b + player.h + gap * 2, "up" } })
        end
        if target then
            -- (at the target's top edge, as ZacUI's own default has it)
            Put("uf:targettarget", target.l + target.w + gap * 2, target.b + target.h - Ht("uf:targettarget"), "right")
            -- (above your target; with a HUD in the middle it gives way outward, not up over it)
            Put("uf:focus", target.l, target.b + target.h + far + CAST, hud and "right" or "up", CAST)
        end

    end

    -- THE SMALL PIECES STEP ASIDE (2026-12-05, Zac, a picture of Edit Mode
    -- after a layout: "wtf is this mess" - the raid frames lay over the buff
    -- tracker and the blessings window, the meter over the tooltip's spot).
    -- A timer, a tracker, an alert's spot that is not up right now was not
    -- "there" when the layout was worked out, so a big frame could be moved
    -- on top of where it shows. Every piece with a place of its own is now
    -- checked, the biggest first: one that ends up under something the layout
    -- MOVED goes the shortest way to free room. A piece nothing was moved
    -- onto stays exactly where it is (an alert's spot over the middle of the
    -- screen is where it is meant to be).
    local links = ZacUIDB and ZacUIDB.editMode and ZacUIDB.editMode.links
    local moved, solid = {}, {}
    for _, o in ipairs(taken) do
        local key = o.key and tostring(o.key)
        if not (key and key:find("^mover:")) or (key and byKey[key] and byKey[key].kind ~= "piece") then
            solid[#solid + 1] = o
            local e, res = key and byKey[key], key and out[key]
            local c = e and e.cur
            if res and (not c or math.abs(c.l - res.l) > 2 or math.abs(c.b - res.b) > 2
                or math.abs(c.w - res.w) > 2 or math.abs(c.h - res.h) > 2) then
                moved[#moved + 1] = o
            end
        end
    end
    -- (a piece that is out right now: nothing is moved aside onto it)
    for _, o in ipairs(outPieces) do solid[#solid + 1] = o end
    local pieces = {}
    for key, e in pairs(byKey) do
        local id = key:match("^mover:(.+)$")
        if e.kind == "piece" and id and e.l and e.w and e.h and e.w >= 4 and e.h >= 4
            and e.w * e.h <= sw * sh * 0.25
            and not (type(links) == "table" and (links[id] or links[key])) then
            -- (as big as its Edit Mode box, when that has been seen: the
            -- sample it draws is what takes the room, not the bare anchor)
            local bw, bh = e.w, e.h
            local _, _, pw, ph = RectOf(_G["ZacUIMover_" .. id])
            if pw and ph and pw <= sw * 0.5 and ph <= sh * 0.5 then bw, bh = math.max(bw, pw), math.max(bh, ph) end
            pieces[#pieces + 1] = { key = key, e = e,
                r = { l = e.l + e.w / 2 - bw / 2, b = e.b + e.h / 2 - bh / 2, w = bw, h = bh, key = key } }
        end
    end
    table.sort(pieces, function(a, c)
        local aa, ca = a.r.w * a.r.h, c.r.w * c.r.h
        if aa ~= ca then return aa > ca end
        return a.key < c.key
    end)
    local function Under(list, r, slack, skip)
        for _, o in ipairs(list) do
            if o.key ~= skip and Hits(r, o, slack) then return o end
        end
        return nil
    end
    -- A PIECE THAT STEPS ASIDE NEVER LANDS ON ANOTHER PIECE (2026-12-05, Zac's
    -- 20:45 picture: the buff tracker's box inside the blessings window -
    -- each had been moved out from under the raid frames on its own, with no
    -- eye for the other). Where the other pieces stand (or have been moved
    -- to) is in the way of a piece looking for free room; a piece that is not
    -- under anything still never moves.
    local others = {}
    for _, pc in ipairs(pieces) do others[#others + 1] = pc.r end
    for _, pc in ipairs(pieces) do
        local r = pc.r
        if Under(moved, r, -1, pc.key) then
            local best, bestD
            for _, dir in ipairs({ "up", "down", "left", "right" }) do
                local c = { l = r.l, b = r.b, w = r.w, h = r.h }
                local free = false
                for _ = 1, 40 do
                    local hit = Under(solid, c, gap - 0.5, pc.key) or Under(others, c, gap - 0.5, pc.key)
                    if not hit then free = true break end
                    if dir == "up" then c.b = hit.b + hit.h + gap
                    elseif dir == "down" then c.b = hit.b - c.h - gap
                    elseif dir == "left" then c.l = hit.l - c.w - gap
                    else c.l = hit.l + hit.w + gap end
                    if c.l < 0 or c.b < 0 or c.l + c.w > sw or c.b + c.h > sh then break end
                end
                if free then
                    local d = math.abs(c.l - r.l) + math.abs(c.b - r.b)
                    if not bestD or d < bestD then best, bestD = c, d end
                end
            end
            if best then
                local dx, dy = best.l - r.l, best.b - r.b
                out[pc.key] = { l = pc.e.l + dx, b = pc.e.b + dy, w = pc.e.w, h = pc.e.h, aside = true }
                solid[#solid + 1] = { l = best.l, b = best.b, w = r.w, h = r.h, key = pc.key }
                -- (where it stood is free again for the pieces after it)
                r.l, r.b = best.l, best.b
            end
        end
    end
    return out, sw, sh
end

-- a rectangle put on the screen through a target's own way of being placed
local function PlaceRect(t, r)
    -- (a class HUD: every piece of it by the same distance)
    if t.rect and t.shift then
        local l, b = t.rect()
        if not l then return false, "not out" end
        if math.abs(r.l - l) > 0.5 or math.abs(r.b - b) > 0.5 then
            if not t.shift(r.l - l, r.b - b) then return false, "could not be moved now" end
        end
        return true
    end
    local sw, sh = Screen()
    if KindOf(t) == "group" then
        -- (group frames hang from their top-left corner)
        return pcall(t.place, "TOPLEFT", r.l, r.b + r.h - sh, r.cell)
    end
    -- (a bar with end caps: its buttons go inside the room the caps were given)
    if r.padL or r.padR then
        local pl, pr = r.padL or 0, r.padR or 0
        r = { l = r.l + pl, b = r.b, w = r.w - pl - pr, h = r.h, scale = r.scale }
    end
    local mx, my = r.l + r.w / 2, r.b + r.h / 2
    local hz = (mx < sw / 3) and "LEFT" or (mx > sw * 2 / 3) and "RIGHT" or ""
    local vt = (my < sh / 3) and "BOTTOM" or (my > sh * 2 / 3) and "TOP" or ""
    local point = vt .. hz
    if point == "" then point = "CENTER" end
    local x = (hz == "LEFT") and r.l or (hz == "RIGHT") and (r.l + r.w - sw) or (mx - sw / 2)
    local y = (vt == "BOTTOM") and r.b or (vt == "TOP") and (r.b + r.h - sh) or (my - sh / 2)
    local ok, err = pcall(t.place, point, x, y, t.scalable and r.scale or nil)
    if not ok then return ok, err end
    -- measured where it landed, and moved by what it is off (a frame's anchor is
    -- not always the middle of what it draws)
    local f = TargetFrame(t)
    for _ = 1, 8 do
        local l, b, w, h = RectOf(f)
        if not l then break end
        local dx, dy = mx - (l + w / 2), my - (b + h / 2)
        if math.abs(dx) < 1 and math.abs(dy) < 1 then break end
        x, y = x + dx, y + dy
        pcall(t.place, point, x, y, t.scalable and r.scale or nil)
    end
    return true
end
LP.PlaceRect = PlaceRect

-- Is this piece really on the screen? Its holder is always "shown": what counts
-- is whether anything is drawn on it right now (the movers' own test).
function Out(f)
    if not (f and f.IsShown and f:IsShown()) then return false end
    if ns.MoverDrawn then
        local ok, drawn = pcall(ns.MoverDrawn, f)
        if ok then return drawn and true or false end
    end
    return true
end
LP.Out = Out

function LP.Boxes(id, targets)
    local preset = LP.Preset(id)
    if not preset then return {} end
    targets = targets or LP.Targets()
    local sw, sh = Screen()
    local out = {}
    local arr = LP.Arrange(id, targets)
    for _, t in ipairs(targets) do
        local kind = KindOf(t)
        local f = TargetFrame(t)
        local shown = f and f.IsShown and f:IsShown() or false
        if t.shown then shown = t.shown() end           -- (a bar: the bar itself, not its box of buttons)
        -- where it is now
        local l, b, w, h
        if shown then l, b, w, h = RectOf(f) end
        -- (a target that is a rectangle, not a frame - the game's own menu
        -- and bag rows: on the screen when it has one. They were counted as
        -- bars that are off, so the pictures had no menu and no bags in them.)
        if t.rect and not f then
            l, b, w, h = t.rect()
            shown = l ~= nil
        end
        if not l then
            local point, x, y
            if t.current then point, x, y = t.current() end
            w, h = t.size()
            if point then l, b = Anchored(point, x, y, w, h, sw, sh) end
        end
        -- group frames are a block whatever the group is right now (alone: one small frame)
        if kind == "group" and l then
            local top = b + (h or 0)
            w, h = GroupSize(t)
            b = top - h
        end
        if kind == "unit" and not l then
            -- (a frame with nobody in it right now still has its place)
            l, b, w, h = RectOf(f)
        end
        -- where the layout puts it
        local pl = preset.places and preset.places[t.key]
        local moves = false
        local ar = arr and arr[t.key]
        if ar then
            l, b, w, h, moves = ar.l, ar.b, ar.w, ar.h, true
        elseif w and h then
            if pl then
                local point, x, y, scale = LP.Resolve(pl)
                if scale and t.scalable then
                    local cur = (t.scale and t.scale()) or 1
                    if cur <= 0 then cur = 1 end
                    w, h = w / cur * scale, h / cur * scale
                end
                l, b = Anchored(point, x, y, w, h, sw, sh)
                moves = true
            elseif preset.reset and t.default then
                local point, x, y = t.default()
                if point then
                    l, b = Anchored(point, x, y, w, h, sw, sh)
                    moves = true
                end
            end
        end
        -- a bar that is switched off is not on the screen at all
        local off = (kind == "bar" and not shown)
        -- furniture always; another piece only when it is out and big enough to matter
        -- (thirty timers and alert spots at their default places are a pile, not a picture)
        local big = w and h and (w * h) >= (sw * sh) * 0.004
        local draw = l and (not off or ar) and (kind ~= "piece" or (big and Out(f)))
        if draw then
            l = math.max(0, math.min(sw - w, l))
            b = math.max(0, math.min(sh - h, b))
            out[#out + 1] = { key = t.key, label = t.label, group = t.group, kind = kind,
                l = l, b = b, w = w, h = h, moves = moves }
        end
    end
    -- THE GAME'S OWN PIECES ARE IN THE PICTURE TOO (2026-12-26). A piece the
    -- movers leave to the game on this client (the minimap, the buffs: "is
    -- managed by Edit Mode on this build") is not something a layout places,
    -- so it was not drawn - a picture of the screen with no minimap on it.
    -- It is furniture that stays: where it stands, as the working-out has it
    -- (the same pieces, by the same test, are in every frame's way there).
    for _, m in ipairs(ns.MOVERS or {}) do
        local f = m.getFrame and m.getFrame()
        if f and ns.MoverBlocked and ns.MoverBlocked(m.key, f) and Out(f) then
            local l, b, w, h = RectOf(f)
            local isMap = m.key == "minimap"
            if l and w * h <= sw * sh * 0.12 and (isMap or w * h >= sw * sh * 0.004) then
                out[#out + 1] = { key = "mover:" .. m.key, label = m.label or m.key, group = "frames",
                    kind = isMap and "map" or "piece", l = l, b = b, w = w, h = h, moves = false }
            end
        end
    end
    return out, sw, sh
end

local overlay, control
-- the preview never outlives a fight: watched only while it shows (made on
-- the first preview, so nothing exists until the step is used)
local watch
local function Watch(on)
    if on and not watch then
        watch = CreateFrame("Frame")
        watch:SetScript("OnEvent", function() LP.EndPreview() end)
    end
    if not watch then return end
    if on then watch:RegisterEvent("PLAYER_REGEN_DISABLED") else watch:UnregisterEvent("PLAYER_REGEN_DISABLED") end
end

local function BuildOverlay()
    overlay = CreateFrame("Frame", "ZacUILayoutGhosts", UIParent)
    overlay:SetAllPoints(UIParent)
    overlay:SetFrameStrata("FULLSCREEN")
    overlay:EnableMouse(false)
    local dim = overlay:CreateTexture(nil, "BACKGROUND")
    dim._zui_own = true
    dim:SetAllPoints()
    dim:SetTexture(FLAT)
    dim:SetVertexColor(0, 0, 0, 0.45)
    overlay.dim = dim
    overlay.ghosts = {}
    overlay:Hide()

    control = UI.Window("ZacUILayoutPreview", 300, 112, "Layout preview")
    control:SetFrameStrata("FULLSCREEN_DIALOG")
    control:ClearAllPoints()
    control:SetPoint("TOP", UIParent, "TOP", 0, -80)
    control.text = UI.Font(control, F.LABEL, { width = 260 })
    control.text:SetPoint("TOPLEFT", control, "TOPLEFT", 20, -(control.headerHeight + 12))
    control.apply = UI.Button(control, "Apply", { width = 100, onClick = function()
        local id = control.presetId
        LP.EndPreview()
        local n = LP.Apply(id)
        if control.onApplied then control.onApplied(id, n) end
    end })
    control.apply:SetPoint("BOTTOMLEFT", control, "BOTTOMLEFT", 20, 14)
    control.apply:SetActive(true)
    control.cancel = UI.Button(control, "Cancel", { width = 100, onClick = function() LP.EndPreview() end })
    control.cancel:SetPoint("LEFT", control.apply, "RIGHT", 8, 0)
    control:HookScript("OnHide", function()
        if overlay then overlay:Hide() end
    end)
end

local function Ghost(i)
    local g = overlay.ghosts[i]
    if not g then
        g = CreateFrame("Frame", nil, overlay)
        UI.Fill(g, "ui", "accent", 0.18)
        UI.Border(g, "ui", "accent")
        g._zPaint = UI.PaintBox
        g:_zPaint()
        g.label = UI.Font(g, F.SMALL, { justify = "CENTER", width = 200 })
        g.label:SetPoint("CENTER")
        g.label:SetWordWrap(false)
        overlay.ghosts[i] = g
    end
    return g
end

function LP.Preview(id, onApplied)
    local ghosts = LP.Ghosts(id)
    if #ghosts == 0 then return false end
    if not overlay then BuildOverlay() end
    for i, gh in ipairs(ghosts) do
        local g = Ghost(i)
        g:ClearAllPoints()
        g:SetSize(math.max(12, gh.w), math.max(8, gh.h))
        g:SetPoint(gh.point, UIParent, gh.point, gh.x, gh.y)
        g.label:SetText(gh.target.label)
        g.label:SetWidth(math.max(40, gh.w - 4))
        g:SetAlpha(gh.moves and 1 or 0.45)
        g:Show()
    end
    for i = #ghosts + 1, #overlay.ghosts do overlay.ghosts[i]:Hide() end
    local preset = LP.Preset(id)
    control.presetId = id
    control.onApplied = onApplied
    control.text:SetText((preset and preset.name or id) .. ": the lit boxes are where things land. Nothing has moved yet.")
    overlay:Show()
    UI.OpenWindow(control)
    Watch(true)
    return true
end

function LP.EndPreview()
    Watch(false)
    if overlay then overlay:Hide() end
    if control and control:IsShown() then UI.CloseWindow(control) end
end

function LP.PreviewShown()
    return overlay ~= nil and overlay:IsShown()
end

-- ============================================================
-- APPLY
-- ============================================================
-- Every target with a placement goes to it through its own place();
-- with reset, every target goes to its own default first. Secure targets
-- in combat are left for after the fight (their own place() queues).
-- Returns how many were placed.
-- "/zui layout" : what the last layout did, in numbers (2026-12-05: three
-- pictures from Zac of frames in the wrong place and no way to see why from
-- outside). "/zui layout <name>" works that layout out without applying it.
function LP.Explain(id)
    local lines = {}
    if id and id ~= "" then
        local found
        for _, p in ipairs(LP.PRESETS) do
            if p.id == id or (p.name and p.name:lower() == id:lower()) then found = p.id end
        end
        if not found or not LP.Arrange(found, LP.Targets()) then
            lines[1] = "no layout called '" .. tostring(id) .. "' that places things (classic, healer, big, small)"
            return lines
        end
        lines[1] = "layout " .. found .. " (worked out, not applied):"
    else
        lines[1] = "the last layout worked out:"
    end
    for _, ln in ipairs(LP.lastLog or {}) do lines[#lines + 1] = ln end
    if #lines == 1 then lines[2] = "nothing yet: /zui layout classic" end
    local stuck = {}
    for k in pairs(LP.stubborn or {}) do stuck[#stuck + 1] = k end
    if #stuck > 0 then table.sort(stuck) lines[#lines + 1] = "held by the game: " .. table.concat(stuck, ", ") end
    return lines
end
ns.SlashCommands = ns.SlashCommands or {}
ns.SlashCommands.layout = function(rest)
    rest = tostring(rest or ""):match("^%s*(.-)%s*$")
    if rest == "why" then rest = "" end
    for _, ln in ipairs(LP.Explain(rest)) do
        if Print then Print(ln) else print("[ZacUI] " .. ln) end
    end
end

function LP.Apply(id)
    local preset = LP.Preset(id)
    if not preset or id == "keep" then return 0 end
    local targets = LP.Targets()
    local n = 0
    LP.stubborn = {}                                 -- (every frame gets a fresh try each time)
    local arr = LP.Arrange(id, targets)
    if arr then
        local function Pass(count)
            for _, t in ipairs(targets) do
                local ar = arr[t.key]
                if ar and (t.place or t.shift) and not (t.secure and InCombat()) then
                    local ok, err = PlaceRect(t, ar)
                    if ok then if count then n = n + 1 end
                    elseif Print then Print("layout: " .. tostring(t.label) .. ": " .. tostring(err)) end
                end
            end
        end
        Pass(true)
        -- anything the game did not let go where it was asked? Round it, then.
        local sw = Screen()
        local tol, again = math.max(6, sw * 0.006), false
        for _, t in ipairs(targets) do
            local ar = arr[t.key]
            -- (only what the game itself can hold on to: the chat, a meter's
            -- window, the minimap. A frame or a bar that lands a little off
            -- must never become something everything else is moved away from.)
            local kd = KindOf(t)
            if ar and (kd == "window" or kd == "map") and not LP.stubborn[t.key] then
                local f = TargetFrame(t)
                local l, b, w, h = RectOf(f)
                if l and f.IsShown and f:IsShown()
                    and (math.abs((l + w / 2) - (ar.l + ar.w / 2)) > tol or math.abs((b + h / 2) - (ar.b + ar.h / 2)) > tol) then
                    LP.stubborn[t.key] = true
                    again = true
                end
            end
        end
        if again then
            arr = LP.Arrange(id, targets)
            Pass(false)
        end
    end
    for _, t in ipairs(targets) do
        local pl = preset.places and preset.places[t.key]
        if preset.reset and t.reset then
            local ok = pcall(t.reset)
            if ok then n = n + 1 end
        end
        if pl and t.place and not (t.secure and InCombat()) then
            local point, x, y, scale = LP.Resolve(pl)
            local ok, err = pcall(t.place, point, x, y, t.scalable and scale or nil)
            if ok then n = n + 1 elseif Print then Print("layout: " .. t.label .. ": " .. tostring(err)) end
        end
    end
    -- THE BARS, ONCE, THEIR OWN WAY (2026-12-26). A layout seats each bar
    -- (AB.Place: its size and spot) and nothing else of the bars ran - the
    -- bars' own Scale control follows a change with their whole apply, which
    -- is what fits the strip's far cap to where bar 1 now stands, the movers
    -- to the new sizes, and tells the settings page. One apply for the whole
    -- layout, after every bar is where it goes.
    if LP.barsPlaced then
        LP.barsPlaced = nil
        local AB = ns.Bars
        if AB and AB.ApplyAll then pcall(AB.ApplyAll) end
        if ns.SettingsChanged then pcall(ns.SettingsChanged, "bars.scale") end
    end
    if ns.Hints then
        ns.Hints.Say("layout_applied", "A layout was applied. Every frame can still be dragged: /zui edit shows them all over a grid.")
    end
    return n
end

-- ============================================================
-- THE STEP
-- ============================================================
-- ctx: note(key, text), needsReload(key, label), pageW, pad, canvas(parent, w, h)
function LP.BuildStep(host, y, ctx)
    local x = ctx.pad or 16
    local pageW = ctx.pageW or 520
    local chosen = "keep"
    local targets = LP.Targets()

    -- the thumbnail: the screen in miniature with the ghost boxes
    local TW = 240
    local sw, sh = Screen()
    local TH = math.floor(TW * sh / sw + 0.5)
    local thumb = ctx.canvas(host, TW, TH)
    thumb:SetPoint("TOPRIGHT", host, "TOPRIGHT", -x, y)
    host.layoutThumb = thumb
    local function DrawThumb()
        thumb:Reset()
        local k = TW / sw
        for _, gh in ipairs(LP.Ghosts(chosen, targets)) do
            -- the box's bottom-left on screen, from its anchor point
            local l, b
            local p = gh.point
            local w, h = gh.w * k, gh.h * k
            local ax = p:find("LEFT") and 0 or p:find("RIGHT") and TW or TW / 2
            local ay = p:find("TOP") and TH or p:find("BOTTOM") and 0 or TH / 2
            local px, py = ax + gh.x * k, ay + gh.y * k
            if p:find("LEFT") then l = px elseif p:find("RIGHT") then l = px - w else l = px - w / 2 end
            if p:find("TOP") then b = py - h elseif p:find("BOTTOM") then b = py else b = py - h / 2 end
            l = math.max(0, math.min(TW - w, l))
            b = math.max(0, math.min(TH - h, b))
            thumb:Rect(l, TH - b - h, math.max(2, w), math.max(2, h), "ui", "accent", gh.moves and 0.7 or 0.3)
        end
        thumb:_zPaint()
    end

    local wide = pageW - 2 * x - TW - 16
    local lbl = UI.Font(host, F.LABEL, { text = "Layout", cat = "text", key = "gold" })
    lbl:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
    y = y - 18
    local descFs = UI.Font(host, F.DESC, { cat = "text", key = "gray", width = wide })
    local function Describe()
        local p = LP.Preset(chosen)
        local n = 0
        for _, gh in ipairs(LP.Ghosts(chosen, targets)) do if gh.moves then n = n + 1 end end
        descFs:SetText((p and p.desc or "") .. (chosen ~= "keep" and (" Moves " .. n .. " of " .. #targets .. " frames.") or ""))
    end
    local dd = UI.Dropdown(host, { width = 220,
        items = function()
            local out = {}
            for _, p in ipairs(LP.PRESETS) do out[#out + 1] = { text = p.name, value = p.id } end
            return out
        end,
        selected = function() local p = LP.Preset(chosen) return p and p.name or chosen end,
        onSelect = function(v) chosen = v Describe() DrawThumb() end })
    dd:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
    host.layoutDropdown = dd
    y = y - M.DROPDOWN_H - 8
    descFs:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
    Describe()
    y = y - math.max(26, (descFs:GetStringHeight() or 12) + 2) - 10

    local function Applied(id, n)
        local p = LP.Preset(id)
        ctx.note("layout", "Layout: " .. (p and p.name or id) .. " (" .. n .. " frames placed)")
        if host.layoutStatus then host.layoutStatus:SetText((p and p.name or id) .. " applied: " .. n .. " frames placed.") end
        DrawThumb()
    end
    local preview = UI.Button(host, "Preview on screen", { width = 140,
        tooltip = "Dims the world and shows a box where every frame would land. Nothing moves until you apply.",
        onClick = function()
            if chosen == "keep" then Print("Keep mine moves nothing - there is nothing to preview.") return end
            if not LP.Preview(chosen, Applied) then Print("Nothing to preview on this install.") end
        end })
    preview:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
    host.layoutPreview = preview
    local apply = UI.Button(host, "Apply", { width = 90,
        tooltip = "Moves every frame the layout names. Each frame can still be dragged afterwards.",
        onClick = function()
            if chosen == "keep" then Print("Keep mine: every frame stays where it is.") return end
            if InCombat() then Print("Layouts apply after combat.") return end
            LP.EndPreview()
            Applied(chosen, LP.Apply(chosen))
        end })
    apply:SetPoint("LEFT", preview, "RIGHT", 8, 0)
    host.layoutApply = apply
    y = y - M.BUTTON_H - 10
    host.layoutStatus = UI.Font(host, F.DESC, { cat = "text", key = "gray", width = wide })
    host.layoutStatus:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
    y = y - 28
    local names = {}
    for _, t in ipairs(targets) do names[#names + 1] = t.label end
    local list = UI.Font(host, F.DESC, { cat = "text", key = "gray", width = wide,
        text = "On this install a layout can place: " .. (#names > 0 and table.concat(names, ", ") or "nothing yet") .. "." })
    list:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
    host.layoutTargets = targets
    DrawThumb()
end


-- shared with later ZacUI files
ns.LayoutPresets = LP
