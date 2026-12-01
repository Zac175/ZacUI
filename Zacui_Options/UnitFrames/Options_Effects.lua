-- ============================================================================
-- Zacui_Options - UnitFrames/Options_Effects.lua
-- The unit frames page's "Effects" tab: the list of effects (Zacui_UnitFrames
-- Elements/Effects.lua - "when this is true of the frame's unit, the frame
-- wears that"), the window that makes one, ready-made ones, and Share /
-- Import as text. Options.lua lists the tab and calls ns.UFEffectsTab.
-- 2026-11-30, Zac: "unit frame customization ... anyone should be able to do
-- anything". Part of ZacUI; load order is set by the TOC.
-- ============================================================================
-- (Zacui_Options: the unit frames' own namespace, as their Kit publishes it)
local ns = _G.ZacUI and _G.ZacUI.UFKit and _G.ZacUI.UFKit._ns
if not ns then return end

local Z = _G.ZacUI
local UI = Z.UI
local M, F = UI.M, UI.F
local RefreshConfig = Z.RefreshConfig

local function Engine() return ns.Effects end

local NO_MORE = { value = "", text = "(nothing more)" }
local CONDS = 3            -- the first "when" and two more
local JOIN = { { value = "all", text = "All of them" }, { value = "any", text = "Any one of them" } }

-- ============================================================================
-- THE EFFECT WINDOW
-- ============================================================================
local editor
local function BuildEditor()
    if editor then return editor end
    local E = Engine()
    local W = 660
    local e = UI.Popup("ZacUI_UFEffectEditor", W, 520, "Unit frame effect")
    editor = e
    local X, D = e.pad, e.headerHeight - 42
    local COL = X + 316
    local function Y(y) return y - D end
    local function Label(text, x, y)
        local fs = UI.Font(e, F.LABEL, { text = text, cat = "text", key = "gray" })
        fs:SetPoint("TOPLEFT", x, Y(y))
        return fs
    end
    -- what the window is showing, written to the entry on Save
    e.st = { cond = {} }
    local function Colour(label, field, x, y)
        local pick = UI.ColorPicker(e, { label = label,
            get = function()
                local c = e.entry and e.entry.fx and e.entry.fx[field]
                if type(c) == "table" then return c[1], c[2], c[3] end
                return 1, 1, 1
            end,
            set = function(r, g, b)
                if e.entry and r then e.entry.fx[field] = { r, g, b } end
            end })
        pick:SetPoint("TOPLEFT", x, Y(y))
        return pick
    end
    local function ColourTick(label, field, first, x, y)
        local cb = UI.Checkbox(e, label, false, function(v)
            if not e.entry then return end
            if v then e.entry.fx[field] = e.entry.fx[field] or { first[1], first[2], first[3] }
            else e.entry.fx[field] = nil end
        end, { width = 260 })
        cb:SetPoint("TOPLEFT", x, Y(y))
        return cb
    end
    local whenMore = { NO_MORE }
    for _, w in ipairs(E.WHEN) do whenMore[#whenMore + 1] = w end

    UI.SettingsBuild(function()
    Label("Name", X, -42)
    e.nameBox = UI.EditBox(e, { width = 280 })
    e.nameBox:SetPoint("TOPLEFT", X, Y(-62))
    Label("With more than one \"when\"", COL, -42)
    e.join = UI.Dropdown(e, { width = 200,
        items = function() return JOIN end,
        selected = function() return e.st.join == "any" and JOIN[2].text or JOIN[1].text end,
        onSelect = function(v) e.st.join = v end })
    e.join:SetPoint("TOPLEFT", COL, Y(-62))

    Label("When", X, -102)
    e.cond = {}
    for i = 1, CONDS do
        local y = -122 - (i - 1) * 30
        local row = {}
        e.st.cond[i] = { kind = i == 1 and "health" or "" }
        row.kind = UI.Dropdown(e, { width = 270,
            items = function() return i == 1 and E.WHEN or whenMore end,
            selected = function()
                local w = E.WHEN_BY[e.st.cond[i].kind]
                return w and w.text or NO_MORE.text
            end,
            onSelect = function(v)
                e.st.cond[i].kind = v
                e.ShowConds()
            end })
        row.kind:SetPoint("TOPLEFT", X, Y(y))
        row.box = UI.EditBox(e, { width = 190 })
        row.box:SetPoint("LEFT", row.kind, "RIGHT", 8, 0)
        row.neg = UI.Checkbox(e, "Not", false, function(v) e.st.cond[i].neg = v and true or nil end,
            { width = 70, tooltip = "Turns this one round: \"not dead\", or health NOT at or under the number "
                .. "(so: above it)." })
        row.neg:SetPoint("TOPLEFT", X + 270 + 8 + 190 + 12, Y(y - 3))
        e.cond[i] = row
    end
    function e.ShowConds()
        for i = 1, CONDS do
            local w = E.WHEN_BY[e.st.cond[i].kind]
            e.cond[i].box:SetShown(w ~= nil and w.list == true)
            e.cond[i].neg:SetShown(w ~= nil)
        end
    end
    local words = UI.Font(e, F.SMALL, { cat = "text", key = "gray", width = W - 2 * X,
        text = "Lists: numbers or names with commas between. Frames: player, target, targettarget, pet, focus, party, "
            .. "raid. Debuff kinds: magic, curse, poison, disease. Raid marks: star ... skull. Threat: aggro, "
            .. "losing, pulling, none." })
    words:SetPoint("TOPLEFT", X, Y(-212))

    Label("Glow round the frame", X, -252)
    e.glow = UI.Dropdown(e, { width = 200,
        items = function()
            local items = { { text = "None", value = "none" } }
            for _, st in ipairs(ns.Glow and ns.Glow.STYLES or {}) do items[#items + 1] = { text = st.text, value = st.value } end
            return items
        end,
        selected = function()
            local style = e.entry and e.entry.fx and e.entry.fx.glow
            for _, st in ipairs(ns.Glow and ns.Glow.STYLES or {}) do
                if st.value == style then return st.text end
            end
            return "None"
        end,
        onSelect = function(v)
            if e.entry then e.entry.fx.glow = (v ~= "none") and v or nil end
        end })
    e.glow:SetPoint("TOPLEFT", X, Y(-272))
    e.glowColor = Colour("Glow colour", "glowColor", COL, -272)

    e.barOn = ColourTick("Colour the health bar", "bar", { 1, 0.3, 0.3 }, X, -310)
    e.barColor = Colour("Bar colour", "bar", COL, -310)
    e.nameOn = ColourTick("Colour the name", "name", { 1, 0.85, 0.2 }, X, -338)
    e.nameColor = Colour("Name colour", "name", COL, -338)

    Label("A word on the frame (empty: none)", X, -372)
    e.labelBox = UI.EditBox(e, { width = 200, hint = "OOM" })
    e.labelBox:SetPoint("TOPLEFT", X, Y(-392))
    e.labelColor = Colour("Word colour", "labelColor", COL, -392)

    Label("A picture: an icon's name, your own file, or a file number (empty: none)", X, -428)
    e.iconBox = UI.EditBox(e, { width = 280, hint = "Spell_Holy_Renew" })
    e.iconBox:SetPoint("TOPLEFT", X, Y(-448))
    e.iconSide = UI.Dropdown(e, { width = 170,
        items = function()
            local items = {}
            for _, side in ipairs(E.SIDES) do items[#items + 1] = { text = E.SIDE_NAME[side], value = side } end
            return items
        end,
        selected = function() return E.SIDE_NAME[e.st.iconSide] or E.SIDE_NAME.left end,
        onSelect = function(v) e.st.iconSide = v end })
    e.iconSide:SetPoint("TOPLEFT", COL, Y(-448))
    e.iconSize = UI.EditBox(e, { width = 50, hint = "18" })
    e.iconSize:SetPoint("LEFT", e.iconSide, "RIGHT", 8, 0)

    -- (ZacUI's own sound picker: the game's sounds, every shared media sound, yours among them)
    e.sound = UI.SoundPicker(e, { width = 280, label = "A sound as it comes on", defaultLabel = "No sound",
        get = function()
            local v = e.entry and e.entry.fx and e.entry.fx.sound
            if v == nil or v == "" or v == "none" then return nil end
            return v
        end,
        set = function(v)
            if e.entry then e.entry.fx.sound = (v ~= nil and v ~= "none") and v or nil end
        end })
    e.sound:SetPoint("TOPLEFT", X, Y(-482))

    e.status = UI.Font(e, F.SMALL, { text = "", cat = "text", key = "gray", width = W - 2 * X })
    e.status:SetPoint("TOPLEFT", X, Y(-538))

    local save = UI.PopupButton(e, "Save and apply", { width = 130, kind = "primary",
        onClick = function()
            local entry = e.entry
            if not entry then return end
            local st, fx = e.st, entry.fx
            entry.name = e.nameBox:GetText()
            entry.triggerKind = E.WHEN_BY[st.cond[1].kind] and st.cond[1].kind or "health"
            entry.triggers = E.WHEN_BY[entry.triggerKind].list and e.cond[1].box:GetText() or ""
            entry.neg = st.cond[1].neg and true or nil
            local also = {}
            for i = 2, CONDS do
                local w = E.WHEN_BY[st.cond[i].kind]
                if w then
                    also[#also + 1] = { triggerKind = w.value, triggers = w.list and e.cond[i].box:GetText() or "",
                        neg = st.cond[i].neg and true or nil }
                end
            end
            entry.also = #also > 0 and also or nil
            entry.join = (#also > 0 and st.join == "any") and "any" or nil
            local word = e.labelBox:GetText()
            fx.label = (word and word ~= "") and word or nil
            local pic = e.iconBox:GetText()
            fx.icon = (pic and pic:match("%S")) and pic or nil
            fx.iconSide = fx.icon and st.iconSide or nil
            fx.iconSize = fx.icon and tonumber(e.iconSize:GetText()) or nil
            local note = "Saved and live."
            if not E.Wears(fx) then
                note = "Saved. It changes nothing yet: pick something for the frame to wear."
            elseif fx.icon and not E.Texture(fx.icon) then
                note = "Saved, but that picture is not an icon name, a file or a number."
            end
            e.status:SetText(note)
            E.Apply()
            RefreshConfig()
        end })
    e.buttons = { save }
    e:LayoutButtons()
    end)
    e:FitHeight(538 - 42 + 24)
    return e
end

local function OpenEditor(entry)
    local E = Engine()
    local e = BuildEditor()
    entry.fx = type(entry.fx) == "table" and entry.fx or {}
    e.entry = entry
    local st, fx = e.st, entry.fx
    e.nameBox:SetText(entry.name or "")
    local conds = { { triggerKind = entry.triggerKind or "health", triggers = entry.triggers, neg = entry.neg } }
    for _, c in ipairs(type(entry.also) == "table" and entry.also or {}) do conds[#conds + 1] = c end
    for i = 1, CONDS do
        local c = conds[i]
        local kind = c and E.WHEN_BY[c.triggerKind] and c.triggerKind or (i == 1 and "health" or "")
        st.cond[i].kind, st.cond[i].neg = kind, (c and c.neg) and true or nil
        e.cond[i].box:SetText(c and c.triggers or "")
        e.cond[i].neg:SetChecked(st.cond[i].neg == true)
    end
    st.join = entry.join == "any" and "any" or "all"
    e.ShowConds()
    e.barOn:SetChecked(type(fx.bar) == "table")
    e.nameOn:SetChecked(type(fx.name) == "table")
    e.labelBox:SetText(fx.label or "")
    e.iconBox:SetText(fx.icon and tostring(fx.icon) or "")
    e.iconSize:SetText(fx.iconSize and tostring(fx.iconSize) or "")
    st.iconSide = E.SIDE_NAME[fx.iconSide] and fx.iconSide or "left"
    e.status:SetText("")
    UI.OpenWindow(e)
    -- (the dropdowns and swatches read the entry when they are drawn)
    for _, w in ipairs({ e.join, e.cond[1].kind, e.cond[2].kind, e.cond[3].kind, e.glow, e.glowColor,
        e.barColor, e.nameColor, e.labelColor, e.iconSide, e.sound }) do
        if w.Refresh then w:Refresh() end
    end
end

-- ============================================================================
-- SHARE WINDOW - one effect as text to copy, or text to bring in
-- ============================================================================
local share
local function BuildShare()
    if share then return share end
    local w = UI.Popup("ZacUI_UFShare", 560, 330, "Share")
    share = w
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
            local entry, why = Engine().Import(w.box:GetText())
            if not entry then
                w.status:SetText(tostring(why))
                return
            end
            w.status:SetText("Added the effect '" .. tostring(entry.name) .. "', switched off. Look at it, then tick it.")
            RefreshConfig()
        end })
    w.buttons = { w.bring }
    w:LayoutButtons()
    end)
    w:FitHeight(262 - 42 + 24)
    return w
end
local function OpenShare(entry)
    local w = BuildShare()
    w.status:SetText("")
    if entry then
        w.note:SetText("Copy all of this text (Ctrl+A, Ctrl+C) and send it. Whoever gets it pastes it under Import on this tab.")
        w.box:SetText(Engine().Share(entry) or "")
        w.bring:Hide()
    else
        w.note:SetText("Paste a ZacUI unit frame effect here. It is added switched off until you tick it.")
        w.box:SetText("")
        w.bring:Show()
    end
    UI.OpenWindow(w)
    if entry and w.box.HighlightText then w.box:HighlightText() end
end

-- ============================================================================
-- THE TAB
-- ============================================================================
function ns.UFEffectsTab(L)
    local E = Engine()
    if not E then
        L:Notice("warn", "This part is new: close the game completely and start it again to load it.")
        return
    end
    local db = E.DB()
    if not db then
        L:Notice("missing", "The unit frames did not load.")
        return
    end
    L:Card("Effects (no code)")
    L:Desc("When something is true of a frame's unit (its health or power is low, it has a buff or a kind of debuff, "
        .. "it is a certain class, it is your target, it has aggro, it is dead, offline or out of range - one of "
        .. "these, or several together), the frame wears what you pick: a glow, a bar or name colour, a word, a "
        .. "picture, a sound. They are for every unit frame unless a \"when\" says which. With several on one "
        .. "frame, the one higher in this list wins.")
    local rules = db.rules
    local rowW = math.min(420, L:Room())
    for i, entry in ipairs(rules) do
        local row = UI.Holder(L.current)
        row:SetSize(rowW, 18)
        local del = UI.Button(row, "x", { width = 16, height = 14, size = F.SMALL,
            onClick = function()
                table.remove(rules, i)
                E.Apply()
                RefreshConfig()
            end })
        del:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
        local edit = UI.Button(row, "Edit", { width = 44, height = 14, size = F.SMALL,
            onClick = function() OpenEditor(entry) end })
        edit:SetPoint("RIGHT", del, "LEFT", -4, 0)
        local give = UI.Button(row, "Share", { width = 48, height = 14, size = F.SMALL,
            tooltip = "This effect as text to copy and send to someone.",
            onClick = function() OpenShare(entry) end })
        give:SetPoint("RIGHT", edit, "LEFT", -4, 0)
        local up = UI.Button(row, "Up", { width = 30, height = 14, size = F.SMALL,
            tooltip = "Moves this effect one place up. With several on one frame, the higher one wins.",
            onClick = function()
                if i <= 1 then return end
                rules[i - 1], rules[i] = rules[i], rules[i - 1]
                E.Apply()
                RefreshConfig()
            end })
        up:SetPoint("RIGHT", give, "LEFT", -4, 0)
        if i <= 1 and up.SetEnabled then up:SetEnabled(false) end
        local cb = UI.Checkbox(row, entry.name or "?", entry.enabled and true or false,
            function(v)
                entry.enabled = v and true or false
                E.Apply()
            end, { width = rowW - 16 - 4 - 44 - 4 - 48 - 4 - 30 - 8 })
        cb:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        row:SetHeight(math.max(18, (cb:GetHeight() or 14) + 4))
        L:Row(row, 21 + (cb._zExtraH or 0))
    end
    local add = UI.Button(L.current, "New effect", { width = 90,
        onClick = function()
            rules[#rules + 1] = E.NewRule()
            RefreshConfig()
            OpenEditor(rules[#rules])
        end })
    L:Row(add, M.BUTTON_H + 4)
    -- ready-made ones: added as your own copy, switched off
    local starter = UI.Dropdown(L.current, { width = 300,
        items = function()
            local items = {}
            for n, st in ipairs(E.STARTERS) do items[#items + 1] = { text = st.name, value = n } end
            return items
        end,
        selected = function() return "Add a ready-made effect" end,
        onSelect = function(n)
            local st = E.STARTERS[n]
            if not st then return end
            rules[#rules + 1] = E.Clean(st)
            RefreshConfig()
        end })
    L:Row(starter, M.BUTTON_H + 6)
    L:EndCard()

    L:Card("Share")
    L:Desc("Every effect has a Share button: it gives the effect as text. Import brings one in, switched off until "
        .. "you tick it.")
    local bring = UI.Button(L.current, "Import", { width = 90, onClick = function() OpenShare(nil) end })
    L:Row(bring, M.BUTTON_H + 4)
    L:EndCard()
end
