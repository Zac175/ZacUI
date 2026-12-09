-- HUD_IconRows - rows of icons you make yourself (2026-12-07, the
-- EllesmereUI comparison: "do all of it"). Up to three rows per class,
-- each with a name of its own and the spells, items, buffs on you and
-- debuffs of yours on the target you put on it, in your order; its own
-- spot in Edit Mode, icon size, spacing, how it grows, when it shows.
-- Every class, the warrior HUD's included: a row is a piece of its own,
-- drawn with the HUD's icons, not a part of one HUD.
-- Part of ZacUI; load order is set by the TOC (after HUD_Shared and the
-- warrior widgets).
--
-- SAVED (ZacUIDB.hud.iconRows[CLASS] - inside the "hud" profile section):
--   { r1 = ROW, r2 = ROW, r3 = ROW }      the slot is the Edit Mode box
--   ROW = { name, on, entries = { { kind, id, name } }, size, spacing,
--           perLine, grow, cdWhen, auraMissing, visibility }
--     kind      "spell" (its cooldown) | "item" (count and cooldown) |
--               "buff" (on you) | "debuff" (yours, on the target)
--     cdWhen    spells and items: "always" (nil) | "cooldown" (only while
--               cooling down) | "ready" (only while ready)
--     auraMissing  buffs and debuffs: "hide" (nil) | "grey" (greyed in
--               place while not up)
-- Nothing is saved, made or run until a row is added on its page.
--
-- THE WORK: one 0.2 s ticker while a row of this class is shown. Events
-- only set flags (bags, target, the target's auras).

local ns = _G.ZacUI
if not ns or not ns.HUD then return end   -- (the HUD part stands down on this game version)
local HUD = ns.HUD
local UI = ns.UI

local type, pairs, ipairs, tonumber, tostring = type, pairs, ipairs, tonumber, tostring
local math_max = math.max
local wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end

local IR = {}
HUD.IconRows = IR
ns.IconRows = IR

local MAX = 3
IR.MAX = MAX
local GCD_MAX = 1.51
local STRATA = "MEDIUM"
local DEF = { size = 30, spacing = 4, perLine = 0, grow = "CENTER" }
IR.DEF = DEF
local KINDS = {
    { value = "spell", text = "Spell cooldown" },
    { value = "item", text = "Item (count and cooldown)" },
    { value = "buff", text = "Buff on you" },
    { value = "debuff", text = "Your debuff on the target" },
}
IR.KINDS = KINDS
local KIND_WORD = { spell = "spell", item = "item", buff = "buff", debuff = "debuff" }
local function Code(cat, key) return "|cff" .. ns.Hex(ns.GetColor(cat, key)) end

local function Class()
    local _, c = UnitClass("player")
    return c or "NONE"
end

local Secret = ns.IsSecret

-- ============================================================
-- SETTINGS
-- ============================================================
local function Rows(make)
    if type(ZacUIDB) ~= "table" then return nil end
    local hud = ZacUIDB.hud
    if type(hud) ~= "table" then
        if not make then return nil end
        hud = {}
        ZacUIDB.hud = hud
    end
    local all = hud.iconRows
    if type(all) ~= "table" then
        if not make then return nil end
        all = {}
        hud.iconRows = all
    end
    local mine = all[Class()]
    if type(mine) ~= "table" then
        if not make then return nil end
        mine = {}
        all[Class()] = mine
    end
    return mine
end

local function KeyOf(slot) return "r" .. slot end

function IR.Row(slot)
    local r = Rows(false)
    local row = r and r[KeyOf(slot)]
    return type(row) == "table" and row or nil
end

function IR.Val(row, k)
    local v = row and row[k]
    if v == nil then return DEF[k] end
    return v
end
local Val = IR.Val

function IR.Slots()
    local out = {}
    for s = 1, MAX do if IR.Row(s) then out[#out + 1] = s end end
    return out
end

function IR.NameOf(slot)
    local r = IR.Row(slot)
    local n = r and type(r.name) == "string" and r.name ~= "" and r.name
    return n or ("Icon row " .. slot)
end

function IR.MoverKey(slot) return "hudrow_" .. Class():lower() .. slot end

-- What was typed, as an entry { kind, id, name }, or nil and why not.
function IR.Resolve(kind, text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, "Type a name or an id first." end
    local num = tonumber(text)
    if kind == "item" then
        local name, link = GetItemInfo(num or text)
        if Secret(name) then name = nil end
        local id = num or (type(link) == "string" and tonumber(link:match("item:(%d+)"))) or nil
        if not id then return nil, "No item by that name is known here yet. Type its id instead." end
        return { kind = "item", id = id, name = name or ("Item " .. id) }
    end
    if num then
        local name = HUD.GetSpellInfo(num)
        if not name or Secret(name) then return nil, "No spell has that id on this game version." end
        return { kind = kind, id = num, name = name }
    end
    local name, _, _, _, _, _, id = HUD.GetSpellInfo(text)
    if name and not Secret(name) and type(id) == "number" then return { kind = kind, id = id, name = name } end
    if kind == "spell" then return nil, "That spell is not in your spellbook. Type its id instead." end
    -- a buff or a debuff is found by its name: the name alone will do
    return { kind = kind, name = text }
end

-- ============================================================
-- STATE (read on the tick)
-- ============================================================
local built = {}            -- slot -> holder frame
local registered = {}       -- mover key -> true
local ticker
local dirty = { bags = true, target = true }
local counts = {}           -- item id -> count
local buffs = {}            -- lower name -> aura entry (this tick)
local debuffs = {}          -- lower name -> { icon, count, duration, expirationTime }
local itemCD = HUD.NewItemCDTracker()

local function W() return ns.WarriorHUD.Widgets end

local function SpellName(e)
    if e.id then
        local n = HUD.GetSpellInfo(e.id)
        if n and not Secret(n) then return n end
    end
    return e.name
end

local function SpellIcon(e)
    if e.id then
        local _, _, tex = HUD.GetSpellInfo(e.id)
        if tex and not Secret(tex) then return tex end
    end
    return nil
end

local function ScanBuffs()
    wipe(buffs)
    local list = ns.PlayerAuras.Buffs()
    for i = 1, #list do
        local a = list[i]
        if a and type(a.name) == "string" and not Secret(a.name) then buffs[a.name:lower()] = a end
    end
end

local function ScanDebuffs()
    wipe(debuffs)
    if not UnitExists("target") then return end
    for i = 1, 40 do
        local name, icon, count, _, duration, expirationTime, source = HUD.UnitAura("target", i, "HARMFUL")
        if not name then break end
        if source == "player" and not Secret(name) then
            local d = debuffs[name:lower()] or {}
            d.icon, d.count, d.duration, d.expirationTime = icon, count, duration, expirationTime
            debuffs[name:lower()] = d
        end
    end
end

local function ScanCounts()
    wipe(counts)
    for _, f in pairs(built) do
        for _, e in ipairs(f.row and f.row.entries or {}) do
            if e.kind == "item" and e.id and counts[e.id] == nil then
                counts[e.id] = HUD.GetItemCount(e.id) or 0
            end
        end
    end
end

-- one icon from its entry: shown or not, and how
local function UpdateIcon(icon, e, row)
    if e.kind == "spell" then
        local name = SpellName(e)
        local known = name and HUD.GetSpellInfo(name)
        if not known then return false end
        icon:SetIconTexture(SpellIcon(e) or 134400)
        local start, duration = 0, 0
        local s, d = HUD.GetSpellCooldown(name)
        if not Secret(s) and not Secret(d) then start, duration = s or 0, d or 0 end
        local cooling = duration > GCD_MAX
        local when = Val(row, "cdWhen") or "always"
        if (when == "cooldown" and not cooling) or (when == "ready" and cooling) then return false end
        icon:SetSwipe(start, duration)
        local _, np = HUD.IsUsableSpell(name)
        local noPower = np and true or false
        icon:SetDesat(cooling or noPower)
        icon:SetIconColor(1, 1, 1, 1)
        icon._left = cooling and (start + duration) or nil
        icon:SetText("s", "")
        icon.state = (noPower and "nopower") or (cooling and "cooldown") or "ready"
        return true
    elseif e.kind == "item" then
        local n = counts[e.id] or 0
        if n <= 0 then return false end
        icon:SetIconTexture(HUD.GetItemIcon(e.id) or 134400)
        local start, duration = itemCD.Get(e.id)
        local cooling = duration > GCD_MAX
        local when = Val(row, "cdWhen") or "always"
        if (when == "cooldown" and not cooling) or (when == "ready" and cooling) then return false end
        icon:SetSwipe(start, duration)
        icon:SetDesat(cooling)
        icon:SetIconColor(1, 1, 1, 1)
        icon._left = cooling and (start + duration) or nil
        icon:SetText("s", n > 1 and tostring(n) or "")
        icon.state = cooling and "cooldown" or "ready"
        return true
    end
    -- a buff on you or a debuff of yours on the target, by name
    local name = SpellName(e)
    local a = name and ((e.kind == "buff") and buffs or debuffs)[name:lower()]
    if a then
        icon:SetIconTexture(a.icon or SpellIcon(e) or 134400)
        local dur, exp = a.duration, a.expirationTime
        if Secret(dur) or Secret(exp) then dur, exp = 0, 0 end
        if (dur or 0) > 0 and (exp or 0) > 0 then
            icon:SetSwipe(exp - dur, dur)
            icon._left = exp
        else
            icon:ClearSwipe()
            icon._left = nil
        end
        icon:SetDesat(false)
        icon:SetIconColor(1, 1, 1, 1)
        local c = a.count or a.applications
        icon:SetText("s", (not Secret(c) and (c or 0) > 1) and tostring(c) or "")
        icon.state = "active"
        return true
    end
    if Val(row, "auraMissing") == "grey" then
        icon:SetIconTexture(SpellIcon(e) or 134400)
        icon:ClearSwipe()
        icon:SetDesat(true)
        icon:SetIconColor(1, 1, 1, 0.6)
        icon._left = nil
        icon:SetText("s", "")
        icon.state = "missing"
        return true
    end
    return false
end

local function Layout(f, list)
    local row = f.row
    local size = tonumber(Val(row, "size")) or DEF.size
    local space = tonumber(Val(row, "spacing")) or DEF.spacing
    for _, icon in ipairs(list) do icon:SetSize(size, size) end
    local n = #list
    -- the holder is the size of the row, so its Edit Mode box is too
    local per = tonumber(Val(row, "perLine")) or 0
    if per <= 0 or per > n then per = math_max(1, n) end
    local lines = math.ceil(math_max(1, n) / per)
    f:SetSize(math_max(size, per * size + (per - 1) * space), math_max(size, lines * size + (lines - 1) * space))
    if n == 0 then return end
    ns.LayoutItems(list, n, f, { grow = Val(row, "grow"), wrap = "DOWN", perLine = per,
        spacingX = space, spacingY = space, itemW = size, itemH = size, padding = 0 })
end

local function Refresh(f)
    local row = f.row
    if not row then return end
    -- which icons show this tick; laid out again only when that changed
    local active = f.active
    local n, changed = 0, false
    for i, e in ipairs(row.entries or {}) do
        local icon = f.icons[i]
        if UpdateIcon(icon, e, row) then
            if not icon:IsShown() then icon:Show() end
            n = n + 1
            if active[n] ~= icon then active[n] = icon changed = true end
        elseif icon:IsShown() then
            icon:Hide()
        end
    end
    for k = #active, n + 1, -1 do active[k] = nil changed = true end
    if changed or f._dirty then
        f._dirty = false
        Layout(f, active)
    end
end

local function Texts(f)
    local w = W()
    local now = GetTime()
    for _, icon in ipairs(f.active) do
        local left = icon._left and (icon._left - now) or 0
        if left > 0 then
            icon:SetText("p", w.FormatTime(left, 0))
        else
            icon:SetText("p", "")
        end
    end
end

local function AnyShown()
    for _, f in pairs(built) do if f:IsShown() then return true end end
    return false
end

local function Tick()
    if dirty.bags then
        dirty.bags = false
        ScanCounts()
        if itemCD then itemCD.MarkDirty() end
    end
    if dirty.target then dirty.target = false ScanDebuffs() end
    ScanBuffs()
    for _, f in pairs(built) do
        if f:IsShown() and f.row then
            Refresh(f)
            Texts(f)
        end
    end
    if not AnyShown() and ticker then
        ticker:Cancel()
        ticker = nil
    end
end
IR.Tick = Tick

local function StartTicker()
    if ticker then return end
    ticker = HUD.Ticker(0.2, Tick, "hud.iconrows")
end

-- events only set flags (the ticker does the reading)
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" then
        if unit == "target" then dirty.target = true end
    elseif event == "PLAYER_TARGET_CHANGED" then
        dirty.target = true
    elseif event == "BAG_UPDATE" or event == "BAG_UPDATE_COOLDOWN" then
        dirty.bags = true
    elseif event == "PLAYER_LOGIN" then
        C_Timer.After(1, IR.ApplyAll)
    end
end)
ev:RegisterEvent("PLAYER_LOGIN")
local listening = false
local function Listen(on)
    if on == listening then return end
    listening = on
    for _, e in ipairs({ "UNIT_AURA", "PLAYER_TARGET_CHANGED", "BAG_UPDATE", "BAG_UPDATE_COOLDOWN" }) do
        if on then ev:RegisterEvent(e) else ev:UnregisterEvent(e) end
    end
end

-- ============================================================
-- BUILDING
-- ============================================================
local function DefaultSpot(slot) return 0, -300 - (slot - 1) * 44 end

local function Holder(slot)
    local f = built[slot]
    if f then return f end
    f = CreateFrame("Frame", "ZacUIIconRow" .. slot, UIParent)
    f:SetFrameStrata(STRATA)
    f:SetSize(DEF.size, DEF.size)
    f.slot, f.icons, f.active = slot, {}, {}
    f:SetScript("OnShow", StartTicker)
    built[slot] = f
    return f
end

local function Register(slot, f)
    local key = IR.MoverKey(slot)
    local x, y = DefaultSpot(slot)
    HUD.PlaceAnchor(key, f, { x = x, y = y })
    if registered[key] then return end
    registered[key] = true
    HUD.RegisterMover(key, IR.NameOf(slot), f, { x = x, y = y }, {
        page = "iconrows",
        on = function() local r = IR.Row(slot) return (r and r.on ~= false) and true or false end,
        about = "A row of icons you filled yourself",
        find = "icon rows",
    })
end

function IR.Apply(slot)
    local row = IR.Row(slot)
    local f = built[slot]
    if not row or row.on == false then
        if f then
            f:Hide()
            ns.Visibility.Unregister(f)
        end
        return
    end
    local w = W()
    f = Holder(slot)
    f.row = row
    Register(slot, f)
    ns.MOVERS[IR.MoverKey(slot)].label = IR.NameOf(slot)
    local size = tonumber(Val(row, "size")) or DEF.size
    local entries = type(row.entries) == "table" and row.entries or {}
    for i, e in ipairs(entries) do
        local icon = f.icons[i]
        if not icon then
            icon = w.CreateIcon(f, { width = size, height = size, zoom = w.ICON_ZOOM, keepAspect = true })
            icon:SetFrameStrata(STRATA)
            local tn, tg = ns.GetColor("text", "normal"), ns.GetColor("text", "gold")
            icon:AddText("p", "CENTER", 14, { tn.r, tn.g, tn.b, 1 })
            icon:AddText("s", "INNER_BOTTOMRIGHT", 12, { tg.r, tg.g, tg.b, 1 }, 0, 0)
            icon:Hide()
            f.icons[i] = icon
        end
        -- (a cooldown's swipe empties; a buff's or debuff's runs down)
        icon.cd:SetReverse(e.kind == "spell" or e.kind == "item")
        icon:SetSize(size, size)
    end
    for j = #entries + 1, #f.icons do f.icons[j]:Hide() end
    f._dirty = true
    f:Show()
    ns.Visibility.Register(f, function() local r = IR.Row(slot) return r and r.visibility end,
        { control = "shown" })
    dirty.bags, dirty.target = true, true
    Listen(true)
    Tick()
    StartTicker()
end

function IR.ApplyAll()
    for s = 1, MAX do IR.Apply(s) end
    if #IR.Slots() == 0 then Listen(false) end
end

-- ============================================================
-- MAKING, NAMING, FILLING, REMOVING (the page)
-- ============================================================
function IR.Add()
    local r = Rows(true)
    if not r then return nil end
    for s = 1, MAX do
        if not r[KeyOf(s)] then
            r[KeyOf(s)] = { name = "Icon row " .. s, on = true, entries = {} }
            if type(ZacUIDB.movers) == "table" then ZacUIDB.movers[IR.MoverKey(s)] = nil end
            IR.Apply(s)
            return s
        end
    end
    return nil
end

function IR.Remove(slot)
    local r = Rows(false)
    if not r then return end
    r[KeyOf(slot)] = nil
    if type(ZacUIDB.movers) == "table" then ZacUIDB.movers[IR.MoverKey(slot)] = nil end
    IR.Apply(slot)
    -- nothing left: nothing kept
    if next(r) == nil then
        local all = ZacUIDB.hud.iconRows
        all[Class()] = nil
        if next(all) == nil then ZacUIDB.hud.iconRows = nil end
        Listen(false)
    end
end

function IR.Rename(slot, name)
    local row = IR.Row(slot)
    if not row then return end
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    row.name = (name ~= "") and name or nil
    IR.Apply(slot)
end

function IR.AddEntry(slot, kind, text)
    local row = IR.Row(slot)
    if not row then return false, "No such row." end
    local e, why = IR.Resolve(kind, text)
    if not e then return false, why end
    if type(row.entries) ~= "table" then row.entries = {} end
    for _, have in ipairs(row.entries) do
        if have.kind == e.kind and ((e.id and have.id == e.id) or (not e.id and have.name == e.name)) then
            return false, "That one is on this row already."
        end
    end
    row.entries[#row.entries + 1] = e
    IR.Apply(slot)
    return true
end

function IR.RemoveEntry(slot, i)
    local row = IR.Row(slot)
    if not (row and type(row.entries) == "table" and row.entries[i]) then return end
    table.remove(row.entries, i)
    -- the icons are kept by position: the ones after it take new entries
    local f = built[slot]
    if f then for _, icon in ipairs(f.icons) do icon:Hide() end end
    IR.Apply(slot)
end

function IR.MoveEntry(slot, i, by)
    local row = IR.Row(slot)
    local t = row and row.entries
    local j = i + by
    if not (type(t) == "table" and t[i] and t[j]) then return end
    t[i], t[j] = t[j], t[i]
    IR.Apply(slot)
end

-- for the tests and /zui
function IR.Frame(slot) return built[slot] end
function IR.Shown(slot)
    local f, out = built[slot], {}
    if not f then return out end
    for _, icon in ipairs(f.active) do out[#out + 1] = icon end
    return out
end

-- ============================================================
-- THE PAGE (HUD group: "Icon rows")
-- ============================================================
local function Page(L)
    local Kit = ns.CorePageKit
    L:Header("Icon rows",
        "Rows of icons you fill yourself: spell and item cooldowns, buffs on you, your debuffs on the target. "
        .. "Up to " .. MAX .. " for each class, each placed in Edit Mode (/zui edit) on its own.")
    local function CfgUI()
        ZacUIDB.config = ZacUIDB.config or {}
        return ZacUIDB.config
    end
    local cfgUI = ZacUIDB.config or {}
    local function Again() ns.RefreshConfig() end
    local slots = IR.Slots()
    local pick = tonumber(cfgUI.iconRowPick)
    if not (pick and IR.Row(pick)) then pick = slots[1] end

    L:Card("Your rows")
    for _, s in ipairs(slots) do
        local r = IR.Row(s)
        local mark = (s == pick) and Code("text", "gold") .. "> |r" or ""
        local off = (r and r.on == false) and "  " .. Code("text", "gray") .. "(off)|r" or ""
        Kit.Buttons(L, {
            { mark .. IR.NameOf(s) .. off, 220, function() CfgUI().iconRowPick = s Again() end,
              "Pick this row to set it up below." },
            { "Remove", 80, function()
                IR.Remove(s)
                if cfgUI.iconRowPick == s then CfgUI().iconRowPick = nil end
                Again()
            end, "Takes the row away, with what is on it and its spot." },
        })
    end
    if #slots == 0 then L:Desc(Code("text", "gray") .. "No rows yet.|r") end
    local add = Kit.Buttons(L, {
        { "Add a row", 120, function()
            local s = IR.Add()
            if s then CfgUI().iconRowPick = s end
            Again()
        end, "A new, empty row under your character. Put icons on it below." },
    })
    if #slots >= MAX then UI.SetEnabled(add, false, "Three rows is the most.") end
    L:Desc("These rows belong to this class: a rogue's rows are not a mage's.")
    L:EndCard()

    local row = pick and IR.Row(pick)
    if not row then return end
    local slot = pick
    local function T() return IR.Row(slot) or {} end
    local function Apply() IR.Apply(slot) end

    L:Card(IR.NameOf(slot))
    L:Add(UI.Field(L.current, "Name", function(h)
        return UI.EditBox(h, { width = 220, height = 20, hint = "Name", text = row.name or "",
            onChange = function(v) IR.Rename(slot, v) end,
            onEnter = function(v) IR.Rename(slot, v) Again() end })
    end, { width = 220 }), 6)
    Kit.Check(L, "Show this row", T, "on", nil, { defaultOn = true, after = Apply })
    Kit.Mover(L, IR.MoverKey(slot), IR.NameOf(slot))
    L:EndCard()

    L:Card("What is on it")
    L:Desc("Type a name or an id, pick what it is, Add. Left to right in this order.")
    local card = L.current
    local sel = "spell"
    local eb = UI.EditBox(card, { width = 170, hint = "Name or id" })
    local dd = UI.Dropdown(card, { width = 200,
        items = function() return KINDS end,
        selected = function()
            for _, k in ipairs(KINDS) do if k.value == sel then return k.text end end
            return KINDS[1].text
        end,
        selectedValue = function() return sel end,
        onSelect = function(v) sel = v end })
    local note = UI.Font(card, UI.F.LABEL, { text = "", cat = "text", key = "gray", width = math_max(60, L:Room()) })
    local addB = UI.Button(card, "Add", { width = 50, onClick = function()
        local ok, why = IR.AddEntry(slot, sel, eb:GetText())
        if ok then Again() else note:SetText(why) end
    end })
    L:Flow({ eb, dd, addB }, 6, 8, UI.M.CONTROL_X)
    note:SetPoint("TOPLEFT", card, "TOPLEFT", UI.M.CONTROL_X, card._y - 2)
    card._y = card._y - 18
    for i, e in ipairs(row.entries or {}) do
        local label = string.format("%s  %s(%s%s)|r", tostring(e.name or e.id), Code("text", "gray"), KIND_WORD[e.kind] or "?",
            e.id and (", id " .. e.id) or "")
        Kit.Buttons(L, {
            { label, 230, function() end },
            { "<", 30, function() IR.MoveEntry(slot, i, -1) Again() end, "Move left" },
            { ">", 30, function() IR.MoveEntry(slot, i, 1) Again() end, "Move right" },
            { "Remove", 80, function() IR.RemoveEntry(slot, i) Again() end },
        })
    end
    if #(row.entries or {}) == 0 then L:Desc(Code("text", "gray") .. "Nothing on it yet.|r") end
    L:EndCard()

    L:Card("Layout")
    Kit.Slider(L, "Icon size", T, "size", { min = 16, max = 64, step = 1,
        get = function(v) return v or DEF.size end, after = Apply })
    Kit.Slider(L, "Space between icons", T, "spacing", { min = 0, max = 20, step = 1,
        get = function(v) return v or DEF.spacing end, after = Apply })
    Kit.Slider(L, "Icons per line (0 = one line)", T, "perLine", { min = 0, max = 12, step = 1,
        get = function(v) return v or DEF.perLine end, after = Apply })
    Kit.Choice(L, "Grows", T, "grow", {
        { text = "From the middle", value = "CENTER" },
        { text = "To the right", value = "RIGHT" },
        { text = "To the left", value = "LEFT" },
    }, nil, { after = Apply })
    L:EndCard()

    L:Card("What shows")
    Kit.Choice(L, "Spells and items", T, "cdWhen", {
        { text = "Always", value = "always" },
        { text = "Only while cooling down", value = "cooldown" },
        { text = "Only while ready", value = "ready" },
    }, nil, { after = Apply })
    Kit.Choice(L, "Buffs and debuffs that are not up", T, "auraMissing", {
        { text = "Hidden", value = "hide" },
        { text = "Greyed in their place", value = "grey" },
    }, nil, { after = Apply })
    L:EndCard()

    L:Card("When it shows")
    local vg, vs = ns.CustomAccess(T, "visibility", nil, Apply)
    L:Add(UI.VisibilityPicker(L.current, { width = UI.CardInnerWidth(L), get = vg, set = vs }), 6)
    L:EndCard()
end
IR.Page = Page

HUD.RegisterPage("iconrows", "Icon rows",
    "icon rows cooldown manager bars your own rows trackers spells items buffs debuffs custom", nil, Page)
