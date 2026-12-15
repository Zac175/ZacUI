-- ============================================================================
-- Zacui_UnitFrames - MissingBuffs.lua
-- Small icons on each party / raid cell for the buffs YOU can give that the
-- unit lacks: a mage sees Arcane Intellect on the casters without it, a
-- priest Fortitude, a druid the Mark, a warrior Battle Shout on their own
-- party. The buff families are the buff reminders' (Zacui_BuffReminders,
-- ns.BuffRem: who gives what, who wants it, who it reaches); without that
-- part loaded there is nothing to show and the setting says so.
--
-- OFF until switched on, per group (Unit frames > Look, with Party or Raid
-- picked: cfg.missingBuffs, nil = off), so a cell without it is built,
-- styled and laid out exactly as before - nothing here runs for it beyond
-- a nil check. Size, corner and how many icons at most are settings; the
-- preview's sample party and raid wear them, worked out from the samples'
-- own buffs.
--
-- Wired in from the outside like Portrait.lua: this file wraps
-- ns.StyleElements (the holder laid out) and the preview's Fill (the
-- samples), so Elements.lua is not touched. The holder is a plain child
-- frame made out of combat the first time a cell is styled with the
-- feature on; in combat only its textures are shown or hidden.
--
-- COST: nothing per aura. UNIT_AURA only marks the unit; a half-second
-- ticker (only while the feature is on somewhere) repaints the marked
-- cells, and every few seconds all of them (raid tokens move). Each
-- repaint is one buff loop for the unit.
--
-- SECRET-SAFE (WoW Forever): the buffs are read through UnitBuff, or the
-- shared reader ns.ReadAura where UnitBuff is gone; a hidden name or
-- field means the answer is not known, and a cell shows nothing then.
--
-- EVERYONE'S BUFFS (2026-12-14, Zac: "class buff icons for people missing
-- that classes buffs if the class is specced into it etc on raid and party
-- frames with the option to customize it"). "Whose buffs" picks between
-- yours (as before, the default) and every buff someone in the group can
-- give: a priest in the raid - Fortitude on whoever lacks it; a warrior in
-- your subgroup - Battle Shout on that subgroup's melee. A buff a talent
-- gives (Divine Spirit, Trueshot Aura) counts once it has been seen on
-- anyone in the group (talents cannot be read without inspecting), or when
-- it is yours. Buffs given to chosen people only (Thorns, Soulstone, Fear
-- Ward) are not part of it. Each buff can be ticked off; buffs off by
-- default in the reminders (Shadow Protection) start off here too.
-- More to set: when they show (always, out of combat, in combat), which
-- way they grow, the gap between them, and a nudge off the corner.
-- Nothing saved = exactly as before.
-- ============================================================================
local _, ns = ...

local OWN_ID = "uf_missing_buffs"
local ICON_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"

local MB = {}
ns.MissingBuffs = MB

MB.DEFAULTS = { size = 14, limit = 3, point = "TOPRIGHT", spacing = 1 }
MB.WHOSE = {
    { value = "mine", text = "Mine (the buffs I give)" },
    { value = "all", text = "Everyone's in the group" },
}
MB.WHEN = {
    { value = "always", text = "Always" },
    { value = "ooc", text = "Out of combat only" },
    { value = "combat", text = "In combat only" },
}
MB.GROW = {
    { value = "auto", text = "Away from the corner" },
    { value = "left", text = "Left" },
    { value = "right", text = "Right" },
    { value = "up", text = "Up" },
    { value = "down", text = "Down" },
}
local WHEN_OK, GROW_OK = {}, {}
for _, w in ipairs(MB.WHEN) do WHEN_OK[w.value] = true end
for _, g in ipairs(MB.GROW) do GROW_OK[g.value] = true end
MB.POINTS = {
    { value = "TOPRIGHT", text = "Top right" },
    { value = "TOPLEFT", text = "Top left" },
    { value = "BOTTOMRIGHT", text = "Bottom right" },
    { value = "BOTTOMLEFT", text = "Bottom left" },
    { value = "CENTER", text = "Centre" },
}
local POINT_OK = {}
for _, p in ipairs(MB.POINTS) do POINT_OK[p.value] = true end

local function Z() return _G.ZacUI end
local function BR()
    local z = Z()
    return z and z.BuffRem
end
local function Hidden(v)
    local z = Z()
    if z and z.IsSecret then return z.IsSecret(v) end
    if issecretvalue ~= nil then return issecretvalue(v) and true or false end
    return false
end
local function FeatureOn()
    local z = Z()
    if z and z.FeatureOn and not z.FeatureOn(OWN_ID) then return false end
    return true
end

-- a group's settings, when it has any and they say on (read: nothing written)
local function Settings(cfg)
    local s = type(cfg) == "table" and cfg.missingBuffs
    if type(s) ~= "table" or not s.enabled then return nil end
    if not FeatureOn() then return nil end
    return s
end
MB.Settings = Settings
function MB.Size(s) return math.max(8, math.min(28, tonumber(s and s.size) or MB.DEFAULTS.size)) end
function MB.Limit(s) return math.max(1, math.min(8, math.floor(tonumber(s and s.limit) or MB.DEFAULTS.limit))) end
function MB.Point(s) local p = s and s.point return POINT_OK[p] and p or MB.DEFAULTS.point end
function MB.Whose(s) return (s and s.whose == "all") and "all" or "mine" end
function MB.When(s) local w = s and s.when return WHEN_OK[w] and w or "always" end
function MB.Grow(s) local g = s and s.grow return GROW_OK[g] and g or "auto" end
function MB.Spacing(s) return math.max(0, math.min(10, math.floor(tonumber(s and s.spacing) or MB.DEFAULTS.spacing))) end
function MB.Offset(s)
    local function C(v) return math.max(-40, math.min(40, math.floor(tonumber(v) or 0))) end
    return C(s and s.x), C(s and s.y)
end
-- one buff ticked on or off (nothing saved: on, but with everyone's buffs
-- a buff the reminders keep off by default starts off)
function MB.Wanted(s, def)
    local skip = s and s.skip
    local v
    if type(skip) == "table" then v = skip[def.key] end
    if v ~= nil then return not v end
    if MB.Whose(s) == "all" then return def.on ~= false end
    return true
end

-- ----------------------------------------------------------------------------
-- What is missing
-- ----------------------------------------------------------------------------
-- the buffs this character gives that could matter on a cell: the
-- reminders' families, minus "chosen" ones not chosen for this unit
local function Candidates(unit, sample)
    local br = BR()
    if not (br and br.MyBuffs) then return {} end
    local out = {}
    for _, def in ipairs(br.MyBuffs()) do
        local want = true
        if def.reach == "chosen" then
            want = false
            if not sample and br.Listed then
                local ok, listed = pcall(br.Listed, def, unit)
                want = ok and listed and true or false
            end
        elseif def.reach == "party" and not sample then
            -- your own party only (a raid subgroup)
            if br.Subgroup and unit ~= "player" then
                local ok, mine = pcall(br.Subgroup, "player")
                local ok2, theirs = pcall(br.Subgroup, unit)
                want = ok and ok2 and mine == theirs
            end
        end
        if want then out[#out + 1] = def end
    end
    return out
end
MB.Candidates = Candidates

-- ----------------------------------------------------------------------------
-- Everyone's buffs: who in the group gives what
-- ----------------------------------------------------------------------------
local seen = {}             -- [key] = true: a talent buff seen on someone in the group
local roster = { at = -1 }  -- the givers, worked out once a tick
MB._seen = seen
local function Data()
    local z = Z()
    return z and z.BuffRemData
end
local function EachMember(fn)
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do fn("raid" .. i) end
    else
        fn("player")
        for i = 1, 4 do fn("party" .. i) end
    end
end
local ClassOf
-- { { def = family, subs = { [subgroup] = true } }, ... }: the buffs someone
-- here can give, and in which subgroups a giver stands (the party-only ones)
function MB.Givers()
    local now = GetTime and GetTime() or 0
    if roster.at == now and roster.list then return roster.list end
    local br, D = BR(), Data()
    local list = {}
    if not (br and D and D.BUFFS) then roster.at, roster.list = now, list return list end
    local byClass = {}
    EachMember(function(u)
        if not (UnitExists and UnitExists(u)) then return end
        if UnitIsConnected then
            local okC, on = pcall(UnitIsConnected, u)
            if not okC or Hidden(on) or not on then return end
        end
        local cls = ClassOf(u)
        if not cls then return end
        local subs = byClass[cls] or {}
        byClass[cls] = subs
        local okS, sub = pcall(br.Subgroup or function() return 1 end, u)
        subs[(okS and sub) or 1] = true
    end)
    local me = br.PlayerClass and br.PlayerClass()
    for _, def in ipairs(D.BUFFS) do
        local subs = byClass[def.class]
        if not subs then seen[def.key] = nil end
        if subs and (def.reach == "raid" or def.reach == "party") and not def.item then
            local mine = (def.class == me) and br.Gives and br.Gives(def)
            if (not def.talent) or seen[def.key] or mine then
                list[#list + 1] = { def = def, subs = subs }
            end
        end
    end
    roster.at, roster.list = now, list
    return list
end
function MB.ForgetRoster() roster.at = -1 end

-- the names of a unit's buffs (a set), or nil when the game hides them
local function UnitBuffNames(unit)
    local names = {}
    local fn = _G.UnitBuff
    if fn then
        for i = 1, 40 do
            local ok, name = pcall(fn, unit, i)
            if not ok then return nil end
            if name == nil then break end
            if Hidden(name) then return nil end
            names[name] = true
        end
        return names
    end
    local z = Z()
    if not (z and z.ReadAura) then return nil end
    for i = 1, 40 do
        local a = z.ReadAura(unit, i, "HELPFUL")
        if a == false then return nil end
        if not a then break end
        if (z.AuraFieldsHidden and z.AuraFieldsHidden(a)) or Hidden(a.name) then return nil end
        if a.name then names[a.name] = true end
    end
    return names
end
MB.UnitBuffNames = UnitBuffNames

ClassOf = function(unit)
    if not UnitClass then return nil end
    local ok, _, cls = pcall(UnitClass, unit)
    if not ok or Hidden(cls) then return nil end
    return cls
end

-- the icons a unit should show (a list of textures), or nil when unknown
function MB.Missing(unit, s)
    local br = BR()
    if not br then return nil end
    if not (UnitExists and UnitExists(unit)) then return nil end
    local okD, dead = pcall(UnitIsDeadOrGhost, unit)
    if not okD or Hidden(dead) or dead then return nil end
    if UnitIsConnected then
        local okC, on = pcall(UnitIsConnected, unit)
        if not okC or Hidden(on) or not on then return nil end
    end
    local cls = ClassOf(unit)
    local names = UnitBuffNames(unit)
    if not names then return nil end
    local function Has(def)
        for n in pairs(br.BuffNames(def)) do if names[n] then return true end end
        return false
    end
    -- a talent buff on anyone here: someone in the group has the talent
    local D = Data()
    for _, def in ipairs(D and D.BUFFS or {}) do
        if def.talent and not seen[def.key] and Has(def) then seen[def.key] = true MB.ForgetRoster() end
    end
    local defs = {}
    if MB.Whose(s) == "all" then
        local sub
        for _, g in ipairs(MB.Givers()) do
            local reach = true
            if g.def.reach == "party" then
                if sub == nil then
                    local okS, v = pcall(br.Subgroup or function() return 1 end, unit)
                    sub = (okS and v) or 1
                end
                reach = g.subs[sub] and true or false
            end
            if reach then defs[#defs + 1] = g.def end
        end
    else
        defs = Candidates(unit, false)
    end
    local out, limit = {}, MB.Limit(s)
    for _, def in ipairs(defs) do
        if MB.Wanted(s, def) and ((not def.classes) or (cls and def.classes[cls])) and not Has(def) then
            out[#out + 1] = (br.Icon_ and br.Icon_(def)) or def.icon or ICON_FALLBACK
            if #out >= limit then break end
        end
    end
    return out
end

-- the same for a preview sample (its own buff list and class)
function MB.MissingSample(d, s)
    local br = BR()
    if not (br and type(d) == "table") then return {} end
    if d.status == "Dead" or d.online == false then return {} end
    local names = {}
    for _, a in ipairs(d.buffs or {}) do if a.name then names[a.name] = true end end
    local out, limit = {}, MB.Limit(s)
    local defs = Candidates(nil, true)
    if MB.Whose(s) == "all" then
        -- (the samples: every buff a group could give, talents included)
        defs = {}
        local D = Data()
        for _, def in ipairs(D and D.BUFFS or {}) do
            if (def.reach == "raid" or def.reach == "party") and not def.item then defs[#defs + 1] = def end
        end
    end
    for _, def in ipairs(defs) do
        if MB.Wanted(s, def) and ((not def.classes) or (d.class and def.classes[d.class])) then
            local has = false
            for n in pairs(br.BuffNames(def)) do if names[n] then has = true break end end
            if not has then
                out[#out + 1] = (br.Icon_ and br.Icon_(def)) or def.icon or ICON_FALLBACK
                if #out >= limit then break end
            end
        end
    end
    return out
end

-- ----------------------------------------------------------------------------
-- The icons on a cell
-- ----------------------------------------------------------------------------
local function Holder(frame, make)
    local h = rawget(frame, "MissingBuffs")
    if h or not make then return h end
    if InCombatLockdown and InCombatLockdown() and not frame.isPreview then return nil end
    h = CreateFrame("Frame", nil, frame)
    h:SetFrameLevel((frame:GetFrameLevel() or 1) + 12)
    h:EnableMouse(false)
    h.icons = {}
    frame.MissingBuffs = h
    return h
end

local function Layout(frame, s)
    local h = Holder(frame, s ~= nil)
    if not h then return end
    if not s then h:Hide() return end
    local size, point = MB.Size(s), MB.Point(s)
    local limit = MB.Limit(s)
    local step = size + MB.Spacing(s)
    -- which way they grow: "auto" - right-hand corners to the left, the
    -- rest to the right (as it always was)
    local grow = MB.Grow(s)
    local dx, dy = 0, 0
    if grow == "auto" then dx = point:find("RIGHT") and -1 or 1
    elseif grow == "left" then dx = -1
    elseif grow == "right" then dx = 1
    elseif grow == "up" then dy = 1
    else dy = -1 end
    local inset = 2
    h:ClearAllPoints()
    h:SetSize(dx ~= 0 and limit * step or size, dy ~= 0 and limit * step or size)
    local ox = (point == "CENTER") and 0 or (point:find("RIGHT") and -inset or inset)
    local oy = point:find("TOP") and -inset or (point:find("BOTTOM") and inset or 0)
    local nx, ny = MB.Offset(s)
    h:SetPoint(point, frame, point, ox + nx, oy + ny)
    local anchor = (dx < 0 and "RIGHT") or (dx > 0 and "LEFT") or (dy > 0 and "BOTTOM") or "TOP"
    for i = 1, limit do
        local t = h.icons[i]
        if not t then
            t = h:CreateTexture(nil, "OVERLAY")
            ZacUI.Look.CropIcon(t)
            h.icons[i] = t
        end
        t:SetSize(size, size)
        t:ClearAllPoints()
        t:SetPoint(anchor, h, anchor, dx * (i - 1) * step, dy * (i - 1) * step)
    end
    for i = limit + 1, #h.icons do h.icons[i]:Hide() end
    h._limit = limit
    h:Show()
end
MB.Layout = Layout

local function Paint(frame, list)
    local h = rawget(frame, "MissingBuffs")
    if not h then return end
    local n = 0
    for i = 1, (h._limit or 0) do
        local t = h.icons[i]
        local tex = list and list[i]
        if t then
            if tex then t:SetTexture(tex) t:Show() n = n + 1 else t:Hide() end
        end
    end
    h._shown = n
end
MB.Paint = Paint

-- ----------------------------------------------------------------------------
-- Live cells
-- ----------------------------------------------------------------------------
local dirty, sweepAt = {}, 0
local ticker, ev

local function GroupCells(fn)
    for f in pairs(ns.unitButtons or {}) do
        if f.isGroupUnit then fn(f) end
    end
end

function MB.RefreshCell(f)
    local s = Settings(f.cfg)
    if not s then
        local h = rawget(f, "MissingBuffs")
        if h then h:Hide() end
        return
    end
    if not rawget(f, "MissingBuffs") then Layout(f, s) end
    local unit = f.unit
    if not (unit and f.IsVisible and f:IsVisible()) then Paint(f, nil) return end
    local when = MB.When(s)
    if when ~= "always" then
        local fighting = (InCombatLockdown and InCombatLockdown()) and true or false
        if (when == "ooc") == fighting then Paint(f, nil) return end
    end
    local ok, list = pcall(MB.Missing, unit, s)
    Paint(f, ok and list or nil)
end

local function AnyOn()
    if not FeatureOn() then return false end
    local db = ns.db
    if not db then return false end
    return Settings(db.party) ~= nil or Settings(db.raid) ~= nil
end
MB.AnyOn = AnyOn

local function Tick()
    local now = GetTime()
    local all = now >= sweepAt
    if all then sweepAt = now + 4 end
    GroupCells(function(f)
        if all or (f.unit and dirty[f.unit]) then MB.RefreshCell(f) end
    end)
    wipe(dirty)
end
MB.Tick = Tick

-- on / off: the ticker and the two events only while some group wants it
function MB.Apply()
    local on = AnyOn()
    if on then
        if not ev then
            ev = CreateFrame("Frame")
            ev:SetScript("OnEvent", function(_, event, unit)
                if event == "UNIT_AURA" then
                    if unit then dirty[unit] = true end
                else
                    -- the roster, the spellbook or the fight changed: all of them next tick
                    sweepAt = 0
                    MB.ForgetRoster()
                end
            end)
        end
        ev:RegisterEvent("UNIT_AURA")
        ev:RegisterEvent("GROUP_ROSTER_UPDATE")
        pcall(ev.RegisterEvent, ev, "SPELLS_CHANGED")
        pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
        pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_DISABLED")
        if not ticker then
            ticker = C_Timer.NewTicker(0.5, Tick)
            local z = Z()
            if z and z.Profiler and z.Profiler.TrackTicker then z.Profiler.TrackTicker(ticker, "UF.missingBuffs") end
        end
        sweepAt = 0
    else
        if ev then ev:UnregisterAllEvents() end
        if ticker then ticker:Cancel() ticker = nil end
        wipe(dirty)
    end
    -- every cell laid out (or put away) for its group's settings
    if not (InCombatLockdown and InCombatLockdown()) then
        GroupCells(function(f)
            local s = Settings(f.cfg)
            if s or rawget(f, "MissingBuffs") then Layout(f, s) end
            if not s then Paint(f, nil) end
        end)
    end
end
MB.Running = function() return ticker ~= nil end

-- ----------------------------------------------------------------------------
-- On top of Elements.lua and Preview.lua
-- ----------------------------------------------------------------------------
do
    local style = ns.StyleElements
    if style then
        ns.StyleElements = function(frame, ...)
            style(frame, ...)
            local s = Settings(frame.cfg)
            if s or rawget(frame, "MissingBuffs") then Layout(frame, s) end
        end
    end
    local PV = ns.UFPreview
    if PV and PV.Fill then
        local fill = PV.Fill
        PV.Fill = function(f, d, ...)
            fill(f, d, ...)
            local s = Settings(f.cfg)
            if s then
                Layout(f, s)
                Paint(f, MB.MissingSample(d, s))
            elseif rawget(f, "MissingBuffs") then
                Paint(f, nil)
                rawget(f, "MissingBuffs"):Hide()
            end
        end
    end
end

-- started with the group frames (each header's spawn), and on every
-- settings change; with the feature off neither makes anything
do
    local spawn = ns.SpawnHeader
    if spawn then
        ns.SpawnHeader = function(kind, ...)
            local r = spawn(kind, ...)
            if kind == "party" or kind == "raid" then pcall(MB.Apply) end
            return r
        end
    end
    local z = Z()
    if z and z.OnSettingsChanged then z.OnSettingsChanged(function() if ns.db then pcall(MB.Apply) end end) end
end

-- ----------------------------------------------------------------------------
-- The setting: Unit frames > Look, with Party or Raid picked
-- ----------------------------------------------------------------------------
-- which group the card sets: the preview's Party / Raid when it shows one,
-- else the one picked in the card (a window state, not a setting)
local function CurrentKind()
    local z = Z()
    local st = z and z.ConfigState and z.ConfigState()
    local m = st and st.preview and st.preview.modes
    local v = m and m["unitframes.frames"]
    if v == "party" or v == "raid" then return v, true end
    local pick = st and st.ufMissingKind
    return (pick == "party") and "party" or "raid", false
end

do
    local z = Z()
    z.AddPageTab("unitframes", "look", "Look", function(L)
        if not FeatureOn() or not ns.db then return end
        local kind, fromPreview = CurrentKind()
        local UI = z.UI
        local cfg = ns.db[kind]
        if type(cfg) ~= "table" then return end
        local s = type(cfg.missingBuffs) == "table" and cfg.missingBuffs or {}
        local function W()
            if type(cfg.missingBuffs) ~= "table" then cfg.missingBuffs = {} end
            return cfg.missingBuffs
        end
        local function Changed()
            MB.ForgetRoster()
            pcall(MB.Apply)
            if z.RefreshConfig then z.RefreshConfig() end
        end
        local function Drop(label, items, get, set, width)
            return UI.Field(L.current, label, function(h)
                return UI.Dropdown(h, { width = width or 200,
                    items = function() return items end,
                    selectedValue = get,
                    selected = function()
                        local v = get()
                        for _, it in ipairs(items) do if it.value == v then return it.text end end
                        return items[1].text
                    end,
                    onSelect = function(v) set(v) Changed() end })
            end, { width = width or 200 })
        end
        L:Card("Missing buffs on the party and raid frames")
        local br = BR()
        if not br then
            L:Desc("Needs ZacUI's buff reminders part (Zacui_BuffReminders): it knows who gives which buff.")
            L:EndCard()
            return
        end
        if not fromPreview then
            local st = z.ConfigState and z.ConfigState()
            L:Add(Drop("Frames", { { value = "raid", text = "Raid frames" }, { value = "party", text = "Party frames" } },
                function() return kind end,
                function(v) if st then st.ufMissingKind = v end end, 160), 8)
        end
        local on = UI.Checkbox(L.current, "Show them on each " .. (kind == "raid" and "raid" or "party") .. " frame",
            s.enabled == true, function(v)
                W().enabled = v or nil
                Changed()
            end, { tooltip = "A small icon on a member for each group buff they lack: yours (Fortitude, "
                .. "Arcane Intellect, the Mark, Battle Shout on your own party...) or, with everyone's buffs, "
                .. "any buff someone in the group gives." })
        L:Row(on, 17)
        local enabled = s.enabled == true
        local why = "Show them on each " .. (kind == "raid" and "raid" or "party") .. " frame"
        local kids = {}
        kids[#kids + 1] = Drop("Whose buffs", MB.WHOSE, function() return MB.Whose(s) end,
            function(v) W().whose = (v == "all") and "all" or nil end, 220)
        kids[#kids + 1] = Drop("Show", MB.WHEN, function() return MB.When(s) end,
            function(v) W().when = (v ~= "always") and v or nil end, 220)
        L:Dependent(kids, enabled, 2, nil, why)
        kids = {}
        kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = 8, max = 28, step = 1,
            value = MB.Size(s), label = "Icon size", format = function(v) return v .. " px" end,
            onChange = function(v) W().size = (v ~= MB.DEFAULTS.size) and v or nil Changed() end })
        kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = 1, max = 8, step = 1,
            value = MB.Limit(s), label = "Icons at most",
            onChange = function(v) W().limit = (v ~= MB.DEFAULTS.limit) and v or nil Changed() end })
        kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = 0, max = 10, step = 1,
            value = MB.Spacing(s), label = "Gap between icons", format = function(v) return v .. " px" end,
            onChange = function(v) W().spacing = (v ~= MB.DEFAULTS.spacing) and v or nil Changed() end })
        kids[#kids + 1] = Drop("Corner", MB.POINTS, function() return MB.Point(s) end,
            function(v) W().point = (v ~= MB.DEFAULTS.point) and v or nil end, 160)
        kids[#kids + 1] = Drop("Grow", MB.GROW, function() return MB.Grow(s) end,
            function(v) W().grow = (v ~= "auto") and v or nil end, 180)
        local nx, ny = MB.Offset(s)
        kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = -40, max = 40, step = 1,
            value = nx, label = "Nudge across", format = function(v) return v .. " px" end,
            onChange = function(v) W().x = (v ~= 0) and v or nil Changed() end })
        kids[#kids + 1] = UI.Slider(L.current, { width = 220, min = -40, max = 40, step = 1,
            value = ny, label = "Nudge up / down", format = function(v) return v .. " px" end,
            onChange = function(v) W().y = (v ~= 0) and v or nil Changed() end })
        L:Dependent(kids, enabled, 2, nil, why)
        -- each buff on or off
        local list = {}
        if MB.Whose(s) == "all" then
            local D = Data()
            for _, def in ipairs(D and D.BUFFS or {}) do
                if (def.reach == "raid" or def.reach == "party") and not def.item then list[#list + 1] = def end
            end
        else
            list = br.MyBuffs and br.MyBuffs() or {}
        end
        if #list == 0 then
            L:Desc("This character gives no group buffs, so there is nothing to show. Everyone's buffs shows the group's.")
        else
            local boxes = {}
            for _, d in ipairs(list) do
                local def = d
                boxes[#boxes + 1] = UI.Checkbox(L.current, def.label .. (def.talent and " (talent)" or ""),
                    MB.Wanted(s, def), function(v)
                        local w = W()
                        if type(w.skip) ~= "table" then w.skip = {} end
                        -- (saved only where it differs from the buff's own default)
                        local dflt = true
                        if MB.Whose(w) == "all" then dflt = def.on ~= false end
                        if v == dflt then w.skip[def.key] = nil else w.skip[def.key] = not v end
                        if next(w.skip) == nil then w.skip = nil end
                        Changed()
                    end)
            end
            L:Dependent(boxes, enabled, 2, nil, why)
            if MB.Whose(s) == "all" then
                L:Desc("A buff counts when someone in the group can give it: Battle Shout and Trueshot Aura only "
                    .. "in that player's own subgroup. A talent's buff counts once it has been seen on anyone here "
                    .. "(or when it is yours). Buffs for chosen people only (Thorns, Soulstone, Fear Ward) are not listed.")
            else
                L:Desc("The buffs your class gives that you know - a talent's buff once you have the talent. "
                    .. "Thorns and Soulstones only on the people you picked for them.")
            end
        end
        if not fromPreview then L:Desc("Pick Party or Raid in the preview above to see them on the samples.") end
        L:EndCard()
    end)
    z.AddMenuKeywords("unitframes", "missing buffs buff icons raid party fortitude intellect mark shout "
        .. "spirit trueshot everyone class buffs talent specced")
end
