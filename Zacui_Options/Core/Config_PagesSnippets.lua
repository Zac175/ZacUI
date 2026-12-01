-- Config_PagesSnippets - the "Custom Lua" page: your own snippets
-- (Core_Snippets), each run at login or on the game's events, with an
-- editor window and Share / Import as text.
-- 2026-11-30, Zac: "basically anyone should be able to do anything".
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local RefreshConfig = ns.RefreshConfig
local RegisterPage = ns.RegisterPage
local UI = ns.UI
local M, F = UI.M, UI.F

local function Engine() return ns.Snippets end

local WHEN = { { value = "login", text = "Once, at login" }, { value = "event", text = "Each time one of these events fires" } }

-- ============================================================
-- EDITOR WINDOW - one instance, retargeted per snippet
-- ============================================================
local editor
local function BuildEditor()
    if editor then return editor end
    local W = 700
    local e = UI.Popup("ZacUI_SnippetEditor", W, 520, "Custom Lua")
    editor = e
    local X, D = e.pad, e.headerHeight - 42
    local function Y(y) return y - D end
    local function Label(text, x, y)
        local fs = UI.Font(e, F.LABEL, { text = text, cat = "text", key = "gray" })
        fs:SetPoint("TOPLEFT", x, Y(y))
        return fs
    end
    e.st = { when = "login" }
    UI.SettingsBuild(function()
    Label("Name", X, -42)
    e.nameBox = UI.EditBox(e, { width = 260 })
    e.nameBox:SetPoint("TOPLEFT", X, Y(-62))
    Label("Runs", X + 280, -42)
    e.when = UI.Dropdown(e, { width = 300,
        items = function() return WHEN end,
        selected = function() return e.st.when == "event" and WHEN[2].text or WHEN[1].text end,
        onSelect = function(v)
            e.st.when = v
            e.eventsBox:SetShown(v == "event")
            e.eventsLabel:SetShown(v == "event")
        end })
    e.when:SetPoint("TOPLEFT", X + 280, Y(-62))

    e.eventsLabel = Label("Events, with commas between (the code gets `event` and the event's own values as `...`)", X, -100)
    e.eventsBox = UI.EditBox(e, { width = W - 2 * X, hint = "PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED" })
    e.eventsBox:SetPoint("TOPLEFT", X, Y(-120))

    Label("Code (Lua). ZacUI is the addon's own table.", X, -158)
    e.code = UI.TextBox(e, { width = W - 2 * X, height = 250 })
    UI.PopupField(e.code)
    e.code:SetPoint("TOPLEFT", X, Y(-178))

    e.status = UI.Font(e, F.SMALL, { text = "", cat = "text", key = "gray", width = W - 2 * X })
    e.status:SetPoint("TOPLEFT", X, Y(-438))

    local function Write()
        local entry = e.entry
        if not entry then return false end
        local code = e.code:GetText() or ""
        local ok, why = Engine().Check(code)
        if not ok then
            e.status:SetText("Not saved: the code does not compile. " .. tostring(why))
            return false
        end
        entry.name = e.nameBox:GetText()
        entry.when = e.st.when == "event" and "event" or "login"
        entry.events = entry.when == "event" and e.eventsBox:GetText() or ""
        entry.code = code
        local unknown = Engine().Apply()
        local note = "Saved."
        if entry.when == "event" and #Engine().Events(entry.events) == 0 then
            note = "Saved, but it names no event, so it never runs."
        elseif #unknown > 0 then
            note = "Saved. The game does not know: " .. table.concat(unknown, ", ") .. "."
        elseif not entry.enabled then
            note = "Saved. It is switched off: tick it in the list to let it run."
        end
        e.status:SetText(note)
        RefreshConfig()
        return true
    end
    local save = UI.PopupButton(e, "Save", { width = 110, kind = "primary", onClick = function() Write() end })
    local run = UI.PopupButton(e, "Save and run now", { width = 150,
        onClick = function()
            if not Write() then return end
            local ok, why = Engine().Run(e.entry, "MANUAL")
            e.status:SetText(ok and "Ran without an error." or ("It stopped with an error: " .. tostring(why)))
        end })
    e.buttons = { run, save }
    e:LayoutButtons()
    end)
    e:FitHeight(438 - 42 + 30)
    return e
end

local function OpenEditor(entry)
    local e = BuildEditor()
    e.entry = entry
    e.st.when = entry.when == "event" and "event" or "login"
    e.nameBox:SetText(entry.name or "")
    e.eventsBox:SetText(entry.events or "")
    e.eventsBox:SetShown(e.st.when == "event")
    e.eventsLabel:SetShown(e.st.when == "event")
    e.code:SetText(entry.code or "")
    e.status:SetText("")
    UI.OpenWindow(e)
    if e.when.Refresh then e.when:Refresh() end
end

-- ============================================================
-- SHARE WINDOW
-- ============================================================
local share
local function BuildShare()
    if share then return share end
    local w = UI.Popup("ZacUI_SnippetShare", 560, 330, "Share")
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
            w.status:SetText("Added '" .. tostring(entry.name) .. "', switched off. Read its code, then tick it.")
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
        w.note:SetText("Copy all of this text (Ctrl+A, Ctrl+C) and send it. Whoever gets it pastes it under Import on this page.")
        w.box:SetText(Engine().Share(entry) or "")
        w.bring:Hide()
    else
        w.note:SetText("Paste a ZacUI snippet here. It is added switched off: someone else's code runs only once you have read it and ticked it.")
        w.box:SetText("")
        w.bring:Show()
    end
    UI.OpenWindow(w)
    if entry and w.box.HighlightText then w.box:HighlightText() end
end

-- ============================================================
-- PAGE
-- ============================================================
RegisterPage("Snippets", function(L)
    L:Header("Custom Lua",
        "A few lines of your own Lua, run by ZacUI: once at login, or each time one of the game's events fires.")
    local S = Engine()
    if not S then
        L:Notice("warn", "This part is new: close the game completely and start it again to load it.")
        return
    end
    L:Card("Your snippets")
    L:Desc("For the things no setting covers. A snippet with an error is reported once and never breaks the rest of "
        .. "the UI; after " .. S.STOP_AFTER .. " errors in a row it is left alone until the next /reload. Only run code "
        .. "you have read: a snippet can do anything an addon can.")
    local list = S.List()
    local rowW = math.min(460, L:Room())
    for i, entry in ipairs(list) do
        local row = UI.Holder(L.current)
        row:SetSize(rowW, 18)
        local del = UI.Button(row, "x", { width = 16, height = 14, size = F.SMALL,
            onClick = function()
                table.remove(list, i)
                S.Apply()
                RefreshConfig()
            end })
        del:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
        local edit = UI.Button(row, "Edit", { width = 44, height = 14, size = F.SMALL, onClick = function() OpenEditor(entry) end })
        edit:SetPoint("RIGHT", del, "LEFT", -4, 0)
        local give = UI.Button(row, "Share", { width = 48, height = 14, size = F.SMALL,
            tooltip = "This snippet as text to copy and send to someone.",
            onClick = function() OpenShare(entry) end })
        give:SetPoint("RIGHT", edit, "LEFT", -4, 0)
        local when = entry.when == "event" and ("on " .. table.concat(S.Events(entry.events), ", ")) or "at login"
        local cb = UI.Checkbox(row, tostring(entry.name or "?") .. "  (" .. when .. ")", entry.enabled and true or false,
            function(v)
                entry.enabled = v and true or false
                S.Apply()
                -- (ticked after login: an "at login" snippet runs now, once)
                if v and entry.when ~= "event" and S.LoggedIn() then S.Run(entry, "LOGIN") end
            end, { width = rowW - 16 - 4 - 44 - 4 - 48 - 8 })
        cb:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        row:SetHeight(math.max(18, (cb:GetHeight() or 14) + 4))
        L:Row(row, 21 + (cb._zExtraH or 0))
    end
    if #list == 0 then L:Desc("None yet.") end
    local add = UI.Button(L.current, "New snippet", { width = 100,
        onClick = function()
            list[#list + 1] = S.New()
            RefreshConfig()
            OpenEditor(list[#list])
        end })
    L:Row(add, M.BUTTON_H + 4)
    L:EndCard()

    L:Card("Share")
    L:Desc("Every snippet has a Share button: it gives the snippet as text. Import brings one in, switched off until "
        .. "you tick it.")
    local bring = UI.Button(L.current, "Import", { width = 90, onClick = function() OpenShare(nil) end })
    L:Row(bring, M.BUTTON_H + 4)
    L:EndCard()

    L:Card("Writing one")
    L:Desc("The code is the inside of a function. At login it simply runs. On an event it runs with `event` (the "
        .. "event's name) and `...` (the event's own values). ZacUI is the addon's table: ZacUI.Print(\"text\") writes "
        .. "to chat, ZacUI.PlaySoundRef(\"ui:Pop\") plays one of ZacUI's sounds, ZacUI.Nameplates.Effects and the unit "
        .. "frames' effects are the same pieces the Effects lists use.")
    L:Desc("Mind the busy events: UNIT_AURA and COMBAT_LOG_EVENT_UNFILTERED fire many times a second in a raid, and "
        .. "your code runs every time.")
    L:EndCard()
end)
