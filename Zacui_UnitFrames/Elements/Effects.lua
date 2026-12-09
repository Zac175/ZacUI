-- ============================================================================
-- Zacui_UnitFrames - Effects.lua
-- What a unit frame can be made to do without writing code: "when this is
-- true of the frame's unit, the frame wears that".
--
-- WHY (2026-11-30, Zac: "get started on the nameplate customization and unit
-- frame customization ... basically anyone should be able to do anything").
-- The nameplates have this (Zacui_Nameplates NP_Effects); this is the same
-- idea on the unit frames, in the unit frames' own terms.
--
--   AN EFFECT (ns.db.effects.rules, a list; higher in the list wins per piece)
--     name, enabled
--     triggerKind, triggers, neg      the first "when" (kinds: E.WHEN)
--     also = { { triggerKind, triggers, neg }, ... }, join = "any" | nil (all)
--     fx = { glow = style, glowColor, bar = { r, g, b }, name = { r, g, b },
--            label = "text", labelColor, icon = texture, iconSide, iconSize,
--            sound = ref }
--
--   WHEN (each takes a comma list where it says so)
--     health / power   at or under a percent
--     aura             a buff or debuff by name or spell id
--     debufftype       a debuff of a kind: magic, curse, poison, disease
--     class, name      the unit's class / name
--     frame            which frames: player, target, party, raid, ...
--     group            raid groups by number
--     mark             raid marks by name or number (empty: any)
--     threat           aggro / losing / pulling / none (empty: it has aggro)
--     target, dead, offline, combat, range (out of range of you)
--
--   TOOLKIT (ns.Effects): Glow(frame, { style, color }) / StopGlow(frame),
--     BarColor(frame, r, g, b | nil), NameColor(frame, r, g, b | nil),
--     Label(frame, text, r, g, b | nil), Icon(frame, { texture, size, side } | nil),
--     Sound(ref).
--
-- The glow is the unit frames' own (Glows.lua: the dispel glow's family).
-- The bar and name colours are read by ns.PaintHealth / ns.PaintName
-- (frame._fxBar, frame._fxName) over every other colour.
--
-- COST. Nothing while no effect is switched on: no watcher runs and no
-- frame carries anything. With one on, a single watcher looks at the frames
-- on screen every WATCH seconds; auras are read again only for a unit whose
-- auras changed (UNIT_AURA counts up and does nothing else). Overlays are built
-- on a frame's first effect and reused.
--
-- Part of ZacUI. Loaded after Glows.lua (TOC).
-- ============================================================================
local ADDON, ns = ...

local E = {}
ns.Effects = E

local WATCH = 0.3
E.WATCH = WATCH
local math_floor, math_max = math.floor, math.max

E.WHEN = {
    { value = "health",     text = "Health at or under (percent)", list = true },
    { value = "power",      text = "Power at or under (percent)", list = true },
    { value = "aura",       text = "A buff or debuff (name / spell id)", list = true },
    { value = "debufftype", text = "A debuff of a kind (magic, curse, ...)", list = true },
    { value = "class",      text = "A class (names)", list = true },
    { value = "name",       text = "A name", list = true },
    { value = "frame",      text = "Only these frames (player, raid, ...)", list = true },
    { value = "group",      text = "A raid group (numbers)", list = true },
    { value = "mark",       text = "A raid mark (empty: any)", list = true },
    { value = "threat",     text = "Threat (empty: it has aggro)", list = true },
    { value = "target",     text = "My target" },
    { value = "dead",       text = "Dead" },
    { value = "offline",    text = "Offline" },
    { value = "combat",     text = "In a fight" },
    { value = "range",      text = "Out of range" },
}
local WHEN_OK = {}
for _, w in ipairs(E.WHEN) do WHEN_OK[w.value] = w end
E.WHEN_BY = WHEN_OK
E.SIDES = { "left", "right", "top", "center" }
E.SIDE_NAME = { left = "Left of the frame", right = "Right of the frame", top = "Above the frame", center = "Over the frame" }
E.DEFAULT_COLOR = { 1, 0.85, 0.2 }

local MARK = { star = 1, circle = 2, diamond = 3, triangle = 4, moon = 5, square = 6, cross = 7, x = 7, skull = 8 }
local THREAT = { none = { [0] = true }, pulling = { [1] = true }, losing = { [2] = true },
    aggro = { [2] = true, [3] = true } }

-- a value the game may hide (WoW Forever): as nothing
local function Plain(v)
    if v == nil or (issecretvalue ~= nil and issecretvalue(v)) then return nil end
    return v
end

function E.DB()
    local db = ns.db
    if type(db) ~= "table" then return nil end
    if type(db.effects) ~= "table" then db.effects = {} end
    if type(db.effects.rules) ~= "table" then db.effects.rules = {} end
    return db.effects
end
local function Rules()
    local db = ns.db
    local e = type(db) == "table" and db.effects
    return type(e) == "table" and type(e.rules) == "table" and e.rules or nil
end

-- ============================================================================
-- THE PIECES
-- ============================================================================
function E.Glow(frame, spec)
    local G = ns.Glow
    if not (frame and G) then return end
    local style = type(spec) == "table" and spec.style or nil
    if not style then return E.StopGlow(frame) end
    local g = frame._fxGlow
    if not g then
        g = G.New(frame, 7, "effect")
        frame._fxGlow = g
    end
    local c = type(spec.color) == "table" and spec.color or E.DEFAULT_COLOR
    local key = style .. ":" .. tostring(c[1]) .. ":" .. tostring(c[2]) .. ":" .. tostring(c[3])
    if g._fxKey ~= key or not g:IsShown() then
        g._fxKey = key
        G.Configure(g, { style = style }, c[1] or 1, c[2] or 1, c[3] or 1, 1)
        G.Start(g)
    end
end
function E.StopGlow(frame)
    local g = frame and frame._fxGlow
    if not (g and g:IsShown()) then return end
    g._fxKey = nil
    ns.Glow.Stop(g)
    g:Hide()
end
function E.GlowStyle(frame)
    local g = frame and frame._fxGlow
    return g and g:IsShown() and g.spec and g.spec.style or nil
end

local function Colour3(r, g, b)
    if type(r) == "table" then return r[1] or r.r, r[2] or r.g, r[3] or r.b end
    return r, g, b
end
local function SetColour(frame, field, r, g, b)
    r, g, b = Colour3(r, g, b)
    local old = frame[field]
    if r and g and b then
        if old and old[1] == r and old[2] == g and old[3] == b then return false end
        frame[field] = { r, g, b }
    else
        if not old then return false end
        frame[field] = nil
    end
    return true
end
-- (ns.PaintHealth reads frame._fxBar; its own "only when changed" guard
-- is cleared so the bar takes the colour now)
function E.BarColor(frame, r, g, b)
    if not (frame and SetColour(frame, "_fxBar", r, g, b)) then return end
    frame._cr = nil
    if frame.unit and ns.UpdateHealth then ns.UpdateHealth(frame) end
end
-- (ns.PaintName reads frame._fxName)
function E.NameColor(frame, r, g, b)
    if not (frame and SetColour(frame, "_fxName", r, g, b)) then return end
    if frame.unit and ns.UpdateName then ns.UpdateName(frame) end
end

-- the label and the picture ride one small frame over everything else
local function Top(frame)
    local t = frame._fxTop
    if t then return t end
    t = CreateFrame("Frame", nil, frame)
    t:SetAllPoints(frame)
    t:SetFrameLevel((frame:GetFrameLevel() or 1) + 8)
    frame._fxTop = t
    return t
end

function E.Label(frame, text, r, g, b)
    if not frame then return end
    local fs = frame._fxLabel
    if not text or text == "" then
        if fs then fs:Hide() end
        return
    end
    if not fs then
        fs = Top(frame):CreateFontString(nil, "OVERLAY")
        -- (a font at birth: a FontString with none errors on its first SetText)
        fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
        -- (then the unit frames' own face, as the name wears it)
        if ns.ApplyFont then pcall(ns.ApplyFont, fs, "name", 11) end
        fs:SetPoint("CENTER", frame, "CENTER", 0, 0)
        frame._fxLabel = fs
    end
    r, g, b = Colour3(r, g, b)
    fs:SetText(text)
    fs:SetTextColor(r or 1, g or 1, b or 1, 1)
    fs:Show()
end

-- What someone typed -> what SetTexture takes, and whether it is one of the
-- game's square icons. nil for nothing usable.
function E.Texture(v)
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

function E.Icon(frame, spec)
    if not frame then return end
    local tex, isIcon
    if type(spec) == "table" then tex, isIcon = E.Texture(spec.texture) end
    local icon = frame._fxIcon
    if not tex then
        if icon then icon:Hide() end
        frame._fxIconTex = nil
        return
    end
    if not icon then
        icon = Top(frame):CreateTexture(nil, "OVERLAY")
        frame._fxIcon = icon
    end
    local size = math_max(4, math_floor(tonumber(spec.size) or 18))
    local side = E.SIDE_NAME[spec.side] and spec.side or "left"
    icon:SetTexture(tex)
    if isIcon then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) else icon:SetTexCoord(0, 1, 0, 1) end
    icon:SetSize(size, size)
    icon:ClearAllPoints()
    if side == "left" then icon:SetPoint("RIGHT", frame, "LEFT", -3, 0)
    elseif side == "right" then icon:SetPoint("LEFT", frame, "RIGHT", 3, 0)
    elseif side == "top" then icon:SetPoint("BOTTOM", frame, "TOP", 0, 2)
    else icon:SetPoint("CENTER", frame, "CENTER", 0, 0) end
    icon:Show()
    frame._fxIconTex, frame._fxIconSide = tex, side
end
function E.IconShown(frame)
    local icon = frame and frame._fxIcon
    if icon and icon:IsShown() then return frame._fxIconTex, frame._fxIconSide end
    return nil
end

-- anything ZacUI's sound picker gives (the core's own player)
function E.Sound(what)
    if what == nil or what == "" or what == "none" then return false end
    local Z = ns.ZUI or _G.ZacUI
    if not (Z and Z.PlaySoundRef) then return false end
    return Z.PlaySoundRef(what) and true or false
end

function E.Wears(fx)
    if type(fx) ~= "table" then return false end
    return (type(fx.glow) == "string" or type(fx.bar) == "table" or type(fx.name) == "table"
        or (type(fx.label) == "string" and fx.label ~= "") or E.Texture(fx.icon) ~= nil
        or (fx.sound ~= nil and fx.sound ~= "" and fx.sound ~= "none")) and true or false
end

-- ============================================================================
-- THE "WHEN"S
-- ============================================================================
-- a comma list as two sets, kept beside the entry for the text it came from
local parsed = setmetatable({}, { __mode = "k" })
local function List(cond)
    local src = cond.triggers
    local p = parsed[cond]
    if p and p.src == src then return p end
    p = { src = src, ids = {}, names = {} }
    for token in tostring(src or ""):gmatch("[^,;]+") do
        token = token:match("^%s*(.-)%s*$")
        if token ~= "" then
            local n = tonumber(token)
            if n then p.ids[n] = true else p.names[token:lower()] = true end
        end
    end
    p.empty = next(p.ids) == nil and next(p.names) == nil
    parsed[cond] = p
    return p
end

-- which of the frames this is: "player", "target", "party", "raid", ...
local kindOf = setmetatable({}, { __mode = "k" })
function E.KindOf(frame)
    local cfg = frame.cfg
    if not cfg then return nil end
    local k = kindOf[cfg]
    if k then return k end
    local db = ns.db
    if type(db) ~= "table" then return nil end
    if cfg == db.party then k = "party" elseif cfg == db.raid then k = "raid" end
    if not k and type(db.frames) == "table" then
        for key, c in pairs(db.frames) do
            if c == cfg then k = key break end
        end
    end
    if not k then
        for key, c in pairs(db) do
            if c == cfg and type(key) == "string" then k = key break end
        end
    end
    k = k and tostring(k):lower() or "other"
    kindOf[cfg] = k
    return k
end

-- The unit's auras as sets (names in lower case, spell ids, debuff kinds in
-- lower case), kept on the frame until its auras change.
-- (UNIT_AURA counts up per unit token; a frame reads again when its unit's
-- count has moved on)
local auraSerial = {}
local function Auras(frame, unit)
    local a = frame._fxAuras
    local guid = Plain(UnitGUID(unit))
    local serial = auraSerial[unit] or 0
    if a and a.serial == serial and a.unit == unit and a.guid == guid then return a end
    if not a then a = { names = {}, ids = {}, kinds = {} } frame._fxAuras = a end
    for k in pairs(a.names) do a.names[k] = nil end
    for k in pairs(a.ids) do a.ids[k] = nil end
    for k in pairs(a.kinds) do a.kinds[k] = nil end
    a.guid, a.unit, a.serial = guid, unit, serial
    local getData = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    for pass = 1, 2 do
        local filter = pass == 1 and "HARMFUL" or "HELPFUL"
        for i = 1, 40 do
            local name, id, kind
            if getData then
                local ok, d = pcall(getData, unit, i, filter)
                if not (ok and d) then break end
                name, id, kind = Plain(d.name), Plain(d.spellId), Plain(d.dispelName)
                if name == nil and id == nil then break end
            elseif UnitAura then
                local n, _, _, dtype, _, _, _, _, _, sid = UnitAura(unit, i, filter)
                if not n then break end
                name, id, kind = n, sid, dtype
            else
                break
            end
            if type(name) == "string" then a.names[name:lower()] = true end
            if id then a.ids[id] = true end
            if pass == 1 and type(kind) == "string" and kind ~= "" then a.kinds[kind:lower()] = true end
        end
    end
    return a
end

local function Percent(cur, max)
    cur, max = Plain(cur), Plain(max)
    if type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    return cur / max * 100
end

local function CondMatches(cond, frame, unit)
    local kind = cond.triggerKind
    local list = List(cond)
    if kind == "health" then
        local limit, pct = next(list.ids), Percent(UnitHealth(unit), UnitHealthMax(unit))
        return (limit and pct and pct <= limit) and true or false
    elseif kind == "power" then
        local limit, pct = next(list.ids), Percent(UnitPower(unit), UnitPowerMax(unit))
        return (limit and pct and pct <= limit) and true or false
    elseif kind == "aura" then
        if list.empty then return false end
        local a = Auras(frame, unit)
        for id in pairs(list.ids) do if a.ids[id] then return true end end
        for name in pairs(list.names) do if a.names[name] then return true end end
        return false
    elseif kind == "debufftype" then
        local a = Auras(frame, unit)
        if list.empty then return next(a.kinds) ~= nil end
        for name in pairs(list.names) do if a.kinds[name] then return true end end
        return false
    elseif kind == "class" then
        local shown, token = UnitClass(unit)
        shown, token = Plain(shown), Plain(token)
        return ((type(shown) == "string" and list.names[shown:lower()])
            or (type(token) == "string" and list.names[token:lower()])) and true or false
    elseif kind == "name" then
        local n = Plain(UnitName(unit))
        return (type(n) == "string" and list.names[n:lower()]) and true or false
    elseif kind == "frame" then
        local k = E.KindOf(frame)
        return (k and list.names[k]) and true or false
    elseif kind == "group" then
        local facts = ns.UnitFacts and ns.UnitFacts(frame)
        local g = facts and tonumber(facts.group)
        return (g and list.ids[g]) and true or false
    elseif kind == "mark" then
        local mark = Plain(GetRaidTargetIndex and GetRaidTargetIndex(unit))
        if not mark then return false end
        if list.empty or list.ids[mark] then return true end
        for name in pairs(list.names) do if MARK[name] == mark then return true end end
        return false
    elseif kind == "threat" then
        local status = Plain(UnitThreatSituation and UnitThreatSituation(unit))
        if type(status) ~= "number" then return false end
        if list.empty then return status >= 2 end
        if list.ids[status] then return true end
        for name in pairs(list.names) do
            local set = THREAT[name]
            if set and set[status] then return true end
        end
        return false
    elseif kind == "target" then
        return Plain(UnitIsUnit(unit, "target")) and true or false
    elseif kind == "dead" then
        return (Plain(UnitIsDead(unit)) or Plain(UnitIsGhost(unit))) and true or false
    elseif kind == "offline" then
        return Plain(UnitIsConnected(unit)) == false
    elseif kind == "combat" then
        return Plain(UnitAffectingCombat(unit)) and true or false
    elseif kind == "range" then
        if not UnitInRange then return false end
        local inRange, checked = UnitInRange(unit)
        inRange, checked = Plain(inRange), Plain(checked)
        return (checked and not inRange) and true or false
    end
    return false
end

function E.Matches(rule, frame)
    local unit = frame.unit
    if not unit or not UnitExists(unit) then return false end
    local hit = CondMatches(rule, frame, unit)
    if rule.neg then hit = not hit end
    local also = rule.also
    if type(also) ~= "table" or #also == 0 then return hit and true or false end
    local any = rule.join == "any"
    if any and hit then return true end
    if not any and not hit then return false end
    for i = 1, #also do
        local c = also[i]
        if type(c) == "table" then
            local h = CondMatches(c, frame, unit)
            if c.neg then h = not h end
            if any and h then return true end
            if not any and not h then return false end
        end
    end
    return not any
end

-- ============================================================================
-- WEARING
-- ============================================================================
local soundAt = setmetatable({}, { __mode = "k" })
E.SOUND_GAP = 1

-- wear what the first matching effect that sets it says, per piece
function E.Refresh(frame)
    local on = frame._fxOn
    local glow, bar, name, label, icon
    local rules = Rules()
    if on and rules then
        for _, rule in ipairs(rules) do
            local fx = on[rule] and rule.enabled and rule.fx
            if type(fx) == "table" then
                if not glow and type(fx.glow) == "string" then glow = fx end
                if not bar and type(fx.bar) == "table" then bar = fx.bar end
                if not name and type(fx.name) == "table" then name = fx.name end
                if not label and type(fx.label) == "string" and fx.label ~= "" then label = fx end
                if not icon and E.Texture(fx.icon) then icon = fx end
            end
        end
    end
    if glow then E.Glow(frame, { style = glow.glow, color = glow.glowColor }) else E.StopGlow(frame) end
    E.BarColor(frame, bar)
    E.NameColor(frame, name)
    if label then E.Label(frame, label.label, label.labelColor) else E.Label(frame, nil) end
    if icon then E.Icon(frame, { texture = icon.icon, size = icon.iconSize, side = icon.iconSide })
    else E.Icon(frame, nil) end
end

-- one frame against every effect: what changed is put on or taken off
function E.Check(frame)
    local rules = Rules()
    local on = frame._fxOn
    local changed = false
    if rules then
        for _, rule in ipairs(rules) do
            local hit = rule.enabled and type(rule.fx) == "table" and E.Matches(rule, frame) or false
            local was = on and on[rule] or false
            if hit ~= was then
                if not on then on = setmetatable({}, { __mode = "k" }) frame._fxOn = on end
                on[rule] = hit or nil
                changed = true
                local sound = hit and rule.fx.sound
                if sound and sound ~= "" then
                    local now = GetTime and GetTime() or 0
                    if not soundAt[rule] or now - soundAt[rule] >= E.SOUND_GAP then
                        soundAt[rule] = now
                        E.Sound(sound)
                    end
                end
            end
        end
    end
    if changed then E.Refresh(frame) end
end

-- everything off one frame (no effect left on, the unit gone)
function E.Clear(frame)
    local on = frame._fxOn
    if not on then return end
    if next(on) == nil then return end
    for rule in pairs(on) do on[rule] = nil end
    E.Refresh(frame)
end

function E.AnyEnabled()
    local rules = Rules()
    if not rules then return false end
    for _, rule in ipairs(rules) do
        if rule.enabled then return true end
    end
    return false
end

-- ============================================================================
-- THE WATCHER
-- ============================================================================
local watcher = CreateFrame("Frame")
watcher:Hide()
local since = 0
function E.Sweep()
    for frame in pairs(ns.unitButtons or {}) do
        if frame:IsVisible() and frame.unit then E.Check(frame) else E.Clear(frame) end
    end
end
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < WATCH then return end
    since = 0
    E.Sweep()
end)

-- after anything that changes the list (the page calls this): the watcher
-- runs only while an effect is switched on, and a list with none takes
-- everything back off
function E.Apply()
    if E.AnyEnabled() then
        watcher:Show()
        E.Sweep()
    else
        watcher:Hide()
        for frame in pairs(ns.unitButtons or {}) do
            local on = frame._fxOn
            if on then
                for rule in pairs(on) do on[rule] = nil end
                E.Refresh(frame)
            end
        end
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("UNIT_AURA")
ev:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" then
        -- (a count and nothing else: this fires many times a second in a raid)
        if unit and watcher:IsShown() then auraSerial[unit] = (auraSerial[unit] or 0) + 1 end
        return
    end
    E.Apply()
end)

-- ============================================================================
-- NEW, STARTERS, SHARING
-- ============================================================================
function E.NewRule()
    return { name = "New effect", enabled = false, triggerKind = "health", triggers = "35",
        fx = { glow = "edge", glowColor = { E.DEFAULT_COLOR[1], E.DEFAULT_COLOR[2], E.DEFAULT_COLOR[3] } } }
end

E.STARTERS = {
    { name = "Low health in the raid: red border", triggerKind = "health", triggers = "35",
        also = { { triggerKind = "frame", triggers = "party, raid" }, { triggerKind = "dead", triggers = "", neg = true } },
        fx = { glow = "solid", glowColor = { 1, 0.2, 0.2 } } },
    { name = "My target in the raid: white border", triggerKind = "target", triggers = "",
        also = { { triggerKind = "frame", triggers = "party, raid" } },
        fx = { glow = "solid", glowColor = { 1, 1, 1 } } },
    { name = "Has aggro: red name", triggerKind = "threat", triggers = "aggro",
        fx = { name = { 1, 0.3, 0.3 } } },
    -- (2026-12-07) the threat border on the raid's frames, one click away
    { name = "Has aggro in the raid: red border", triggerKind = "threat", triggers = "aggro",
        also = { { triggerKind = "frame", triggers = "party, raid" } },
        fx = { glow = "solid", glowColor = { 1, 0.15, 0.15 } } },
    { name = "Cursed: purple bar", triggerKind = "debufftype", triggers = "curse",
        fx = { bar = { 0.6, 0.2, 0.9 } } },
    { name = "Out of mana healer classes: a word", triggerKind = "power", triggers = "15",
        also = { { triggerKind = "class", triggers = "priest, druid, shaman, paladin" } },
        fx = { label = "OOM", labelColor = { 0.4, 0.7, 1 } } },
    { name = "Skull on a frame: skull picture", triggerKind = "mark", triggers = "skull",
        fx = { icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", iconSide = "left", iconSize = 16 } },
}

local SHARE = "ZacUIFrame"
local function Colour(c)
    if type(c) ~= "table" then return nil end
    local r, g, b = tonumber(c[1]), tonumber(c[2]), tonumber(c[3])
    if r and g and b then return { r, g, b } end
    return nil
end
local function Text(v) return type(v) == "string" and v ~= "" and v or nil end
local function When(kind) return WHEN_OK[kind] and kind or "health" end
-- a copy holding only what an effect IS
function E.Clean(entry)
    local out = { name = tostring(entry.name or "?"), enabled = false,
        triggerKind = When(entry.triggerKind), triggers = tostring(entry.triggers or ""),
        neg = entry.neg and true or nil, join = entry.join == "any" and "any" or nil }
    if type(entry.also) == "table" then
        out.also = {}
        for i = 1, math.min(#entry.also, 8) do
            local c = entry.also[i]
            if type(c) == "table" then
                out.also[#out.also + 1] = { triggerKind = When(c.triggerKind), triggers = tostring(c.triggers or ""),
                    neg = c.neg and true or nil }
            end
        end
        if #out.also == 0 then out.also = nil end
    end
    local src = type(entry.fx) == "table" and entry.fx or {}
    out.fx = { glow = Text(src.glow), glowColor = Colour(src.glowColor), bar = Colour(src.bar), name = Colour(src.name),
        label = Text(src.label), labelColor = Colour(src.labelColor),
        icon = type(src.icon) == "number" and src.icon or Text(src.icon), iconSide = Text(src.iconSide),
        iconSize = tonumber(src.iconSize), sound = type(src.sound) == "number" and src.sound or Text(src.sound) }
    return out
end

function E.Share(entry)
    local Z = ns.ZUI or _G.ZacUI
    local P = Z and Z.Profiles
    if not (P and P.PackString and type(entry) == "table") then return nil end
    return P.PackString(SHARE, { entry = E.Clean(entry) })
end

-- -> the new effect (switched off), or nil and why not
function E.Import(text)
    local Z = ns.ZUI or _G.ZacUI
    local P = Z and Z.Profiles
    if not (P and P.UnpackString) then return nil, "sharing is not available" end
    local data, err = P.UnpackString(SHARE, text)
    if not data then return nil, err end
    if type(data.entry) ~= "table" then return nil, "this is not a unit frame effect" end
    local db = E.DB()
    if not db then return nil, "the unit frames are not loaded" end
    local entry = E.Clean(data.entry)
    db.rules[#db.rules + 1] = entry
    return entry
end
