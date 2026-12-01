-- Config_PagesNPLists - the nameplates page's "NPCs & casts" tab: the list
-- of creatures (bar colour, the name its plate shows, its size, hidden) and
-- the list of casts (cast bar colour, the name the bar shows, a sound),
-- each with its small window, and both lists as text (NP_Lists).
-- The two colour lists stood on the Look tab ("NPC colours", "Cast
-- alerts"); what they saved is read here unchanged.
-- 2026-11-30, Zac: "basically anyone should be able to do anything".
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
-- Zacui_Nameplates is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end
-- (Zacui_Options: this page only where its part is loaded)
if not ns.Nameplates then return end

local Print = ns.Print
local RefreshConfig = ns.RefreshConfig
local UI = ns.UI
local M, F = UI.M, UI.F

local function Lists() return ns.Nameplates.Lists end
local function NPRefresh()
    local NP = ns.Nameplates
    if NP and NP.RefreshAll then NP.RefreshAll() end
end

-- ============================================================
-- THE NPC WINDOW - one instance, retargeted per creature
-- ============================================================
local npcWin
local function BuildNpc()
    if npcWin then return npcWin end
    local W = 420
    local e = UI.Popup("ZacUI_NPNpcEditor", W, 300, "This creature's plate")
    npcWin = e
    local X, D = e.pad, e.headerHeight - 42
    local function Y(y) return y - D end
    e.st = { scale = 100, hide = false }
    UI.SettingsBuild(function()
    e.who = UI.Font(e, F.LABEL, { text = "", cat = "text", key = "white", width = W - 2 * X })
    e.who:SetPoint("TOPLEFT", X, Y(-42))
    local l1 = UI.Font(e, F.LABEL, { text = "The name its plate shows (empty: its own)", cat = "text", key = "gray" })
    l1:SetPoint("TOPLEFT", X, Y(-70))
    e.nameBox = UI.EditBox(e, { width = 260 })
    e.nameBox:SetPoint("TOPLEFT", X, Y(-90))
    e.sizeSlider = UI.Slider(e, { width = 280, min = 50, max = 200, step = 5, label = "Size of its plate", value = 100,
        format = function(v) return v .. "%" end,
        onChange = function(v) e.st.scale = v end })
    e.sizeSlider:SetPoint("TOPLEFT", X, Y(-128))
    e.hide = UI.Checkbox(e, "Hide its plate (it can still be clicked where it would be)", false,
        function(v) e.st.hide = v and true or false end, { width = W - 2 * X })
    e.hide:SetPoint("TOPLEFT", X, Y(-178))
    e.status = UI.Font(e, F.SMALL, { text = "", cat = "text", key = "gray", width = W - 2 * X })
    e.status:SetPoint("TOPLEFT", X, Y(-206))
    local save = UI.PopupButton(e, "Save and apply", { width = 140, kind = "primary",
        onClick = function()
            local L, id = Lists(), e.id
            if not (L and id) then return end
            L.NpcSet(id, "name", e.nameBox:GetText())
            L.NpcSet(id, "scale", (tonumber(e.st.scale) or 100) / 100)
            L.NpcSet(id, "hide", e.st.hide)
            NPRefresh()
            e.status:SetText("Saved and live.")
            RefreshConfig()
        end })
    e.buttons = { save }
    e:LayoutButtons()
    end)
    e:FitHeight(206 - 42 + 26)
    return e
end
local function OpenNpc(id)
    local L = Lists()
    local e = BuildNpc()
    e.id = id
    local rec = L.Npc(id) or {}
    e.who:SetText((L.NpcName(id) or "Not seen yet") .. "  |cff888888(" .. id .. ")|r")
    e.nameBox:SetText(rec.name or "")
    e.st.scale = math.floor((tonumber(rec.scale) or 1) * 100 + 0.5)
    e.st.hide = rec.hide and true or false
    if e.sizeSlider._zSetQuiet then e.sizeSlider._zSetQuiet(e.st.scale) end
    e.hide:SetChecked(e.st.hide)
    e.status:SetText("")
    UI.OpenWindow(e)
end

-- ============================================================
-- THE CAST WINDOW
-- ============================================================
local castWin
local function BuildCast()
    if castWin then return castWin end
    local W = 420
    local e = UI.Popup("ZacUI_NPCastEditor", W, 280, "This cast's bar")
    castWin = e
    local X, D = e.pad, e.headerHeight - 42
    local function Y(y) return y - D end
    e.st = {}
    UI.SettingsBuild(function()
    e.who = UI.Font(e, F.LABEL, { text = "", cat = "text", key = "white", width = W - 2 * X })
    e.who:SetPoint("TOPLEFT", X, Y(-42))
    local l1 = UI.Font(e, F.LABEL, { text = "The name the cast bar shows (empty: the spell's own)", cat = "text", key = "gray" })
    l1:SetPoint("TOPLEFT", X, Y(-70))
    e.nameBox = UI.EditBox(e, { width = 260, hint = "KICK THIS" })
    e.nameBox:SetPoint("TOPLEFT", X, Y(-90))
    -- (ZacUI's own sound picker: the game's sounds, every shared media sound, yours among them)
    e.sound = UI.SoundPicker(e, { width = 280, label = "A sound as the cast starts", defaultLabel = "No sound",
        get = function()
            local v = e.st.sound
            if v == nil or v == "" or v == "none" then return nil end
            return v
        end,
        set = function(v) e.st.sound = (v ~= nil and v ~= "none") and v or nil end })
    e.sound:SetPoint("TOPLEFT", X, Y(-128))
    e.status = UI.Font(e, F.SMALL, { text = "", cat = "text", key = "gray", width = W - 2 * X })
    e.status:SetPoint("TOPLEFT", X, Y(-186))
    local save = UI.PopupButton(e, "Save and apply", { width = 140, kind = "primary",
        onClick = function()
            local L, key = Lists(), e.key
            if not (L and key ~= nil) then return end
            L.CastSet(key, "name", e.nameBox:GetText())
            L.CastSet(key, "sound", e.st.sound)
            NPRefresh()
            e.status:SetText("Saved and live.")
            RefreshConfig()
        end })
    e.buttons = { save }
    e:LayoutButtons()
    end)
    e:FitHeight(186 - 42 + 26)
    return e
end
local function OpenCast(key)
    local L = Lists()
    local e = BuildCast()
    e.key = key
    local rec = L.CastMore(type(key) == "number" and key or nil, type(key) == "string" and key or nil) or {}
    e.who:SetText(L.CastLabel(key))
    e.nameBox:SetText(rec.name or "")
    e.st.sound = rec.sound
    e.status:SetText("")
    UI.OpenWindow(e)
    if e.sound.Refresh then e.sound:Refresh() end
end

-- ============================================================
-- THE TEXT WINDOW - a list to copy, or text to bring in
-- ============================================================
local share
local function BuildShare()
    if share then return share end
    local w = UI.Popup("ZacUI_NPListShare", 560, 330, "As text")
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
            local kind, n = Lists().Import(w.box:GetText())
            if not kind then
                w.status:SetText(tostring(n))
                return
            end
            w.status:SetText("Added " .. n .. (kind == "npcs" and " to your NPCs." or " to your casts."))
            NPRefresh()
            RefreshConfig()
        end })
    w.buttons = { w.bring }
    w:LayoutButtons()
    end)
    w:FitHeight(262 - 42 + 24)
    return w
end
-- kind: "npcs" | "casts" to give that list; nil to bring one in
local function OpenShare(kind)
    local w = BuildShare()
    w.status:SetText("")
    if kind then
        local text = Lists().Share(kind)
        w.note:SetText(text and "Copy all of this text (Ctrl+A, Ctrl+C) and send it. Whoever gets it pastes it under Import on this tab."
            or "This list is empty: there is nothing to give yet.")
        w.box:SetText(text or "")
        w.bring:Hide()
    else
        w.note:SetText("Paste a list of NPCs or of casts from ZacUI here. What it holds is added to yours; an entry you "
            .. "already have is replaced by theirs.")
        w.box:SetText("")
        w.bring:Show()
    end
    UI.OpenWindow(w)
    if kind and w.box.HighlightText then w.box:HighlightText() end
end

-- ============================================================
-- THE TAB
-- ============================================================
local ROW_W = 440
local function Row(L, o)
    local rowW = math.min(ROW_W, L:Room())
    local row = UI.Holder(L.current)
    row:SetSize(rowW, 16)
    local del = UI.Button(row, "x", { width = 16, height = 14, size = F.SMALL, tooltip = "Takes it out of the list.",
        onClick = o.remove })
    del:SetPoint("RIGHT")
    local edit = UI.Button(row, "Edit", { width = 44, height = 14, size = F.SMALL, tooltip = o.editTip, onClick = o.edit })
    edit:SetPoint("RIGHT", del, "LEFT", -4, 0)
    -- (a colour that is nothing until picked: the small x beside it takes it off again)
    local sw = UI.ColorPicker(row, { label = o.label, alpha = false,
        get = o.colorGet, set = o.colorSet, default = o.colorDefault, reset = true,
        resetTip = "No colour of its own" })
    sw:SetPoint("LEFT")
    L:Row(row, 19)
end

function ns.Nameplates.ListsTab(L)
    local Li = Lists()
    if not Li then
        L:Notice("warn", "This part is new: close the game completely and start it again to load it.")
        return
    end
    local d = ns.Nameplates.DB()

    -- ------------------------------------------------------------ NPCs
    L:Card("NPCs")
    L:Desc("One creature at a time: its own bar colour (the swatch), and under Edit the name its plate shows, its "
        .. "size, and whether it is hidden. A creature's name fills in the first time its plate is seen.")
    local ids = Li.NpcIds()
    -- (a colour for a creature this game has never shown, with nothing else set: counted in
    -- one line below, not a row each - ZacUI comes with hundreds of them)
    local dormant, rows = 0, 0
    for _, id in ipairs(ids) do
        if Li.NpcDormant(id) then
            dormant = dormant + 1
        else
            rows = rows + 1
            local known = Li.NpcName(id)
            local sum = Li.NpcSummary(id)
            local rec = Li.Npc(id)
            local label = ("%s  |cff888888(%d)|r"):format(known or "Not seen yet", id)
            if rec then label = label .. "  |cff888888" .. sum:gsub("its own colour,? ?", "") .. "|r" end
            Row(L, { label = label, editTip = "The name its plate shows, its size, hidden or not.",
                colorGet = function() return d.npcColors[id] end,
                colorSet = function(r, g, b)
                    if r == nil then Li.NpcColor(id, false) else Li.NpcColor(id, r, g, b) end
                    -- (still listed with its colour taken off)
                    Li.NpcAdd(id)
                    NPRefresh()
                end,
                colorDefault = { 0.5, 0.5, 0.5 },
                edit = function() OpenNpc(id) end,
                remove = function()
                    Li.NpcRemove(id)
                    NPRefresh()
                    RefreshConfig()
                end })
        end
    end
    if rows == 0 then L:Desc("None yet.") end
    if dormant > 0 then
        L:Desc("...plus " .. dormant .. " with a colour whose creature has not been seen on this game yet. Each gets "
            .. "its row the first time its plate appears.")
    end
    local addTarget = UI.Button(L.current, "Add current target", { width = 130,
        tooltip = "Adds the creature you are targeting. Then click its swatch for a colour, or Edit for the rest.",
        onClick = function()
            local NP = ns.Nameplates
            local id = NP.NpcIdFromUnit and NP.NpcIdFromUnit("target")
            if not id then
                Print("target something first (a creature, not a player).")
                return
            end
            Li.NpcAdd(id, NP.SafeName and NP.SafeName("target") or nil)
            RefreshConfig()
        end })
    local purge = UI.Button(L.current, "Drop unseen entries", { width = 140,
        tooltip = "Removes every entry whose creature has never been seen on this game, the ones counted above included.",
        onClick = function()
            local dropped = 0
            for _, id in ipairs(Li.NpcIds()) do
                if not Li.NpcName(id) then
                    Li.NpcRemove(id)
                    dropped = dropped + 1
                end
            end
            Print(dropped .. " unseen NPCs removed from the list.")
            NPRefresh()
            RefreshConfig()
        end })
    L:Flow({ addTarget, purge }, 8, 4)
    local npcAdd = UI.Holder(L.current)
    npcAdd:SetSize(320, M.BUTTON_H)
    local nb = UI.EditBox(npcAdd, { width = 110, hint = "NPC id" })
    nb:SetPoint("LEFT")
    local nAdd = UI.Button(npcAdd, "Add", { width = 60,
        tooltip = "Adds a creature by its id, for one you cannot target right now.",
        onClick = function()
            local id, why = Li.NpcAdd(nb.GetText and nb:GetText() or "")
            if not id then
                Print(tostring(why) .. ".")
                return
            end
            RefreshConfig()
        end })
    nAdd:SetPoint("LEFT", nb, "RIGHT", 8, 0)
    L:Row(npcAdd, M.BUTTON_H + 4)
    L:EndCard()

    -- ------------------------------------------------------------ casts
    L:Card("Casts")
    L:Desc("One spell at a time: its own cast bar colour (the swatch), and under Edit the name the bar shows and a "
        .. "sound as the cast starts. Add a spell by its name to cover every rank of it, or by its id for that one.")
    local keys = Li.CastKeys()
    for _, key in ipairs(keys) do
        local label = Li.CastLabel(key)
        local rec = d.castMore and d.castMore[key]
        if rec then label = label .. "  |cff888888" .. Li.CastSummary(key):gsub("its own colour,? ?", "") .. "|r" end
        Row(L, { label = label, editTip = "The name the cast bar shows, and a sound as the cast starts.",
            colorGet = function() return d.castAlerts[key] end,
            colorSet = function(r, g, b)
                if r == nil then Li.CastColor(key, false) else Li.CastColor(key, r, g, b) end
                Li.CastAdd(key)
                NPRefresh()
            end,
            colorDefault = { 1, 0.1, 0.1 },
            edit = function() OpenCast(key) end,
            remove = function()
                Li.CastRemove(key)
                NPRefresh()
                RefreshConfig()
            end })
    end
    if #keys == 0 then L:Desc("None yet.") end
    local castAdd = UI.Holder(L.current)
    castAdd:SetSize(360, M.BUTTON_H)
    local eb = UI.EditBox(castAdd, { width = 200, hint = "spell name or spell id" })
    eb:SetPoint("LEFT")
    local addBtn = UI.Button(castAdd, "Add", { width = 60,
        onClick = function()
            local key, why = Li.CastAdd(eb.GetText and eb:GetText() or "")
            if key == nil then
                Print(tostring(why) .. ".")
                return
            end
            RefreshConfig()
        end })
    addBtn:SetPoint("LEFT", eb, "RIGHT", 8, 0)
    L:Row(castAdd, M.BUTTON_H + 4)
    L:EndCard()

    -- ------------------------------------------------------------ as text
    L:Card("Share")
    L:Desc("Either list as text to send to someone, and Import to bring one in. An imported list is added to yours.")
    local giveN = UI.Button(L.current, "My NPCs as text", { width = 130, onClick = function() OpenShare("npcs") end })
    local giveC = UI.Button(L.current, "My casts as text", { width = 130, onClick = function() OpenShare("casts") end })
    local bring = UI.Button(L.current, "Import", { width = 90, onClick = function() OpenShare(nil) end })
    L:Flow({ giveN, giveC, bring }, 8, 4)
    L:Desc("For more than a list can say (a glow, a word over the plate, several things at once) there are the "
        .. "effects on the Scripts tab: \"An NPC\" and \"A cast\" are two of their whens.")
    L:EndCard()
end
