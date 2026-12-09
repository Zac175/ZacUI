-- ============================================================================
-- Zacui_UnitFrames - Spots.lua
-- BUFF SPOTS on the party and raid frames (2026-12-06, Zac: "do all of it"
-- after the side by side with EllesmereUI: ZacUI's own group frames could
-- filter auras but had no way to give ONE buff its own place on a frame).
-- A spot is a small icon or a coloured square in one of nine places on each
-- frame, lit while the member has a buff or debuff you named: a priest's
-- Renew in the top left corner, Weakened Soul as a red square in the bottom
-- right, a druid's two HoTs in two corners. Your own list, per group
-- (cfg.spots = { enabled, size, list = { { spell, spot, show, color, mine,
-- debuff, count, sweep } } }); a spot named twice shows the first one in
-- the list that the member has.
--
-- OFF until switched on (Unit frames > Look, with Party or Raid picked), so
-- a frame without it is built, styled and laid out exactly as before:
-- nothing here runs for it beyond a nil check.
--
-- Wired in from the outside like MissingBuffs.lua: this file wraps
-- ns.StyleElements (the holder laid out) and the preview's Fill (the
-- samples wear every spot of the list), so Elements.lua is not touched.
--
-- COST: UNIT_AURA only marks the unit. A 0.2 s ticker (only while the
-- feature is on somewhere) repaints the marked frames, and every few
-- seconds all of them (raid tokens move). A repaint is one walk of the
-- member's buffs, and of the debuffs only when the list names one.
--
-- SECRET-SAFE (WoW Forever): an aura whose name the game hides is passed
-- over - it cannot be matched to a name - and the rest are still read.
-- ============================================================================
local _, ns = ...

local OWN_ID = "uf_buff_spots"
local ICON_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"

local SP = {}
ns.Spots = SP

SP.DEFAULT_SIZE = 10
SP.MAX = 12                 -- entries a list may hold
SP.POINTS = {
    { value = "TOPLEFT", text = "Top left" },
    { value = "TOP", text = "Top" },
    { value = "TOPRIGHT", text = "Top right" },
    { value = "LEFT", text = "Left" },
    { value = "CENTER", text = "Centre" },
    { value = "RIGHT", text = "Right" },
    { value = "BOTTOMLEFT", text = "Bottom left" },
    { value = "BOTTOM", text = "Bottom" },
    { value = "BOTTOMRIGHT", text = "Bottom right" },
}
SP.SHOWS = {
    { value = "icon", text = "The spell's icon" },
    { value = "square", text = "A coloured square" },
}
local POINT_OK, POINT_TEXT = {}, {}
for _, p in ipairs(SP.POINTS) do POINT_OK[p.value] = true POINT_TEXT[p.value] = p.text end
SP.POINT_TEXT = POINT_TEXT

local function Z() return _G.ZacUI end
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
    local s = type(cfg) == "table" and cfg.spots
    if type(s) ~= "table" or not s.enabled or type(s.list) ~= "table" then return nil end
    if not FeatureOn() then return nil end
    return s
end
SP.Settings = Settings
function SP.Size(s) return math.max(4, math.min(28, tonumber(s and s.size) or SP.DEFAULT_SIZE)) end
function SP.Spot(e) local p = e and e.spot return POINT_OK[p] and p or "TOPLEFT" end
function SP.Show(e) return (e and e.show == "square") and "square" or "icon" end
function SP.Colour(e)
    local c = e and e.color
    if type(c) == "table" and tonumber(c[1]) and tonumber(c[2]) and tonumber(c[3]) then return c[1], c[2], c[3] end
    return 0.20, 0.90, 0.30
end

-- the spell a line names: its number when it is one, else its name in lower case
local function KeyOf(e)
    local sp = e and e.spell
    if type(sp) == "number" then return sp, nil end
    if type(sp) == "string" then
        local s = sp:gsub("^%s+", ""):gsub("%s+$", "")
        if s == "" then return nil, nil end
        local n = tonumber(s)
        if n then return n, nil end
        return nil, s:lower()
    end
    return nil, nil
end
SP.KeyOf = KeyOf

-- the name and icon of a spell by number, when this game has it
local function SpellInfo(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, id)
        if ok and type(info) == "table" and info.name then return info.name, info.iconID end
    end
    if GetSpellInfo then
        local ok, name, _, icon = pcall(GetSpellInfo, id)
        if ok and name then return name, icon end
    end
    return nil, nil
end
SP.SpellInfo = SpellInfo

-- a line's name for the list, and an icon for the samples
function SP.Label(e)
    local id, name = KeyOf(e)
    if id then return (SpellInfo(id)) or ("Spell " .. id) end
    if name then return (tostring(e.spell):gsub("^%s+", ""):gsub("%s+$", "")) end
    return "?"
end
function SP.SampleIcon(e)
    if e and e.icon then return e.icon end
    local id = KeyOf(e)
    if id then
        local _, icon = SpellInfo(id)
        if icon then return icon end
    elseif e and type(e.spell) == "string" then
        local _, icon = SpellInfo(e.spell)
        if icon then return icon end
    end
    return ICON_FALLBACK
end

-- ----------------------------------------------------------------------------
-- The lists a class would start from: its own spells by number, so every
-- language gets the right names. A spell this game does not have is left out.
-- ----------------------------------------------------------------------------
SP.STARTERS = {
    PRIEST = {
        { id = 139, spot = "TOPLEFT" },                                        -- Renew
        { id = 17, spot = "TOPRIGHT" },                                        -- Power Word: Shield
        { id = 6788, spot = "BOTTOMRIGHT", show = "square", color = { 0.90, 0.20, 0.20 }, debuff = true, mine = false },  -- Weakened Soul
        { id = 41635, spot = "BOTTOMLEFT" },                                   -- Prayer of Mending
    },
    DRUID = {
        { id = 774, spot = "TOPLEFT" },                                        -- Rejuvenation
        { id = 8936, spot = "TOPRIGHT" },                                      -- Regrowth
        { id = 33763, spot = "BOTTOMLEFT", count = true },                     -- Lifebloom
        { id = 48438, spot = "BOTTOMRIGHT" },                                  -- Wild Growth
    },
    PALADIN = {
        { id = 53563, spot = "TOPLEFT" },                                      -- Beacon of Light
        { id = 25771, spot = "BOTTOMRIGHT", show = "square", color = { 0.90, 0.20, 0.20 }, debuff = true, mine = false }, -- Forbearance
    },
    SHAMAN = {
        { id = 974, spot = "TOPLEFT", count = true },                          -- Earth Shield
        { id = 61295, spot = "TOPRIGHT" },                                     -- Riptide
    },
}
-- new lines for this character's class (those of them this game has, and the list does not hold yet)
function SP.Starters(list)
    local cls
    if UnitClass then local ok, _, c = pcall(UnitClass, "player") if ok and not Hidden(c) then cls = c end end
    local out = {}
    local have = {}
    for _, e in ipairs(list or {}) do
        local id, name = KeyOf(e)
        if id then
            have[id] = true
            local n = SpellInfo(id)
            if n then have[n:lower()] = true end
        elseif name then have[name] = true end
    end
    for _, st in ipairs(SP.STARTERS[cls or ""] or {}) do
        local name, icon = SpellInfo(st.id)
        if name and not have[st.id] and not have[name:lower()] then
            out[#out + 1] = { spell = name, spot = st.spot, show = st.show, color = st.color and { st.color[1], st.color[2], st.color[3] } or nil,
                mine = (st.mine == nil) and true or st.mine, debuff = st.debuff or nil, count = st.count or nil, icon = icon }
        end
    end
    return out
end

-- ----------------------------------------------------------------------------
-- What a member wears
-- ----------------------------------------------------------------------------
-- one aura: name, icon, count, duration, expiration, mine, spell number, the
-- aura itself (the newer games). nil = no more; false = cannot be read at
-- all; true = this one is hidden, pass over it.
local function Read(unit, i, harmful)
    local fn = harmful and _G.UnitDebuff or _G.UnitBuff
    if fn then
        local ok, name, icon, count, _, dur, exp, src, _, _, id = pcall(fn, unit, i)
        if not ok then return false end
        if name == nil then return nil end
        if Hidden(name) then return true end
        return name, icon, count, dur, exp, (not Hidden(src)) and src == "player", id
    end
    local z = Z()
    if not (z and z.ReadAura) then return false end
    local a = z.ReadAura(unit, i, harmful and "HARMFUL" or "HELPFUL")
    if a == false then return false end
    if not a then return nil end
    if Hidden(a.name) or a.name == nil then return true end
    local mine = z.AuraIsMine and z.AuraIsMine(a) or false
    local id = a.spellId
    if Hidden(id) then id = nil end
    return a.name, a.icon, a.applications, a.duration, a.expirationTime, mine, id, a
end

-- the list sorted out once per settings table: which names and numbers to
-- look for among the buffs and among the debuffs
local plans = setmetatable({}, { __mode = "k" })
local function Plan(s)
    local p = plans[s]
    local list = s.list
    if p and p.n == #list and p.rev == s._rev then return p end
    p = { n = #list, rev = s._rev, help = {}, harm = {}, anyHelp = false, anyHarm = false, spots = {}, sweep = false, count = false }
    for i, e in ipairs(list) do
        if i > SP.MAX then break end
        local id, name = KeyOf(e)
        local key = id or name
        if key then
            local t = e.debuff and p.harm or p.help
            t[key] = t[key] or {}
            t[key][#t[key] + 1] = i
            if e.debuff then p.anyHarm = true else p.anyHelp = true end
            p.spots[SP.Spot(e)] = true
            if e.sweep then p.sweep = true end
            if e.count then p.count = true end
        end
    end
    plans[s] = p
    return p
end
SP.Plan = Plan
-- (the settings page changed a list in place)
function SP.Touch(s) if type(s) == "table" then s._rev = (tonumber(s._rev) or 0) + 1 end end

-- which line of the list each spot shows for a unit: found[spot] = { i =
-- line, icon, count, dur, exp, aura }, the lowest line winning a spot
local found = {}
local function Walk(unit, p, s, harmful)
    local want = harmful and p.harm or p.help
    for i = 1, 40 do
        local name, icon, count, dur, exp, mine, id, aura = Read(unit, i, harmful)
        if name == nil or name == false then break end
        if name ~= true then
            local hits = want[name:lower()]
            local hits2 = id and want[id]
            for pass = 1, 2 do
                local h = (pass == 1) and hits or hits2
                if h then
                    for _, li in ipairs(h) do
                        local e = s.list[li]
                        if e and (mine or e.mine == false) then
                            local spot = SP.Spot(e)
                            local cur = found[spot]
                            if not cur then cur = {} found[spot] = cur end
                            if not cur.i or li < cur.i then
                                cur.i, cur.icon, cur.count, cur.dur, cur.exp, cur.aura = li, icon, count, dur, exp, aura
                            end
                        end
                    end
                end
            end
        end
    end
end

function SP.Wearing(unit, s)
    for _, c in pairs(found) do c.i = nil c.aura = nil end
    if not (UnitExists and UnitExists(unit)) then return found end
    local p = Plan(s)
    if p.anyHelp then Walk(unit, p, s, false) end
    if p.anyHarm then Walk(unit, p, s, true) end
    return found
end

-- ----------------------------------------------------------------------------
-- The spots on a frame
-- ----------------------------------------------------------------------------
local INSET = { TOPLEFT = { 1, -1 }, TOP = { 0, -1 }, TOPRIGHT = { -1, -1 }, LEFT = { 1, 0 }, CENTER = { 0, 0 },
    RIGHT = { -1, 0 }, BOTTOMLEFT = { 1, 1 }, BOTTOM = { 0, 1 }, BOTTOMRIGHT = { -1, 1 } }

local function Holder(frame, make)
    local h = rawget(frame, "BuffSpots")
    if h or not make then return h end
    if InCombatLockdown and InCombatLockdown() and not frame.isPreview then return nil end
    h = CreateFrame("Frame", nil, frame)
    h:SetAllPoints(frame)
    h:SetFrameLevel((frame:GetFrameLevel() or 1) + 11)
    h:EnableMouse(false)
    h.spots = {}
    frame.BuffSpots = h
    return h
end

local function Layout(frame, s)
    local h = Holder(frame, s ~= nil)
    if not h then return end
    if not s then h:Hide() return end
    local p = Plan(s)
    local size = SP.Size(s)
    for spot in pairs(p.spots) do
        local w = h.spots[spot]
        if not w then
            w = { tex = h:CreateTexture(nil, "OVERLAY"), edge = h:CreateTexture(nil, "ARTWORK") }
            w.edge:SetColorTexture(0, 0, 0, 1)
            w.tex:Hide() w.edge:Hide()
            h.spots[spot] = w
        end
        local off = INSET[spot]
        w.edge:SetSize(size + 2, size + 2)
        w.edge:ClearAllPoints()
        w.edge:SetPoint(spot, h, spot, off[1], off[2])
        w.tex:SetSize(size, size)
        w.tex:ClearAllPoints()
        w.tex:SetPoint("CENTER", w.edge, "CENTER", 0, 0)
        if p.count and not w.count then
            w.count = ns.UI:FS(h, 9)
            w.count:SetPoint("CENTER", w.tex, "CENTER", 0, 0)
            w.count:Hide()
        end
        if p.sweep and not w.cd then
            local cd = CreateFrame("Cooldown", nil, h, "CooldownFrameTemplate")
            cd:SetAllPoints(w.tex)
            if cd.SetDrawEdge then cd:SetDrawEdge(false) end
            if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
            if cd.SetReverse then cd:SetReverse(true) end
            cd.noCooldownCount = true
            cd:Hide()
            w.cd = cd
        end
    end
    -- a spot no line names any more is put away
    for spot, w in pairs(h.spots) do
        if not p.spots[spot] then
            w.tex:Hide() w.edge:Hide()
            if w.count then w.count:Hide() end
            if w.cd then w.cd:Hide() end
        end
    end
    h:Show()
end
SP.Layout = Layout

-- one spot from plain values (a live frame and a sample)
local function PaintSpot(w, e, icon, count, dur, exp, unit, aura)
    if not e then
        w.tex:Hide() w.edge:Hide()
        if w.count then w.count:Hide() end
        if w.cd then w.cd:Hide() end
        w._line = nil
        return
    end
    if SP.Show(e) == "square" then
        local r, g, b = SP.Colour(e)
        w.tex:SetColorTexture(r, g, b, 1)
        w.tex:SetTexCoord(0, 1, 0, 1)
    else
        w.tex:SetTexture(icon or SP.SampleIcon(e))
        local z = Z()
        if z and z.Look and z.Look.CropIcon then z.Look.CropIcon(w.tex) else w.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end
    w.tex:Show() w.edge:Show()
    if w.count then
        local n = (e.count and not Hidden(count)) and tonumber(count) or nil
        if n and n > 1 then w.count:SetText(n) w.count:Show() else w.count:Hide() end
    end
    if w.cd then
        local shown = false
        if e.sweep then
            local z = Z()
            if aura and unit and z and z.ShowAuraTimer then
                shown = z.ShowAuraTimer(w.cd, unit, aura) and true or false
            elseif not Hidden(dur) and not Hidden(exp) and tonumber(dur) and tonumber(exp) and dur > 0 then
                w.cd:SetCooldown(exp - dur, dur)
                shown = true
            end
        end
        if shown then w.cd:Show() else w.cd:Hide() end
    end
end

local function Paint(frame, s, wearing, unit)
    local h = rawget(frame, "BuffSpots")
    if not h then return 0 end
    local n = 0
    for spot, w in pairs(h.spots) do
        local c = wearing and wearing[spot]
        local e = c and c.i and s and s.list[c.i]
        if e then
            PaintSpot(w, e, c.icon, c.count, c.dur, c.exp, unit, c.aura)
            n = n + 1
        else
            PaintSpot(w, nil)
        end
    end
    h._shown = n
    return n
end
SP.Paint = Paint

-- a sample wears every spot of the list (the first line of each), so the
-- places and looks can be seen while they are set
local sample = {}
function SP.PaintSample(frame, s)
    for _, c in pairs(sample) do c.i = nil end
    for i, e in ipairs(s.list) do
        if i > SP.MAX then break end
        local id, name = KeyOf(e)
        if id or name then
            local spot = SP.Spot(e)
            local c = sample[spot]
            if not c then c = {} sample[spot] = c end
            if not c.i then c.i, c.icon, c.count = i, SP.SampleIcon(e), e.count and 3 or nil end
        end
    end
    return Paint(frame, s, sample, nil)
end

-- ----------------------------------------------------------------------------
-- Live frames
-- ----------------------------------------------------------------------------
local dirty, sweepAt = {}, 0
local ticker, ev

local function GroupCells(fn)
    for f in pairs(ns.unitButtons or {}) do
        if f.isGroupUnit then fn(f) end
    end
end

function SP.RefreshCell(f)
    local s = Settings(f.cfg)
    if not s then
        local h = rawget(f, "BuffSpots")
        if h then h:Hide() end
        return
    end
    if not rawget(f, "BuffSpots") then Layout(f, s) end
    local unit = f.unit
    if not (unit and f.IsVisible and f:IsVisible()) then Paint(f, s, nil) return end
    local ok, wearing = pcall(SP.Wearing, unit, s)
    Paint(f, s, ok and wearing or nil, unit)
end

local function AnyOn()
    if not FeatureOn() then return false end
    local db = ns.db
    if not db then return false end
    return Settings(db.party) ~= nil or Settings(db.raid) ~= nil
end
SP.AnyOn = AnyOn

local function Tick()
    local now = GetTime()
    local all = now >= sweepAt
    if all then sweepAt = now + 3 end
    GroupCells(function(f)
        if all or (f.unit and dirty[f.unit]) then SP.RefreshCell(f) end
    end)
    wipe(dirty)
end
SP.Tick = Tick

-- on / off: the ticker and the events only while some group wants it
function SP.Apply()
    local on = AnyOn()
    if on then
        if not ev then
            ev = CreateFrame("Frame")
            ev:SetScript("OnEvent", function(_, event, unit)
                if event == "UNIT_AURA" then
                    if unit then dirty[unit] = true end
                else
                    sweepAt = 0   -- the roster changed, or a fight ended: all of them next tick
                end
            end)
        end
        ev:RegisterEvent("UNIT_AURA")
        ev:RegisterEvent("GROUP_ROSTER_UPDATE")
        pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
        if not ticker then
            ticker = C_Timer.NewTicker(0.2, Tick)
            local z = Z()
            if z and z.Profiler and z.Profiler.TrackTicker then z.Profiler.TrackTicker(ticker, "UF.buffSpots") end
        end
        sweepAt = 0
    else
        if ev then ev:UnregisterAllEvents() end
        if ticker then ticker:Cancel() ticker = nil end
        wipe(dirty)
    end
    -- every frame laid out (or put away) for its group's settings
    if not (InCombatLockdown and InCombatLockdown()) then
        GroupCells(function(f)
            local s = Settings(f.cfg)
            if s or rawget(f, "BuffSpots") then Layout(f, s) end
            if not s then Paint(f, nil, nil) end
        end)
    end
end
SP.Running = function() return ticker ~= nil end

-- ----------------------------------------------------------------------------
-- On top of Elements.lua and Preview.lua
-- ----------------------------------------------------------------------------
do
    local style = ns.StyleElements
    if style then
        ns.StyleElements = function(frame, ...)
            style(frame, ...)
            local s = Settings(frame.cfg)
            if s or rawget(frame, "BuffSpots") then Layout(frame, s) end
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
                SP.PaintSample(f, s)
            elseif rawget(f, "BuffSpots") then
                Paint(f, nil, nil)
                rawget(f, "BuffSpots"):Hide()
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
            if kind == "party" or kind == "raid" then pcall(SP.Apply) end
            return r
        end
    end
    local z = Z()
    if z and z.OnSettingsChanged then z.OnSettingsChanged(function() if ns.db then pcall(SP.Apply) end end) end
    -- (the unit frames' own "settings changed": a profile switch brings another list)
    local apply = ns.ApplySettings
    if apply then
        ns.ApplySettings = function(...)
            apply(...)
            if ns.db then
                SP.Touch(ns.db.party and ns.db.party.spots)
                SP.Touch(ns.db.raid and ns.db.raid.spots)
                pcall(SP.Apply)
            end
        end
    end
end

-- ----------------------------------------------------------------------------
-- The setting: Unit frames > Look, with Party or Raid picked
-- ----------------------------------------------------------------------------
local function CurrentKind()
    local z = Z()
    local st = z and z.ConfigState and z.ConfigState()
    local m = st and st.preview and st.preview.modes
    local v = m and m["unitframes.frames"]
    if v == "party" or v == "raid" then return v end
    return nil
end

-- a new line from what was typed (a name or a number); nil when nothing was
function SP.NewLine(text, list)
    local s = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil end
    if #(list or {}) >= SP.MAX then return nil end
    local e = { spell = tonumber(s) or s, spot = "TOPLEFT", mine = true }
    -- the first place no line has yet
    local taken = {}
    for _, x in ipairs(list or {}) do taken[SP.Spot(x)] = true end
    for _, p in ipairs(SP.POINTS) do
        if not taken[p.value] then e.spot = p.value break end
    end
    local _, icon = SpellInfo(e.spell)
    e.icon = icon
    return e
end

do
    local z = Z()
    z.AddPageTab("unitframes", "look", "Look", function(L)
        if not FeatureOn() or not ns.db then return end
        local kind = CurrentKind()
        if not kind then return end
        local UI = z.UI
        local M, F = UI.M, UI.F
        local cfg = ns.db[kind]
        if type(cfg) ~= "table" then return end
        local s = type(cfg.spots) == "table" and cfg.spots or {}
        local function W()
            if type(cfg.spots) ~= "table" then cfg.spots = {} end
            if type(cfg.spots.list) ~= "table" then cfg.spots.list = {} end
            return cfg.spots
        end
        local function Changed()
            SP.Touch(cfg.spots)
            pcall(SP.Apply)
            if z.RefreshConfig then z.RefreshConfig() end
        end
        local what = (kind == "raid") and "raid" or "party"
        L:Card("Buff spots on each " .. what .. " frame")
        local on = UI.Checkbox(L.current, "Show a small icon or square while a member has a buff or debuff I name",
            s.enabled == true, function(v)
                W().enabled = v or nil
                Changed()
            end, { tooltip = "One buff, one place: Renew in a corner, Weakened Soul as a red square in another. "
                .. "Each line below is a spell, where it sits and how it looks. Two lines on the same place: the first one the member has wins." })
        L:Row(on, 17)
        local list = type(s.list) == "table" and s.list or {}
        local rowW = math.min(560, L:Room())
        for i, e in ipairs(list) do
            if i > SP.MAX then break end
            local row = UI.Holder(L.current)
            row:SetSize(rowW, M.DROPDOWN_H + 2)
            local del = UI.Button(row, "x", { width = 16, height = 14, size = F.SMALL, tooltip = "Removes this line.",
                onClick = function() table.remove(W().list, i) Changed() end })
            del:SetPoint("RIGHT", row, "RIGHT", 0, 0)
            local pick = UI.ColorPicker(row, { label = "",
                get = function() return SP.Colour(e) end,
                set = function(r, g, b) if r then e.color = { r, g, b } Changed() end end })
            pick:SetPoint("RIGHT", del, "LEFT", -8, 0)
            local show = UI.Dropdown(row, { width = 132,
                items = function() return SP.SHOWS end,
                selectedValue = function() return SP.Show(e) end,
                selected = function() return SP.Show(e) == "square" and SP.SHOWS[2].text or SP.SHOWS[1].text end,
                onSelect = function(v) e.show = (v == "square") and "square" or nil Changed() end })
            show:SetPoint("RIGHT", pick, "LEFT", -6, 0)
            local spot = UI.Dropdown(row, { width = 104,
                items = function() return SP.POINTS end,
                selectedValue = function() return SP.Spot(e) end,
                selected = function() return POINT_TEXT[SP.Spot(e)] end,
                onSelect = function(v) e.spot = v Changed() end })
            spot:SetPoint("RIGHT", show, "LEFT", -6, 0)
            -- the name takes the room that is left, and is cut there rather than run under the boxes
            local label = SP.Label(e) .. (e.debuff and "  (debuff)" or "")
            local fs = UI.Font(row, F.LABEL, { text = label, cat = "text", key = "white" })
            fs:SetPoint("LEFT", row, "LEFT", 0, 0)
            fs:SetPoint("RIGHT", spot, "LEFT", -8, 0)
            fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
            L:Row(row, M.DROPDOWN_H + 6)
            -- the smaller choices of a line, under it
            local more = UI.Holder(L.current)
            more:SetSize(rowW, 16)
            local mine = UI.Checkbox(more, "Mine only", e.mine ~= false, function(v) e.mine = v and true or false Changed() end,
                { tooltip = "Only when you cast it. Untick for something anyone puts on them (Weakened Soul, Forbearance)." })
            mine:SetPoint("LEFT", more, "LEFT", 12, 0)
            local debuff = UI.Checkbox(more, "Debuff", e.debuff == true, function(v) e.debuff = v or nil Changed() end,
                { tooltip = "Tick when the spell is a debuff on the member, not a buff." })
            debuff:SetPoint("LEFT", mine, "RIGHT", 16, 0)
            local count = UI.Checkbox(more, "Stacks", e.count == true, function(v) e.count = v or nil Changed() end,
                { tooltip = "Shows how many stacks they have, when more than one." })
            count:SetPoint("LEFT", debuff, "RIGHT", 16, 0)
            local sweep = UI.Checkbox(more, "Sweep", e.sweep == true, function(v) e.sweep = v or nil Changed() end,
                { tooltip = "A dark sweep over the spot as the spell runs out." })
            sweep:SetPoint("LEFT", count, "RIGHT", 16, 0)
            L:Row(more, 20)
        end
        if #list == 0 then L:Desc("No lines yet.") end
        if #list < SP.MAX then
            local add = UI.Holder(L.current)
            add:SetSize(rowW, M.EDIT_H or 20)
            local box = UI.EditBox(add, { width = 220, text = "",
                onEnter = function(t)
                    local e = SP.NewLine(t, W().list)
                    if e then table.insert(W().list, e) Changed() end
                end })
            box:SetPoint("LEFT", add, "LEFT", 0, 0)
            local hint = UI.Font(add, F.SMALL, { text = "A spell's name or number, then Enter", cat = "text", key = "gray" })
            hint:SetPoint("LEFT", box, "RIGHT", 8, 0)
            L:Row(add, (M.EDIT_H or 20) + 6)
            local starters = SP.Starters(list)
            if #starters > 0 then
                local names = {}
                for _, e in ipairs(starters) do names[#names + 1] = SP.Label(e) end
                local give = UI.Button(L.current, "Add my class's usual ones", { width = 190,
                    tooltip = table.concat(names, ", "),
                    onClick = function()
                        local l = W().list
                        for _, e in ipairs(SP.Starters(l)) do
                            if #l < SP.MAX then l[#l + 1] = e end
                        end
                        W().enabled = true
                        Changed()
                    end })
                L:Row(give, M.BUTTON_H + 4)
            end
        end
        local size = UI.Slider(L.current, { width = 220, min = 4, max = 28, step = 1,
            value = SP.Size(s), label = "Spot size", format = function(v) return v .. " px" end,
            onChange = function(v) W().size = (v ~= SP.DEFAULT_SIZE) and v or nil Changed() end })
        L:Row(size, M.SLIDER_H or 34)
        L:Desc("The preview's samples wear every spot of the list. On a live frame a spot lights only while the member has the spell.")
        L:EndCard()
    end)
    z.AddMenuKeywords("unitframes", "buff spots corner indicators hot hots renew rejuvenation shield weakened soul square raid party healer")
end
