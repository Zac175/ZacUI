-- Config_PagesNameplates - the Nameplates page. Every value the plate
-- engine reads is editable here, live, and shown on sample plates in the
-- preview dock (NP_Preview builds them with the engine's own code).
-- Part of ZacUI; load order is set by the TOC.
--
-- THE SHAPE (the settings guide's standard order):
--   General    what shows and when: plates, target, fading, priority
--              mobs, threat, extras, debuff groups and their members
--   Look       textures, bar colours, sizes, every colour, target marks
--   Text       the plate font, then one font per text on the plate
--   Animation  the plates' fades, size changes, entrances
--   Position   name and marker spots, click box, debuff groups' spots
--   Plate styles  the player's own plates, by kind of unit (2026-12-09)
--   Advanced   resets and custom debuffs
-- then the two features that live on the plates but are not drawn by
-- them: the Crosshair, and Scripts.
--
-- Saved keys are the ones the engine has always read (ZacUIDB.nameplates);
-- the new ones (fonts, colours, animations) are filled from NP_Core's
-- DEFAULTS, which are exactly what the plates drew before they existed.

local ADDON_NAME = ...
-- Zacui_Nameplates is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end
-- (Zacui_Options: this page only where its part is loaded)
if not ns.Nameplates then return end

-- shared state from earlier ZacUI files
local Print = ns.Print
local RefreshConfig = ns.RefreshConfig
local RegisterPage = ns.RegisterPage
local UI = ns.UI

local M, F = UI.M, UI.F

local function NPRefresh()
    local NP = ns.Nameplates
    if NP then NP.RefreshAll() end
end

-- Copy to the other side (finish pass): the sections and their keys
-- (NP_Core's enemy / friendly tables); a side takes only the keys it has
local NP_SECTIONS = {
    { label = "Sizes", hint = "bar and cast bar", keys = { "width", "height", "combatWidth", "combatHeight",
        "castWidth", "castHeight" } },
    { label = "Texts", hint = "sizes, fonts, colours, places", keys = { "castTextSize", "nameSize", "namePos",
        "nameJustify", "levelShow", "levelSize", "percent", "percentSize", "nameFont", "levelFont", "percentFont",
        "castFont", "nameColor", "percentColor", "nameClassColor", "npcNameGame", "anchors" } },
    { label = "Raid marker", hint = "where and how big", keys = { "markerPos", "markerSize", "markerX", "markerY" } },
}

-- the words people type that are not on the page
do
    local extra = " font fonts typeface outline shadow colour color colours texture textures "
        .. "background border animation animations animate fade fading scale size grow shrink "
        .. "pop slide flash preview sample test arrow arrows crosshair "
        .. "reticle priority important boss totem quest marker skull raid mark click box spark "
        .. "interrupt channel spell name level percent glow neon hover mouseover "
        .. "state states edge opacity alpha visibility faded casting uninterruptible "
        .. "style styles custom design designs own boss bosses elite elites rare totem totems pet pets"
    ns.AddMenuKeywords("nameplates", extra)
end

-- ============================================================
-- BIND HELPERS - every control edits ZacUIDB.nameplates directly and
-- asks the engine to re-fit the live plates (the crosshair block passes
-- a refresh of its own). The widgets raise the
-- change signal themselves, so the preview follows every one.
-- ============================================================
local function BindCheck(L, tbl, key, label, desc, refresh)
    local w = UI.Checkbox(L.current, label, tbl[key] and true or false,
        function(v)
            tbl[key] = v and true or false
            local fn = refresh or NPRefresh
            fn()
        end)
    L:Row(w, 17)
    if desc then L:Desc(desc) end
    return w
end

local function BindSlider(L, tbl, key, label, opts)
    opts = opts or {}
    local refresh = opts.refresh or NPRefresh
    local w = UI.Slider(L.current, {
        width = opts.width or 200, min = opts.min, max = opts.max, step = opts.step or 1,
        value = opts.get and opts.get(tbl[key]) or tbl[key],
        label = label, format = opts.format,
        onChange = function(v)
            tbl[key] = opts.set and opts.set(v) or v
            refresh()
        end,
    })
    L:Row(w, 40)
    if opts.desc then L:Desc(opts.desc) end
    return w
end

local function PX(v) return v .. " px" end
local function PCT(v) return v .. "%" end
-- a 0..1 value shown as a percentage slider
local function PctOpts(def, opts)
    opts = opts or {}
    opts.get = function(v) return math.floor((v or def) * 100 + 0.5) end
    opts.set = function(v) return v / 100 end
    opts.format = PCT
    return opts
end

-- A labelled dropdown over a key; items are { text, value } pairs.
local function BindDropdown(L, tbl, key, label, items, desc, refresh)
    local title = UI.Font(L.current, F.LABEL, { text = label })
    L:Row(title, 16)
    local function TextOf(v)
        for _, it in ipairs(items) do
            if it.value == v then return it.text end
        end
        return tostring(v)
    end
    local dd = UI.Dropdown(L.current, { width = 240,
        items = function() return items end,
        selectedValue = function() return tbl[key] end,
        selected = function() return TextOf(tbl[key]) end,
        onSelect = function(v)
            tbl[key] = v
            local fn = refresh or NPRefresh
            fn()
        end })
    L:Row(dd, M.DROPDOWN_H + 6)
    if desc then L:Desc(desc) end
    return dd
end

-- A colour kept in OUR settings as an {r, g, b[, a]} array - the shape
-- the engine reads. UI.ColorPicker's getter takes the array as it is.
local function ColorSet(tbl, key, alpha, refresh)
    return function(r, g, b, a)
        local c = { r, g, b }
        if alpha then c[4] = a or 1 end
        tbl[key] = c
        local fn = refresh or NPRefresh
        fn()
    end
end

local function BindColor(L, tbl, key, label, opts)
    opts = opts or {}
    local w = UI.ColorPicker(L.current, { label = label, alpha = opts.alpha,
        tooltip = opts.tooltip,
        get = function() return tbl[key] or opts.default or { 1, 1, 1 } end,
        set = ColorSet(tbl, key, opts.alpha, opts.refresh) })
    L:Row(w, 20)
    if opts.desc then L:Desc(opts.desc) end
    return w
end

-- A row of preset swatches under a colour: one click sets the stored
-- {r,g,b} and repaints the picker above it. The border lights gold on
-- the preset that matches what is stored. A hand-made control, so it
-- raises the change signal itself.
-- (one swatch's frame, fill and edge: handed back by the settings pool
-- on a rebuild instead of made again)
local function NewPresetSwatch(row)
    local sw = CreateFrame("Button", nil, row)
    sw:SetSize(18, 14)
    local fill = sw:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    sw._zPresetFill = fill
    UI.Border(sw, "ui", "border")
    return sw
end

local function BindPresetRow(L, tbl, key, presets, refresh, picker)
    local row = UI.Holder(L.current)
    row:SetSize(300, 14)
    local x = 0
    for _, preset in ipairs(presets) do
        local sw = ns.UIPool and ns.UIPool.Make("NPPresetSwatch", NewPresetSwatch, row) or NewPresetSwatch(row)
        sw:SetPoint("LEFT", row, "LEFT", x, 0)
        local fill = sw._zPresetFill
        local pc = preset.color
        fill:SetColorTexture(pc[1], pc[2], pc[3], 1)
        sw._zPaint = function(self)
            local c = tbl[key]
            local sel = c and math.abs((c[1] or 0) - pc[1]) < 0.02
                and math.abs((c[2] or 0) - pc[2]) < 0.02
                and math.abs((c[3] or 0) - pc[3]) < 0.02
            local b = ns.GetColor("ui", sel and "accent" or "border")
            for _, t in ipairs(self._zBorder or {}) do
                t:SetVertexColor(b.r, b.g, b.b, 1)
            end
        end
        sw:_zPaint()
        UI.Tooltip(sw, preset.name)
        sw:SetScript("OnClick", function()
            tbl[key] = { pc[1], pc[2], pc[3] }
            if picker and picker.Refresh then picker.Refresh() end
            for _, sib in ipairs({ row:GetChildren() }) do
                if sib._zPaint then sib:_zPaint() end
            end
            local fn = refresh or NPRefresh
            fn()
            if ns.SettingsChanged then ns.SettingsChanged("preset") end
        end)
        x = x + 22
    end
    L:Row(row, 18)
    return row
end

-- The plate font's name for the font pickers' "nil" (false = ZacUI's).
local function PlateFace()
    local NP = ns.Nameplates
    local f = NP and NP.DB().fontName
    if type(f) == "string" and f ~= "" then return f end
    return nil
end

-- One text's font: the size in its old key (sizeKey) so saved settings
-- keep working, the rest (face, outline, shadow) in a spec beside it
-- (specKey). sizeKey nil = the size lives in the spec too.
local function BindFont(L, label, tbl, sizeKey, specKey, defSize, opts)
    opts = opts or {}
    local refresh = opts.refresh or NPRefresh
    local picker = UI.FontPicker(L.current, {
        label = label, width = 400, defaultLabel = "Plate font",
        get = function()
            local t = {}
            for k, v in pairs(tbl[specKey] or {}) do t[k] = v end
            if sizeKey then t.size = tbl[sizeKey] end
            return t
        end,
        set = function(new)
            local sp = {}
            for k, v in pairs(new) do
                if not (sizeKey and k == "size") then sp[k] = v end
            end
            if sizeKey and new.size then tbl[sizeKey] = new.size end
            tbl[specKey] = sp
            refresh()
        end,
        defaults = { face = PlateFace(), size = defSize, outline = "outline", shadow = false },
        minSize = opts.min or 6, maxSize = opts.max or 32, sample = opts.sample,
    })
    L:Add(picker, 10)
    if opts.desc then L:Desc(opts.desc) end
    return picker
end

-- The same font binding as a get / set / defaults trio, for ZacUI's
-- UI.TextElement (font, colour, format and spot of one text in a group).
local function FontAccess(tbl, sizeKey, specKey, defSize, refresh)
    refresh = refresh or NPRefresh
    local function get()
        local t = {}
        for k, v in pairs(tbl[specKey] or {}) do t[k] = v end
        if sizeKey then t.size = tbl[sizeKey] end
        return t
    end
    local function set(new)
        local sp = {}
        for k, v in pairs(new or {}) do
            if not (sizeKey and k == "size") then sp[k] = v end
        end
        if sizeKey and new and new.size then tbl[sizeKey] = new.size end
        tbl[specKey] = sp
        refresh()
    end
    return get, set, { face = PlateFace(), size = defSize, outline = "outline", shadow = false }
end

-- An {r, g, b[, a]} colour of ours as a TextElement colour entry.
local function ColorEntry(tbl, key, label, def)
    return { label = label, alpha = true,
        get = function() return tbl[key] or def or { 1, 1, 1 } end,
        set = ColorSet(tbl, key, true) }
end

-- ZacUI's customization standard on the plates: where each text and part
-- sits, per side (d.enemy.anchors.<key> / d.friendly.anchors.<key>), and
-- the health percent's format (cfg.formats.percent). Group keys carry an
-- "np." prefix so they never meet the unit frames' own "name" group.
-- the state the Look tab's state editor was on, across rebuilds
local STATE_PICK = {}

local function NPAccess(tbl, family, key)
    return ns.CustomAccess(tbl, family, key, NPRefresh)
end
local function NPTargets(self)
    local NP = ns.Nameplates
    local out = {}
    for _, k in ipairs(NP.ANCHOR_TARGETS or {}) do
        if k ~= self then out[#out + 1] = { value = k, text = NP.ANCHOR_LABELS[k] or k } end
    end
    return out
end
local function NPAnchorDef(side, key)
    return function() return ns.Nameplates.AnchorDefaults(side, key) end
end

-- One animation: a spec under ZacUIDB.nameplates.anim (NP_Core's
-- DEFAULTS fill it with "none", today's behaviour).
local function BindAnim(L, key, label, styles, desc)
    local NP = ns.Nameplates
    local d = NP.DB()
    local picker = UI.AnimationPicker(L.current, {
        label = label, styles = styles, width = 400,
        get = function() return d.anim[key] end,
        set = function(spec) d.anim[key] = spec end,
    })
    L:Add(picker, 8)
    if desc then L:Desc(desc) end
    return picker
end

local NAME_POS = {
    { text = "Inside the bar", value = "inside" },
    { text = "Above the bar", value = "above" },
}
local NAME_JUSTIFY = {
    { text = "Left, after the level", value = "LEFT" },
    { text = "Centred", value = "CENTER" },
}
local MARKER_POS = {
    { text = "Above the bar", value = "above" },
    { text = "On the bar, centred", value = "centre" },
    { text = "Left of the bar", value = "left" },
    { text = "Left end of the bar", value = "level" },
}
local ARROW_STYLES = {
    { text = "Box all round the bar", value = "box" },
    { text = "Corner brackets", value = "brackets" },
    { text = "Glowing chevron", value = "chevron" },
    { text = "Solid triangles", value = "solid" },
    { text = "Thin chevron", value = "thin" },
}
local ARROW_COLORS = {
    { text = "The crosshair's colour (live)", value = "crosshair" },
    { text = "White", value = "white" },
    { text = "My own colour", value = "custom" },
}

-- ============================================================
-- PREVIEW - sample plates in the dock (NP_Preview's scenes)
-- ============================================================
local MODES = {
    { id = "enemy", label = "Enemy" },
    { id = "target", label = "Target" },
    { id = "casting", label = "Casting" },
    { id = "friendly", label = "Friendly" },
    { id = "important", label = "Important" },
}

local function BuildPreview(canvas, P)
    local NP = ns.Nameplates
    local S = NP.Sample
    local st = P.store
    st.sets = {}
    st.serial = 0
    for _, m in ipairs(MODES) do
        -- a small host the plates hang from; update centres it on what
        -- they draw and sizes the canvas to that
        local host = CreateFrame("Frame", nil, canvas)
        host:SetSize(10, 10)
        host:SetPoint("CENTER", canvas, "CENTER", 0, 0)
        host:Hide()
        local set = { host = host, plates = {} }
        for i, s in ipairs(S.SCENES[m.id]) do
            -- each sample hangs from a slot of its own, so a plate that
            -- grows (the target, a priority mob) grows about its centre
            local slot = CreateFrame("Frame", nil, host)
            slot:SetSize(1, 1)
            slot:SetPoint("CENTER", host, "CENTER", s.x or 0, s.y or 0)
            local f = S.New(slot)
            f:SetPoint("CENTER", slot, "CENTER", 0, 0)
            set.plates[i] = f
        end
        if m.id == "target" then
            -- the HUD's cooldown row is lent to this scene; hand it back
            -- the moment the scene is not on screen
            host:HookScript("OnHide", function() S.ReleaseRow(set.plates[1]) end)
        elseif m.id == "important" then
            -- the mid-screen priority count, as a sample line
            local box = CreateFrame("Frame", nil, host)
            box:SetSize(230, 30)
            box:SetPoint("LEFT", host, "CENTER", 200, 0)
            local fs = box:CreateFontString(nil, "OVERLAY")
            NP.SetNPFont(fs, 22)
            fs:SetPoint("LEFT")
            fs:SetText("Lightning Totem x2")
            set.warnBox, set.warn = box, fs
        end
        st.sets[m.id] = set
    end
end

local function ModeOf(P)
    local st = P.store
    return (P.mode and st.sets[P.mode]) and P.mode or "enemy"
end

local function UpdatePreview(canvas, P)
    local NP = ns.Nameplates
    local S = NP.Sample
    local st = P.store
    local mode = ModeOf(P)
    for id, set in pairs(st.sets) do
        if id ~= mode then set.host:Hide() end
    end
    local set = st.sets[mode]
    set.host:Show()
    local scenes = S.SCENES[mode]
    for i, f in ipairs(set.plates) do
        local s = scenes[i]
        S.Fill(f, s, false)
    end
    if mode == "target" then S.ShowRow(set.plates[1], true) end
    if set.warn then
        local p = NP.DB().priority
        NP.StylePrioWarn(set.warn)
        set.warnBox:SetShown((p.enabled and p.countWarn ~= false) and true or false)
    end
    -- SIDE BY SIDE FROM WHAT THEY DRAW. A plate's width is a setting (and
    -- a priority mob or the target is drawn bigger, with auras and a
    -- threat strip hanging off it), so fixed offsets let the plates run
    -- into each other (Zac 2026-11-02: the Lightning Totem over Faerlina).
    -- Each plate is measured and the next starts a gap after it; the
    -- priority count line goes after the last one.
    if P.Measure then
        local GAP, cursor = 22, 0
        for i, f in ipairs(set.plates) do
            local slot = f:GetParent()
            local cx, _, w = P.Measure(f)
            if cx and w then
                -- Measure answers in the plate's own units; a priority mob
                -- or the target is drawn scaled up, so turn them into the
                -- host's (unscaled, the big plate ran into the next one)
                -- (where its size glide is heading, not where it is now)
                local hs = set.host:GetEffectiveScale() or 1
                local ps = slot.GetEffectiveScale and slot:GetEffectiveScale() or hs
                local fs = (ns.Nameplates.FX and ns.Nameplates.FX.Target) and ns.Nameplates.FX.Target(f, "scale")
                    or (f.GetScale and f:GetScale()) or 1
                local k = (tonumber(fs) or 1) * ps / (hs ~= 0 and hs or 1)
                cx, w = cx * k, w * k
                local x = cursor - cx + w / 2
                slot:ClearAllPoints()
                slot:SetPoint("CENTER", set.host, "CENTER", x, scenes[i].y or 0)
                cursor = x + cx + w / 2 + GAP
            end
        end
        if set.warnBox and set.warnBox:IsShown() then
            set.warnBox:ClearAllPoints()
            set.warnBox:SetPoint("LEFT", set.host, "CENTER", cursor, 0)
        end
    end
    -- the canvas is what the plates draw (where the settings put it),
    -- centred; the strip scales it
    if P.Measure then
        local cx, cy, w, h = P.Measure(set.host)
        if cx then
            set.host:ClearAllPoints()
            set.host:SetPoint("CENTER", canvas, "CENTER", -cx, -cy)
            P.Resize(w + 6, h + 6)
        end
    end
end

local function ReplayPreview(canvas, P)
    local NP = ns.Nameplates
    local S = NP.Sample
    local st = P.store
    st.serial = st.serial + 1
    local mine = st.serial
    local function Stale() return st.serial ~= mine end
    local mode = ModeOf(P)
    local set = st.sets[mode]
    local scenes = S.SCENES[mode]
    if mode == "target" then
        -- the target moves here from the plate below: the fade, the size
        -- and the marks' entrance play as they would in a fight
        for i, s in ipairs(scenes) do
            S.Fill(set.plates[i], setmetatable({ target = (i == 2) }, { __index = s }), false)
        end
        for i, s in ipairs(scenes) do
            S.Fill(set.plates[i], s, true)
        end
        S.ShowRow(set.plates[1], true)
    elseif mode == "casting" then
        for i, f in ipairs(set.plates) do S.ReplayCast(f, scenes[i], i == 1, Stale) end
    else
        for _, f in ipairs(set.plates) do
            if NP.FX then NP.FX.Appear(f) end
        end
        if set.warnBox and set.warnBox:IsShown() and ns.Motion then
            local spec = NP.DB().anim.prioWarn
            if spec and spec.style ~= "none" then ns.Motion.Show(set.warnBox, spec) end
        end
    end
end

-- ============================================================
-- CROSSHAIR - lines from the screen edges in to the target's plate
-- (NP_Crosshair). It draws over the world itself, so it is seen on
-- screen rather than in the preview.
-- ============================================================
local CH_MODES = {
    { value = "target",         text = "While I have an attackable target" },
    { value = "combat",         text = "In combat" },
    { value = "targetOrCombat", text = "Target or combat" },
    { value = "always",         text = "Always" },
}
local CH_LENGTHS = {
    { value = "full",  text = "Full screen" },
    { value = "short", text = "Short arms (200 px out from the plate)" },
    { value = "none",  text = "No lines (frame only)" },
}
local CH_FRAMES = {
    { value = "none",    text = "None" },
    { value = "box",     text = "Box" },
    { value = "corners", text = "Corner brackets" },
    { value = "ring",    text = "Ring (circle)" },
    { value = "oval",    text = "Oval (hugs the plate)" },
    { value = "dots",    text = "Dotted ring" },
    { value = "ticks",   text = "Four ticks" },
    { value = "arrows",  text = "Four arrows pointing in" },
}
local CH_FOLLOWS = {
    { value = "target", text = "My target's nameplate" },
    { value = "soft",   text = "Target, else the soft target's nameplate" },
    { value = "center", text = "Fixed screen centre (never follows)" },
}
local CH_PRESETS = {
    { name = "Red",   color = { 1, 0.2, 0.2 } },
    { name = "Green", color = { 0.3, 1, 0.35 } },
    { name = "White", color = { 1, 1, 1 } },
}

local function CrosshairSection(L)
    local CH = ns.Crosshair
    L:Card("Crosshair")
    if not CH or not CH.DB then
        L:Desc("The crosshair module did not load.")
        L:EndCard()
        return
    end
    local c = CH.DB()
    if not c then
        L:Desc("Settings are not available yet.")
        L:EndCard()
        return
    end
    local Refresh = CH.Refresh

    BindCheck(L, c, "enabled", "Show the crosshair",
        "Thin lines from the screen edges in to your target's nameplate, "
        .. "stopping at its edges and following it around. It draws over the "
        .. "world itself: turn it on and target something to see it.",
        Refresh)
    BindDropdown(L, c, "follow", "Cross sits on", CH_FOLLOWS, nil, Refresh)
    BindDropdown(L, c, "mode", "Show", CH_MODES, nil, Refresh)
    BindDropdown(L, c, "length", "Length", CH_LENGTHS, nil, Refresh)
    L:EndCard()

    -- ============================================================
    L:Card("Crosshair look")
    BindSlider(L, c, "thickness", "Line thickness", { min = 1, max = 8,
        refresh = Refresh, format = PX, desc = "1 is a hairline." })
    BindSlider(L, c, "gap", "Gap from the plate", { min = 0, max = 30,
        refresh = Refresh, format = PX,
        desc = "Air between the plate's edge and where each line stops." })
    BindCheck(L, c, "outline", "Soft shadow round the lines",
        "A faint dark edge along each line and the centre dot, so even a "
        .. "hairline stands out on a bright or busy background.", Refresh)
    BindSlider(L, c, "alpha", "Opacity", PctOpts(0.6, { min = 10, max = 100, step = 5, refresh = Refresh }))
    local colRow = BindColor(L, c, "color", "Colour", { refresh = Refresh })
    BindPresetRow(L, c, "color", CH_PRESETS, Refresh, colRow)
    L:EndCard()

    -- ============================================================
    L:Card("Reticle frame")
    L:Desc("A shape drawn around the plate itself, with the lines or instead "
        .. "of them. It follows the plate's size.")
    BindDropdown(L, c, "frame", "Shape", CH_FRAMES, nil, Refresh)
    BindSlider(L, c, "framePad", "Padding from the plate", { min = 0, max = 40,
        refresh = Refresh, format = PX })
    BindSlider(L, c, "frameThickness", "Frame thickness", { min = 1, max = 8,
        refresh = Refresh, format = PX })
    BindCheck(L, c, "frameOwnColor", "Frame has its own colour",
        "Off, the frame takes the lines' colour, range and warning colours included.",
        Refresh)
    BindColor(L, c, "frameColor", "Frame colour", { refresh = Refresh })
    BindCheck(L, c, "centerDot", "Centre dot",
        "A dot in the middle of the plate, in the frame's colour.", Refresh)
    BindSlider(L, c, "centerDotSize", "Dot size", { min = 2, max = 16,
        refresh = Refresh, format = PX })
    L:EndCard()

    -- ============================================================
    L:Card("Colour by range and position")
    BindCheck(L, c, "rangeColor", "Colour by melee range",
        "Lines turn the first colour while an enemy you can attack is in "
        .. "melee range and the second when it is out. Friendly targets, "
        .. "and anything the game can't give a range for, use the colour above.",
        Refresh)
    BindColor(L, c, "inColor", "In melee range", { refresh = Refresh })
    BindColor(L, c, "outColor", "Out of melee range", { refresh = Refresh })
    BindCheck(L, c, "posWarn", "Warn when I am in front of the target",
        "When it parries or blocks one of your attacks (which a mob can only "
        .. "do from the front), or swings at you in melee. The lines hold the "
        .. "colour below for 3 seconds and sit on top of the range colours. "
        .. "Leave it off when you tank.", Refresh)
    BindColor(L, c, "frontColor", "I am in front of it", { refresh = Refresh })
    L:EndCard()

    -- ============================================================
    L:Card("Leave these alone")
    L:Desc("Units the cross treats differently, by name. 'No cross' hides it "
        .. "while that unit is your target - a boss where there is nothing to "
        .. "line up. 'No warning' keeps the cross but never changes its colour "
        .. "for that unit being on you. Click the tag on a row to switch.")
    local names = {}
    for n in pairs(c.skip) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do
        local row = UI.Holder(L.current)
        row:SetSize(340, 18)
        local fs = UI.Font(row, F.LABEL, { text = n:gsub("^%l", string.upper) })
        fs:SetPoint("LEFT")
        local mode = c.skip[n]
        local tag = UI.Button(row, mode == "hide" and "no cross" or "no warning", {
            width = 86, height = 16, size = F.SMALL,
            tooltip = "Click to switch.",
            onClick = function()
                c.skip[n] = (c.skip[n] == "hide") and "warn" or "hide"
                Refresh()
                RefreshConfig()
            end })
        tag:SetPoint("LEFT", fs, "RIGHT", 10, 0)
        local del = UI.Button(row, "x", { width = 16, height = 14, size = F.SMALL,
            onClick = function()
                c.skip[n] = nil
                Refresh()
                RefreshConfig()
            end })
        del:SetPoint("LEFT", tag, "RIGHT", 6, 0)
        L:Row(row, 20)
    end
    if #names == 0 then L:Desc("Nothing yet.") end

    local add = UI.Holder(L.current)
    add:SetSize(360, M.BUTTON_H)
    local eb = UI.EditBox(add, { width = 150, hint = "unit name" })
    eb:SetPoint("LEFT")
    local function AddName(n)
        n = n and n:gsub("^%s+", ""):gsub("%s+$", "")
        if not n or n == "" then return end
        c.skip[n:lower()] = c.skip[n:lower()] or "hide"
        if eb.SetText then eb:SetText("") end
        Refresh()
        RefreshConfig()
    end
    local addBtn = UI.Button(add, "Add", { width = 50,
        onClick = function() AddName(eb.GetText and eb:GetText()) end })
    addBtn:SetPoint("LEFT", eb, "RIGHT", 6, 0)
    local tgtBtn = UI.Button(add, "Add my target", { width = 100,
        tooltip = "Adds whatever you have targeted right now.",
        onClick = function()
            local n = UnitExists("target") and ns.Nameplates.SafeName("target")
            if not n then Print("no target.") return end
            AddName(n)
        end })
    tgtBtn:SetPoint("LEFT", addBtn, "RIGHT", 6, 0)
    L:Row(add, M.BUTTON_H + 4)
    L:EndCard()
end

-- debuff group choices
local MODE = { { text = "One icon (first present)", value = "single" }, { text = "Row (every present one)", value = "row" } }
local ATTACH = { { text = "Bar centre", value = "center" }, { text = "Bar's left edge", value = "left" },
    { text = "Bar's right edge", value = "right" }, { text = "Bar top", value = "top" }, { text = "Bar bottom", value = "bottom" },
    { text = "Under the bar, from its left corner", value = "bottomleft" },
    { text = "Under the bar, from its right corner", value = "bottomright" },
    { text = "Over the bar, from its left corner", value = "topleft" },
    { text = "Over the bar, from its right corner", value = "topright" } }
local PACKAT = { { text = "Under the bar, straight after the debuff row", value = "after" },
    { text = "Under the bar, from its right corner (grows left)", value = "bottomright" },
    { text = "A spot measured from the bar's centre", value = "center" } }
local GROW = { { text = "Right", value = "right" }, { text = "Left", value = "left" }, { text = "Up", value = "up" }, { text = "Down", value = "down" } }
local TPOS = { { text = "Beside the count", value = "beside" }, { text = "Under the count", value = "under" } }

-- WHICH PLATES the Text and Position tabs (and the Plate styles tab's
-- editor) are on: "enemy", "friendly" or "style:<id>", one of the
-- player's plate styles (window state, not a setting)
local function SideStyle(side)
    local id = type(side) == "string" and side:match("^style:(.+)$")
    return id and ns.Nameplates.StyleById(id) or nil
end
local function TextSide()
    ZacUIDB.config = ZacUIDB.config or {}
    local v = ZacUIDB.config.npTextSide
    if v == "friendly" then return "friendly" end
    if SideStyle(v) then return v end
    return "enemy"
end
-- the settings those plates read
local function SideCfg(side)
    local st = SideStyle(side)
    if st then return st.cfg end
    local d = ns.Nameplates.DB()
    return side == "friendly" and d.friendly or d.enemy
end
-- enemy plates, or a style for enemies
local function SideIsEnemy(side)
    local st = SideStyle(side)
    if st then return st.side ~= "friendly" end
    return side ~= "friendly"
end
local function SideName(side)
    local st = SideStyle(side)
    if st then return "Style: " .. tostring(st.name) end
    return side == "friendly" and "Friendly plates" or "Enemy plates"
end
local function SideItems()
    local out = { { text = "Enemy plates", value = "enemy" }, { text = "Friendly plates", value = "friendly" } }
    for _, st in ipairs(ns.Nameplates.DB().styles or {}) do
        out[#out + 1] = { text = "Style: " .. tostring(st.name), value = "style:" .. tostring(st.id) }
    end
    return out
end
local function PickSide(v)
    ZacUIDB.config = ZacUIDB.config or {}
    ZacUIDB.config.npTextSide = v
    RefreshConfig()
end
-- the "Plates" dropdown the Text and Position tabs open with
local function SideField(L, gap)
    local dd = UI.Field(L.current, "Plates", function(h)
        return UI.Dropdown(h, { width = 220,
            items = SideItems,
            selected = function() return SideName(TextSide()) end,
            selectedValue = TextSide,
            onSelect = PickSide })
    end, { width = 220 })
    L:Add(dd, gap or 10)
    return dd
end

-- THE STYLE SHARE WINDOW: one plate style as text to copy, or text to
-- bring one in (NP.ShareStyle / NP.ImportStyle)
local styleShare
local function OpenStyleShare(st)
    local w = styleShare
    if not w then
        w = UI.Popup("ZacUI_NPStyleShare", 560, 330, "Share a plate style")
        styleShare = w
        local X, D = w.pad, w.headerHeight - 42
        UI.SettingsBuild(function()
        w.note = UI.Font(w, F.SMALL, { text = "", cat = "text", key = "gray", width = 560 - 2 * X })
        w.note:SetPoint("TOPLEFT", X, -42 - D)
        w.box = UI.TextBox(w, { width = 560 - 2 * X, height = 170 })
        UI.PopupField(w.box)
        w.box:SetPoint("TOPLEFT", X, -84 - D)
        w.status = UI.Font(w, F.SMALL, { text = "", cat = "text", key = "gray", width = 560 - 2 * X })
        w.status:SetPoint("TOPLEFT", X, -262 - D)
        w.bring = UI.PopupButton(w, "Import", { width = 110, kind = "primary",
            onClick = function()
                local got, why = ns.Nameplates.ImportStyle(w.box:GetText())
                if not got then
                    w.status:SetText(tostring(why))
                    return
                end
                w.status:SetText("Added the style '" .. tostring(got.name) .. "', switched off. Look at it, then tick it.")
                ZacUIDB.config = ZacUIDB.config or {}
                ZacUIDB.config.npTextSide = "style:" .. tostring(got.id)
                RefreshConfig()
            end })
        w.buttons = { w.bring }
        w:LayoutButtons()
        end)
        w:FitHeight(262 - 42 + 24)
    end
    w.status:SetText("")
    if st then
        w.note:SetText("Copy all of this text (Ctrl+A, Ctrl+C) and send it. Whoever gets it pastes it under "
            .. "Import on the Plate styles tab.")
        w.box:SetText(ns.Nameplates.ShareStyle(st) or "")
        w.bring:Hide()
    else
        w.note:SetText("Paste a ZacUI plate style here. It is added at the end of your list, switched off, so "
            .. "your plates stay as they are until you tick it.")
        w.box:SetText("")
        w.bring:Show()
    end
    UI.OpenWindow(w)
    if st and w.box.HighlightText then w.box:HighlightText() end
end

-- the part the Position tab's fine placement is on (window state)
local function PartPick()
    ZacUIDB.config = ZacUIDB.config or {}
    local v = ZacUIDB.config.npPart
    local NP = ns.Nameplates
    for _, k in ipairs(NP and NP.ANCHOR_PARTS or {}) do if k == v then return v end end
    return "castbar"
end

-- ============================================================
-- PAGE
-- ============================================================
RegisterPage("Nameplates", function(L)
    local NP = ns.Nameplates
    L:Header("Nameplates",
        "Health, cast bars, debuffs, threat colours, target marks and scripts. "
        .. "The preview shows sample plates with every change as you make it.")

    if not NP then
        L:Notice("missing", "The nameplate engine did not load.")
        return
    end
    local d = NP.DB()
    -- the sample plates wear the plate style being set up, on the tabs that
    -- set one up (Plate styles, Text, Position); elsewhere the plain sides
    do
        local tabs = ZacUIDB.config and ZacUIDB.config.tabs
        local tab = tabs and tabs.nameplates
        NP.PreviewStyle = (tab == "styles" or tab == "text" or tab == "pos") and SideStyle(TextSide()) or nil
    end

    if not (ZacUIDB.modules and ZacUIDB.modules.nameplates) then
        L:Notice("off", "The Nameplates module is off; these settings apply the moment it is on.", "Modules > HUD", "nameplates")
    end

    if NP.Sample then
        L:Preview({
            key = "nameplates.plates",
            title = "Nameplates",
            width = 420, height = 90,
            modes = MODES,
            modesLabel = "Show",
            build = BuildPreview,
            update = UpdatePreview,
            replay = ReplayPreview,
        })
    end

    -- a sample element picked in the preview: its controls (the texts on
    -- Text, the parts on Position with the part picked)
    if ns.CustomPick then
        ns.CustomPick.SetHandler("nameplates.plates", function(el)
            local k = type(el) == "string" and el:match("^np%.(.+)$")
            if not k then return end
            ZacUIDB.config = ZacUIDB.config or {}
            local cfgw = ZacUIDB.config
            cfgw.tabs = cfgw.tabs or {}
            local isPart = false
            for _, pk in ipairs(NP.ANCHOR_PARTS or {}) do if pk == k then isPart = true end end
            if k == "health" then
                -- the bar itself: its edge and its states are on Look
                cfgw.tabs.nameplates = "look"
            elseif isPart then
                cfgw.tabs.nameplates = "pos"
                cfgw.npPart = k
            else
                cfgw.tabs.nameplates = "text"
            end
            RefreshConfig()
        end)
    end

    local NPD = NP.Debuffs
    local dc = NPD and NPD.Cfg and NPD.Cfg()
    -- (2026-11-09) not on this game version: none of its cards show
    if ns.FeatureOn and not ns.FeatureOn("np_debuffs") then dc = nil end
    local DApply = NPD and NPD.Apply or NPRefresh

    -- ============================================================
    -- GENERAL
    -- ============================================================
    local function Tab_general(L)
        L:Card("Plates")
        BindCheck(L, d, "friendlyNpcPlates", "Friendly NPC plates",
            "Guards, vendors and other friendly NPCs get a plate too, drawn as the Friendly plates "
            .. "below say. The game draws the names floating over units itself, with no outline and "
            .. "no shadow, and no addon can add one: a name-only plate is how an NPC's name gets "
            .. "ZacUI's black edge. Only within plate distance; further away it is the game's name "
            .. "again. Uses the game's own setting, so it applies out of combat.")
        BindCheck(L, d, "stacking", "Stacking plates",
            "Plates push each other apart instead of overlapping.")
        BindSlider(L, d, "maxDistance", "Plate distance", { min = 20, max = 41,
            format = function(v) return v .. " yd" end,
            desc = "How far away plates still show. 41 yards is the cap." })
        L:EndCard()

        L:Card("Enemy plates")
        BindCheck(L, d.enemy, "nameShow", "Show the name")
        BindCheck(L, d.enemy, "castbar", "Show the cast bar")
        BindCheck(L, d.enemy, "levelShow", "Show the level on NPCs")
        BindCheck(L, d.enemy, "percent", "Show the health percent")
        BindCheck(L, d.enemy, "barClassColor", "Class colour player bars",
            "Enemy players' bars in their class colour.")
        BindCheck(L, d.enemy, "nameClassColor", "Class colour player names")
        L:EndCard()

        L:Card("Friendly plates")
        BindCheck(L, d.friendly, "nameOnly", "Name only - no bar",
            "Friendly players are just a class-coloured name. Untick to give "
            .. "them real health bars (sizes on the Look tab).")
        BindCheck(L, d.friendly, "nameShow", "Show the name")
        BindCheck(L, d.friendly, "castbar", "Show the cast bar")
        BindCheck(L, d.friendly, "levelShow", "Show the level on NPCs")
        BindCheck(L, d.friendly, "percent", "Show the health percent")
        BindCheck(L, d.friendly, "barClassColor", "Class colour player bars")
        BindCheck(L, d.friendly, "nameClassColor", "Class colour player names")
        BindCheck(L, d.friendly, "npcNameGame", "NPC names in the game's colours",
            "A friendly NPC's name in the colour the game gives it (green, a guard's blue) instead of "
            .. "the name colour: with Friendly NPC plates and Name only, it reads as the game's own "
            .. "name, outlined.")
        L:EndCard()

        L:Card("Your target")
        BindCheck(L, d.target, "highlight", "Highlight your target",
            "A glow above and below your target's bar (colour on the Look tab).")
        BindCheck(L, d.target, "hover", "Mouseover glow",
            "A light sheen on the plate under your cursor.")
        BindCheck(L, d.extras, "targetArrows", "Mark your target's plate",
            "An outline, corners or arrows round your target's bar (look on the Look tab).")
        L:EndCard()

        L:Card("Fading the rest")
        BindCheck(L, d.target, "nonTargetFade", "Fade everything else",
            "Every plate that is not your target drops to the opacity on the "
            .. "Look tab, so the one you are on is the only plate at full strength.")
        BindCheck(L, d.target, "bossNoFade", "Bosses never fade",
            "A skull-level or world boss keeps its plate at full strength while "
            .. "you are on something else, and takes the important bar colour "
            .. "with threat on the border.")
        local nfTitle = UI.Font(L.current, F.LABEL, { text = "Mobs that never fade (comma between each)" })
        L:Row(nfTitle, 16)
        local nfBox = UI.EditBox(L.current, { width = 300, text = d.target.noFadeNames or "",
            hint = "Deathknight Captain",
            onChange = function(v) d.target.noFadeNames = v; NPRefresh() end,
            onEnter = function(v) d.target.noFadeNames = v; NPRefresh() end })
        L:Row(nfBox, (M.EDIT_H or 20) + 8)
        L:Desc("These never fade and take the important bar colour (threat on the "
            .. "border); no size change and no count. For bigger and counted, use "
            .. "Priority mobs below.")
        BindCheck(L, d.target, "combatOnly", "Fade and size change only in combat",
            "Out of combat every plate stays full size and full opacity; the glow "
            .. "still marks your target.")
        -- the fade on the standard's visibility shape (d.visibility):
        -- nothing saved = the switches above
        local vg, vs = NPAccess(d, "visibility", nil)
        L:Add(UI.VisibilityPicker(L.current, { width = UI.CardInnerWidth(L), get = vg, set = vs,
            label = "Faded plates' opacity", fields = { alpha = true, combatAlpha = true },
            defaults = function() return NP.FadeDefaults() end }), 6)
        L:Desc("Every plate but your target while you have one. Until you set these "
            .. "they follow the switches above.")
        L:EndCard()

        L:Card("Priority mobs")
        L:Desc("Plates for these mobs never fade, grow, sit above every other "
            .. "plate and take their own colour - for adds that have to die "
            .. "first, like the Lightning Totems in Naxxramas. The click box "
            .. "stays the same size, so a /tar macro is the surest grab.")
        BindCheck(L, d.priority, "enabled", "Highlight priority mobs")
        local title = UI.Font(L.current, F.LABEL, { text = "Mob names (comma between each)" })
        L:Row(title, 16)
        local eb = UI.EditBox(L.current, { width = 300, text = d.priority.names or "",
            hint = "Lightning Totem",
            onChange = function(v) d.priority.names = v; NPRefresh() end,
            onEnter = function(v) d.priority.names = v; NPRefresh() end })
        L:Row(eb, (M.EDIT_H or 20) + 8)
        BindCheck(L, d.priority, "recolor", "Important plates take their own bar colour",
            "These mobs, the never-fade list and bosses: the bar takes the "
            .. "priority colour, and the threat colour moves to a border round it.")
        BindCheck(L, d.priority, "countWarn", "Count them mid-screen when two or more are up",
            "A line like \"Embalming Slime x2\" while that many priority plates "
            .. "are up - one left stays quiet.")
        BindSlider(L, d.priority, "countFrom", "From how many", { min = 2, max = 6 })
        L:EndCard()

        L:Card("Threat")
        BindCheck(L, d.threat, "enabled", "Colour bars by threat",
            "In combat the bar shows whose the mob is. Auto reads your stance - "
            .. "Defensive Stance or Bear Form means the tank colours.")
        BindDropdown(L, d.threat, "role", "Colours for", {
            { text = "Auto (by stance)", value = "AUTO" },
            { text = "Always tank", value = "TANK" },
            { text = "Always damage / healer", value = "DPS" },
        })
        BindCheck(L, d.threat, "glow", "Aggro alarm glow",
            "|cffff9900Off by default.|r A steady sheen on plates whose threat "
            .. "is an alarm. In a group with many players that is most things you "
            .. "hit, which is why it defaults off.")
        local tbd = d.threatBar
        BindCheck(L, tbd, "enabled", "Threat bar under the health bar",
            "A short strip under the bar's right corner that fills with your "
            .. "threat on that mob - 100% is the moment it turns on you. While "
            .. "you tank your target, it shows whoever is closest to taking it, "
            .. "with their name. Hidden out of combat.")
        BindCheck(L, tbd, "targetOnly", "Only on your target",
            "Off shows it on every enemy you are fighting.")
        BindCheck(L, tbd, "text", "Show the percent on the threat bar")
        L:EndCard()

        L:Card("Extras")
        BindCheck(L, d.extras, "raidMark", "Show raid markers",
            "Skull, cross and friends on the plate (spot on the Position tab).")
        BindCheck(L, d.extras, "targetName", "Mob's target under the bar",
            "Who each enemy is hitting, class coloured, in combat.")
        BindCheck(L, d.extras, "castTargetName", "Cast target on the cast bar",
            "'Fireball [Zacw]' instead of just 'Fireball'.")
        BindCheck(L, d.extras, "questIcon", "Quest mark",
            "A gold ! next to mobs your quest log still needs.")
        BindCheck(L, d.castbar, "icon", "Spell icon beside the cast bar")
        BindCheck(L, d, "smooth", "Smooth health",
            "The health fill glides to a new value instead of jumping (speed on "
            .. "the Animation tab).")
        -- (2026-12-07) a line at a health percent on enemy bars
        BindSlider(L, d.extras, "execLine", "A line on enemy health bars at", { min = 0, max = 50, step = 1,
            get = function(v) return tonumber(v) or 0 end,
            format = function(v) return (v == 0) and "Off" or (v .. "%") end,
            desc = "Where Execute starts (20%), or a boss's next phase. Off by default." })
        BindColor(L, d.extras, "execColor", "The line's colour", { alpha = true, default = { 1, 1, 1, 0.9 } })
        -- (2026-12-07) combo points on the target's plate
        BindCheck(L, d.extras, "comboPoints", "Combo points on your target's plate",
            "Rogues and druids in cat form: five marks along the foot of its health bar. Off by default.",
            function() NPRefresh() if ns.Nameplates and ns.Nameplates.UpdateCombo then ns.Nameplates.UpdateCombo() end end)
        L:EndCard()

        -- (2026-12-21) the tank check: is the player a mob is on a tank
        local tc = d.tankCheck
        L:Card("Who has the mob: tank or not")
        BindCheck(L, tc, "enabled", "Say whether a tank has each mob",
            "On the name under the bar of who the mob is on: a shield when that is a tank, a sword "
            .. "and a warning colour when it is anyone else in your group. Nothing is said of a mob "
            .. "that is on you, or of a warrior, druid or paladin until at least one tank in the "
            .. "group is known.")
        -- the game's own icons, each shown in its row of the list
        local TK = ns.Nameplates and ns.Nameplates.Tanks
        local function IconItems(list)
            local items = {}
            for i, it in ipairs(list or {}) do
                items[i] = { text = TK.Icon(it[1], list, 14) .. "  " .. it[2], value = it[1] }
            end
            return items
        end
        BindCheck(L, tc, "mark", "A shield by a tank's name")
        BindDropdown(L, tc, "tankIcon", "A tank's icon", IconItems(TK and TK.TANK_ICONS))
        BindCheck(L, tc, "warn", "A sword and a coloured name when it is not a tank")
        BindDropdown(L, tc, "notIcon", "Anyone else's icon", IconItems(TK and TK.NOT_ICONS))
        BindSlider(L, tc, "iconSize", "Icon size", { min = 8, max = 24, format = PX,
            get = function(v) return v or 12 end })
        BindColor(L, tc, "notColor", "The warning colour", { default = { 0.996, 0.298, 0.310 } })
        BindCheck(L, tc, "words", "On your target, also the words NOT A TANK")
        BindCheck(L, tc, "pulse", "... and it pulses")
        L:Gap(4)
        L:Row(UI.Font(L.current, F.LABEL, { text = "Who counts as a tank" }), 16)
        BindCheck(L, tc, "flags", "Anyone the raid has marked Main Tank",
            "The raid leader's Main Tank mark; where the game has roles, the tank role too.")
        BindCheck(L, tc, "told", "Anyone whose own ZacUI or Readycheck says they are one",
            "Each copy tells the group whether its player is a tank, from their talents. It is taken both "
            .. "ways: a warrior whose addon says he is not a tank is flagged even if he puts a shield on.")
        BindCheck(L, tc, "seen", "Anyone seen tanking in the last five minutes",
            "A warrior using Revenge, Shield Block or Shield Slam, a druid in bear form, a paladin "
            .. "under Righteous Fury - unless they have been doing three times as much Whirlwind.")
        BindCheck(L, tc, "learned", "Anyone it has learned is one on earlier nights",
            "It remembers each player: what their addon said, nights they were marked Main Tank, and "
            .. "nights the combat log made plain. A tank you have raided with is known from the first "
            .. "second of a pull, and a damage warrior you have raided with is flagged at once.")
        L:Row(UI.Font(L.current, F.LABEL, { text = "These players (comma between each)" }), 16)
        local tkBox = UI.EditBox(L.current, { width = 300, text = tc.names or "",
            hint = "Tankone, Tanktwo",
            onChange = function(v) tc.names = v; NPRefresh() end,
            onEnter = function(v) tc.names = v; NPRefresh() end })
        L:Row(tkBox, (M.EDIT_H or 20) + 8)
        L:Desc("With a player targeted, /zui tank puts them on this list or takes them off it.")
        L:Row(UI.Font(L.current, F.LABEL, { text = "Never these players" }), 16)
        local nvBox = UI.EditBox(L.current, { width = 300, text = tc.never or "",
            hint = "Dpsone, Dpstwo",
            onChange = function(v) tc.never = v; NPRefresh() end,
            onEnter = function(v) tc.never = v; NPRefresh() end })
        L:Row(nvBox, (M.EDIT_H or 20) + 8)
        L:Desc("Not tanks, whatever else says so. /zui tank learned lists what is known of everyone in "
            .. "your group, and why.")
        local forget = UI.Button(L.current, "Forget what it has learned", { width = 200,
            tooltip = "Everything remembered from earlier nights goes. Your two lists are kept.",
            onClick = function()
                local T = ns.Nameplates and ns.Nameplates.Tanks
                if T and T.Forget then T.Forget() end
                NPRefresh()
            end })
        L:Row(forget, M.BUTTON_H + 6)
        L:EndCard()

        -- (2026-12-07) your focus's plate: only where the game has a focus
        local NPm = ns.Nameplates
        if NPm and NPm.HasFocus and NPm.HasFocus() then
            L:Card("Your focus")
            local function Focus() NPRefresh() if NPm.UpdateFocus then NPm.UpdateFocus() end end
            BindCheck(L, d.extras, "focusMark", "Mark your focus's plate",
                "A coloured edge round its health bar, so the mob you set as focus stands out in a pack. Off by default.",
                Focus)
            BindColor(L, d.extras, "focusColor", "Edge colour", { alpha = true, default = NPm.FOCUS_COLOR, refresh = Focus })
            BindSlider(L, d.extras, "focusSize", "Edge thickness", { min = 1, max = 6, step = 1, format = PX,
                get = function(v) return tonumber(v) or 2 end, refresh = Focus })
            L:EndCard()
        end

        -- (2026-12-07) the buffs an enemy has, right of its bar
        L:Card("Buffs on enemy plates")
        -- (read through, written only when one is changed: looking writes nothing)
        local ebd = setmetatable({}, {
            __index = function(_, k) local e = d.enemyBuffs return type(e) == "table" and e[k] or nil end,
            __newindex = function(_, k, v)
                if type(d.enemyBuffs) ~= "table" then d.enemyBuffs = {} end
                d.enemyBuffs[k] = v
            end })
        BindCheck(L, ebd, "enabled", "Show the buffs enemies have",
            "Up to four, right of the health bar. Off by default.")
        BindDropdown(L, ebd, "which", "Which", {
            { text = "Ones you can dispel or purge (Magic)", value = "magic" },
            { text = "All of them", value = "all" } })
        BindSlider(L, ebd, "size", "Icon size", { min = 10, max = 40, step = 1, format = PX,
            get = function(v)
                local N = ns.Nameplates
                return tonumber(v) or (N and N.EnemyBuffSize and N.EnemyBuffSize(d)) or 16
            end })
        L:EndCard()

        if dc then
            L:Card("Debuffs on enemy plates")
            L:Desc("Sunder stacks, Faerie Fire, curses, taunts and the rest, "
                .. "with their timers: the Sunder count big at the bar's right "
                .. "end, everything else as a row of small icons under the bar. "
                .. "Each group's look, text and spot are on their own tabs.")
            BindCheck(L, dc, "enabled", "Show debuffs on enemy plates", nil,
                function() NPD.SetEnabled(dc.enabled) end)
            local function RMRe()
                local RM = ns.RaidMods
                if RM and RM.Layout and RM.Layout.Replace then RM.Layout.Replace() end
                if NPD.RefreshAll then NPD.RefreshAll() end
                if NP.Preview and NP.Preview.Refresh then NP.Preview.Refresh() end
            end
            BindCheck(L, dc, "packStrip", "One strip for the raid mods' plate icons",
                "What the raid mods put on a mob's plate (Disarm, Enrage...) "
                .. "gathered into one row, scaled to match the debuff icons.", RMRe)
            L:EndCard()
            for _, g in ipairs(dc.groups) do
                L:Card(g.name or g.id)
                BindCheck(L, g, "enabled", "Show this group", nil, DApply)
                if g.enabled then
                    L:Desc("Which debuffs show in it (ticked ones):")
                    g.memberOn = g.memberOn or {}
                    for _, key in ipairs(g.members or {}) do
                        local entry = NPD.CATALOG[key]
                        local label = entry and entry.name or key
                        -- (a debuff this game version does not have is not
                        -- listed; its saved tick is kept)
                        if not (entry and entry.missing) then
                        local w = UI.Checkbox(L.current, label, NPD.MemberEnabled(g, key), function(v)
                            if v then g.memberOn[key] = nil else g.memberOn[key] = false end
                            DApply()
                        end)
                        L:Row(w, 17)
                        end
                    end
                end
                L:EndCard()
            end
        end

        L:Card("Simple aura row (older)")
        L:Desc("The plates' first aura row, kept for anyone who used it. Leave it "
            .. "off while debuffs on enemy plates are on, or a mob shows its "
            .. "debuffs twice.")
        BindCheck(L, d.auras, "enabled", "Show the simple aura row")
        L:Desc("What it shows is the filter below: the same filter panel every list of buffs and debuffs uses.")
        L:EndCard()
        -- (2026-11-10) the filter: Show, Always show, Never show, Advanced, Sharing
        if ns.AuraFilter and ns.AuraFilter.Panel then
            ns.AuraFilter.Panel(L, "np_strip", { title = "Simple aura row: what shows" })
        end
    end

    -- ============================================================
    -- LOOK
    -- ============================================================
    local function Tab_look(L)
        L:Card("Textures")
        local function Tex(key, label, color)
            local w = UI.TexturePicker(L.current, { label = label, width = 260,
                get = function() local v = d[key] if v == false then return nil end return v end,
                set = function(name) d[key] = name or false NPRefresh() end,
                color = color })
            L:Add(w, 8)
            return w
        end
        Tex("healthTexture", "Health bar", function() return 0.2, 0.8, 0.2 end)
        Tex("castTexture", "Cast bar", function() local c = d.castbar.normal return c[1], c[2], c[3] end)
        local tt = UI.TexturePicker(L.current, { label = "Threat bar", width = 260,
            defaultLabel = "Same as the health bar",
            defaultPath = function() return NP.BarTexture("healthTexture") end,
            get = function() local v = d.threatTexture if v == false then return nil end return v end,
            set = function(name) d.threatTexture = name NPRefresh() end,
            color = function() local c = d.threatBar.safe return c[1], c[2], c[3] end })
        L:Add(tt, 8)
        L:Desc("ZacUI's texture is the one on Appearance > Fonts & Textures, which "
            .. "can set every part at once.")
        L:EndCard()

        L:Card("Bar background and border")
        local function ChromeColor(key, label, alpha, theme)
            local row = UI.Holder(L.current)
            row:SetSize(360, 18)
            local pick = UI.ColorPicker(row, { label = label, alpha = alpha,
                get = function()
                    local c = d[key]
                    if type(c) == "table" then return c end
                    return theme()
                end,
                set = ColorSet(d, key, alpha) })
            pick:SetPoint("LEFT")
            local reset = UI.Button(row, "Theme", { width = 56, height = 16, size = F.SMALL,
                tooltip = "Back to the theme's colour (Appearance > Colours).",
                onClick = function()
                    d[key] = nil
                    NPRefresh()
                    pick.Refresh()
                    if ns.SettingsChanged then ns.SettingsChanged("reset") end
                end })
            reset:SetPoint("LEFT", row, "LEFT", 200, 0)
            L:Row(row, 22)
        end
        ChromeColor("barBg", "Bar background", true, function()
            local w = ns.Col and ns.Col("windowBg") or { r = 0, g = 0, b = 0 }
            return { w.r, w.g, w.b, 0.85 }
        end)
        ChromeColor("borderColor", "Bar border", true, function()
            local b = ns.Col and ns.Col("border") or { r = 0, g = 0, b = 0, a = 1 }
            return { b.r, b.g, b.b, b.a or 1 }
        end)
        L:Desc("Behind and round the health, cast and threat bars. Until you pick "
            .. "one they follow the theme.")
        -- the edge on the standard's chrome shape (d.chrome): thickness,
        -- shadow and glow; nothing saved = today's 1 px edge, no extras
        local chg, chs = NPAccess(d, "chrome", nil)
        local chp = UI.ChromePicker(L.current, { width = UI.CardInnerWidth(L), get = chg, set = chs,
            fields = { borderSize = true, shadowSize = true, shadowColor = true, glowSize = true, glowColor = true },
            defaults = function() return NP.ChromeDefaults() end })
        L:Add(chp, 6)
        if ns.CustomPick then ns.CustomPick.RegisterGroup("np.health", chp) end
        L:EndCard()

        -- per-state looks (d.states): the important plate and the cast
        -- bar's states, over their usual colours
        L:Card("States")
        local stg, sts = NPAccess(d, "states", nil)
        L:Add(UI.StateEditor(L.current, { width = UI.CardInnerWidth(L), get = stg, set = sts,
            states = NP.STATE_LIST, remember = STATE_PICK,
            fields = { color = true, textColor = true, border = true },
            defaults = function() return NP.StateDefaults() end }), 6)
        L:Desc("Colour is the bar; text colour the spell name (the name on an important "
            .. "plate). Unset fields keep the colours above.")
        L:EndCard()

        L:Card("Enemy size")
        -- Enemy plates are the same size in and out of combat, so the
        -- sliders move both (combat sizes are what the engine reads in a
        -- fight, and a slider that only worked out of combat looked broken).
        local function EnemySize()
            d.enemy.combatWidth, d.enemy.combatHeight = d.enemy.width, d.enemy.height
            NPRefresh()
        end
        BindSlider(L, d.enemy, "width", "Bar width", { min = 60, max = 220, refresh = EnemySize, format = PX })
        BindSlider(L, d.enemy, "height", "Bar height", { min = 4, max = 32, refresh = EnemySize, format = PX,
            desc = "16 fits the name inside. The click box is separate (Position tab)." })
        BindSlider(L, d.enemy, "castWidth", "Cast bar width", { min = 60, max = 220, format = PX })
        BindSlider(L, d.enemy, "castHeight", "Cast bar height", { min = 4, max = 32, format = PX })
        L:EndCard()

        L:Card("Friendly size")
        BindSlider(L, d.friendly, "width", "Bar width", { min = 60, max = 220, format = PX })
        BindSlider(L, d.friendly, "height", "Bar height", { min = 4, max = 32, format = PX })
        BindSlider(L, d.friendly, "combatWidth", "Bar width in combat", {
            min = 60, max = 220, format = PX,
            desc = "Friendly plates can grow in combat: 124 x 12 resting, 142 x 16 fighting to begin with." })
        BindSlider(L, d.friendly, "combatHeight", "Bar height in combat", { min = 4, max = 32, format = PX })
        BindSlider(L, d.friendly, "castWidth", "Cast bar width", { min = 40, max = 220, format = PX })
        BindSlider(L, d.friendly, "castHeight", "Cast bar height", { min = 4, max = 32, format = PX })
        L:Desc("Only seen with Name only off (General tab).")
        L:EndCard()

        L:Card("Raid marker size")
        local function Auto(v) return v == 0 and "auto" or (v .. " px") end
        BindSlider(L, d.enemy, "markerSize", "On enemy plates", { min = 0, max = 32, format = Auto,
            desc = "Auto is a shade taller than the bar." })
        BindSlider(L, d.friendly, "markerSize", "On friendly plates", { min = 0, max = 32, format = Auto })
        L:EndCard()

        L:Card("Bar colours")
        L:Desc("Out of combat the plates use reaction colours:")
        BindColor(L, d.reaction, "hostile",  "Hostile")
        BindColor(L, d.reaction, "neutral",  "Neutral")
        BindColor(L, d.reaction, "friendly", "Friendly")
        BindColor(L, d, "tapped", "Tapped (someone else's kill)")
        L:Gap(6)
        L:Desc("In combat, with Colour bars by threat on (General tab):")
        BindColor(L, d.threat, "tankAggro",   "Tank: you have it")
        BindColor(L, d.threat, "tankNoAggro", "Tank: you lost it")
        BindColor(L, d.threat, "tankOther",   "Tank: another tank has it")
        BindColor(L, d.threat, "dpsAggro",    "Damage: a mob is on you (you pulled it)")
        BindColor(L, d.threat, "dpsNoAggro",  "Damage: safe")
        BindColor(L, d.threat, "pulling",     "Warning: about to change hands")
        BindColor(L, d.threat, "solo",        "Solo: mobs on you")
        BindColor(L, d.threat, "glowColor",   "Aggro alarm glow")
        L:EndCard()

        L:Card("Threat bar")
        local tbd = d.threatBar
        BindSlider(L, tbd, "width", "Width", { min = 10, max = 220, format = PX,
            desc = "Capped at the health bar's width; half of it to begin with." })
        BindSlider(L, tbd, "height", "Height", { min = 1, max = 12, format = PX })
        BindSlider(L, tbd, "warnAt", "Warning colour from", { min = 30, max = 99, step = 5, format = PCT })
        BindColor(L, tbd, "safe",    "Safe")
        BindColor(L, tbd, "warn",    "Warning")
        BindColor(L, tbd, "danger",  "At 100% - pulling")
        BindColor(L, tbd, "tanking", "You hold it (no one close)")
        L:EndCard()

        L:Card("Cast bar colours")
        L:Desc("Shared by enemy and friendly plates.")
        BindColor(L, d.castbar, "normal", "Cast")
        BindColor(L, d.castbar, "channel", "Channel")
        BindColor(L, d.castbar, "uninterruptible", "Can't be interrupted")
        -- LESS COMMON (finish pass, L:Fold): the interrupted flash and the spark
        L:Fold("np.castbar", "interrupted flash, spark", function(L)
            BindColor(L, d.castbar, "interrupted", "Interrupted flash")
            BindCheck(L, d.castbar, "spark", "Spark on the moving edge",
                "A bright line where the cast bar is filling.")
        end, { changed = function() return d.castbar.spark == false end })
        L:EndCard()

        L:Card("Target highlight")
        local c1 = BindColor(L, d.target, "color", "Glow colour")
        local s1 = BindSlider(L, d.target, "alpha", "Glow opacity", PctOpts(0.8, { min = 10, max = 100, step = 5 }))
        local s2 = BindSlider(L, d.target, "neonHeight", "Glow height", { min = 4, max = 30, format = PX })
        for _, w in ipairs({ c1, s1, s2 }) do UI.SetEnabled(w, d.target.highlight, 'Needs "Highlight your target" turned on.') end
        local c2 = BindColor(L, d.target, "hoverColor", "Mouseover glow colour")
        local s3 = BindSlider(L, d.target, "hoverAlpha", "Mouseover glow strength", PctOpts(0.2, { min = 5, max = 60, step = 5 }))
        UI.SetEnabled(c2, d.target.hover, 'Needs "Mouseover glow" turned on.')
        UI.SetEnabled(s3, d.target.hover, 'Needs "Mouseover glow" turned on.')
        BindSlider(L, d.target, "scale", "Target plate size", PctOpts(1, { min = 100, max = 150, step = 5,
            desc = "Your target's plate grows to this size; 100% turns the size change off." }))
        BindSlider(L, d.target, "nonTargetAlpha", "Faded plate opacity", PctOpts(1, { min = 10, max = 100, step = 5,
            desc = "Every other plate, while you have a target and Fade everything else is on." }))
        L:EndCard()

        L:Card("Target mark")
        BindDropdown(L, d.extras, "arrowStyle", "Look", ARROW_STYLES)
        BindDropdown(L, d.extras, "arrowColor", "Colour", ARROW_COLORS, nil, function()
            NPRefresh()
            RefreshConfig()
        end)
        if d.extras.arrowColor == "custom" then
            BindColor(L, d.extras, "arrowCustomColor", "Mark colour")
        end
        BindSlider(L, d.extras, "arrowScale", "Size", { min = 0.5, max = 2.5, step = 0.1,
            format = function(v) return math.floor(v * 100 + 0.5) .. "%" end })
        if not d.extras.targetArrows then L:Desc("Mark your target's plate is off (General tab).") end
        L:EndCard()

        L:Card("Important plates")
        BindColor(L, d.priority, "color", "Bar colour",
            { desc = "Priority mobs, the never-fade list and bosses, with Important plates take their own bar colour on." })
        BindSlider(L, d.priority, "edgeSize", "Threat border thickness", { min = 1, max = 6, format = PX })
        BindSlider(L, d.priority, "scale", "Priority mob size", PctOpts(1.8, { min = 100, max = 300, step = 10 }))
        L:EndCard()

        if dc then
            for _, g in ipairs(dc.groups) do
                if g.enabled then
                    L:Card((g.name or g.id) .. " - look")
                    BindDropdown(L, g, "mode", "Layout", MODE, nil, DApply)
                    BindCheck(L, g, "showIcon", "Show the icon", nil, DApply)
                    BindCheck(L, g, "showCount", "Show the stack count", nil, DApply)
                    BindCheck(L, g, "showTimer", "Show the time left", nil, DApply)
                    -- the icon's own size (2026-11-19, Zac: "i need to be
                    -- able to resize the debuffs and stuff on the
                    -- nameplates"). Not set, it is the count's size + 2 as
                    -- before; the slider starts there.
                    BindSlider(L, g, "iconSize", "Icon size", { min = 6, max = 48, format = PX, refresh = DApply,
                        get = function(v) return math.floor((tonumber(v) or ((g.fontSize or 11) + 2)) + 0.5) end,
                        desc = "The count and the timer keep their own sizes (Text tab)." })
                    if (g.mode or "single") == "row" then
                        BindSlider(L, g, "iconGap", "Space between icons", { min = 0, max = 12, format = PX, refresh = DApply,
                            get = function(v) return tonumber(v) or 2 end })
                    end
                    L:EndCard()
                end
            end
            if dc.packStrip then
                -- (the same setting as on the Position tab)
                L:Card("Raid mod icons - size")
                BindSlider(L, dc, "packScale", "Icon scale", { min = 0.3, max = 1.5, step = 0.05,
                    refresh = function()
                        local RM = ns.RaidMods
                        if RM and RM.Layout and RM.Layout.Replace then RM.Layout.Replace() end
                        if NPD.RefreshAll then NPD.RefreshAll() end
                        if NP.Preview and NP.Preview.Refresh then NP.Preview.Refresh() end
                    end,
                    format = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
                    desc = "What the raid mods put on a mob's plate (Disarm, Enrage...)." })
                L:EndCard()
            end
        end

        L:Card("Simple aura row (older)")
        BindSlider(L, d.auras, "width", "Icon width", { min = 10, max = 40, format = PX })
        BindSlider(L, d.auras, "height", "Icon height", { min = 8, max = 40, format = PX })
        BindSlider(L, d.auras, "spacing", "Space between icons", { min = 0, max = 10, format = PX })
        L:EndCard()

        -- (the "NPC colours" and "Cast alerts" lists that stood here are on the
        -- NPCs & casts tab now, with more per entry: Config_PagesNPLists.lua)
    end

    -- ============================================================
    -- TEXT
    -- ============================================================
    local function Tab_text(L)
        L:Card("Plate font")
        -- one font: every plate text wears ZacUI's font (a face an old
        -- save picked here is kept in fontName, and ignored)
        local face = UI.Field(L.current, "Font for every plate text", function(h)
            return UI.OneFontNote(h, 260)
        end, { width = 260 })
        L:Add(face, 8)
        L:Desc("Every plate text is in ZacUI's font (Appearance > Fonts & Textures). "
            .. "Each text below keeps its own size, outline and shadow.")
        L:EndCard()

        local side = TextSide()
        local cfg = SideCfg(side)
        local en = SideIsEnemy(side)
        L:Card("Which plates")
        SideField(L)
        -- APPLY TO THE OTHER PLATES (finish pass, UI.ApplyToAll): these
        -- plates' sizes, texts or raid marker onto other plates' (the
        -- other side, and the plate styles)
        if UI.ApplyToAll then
            -- onto which plates (window state): the other side to begin with
            local function Onto()
                local v = ZacUIDB.config.npCopyTo
                if v ~= side and (v == "enemy" or v == "friendly" or SideStyle(v)) then return v end
                return SideIsEnemy(side) and "friendly" or "enemy"
            end
            local onto = UI.Field(L.current, "Copy onto", function(h)
                return UI.Dropdown(h, { width = 220,
                    items = function()
                        local out = {}
                        for _, it in ipairs(SideItems()) do
                            if it.value ~= side then out[#out + 1] = it end
                        end
                        return out
                    end,
                    selected = function() return SideName(Onto()) end,
                    selectedValue = Onto,
                    onSelect = function(v) ZacUIDB.config.npCopyTo = v RefreshConfig() end })
            end, { width = 220 })
            L:Add(onto, 6)
            local copy = UI.ApplyToAll(L.current, {
                text = "Copy...", width = 110, title = "Copy to other plates",
                tooltip = "Copies these plates' sizes, texts or raid marker onto the plates picked above, after you confirm.",
                what = function() return SideName(side) end,
                source = function() return SideCfg(side) end,
                targets = function() return { { label = SideName(Onto()), tbl = SideCfg(Onto()) } } end,
                onto = function() return SideName(Onto()) end,
                sections = NP_SECTIONS, allLabel = "All three", allWord = "sizes, texts and raid marker",
                onDone = function()
                    NPRefresh()
                    RefreshConfig()
                end })
            L:Row(copy, M.BUTTON_H + 6)
        end
        L:Desc("Every text below: its font, colour and spot on these plates.")
        L:EndCard()

        -- one group per text: font, colour, format and its spot on the plate
        local function Text(title, o, desc)
            L:Card(title)
            local el = o.key
            o.key = "np." .. el
            o.anchorGet, o.anchorSet = NPAccess(cfg, "anchors", el)
            o.anchorDefaults = o.anchorDefaults or NPAnchorDef(side, el)
            o.targets = o.targets or NPTargets(el)
            o.defaultTargetLabel = "Where it sits now"
            o.fontDefaultLabel = "Plate font"
            o.anchorMin, o.anchorMax = o.anchorMin or -150, o.anchorMax or 150
            UI.TextElement(L, o)
            if desc then L:Desc(desc) end
            L:EndCard()
        end

        local fg, fs, fd = FontAccess(cfg, "nameSize", "nameFont", en and 11 or 10)
        Text("Name", { key = "name", fontGet = fg, fontSet = fs, fontDefaults = fd, minSize = 6, maxSize = 20,
            sample = "Deathknight Captain",
            colors = { ColorEntry(cfg, "nameColor", "Name colour") } },
            "The colour is for names that are not class coloured.")

        fg, fs, fd = FontAccess(cfg, "levelSize", "levelFont", en and 10 or 9)
        Text("Level", { key = "level", fontGet = fg, fontSet = fs, fontDefaults = fd, minSize = 6, maxSize = 20,
            sample = "60  61  ??" })

        fg, fs, fd = FontAccess(cfg, "percentSize", "percentFont", en and 9 or 8)
        local pfg, pfs = NPAccess(cfg, "formats", "percent")
        Text("Health percent", { key = "percent", fontGet = fg, fontSet = fs, fontDefaults = fd, minSize = 6, maxSize = 16,
            sample = "62%  100%",
            colors = { ColorEntry(cfg, "percentColor", "Percent colour") },
            formatGet = pfg, formatSet = pfs, formatDefaults = NP.PCT_FORMAT_DEFAULTS,
            formatKinds = { number = true, percent = true }, formatTokens = NP.PCT_FORMAT_TOKENS,
            formatSample = function(spec)
                return ns.FormatText(spec, NP.PCT_FORMAT_DEFAULTS,
                    { pct = 62.4, cur = 3120, max = 5000, deficit = 1880 }, NP.PCT_FORMAT_KINDS)
            end })

        fg, fs, fd = FontAccess(cfg, "castTextSize", "castFont", en and 9 or 8)
        Text("Spell name on the cast bar", { key = "castText", fontGet = fg, fontSet = fs, fontDefaults = fd,
            minSize = 6, maxSize = 16, sample = "Shadow Bolt [Zaccw]",
            colors = { ColorEntry(d.castbar, "textColor", "Spell name colour (all plates)") } })

        local tbd = d.threatBar
        fg, fs, fd = FontAccess(tbd, "textSize", "font", 8)
        Text("Threat bar percent", { key = "threatText", fontGet = fg, fontSet = fs, fontDefaults = fd,
            minSize = 6, maxSize = 14, sample = "Zacr 82%",
            colors = { ColorEntry(tbd, "textColor", "Threat percent colour") } },
            "Its font and colour are for every plate; its spot is for these plates.")

        fg, fs, fd = FontAccess(d.extras, nil, "targetNameFont", 8)
        Text("Mob's target under the bar", { key = "targetName", fontGet = fg, fontSet = fs, fontDefaults = fd,
            minSize = 6, maxSize = 20, sample = "Zaccw" },
            "Its font is for every plate. Left where it is, it steps down out of the way of the icons under the bar.")

        Text("Quest mark", { key = "quest" }, "It wears the name's font.")

        L:Card("Priority mob count")
        BindFont(L, "Priority mob count", d.priority, nil, "countFont", 22,
            { min = 10, max = 40, sample = "Lightning Totem x2" })
        L:Desc("Its spot on the screen is on the Position tab (Move it).")
        L:EndCard()

        L:Card("Simple aura row stack count")
        fg, fs, fd = FontAccess(d.auras, nil, "countFont", 8)
        local cag, cas = NPAccess(d.auras, "anchors", "count")
        UI.TextElement(L, { key = "np.auraCount", fontGet = fg, fontSet = fs, fontDefaults = fd,
            fontDefaultLabel = "Plate font", minSize = 6, maxSize = 20, sample = "5",
            anchorGet = cag, anchorSet = cas, anchorDefaults = NP.AURA_COUNT_DEF, anchorMin = -20, anchorMax = 20 })
        L:Desc("For every plate: where the number sits on each icon.")
        L:EndCard()

        if dc then
            for _, g in ipairs(dc.groups) do
                if g.enabled then
                    L:Card((g.name or g.id) .. " - text")
                    BindFont(L, tonumber(g.iconSize) and "Count" or "Count / icon size", g, "fontSize", "countFont", 11,
                        { min = 7, max = 40, refresh = DApply, sample = "5  3" })
                    BindFont(L, "Timer", g, "timerSize", "timerFont", math.max(7, math.floor((g.fontSize or 11) * 0.6)),
                        { min = 6, max = 30, refresh = DApply, sample = "25s  2m" })
                    BindDropdown(L, g, "timerPos", "Timer sits", TPOS, nil, DApply)
                    L:EndCard()
                end
            end
        end
    end

    -- ============================================================
    -- ANIMATION
    -- ============================================================
    local function Tab_anim(L)
        L:Card("Plates")
        L:Desc("Every plate animation is off to begin with - plates change at "
            .. "once, as they always have. Replay in the preview plays what you "
            .. "pick; the Target view shows the fade and size change. "
            .. "Appearance > Motion can switch every animation off or speed it up.")
        BindAnim(L, "appear", "When a plate appears", { "none", "fade", "pop" },
            "A plate coming into view fades in (or pops in) instead of appearing at once.")
        BindAnim(L, "fade", "Fading between plates", { "none", "fade" },
            "The opacity glides as your target moves and the rest fade behind it.")
        BindAnim(L, "scale", "Size change", { "none", "pop" },
            "Your target's plate (and a priority mob's) grows and shrinks smoothly. Pick an overshoot easing for a bounce.")
        BindSlider(L, d, "smoothRate", "Health glide speed", { min = 4, max = 40,
            desc = "How quickly the health fill catches up with a new value (with Smooth health on). 18 is the standard." })
        L:EndCard()

        L:Card("Your target")
        BindAnim(L, "target", "When a plate becomes your target",
            { "none", "fade", "slide", "pop", "pulse", "bounce", "flash" },
            "Plays on the target marks - the glow and the box or arrows - as they arrive on a new target.")
        L:EndCard()

        L:Card("Cast bar")
        BindAnim(L, "cast", "When a cast bar appears", { "none", "fade", "slide", "pop" })
        BindAnim(L, "interrupt", "When a cast is interrupted", { "none", "pulse", "flash", "bounce", "pop" },
            "A highlight on the bar as it turns the interrupted colour.")
        BindSlider(L, d.castbar, "interruptHold", "Interrupted flash stays up", { min = 0.1, max = 2, step = 0.05,
            format = function(v) return string.format("%.2fs", v) end })
        L:EndCard()

        L:Card("Priority mob count")
        BindAnim(L, "prioWarn", "When the count appears", { "none", "fade", "slide", "pop", "bounce", "pulse" })
        L:EndCard()

    end

    -- ============================================================
    -- POSITION
    -- ============================================================
    local function Tab_pos(L)
        L:Card("Sample plate on screen")
        local Pv = NP.Preview
        if Pv then
            local on = Pv.IsShown()
            local b = UI.Button(L.current, on and "Hide the sample plate" or "Show a sample plate on screen",
                { width = 240, onClick = function() Pv.Toggle() RefreshConfig() end })
            L:Row(b, M.BUTTON_H + 6)
            L:Desc("One target plate with everything on, on the screen itself, so you "
                .. "can line it up with the rest of your UI. Movable on the Movers "
                .. "page while it is up. Also /zui plate.")
        end
        L:EndCard()

        L:Card("Click box")
        BindSlider(L, d, "clickWidth", "Enemy click box width", { min = 40, max = 220, format = PX })
        BindSlider(L, d, "clickHeight", "Enemy click box height", { min = 1, max = 60, format = PX,
            desc = "The area that takes your clicks, apart from the bar you see. "
            .. "The friendly click box stays tiny so friendly plates never block clicks." })
        L:EndCard()

        L:Card("Enemy name and marker")
        BindDropdown(L, d.enemy, "namePos", "Name", NAME_POS,
            "Inside: level on the left, then the name, health percent on the "
            .. "right. Above: the name floats over the bar.")
        BindDropdown(L, d.enemy, "nameJustify", "Name alignment (inside)", NAME_JUSTIFY)
        BindDropdown(L, d.enemy, "markerPos", "Raid marker", MARKER_POS,
            "Left end of the bar puts it before the level; the level and name "
            .. "step right while a mark is up.")
        BindSlider(L, d.enemy, "markerY", "Marker height above the bar", { min = 0, max = 40, format = PX,
            desc = "Above only." })
        BindSlider(L, d.enemy, "markerX", "Marker sideways", { min = -60, max = 60, format = PX })
        L:EndCard()

        L:Card("Friendly name and marker")
        BindDropdown(L, d.friendly, "namePos", "Name (with a bar)", NAME_POS)
        BindDropdown(L, d.friendly, "nameJustify", "Name alignment (inside)", NAME_JUSTIFY)
        BindDropdown(L, d.friendly, "markerPos", "Raid marker", MARKER_POS)
        BindSlider(L, d.friendly, "markerY", "Marker height above the bar", { min = 0, max = 40, format = PX })
        BindSlider(L, d.friendly, "markerX", "Marker sideways", { min = -60, max = 60, format = PX })
        L:EndCard()

        L:Card("Threat bar")
        BindSlider(L, d.threatBar, "gap", "Gap below the health bar", { min = 0, max = 8, format = PX })
        L:EndCard()

        -- the simple aura row's icons, laid out (ZacUI's layout shape;
        -- nothing saved = one row left to right, as always)
        L:Card("Simple aura row (older)")
        local lg, ls = ns.CustomAccess(d.auras, "layout", nil, NPRefresh)
        L:Add(UI.LayoutPicker(L.current, { width = UI.CardInnerWidth(L), get = lg, set = ls,
            defaults = function()
                local gap = tonumber(d.auras.spacing) or 2
                return { grow = "RIGHT", wrap = "UP", perLine = 0, spacingX = gap, spacingY = gap }
            end,
            fields = { grow = true, wrap = true, perLine = true, spacingX = true, spacingY = true, reverse = true } }), 6)
        L:Desc("Where its icons go when there are several. Its spot over the plate is under Fine placement.")
        L:EndCard()

        -- every part, freely: any corner of anything on the plate, on top
        -- of the spots the cards above give it (the texts are on Text)
        local side = TextSide()
        local pcfg = SideCfg(side)
        L:Card("Fine placement of the plate's parts")
        SideField(L, 8)
        local part = PartPick()
        local partDD = UI.Field(L.current, "Part", function(h)
            return UI.Dropdown(h, { width = 200,
                items = function()
                    local out = {}
                    for _, k in ipairs(NP.ANCHOR_PARTS) do out[#out + 1] = { text = NP.ANCHOR_LABELS[k] or k, value = k } end
                    return out
                end,
                selected = function() return NP.ANCHOR_LABELS[PartPick()] or PartPick() end,
                selectedValue = PartPick,
                onSelect = function(v) ZacUIDB.config.npPart = v RefreshConfig() end })
        end, { width = 200 })
        L:Add(partDD, 10)
        local ag, as = NPAccess(pcfg, "anchors", part)
        local o = { key = "np." .. part, anchorGet = ag, anchorSet = as, anchorDefaults = NPAnchorDef(side, part),
            targets = NPTargets(part), defaultTargetLabel = "Where it sits now", anchorMin = -200, anchorMax = 200 }
        if part == "castIcon" then
            o.sizeLabel, o.sizeMin, o.sizeMax = "Icon size", 6, 48
            o.sizeGet = function() return tonumber(pcfg.castIconSize) or ((pcfg.castHeight or 14) + 6) end
            o.sizeSet = function(v) pcfg.castIconSize = v NPRefresh() end
        end
        UI.FrameElement(L, o)
        L:Desc("Reset puts the part back where the settings above place it.")
        L:EndCard()

        L:Card("Priority mob count")
        local mv = UI.Button(L.current, "Move it", { width = 100,
            tooltip = "Shows the count with a sample line and unlocks it to drag.",
            onClick = function()
                if NP.PriorityWarnDemo then NP.PriorityWarnDemo(true) end
                if ns.ToggleMover then ns.ToggleMover("prioWarn") end
            end })
        L:Row(mv, 26)
        L:EndCard()

        if dc then
            local function RMRe()
                local RM = ns.RaidMods
                if RM and RM.Layout and RM.Layout.Replace then RM.Layout.Replace() end
                if NPD.RefreshAll then NPD.RefreshAll() end
                if NP.Preview and NP.Preview.Refresh then NP.Preview.Refresh() end
            end
            if dc.packStrip then
                L:Card("Raid mod icons")
                BindDropdown(L, dc, "packAt", "Where", PACKAT, nil, RMRe)
                BindSlider(L, dc, "packX", "Sideways", { min = -200, max = 200, step = 1, refresh = RMRe, format = PX })
                BindSlider(L, dc, "packY", "Up / down", { min = -120, max = 120, step = 1, refresh = RMRe, format = PX })
                BindSlider(L, dc, "packScale", "Icon scale", { min = 0.3, max = 1.5, step = 0.05, refresh = RMRe,
                    format = function(v) return math.floor(v * 100 + 0.5) .. "%" end })
                L:EndCard()
            end
            for _, g in ipairs(dc.groups) do
                if g.enabled then
                    L:Card((g.name or g.id) .. " - position")
                    BindDropdown(L, g, "attach", "Measured from", ATTACH, nil, DApply)
                    if g.mode == "row" then BindDropdown(L, g, "growDir", "Row grows", GROW, nil, DApply) end
                    BindSlider(L, g, "offsetX", "Sideways", { min = -200, max = 200, step = 1, refresh = DApply, format = PX })
                    BindSlider(L, g, "offsetY", "Up / down", { min = -120, max = 120, step = 1, refresh = DApply, format = PX })
                    L:EndCard()
                end
            end
        end
    end

    -- ============================================================
    -- ADVANCED
    -- ============================================================
    local function Tab_adv(L)
        L:Card("Reset")
        local row = UI.Holder(L.current)
        row:SetSize(400, M.BUTTON_H)
        local reset = UI.Button(row, "Reset nameplates", { width = 170,
            tooltip = "Puts every nameplate setting back to ZacUI's defaults.",
            onClick = function()
                -- (asked first: it takes the player's own plate styles and
                -- NPC list with it)
                UI.Confirm({ title = "Reset nameplates", destructive = true, acceptText = "Reset",
                    text = "Put every nameplate setting back to ZacUI's defaults? Your plate styles and your NPC "
                        .. "and cast lists go too.",
                    onAccept = function()
                        ZacUIDB.nameplates = nil
                        NP.DB()
                        NPRefresh()
                        RefreshConfig()
                        Print("nameplate options reset to the defaults.")
                    end })
            end })
        reset:SetPoint("LEFT")
        if dc then
            local rg = UI.Button(row, "Reset debuff groups", { width = 170,
                tooltip = "The debuff groups back to their standard layout.",
                onClick = function() NPD.ResetGroups() RefreshConfig() end })
            rg:SetPoint("LEFT", reset, "RIGHT", 8, 0)
        end
        L:Row(row, M.BUTTON_H + 4)
        L:EndCard()

        if dc then
            L:Card("Custom debuffs")
            L:Desc("Any debuff by spell id, or by name for a spell in your own spellbook; "
                .. "it joins the \"Under the bar\" row, muted until ticked there (General tab).")
            for key, def in pairs(dc.custom) do
                local entry = NPD.CATALOG[key]
                local crow = UI.Holder(L.current)
                crow:SetSize(400, 22)
                local b = UI.Button(crow, "Remove", { width = 80, onClick = function() NPD.RemoveCustom(key) RefreshConfig() end })
                b:SetPoint("LEFT")
                local fs = UI.Font(crow, F.LABEL, { text = (entry and entry.name or key) .. "  (" .. tostring(def.spellID) .. ")" })
                fs:SetPoint("LEFT", b, "RIGHT", 8, 0)
                L:Row(crow, 26)
            end
            local add = UI.Holder(L.current)
            add:SetSize(400, 24)
            local eb = UI.EditBox(add, { width = 160, hint = "spell id or name" })
            eb:SetPoint("LEFT")
            local addBtn = UI.Button(add, "Add", { width = 70, onClick = function()
                local txt = ((eb.GetText and eb:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", ""))
                local id = tonumber(txt)
                -- a name: the client only looks up by name what your own
                -- spellbook holds (the debuff is still matched by name on
                -- every caster once it is in)
                if not id and txt ~= "" and GetSpellInfo then
                    local okN, _, _, _, _, _, _, sid = pcall(GetSpellInfo, txt)
                    if okN and type(sid) == "number" then id = sid end
                    if not id then
                        Print("nameplate debuffs: \"" .. txt .. "\" is not a spell of yours; add it by its spell id.")
                        return
                    end
                end
                local key, name = NPD.AddCustom(id)
                if not key then Print("nameplate debuffs: " .. tostring(name) .. " spell id") return end
                for _, g in ipairs(dc.groups) do
                    if g.id == (NPD.UNDER_ID or "under") then
                        g.members[#g.members + 1] = key
                        g.memberOn = g.memberOn or {}
                        g.memberOn[key] = false
                    end
                end
                DApply()
                RefreshConfig()
            end })
            addBtn:SetPoint("LEFT", eb, "RIGHT", 8, 0)
            L:Row(add, M.BUTTON_H + 4)
            L:EndCard()
        end
    end

    -- ============================================================
    -- PLATE STYLES (2026-12-09, Zac: "i really want them to just be able
    -- to basically make their own custom nameplates"): the player's own
    -- plates, each worn by the kinds of unit and the creatures they pick
    -- (NP_Core's PLATE STYLES). The picked one is set up below; its texts
    -- and parts' spots are on the Text and Position tabs, which open on it.
    -- ============================================================
    local function KindsSummary(st)
        local bits = {}
        for _, k in ipairs(NP.STYLE_KINDS) do
            if st.kinds and st.kinds[k.key] then bits[#bits + 1] = k.label:lower() end
        end
        local _, anyName = NP.StyleNames(st)
        if anyName then bits[#bits + 1] = "named creatures" end
        local who = (st.side == "friendly") and "friendly" or "enemy"
        if #bits == 0 then return who .. " plates: nothing picked yet" end
        return who .. ": " .. table.concat(bits, ", ")
    end

    local function Tab_styles(L)
        local list = d.styles
        local editing = SideStyle(TextSide())

        L:Card("Plate styles")
        L:Desc("Your own plates. A style is a whole plate of its own: what shows, its sizes, its texts' fonts, "
            .. "colours and spots, and where every part sits. Pick which plates wear it: bosses, elites, "
            .. "totems, players, or creatures by name. The first style on the list that fits a plate is the one "
            .. "it wears. A plate no style fits keeps the enemy or friendly settings.")
        local rowW = math.min(460, L:Room())
        for i, st in ipairs(list) do
            local row = UI.Holder(L.current)
            row:SetSize(rowW, 18)
            local del = UI.Button(row, "x", { width = 16, height = 14, size = F.SMALL, tooltip = "Deletes this style.",
                onClick = function()
                    UI.Confirm({ title = "Delete plate style", destructive = true, acceptText = "Delete",
                        text = "Delete the style '" .. tostring(st.name) .. "'? The plates wearing it go back to the "
                            .. ((st.side == "friendly") and "friendly" or "enemy") .. " settings.",
                        onAccept = function()
                            local _, at = NP.StyleById(st.id)
                            if at then table.remove(list, at) end
                            if TextSide() == "style:" .. tostring(st.id) then ZacUIDB.config.npTextSide = st.side end
                            NPRefresh()
                            RefreshConfig()
                        end })
                end })
            del:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
            local give = UI.Button(row, "Share", { width = 48, height = 14, size = F.SMALL,
                tooltip = "This style as text to copy and send to someone.",
                onClick = function() OpenStyleShare(st) end })
            give:SetPoint("RIGHT", del, "LEFT", -4, 0)
            local dup = UI.Button(row, "Copy", { width = 42, height = 14, size = F.SMALL,
                tooltip = "A new style that starts as a copy of this one.",
                onClick = function()
                    local c = NP.NewStyle(tostring(st.name) .. " copy", st.side, st)
                    PickSide("style:" .. tostring(c.id))
                    NPRefresh()
                end })
            dup:SetPoint("RIGHT", give, "LEFT", -4, 0)
            local up = UI.Button(row, "Up", { width = 30, height = 14, size = F.SMALL,
                tooltip = "Moves this style one place up. With several for one plate, the higher one wins.",
                onClick = function()
                    if i <= 1 then return end
                    list[i - 1], list[i] = list[i], list[i - 1]
                    NPRefresh()
                    RefreshConfig()
                end })
            up:SetPoint("RIGHT", dup, "LEFT", -4, 0)
            if i <= 1 and up.SetEnabled then up:SetEnabled(false) end
            local edit = UI.Button(row, "Edit", { width = 44, height = 14, size = F.SMALL,
                tooltip = "Sets this style up below (and on the Text and Position tabs).",
                onClick = function() PickSide("style:" .. tostring(st.id)) end })
            edit:SetPoint("RIGHT", up, "LEFT", -4, 0)
            local mine = editing == st
            local label = (mine and "|cffffd100" or "") .. tostring(st.name) .. (mine and "|r" or "")
                .. "  |cff888888" .. KindsSummary(st) .. "|r"
            local cb = UI.Checkbox(row, label, st.on and true or false,
                function(v)
                    st.on = v and true or false
                    NPRefresh()
                end, { width = rowW - 16 - 48 - 42 - 30 - 44 - 4 * 5 - 8 })
            cb:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
            row:SetHeight(math.max(18, (cb:GetHeight() or 14) + 4))
            L:Row(row, 21 + (cb._zExtraH or 0))
        end
        if #list == 0 then L:Desc("None yet.") end
        local function New(side)
            local st = NP.NewStyle(nil, side)
            st.name = (side == "friendly" and "Friendly style " or "Enemy style ") .. tostring(st.id)
            PickSide("style:" .. tostring(st.id))
            NPRefresh()
        end
        local newEnemy = UI.Button(L.current, "New enemy style", { width = 130,
            tooltip = "Starts as a copy of your enemy plates.", onClick = function() New("enemy") end })
        local newFriend = UI.Button(L.current, "New friendly style", { width = 140,
            tooltip = "Starts as a copy of your friendly plates.", onClick = function() New("friendly") end })
        local bring = UI.Button(L.current, "Import", { width = 90,
            tooltip = "Brings in a style someone shared with you.", onClick = function() OpenStyleShare(nil) end })
        L:Flow({ newEnemy, newFriend, bring }, 8, 4)
        L:EndCard()

        if not editing then
            L:Card("Set a style up")
            L:Desc("Make a style above, or pick Edit on one, and it is set up here.")
            L:EndCard()
            return
        end
        local st, cfg = editing, editing.cfg
        local friendly = st.side == "friendly"

        L:Card(tostring(st.name))
        local nameBox = UI.Field(L.current, "Name", function(h)
            return UI.EditBox(h, { width = 240, text = tostring(st.name or ""),
                onChange = function(t) if t ~= "" then st.name = t end end,
                onEnter = function() RefreshConfig() end })
        end, { width = 240 })
        L:Add(nameBox, 8)
        BindCheck(L, st, "on", "On", "Off: no plate wears it, and you can still set it up (the sample plates show it).")
        BindDropdown(L, st, "side", "For", { { text = "Enemy plates", value = "enemy" },
            { text = "Friendly plates", value = "friendly" } },
            "Which side's plates it can be worn by.", function()
                NP.SoundStyle(st)
                NPRefresh()
                RefreshConfig()
            end)
        L:Desc("The sample plates above show this style while it is picked here, on the Text tab and on the "
            .. "Position tab." .. (friendly and " It is a friendly style: set the preview to show friendly plates." or ""))
        L:EndCard()

        L:Card("Worn by")
        for _, k in ipairs(NP.STYLE_KINDS) do
            BindCheck(L, st.kinds, k.key, k.label)
        end
        local namesBox = UI.Field(L.current, "Creatures by name or NPC id", function(h)
            return UI.EditBox(h, { width = 320, text = st.names or "", hint = "Onyxia, Ragnaros, 11583",
                onChange = function(t)
                    st.names = t
                    NPRefresh()
                end })
        end, { width = 320 })
        L:Add(namesBox, 6)
        local addT = UI.Button(L.current, "Add current target", { width = 140,
            tooltip = "Adds the name of what you are targeting.",
            onClick = function()
                local n = UnitExists("target") and UnitName("target")
                if not n then
                    Print("target something first.")
                    return
                end
                st.names = (st.names and st.names:match("%S")) and (st.names .. ", " .. n) or n
                NPRefresh()
                RefreshConfig()
            end })
        L:Row(addT, M.BUTTON_H + 4)
        L:Desc("Separate names with commas. A plate wears the style if it is one of the kinds ticked or one of "
            .. "these creatures.")
        L:EndCard()

        L:Card("What shows")
        BindCheck(L, cfg, "nameShow", "Name")
        BindCheck(L, cfg, "nameOnly", "Name only - no bar",
            "Just the name, no health bar, cast bar or threat strip.")
        BindCheck(L, cfg, "castbar", "Cast bar")
        BindCheck(L, cfg, "levelShow", "Level on NPCs")
        BindCheck(L, cfg, "percent", "Health percent")
        BindCheck(L, cfg, "barClassColor", "Class colour player bars")
        BindCheck(L, cfg, "nameClassColor", "Class colour player names")
        L:EndCard()

        L:Card("Size")
        -- (enemy plates are one size in and out of a fight, as the Look tab's)
        local function Sized()
            if not friendly then cfg.combatWidth, cfg.combatHeight = cfg.width, cfg.height end
            NPRefresh()
        end
        BindSlider(L, cfg, "width", "Bar width", { min = 30, max = 220, refresh = Sized, format = PX })
        BindSlider(L, cfg, "height", "Bar height", { min = 2, max = 32, refresh = Sized, format = PX })
        if friendly then
            BindSlider(L, cfg, "combatWidth", "Bar width in combat", { min = 30, max = 220, format = PX })
            BindSlider(L, cfg, "combatHeight", "Bar height in combat", { min = 2, max = 32, format = PX })
        end
        BindSlider(L, cfg, "castWidth", "Cast bar width", { min = 30, max = 220, format = PX })
        BindSlider(L, cfg, "castHeight", "Cast bar height", { min = 2, max = 32, format = PX })
        BindSlider(L, cfg, "markerSize", "Raid marker size", { min = 0, max = 32,
            format = function(v) return v == 0 and "auto" or (v .. " px") end,
            desc = "Auto is a shade taller than the bar." })
        L:EndCard()

        L:Card("Name and marker")
        BindDropdown(L, cfg, "namePos", "Name", NAME_POS)
        BindDropdown(L, cfg, "nameJustify", "Name alignment (inside)", NAME_JUSTIFY)
        BindDropdown(L, cfg, "markerPos", "Raid marker", MARKER_POS)
        BindSlider(L, cfg, "markerY", "Marker height above the bar", { min = 0, max = 40, format = PX })
        BindSlider(L, cfg, "markerX", "Marker sideways", { min = -60, max = 60, format = PX })
        L:EndCard()

        L:Card("Its texts and parts")
        L:Desc("Every text's font, size, colour and spot is on the Text tab, and every part's spot (cast bar, "
            .. "its icon, raid marker, threat bar, aura row) on the Position tab. Both open on this style.")
        local function Go(id)
            ZacUIDB.config.tabs = ZacUIDB.config.tabs or {}
            ZacUIDB.config.tabs.nameplates = id
            RefreshConfig()
        end
        local toText = UI.Button(L.current, "Texts", { width = 90, onClick = function() Go("text") end })
        local toPos = UI.Button(L.current, "Parts' spots", { width = 110, onClick = function() Go("pos") end })
        L:Flow({ toText, toPos }, 8, 4)
        L:EndCard()
    end

    local function Tab_crosshair(L)
        CrosshairSection(L)
    end

    L:Tabs({
        { id = "general", label = "General", build = Tab_general },
        { id = "look", label = "Look", build = Tab_look },
        { id = "text", label = "Text", build = Tab_text },
        { id = "anim", label = "Animation", build = Tab_anim },
        { id = "pos", label = "Position", build = Tab_pos },
        { id = "styles", label = "Plate styles", build = Tab_styles },
        { id = "adv", label = "Advanced", build = Tab_adv },
        { id = "crosshair", label = "Crosshair", build = Tab_crosshair },
        -- one creature / one spell at a time (Config_PagesNPLists.lua, loaded after this file)
        { id = "lists", label = "NPCs & casts", build = function(TL)
            local build = ns.Nameplates and ns.Nameplates.ListsTab
            if build then return build(TL) end
            TL:Notice("warn", "This part is new: close the game completely and start it again to load it.")
        end },
        -- the plate scripts page, as a tab here rather than a row of its own
        { id = "scripts", label = "Scripts", build = function(TL)
            local page = ns.ConfigPages and ns.ConfigPages["PlateScripts"]
            if page then
                TL.asTab = true
                page(TL)
            end
        end },
    })
end)
