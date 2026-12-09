-- Core_Shapes - icon shapes and bar shading, as part of ZacUI's look.
-- Part of ZacUI; load order is set by the TOC (after Core_Finish).
--
-- (2026-12-07, the EllesmereUI comparison, area 5: "Shapes, edges and fills
-- everywhere".) Two choices on the Style page, both OFF in a save that has
-- never set them - nothing anyone sees changes until they pick one:
--
--   ZacUIDB.iconShape   nil (square, as shipped) | "rounded" | "round"
--       Every icon ZacUI draws through Look.CropIcon (auras, the HUD's
--       buff rows, bags, windows, unit frame icons, the consumables bars,
--       ...; about eighty places) is cut to the shape, and its edge - the
--       helper's own 1px frame, or the 1px edge of the ZacUI button it sits
--       in - is drawn in the same shape instead of a square. The edge keeps
--       its colour as the button sets it (an equipped item's green, a
--       glow's colour) and shows and hides with it.
--   ZacUIDB.barShade    nil / 0 (off, as shipped) .. 0.6: how dark the
--   ZacUIDB.barShadeDir "right" (nil) | "left" | "bottom" | "top": which end
--       The fill of the unit frames' health, power and cast bars, the
--       nameplates' health and cast bars and the meter's rows darkens
--       toward one end - whatever colour the fill is (class colour, health
--       by percent, a cast's colour). Only in ZacUI's own look: a game
--       look's bars are the game's.
--
--   ZacUIDB.cornerRadius nil (square, as shipped) | 4 | 6 | 8 | 12
--       (2026-12-08, Zac: "finish it all".) ZacUI's windows, cards,
--       menus and tooltips - its own and the game windows it dresses - get
--       round corners: the fill drawn as a cross of flat pieces with a
--       quarter disc in each corner, the 1px edge as four shortened strips
--       with a quarter ring in each corner. A box too small for the radius
--       takes half its shorter side. The surface finish (Core_Finish) is
--       not drawn on a rounded box (its gradients are square).
--
-- ONE PLACE. Look.CropIcon asks Shapes.Icon after it crops; a bar's own
-- style code calls Shapes.ShadeBar(bar, part) where it sets the bar's
-- texture. Both remember what they touched (weakly) and redo it when the
-- choice changes (Shapes.Changed) - no reload.
--
-- This file and its textures (Media/Textures/shape_*) are NEW in this
-- update: the game only finds new files after a restart. Every caller asks
-- `ns.Shapes and ...`, so a client that was only reloaded has none of this
-- (and no setting for it) rather than icons cut by a mask it cannot find.

local ADDON_NAME, ns = ...

local FLAT = ns.FLAT or "Interface\\Buttons\\WHITE8X8"
local TEXDIR = (ns.MEDIA or "Interface\\AddOns\\ZacUI\\Media\\") .. "Textures\\"

local Shapes = {}
ns.Shapes = Shapes

Shapes.SHAPES = {
    { id = "square",  label = "Square" },
    { id = "rounded", label = "Rounded corners" },
    { id = "round",   label = "Round" },
}
Shapes.MASK = { rounded = TEXDIR .. "shape_rounded_mask", round = TEXDIR .. "shape_round_mask" }
Shapes.EDGE = { rounded = TEXDIR .. "shape_rounded_edge", round = TEXDIR .. "shape_round_edge" }
Shapes.DIRS = {
    { id = "right",  label = "Toward the right end" },
    { id = "left",   label = "Toward the left end" },
    { id = "bottom", label = "Toward the bottom" },
    { id = "top",    label = "Toward the top" },
}
Shapes.SHADE_MAX = 0.6
Shapes.RADII = {
    { id = 0,  label = "Square" },
    { id = 4,  label = "Slightly rounded" },
    { id = 6,  label = "Rounded" },
    { id = 8,  label = "More rounded" },
    { id = 12, label = "Very rounded" },
}
Shapes.CORNER_FILL = TEXDIR .. "shape_corner_fill"
Shapes.CORNER_RING = { [4] = TEXDIR .. "shape_corner_ring4", [6] = TEXDIR .. "shape_corner_ring6",
    [8] = TEXDIR .. "shape_corner_ring8", [12] = TEXDIR .. "shape_corner_ring12" }
-- the profile keys (Core_Profiles' Look section carries them)
Shapes.KEYS = { "iconShape", "barShade", "barShadeDir", "cornerRadius" }

local function DB() return type(ZacUIDB) == "table" and ZacUIDB or nil end

-- the shape icons take now: nil = square
function Shapes.Shape()
    local d = DB()
    local s = d and d.iconShape
    if s == "rounded" or s == "round" then return s end
    return nil
end
function Shapes.SetShape(id)
    local d = DB()
    if not d then return end
    d.iconShape = (id == "rounded" or id == "round") and id or nil
    Shapes.Changed()
end
function Shapes.Shade()
    local d = DB()
    local v = d and tonumber(d.barShade)
    if not v or v <= 0 then return 0 end
    return math.min(Shapes.SHADE_MAX, v)
end
function Shapes.ShadeDir()
    local d = DB()
    local v = d and d.barShadeDir
    if v == "left" or v == "bottom" or v == "top" then return v end
    return "right"
end
function Shapes.SetShade(v, dir)
    local d = DB()
    if not d then return end
    if v ~= nil then
        v = tonumber(v) or 0
        d.barShade = (v > 0) and math.min(Shapes.SHADE_MAX, v) or nil
    end
    if dir ~= nil then d.barShadeDir = (dir ~= "right") and dir or nil end
    Shapes.Changed()
end

-- ============================================================
-- ICONS
-- ============================================================
local Col = function(k)
    local c = ns.Col and ns.Col(k)
    return c or { r = 0, g = 0, b = 0, a = 1 }
end

-- the square edge pieces this icon wears: the helper's own frame strips,
-- else the 1px edge of the ZacUI button it sits in
local function StripsOf(tex, host)
    local own = rawget(tex, "_zIconFrame")
    if own and rawget(tex, "_zIconFrameOn") then return own end
    local b = host and rawget(host, "_zui_borderTex")
    if type(b) == "table" and #b > 0 and not rawget(b, "_zEdge") then return b end
    return nil
end

-- A strip the shaped edge stands in for is kept out of sight; what its
-- owner asks of it (shown, faded, coloured) goes to the shaped edge.
local function Mirror(strip)
    if rawget(strip, "_zShapeHooked") then return end
    rawset(strip, "_zShapeHooked", true)
    local function Ring() return rawget(strip, "_zShapeRing") end
    hooksecurefunc(strip, "SetAlpha", function(self, a)
        if not rawget(self, "_zShapeOff") or rawget(self, "_zShapeBusy") then return end
        rawset(self, "_zShapeA", a)
        local r = Ring()
        if r and rawget(self, "_zShapeLead") then r:SetAlpha(a or 1) end
        rawset(self, "_zShapeBusy", true)
        self:SetAlpha(0)
        rawset(self, "_zShapeBusy", nil)
    end)
    local function Shown(self)
        local r = Ring()
        if r and rawget(self, "_zShapeOff") and rawget(self, "_zShapeLead") then r:SetShown(self:IsShown()) end
    end
    hooksecurefunc(strip, "Show", Shown)
    hooksecurefunc(strip, "Hide", Shown)
    if strip.SetShown then hooksecurefunc(strip, "SetShown", Shown) end
    hooksecurefunc(strip, "SetColorTexture", function(self, r, g, b, a)
        local ring = Ring()
        if ring and rawget(self, "_zShapeLead") then ring:SetVertexColor(r or 0, g or 0, b or 0, a or 1) end
    end)
    if strip.SetVertexColor then
        hooksecurefunc(strip, "SetVertexColor", function(self, r, g, b, a)
            local ring = Ring()
            if ring and rawget(self, "_zShapeLead") and rawget(self, "_zShapeOff") then
                ring:SetVertexColor(r or 0, g or 0, b or 0, a or 1)
            end
        end)
    end
end

local function StripsOff(strips, ring, off)
    for i, st in ipairs(strips) do
        if off then
            Mirror(st)
            if not rawget(st, "_zShapeOff") then
                rawset(st, "_zShapeA", st:GetAlpha())
                rawset(st, "_zShapeOff", true)
            end
            rawset(st, "_zShapeRing", ring)
            rawset(st, "_zShapeLead", i == 1 or nil)
            rawset(st, "_zShapeBusy", true)
            st:SetAlpha(0)
            rawset(st, "_zShapeBusy", nil)
        elseif rawget(st, "_zShapeOff") then
            rawset(st, "_zShapeOff", nil)
            rawset(st, "_zShapeRing", nil)
            st:SetAlpha(rawget(st, "_zShapeA") or 1)
        end
    end
end

-- the cooldown swipe over the icon takes the shape too (a square swipe's
-- dark corners would show outside a round icon)
local function Swipes(host, shape)
    if not host.GetChildren then return end
    for _, c in ipairs({ host:GetChildren() }) do
        if c.GetObjectType and c:GetObjectType() == "Cooldown" and c.SetSwipeTexture then
            if shape then
                pcall(c.SetSwipeTexture, c, Shapes.MASK[shape])
                rawset(c, "_zShapeSwipe", true)
            elseif rawget(c, "_zShapeSwipe") then
                pcall(c.SetSwipeTexture, c, FLAT)
                rawset(c, "_zShapeSwipe", nil)
            end
            if c.SetUseCircularEdge then pcall(c.SetUseCircularEdge, c, shape == "round") end
        end
    end
end

-- Cut `tex` (an icon Look.CropIcon has just cropped) to the shape now.
-- zacui: the icon is drawn in ZacUI's look (a game look's icons stay square)
function Shapes.Icon(tex, zacui)
    if not (tex and tex.GetParent) then return end
    local host = tex:GetParent()
    if not host then return end
    local shape = zacui ~= false and Shapes.Shape() or nil
    local mask = rawget(tex, "_zShapeMask")
    local ring = rawget(tex, "_zShapeRing")
    local strips = StripsOf(tex, host)
    if not shape then
        if mask and rawget(tex, "_zShapeMasked") and tex.RemoveMaskTexture then
            pcall(tex.RemoveMaskTexture, tex, mask)
            rawset(tex, "_zShapeMasked", nil)
        end
        if ring then ring:Hide() end
        if strips then StripsOff(strips, nil, false) end
        if rawget(tex, "_zShapeWas") then Swipes(host, nil) rawset(tex, "_zShapeWas", nil) end
        return
    end
    if not (tex.AddMaskTexture and host.CreateMaskTexture) then return end
    if not mask then
        mask = host:CreateMaskTexture()
        mask:SetAllPoints(tex)
        rawset(tex, "_zShapeMask", mask)
    end
    mask:SetTexture(Shapes.MASK[shape], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    if not rawget(tex, "_zShapeMasked") then
        tex:AddMaskTexture(mask)
        rawset(tex, "_zShapeMasked", true)
    end
    rawset(tex, "_zShapeWas", true)
    Swipes(host, shape)
    if strips then
        if not ring then
            ring = host:CreateTexture(nil, "OVERLAY", nil, 7)
            ring._zui_own = true
            -- the edge sits on the icon's rim, one pixel out
            local px = (ns.Pixel and ns.Pixel.One and ns.Pixel.One(host)) or 1
            ring:SetPoint("TOPLEFT", tex, "TOPLEFT", -px, px)
            ring:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", px, -px)
            local c = Col("border")
            ring:SetVertexColor(c.r, c.g, c.b, c.a or 1)
            rawset(tex, "_zShapeRing", ring)
        end
        ring:SetTexture(Shapes.EDGE[shape])
        local lead = strips[1]
        ring:SetShown(lead and lead:IsShown() and tex:IsShown())
        ring:SetAlpha(rawget(lead, "_zShapeA") or lead:GetAlpha() or 1)
        StripsOff(strips, ring, true)
    elseif ring then
        ring:Hide()
    end
end

-- ============================================================
-- BARS
-- ============================================================
local bars = setmetatable({}, { __mode = "k" })      -- bar -> part

local function Gradient(t, orient, a0, a1)
    if CreateColor then
        local ok = pcall(t.SetGradient, t, orient, CreateColor(0, 0, 0, a0), CreateColor(0, 0, 0, a1))
        if ok then return true end
    end
    if t.SetGradientAlpha then
        return (pcall(t.SetGradientAlpha, t, orient, 0, 0, 0, a0, 0, 0, 0, a1))
    end
    return false
end

-- The shade over one bar's fill, as the choice is now. part: the part the
-- bar belongs to (its look: a game look's bar is not shaded).
function Shapes.ShadeBar(bar, part)
    if not (bar and bar.GetStatusBarTexture) then return end
    bars[bar] = part or bars[bar] or false
    local fill = bar:GetStatusBarTexture()
    local t = rawget(bar, "_zShade")
    local amount = Shapes.Shade()
    local Look = ns.Look
    local zacui = true
    if Look and Look.For then
        local ok, lk = pcall(Look.For, part or nil)
        zacui = not (ok and lk and lk.id and lk.id ~= "zacui")
    end
    if amount <= 0 or not fill or not zacui then
        if t then t:Hide() end
        return
    end
    if not t then
        t = bar:CreateTexture(nil, "ARTWORK", nil, 7)
        t._zui_own = true
        rawset(bar, "_zShade", t)
    end
    t:SetTexture(FLAT)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
    local dir = Shapes.ShadeDir()
    local ok
    if dir == "right" then ok = Gradient(t, "HORIZONTAL", 0, amount)
    elseif dir == "left" then ok = Gradient(t, "HORIZONTAL", amount, 0)
    elseif dir == "bottom" then ok = Gradient(t, "VERTICAL", amount, 0)
    else ok = Gradient(t, "VERTICAL", 0, amount) end
    t:SetShown(ok and true or false)
end

-- ============================================================
-- ROUND CORNERS on windows, cards, menus and tooltips
-- ============================================================
function Shapes.Radius()
    local d = DB()
    local r = d and tonumber(d.cornerRadius)
    return (r and Shapes.CORNER_RING[r]) and r or 0
end
function Shapes.SetRadius(r)
    local d = DB()
    if not d then return end
    r = tonumber(r)
    d.cornerRadius = (r and Shapes.CORNER_RING[r]) and r or nil
    Shapes.Changed()
end

local boxes = setmetatable({}, { __mode = "k" })   -- frame -> its round pieces

-- TL, TR, BL, BR: the corner, and the art's mirror (the art is the
-- top-left corner)
local CORNERS = {
    { "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 },
    { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 },
}
local function Piece(frame, like, file)
    local layer, sub = like:GetDrawLayer()
    local t = frame:CreateTexture(nil, layer, nil, sub)
    t._zui_own = true
    t:SetTexture(file or FLAT)
    return t
end

-- the frame's fill and its four edge strips (TOP, BOTTOM, LEFT, RIGHT):
-- a ZacUI box (UI.Fill / UI.Border) or a dressed game window (SkinBackdrop)
local function Parts(frame)
    local fill, strips = frame._zFill, frame._zBorder
    if not fill then fill, strips = frame._zui_cbg, frame._zui_borderTex end
    if strips and (#strips ~= 4 or strips[1]:GetParent() ~= frame or strips._zEdge) then strips = nil end
    return fill, strips
end

-- the fill's colour and visibility on its pieces
local function SyncFill(b)
    local f = b.fill
    local r, g, bl, a = f:GetVertexColor()
    local shown = f:IsShown()
    for _, t in ipairs(b.fillParts) do
        t:SetVertexColor(r, g, bl, a)
        t:SetShown(shown)
    end
end
-- the edge's colour: the last one it was painted (vertex colour on a ZacUI
-- box, SetColorTexture on a dressed window - the strips' own record of it,
-- strips._zRGBA, until then)
local function EdgeColor(b)
    local c = b.edge or b.strips._zRGBA
    if c then return c[1], c[2], c[3], c[4] or 1 end
    return b.strips[1]:GetVertexColor()
end
local function SyncEdge(b)
    if not b.strips then return end
    local s = b.strips[1]
    local r, g, bl, a = EdgeColor(b)
    local shown = s:IsShown()
    for _, t in ipairs(b.rings) do
        t:SetVertexColor(r, g, bl, a)
        t:SetShown(shown and b.r > 0)
    end
end

-- the pieces at the radius for the box's size now (r 0: the square box back)
local function Lay(frame, b)
    local want = Shapes.Radius()
    local w, h = frame:GetWidth() or 0, frame:GetHeight() or 0
    local r = math.min(want, math.floor(math.min(w, h) / 2))
    if r < 2 then r = 0 end
    b.r = r
    local fill, strips = b.fill, b.strips
    fill:SetAlpha(r > 0 and 0 or 1)
    for i, t in ipairs(b.fillParts) do
        if r > 0 then
            t:SetAlpha(1)
        else
            t:SetAlpha(0)
        end
        if i <= 4 then t:SetSize(math.max(r, 1), math.max(r, 1)) end
    end
    if r > 0 then
        local mid, left, right = b.fillParts[5], b.fillParts[6], b.fillParts[7]
        mid:ClearAllPoints() mid:SetPoint("TOPLEFT", r, 0) mid:SetPoint("BOTTOMRIGHT", -r, 0)
        left:ClearAllPoints() left:SetPoint("TOPLEFT", 0, -r) left:SetPoint("BOTTOMLEFT", 0, r) left:SetWidth(r)
        right:ClearAllPoints() right:SetPoint("TOPRIGHT", 0, -r) right:SetPoint("BOTTOMRIGHT", 0, r) right:SetWidth(r)
    end
    if strips then
        local top, bottom, lft, rgt = strips[1], strips[2], strips[3], strips[4]
        top:ClearAllPoints() top:SetPoint("TOPLEFT", r, 0) top:SetPoint("TOPRIGHT", -r, 0)
        bottom:ClearAllPoints() bottom:SetPoint("BOTTOMLEFT", r, 0) bottom:SetPoint("BOTTOMRIGHT", -r, 0)
        lft:ClearAllPoints() lft:SetPoint("TOPLEFT", 0, -r) lft:SetPoint("BOTTOMLEFT", 0, r)
        rgt:ClearAllPoints() rgt:SetPoint("TOPRIGHT", 0, -r) rgt:SetPoint("BOTTOMRIGHT", 0, r)
        local ring = Shapes.CORNER_RING[want]
        for _, t in ipairs(b.rings) do
            if ring then t:SetTexture(ring) end
            t:SetSize(math.max(r, 1), math.max(r, 1))
        end
    end
    SyncFill(b)
    SyncEdge(b)
end

-- which fills are a window's, a card's, a menu's or a tooltip's (the boxes
-- that take round corners; a button, a field or a row stays square)
function Shapes.RoundsFill(cat, key)
    return key == "windowBg" or key == "cardBg" or cat == "dropdown" or cat == "tooltip"
end
-- a box Round has seen (its edge, made after its fill, joins it)
function Shapes.Known(frame) return boxes[frame] ~= nil end

-- Round a box (when the choice is round, and again whenever it changes).
-- Called by UI.Box / UI.Fill / UI.Border and SkinBackdrop for the boxes
-- that are windows, cards, menus and tooltips; idempotent - an edge added
-- after the fill is picked up by the next call.
function Shapes.Round(frame)
    local fill, strips = Parts(frame)
    if not fill then return end
    local b = boxes[frame]
    if b and b.fill ~= fill then b = nil end
    if not b then
        if Shapes.Radius() == 0 then
            -- nothing to draw yet: remembered, made when a radius is picked
            boxes[frame] = false
            return
        end
        b = { fill = fill, fillParts = {}, rings = {} }
        for i, c in ipairs(CORNERS) do
            local t = Piece(frame, fill, Shapes.CORNER_FILL)
            t:SetPoint(c[1])
            t:SetTexCoord(c[2], c[3], c[4], c[5])
            b.fillParts[i] = t
        end
        for i = 5, 7 do b.fillParts[i] = Piece(frame, fill) end
        boxes[frame] = b
        hooksecurefunc(fill, "SetVertexColor", function() SyncFill(b) end)
        hooksecurefunc(fill, "Show", function() SyncFill(b) end)
        hooksecurefunc(fill, "Hide", function() SyncFill(b) end)
        frame:HookScript("OnSizeChanged", function() if b.r ~= nil then Lay(frame, b) end end)
    end
    if strips and not b.strips then
        b.strips = strips
        for i, c in ipairs(CORNERS) do
            local t = Piece(frame, strips[1], Shapes.CORNER_RING[Shapes.Radius()] or Shapes.CORNER_RING[4])
            t:SetPoint(c[1])
            t:SetTexCoord(c[2], c[3], c[4], c[5])
            b.rings[i] = t
        end
        local function Edge() SyncEdge(b) end
        local function Painted(_, r, g, bl, a) b.edge = { r, g, bl, a or 1 } SyncEdge(b) end
        hooksecurefunc(strips[1], "SetVertexColor", Painted)
        hooksecurefunc(strips[1], "SetColorTexture", Painted)
        hooksecurefunc(strips[1], "Show", Edge)
        hooksecurefunc(strips[1], "Hide", Edge)
    end
    Lay(frame, b)
end

-- ============================================================
-- A CHOICE CHANGED: every icon and bar again
-- ============================================================
function Shapes.Changed()
    -- every icon the helper ever cropped is cropped again, which shapes it
    -- (Look.CropIcon asks Shapes.Icon)
    if ns.Look and ns.Look.RecropAll then ns.Look.RecropAll() end
    for bar, part in pairs(bars) do pcall(Shapes.ShadeBar, bar, part or nil) end
    for frame in pairs(boxes) do Shapes.Round(frame) end
end

-- the Style page's samples: a few icons in the shape now
local SAMPLE_ICONS = { 132333, 136243, 135358, 134830 }
function Shapes.IconSamples(parent)
    local f = CreateFrame("Frame", nil, parent)
    local x, size, gap = 0, 36, 10
    for i, id in ipairs(SAMPLE_ICONS) do
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(size, size)
        holder:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 0)
        local t = holder:CreateTexture(nil, "ARTWORK")
        t:SetAllPoints()
        t:SetTexture(id)
        if ns.Look and ns.Look.CropIcon then ns.Look.CropIcon(t, size, size, { border = true, look = "zacui" }) end
        x = x + size + gap
    end
    f:SetSize(x - gap, size)
    return f
end
