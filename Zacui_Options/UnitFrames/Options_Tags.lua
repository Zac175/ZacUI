-- ============================================================================
-- Zacui_Options - UnitFrames/Options_Tags.lua
-- The unit frames page's Text tab, the card "Your own pieces (Lua)": the
-- list of text pieces you wrote (Zacui_UnitFrames Elements/Tags.lua), the
-- window that writes one, ready-made ones, and Share / Import as text.
-- Options.lua's Text tab calls ns.UFTagsCard under the health text.
-- 2026-11-30, Zac: "basically anyone should be able to do anything".
-- Part of ZacUI; load order is set by the TOC.
-- ============================================================================
-- (Zacui_Options: the unit frames' own namespace, as their Kit publishes it)
local ns = _G.ZacUI and _G.ZacUI.UFKit and _G.ZacUI.UFKit._ns
if not ns then return end

local Z = _G.ZacUI
local UI = Z.UI
local M, F = UI.M, UI.F
local RefreshConfig = Z.RefreshConfig

local function Engine() return ns.Tags end

local EVERY = {
    { value = 0,   text = "Only when its text is written" },
    { value = 0.2, text = "Also 5 times a second" },
    { value = 0.5, text = "Also twice a second" },
    { value = 1,   text = "Also every second" },
    { value = 2,   text = "Also every 2 seconds" },
    { value = 5,   text = "Also every 5 seconds" },
}
local function EveryText(v)
    v = tonumber(v) or 0
    for _, item in ipairs(EVERY) do
        if item.value == v then return item.text end
    end
    return "Also every " .. v .. " seconds"
end

-- ============================================================================
-- THE PIECE WINDOW - one instance, retargeted per piece
-- ============================================================================
local editor
local function BuildEditor()
    if editor then return editor end
    local W = 660
    local e = UI.Popup("ZacUI_UFTagEditor", W, 500, "Your own text piece")
    editor = e
    local X, D = e.pad, e.headerHeight - 42
    local function Y(y) return y - D end
    local function Label(text, x, y)
        local fs = UI.Font(e, F.LABEL, { text = text, cat = "text", key = "gray" })
        fs:SetPoint("TOPLEFT", x, Y(y))
        return fs
    end
    e.st = { every = 0 }
    UI.SettingsBuild(function()
    Label("Name (letters and digits; written [name] in a format)", X, -42)
    e.nameBox = UI.EditBox(e, { width = 200 })
    e.nameBox:SetPoint("TOPLEFT", X, Y(-62))
    Label("Worked out", X + 320, -42)
    e.every = UI.Dropdown(e, { width = 290,
        items = function() return EVERY end,
        selected = function() return EveryText(e.st.every) end,
        onSelect = function(v) e.st.every = tonumber(v) or 0 end })
    e.every:SetPoint("TOPLEFT", X + 320, Y(-62))

    Label("Code (Lua): `unit` is the frame's unit, `frame` the frame. What it returns is the text.", X, -100)
    e.code = UI.TextBox(e, { width = W - 2 * X, height = 250 })
    UI.PopupField(e.code)
    e.code:SetPoint("TOPLEFT", X, Y(-120))

    e.status = UI.Font(e, F.SMALL, { text = "", cat = "text", key = "gray", width = W - 2 * X })
    e.status:SetPoint("TOPLEFT", X, Y(-380))

    local function Write()
        local entry = e.entry
        local T = Engine()
        if not (entry and T) then return false end
        local name = (e.nameBox:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local ok, why = T.NameOk(name, entry)
        if not ok then
            e.status:SetText("Not saved: " .. tostring(why) .. ".")
            return false
        end
        local code = e.code:GetText() or ""
        ok, why = T.Check(code)
        if not ok then
            e.status:SetText("Not saved: the code does not compile. " .. tostring(why))
            return false
        end
        local was = entry.name
        entry.name, entry.code, entry.every = name, code, tonumber(e.st.every) or 0
        T.Changed()
        local note = "Saved. Write [" .. name .. "] into the name's or the health text's format above to show it."
        if was and was ~= name then
            note = note .. " A format that still says [" .. was .. "] shows nothing there now."
        end
        e.status:SetText(note)
        RefreshConfig()
        return true
    end
    local save = UI.PopupButton(e, "Save", { width = 110, kind = "primary", onClick = function() Write() end })
    local try = UI.PopupButton(e, "Save and try on me", { width = 160,
        onClick = function()
            if not Write() then return end
            local text = Engine().Value(e.entry.name, "player", nil)
            e.status:SetText("For you it reads: \"" .. tostring(text) .. "\"")
        end })
    e.buttons = { try, save }
    e:LayoutButtons()
    end)
    e:FitHeight(380 - 42 + 30)
    return e
end

local function OpenEditor(entry)
    local e = BuildEditor()
    e.entry = entry
    e.st.every = tonumber(entry.every) or 0
    e.nameBox:SetText(entry.name or "")
    e.code:SetText(entry.code or "")
    e.status:SetText("")
    UI.OpenWindow(e)
    if e.every.Refresh then e.every:Refresh() end
end

-- ============================================================================
-- SHARE WINDOW
-- ============================================================================
local share
local function BuildShare()
    if share then return share end
    local w = UI.Popup("ZacUI_UFTagShare", 560, 330, "Share")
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
            w.status:SetText("Added as [" .. tostring(entry.name) .. "]. Read its code, then write it into a format.")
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
        w.note:SetText("Paste a ZacUI text piece here. It is added to your list; it shows nowhere until you write it into a format.")
        w.box:SetText("")
        w.bring:Show()
    end
    UI.OpenWindow(w)
    if entry and w.box.HighlightText then w.box:HighlightText() end
end

-- ============================================================================
-- THE CARD
-- ============================================================================
function ns.UFTagsCard(L)
    local T = Engine()
    if not T then
        L:Card("Your own pieces (Lua)")
        L:Notice("warn", "This part is new: close the game completely and start it again to load it.")
        L:EndCard()
        return
    end
    local db = T.DB()
    if not db then return end
    L:Card("Your own pieces (Lua)")
    L:Desc("A piece is a name and a few lines of Lua that give its text. Once it is here, write it into the name's "
        .. "or the health text's format above like any other piece: [name] [mine]. It is for every frame whose "
        .. "format names it. A piece with an error shows nothing and is reported once; after " .. T.STOP_AFTER
        .. " errors in a row it is left alone until the next /reload.")
    local list = db.list
    local rowW = math.min(420, L:Room())
    for i, entry in ipairs(list) do
        local row = UI.Holder(L.current)
        row:SetSize(rowW, 18)
        local del = UI.Button(row, "x", { width = 16, height = 14, size = F.SMALL,
            tooltip = "Removes this piece. A format that still names it shows nothing there.",
            onClick = function()
                table.remove(list, i)
                T.Changed()
                RefreshConfig()
            end })
        del:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
        local edit = UI.Button(row, "Edit", { width = 44, height = 14, size = F.SMALL, onClick = function() OpenEditor(entry) end })
        edit:SetPoint("RIGHT", del, "LEFT", -4, 0)
        local give = UI.Button(row, "Share", { width = 48, height = 14, size = F.SMALL,
            tooltip = "This piece as text to copy and send to someone.",
            onClick = function() OpenShare(entry) end })
        give:SetPoint("RIGHT", edit, "LEFT", -4, 0)
        local every = tonumber(entry.every) or 0
        local line = "[" .. tostring(entry.name or "?") .. "]"
        if every > 0 then line = line .. "   " .. EveryText(every):lower() end
        if not T.Has(entry.name) then line = line .. "   (its name is not usable: Edit)" end
        local fs = UI.Font(row, F.LABEL, { text = line, cat = "text", key = "white", width = rowW - 16 - 4 - 44 - 4 - 48 - 8 })
        fs:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -3)
        L:Row(row, 21)
    end
    if #list == 0 then L:Desc("None yet.") end
    local add = UI.Button(L.current, "New piece", { width = 90,
        onClick = function()
            local entry = T.Add(T.New())
            if not entry then return end
            RefreshConfig()
            OpenEditor(entry)
        end })
    L:Row(add, M.BUTTON_H + 4)
    -- ready-made ones: added as your own copy, to read and change
    local starter = UI.Dropdown(L.current, { width = 300,
        items = function()
            local items = {}
            for n, st in ipairs(T.STARTERS) do
                items[#items + 1] = { text = "[" .. st.name .. "]  " .. (st.code:match("^%-%-%s*([^\n]*)") or ""), value = n }
            end
            return items
        end,
        selected = function() return "Add a ready-made piece" end,
        onSelect = function(n)
            local st = T.STARTERS[n]
            if not st then return end
            T.Add(st)
            RefreshConfig()
        end })
    L:Row(starter, M.BUTTON_H + 6)
    local bring = UI.Button(L.current, "Import", { width = 90,
        tooltip = "Brings in a piece someone sent you as text.",
        onClick = function() OpenShare(nil) end })
    L:Row(bring, M.BUTTON_H + 4)
    L:Desc("A piece is worked out each time its text is written: the health text on every change of the unit's "
        .. "health, the name when the frame's unit changes. One that follows something else (range, a target, "
        .. "AFK) is set to be worked out on a period too. In a raid that is 40 frames each time: keep the code small.")
    L:EndCard()
end
