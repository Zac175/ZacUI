-- NP_Effects - what a plate can be made to do without writing code: a
-- glow round its health bar, the bar in a colour of your own, a word over
-- it. Part of ZacUI; load order is set by the TOC.
--
-- WHY (2026-11-30, Zac: "i want the ability to add custom scripts textures
-- lua code glow effects ... plater level customization", "basically anyone
-- should be able to do anything"). The script engine (NP_Scripts) already
-- runs any Lua against a plate, but only for someone who writes Lua. This
-- file is the other half:
--   * A TOOLKIT, for scripts and for the engine alike (scripts reach it as
--     ZNP.Effects):
--       Effects.Glow(plate, { style = , color = { r, g, b }, size = })
--       Effects.StopGlow(plate)
--       Effects.BarColor(plate, r, g, b)      Effects.BarColor(plate, nil)
--       Effects.Label(plate, "KICK", r, g, b) Effects.Label(plate, nil)
--     Glow styles (Effects.STYLES): "pixel" dashes that walk round the bar,
--     "soft" a halo, "border" a solid edge, "pulse" an edge that breathes.
--   * EFFECTS (rules): an entry in ZacUIDB.npScripts.rules with a trigger
--     (the script triggers, plus "health" = at or under a percent, and
--     "target" = the plate of your target) and an `fx` table saying which
--     of the three to wear while it matches. NP_Scripts runs them through
--     the same show / hide path as a script, so they cost what a script
--     costs and nothing when none is switched on.
--
-- SEVERAL EFFECTS ON ONE PLATE. Each piece (glow, bar colour, word, and
-- the ones below) is taken from the first effect in the list that is on
-- for that plate and sets it, so the order of the list is the order of
-- importance.
--
-- MORE TO WEAR (2026-11-30, second round: "anyone should be able to do
-- anything"):
--       Effects.NameColor(plate, r, g, b)     Effects.NameColor(plate, nil)
--       Effects.Scale(plate, 1.3)             Effects.Scale(plate, nil)
--       Effects.Alpha(plate, 0.4)             Effects.Alpha(plate, nil)
--       Effects.Icon(plate, { texture = , size = , side = })   Effects.Icon(plate, nil)
--       Effects.Sound(what)
--   texture: a game icon's name ("Spell_Fire_Fireball"), a file of your own
--   ("Interface\\AddOns\\MyStuff\\skull.tga") or a file number. side: one of
--   Effects.SIDES. Sound: whatever ZacUI's sound picker gives (Core_Sounds). The size and the opacity go through the engine's own passes
--   (NP_Core PlateScale / PlateAlpha), so they glide with the animations and
--   multiply the target's size instead of fighting it.
--   Effects.STARTERS: ready-made effects the settings page can add.
--
-- COST. Nothing is built until a plate first wears something: one overlay
-- frame per plate, its textures made once and reused. The moving styles
-- ride ONE OnUpdate for every plate, shown only while a plate glows.

local ADDON_NAME = ...
-- Zacui_Nameplates is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end

local NP = ns.Nameplates
if not NP then return end

local FX = {}
NP.Effects = FX

local math_floor, math_sin, math_max = math.floor, math.sin, math.max
local FLAT = ns.FLAT or "Interface\\Buttons\\WHITE8X8"

FX.STYLES = { "pixel", "soft", "border", "pulse" }
FX.STYLE_NAME = { pixel = "Moving dashes", soft = "Soft glow", border = "Solid border", pulse = "Pulsing border" }
FX.DEFAULT_COLOR = { 1, 0.85, 0.2 }
local DASHES = 8            -- of the "pixel" style
local SOFT_ALPHA = { 0.55, 0.3, 0.12 }
local LAP = 3               -- seconds for the dashes to go once round
local BREATH = 1.2          -- seconds for one pulse

-- ============================================================
-- THE GLOW
-- ============================================================
local moving = {}           -- [overlay] = true: the plates the driver animates
local driver = CreateFrame("Frame")
driver:Hide()

local function Tex(g, add)
    local t = g:CreateTexture(nil, "OVERLAY")
    t:SetTexture(FLAT)
    if add then t:SetBlendMode("ADD") end
    t:Hide()
    return t
end

-- four textures as a ring `out` pixels outside the bar, `t` thick
local function Ring(g, ring, out, t)
    local top, bottom, left, right = ring[1], ring[2], ring[3], ring[4]
    top:ClearAllPoints()
    top:SetPoint("BOTTOMLEFT", g, "TOPLEFT", -out - t, out)
    top:SetPoint("BOTTOMRIGHT", g, "TOPRIGHT", out + t, out)
    top:SetHeight(t)
    bottom:ClearAllPoints()
    bottom:SetPoint("TOPLEFT", g, "BOTTOMLEFT", -out - t, -out)
    bottom:SetPoint("TOPRIGHT", g, "BOTTOMRIGHT", out + t, -out)
    bottom:SetHeight(t)
    left:ClearAllPoints()
    left:SetPoint("TOPRIGHT", g, "TOPLEFT", -out, out)
    left:SetPoint("BOTTOMRIGHT", g, "BOTTOMLEFT", -out, -out)
    left:SetWidth(t)
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", g, "TOPRIGHT", out, out)
    right:SetPoint("BOTTOMLEFT", g, "BOTTOMRIGHT", out, -out)
    right:SetWidth(t)
end

local function Overlay(f)
    local g = f._znpGlow
    if g then return g end
    local bar = f.health or f
    g = CreateFrame("Frame", nil, bar)
    g:SetAllPoints(bar)
    g:SetFrameLevel((bar:GetFrameLevel() or 1) + 4)
    g.edge = { Tex(g), Tex(g), Tex(g), Tex(g) }
    g.soft = {}
    for i = 1, #SOFT_ALPHA do g.soft[i] = { Tex(g, true), Tex(g, true), Tex(g, true), Tex(g, true) } end
    g.dash = {}
    for i = 1, DASHES do g.dash[i] = Tex(g) end
    g:Hide()
    f._znpGlow = g
    return g
end

-- the overlay is on screen while it has a glow or an icon to show
local function Settle(g)
    g:SetShown(g.style ~= nil or g.iconOn == true)
end

local function HideAll(g)
    for i = 1, 4 do g.edge[i]:Hide() end
    for _, ring in ipairs(g.soft) do for i = 1, 4 do ring[i]:Hide() end end
    for i = 1, DASHES do g.dash[i]:Hide() end
end

-- one dash, `at` pixels along the bar's outline (clockwise from the top
-- left), `len` long and `t` thick; a dash stays on the side it starts on
local function PlaceDash(tex, g, at, len, t, w, h)
    tex:ClearAllPoints()
    if at < w then
        tex:SetSize(math.min(len, w - at), t)
        tex:SetPoint("BOTTOMLEFT", g, "TOPLEFT", at, 0)
    elseif at < w + h then
        local d = at - w
        tex:SetSize(t, math.min(len, h - d))
        tex:SetPoint("TOPLEFT", g, "TOPRIGHT", 0, -d)
    elseif at < 2 * w + h then
        local d = at - w - h
        tex:SetSize(math.min(len, w - d), t)
        tex:SetPoint("TOPRIGHT", g, "BOTTOMRIGHT", -d, 0)
    else
        local d = at - 2 * w - h
        tex:SetSize(t, math.min(len, h - d))
        tex:SetPoint("BOTTOMRIGHT", g, "BOTTOMLEFT", 0, d)
    end
end

local function Step(g, elapsed)
    g.clock = (g.clock or 0) + elapsed
    if g.style == "pulse" then
        local a = 0.35 + 0.65 * (0.5 + 0.5 * math_sin(g.clock / BREATH * 6.2832))
        for i = 1, 4 do g.edge[i]:SetAlpha(a) end
    elseif g.style == "pixel" then
        local w, h = g:GetWidth() or 0, g:GetHeight() or 0
        if w <= 0 or h <= 0 then return end
        local around = 2 * (w + h)
        local len = around / (DASHES * 2)
        local start = (g.clock / LAP * around) % around
        for i = 1, DASHES do
            PlaceDash(g.dash[i], g, (start + (i - 1) * around / DASHES) % around, len, g.size, w, h)
        end
    end
end

driver:SetScript("OnUpdate", function(_, elapsed)
    local any = false
    for g in pairs(moving) do
        if g:IsVisible() then Step(g, elapsed) end
        any = true
    end
    if not any then driver:Hide() end
end)

-- spec: { style = one of FX.STYLES, color = { r, g, b }, size = pixels }
function FX.Glow(f, spec)
    if not f then return end
    local style = type(spec) == "table" and spec.style or nil
    if not FX.STYLE_NAME[style] then return FX.StopGlow(f) end
    local g = Overlay(f)
    local c = type(spec.color) == "table" and spec.color or FX.DEFAULT_COLOR
    local r, gr, b = c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1
    local size = math_max(1, math_floor(tonumber(spec.size) or 2))
    HideAll(g)
    g.style, g.size = style, size
    moving[g] = nil
    if style == "border" or style == "pulse" then
        Ring(g, g.edge, 0, size)
        for i = 1, 4 do
            g.edge[i]:SetVertexColor(r, gr, b, 1)
            g.edge[i]:SetAlpha(1)
            g.edge[i]:Show()
        end
    elseif style == "soft" then
        for n, ring in ipairs(g.soft) do
            Ring(g, ring, (n - 1) * size, size)
            for i = 1, 4 do
                ring[i]:SetVertexColor(r, gr, b, SOFT_ALPHA[n])
                ring[i]:Show()
            end
        end
    else -- pixel
        for i = 1, DASHES do
            g.dash[i]:SetVertexColor(r, gr, b, 1)
            g.dash[i]:Show()
        end
    end
    Settle(g)
    if style == "pulse" or style == "pixel" then
        moving[g] = true
        Step(g, 0)
        driver:Show()
    end
end

function FX.StopGlow(f)
    local g = f and f._znpGlow
    if not g then return end
    moving[g] = nil
    g.style = nil
    HideAll(g)
    Settle(g)
end

-- the style a plate's glow is showing now (nil: none)
function FX.GlowStyle(f)
    local g = f and f._znpGlow
    return g and g:IsShown() and g.style or nil
end

-- ============================================================
-- A PICTURE ON THE PLATE
-- ============================================================
FX.SIDES = { "left", "right", "top", "center" }
FX.SIDE_NAME = { left = "Left of the bar", right = "Right of the bar", top = "Above the name", center = "Over the bar" }

-- What someone typed -> what SetTexture takes, and whether it is one of the
-- game's square icons (those are cropped to lose their built-in border).
-- nil for nothing usable.
function FX.Texture(v)
    if type(v) == "number" then return v, false end
    if type(v) ~= "string" then return nil end
    v = v:match("^%s*(.-)%s*$")
    if v == "" then return nil end
    local n = tonumber(v)
    if n then return n, false end
    if v:find("[\\/]") then
        v = v:gsub("/", "\\")
        return v, v:lower():find("^interface\\icons\\") ~= nil
    end
    return "Interface\\Icons\\" .. v, true
end

-- spec: { texture = (see FX.Texture), size = pixels, side = one of FX.SIDES }
function FX.Icon(f, spec)
    if not f then return end
    local tex, isIcon
    if type(spec) == "table" then tex, isIcon = FX.Texture(spec.texture) end
    local g = f._znpGlow
    if not tex then
        if g and g.icon then g.icon:Hide() end
        if g then g.iconOn = false Settle(g) end
        return
    end
    g = Overlay(f)
    local icon = g.icon
    if not icon then
        icon = g:CreateTexture(nil, "OVERLAY", nil, 2)
        g.icon = icon
    end
    local size = math_max(4, math_floor(tonumber(spec.size) or 20))
    local side = FX.SIDE_NAME[spec.side] and spec.side or "left"
    icon:SetTexture(tex)
    if isIcon then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) else icon:SetTexCoord(0, 1, 0, 1) end
    icon:SetSize(size, size)
    icon:ClearAllPoints()
    if side == "left" then icon:SetPoint("RIGHT", g, "LEFT", -4, 0)
    elseif side == "right" then icon:SetPoint("LEFT", g, "RIGHT", 4, 0)
    elseif side == "top" then icon:SetPoint("BOTTOM", f.name or g, "TOP", 0, 2)
    else icon:SetPoint("CENTER", g, "CENTER", 0, 0) end
    icon:Show()
    g.iconOn, g.iconTex, g.iconSide = true, tex, side
    Settle(g)
end

-- the picture a plate is showing now and where (nil: none)
function FX.IconShown(f)
    local g = f and f._znpGlow
    if g and g.iconOn and g:IsShown() then return g.iconTex, g.iconSide end
    return nil
end

-- ============================================================
-- A SOUND
-- ============================================================
-- what: anything ZacUI's sound picker gives or its player takes (Core_Sounds):
-- a game sound's name, a shared media name, a file, a sound number,
-- "tts:words". true when something was handed to the game to play.
function FX.Sound(what)
    if what == nil or what == "" or what == "none" then return false end
    if not ns.PlaySoundRef then return false end
    return ns.PlaySoundRef(what) and true or false
end

-- ============================================================
-- THE BAR'S COLOUR AND THE WORD
-- ============================================================
-- (NP.UpdateColor asks for f._znpFxBar last, over every other colour)
function FX.BarColor(f, r, g, b)
    if not f then return end
    if type(r) == "table" then r, g, b = r[1] or r.r, r[2] or r.g, r[3] or r.b end
    local old = f._znpFxBar
    if r and g and b then
        if old and old[1] == r and old[2] == g and old[3] == b then return end
        f._znpFxBar = { r, g, b }
    else
        if not old then return end
        f._znpFxBar = nil
    end
    if NP.UpdateColor and f.unit then NP.UpdateColor(f) end
end

-- (NP.FillName asks for f._znpFxName over the name's own colour)
function FX.NameColor(f, r, g, b)
    if not f then return end
    if type(r) == "table" then r, g, b = r[1] or r.r, r[2] or r.g, r[3] or r.b end
    local old = f._znpFxName
    if r and g and b then
        if old and old[1] == r and old[2] == g and old[3] == b then return end
        f._znpFxName = { r, g, b }
    else
        if not old then return end
        f._znpFxName = nil
    end
    if NP.UpdateName and f.unit then NP.UpdateName(f) end
end

-- The plate's size, times this (1.3 = a third bigger), and its opacity
-- (0.4 = mostly see-through). nil gives each back to the engine. Both are
-- read in NP_Core's PlateScale / PlateAlpha, which NP.UpdateTarget runs.
local function Passed(f, field, v, lo, hi)
    v = tonumber(v)
    if v then v = math.min(hi, math_max(lo, v)) end
    if f[field] == v then return end
    f[field] = v
    if NP.UpdateTarget and f.unit then NP.UpdateTarget(f) end
end
function FX.Scale(f, times)
    if f then Passed(f, "_znpFxScale", times, 0.3, 3) end
end
function FX.Alpha(f, a)
    if f then Passed(f, "_znpFxAlpha", a, 0.05, 1) end
end

function FX.Label(f, text, r, g, b)
    if not f then return end
    local fs = f._znpLabel
    if not text or text == "" then
        if fs then fs:Hide() end
        return
    end
    if not fs then
        fs = f:CreateFontString(nil, "OVERLAY")
        -- (a font at birth: a FontString with none errors on its first SetText)
        if NP.SetNPFont then NP.SetNPFont(fs, 11) else fs:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE") end
        fs:SetPoint("BOTTOM", f.name or f.health or f, "TOP", 0, 2)
        f._znpLabel = fs
    end
    if type(r) == "table" then r, g, b = r[1] or r.r, r[2] or r.g, r[3] or r.b end
    fs:SetText(text)
    fs:SetTextColor(r or 1, g or 1, b or 1, 1)
    fs:Show()
end

-- ============================================================
-- EFFECTS (RULES)
-- ============================================================
-- which of the list's effects are on for this plate: f._znpRules[rule]
local function Rules()
    local S = NP.Scripts
    return S and S.DB and S.DB().rules or {}
end

-- wear what the first matching effect that sets it says, per piece
function FX.Refresh(f)
    local on = f._znpRules
    local glow, bar, label, name, scale, alpha, icon
    if on then
        for _, rule in ipairs(Rules()) do
            local fx = on[rule] and rule.enabled and rule.fx
            if type(fx) == "table" then
                if not glow and FX.STYLE_NAME[fx.glow] then glow = fx end
                if not bar and type(fx.bar) == "table" then bar = fx.bar end
                if not label and type(fx.label) == "string" and fx.label ~= "" then label = fx end
                if not name and type(fx.name) == "table" then name = fx.name end
                if not scale and tonumber(fx.scale) and tonumber(fx.scale) ~= 1 then scale = tonumber(fx.scale) end
                if not alpha and tonumber(fx.alpha) and tonumber(fx.alpha) < 1 then alpha = tonumber(fx.alpha) end
                if not icon and FX.Texture(fx.icon) then icon = fx end
            end
        end
    end
    if glow then FX.Glow(f, { style = glow.glow, color = glow.glowColor, size = glow.glowSize })
    else FX.StopGlow(f) end
    if bar then FX.BarColor(f, bar) else FX.BarColor(f, nil) end
    if label then FX.Label(f, label.label, label.labelColor) else FX.Label(f, nil) end
    if name then FX.NameColor(f, name) else FX.NameColor(f, nil) end
    FX.Scale(f, scale)
    FX.Alpha(f, alpha)
    if icon then FX.Icon(f, { texture = icon.icon, size = icon.iconSize, side = icon.iconSide })
    else FX.Icon(f, nil) end
end

-- does this effect change anything on a plate? (the page says so when not)
function FX.Wears(fx)
    if type(fx) ~= "table" then return false end
    return (FX.STYLE_NAME[fx.glow] ~= nil or type(fx.bar) == "table"
        or (type(fx.label) == "string" and fx.label ~= "") or type(fx.name) == "table"
        or (tonumber(fx.scale) and tonumber(fx.scale) ~= 1) or (tonumber(fx.alpha) and tonumber(fx.alpha) < 1)
        or FX.Texture(fx.icon) ~= nil or (fx.sound ~= nil and fx.sound ~= "" and fx.sound ~= "none")) and true or false
end

-- an effect's sound, as it comes on for a plate: once a second at most
-- per effect, however many plates it lands on together
local soundAt = setmetatable({}, { __mode = "k" })
FX.SOUND_GAP = 1

function FX.RuleShow(f, rule)
    if not f then return end
    f._znpRules = f._znpRules or setmetatable({}, { __mode = "k" })
    local was = f._znpRules[rule]
    f._znpRules[rule] = true
    FX.Refresh(f)
    local sound = not was and type(rule.fx) == "table" and rule.fx.sound
    if sound and sound ~= "" then
        local now = GetTime and GetTime() or 0
        if not soundAt[rule] or now - soundAt[rule] >= FX.SOUND_GAP then
            soundAt[rule] = now
            FX.Sound(sound)
        end
    end
end

function FX.RuleHide(f, rule)
    if not (f and f._znpRules) then return end
    f._znpRules[rule] = nil
    FX.Refresh(f)
end

-- a new effect as the page makes it
function FX.NewRule()
    return { name = "New effect", enabled = false, rev = 1, triggerKind = "npc", triggers = "",
        fx = { glow = "pixel", glowColor = { FX.DEFAULT_COLOR[1], FX.DEFAULT_COLOR[2], FX.DEFAULT_COLOR[3] } } }
end

-- Ready-made effects the page offers ("Add a starter"). Each is added as
-- a copy, switched off, and is then the user's own to change.
FX.STARTERS = {
    { name = "My target: soft glow", triggerKind = "target", triggers = "",
        fx = { glow = "soft", glowColor = { 1, 1, 1 } } },
    { name = "Low health: red bar and a word", triggerKind = "health", triggers = "20",
        fx = { bar = { 1, 0.2, 0.2 }, label = "LOW", labelColor = { 1, 0.3, 0.3 } } },
    { name = "Casting at me: pulsing border", triggerKind = "castme", triggers = "",
        fx = { glow = "pulse", glowColor = { 1, 0.25, 0.25 }, label = "ON YOU", labelColor = { 1, 0.4, 0.4 } } },
    { name = "It is on me: red name", triggerKind = "threat", triggers = "aggro",
        fx = { name = { 1, 0.3, 0.3 } } },
    { name = "Skull: bigger with a border", triggerKind = "mark", triggers = "skull",
        fx = { glow = "border", glowColor = { 1, 1, 1 }, scale = 1.2 } },
    { name = "Boss: bigger", triggerKind = "boss", triggers = "",
        fx = { scale = 1.25 } },
    { name = "Not in a fight: faded", triggerKind = "combat", triggers = "", neg = true,
        fx = { alpha = 0.5 } },
    { name = "Elite under 35%: moving dashes", triggerKind = "elite", triggers = "",
        also = { { triggerKind = "health", triggers = "35" } },
        fx = { glow = "pixel", glowColor = { 1, 0.6, 0.1 } } },
}
