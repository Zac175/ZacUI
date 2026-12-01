-- Config_PagesNPScripts - the script/mod editor for the nameplate
-- engine. Lists live here; the code editor is its own window.
-- 2026-11-30: EFFECTS, the list for people who do not write Lua (pick when
-- and pick what: a glow, a bar colour, a word; NP_Effects), each with its
-- own small window; and Share / Import for every entry of the three lists.
-- Part of ZacUI; load order is set by the TOC.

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

local function Engine()
    return ns.Nameplates and ns.Nameplates.Scripts
end

-- ============================================================
-- EDITOR WINDOW - one instance, retargeted per entry
-- ============================================================
local editor

local function BuildEditor()
    if editor then return editor end
    local S = Engine()
    -- (2026-11-08) the popup shell (UIF_Dialogs UI.Popup); the fields in
    -- the settings window's look, laid from under its header
    editor = UI.Popup("ZacUI_NPScriptEditor", 640, 540, "Plate script editor")
    local X, D = editor.pad, editor.headerHeight - 42
    local function Y(y) return y - D end
    UI.SettingsBuild(function()

    local nameLabel = UI.Font(editor, F.LABEL,
        { text = "Name", cat = "text", key = "gray" })
    nameLabel:SetPoint("TOPLEFT", X, Y(-42))
    editor.nameBox = UI.EditBox(editor, { width = 280 })
    editor.nameBox:SetPoint("TOPLEFT", X, Y(-62))

    -- trigger row (scripts only; hidden for mods)
    editor.trigKindLabel = UI.Font(editor, F.LABEL,
        { text = "Trigger", cat = "text", key = "gray" })
    editor.trigKindLabel:SetPoint("TOPLEFT", X + 296, Y(-42))
    local kinds = { cast = "Cast (spell id / name)",
                    aura = "Aura (spell id / name)",
                    npc = "NPC (npc id / name)" }
    editor.trigKind = UI.Dropdown(editor, { width = 150,
        items = function()
            return { { text = kinds.cast, value = "cast" },
                     { text = kinds.aura, value = "aura" },
                     { text = kinds.npc,  value = "npc" } }
        end,
        selected = function()
            return editor.entry and kinds[editor.entry.triggerKind or "cast"]
        end,
        onSelect = function(v)
            if editor.entry then editor.entry.triggerKind = v end
        end })
    editor.trigKind:SetPoint("TOPLEFT", X + 296, Y(-62))
    editor.trigBox = UI.EditBox(editor, { width = 150,
        hint = "116, Frostbolt, ..." })
    editor.trigBox:SetPoint("LEFT", editor.trigKind, "RIGHT", 8, 0)

    -- hook picker
    editor.hookLabel = UI.Font(editor, F.LABEL,
        { text = "Hook", cat = "text", key = "gray" })
    editor.hookLabel:SetPoint("TOPLEFT", X, Y(-100))
    editor.hookDD = UI.Dropdown(editor, { width = 200,
        items = function()
            local S2 = Engine()
            local list = editor.isMod and S2.MOD_HOOKS or S2.SCRIPT_HOOKS
            local items = {}
            for _, h in ipairs(list) do
                local has = editor.entry and editor.entry.hooks
                    and editor.entry.hooks[h] and editor.entry.hooks[h] ~= ""
                items[#items + 1] = {
                    text = has and (h .. " *") or h, value = h }
            end
            return items
        end,
        selected = function()
            local h = editor.hook or "?"
            local has = editor.entry and editor.entry.hooks
                and editor.entry.hooks[h] and editor.entry.hooks[h] ~= ""
            return has and (h .. " *") or h
        end,
        onSelect = function(v)
            editor:StashCode()
            editor.hook = v
            editor.code:SetText((editor.entry.hooks or {})[v] or "")
            editor:SetStatus("")
        end })
    editor.hookDD:SetPoint("TOPLEFT", X, Y(-120))

    editor.status = UI.Font(editor, F.SMALL,
        { text = "", cat = "text", key = "gray", width = 340 })
    editor.status:SetPoint("LEFT", editor.hookDD, "RIGHT", 12, 0)

    editor.code = UI.TextBox(editor, { width = 640 - 2 * X, height = 330 })
    UI.PopupField(editor.code)
    editor.code:SetPoint("TOPLEFT", X, Y(-164))

    function editor:SetStatus(text, bad)
        self.status:SetText(text or "")
        self.status:SetTextColor(bad and 1 or 0.6, bad and 0.4 or 0.8,
            bad and 0.4 or 0.6, 1)
    end

    -- keep the code box's current text in the entry (unsaved until Save)
    function editor:StashCode()
        if self.entry and self.hook then
            self.entry.hooks = self.entry.hooks or {}
            self.entry.hooks[self.hook] = self.code:GetText()
        end
    end

    local check = UI.PopupButton(editor, "Check code", { width = 110,
        tooltip = "Compiles the current hook without running it.",
        onClick = function()
            local S2 = Engine()
            local ok, err = S2.CheckCode(editor.code:GetText())
            if ok then
                editor:SetStatus("compiles clean.")
            else
                editor:SetStatus(tostring(err), true)
            end
        end })
    local save = UI.PopupButton(editor, "Save and apply", { width = 130, kind = "primary",
        onClick = function()
            local S2 = Engine()
            editor:StashCode()
            editor.entry.name = editor.nameBox:GetText()
            if not editor.isMod then
                editor.entry.triggers = editor.trigBox:GetText()
            end
            editor.entry.rev = (editor.entry.rev or 0) + 1
            S2.Invalidate(editor.entry)
            local badHook, badErr
            for h, code in pairs(editor.entry.hooks or {}) do
                local ok, err = S2.CheckCode(code)
                if not ok then badHook, badErr = h, err break end
            end
            if badHook then
                editor:SetStatus(badHook .. ": " .. tostring(badErr), true)
            else
                editor:SetStatus("saved and live.")
                if ns.Nameplates then ns.Nameplates.RefreshAll() end
                RefreshConfig()
            end
        end })
    -- the foot: Check code, then Save and apply (the accent one)
    editor.buttons = { check, save }
    editor:LayoutButtons()
    end)
    editor:FitHeight(164 - 42 + 330)

    return editor
end

local function OpenEditor(entry, isMod)
    local e = BuildEditor()
    e.entry, e.isMod = entry, isMod
    e.nameBox:SetText(entry.name or "")
    e.trigKind:SetShown(not isMod)
    e.trigBox:SetShown(not isMod)
    e.trigKindLabel:SetShown(not isMod)
    if not isMod then e.trigBox:SetText(entry.triggers or "") end
    local S = Engine()
    local hooks = isMod and S.MOD_HOOKS or S.SCRIPT_HOOKS
    e.hook = hooks[1]
    for _, h in ipairs(hooks) do
        if entry.hooks and entry.hooks[h] and entry.hooks[h] ~= "" then
            e.hook = h
            break
        end
    end
    e.code:SetText((entry.hooks or {})[e.hook] or "")
    e:SetStatus("")
    UI.OpenWindow(e)
end

-- ============================================================
-- EFFECT WINDOW - when, and what the plate wears
-- ============================================================
-- (list: the box next to it takes a comma list; without it the box is hidden)
local WHEN = {
    { value = "npc",    text = "An NPC (npc id / name)", list = true },
    { value = "cast",   text = "A cast (spell id / name)", list = true },
    { value = "aura",   text = "An aura (spell id / name)", list = true },
    { value = "health", text = "Health at or under (percent)", list = true },
    { value = "target", text = "My target" },
    { value = "boss",   text = "A boss" },
    { value = "elite",  text = "An elite" },
    { value = "rare",   text = "A rare" },
    { value = "player", text = "A player" },
    { value = "combat", text = "In a fight" },
    { value = "castme", text = "Casting, and looking at me" },
    { value = "mark",   text = "A raid mark (empty: any)", list = true },
    { value = "threat", text = "Threat (empty: it is on me)", list = true },
}
local WHEN_BY = {}
for _, w in ipairs(WHEN) do WHEN_BY[w.value] = w end
local NO_MORE = { value = "", text = "(nothing more)" }
local WHEN_MORE = { NO_MORE }
for _, w in ipairs(WHEN) do WHEN_MORE[#WHEN_MORE + 1] = w end
local CONDS = 3            -- the first "when" and two more
local JOIN = { { value = "all", text = "All of them" }, { value = "any", text = "Any one of them" } }

local ruleEditor
local function BuildRuleEditor()
    if ruleEditor then return ruleEditor end
    local FX = ns.Nameplates.Effects
    local W = 660
    local e = UI.Popup("ZacUI_NPEffectEditor", W, 580, "Plate effect")
    ruleEditor = e
    local X, D = e.pad, e.headerHeight - 42
    local COL = X + 316
    local function Y(y) return y - D end
    local function Label(text, x, y)
        local fs = UI.Font(e, F.LABEL, { text = text, cat = "text", key = "gray" })
        fs:SetPoint("TOPLEFT", x, Y(y))
        return fs
    end
    -- what the window is showing, written to the entry on Save
    --   cond[i] = { kind = , neg = }   join   scale, alpha (percent)   iconSide
    e.st = { cond = {} }
    -- (a colour of the entry's fx table, white until one is picked)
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
    -- a tick that gives the entry a colour of its own, or takes it away
    local function ColourTick(label, field, first, x, y)
        local cb = UI.Checkbox(e, label, false, function(v)
            if not e.entry then return end
            if v then e.entry.fx[field] = e.entry.fx[field] or { first[1], first[2], first[3] }
            else e.entry.fx[field] = nil end
        end, { width = 260 })
        cb:SetPoint("TOPLEFT", x, Y(y))
        return cb
    end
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

    -- WHEN: three rows, each a kind, its list, and "not"
    Label("When", X, -102)
    e.cond = {}
    for i = 1, CONDS do
        local y = -122 - (i - 1) * 30
        local row = {}
        e.st.cond[i] = { kind = i == 1 and "npc" or "" }
        row.kind = UI.Dropdown(e, { width = 250,
            items = function() return i == 1 and WHEN or WHEN_MORE end,
            selected = function()
                local w = WHEN_BY[e.st.cond[i].kind]
                return w and w.text or NO_MORE.text
            end,
            onSelect = function(v)
                e.st.cond[i].kind = v
                e.ShowConds()
            end })
        row.kind:SetPoint("TOPLEFT", X, Y(y))
        row.box = UI.EditBox(e, { width = 200 })
        row.box:SetPoint("LEFT", row.kind, "RIGHT", 8, 0)
        row.neg = UI.Checkbox(e, "Not", false, function(v) e.st.cond[i].neg = v and true or nil end,
            { width = 70, tooltip = "Turns this one round: \"not my target\", or health NOT at or under the "
                .. "number (so: above it)." })
        row.neg:SetPoint("TOPLEFT", X + 250 + 8 + 200 + 12, Y(y - 3))
        e.cond[i] = row
    end
    -- the list box only where the kind takes a list, the tick only on a row in use
    function e.ShowConds()
        for i = 1, CONDS do
            local w = WHEN_BY[e.st.cond[i].kind]
            local row = e.cond[i]
            row.box:SetShown(w ~= nil and w.list == true)
            row.neg:SetShown(w ~= nil)
        end
    end
    local words = UI.Font(e, F.SMALL, { cat = "text", key = "gray", width = W - 2 * X,
        text = "Lists: numbers or names with commas between. Raid marks: star, circle, diamond, triangle, moon, "
            .. "square, cross, skull. Threat: aggro, losing, pulling, none." })
    words:SetPoint("TOPLEFT", X, Y(-212))

    -- WEARS
    Label("Glow round the health bar", X, -240)
    e.glow = UI.Dropdown(e, { width = 200,
        items = function()
            local items = { { text = "None", value = "none" } }
            for _, style in ipairs(FX.STYLES) do
                items[#items + 1] = { text = FX.STYLE_NAME[style], value = style }
            end
            return items
        end,
        selected = function()
            local style = e.entry and e.entry.fx and e.entry.fx.glow
            return FX.STYLE_NAME[style] or "None"
        end,
        onSelect = function(v)
            if e.entry then e.entry.fx.glow = (v ~= "none") and v or nil end
        end })
    e.glow:SetPoint("TOPLEFT", X, Y(-260))
    e.glowColor = Colour("Glow colour", "glowColor", COL, -260)

    e.barOn = ColourTick("Colour the health bar", "bar", { 1, 0.3, 0.3 }, X, -298)
    e.barColor = Colour("Bar colour", "bar", COL, -298)
    e.nameOn = ColourTick("Colour the name", "name", { 1, 0.85, 0.2 }, X, -326)
    e.nameColor = Colour("Name colour", "name", COL, -326)

    Label("A word over the plate (empty: none)", X, -360)
    e.labelBox = UI.EditBox(e, { width = 200, hint = "KICK" })
    e.labelBox:SetPoint("TOPLEFT", X, Y(-380))
    e.labelColor = Colour("Word colour", "labelColor", COL, -380)

    e.sizeSlider = UI.Slider(e, { width = 280, min = 50, max = 200, step = 5, label = "Size of the plate", value = 100,
        format = function(v) return v .. "%" end,
        onChange = function(v) e.st.scale = v end })
    e.sizeSlider:SetPoint("TOPLEFT", X, Y(-416))
    e.fadeSlider = UI.Slider(e, { width = 280, min = 10, max = 100, step = 5, label = "Opacity of the plate", value = 100,
        format = function(v) return v .. "%" end,
        onChange = function(v) e.st.alpha = v end })
    e.fadeSlider:SetPoint("TOPLEFT", COL, Y(-416))

    Label("A picture: an icon's name, your own file, or a file number (empty: none)", X, -464)
    e.iconBox = UI.EditBox(e, { width = 280, hint = "Spell_Fire_Fireball" })
    e.iconBox:SetPoint("TOPLEFT", X, Y(-484))
    e.iconSide = UI.Dropdown(e, { width = 160,
        items = function()
            local items = {}
            for _, side in ipairs(FX.SIDES) do items[#items + 1] = { text = FX.SIDE_NAME[side], value = side } end
            return items
        end,
        selected = function() return FX.SIDE_NAME[e.st.iconSide] or FX.SIDE_NAME.left end,
        onSelect = function(v) e.st.iconSide = v end })
    e.iconSide:SetPoint("TOPLEFT", COL, Y(-484))
    e.iconSize = UI.EditBox(e, { width = 50, hint = "20" })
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
    e.sound:SetPoint("TOPLEFT", X, Y(-518))

    e.status = UI.Font(e, F.SMALL, { text = "", cat = "text", key = "gray", width = W - 2 * X })
    e.status:SetPoint("TOPLEFT", X, Y(-574))

    local save = UI.PopupButton(e, "Save and apply", { width = 130, kind = "primary",
        onClick = function()
            local entry = e.entry
            if not entry then return end
            local st, fx = e.st, entry.fx
            entry.name = e.nameBox:GetText()
            -- the first "when" is the entry's own; the others ride in entry.also
            entry.triggerKind = WHEN_BY[st.cond[1].kind] and st.cond[1].kind or "npc"
            entry.triggers = WHEN_BY[entry.triggerKind].list and e.cond[1].box:GetText() or ""
            entry.neg = st.cond[1].neg and true or nil
            local also = {}
            for i = 2, CONDS do
                local w = WHEN_BY[st.cond[i].kind]
                if w then
                    also[#also + 1] = { triggerKind = w.value, triggers = w.list and e.cond[i].box:GetText() or "",
                        neg = st.cond[i].neg and true or nil }
                end
            end
            entry.also = #also > 0 and also or nil
            entry.join = (#also > 0 and st.join == "any") and "any" or nil
            local word = e.labelBox:GetText()
            fx.label = (word and word ~= "") and word or nil
            fx.scale = (st.scale and st.scale ~= 100) and st.scale / 100 or nil
            fx.alpha = (st.alpha and st.alpha < 100) and st.alpha / 100 or nil
            local pic = e.iconBox:GetText()
            fx.icon = (pic and pic:match("%S")) and pic or nil
            fx.iconSide = fx.icon and st.iconSide or nil
            fx.iconSize = fx.icon and tonumber(e.iconSize:GetText()) or nil
            entry.rev = (entry.rev or 0) + 1
            Engine().Invalidate(entry)
            local note = "Saved and live."
            if not FX.Wears(fx) then
                note = "Saved. It changes nothing yet: pick something for the plate to wear."
            elseif fx.icon and not FX.Texture(fx.icon) then
                note = "Saved, but that picture is not an icon name, a file or a number."
            end
            e.status:SetText(note)
            if ns.Nameplates then ns.Nameplates.RefreshAll() end
            RefreshConfig()
        end })
    e.buttons = { save }
    e:LayoutButtons()
    end)
    e:FitHeight(574 - 42 + 24)
    return e
end

local function OpenRuleEditor(entry)
    local e = BuildRuleEditor()
    entry.fx = type(entry.fx) == "table" and entry.fx or {}
    e.entry = entry
    local st, fx = e.st, entry.fx
    e.nameBox:SetText(entry.name or "")
    -- the "when"s: the entry's own, then entry.also
    local conds = { { triggerKind = entry.triggerKind or "npc", triggers = entry.triggers, neg = entry.neg } }
    for _, c in ipairs(type(entry.also) == "table" and entry.also or {}) do conds[#conds + 1] = c end
    for i = 1, CONDS do
        local c = conds[i]
        local kind = c and WHEN_BY[c.triggerKind] and c.triggerKind or (i == 1 and "npc" or "")
        st.cond[i].kind, st.cond[i].neg = kind, (c and c.neg) and true or nil
        e.cond[i].box:SetText(c and c.triggers or "")
        e.cond[i].neg:SetChecked(st.cond[i].neg == true)
    end
    st.join = entry.join == "any" and "any" or "all"
    e.ShowConds()
    e.barOn:SetChecked(type(fx.bar) == "table")
    e.nameOn:SetChecked(type(fx.name) == "table")
    e.labelBox:SetText(fx.label or "")
    st.scale = math.floor((tonumber(fx.scale) or 1) * 100 + 0.5)
    st.alpha = math.floor((tonumber(fx.alpha) or 1) * 100 + 0.5)
    if e.sizeSlider._zSetQuiet then e.sizeSlider._zSetQuiet(st.scale) end
    if e.fadeSlider._zSetQuiet then e.fadeSlider._zSetQuiet(st.alpha) end
    e.iconBox:SetText(fx.icon and tostring(fx.icon) or "")
    e.iconSize:SetText(fx.iconSize and tostring(fx.iconSize) or "")
    st.iconSide = ns.Nameplates.Effects.SIDE_NAME[fx.iconSide] and fx.iconSide or "left"
    e.status:SetText("")
    UI.OpenWindow(e)
    -- (the dropdowns and swatches read the entry when they are drawn)
    for _, w in ipairs({ e.join, e.cond[1].kind, e.cond[2].kind, e.cond[3].kind, e.glow, e.glowColor,
        e.barColor, e.nameColor, e.labelColor, e.iconSide, e.sound }) do
        if w.Refresh then w:Refresh() end
    end
end

-- ============================================================
-- SHARE WINDOW - one entry as text to copy, or text to bring in
-- ============================================================
local share
local function BuildShare()
    if share then return share end
    local w = UI.Popup("ZacUI_NPShare", 560, 330, "Share")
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
            local entry, kindOrErr = Engine().Import(w.box:GetText())
            if not entry then
                w.status:SetText(tostring(kindOrErr))
                return
            end
            local what = { mod = "mod", script = "script", rule = "effect" }
            w.status:SetText("Added the " .. (what[kindOrErr] or "entry") .. " '" .. tostring(entry.name)
                .. "', switched off. Look at it, then tick it.")
            RefreshConfig()
        end })
    w.buttons = { w.bring }
    w:LayoutButtons()
    end)
    w:FitHeight(262 - 42 + 24)
    return w
end
local function OpenShare(entry, kind)
    local w = BuildShare()
    w.status:SetText("")
    if entry then
        w.note:SetText("Copy all of this text (Ctrl+A, Ctrl+C) and send it. Whoever gets it pastes it under Import on this page.")
        w.box:SetText(Engine().Share(entry, kind) or "")
        w.bring:Hide()
    else
        w.note:SetText("Paste a ZacUI plate mod, script or effect here. It is added switched off, so nothing of someone else's runs until you tick it.")
        w.box:SetText("")
        w.bring:Show()
    end
    UI.OpenWindow(w)
    if entry and w.box.HighlightText then w.box:HighlightText() end
end

-- ============================================================
-- PAGE
-- ============================================================
RegisterPage("PlateScripts", function(L)
    local S = Engine()
    local blurb = "EFFECTS need no code: pick when, and what the plate wears. "
        .. "MODS run hooks on every plate; SCRIPTS fire on a trigger "
        .. "(a cast, an aura, an npc). Code is a function: "
        .. "function(self, unit, envTable, modTable) ... end. self is the plate "
        .. "frame, envTable persists per plate per script, ZNP is the engine. "
        .. "Errors print once and never take the plates down."
    if L.asTab then
        L:Card("Plate scripts")
        L:Desc(blurb)
        L:EndCard()
    else
        L:Header("Plate scripts", blurb)
    end

    if not S then
        L:Notice("missing", "The nameplate engine did not load.")
        return
    end
    local db = S.DB()

    local function EntryRow(list, i, entry, isMod, isRule)
        -- (the name wraps before Edit and x, which hold the right edge)
        local rowW = math.min(380, L:Room())
        local row = UI.Holder(L.current)
        row:SetSize(rowW, 18)
        local del = UI.Button(row, "x", { width = 16, height = 14,
            size = F.SMALL,
            onClick = function()
                table.remove(list, i)
                if ns.Nameplates then ns.Nameplates.RefreshAll() end
                RefreshConfig()
            end })
        del:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
        local edit = UI.Button(row, "Edit", { width = 44, height = 14,
            size = F.SMALL,
            onClick = function()
                if isRule then OpenRuleEditor(entry) else OpenEditor(entry, isMod) end
            end })
        edit:SetPoint("RIGHT", del, "LEFT", -4, 0)
        local give = UI.Button(row, "Share", { width = 48, height = 14,
            size = F.SMALL,
            tooltip = "This entry as text to copy and send to someone.",
            onClick = function() OpenShare(entry, isRule and "rule" or (isMod and "mod" or "script")) end })
        give:SetPoint("RIGHT", edit, "LEFT", -4, 0)
        -- (effects only: higher in the list wins, so the order is the user's to set)
        local up
        if isRule then
            up = UI.Button(row, "Up", { width = 30, height = 14, size = F.SMALL,
                tooltip = "Moves this effect one place up. With several on one plate, the higher one wins.",
                onClick = function()
                    if i <= 1 then return end
                    list[i - 1], list[i] = list[i], list[i - 1]
                    if ns.Nameplates then ns.Nameplates.RefreshAll() end
                    RefreshConfig()
                end })
            up:SetPoint("RIGHT", give, "LEFT", -4, 0)
            if i <= 1 and up.SetEnabled then up:SetEnabled(false) end
        end
        local cb = UI.Checkbox(row, entry.name or "?",
            entry.enabled and true or false,
            function(v)
                entry.enabled = v and true or false
                if ns.Nameplates then ns.Nameplates.RefreshAll() end
            end, { width = rowW - (del:GetWidth() or 16) - 4 - (edit:GetWidth() or 44) - 4
                - (give:GetWidth() or 48) - (up and ((up:GetWidth() or 30) + 4) or 0) - 8 })
        cb:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        row:SetHeight(math.max(18, (cb:GetHeight() or 14) + 4))
        L:Row(row, 21 + (cb._zExtraH or 0))
    end

    -- ============================================================
    L:Card("Effects (no code)")
    L:Desc("When something is true of a plate (it is a certain NPC or a boss, it casts a certain spell or "
        .. "casts at you, it has an aura or a raid mark, its health is low, it is on you, it is your "
        .. "target - one of these, or several together), the plate wears what you pick: a glow, a bar "
        .. "or name colour, a word, a picture, a size, an opacity, a sound. With several on one plate, "
        .. "the one higher in this list wins.")
    for i, rule in ipairs(db.rules) do
        EntryRow(db.rules, i, rule, false, true)
    end
    local addRule = UI.Button(L.current, "New effect", { width = 90,
        onClick = function()
            db.rules[#db.rules + 1] = ns.Nameplates.Effects.NewRule()
            RefreshConfig()
            OpenRuleEditor(db.rules[#db.rules])
        end })
    L:Row(addRule, M.BUTTON_H + 4)
    -- ready-made ones: added as your own copy, switched off
    -- (not on a game still running from before NP_Effects had them: a new file needs a restart)
    local FXs = ns.Nameplates.Effects
    if FXs and FXs.STARTERS and S.Clean then
    local starter = UI.Dropdown(L.current, { width = 260,
        items = function()
            local items = {}
            for n, st in ipairs(FXs.STARTERS) do items[#items + 1] = { text = st.name, value = n } end
            return items
        end,
        selected = function() return "Add a ready-made effect" end,
        onSelect = function(n)
            local st = FXs.STARTERS[n]
            if not (st and S.Clean) then return end
            db.rules[#db.rules + 1] = S.Clean(st, "rule")
            RefreshConfig()
        end })
    L:Row(starter, M.BUTTON_H + 6)
    end
    L:EndCard()

    -- ============================================================
    L:Card("Mods (every plate)")
    for i, mod in ipairs(db.mods) do
        EntryRow(db.mods, i, mod, true)
    end
    local addMod = UI.Button(L.current, "New mod", { width = 90,
        onClick = function()
            db.mods[#db.mods + 1] = {
                name = "New mod", enabled = false, rev = 1, hooks = {} }
            RefreshConfig()
            OpenEditor(db.mods[#db.mods], true)
        end })
    L:Row(addMod, M.BUTTON_H + 4)
    L:EndCard()

    -- ============================================================
    L:Card("Scripts (trigger-driven)")
    for i, script in ipairs(db.scripts) do
        EntryRow(db.scripts, i, script, false)
    end
    local addScript = UI.Button(L.current, "New script", { width = 90,
        onClick = function()
            db.scripts[#db.scripts + 1] = {
                name = "New script", enabled = false, rev = 1,
                triggerKind = "cast", triggers = "", hooks = {} }
            RefreshConfig()
            OpenEditor(db.scripts[#db.scripts], false)
        end })
    L:Row(addScript, M.BUTTON_H + 4)
    L:EndCard()

    -- ============================================================
    L:Card("Share")
    L:Desc("Every entry above has a Share button: it gives the entry as text. Import brings one in, "
        .. "switched off until you tick it.")
    local bring = UI.Button(L.current, "Import", { width = 90,
        onClick = function() OpenShare(nil) end })
    L:Row(bring, M.BUTTON_H + 4)
    L:EndCard()

    -- ============================================================
    L:Card("Hook reference")
    L:Desc("MOD hooks: Initialization (once, modTable only), Constructor "
        .. "(once per plate frame), Nameplate Added / Updated / Removed, "
        .. "Cast Start / Stop, Target Changed, Enter / Leave Combat. "
        .. "Updated ticks every 0.5s on every visible plate.")
    L:Desc("SCRIPT hooks: OnShow when the trigger starts matching on a "
        .. "plate, OnUpdate every 0.5s while it matches, OnHide when it "
        .. "stops (also when the plate's unit despawns). Triggers are a "
        .. "comma list; numbers match spell/npc ids, anything else "
        .. "matches names.")
    L:Desc("The disabled example script shows the working pattern: build "
        .. "widgets into envTable once, Show them in OnShow, Hide them "
        .. "in OnHide.")
    L:Desc("Ready-made pieces for your code, on ZNP.Effects: Glow(self, { style = \"pixel\" | \"soft\" | "
        .. "\"border\" | \"pulse\", color = { r, g, b }, size = 2 }), StopGlow(self), "
        .. "BarColor(self, r, g, b) and BarColor(self, nil), Label(self, \"KICK\", r, g, b) and "
        .. "Label(self, nil), NameColor(self, r, g, b) and NameColor(self, nil), Scale(self, 1.3) and "
        .. "Scale(self, nil), Alpha(self, 0.4) and Alpha(self, nil), Icon(self, { texture = "
        .. "\"Spell_Fire_Fireball\", size = 20, side = \"left\" | \"right\" | \"top\" | \"center\" }) and "
        .. "Icon(self, nil), Sound(8959).")
    L:EndCard()
end)
