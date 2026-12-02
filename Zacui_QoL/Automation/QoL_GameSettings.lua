-- QoL_GameSettings - the game's own console settings in a window: every
-- one the client lists, with its value and its default, searched by name;
-- change one, put it back to its default, or PIN it - a pinned setting is
-- written again at every login, for the ones a patch or another addon
-- keeps resetting. The list as text, to keep or to hand to someone.
-- And the Spell Queue Window (how early the next spell may be pressed)
-- as a slider on its card.
-- Part of ZacUI; load order is set by the TOC.
--
-- WHAT IT IS CAREFUL ABOUT.
--   * A value is only written when you press Set, Default, Import or pin
--     it. Browsing writes nothing.
--   * The game refuses some settings in a fight, and some altogether: a
--     write is tried, read back, and the line says when it did not take.
--   * Pinned settings are written once per login, a moment after the
--     world loads, never in a fight (it waits for the fight to end), and
--     only the ones whose value differs.
--   * Only settings are listed, not the console's commands.
-- COST: nothing while its window is closed and nothing is pinned. With
-- pins: one pass at login. The list is read from the client once per
-- opening of the window.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local QoL = ns.QoL
if not QoL then return end

local GS = {}
QoL.GameSettings = GS

local OWN_ID = "qol_game_settings"
local WIN_NAME = "ZacUI_GameSettings"
local WIN_W, WIN_H, ROW_H, TOOLS_H = 640, 500, 20, 24
GS.MAX_ROWS = 200                    -- rows drawn at once (the search narrows it)
GS.QUEUE = "SpellQueueWindow"
GS.PREFIX = "ZacUISettings:"

local function DB()
    local q = QoL.DB()
    if type(q.gameSettings) ~= "table" then q.gameSettings = {} end
    return q.gameSettings
end
GS.DB = DB
local function Allowed() return not (ns.FeatureOn and not ns.FeatureOn(OWN_ID)) end
local function Hidden(v) return ns.IsSecret and ns.IsSecret(v) or false end
local function InFight() return InCombatLockdown and InCombatLockdown() and true or false end

-- ============================================================
-- READING AND WRITING
-- ============================================================
function GS.Get(name)
    local ok, v
    if C_CVar and C_CVar.GetCVar then ok, v = pcall(C_CVar.GetCVar, name)
    elseif GetCVar then ok, v = pcall(GetCVar, name) end
    if ok and v ~= nil and not Hidden(v) then return tostring(v) end
    return nil
end
function GS.Default(name)
    local ok, v
    if C_CVar and C_CVar.GetCVarDefault then ok, v = pcall(C_CVar.GetCVarDefault, name)
    elseif GetCVarDefault then ok, v = pcall(GetCVarDefault, name) end
    if ok and v ~= nil and not Hidden(v) then return tostring(v) end
    return nil
end
-- true when the setting reads back as asked
function GS.Set(name, value)
    if type(name) ~= "string" or value == nil then return false end
    value = tostring(value)
    if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, name, value)
    elseif SetCVar then pcall(SetCVar, name, value)
    else return false end
    local now = GS.Get(name)
    if now == value then return true end
    return tonumber(now) ~= nil and tonumber(now) == tonumber(value)
end

-- every setting the client lists: { name, help }, by name. Read once per
-- call (the window asks once per opening).
function GS.List()
    local raw
    if C_Console and C_Console.GetAllCommands then
        local ok, t = pcall(C_Console.GetAllCommands)
        if ok then raw = t end
    elseif ConsoleGetAllCommands then
        local ok, t = pcall(ConsoleGetAllCommands)
        if ok then raw = t end
    end
    local out = {}
    if type(raw) ~= "table" then return out end
    local CVAR = Enum and Enum.ConsoleCommandType and Enum.ConsoleCommandType.Cvar or 0
    for _, c in ipairs(raw) do
        if type(c) == "table" and type(c.command) == "string" and (c.commandType == nil or c.commandType == CVAR) then
            out[#out + 1] = { name = c.command, help = type(c.help) == "string" and c.help or "" }
        end
    end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end
function GS.CanList()
    return (C_Console and C_Console.GetAllCommands or ConsoleGetAllCommands) ~= nil
end

-- ============================================================
-- PINS (gameSettings.pinned[name] = value)
-- ============================================================
function GS.Pinned(name)
    local p = DB().pinned
    return type(p) == "table" and p[name] or nil
end
function GS.Pin(name, value)
    local d = DB()
    if value == nil then
        if type(d.pinned) == "table" then
            d.pinned[name] = nil
            if next(d.pinned) == nil then d.pinned = nil end
        end
        return
    end
    if type(d.pinned) ~= "table" then d.pinned = {} end
    d.pinned[name] = tostring(value)
end
function GS.PinCount()
    local n = 0
    for _ in pairs(type(DB().pinned) == "table" and DB().pinned or {}) do n = n + 1 end
    return n
end
-- writes every pinned setting whose value differs; returns written, refused
function GS.ApplyPins()
    local p = DB().pinned
    local done, refused = 0, 0
    if type(p) ~= "table" then return 0, 0 end
    for name, value in pairs(p) do
        local now = GS.Get(name)
        if now ~= nil and now ~= value and not (tonumber(now) and tonumber(now) == tonumber(value)) then
            if GS.Set(name, value) then done = done + 1 else refused = refused + 1 end
        end
    end
    return done, refused
end

-- ============================================================
-- AS TEXT
-- ============================================================
-- which: "pinned", or "changed" (every setting that is not at its default)
function GS.Export(which)
    local lines = {}
    if which == "pinned" then
        for name, value in pairs(type(DB().pinned) == "table" and DB().pinned or {}) do
            lines[#lines + 1] = name .. "=" .. tostring(value)
        end
    else
        for _, e in ipairs(GS.List()) do
            local v, d = GS.Get(e.name), GS.Default(e.name)
            if v ~= nil and d ~= nil and v ~= d then lines[#lines + 1] = e.name .. "=" .. v end
        end
    end
    table.sort(lines)
    return GS.PREFIX .. "\n" .. table.concat(lines, "\n")
end
-- the pairs in a text: { { name, value }, ... } (the first line may be the prefix)
function GS.Parse(text)
    local out = {}
    if type(text) ~= "string" then return out end
    for line in text:gmatch("[^\r\n]+") do
        local name, value = line:match("^%s*([%w_%.]+)%s*=%s*(.-)%s*$")
        if name and value and name ~= "" then out[#out + 1] = { name, value } end
    end
    return out
end
-- writes them; returns set, refused, unknown
function GS.Import(text)
    local set, refused, unknown = 0, 0, 0
    for _, p in ipairs(GS.Parse(text)) do
        if GS.Get(p[1]) == nil then unknown = unknown + 1
        elseif GS.Set(p[1], p[2]) then set = set + 1
        else refused = refused + 1 end
    end
    return set, refused, unknown
end

-- ============================================================
-- THE WINDOW
-- ============================================================
local win, rows = nil, {}
local all, shown = {}, {}
local query, onlyChanged, onlyPinned = "", false, false
local picked = nil                    -- the name in the editor line

local function Matches(e)
    if query ~= "" and not e.name:lower():find(query, 1, true) and not e.help:lower():find(query, 1, true) then return false end
    if onlyPinned and GS.Pinned(e.name) == nil then return false end
    if onlyChanged then
        local v, d = GS.Get(e.name), GS.Default(e.name)
        if v == nil or d == nil or v == d then return false end
    end
    return true
end
function GS.Filter()
    wipe(shown)
    local more = 0
    for _, e in ipairs(all) do
        if Matches(e) then
            if #shown < GS.MAX_ROWS then shown[#shown + 1] = e else more = more + 1 end
        end
    end
    return shown, more
end

local Refresh
local function Pick(name)
    picked = name
    if not win then return end
    win._zName:SetText(name or "")
    win._zValue:SetText(name and (GS.Get(name) or "") or "")
    local help = ""
    for _, e in ipairs(all) do if e.name == name then help = e.help break end end
    local d = name and GS.Default(name)
    win._zHelp:SetText(name and ((d and ("Default: " .. d .. ".  ") or "") .. help) or "Click a setting to change it.")
    win._zPin:SetChecked(name ~= nil and GS.Pinned(name) ~= nil)
end

local function Row(i)
    local row = rows[i]
    if row then return row end
    local UI = ns.UI
    row = CreateFrame("Button", nil, win.child)
    row:SetHeight(ROW_H)
    local hot = row:CreateTexture(nil, "BACKGROUND")
    hot._zui_own = true
    hot:SetAllPoints()
    hot:SetColorTexture(1, 1, 1, 0.05)
    hot:Hide()
    row:SetScript("OnEnter", function() hot:Show() end)
    row:SetScript("OnLeave", function() hot:Hide() end)
    UI.SettingsBuild(function()
        row._zName = UI.Font(row, UI.F.SMALL, { text = "", cat = "text", key = "white", width = 300 })
        row._zName:SetPoint("LEFT", row, "LEFT", 6, 0)
        if row._zName.SetWordWrap then row._zName:SetWordWrap(false) end
        row._zVal = UI.Font(row, UI.F.SMALL, { text = "", cat = "text", key = "white", width = 170 })
        row._zVal:SetPoint("LEFT", row, "LEFT", 314, 0)
        if row._zVal.SetWordWrap then row._zVal:SetWordWrap(false) end
        row._zMark = UI.Font(row, UI.F.SMALL, { text = "", cat = "text", key = "gray", width = 90 })
        row._zMark:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row._zMark:SetJustifyH("RIGHT")
    end)
    row:SetScript("OnClick", function(self) if self._zEntry then Pick(self._zEntry.name) end end)
    rows[i] = row
    return row
end

local function PaintRow(row, e)
    row._zEntry = e
    local v, d = GS.Get(e.name), GS.Default(e.name)
    row._zName:SetText(e.name)
    row._zVal:SetText(v or "(not readable)")
    local changed = v ~= nil and d ~= nil and v ~= d
    local pin = GS.Pinned(e.name) ~= nil
    row._zMark:SetText(pin and "pinned" or (changed and "changed" or ""))
    local c = ns.GetColor and ns.GetColor("text", (pin or changed) and "gold" or "white")
    if c then row._zVal:SetTextColor(c.r, c.g, c.b) end
end

Refresh = function()
    if not win then return end
    local list, more = GS.Filter()
    local width = math.max(200, (win:GetWidth() or WIN_W) - (win.pad - 6) - (ns.UI.M.SCROLL_W + 6))
    win.child:SetWidth(width)
    for i, e in ipairs(list) do
        local row = Row(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", win.child, "TOPLEFT", 0, -(i - 1) * ROW_H)
        row:SetWidth(width)
        PaintRow(row, e)
        row:Show()
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
        rows[i]._zEntry = nil
    end
    local h = math.max(1, #list * ROW_H)
    win.child:SetHeight(h)
    win.scroll:Recalculate(h)
    local note
    if #all == 0 then note = "This game version does not hand addons its list of settings."
    elseif #list == 0 then note = "Nothing matches."
    elseif more > 0 then note = #list .. " shown, " .. more .. " more: type more of the name."
    else note = #list .. " settings." end
    win:SetTitle("Game settings", note .. "  " .. GS.PinCount() .. " pinned.")
end
GS.Refresh = Refresh

local queued = false
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        if win and win:IsShown() then pcall(Refresh) end
    end)
end

local share
local function ShareWindow(title, text, canImport)
    local UI = ns.UI
    if not share then
        local w = UI.Popup("ZacUI_GameSettingsText", 560, 330, "Game settings as text")
        share = w
        local X, D = w.pad, w.headerHeight - 42
        UI.SettingsBuild(function()
            w.note = UI.Font(w, UI.F.SMALL, { text = "", cat = "text", key = "gray", width = 560 - 2 * X })
            w.note:SetPoint("TOPLEFT", X, -42 - D)
            w.box = UI.TextBox(w, { width = 560 - 2 * X, height = 170 })
            UI.PopupField(w.box)
            w.box:SetPoint("TOPLEFT", X, -84 - D)
            w.status = UI.Font(w, UI.F.SMALL, { text = "", cat = "text", key = "gray", width = 560 - 2 * X })
            w.status:SetPoint("TOPLEFT", X, -262 - D)
            w.bring = UI.PopupButton(w, "Import", { width = 110, kind = "primary",
                onClick = function()
                    if InFight() then w.status:SetText("In a fight: try again when it ends.") return end
                    local set, refused, unknown = GS.Import(w.box:GetText())
                    w.status:SetText(set .. " set, " .. refused .. " refused by the game, " .. unknown
                        .. " this game version does not have.")
                    Queue()
                end })
            w.buttons = { w.bring }
            w:LayoutButtons()
        end)
        w:FitHeight(262 - 42 + 24)
    end
    share.note:SetText(title)
    share.box:SetText(text or "")
    share.status:SetText("")
    share.bring:SetShown(canImport and true or false)
    if not share:IsShown() then UI.OpenWindow(share) else share:Raise() end
    return share
end
GS.ShareWindow = function() return share end

local function Build()
    if win then return win end
    local UI = ns.UI
    win = UI.Popup(WIN_NAME, WIN_W, WIN_H, "Game settings", { rule = true, size = "small", desc = " ", part = "qol" })
    local function Tool(label, w, tip, fn)
        local b = UI.SettingsBuild(UI.Button, win, label, { width = w, height = TOOLS_H, onClick = fn })
        UI.Tooltip(b, label, tip)
        return b
    end
    win._zSearch = UI.SettingsBuild(UI.EditBox, win, { width = 200, height = TOOLS_H, hint = "Search name or description",
        onChange = function(t)
            query = ((t or ""):gsub("^%s+", ""):gsub("%s+$", "")):lower()
            Queue()
        end })
    win._zChanged = UI.SettingsBuild(UI.Checkbox, win, "Changed", false, function(v) onlyChanged = v and true or false Refresh() end,
        { tooltip = "Only the settings that are not at their default." })
    win._zPinned = UI.SettingsBuild(UI.Checkbox, win, "Pinned", false, function(v) onlyPinned = v and true or false Refresh() end,
        { tooltip = "Only the settings you pinned." })
    win._zOut = Tool("As text", 70, "Every setting that is not at its default, as text to keep or hand on. "
        .. "With pins: only the pinned ones.", function()
        local which = GS.PinCount() > 0 and "pinned" or "changed"
        ShareWindow(which == "pinned" and "Your pinned settings. Ctrl+C copies them."
            or "Every setting that is not at its default. Ctrl+C copies them.", GS.Export(which), false)
    end)
    win._zIn = Tool("Import", 64, "Paste a list of name=value lines and set them all.", function()
        ShareWindow("Paste the text, then Import. Each line is name=value.", "", true)
    end)

    local scroll, child = UI.ScrollArea(win, { style = "settings" })
    if scroll.SetClipsChildren then scroll:SetClipsChildren(true) end
    win.scroll, win.child = scroll, child

    -- the editor line at the foot: name, value, Set, Default, pin; its help under it
    UI.SettingsBuild(function()
        win._zName = UI.Font(win, UI.F.SMALL, { text = "", cat = "text", key = "white", width = 230 })
        if win._zName.SetWordWrap then win._zName:SetWordWrap(false) end
        win._zHelp = UI.Font(win, UI.F.SMALL, { text = "Click a setting to change it.", cat = "text", key = "gray", width = WIN_W - 40 })
    end)
    win._zValue = UI.SettingsBuild(UI.EditBox, win, { width = 150, height = TOOLS_H, hint = "value" })
    local function Wrote(ok)
        win._zHelp:SetText(ok and "Set." or (InFight() and "The game refuses this one in a fight." or "The game did not take that value."))
        Queue()
    end
    win._zSet = Tool("Set", 50, "Write the value in the box.", function()
        if not picked then return end
        local v = win._zValue:GetText()
        local ok = GS.Set(picked, v)
        if ok and GS.Pinned(picked) ~= nil then GS.Pin(picked, GS.Get(picked)) end
        Wrote(ok)
        win._zValue:SetText(GS.Get(picked) or "")
    end)
    win._zDef = Tool("Default", 70, "Put this setting back to its default.", function()
        if not picked then return end
        local d = GS.Default(picked)
        if d == nil then return end
        local ok = GS.Set(picked, d)
        if ok and GS.Pinned(picked) ~= nil then GS.Pin(picked, GS.Get(picked)) end
        Wrote(ok)
        win._zValue:SetText(GS.Get(picked) or "")
    end)
    win._zPin = UI.SettingsBuild(UI.Checkbox, win, "Pin", false, function(v)
        if not picked then return end
        GS.Pin(picked, v and GS.Get(picked) or nil)
        Queue()
    end, { tooltip = "A pinned setting is written again with this value at every login." })

    local function Layout()
        local top = win.headerHeight
        win._zSearch:ClearAllPoints()
        win._zSearch:SetPoint("TOPLEFT", win, "TOPLEFT", win.pad, -(top + 6))
        win._zChanged:ClearAllPoints()
        win._zChanged:SetPoint("LEFT", win._zSearch, "RIGHT", 12, 0)
        win._zPinned:ClearAllPoints()
        win._zPinned:SetPoint("LEFT", win._zChanged, "RIGHT", 84, 0)
        win._zIn:ClearAllPoints()
        win._zIn:SetPoint("TOPRIGHT", win, "TOPRIGHT", -win.pad, -(top + 6))
        win._zOut:ClearAllPoints()
        win._zOut:SetPoint("RIGHT", win._zIn, "LEFT", -4, 0)
        local foot = 64
        local listTop = top + 6 + TOOLS_H + 8
        win.scroll:ClearAllPoints()
        win.scroll:SetPoint("TOPLEFT", win, "TOPLEFT", win.pad - 6, -listTop)
        win.scroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -(UI.M.SCROLL_W + 6), foot + 6)
        win.scroll.bar:ClearAllPoints()
        win.scroll.bar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -4, -listTop)
        win.scroll.bar:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -4, foot + 6)
        win._zName:ClearAllPoints()
        win._zName:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", win.pad, foot - 22)
        win._zValue:ClearAllPoints()
        win._zValue:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", win.pad + 238, foot - 28)
        win._zSet:ClearAllPoints()
        win._zSet:SetPoint("LEFT", win._zValue, "RIGHT", 6, 0)
        win._zDef:ClearAllPoints()
        win._zDef:SetPoint("LEFT", win._zSet, "RIGHT", 4, 0)
        win._zPin:ClearAllPoints()
        win._zPin:SetPoint("LEFT", win._zDef, "RIGHT", 10, 0)
        win._zHelp:ClearAllPoints()
        win._zHelp:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", win.pad, 10)
        win._zHelp:SetWidth(math.max(200, (win:GetWidth() or WIN_W) - 2 * win.pad))
    end
    win._zLayout = Layout
    win:HookScript("OnShow", function()
        all = GS.List()
        Layout()
    end)
    win:HookScript("OnHide", function()
        wipe(all)
        wipe(shown)
        picked = nil
    end)
    return win
end
function GS.Frame() return win end
function GS.RowsShown() return shown end
function GS.Picked() return picked end
GS.Pick = Pick

function GS.Open()
    Build()
    all = GS.List()
    win._zLayout()
    Pick(nil)
    Refresh()
    if win:IsShown() then win:Raise() return end
    ns.UI.OpenWindow(win)
end
function GS.Close() if win and win:IsShown() then ns.UI.CloseWindow(win) end end
function GS.Toggle()
    if win and win:IsShown() and not win._zAnim then GS.Close() else GS.Open() end
end

ns.SlashCommands = ns.SlashCommands or {}
ns.SlashCommands.cvars = function() GS.Toggle() end
ns.SlashCommands.cvar = ns.SlashCommands.cvars

-- ============================================================
-- PINS AT LOGIN
-- ============================================================
if Allowed() then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    local done = false
    local function Go()
        if done or not (QoL.enabled and DB().pinned) then return end
        if InFight() then
            f:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        done = true
        f:UnregisterAllEvents()
        local n, refused = GS.ApplyPins()
        GS.lastPins = { n, refused }
        if n > 0 and ns.Print then
            ns.Print(n .. " pinned game setting" .. (n == 1 and "" or "s") .. " put back (/zui cvars).")
        end
    end
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(2, Go) else Go() end
    end)
    GS.PinsAtLogin = Go
end

-- ============================================================
-- THE PAGE: Quality of life > Automation
-- ============================================================
local function AddTab(page, tab, label, build)
    if ns.AddPageTab then return ns.AddPageTab(page, tab, label, build) end
    ns.PageTabs = ns.PageTabs or {}
    local l = ns.PageTabs[page] or {}
    ns.PageTabs[page] = l
    l[#l + 1] = { tab = tab, label = label, build = build }
end

GS.QUEUE_DEFAULT = 400
function GS.Queue()
    local v = tonumber(GS.Get(GS.QUEUE))
    return v
end

AddTab("qol", "auto", "Automation", function(L)
    if not Allowed() then return end
    local UI = ns.UI
    L:Card("Game settings")
    L:Desc("Every console setting of the game with its value and default: search, change, put back, and pin the ones "
        .. "that keep getting reset so they are written again at each login. /zui cvars")
    local open = UI.Button(L.current, "Open the game settings", { width = 180, onClick = function() GS.Open() end,
        tooltip = "The window with every setting. " .. GS.PinCount() .. " pinned." })
    L:Row(open, 24)
    if not GS.CanList() then
        L:Desc("This game version does not hand addons its list of settings; pinned ones are still written at login.")
    end
    local q = GS.Queue()
    if q then
        local s = UI.Slider(L.current, { width = 240, min = 0, max = 400, step = 10,
            value = math.max(0, math.min(400, q)), label = "Spell queue window",
            format = function(v) return v .. " ms" end,
            onChange = function(v) GS.Set(GS.QUEUE, v) end })
        L:Row(s, 40)
        L:Desc("How long before a cast or the global cooldown ends the next spell may be pressed and still go off. "
            .. "The game's own setting (SpellQueueWindow); its default is 400.")
    end
    L:EndCard()
end)

if ns.AddMenuKeywords then
    ns.AddMenuKeywords("qol", "cvar cvars console variables game settings browser pin spell queue window SpellQueueWindow advanced")
end
