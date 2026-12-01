-- NP_Scripts - the script/mod engine: user Lua running against ZacUI's
-- nameplates, modeled on Plater's two-tier system.
-- Part of ZacUI; load order is set by the TOC.
--
-- THE MODEL, faithfully Plater's:
--   MODS run on every plate, keyed to lifecycle hooks (Constructor,
--   Nameplate Added/Updated/Removed, Cast Start/Stop, Enter/Leave
--   Combat, Target Changed, Initialization).
--   SCRIPTS run on the plates that match a TRIGGER - a cast (spell id
--   or name), an aura, or an npc (id or name) - with OnShow when the
--   trigger starts matching, OnUpdate while it does, OnHide when it
--   stops.
--   EFFECTS (2026-11-30) are scripts with no code: the same triggers,
--   plus "health" (at or under a percent) and "target" (your target's
--   plate), and instead of hooks an `fx` table that NP_Effects wears on
--   the plate while the trigger matches. Kept in rules, run by the same
--   show / hide path below.
--   Any entry can be handed to someone else as a line of text
--   (Scripts.Share / Scripts.Import).
--
-- Every piece of user code is a full function literal, same shape
-- Plater uses:   function(self, unit, envTable, modTable) ... end
-- where self is the plate frame ZacUI built (self.healthBar, self.cast,
-- self.name, ...), unit is the unit token, envTable persists per
-- plate-per-script, modTable persists per script. Code compiles with
-- full API access; errors are caught, printed ONCE with the script's
-- name, and never take the nameplate engine down.

local ADDON_NAME = ...
-- Zacui_Nameplates is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end

-- shared state from earlier ZacUI files
local NP = ns.Nameplates
local Print = ns.Print

local Scripts = {}
NP.Scripts = Scripts

-- ============================================================
-- STORAGE
-- ============================================================
local MOD_HOOKS = {
    "Initialization", "Constructor",
    "Nameplate Added", "Nameplate Updated", "Nameplate Removed",
    "Cast Start", "Cast Stop",
    "Target Changed", "Enter Combat", "Leave Combat",
}
local SCRIPT_HOOKS = { "OnShow", "OnUpdate", "OnHide" }
Scripts.MOD_HOOKS = MOD_HOOKS
Scripts.SCRIPT_HOOKS = SCRIPT_HOOKS

local EXAMPLE = [[function(self, unit, envTable, modTable)
    -- self is the plate frame: self.healthBar, self.cast, self.name...
    -- envTable persists on this plate for this script; make your
    -- widgets once and reuse them:
    if not envTable.glow then
        envTable.glow = self.healthBar:CreateTexture(nil, "OVERLAY")
        envTable.glow:SetAllPoints()
        envTable.glow:SetColorTexture(1, 0, 0, 0.35)
        envTable.glow:SetBlendMode("ADD")
    end
    envTable.glow:Show()
end]]

local EXAMPLE_HIDE = [[function(self, unit, envTable, modTable)
    if envTable.glow then envTable.glow:Hide() end
end]]

local function SDB()
    ZacUIDB.npScripts = ZacUIDB.npScripts or {}
    local s = ZacUIDB.npScripts
    s.mods = s.mods or {}
    s.scripts = s.scripts or {}
    s.rules = s.rules or {}
    if not s.seeded then
        s.seeded = true
        s.scripts[#s.scripts + 1] = {
            name = "Example - red glow while casting",
            enabled = false,
            triggerKind = "cast",
            triggers = "116, Frostbolt",
            rev = 1,
            hooks = { OnShow = EXAMPLE, OnHide = EXAMPLE_HIDE },
        }
    end
    return s
end
Scripts.DB = SDB

-- ============================================================
-- COMPILER
-- ============================================================
-- compiled[entry] = { rev = n, fns = { [hook] = fn } }; the editor bumps
-- entry.rev on save, which invalidates here on the next lookup.
local compiled = setmetatable({}, { __mode = "k" })
local errOnce = {}

local function CompileHook(entry, hook, code)
    if not code or code == "" then return nil end
    local loader = loadstring or load
    local chunk, err = loader("return (" .. code .. ")",
        "ZacUI script: " .. (entry.name or "?") .. " / " .. hook)
    if not chunk then
        local key = tostring(entry) .. hook .. "compile"
        if not errOnce[key] then
            errOnce[key] = true
            Print("|cFFFF6666script '" .. (entry.name or "?") .. "' ("
                .. hook .. ") does not compile:|r " .. tostring(err))
        end
        return nil
    end
    local ok, fn = pcall(chunk)
    if not ok or type(fn) ~= "function" then
        local key = tostring(entry) .. hook .. "shape"
        if not errOnce[key] then
            errOnce[key] = true
            Print("|cFFFF6666script '" .. (entry.name or "?") .. "' ("
                .. hook .. ") must be a function(self, unit, envTable, "
                .. "modTable) ... end|r")
        end
        return nil
    end
    -- scripts see the full API plus ZNP (the nameplate engine itself)
    if setfenv then
        setfenv(fn, setmetatable({ ZNP = NP }, { __index = _G }))
    end
    return fn
end

-- an effect's two hooks: NP_Effects puts it on and takes it off
local function RuleHooks(entry)
    return {
        OnShow = function(f) if NP.Effects then NP.Effects.RuleShow(f, entry) end end,
        OnHide = function(f) if NP.Effects then NP.Effects.RuleHide(f, entry) end end,
    }
end

local function GetCompiled(entry)
    local c = compiled[entry]
    if c and c.rev == (entry.rev or 0) then return c.fns end
    local fns = {}
    if entry.fx then
        fns = RuleHooks(entry)
    else
        for hook, code in pairs(entry.hooks or {}) do
            fns[hook] = CompileHook(entry, hook, code)
        end
    end
    compiled[entry] = { rev = entry.rev or 0, fns = fns }
    return fns
end

function Scripts.Invalidate(entry)
    compiled[entry] = nil
    errOnce = {}
end

-- validate without running: returns ok, err for the editor's Check
function Scripts.CheckCode(code)
    if not code or code == "" then return true end
    local loader = loadstring or load
    local chunk, err = loader("return (" .. code .. ")", "check")
    if not chunk then return false, err end
    local ok, fn = pcall(chunk)
    if not ok then return false, tostring(fn) end
    if type(fn) ~= "function" then
        return false, "code must be a function(...) ... end literal"
    end
    return true
end

-- ============================================================
-- RUNNING
-- ============================================================
-- per-plate script state lives on the frame:
--   f._znpEnv[entry]    = envTable (persists for the plate's lifetime)
--   f._znpActive[entry] = script trigger currently matching
--   f._znpBuilt[entry]  = mod Constructor already ran on this frame
local function PlateState(f)
    f._znpEnv = f._znpEnv or setmetatable({}, { __mode = "k" })
    f._znpActive = f._znpActive or setmetatable({}, { __mode = "k" })
    f._znpBuilt = f._znpBuilt or setmetatable({}, { __mode = "k" })
    return f
end

local function Env(f, entry)
    local e = f._znpEnv[entry]
    if not e then
        e = {}
        f._znpEnv[entry] = e
    end
    return e
end

local function Call(entry, hook, fn, f, unit, envTable, modTable)
    if not fn then return end
    local ok, err = pcall(fn, f, unit, envTable, modTable)
    if not ok then
        local key = tostring(entry) .. hook .. "run"
        if not errOnce[key] then
            errOnce[key] = true
            Print("|cFFFF6666script '" .. (entry.name or "?") .. "' ("
                .. hook .. ") error:|r " .. tostring(err))
        end
    end
end

-- ---------- mods ----------
local function RunModHook(hook, f)
    local s = SDB()
    for _, mod in ipairs(s.mods) do
        if mod.enabled then
            local fns = GetCompiled(mod)
            mod._modTable = mod._modTable or {}
            if not mod._init and fns.Initialization then
                mod._init = true
                Call(mod, "Initialization", fns.Initialization,
                    nil, nil, nil, mod._modTable)
            end
            if f then
                PlateState(f)
                if not f._znpBuilt[mod] and fns.Constructor then
                    f._znpBuilt[mod] = true
                    Call(mod, "Constructor", fns.Constructor,
                        f, f.unit, Env(f, mod), mod._modTable)
                end
                if fns[hook] then
                    Call(mod, hook, fns[hook],
                        f, f.unit, Env(f, mod), mod._modTable)
                end
            elseif fns[hook] then
                Call(mod, hook, fns[hook], nil, nil, nil, mod._modTable)
            end
        end
    end
end

-- ---------- script triggers ----------
-- (cached on the entry for the text it was read from: a save bumps rev,
-- and an effect's extra conditions, which have no rev, change their text)
local function ParseTriggers(entry)
    if entry._trigRev == (entry.rev or 0) and entry._trig and entry._trigSrc == entry.triggers then
        return entry._trig
    end
    local t = { ids = {}, names = {} }
    for token in tostring(entry.triggers or ""):gmatch("[^,;]+") do
        token = token:match("^%s*(.-)%s*$")
        if token ~= "" then
            local n = tonumber(token)
            if n then t.ids[n] = true else t.names[token:lower()] = true end
        end
    end
    entry._trig, entry._trigRev, entry._trigSrc = t, entry.rev or 0, entry.triggers
    return t
end

-- This runs for every aura-triggered script on every plate every 0.5s
-- (and on each UNIT_AURA), so the filter list is a constant, a trigger
-- with nothing to match is answered without touching the unit, and a
-- name is lowercased only when the trigger has names to compare.
local AURA_FILTERS = { "HARMFUL", "HELPFUL" }

local function AuraMatches(unit, trig)
    local ids, names = trig.ids, trig.names
    local hasIds, hasNames = next(ids) ~= nil, next(names) ~= nil
    if not hasIds and not hasNames then return false end
    local getData = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    for fi = 1, #AURA_FILTERS do
        local filter = AURA_FILTERS[fi]
        for i = 1, 40 do
            local name, spellId
            if getData then
                local a
                if _G.ZACUI_MODERN then
                    -- (WoW Forever and Retail can refuse the read outright: as none)
                    local ok, r = pcall(getData, unit, i, filter)
                    a = ok and r or nil
                else
                    a = getData(unit, i, filter)
                end
                -- (WoW Forever hides auras in combat: read as none)
                if not a or (ns.AuraHidden and ns.AuraHidden(a)) then break end
                name, spellId = a.name, a.spellId
            elseif UnitAura then
                local n, _, _, _, _, _, _, _, _, sid =
                    UnitAura(unit, i, filter)
                if not n then break end
                name, spellId = n, sid
            else
                break
            end
            if spellId and hasIds and ids[spellId] then return true end
            if name and hasNames and names[name:lower()] then return true end
        end
    end
    return false
end

-- ---------- the "when"s that need no list, or a list of words ----------
-- raid marks by number (1 star ... 8 skull) or by name
local MARK = { star = 1, circle = 2, diamond = 3, triangle = 4, moon = 5, square = 6, cross = 7, x = 7, skull = 8 }
-- threat words -> the game's own status (0 on its list without aggro,
-- 1 above the tank but not tanking, 2 tanking but not highest, 3 tanking)
local THREAT = { none = { [0] = true }, pulling = { [1] = true }, losing = { [2] = true },
    aggro = { [2] = true, [3] = true } }
Scripts.MARKS = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }
Scripts.THREATS = { "aggro", "losing", "pulling", "none" }

-- a value the game may hide (WoW Forever): as none
local function Plain(v)
    if v == nil or (ns.IsSecret and ns.IsSecret(v)) then return nil end
    return v
end

local function MarkMatches(unit, trig)
    local mark = Plain(GetRaidTargetIndex and GetRaidTargetIndex(unit))
    if not mark then return false end
    -- (no list: any mark)
    if next(trig.ids) == nil and next(trig.names) == nil then return true end
    if trig.ids[mark] then return true end
    for name in pairs(trig.names) do
        if MARK[name] == mark then return true end
    end
    return false
end

local function ThreatMatches(unit, trig)
    if not UnitThreatSituation then return false end
    local status = Plain(UnitThreatSituation("player", unit))
    if type(status) ~= "number" then return false end
    -- (no list: it is on you)
    if next(trig.names) == nil and next(trig.ids) == nil then return status >= 2 end
    if trig.ids[status] then return true end
    for name in pairs(trig.names) do
        local set = THREAT[name]
        if set and set[status] then return true end
    end
    return false
end

local function Classified(unit, ...)
    local c = Plain(UnitClassification and UnitClassification(unit))
    if not c then return false end
    for i = 1, select("#", ...) do
        if c == select(i, ...) then return true end
    end
    return false
end

-- one "when" against one plate. cond: a script, an effect, or one of an
-- effect's extra conditions - anything with triggerKind and triggers.
local function CondMatches(cond, f, castID, castName)
    local trig = ParseTriggers(cond)
    local kind = cond.triggerKind or "cast"
    if kind == "cast" then
        if not f.cast or not f.cast:IsShown() then return false end
        local id = castID or f.cast.spellID
        local nm = castName or (f.cast.spell and f.cast.spell:GetText())
        return (id and trig.ids[id])
            or (nm and trig.names[tostring(nm):lower():gsub("%s*|c.*", "")])
            or false
    elseif kind == "aura" then
        return f.unit and AuraMatches(f.unit, trig) or false
    elseif kind == "target" then
        return (f.unit and UnitIsUnit(f.unit, "target")) and true or false
    elseif kind == "health" then
        -- at or under the percent given (the first number of the list),
        -- read off the plate's own bar, which the engine already keeps
        local limit = next(trig.ids)
        local bar = f.health
        if not (limit and bar and bar.GetValue) then return false end
        local _, max = bar:GetMinMaxValues()
        local value = bar:GetValue()
        if type(max) ~= "number" or type(value) ~= "number" or max <= 0 then return false end
        return value / max * 100 <= limit
    elseif kind == "boss" then
        -- (the engine keeps this on the plate: a boss by the game's own marking)
        return f.isBoss and true or false
    elseif kind == "elite" then
        return (f.unit and Classified(f.unit, "elite", "rareelite", "worldboss")) or false
    elseif kind == "rare" then
        return (f.unit and Classified(f.unit, "rare", "rareelite")) or false
    elseif kind == "player" then
        return (f.unit and Plain(UnitIsPlayer(f.unit))) and true or false
    elseif kind == "combat" then
        return (f.unit and Plain(UnitAffectingCombat(f.unit))) and true or false
    elseif kind == "mark" then
        return f.unit and MarkMatches(f.unit, trig) or false
    elseif kind == "threat" then
        return f.unit and ThreatMatches(f.unit, trig) or false
    elseif kind == "castme" then
        -- casting, and it is looking at you
        if not (f.unit and f.cast and f.cast:IsShown()) then return false end
        return Plain(UnitIsUnit(f.unit .. "target", "player")) and true or false
    else -- npc
        if not f.unit then return false end
        -- the engine caches the id on the plate when the unit binds; only
        -- an undressed plate has to split the GUID here
        local npcId = f.npcId
        if npcId == nil then npcId = NP.NpcIdFromUnit(f.unit) end
        if npcId and trig.ids[npcId] then return true end
        local nm = NP.SafeName(f.unit)
        return (nm and trig.names[nm:lower()]) or false
    end
end

-- A script has one "when". An effect can have more (entry.also, each
-- with its own kind and list), joined by entry.join: "any" = one of them
-- is enough, anything else = all of them. Each can be turned round with
-- `neg` ("not my target", "health NOT at or under 35" = above it).
local function ScriptMatches(script, f, castID, castName)
    local hit = CondMatches(script, f, castID, castName)
    if script.neg then hit = not hit end
    local also = script.also
    if type(also) ~= "table" or #also == 0 then return hit and true or false end
    local any = script.join == "any"
    if any and hit then return true end
    if not any and not hit then return false end
    for i = 1, #also do
        local c = also[i]
        if type(c) == "table" then
            local h = CondMatches(c, f, castID, castName)
            if c.neg then h = not h end
            if any and h then return true end
            if not any and not h then return false end
        end
    end
    return not any
end
Scripts.Matches = ScriptMatches

-- drive one script's OnShow/OnUpdate/OnHide off its current match state
local function EvalScript(script, f)
    PlateState(f)
    local fns = GetCompiled(script)
    local matching = ScriptMatches(script, f)
    local active = f._znpActive[script]
    if matching and not active then
        f._znpActive[script] = true
        Call(script, "OnShow", fns.OnShow, f, f.unit, Env(f, script))
    elseif matching and active then
        Call(script, "OnUpdate", fns.OnUpdate, f, f.unit, Env(f, script))
    elseif active and not matching then
        f._znpActive[script] = nil
        Call(script, "OnHide", fns.OnHide, f, f.unit, Env(f, script))
    end
end

local function EvalAllScripts(f)
    local s = SDB()
    for _, script in ipairs(s.scripts) do
        if script.enabled then EvalScript(script, f) end
    end
    for _, rule in ipairs(s.rules) do
        if rule.enabled then EvalScript(rule, f)
        elseif f._znpActive and f._znpActive[rule] then
            -- switched off while it was on a plate: taken off
            f._znpActive[rule] = nil
            if NP.Effects then NP.Effects.RuleHide(f, rule) end
        end
    end
end

-- force-hide everything active on a plate (unit left, plate recycled)
local function HideAllScripts(f)
    if not f._znpActive then return end
    for script in pairs(f._znpActive) do
        f._znpActive[script] = nil
        local fns = GetCompiled(script)
        Call(script, "OnHide", fns.OnHide, f, f.unit, Env(f, script))
    end
end

-- ============================================================
-- ENTRY POINTS - the engine calls these; every one is total
-- ============================================================
function Scripts.PlateAdded(f)
    RunModHook("Nameplate Added", f)
    EvalAllScripts(f)
end

function Scripts.PlateUpdated(f)
    RunModHook("Nameplate Updated", f)
    EvalAllScripts(f)
end

function Scripts.PlateRemoved(f)
    HideAllScripts(f)
    RunModHook("Nameplate Removed", f)
end

function Scripts.CastStart(f, spellID, spellName)
    RunModHook("Cast Start", f)
    EvalAllScripts(f)
end

function Scripts.CastStop(f)
    RunModHook("Cast Stop", f)
    EvalAllScripts(f)
end

function Scripts.AuraChanged(f)
    EvalAllScripts(f)
end

-- is any user script switched on? (the engine skips aura work for
-- plates when nothing would read it)
function Scripts.AnyEnabled()
    local s = SDB()
    for _, script in ipairs(s.scripts) do
        if script.enabled then return true end
    end
    for _, rule in ipairs(s.rules) do
        if rule.enabled then return true end
    end
    return false
end

function Scripts.TargetChanged()
    for _, f in pairs(NP.activePlates) do
        RunModHook("Target Changed", f)
        -- (an effect on "my target" follows the target at once)
        EvalAllScripts(f)
    end
end

function Scripts.CombatEnter()
    for _, f in pairs(NP.activePlates) do
        RunModHook("Enter Combat", f)
    end
end

function Scripts.CombatLeave()
    for _, f in pairs(NP.activePlates) do
        RunModHook("Leave Combat", f)
    end
end

-- ============================================================
-- SHARING - an entry as a line of text, and back
-- ============================================================
-- kind: "mod" | "script" | "rule". Only what the entry IS travels (its
-- name, trigger, code or effect), never what it gathered while running.
local SHARE = "ZacUIPlate"
local LIST = { mod = "mods", script = "scripts", rule = "rules" }
local function Colour(c)
    if type(c) ~= "table" then return nil end
    local r, g, b = tonumber(c[1]), tonumber(c[2]), tonumber(c[3])
    if r and g and b then return { r, g, b } end
    return nil
end
local function Text(v) return type(v) == "string" and v ~= "" and v or nil end
-- a file path, an icon name, or a number (a file id / a sound id)
local function Media(v)
    if type(v) == "number" then return v end
    return Text(v)
end
local function Clean(entry, kind)
    local out = { name = tostring(entry.name or "?"), rev = 1, enabled = false }
    if kind ~= "mod" then
        out.triggerKind = tostring(entry.triggerKind or "cast")
        out.triggers = tostring(entry.triggers or "")
    end
    if kind == "rule" then
        out.neg = entry.neg and true or nil
        out.join = entry.join == "any" and "any" or nil
        if type(entry.also) == "table" then
            out.also = {}
            for i = 1, math.min(#entry.also, 8) do
                local c = entry.also[i]
                if type(c) == "table" then
                    out.also[#out.also + 1] = { triggerKind = tostring(c.triggerKind or "npc"),
                        triggers = tostring(c.triggers or ""), neg = c.neg and true or nil }
                end
            end
            if #out.also == 0 then out.also = nil end
        end
        local src = type(entry.fx) == "table" and entry.fx or {}
        out.fx = {
            glow = type(src.glow) == "string" and src.glow or nil,
            glowColor = Colour(src.glowColor), glowSize = tonumber(src.glowSize),
            bar = Colour(src.bar),
            label = type(src.label) == "string" and src.label or nil,
            labelColor = Colour(src.labelColor),
            name = Colour(src.name),
            scale = tonumber(src.scale), alpha = tonumber(src.alpha),
            icon = Media(src.icon), iconSize = tonumber(src.iconSize), iconSide = Text(src.iconSide),
            sound = Media(src.sound),
        }
    else
        out.hooks = {}
        for hook, code in pairs(type(entry.hooks) == "table" and entry.hooks or {}) do
            if type(hook) == "string" and type(code) == "string" then out.hooks[hook] = code end
        end
    end
    return out
end
-- a copy of an entry as sharing would make it (the page's "starter" effects)
Scripts.Clean = Clean

function Scripts.Share(entry, kind)
    local P = ns.Profiles
    if not (P and P.PackString and LIST[kind] and type(entry) == "table") then return nil end
    return P.PackString(SHARE, { kind = kind, entry = Clean(entry, kind) })
end

-- -> the new entry and its kind, or nil and why not. It arrives switched
-- OFF: someone else's code runs only once you have looked at it.
function Scripts.Import(text)
    local P = ns.Profiles
    if not (P and P.UnpackString) then return nil, "sharing is not available" end
    local data, err = P.UnpackString(SHARE, text)
    if not data then return nil, err end
    local kind = data.kind
    if not LIST[kind] or type(data.entry) ~= "table" then
        return nil, "this is not a plate mod, script or effect"
    end
    local entry = Clean(data.entry, kind)
    if kind ~= "rule" then
        for hook, code in pairs(entry.hooks) do
            local ok, why = Scripts.CheckCode(code)
            if not ok then return nil, hook .. " does not compile: " .. tostring(why) end
        end
    end
    local list = SDB()[LIST[kind]]
    list[#list + 1] = entry
    return entry, kind
end
