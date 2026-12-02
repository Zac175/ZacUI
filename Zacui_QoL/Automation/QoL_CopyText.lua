-- QoL_CopyText - /copy: the text under your mouse in a box, selected,
-- ready for Ctrl+C. The game has no clipboard for addons, so "copy" means
-- "put it where the player can copy it".
-- Part of ZacUI; load order is set by the TOC.
--
-- WHAT IS TAKEN, in this order:
--   1. a tooltip that is showing (the item, spell or player you hover):
--      every line, the right-hand column after the left one;
--   2. otherwise the frame under the mouse: its own text and the texts
--      drawn on it; if it has none, its parent's, up to three steps.
-- Colour codes and inline pictures are taken out, so what you paste is
-- the words.
--
-- WAYS IN: /zui copy and /zcopy always; /copy too unless another addon
-- already has it or the tick on Quality of life > Automation is off.
-- COST: nothing until one of them is typed.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local QoL = ns.QoL
if not QoL then return end

local CP = {}
QoL.CopyText = CP

local OWN_ID = "qol_copy_text"
local STEPS = 3

local function DB()
    local q = QoL.DB()
    if type(q.copyText) ~= "table" then q.copyText = {} end
    return q.copyText
end
CP.DB = DB
local function Allowed() return not (ns.FeatureOn and not ns.FeatureOn(OWN_ID)) end
local function Hidden(v) return ns.IsSecret and ns.IsSecret(v) or false end

-- colour codes, pictures and links' wrapping out; the words stay
function CP.Clean(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    s = s:gsub("|H.-|h(.-)|h", "%1")
    s = s:gsub("|n", "\n")
    return s
end

local function Add(out, s)
    if type(s) ~= "string" or Hidden(s) then return end
    s = CP.Clean(s)
    if s:gsub("%s", "") ~= "" then out[#out + 1] = s end
end

-- a showing tooltip's lines
function CP.Tooltip(tip)
    tip = tip or GameTooltip
    if not (tip and tip.IsShown and tip:IsShown() and tip.NumLines and tip.GetName) then return nil end
    local name = tip:GetName()
    if not name then return nil end
    local out = {}
    for i = 1, tip:NumLines() or 0 do
        local l, r = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
        local lt = l and l.GetText and l:GetText()
        local rt = r and r.IsShown and r:IsShown() and r.GetText and r:GetText()
        if type(lt) == "string" and not Hidden(lt) then
            lt = CP.Clean(lt)
            if type(rt) == "string" and not Hidden(rt) and rt ~= "" then lt = lt .. "    " .. CP.Clean(rt) end
            if lt:gsub("%s", "") ~= "" then out[#out + 1] = lt end
        end
    end
    if #out == 0 then return nil end
    return table.concat(out, "\n")
end

-- the texts of one frame: its own, then the ones drawn on it
function CP.Texts(f)
    local out = {}
    if type(f) ~= "table" then return out end
    if f.GetText then
        local ok, t = pcall(f.GetText, f)
        if ok then Add(out, t) end
    end
    if f.GetRegions then
        local regions = { pcall(f.GetRegions, f) }
        for i = 2, #regions do
            local r = regions[i]
            if type(r) == "table" and r.GetObjectType and r.GetText and r:GetObjectType() == "FontString"
                and (not r.IsShown or r:IsShown()) then
                local ok, t = pcall(r.GetText, r)
                if ok then Add(out, t) end
            end
        end
    end
    return out
end

function CP.UnderMouse()
    local f
    if GetMouseFoci then
        local list = GetMouseFoci()
        f = type(list) == "table" and list[1] or nil
    elseif GetMouseFocus then
        f = GetMouseFocus()
    end
    return f
end

-- what /copy would take right now (nil: nothing to take)
function CP.Gather()
    local tip = CP.Tooltip(GameTooltip)
    if tip then return tip, "tooltip" end
    local f = CP.UnderMouse()
    for _ = 0, STEPS do
        if type(f) ~= "table" or f == UIParent or f == WorldFrame then break end
        local texts = CP.Texts(f)
        if #texts > 0 then return table.concat(texts, "\n"), "frame" end
        f = f.GetParent and f:GetParent() or nil
    end
    return nil
end

-- ============================================================
-- THE BOX
-- ============================================================
local win
local function Build()
    if win then return win end
    local UI = ns.UI
    local w = UI.Popup("ZacUI_CopyText", 520, 300, "Copy")
    win = w
    local X, D = w.pad, w.headerHeight - 42
    UI.SettingsBuild(function()
        w.note = UI.Font(w, UI.F and UI.F.SMALL or 11, { text = "Ctrl+C copies it. Escape closes.", cat = "text", key = "gray",
            width = 520 - 2 * X })
        w.note:SetPoint("TOPLEFT", X, -42 - D)
        w.box = UI.TextBox(w, { width = 520 - 2 * X, height = 170 })
        UI.PopupField(w.box)
        w.box:SetPoint("TOPLEFT", X, -66 - D)
    end)
    w:FitHeight(66 - 42 + 170 + 16)
    return w
end
CP.Window = function() return win end

function CP.Show(text)
    local w = Build()
    w.box:SetText(text or "")
    if not w:IsShown() then ns.UI.OpenWindow(w) else w:Raise() end
    local eb = w.box.editBox
    if eb then
        eb:SetFocus()
        if eb.HighlightText then eb:HighlightText() end
    end
    return w
end

function CP.Run()
    local text = CP.Gather()
    if not text then
        if ns.Print then ns.Print("Nothing with text under the mouse. Point at it (or at what shows the tooltip), then /copy.") end
        return false
    end
    CP.Show(text)
    return true
end

-- ============================================================
-- WAYS IN
-- ============================================================
ns.SlashCommands = ns.SlashCommands or {}
ns.SlashCommands.copy = function() CP.Run() end
function CP.TakesCopy() return DB().slash ~= false end
-- is /copy somebody else's
function CP.CopyTaken()
    local h = rawget(_G, "hash_SlashCmdList")
    if type(h) == "table" and h["/COPY"] ~= nil then return true end
    for i = 1, 5 do
        for name in pairs(SlashCmdList or {}) do
            if name ~= "ZACUICOPY" and rawget(_G, "SLASH_" .. name .. i) == "/copy" then return true end
        end
    end
    return false
end
if Allowed() and SlashCmdList then
    SLASH_ZACUICOPY1 = "/zcopy"
    SlashCmdList["ZACUICOPY"] = function() CP.Run() end
    -- /copy at login, once every addon has set its own commands
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        if CP.TakesCopy() and not CP.CopyTaken() then
            SLASH_ZACUICOPY2 = "/copy"
            CP.hasCopy = true
        end
    end)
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

AddTab("qol", "auto", "Automation", function(L)
    if not Allowed() then return end
    local UI = ns.UI
    local d = DB()
    L:Card("Copy text")
    L:Desc("Point at something and type /zui copy (or /zcopy): its text, or the tooltip it shows, opens in a box ready for Ctrl+C.")
    local w = UI.Checkbox(L.current, "Take /copy as well", CP.TakesCopy(), function(v)
        d.slash = (not v) and false or nil
        if ns.RefreshConfig then ns.RefreshConfig() end
    end, { tooltip = "/copy is only taken when no other addon has it. A change here counts from the next /reload." })
    L:Row(w, 17)
    L:EndCard()
end)

if ns.AddMenuKeywords then
    ns.AddMenuKeywords("qol", "copy text clipboard /copy tooltip item name select ctrl c")
end
