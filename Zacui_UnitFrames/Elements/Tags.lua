-- ============================================================================
-- Zacui_UnitFrames - Tags.lua
-- Your own text pieces for the unit frames' texts, written in Lua.
--
-- WHY (2026-11-30, Zac: "this needs to be super customizable basically anyone
-- should be able to do anything"). A frame's name and its health text are
-- written from pieces: [name] [level] [cur] [pct] ... (Elements.lua). Those
-- are the ones that were thought of. A piece of your own is a name and a few
-- lines of Lua that give its text; once it exists it is written into a
-- format like any other piece - "[name] [mine]".
--
--   A PIECE (ns.db.tags.list, a list)
--     name     letters and digits, written [name] in a format; never one of
--              the built-in pieces' names
--     code     the inside of a function(unit, frame): what it returns is the
--              text (a number is shown as it is; nothing, or an error, is
--              an empty text). ZacUI is the addon's own table.
--     every    seconds; over 0, the texts that show this piece are written
--              again that often. 0: only when the text itself is written.
--
--   ns.Tags.List() / New() / NameOk(name, entry) / Check(code)
--   ns.Tags.Changed()              after any change to the list (the page)
--   ns.Tags.Gen() / Has(name)      for Elements.lua's "which pieces does
--                                  this format name"
--   ns.Tags.Fill(values, names, frame) / Unfill(values, names)
--   ns.Tags.Value(name, unit, frame)
--   ns.Tags.Tokens(base)           base's pieces and yours, for the settings
--   ns.Tags.Share(entry) / Import(text)
--
-- WHEN A PIECE IS WORKED OUT. With the text it is in: the health text on each
-- change of the unit's health (and of its power, when the format shows a
-- power piece), the name when the frame's unit or its name changes. A piece
-- that follows something else (range, threat, a buff's time) sets `every`.
--
-- SAFETY. A piece runs under pcall: an error is printed once per piece and
-- shows as an empty text; after STOP_AFTER errors in a row the piece is left
-- alone until the next /reload, so a broken one on a raid's health updates
-- cannot fill the chat. Imported code arrives in the list but is used only
-- by a format you write it into yourself. Code that does not compile is
-- never run and is refused on import.
--
-- COST. Nothing with no piece of your own written into a format: Elements.lua
-- asks one thing per text update of a frame that HAS a saved format (Gen).
-- A piece costs what its own code costs, each time its text is written; the
-- `every` watcher runs only while a piece has one, at most five times a
-- second, and rewrites only the frames whose format names a piece that is due.
--
-- SAVED in the unit frames' own settings (ns.db.tags), with the profile.
-- Part of ZacUI; load order is set by the TOC.
-- ============================================================================
local ADDON_NAME, ns = ...

local T = {}
ns.Tags = T

T.STOP_AFTER = 5
T.MIN_EVERY = 0.2
T.MAX_NAME = 16

local function Print(msg)
    local Z = ns.ZUI or _G.ZacUI
    if Z and Z.Print then Z.Print(msg) else print(msg) end
end

-- the built-in pieces' names: never a piece of your own
local RESERVED = { value = true }
local function Reserve()
    for _, list in ipairs({ ns.HP_FORMAT_TOKENS, ns.NAME_FORMAT_TOKENS, ns.UNIT_FACT_TOKENS }) do
        if type(list) == "table" then
            for _, t in ipairs(list) do RESERVED[t.token] = true end
        end
    end
end

function T.DB()
    local db = ns.db
    if type(db) ~= "table" then return nil end
    if type(db.tags) ~= "table" then db.tags = {} end
    if type(db.tags.list) ~= "table" then db.tags.list = {} end
    return db.tags
end
-- the saved list as it is, without making one (the hot path asks this)
local function RawList()
    local db = ns.db
    local t = type(db) == "table" and db.tags
    return type(t) == "table" and type(t.list) == "table" and t.list or nil
end
function T.List()
    local db = T.DB()
    return db and db.list or {}
end

function T.New()
    return { name = "mine", code = "return UnitName(unit)", every = 0 }
end

-- ============================================================================
-- COMPILING AND RUNNING
-- ============================================================================
-- compiled chunks and error counts, beside the saved entries and never in them
local compiled = setmetatable({}, { __mode = "k" })
local failed = setmetatable({}, { __mode = "k" })
local told = setmetatable({}, { __mode = "k" })

local function Compile(code, name)
    local loader = loadstring or load
    -- (the opening is on the code's own first line, so an error names the line the user sees)
    local chunk, err = loader("local unit, frame = ... " .. tostring(code or ""), "ZacUI text piece: " .. tostring(name or "?"))
    if not chunk then return nil, err end
    if setfenv then
        setfenv(chunk, setmetatable({ ZacUI = ns.ZUI or _G.ZacUI }, { __index = _G, __newindex = _G }))
    end
    return chunk
end

-- ok, or false and the compiler's message
function T.Check(code)
    local chunk, err = Compile(code, "check")
    if chunk then return true end
    return false, err
end

local function Chunk(entry)
    local c = compiled[entry]
    if c and c.code == entry.code then return c.chunk, c.err end
    local chunk, err = Compile(entry.code, entry.name)
    compiled[entry] = { code = entry.code, chunk = chunk, err = err }
    failed[entry], told[entry] = nil, nil
    return chunk, err
end

-- the piece's text for a unit: always a string
local function Run(entry, unit, frame)
    local chunk, err = Chunk(entry)
    if not chunk then
        if not told[entry] then
            told[entry] = true
            Print("|cFFFF6666text piece [" .. tostring(entry.name or "?") .. "] does not compile:|r " .. tostring(err))
        end
        return ""
    end
    if (failed[entry] or 0) >= T.STOP_AFTER then return "" end
    local ok, out = pcall(chunk, unit, frame)
    if ok then
        failed[entry] = nil
        -- (a value the game hides, WoW Forever: as nothing)
        if out == nil or (issecretvalue ~= nil and issecretvalue(out)) then return "" end
        local kind = type(out)
        if kind == "string" then return out end
        if kind == "number" or kind == "boolean" then return tostring(out) end
        return ""
    end
    failed[entry] = (failed[entry] or 0) + 1
    if not told[entry] then
        told[entry] = true
        Print("|cFFFF6666text piece [" .. tostring(entry.name or "?") .. "] error:|r " .. tostring(out))
    end
    if failed[entry] == T.STOP_AFTER then
        Print("|cFFFF6666text piece [" .. tostring(entry.name or "?") .. "] is left alone until the next /reload:|r it failed "
            .. T.STOP_AFTER .. " times in a row.")
    end
    return ""
end

-- ============================================================================
-- THE LIST BY NAME
-- ============================================================================
-- Built from the saved list; built again when the list is another table (a
-- profile switch) or the page says it changed. `gen` counts the builds:
-- Elements.lua keeps "which pieces does this format name" per gen.
local byName, builtFor, gen = {}, nil, 0
local watcher                       -- (below)

local function Build(list)
    Reserve()
    for k in pairs(byName) do byName[k] = nil end
    local timed = false
    if list then
        for _, entry in ipairs(list) do
            local name = type(entry) == "table" and entry.name
            if type(name) == "string" and name:match("^%w+$") and not RESERVED[name] and not byName[name] then
                byName[name] = entry
                if (tonumber(entry.every) or 0) > 0 then timed = true end
            end
        end
    end
    builtFor = list
    gen = gen + 1
    if watcher then watcher:SetShown(timed) end
end

function T.Gen()
    local list = RawList()
    if list ~= builtFor then Build(list) end
    return gen
end
function T.Has(name)
    return byName[name] ~= nil
end
-- after any change to the list or to a piece's name or period
function T.Changed()
    Build(RawList())
    T.RepaintAll()
end

-- A name a piece may have: letters and digits, not a built-in piece's, not
-- another piece's. -> true, or false and why not.
function T.NameOk(name, entry)
    Reserve()
    if type(name) ~= "string" or name == "" then return false, "it needs a name" end
    if not name:match("^%w+$") then return false, "letters and digits only, no spaces" end
    if #name > T.MAX_NAME then return false, "at most " .. T.MAX_NAME .. " letters" end
    if RESERVED[name] then return false, "[" .. name .. "] is one of the built-in pieces" end
    for _, other in ipairs(T.List()) do
        if other ~= entry and type(other) == "table" and other.name == name then
            return false, "another piece is already called [" .. name .. "]"
        end
    end
    return true
end

function T.Value(name, unit, frame)
    T.Gen()
    local entry = byName[name]
    if not entry then return "" end
    return Run(entry, unit, frame)
end

-- the named pieces' texts into a format's value table, and back out (the
-- value tables are reused, and a piece can stop existing between two fills)
function T.Fill(values, names, frame)
    -- (a settings preview's sample frame has no unit: yourself stands in)
    local unit = frame and frame.unit or "player"
    for i = 1, #names do
        local entry = byName[names[i]]
        values[names[i]] = entry and Run(entry, unit, frame) or nil
    end
end
function T.Unfill(values, names)
    for i = 1, #names do values[names[i]] = nil end
end

-- base's pieces and yours, in the shape the settings' "pieces" row takes
function T.Tokens(base)
    T.Gen()
    local out = {}
    for _, t in ipairs(base or {}) do out[#out + 1] = t end
    for _, entry in ipairs(T.List()) do
        if type(entry) == "table" and byName[entry.name] == entry then
            out[#out + 1] = { token = entry.name, label = "yours" }
        end
    end
    return out
end

-- ============================================================================
-- WRITING THE TEXTS AGAIN
-- ============================================================================
local function Formats(frame)
    local f = frame.cfg and frame.cfg.formats
    if type(f) ~= "table" then return nil, nil end
    return type(f.name) == "table" and f.name or nil, type(f.healthText) == "table" and f.healthText or nil
end

-- every frame whose name or health text names one of your pieces
function T.RepaintAll()
    for frame in pairs(ns.unitButtons or {}) do
        if frame.unit then
            local nf, hf = Formats(frame)
            if nf and ns.UpdateName then ns.UpdateName(frame) end
            if hf and ns.UpdateHealth and frame.Health then ns.UpdateHealth(frame) end
        end
    end
end

-- `every`: the pieces that are due, then the shown frames that name one
local nextAt = setmetatable({}, { __mode = "k" })
local due = {}
local function AnyDue(names)
    if not names then return false end
    for i = 1, #names do
        if due[names[i]] then return true end
    end
    return false
end
function T.Tick(now)
    local any = false
    for name in pairs(due) do due[name] = nil end
    for name, entry in pairs(byName) do
        local every = tonumber(entry.every) or 0
        if every > 0 then
            if every < T.MIN_EVERY then every = T.MIN_EVERY end
            if now >= (nextAt[entry] or 0) then
                nextAt[entry] = now + every
                due[name] = true
                any = true
            end
        end
    end
    if not any then return end
    for frame in pairs(ns.unitButtons or {}) do
        if frame.unit and frame:IsVisible() then
            local nf, hf = Formats(frame)
            if nf and ns.FormatTags and AnyDue(ns.FormatTags(nf)) then ns.UpdateName(frame) end
            if hf and frame.Health and ns.FormatTags and AnyDue(ns.FormatTags(hf)) then ns.UpdateHealth(frame) end
        end
    end
end

watcher = CreateFrame("Frame")
watcher:Hide()
local since = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < T.MIN_EVERY then return end
    since = 0
    -- (the list can have become another table since: a profile switch)
    T.Gen()
    T.Tick(GetTime())
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    Build(RawList())
end)

-- ============================================================================
-- STARTERS, SHARING
-- ============================================================================
-- ready-made ones: added as your own copy, to read and change
T.STARTERS = {
    { name = "hpk", every = 0,
      code = "-- health in thousands: 4.2k\nlocal hp = UnitHealth(unit)\nif issecretvalue and issecretvalue(hp) then return \"\" end\nif hp >= 1000 then return string.format(\"%.1fk\", hp / 1000) end\nreturn hp" },
    { name = "missing", every = 0,
      code = "-- the missing health, and nothing at full health\nlocal hp, most = UnitHealth(unit), UnitHealthMax(unit)\nif issecretvalue and (issecretvalue(hp) or issecretvalue(most)) then return \"\" end\nlocal gone = most - hp\nif gone <= 0 then return \"\" end\nreturn \"-\" .. gone" },
    { name = "short", every = 0,
      code = "-- the first four letters of the name\nlocal name = UnitName(unit) or \"\"\nreturn name:sub(1, 4)" },
    { name = "afk", every = 2,
      code = "-- AFK or DND, checked every 2 seconds\nif UnitIsAFK(unit) then return \"AFK\" end\nif UnitIsDND(unit) then return \"DND\" end\nreturn \"\"" },
    { name = "far", every = 0.5,
      code = "-- a mark on someone out of range, checked twice a second\nif UnitIsUnit(unit, \"player\") then return \"\" end\nif UnitInRange and not UnitInRange(unit) and UnitInRaid(unit) then return \"far\" end\nreturn \"\"" },
    { name = "target", every = 0.5,
      code = "-- who the unit is targeting\nlocal who = UnitName(unit .. \"target\")\nreturn who and (\"> \" .. who) or \"\"" },
}

local SHARE = "ZacUITag"
function T.Clean(entry)
    local every = tonumber(entry.every) or 0
    if every < 0 then every = 0 elseif every > 60 then every = 60 end
    return { name = tostring(entry.name or ""):sub(1, T.MAX_NAME), code = tostring(entry.code or ""), every = every }
end

-- a name that is free: the wanted one, or it with a number after it
local function FreeName(want)
    want = tostring(want or ""):gsub("%W", "")
    if want == "" then want = "mine" end
    if T.NameOk(want) then return want end
    for n = 2, 99 do
        local try = want:sub(1, T.MAX_NAME - #tostring(n)) .. n
        if T.NameOk(try) then return try end
    end
    return nil
end
T.FreeName = FreeName

-- a copy of `entry` added to the list under a free name -> the new piece
function T.Add(entry)
    local db = T.DB()
    if not db then return nil, "the unit frames are not loaded" end
    local new = T.Clean(entry)
    local name = FreeName(new.name)
    if not name then return nil, "no free name for it" end
    new.name = name
    db.list[#db.list + 1] = new
    T.Changed()
    return new
end

function T.Share(entry)
    local Z = ns.ZUI or _G.ZacUI
    local P = Z and Z.Profiles
    if not (P and P.PackString and type(entry) == "table") then return nil end
    return P.PackString(SHARE, { entry = T.Clean(entry) })
end

-- -> the new piece, or nil and why not
function T.Import(text)
    local Z = ns.ZUI or _G.ZacUI
    local P = Z and Z.Profiles
    if not (P and P.UnpackString) then return nil, "sharing is not available" end
    local data, err = P.UnpackString(SHARE, text)
    if not data then return nil, err end
    if type(data.entry) ~= "table" then return nil, "this is not a ZacUI text piece" end
    local ok, why = T.Check(data.entry.code)
    if not ok then return nil, "its code does not compile: " .. tostring(why) end
    return T.Add(data.entry)
end
