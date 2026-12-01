-- Core_Snippets - your own Lua, run by ZacUI.
-- Part of ZacUI; load order is set by the TOC.
--
-- WHY (2026-11-30, Zac: "this needs to be super customizable basically anyone
-- should be able to do anything"). Settings and effects cover what was
-- thought of. For everything else a user writes a few lines of Lua here
-- (Profiles > Custom Lua): it runs once at login, or each time one of the
-- game's events fires, with ZacUI's own API in reach. It replaces the small
-- one-file addons people keep around for a line or two of code.
--
--   A SNIPPET (ZacUIDB.snippets.list)
--     name, enabled
--     when = "login" | "event"
--     events = "PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED"   (when = "event")
--     code                 the body of a function: `event` and `...` are its
--                          arguments at an event; ZacUI is the addon's table
--
--   ns.Snippets.List() / New() / Check(code) / Run(entry, event, ...)
--   ns.Snippets.Apply()            after any change: which events are listened for
--   ns.Snippets.Share(entry) / Import(text)   as text; arrives switched off
--
-- SAFETY. A snippet runs under pcall: an error is printed (once per
-- snippet) and never reaches the rest of the UI. After STOP_AFTER errors
-- in a row a snippet is left alone until the next /reload, so a broken one
-- on a busy event cannot fill the chat. Imported code arrives switched off:
-- someone else's Lua runs only after you have looked at it and ticked it.
-- Code that does not compile is never run and is refused on import.
--
-- SAVED in ZacUIDB.snippets, for the whole account and outside the profiles.
--
-- COST. Nothing with no snippet switched on: no event is registered. An
-- event snippet costs what its own code costs, each time its event fires -
-- an event that fires many times a second (UNIT_AURA, COMBAT_LOG_EVENT_
-- UNFILTERED) is the user's to choose with care; the page says so.

local ADDON_NAME, ns = ...

local S = {}
ns.Snippets = S

S.STOP_AFTER = 5
local Print = ns.Print or print

function S.DB()
    if type(ZacUIDB) ~= "table" then return nil end
    if type(ZacUIDB.snippets) ~= "table" then ZacUIDB.snippets = {} end
    if type(ZacUIDB.snippets.list) ~= "table" then ZacUIDB.snippets.list = {} end
    return ZacUIDB.snippets
end
function S.List()
    local db = S.DB()
    return db and db.list or {}
end

function S.New()
    return { name = "New snippet", enabled = false, when = "login", events = "", code = "" }
end

-- compiled chunks and error counts, beside the saved entries and never in them
local compiled = setmetatable({}, { __mode = "k" })
local failed = setmetatable({}, { __mode = "k" })
local told = setmetatable({}, { __mode = "k" })

local function Compile(code, name)
    local loader = loadstring or load
    -- (`event` is the first value; `...` inside the code is the rest. The opening is on the
    -- code's own first line, so an error names the line the user sees.)
    local chunk, err = loader("local event = ... return (function(...) " .. tostring(code or "") .. "\nend)(select(2, ...))",
        "ZacUI snippet: " .. tostring(name or "?"))
    if not chunk then return nil, err end
    if setfenv then setfenv(chunk, setmetatable({ ZacUI = ns }, { __index = _G, __newindex = _G })) end
    return chunk
end

-- ok, or false and the compiler's message
function S.Check(code)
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

-- Runs one snippet now. true when it ran clean; false and why otherwise.
function S.Run(entry, event, ...)
    if type(entry) ~= "table" then return false, "no snippet" end
    local chunk, err = Chunk(entry)
    if not chunk then
        if not told[entry] then
            told[entry] = true
            Print("|cFFFF6666snippet '" .. tostring(entry.name or "?") .. "' does not compile:|r " .. tostring(err))
        end
        return false, err
    end
    if (failed[entry] or 0) >= S.STOP_AFTER then return false, "stopped after repeated errors" end
    local ok, why = pcall(chunk, event, ...)
    if ok then
        failed[entry] = nil
        return true
    end
    failed[entry] = (failed[entry] or 0) + 1
    if not told[entry] then
        told[entry] = true
        Print("|cFFFF6666snippet '" .. tostring(entry.name or "?") .. "' error:|r " .. tostring(why))
    end
    if failed[entry] == S.STOP_AFTER then
        Print("|cFFFF6666snippet '" .. tostring(entry.name or "?") .. "' is left alone until the next /reload:|r it failed "
            .. S.STOP_AFTER .. " times in a row.")
    end
    return false, why
end

-- "A, B; c" -> { "A", "B", "C" }
function S.Events(text)
    local out, seen = {}, {}
    for token in tostring(text or ""):gmatch("[^,;%s]+") do
        token = token:upper()
        if not seen[token] then seen[token] = true out[#out + 1] = token end
    end
    return out
end

-- ============================================================
-- THE LISTENER
-- ============================================================
local listener = CreateFrame("Frame")
local byEvent = {}          -- [event] = { entry, ... } of the switched-on event snippets
local loggedIn = false

listener:SetScript("OnEvent", function(_, event, ...)
    local list = byEvent[event]
    if not list then return end
    for i = 1, #list do
        local entry = list[i]
        if entry.enabled then S.Run(entry, event, ...) end
    end
end)

-- Which events are listened for, from the list as it is now. An event name
-- the game does not know is skipped (and named in the result).
function S.Apply()
    for event in pairs(byEvent) do
        pcall(listener.UnregisterEvent, listener, event)
        byEvent[event] = nil
    end
    local unknown = {}
    for _, entry in ipairs(S.List()) do
        if type(entry) == "table" and entry.enabled and entry.when == "event" then
            for _, event in ipairs(S.Events(entry.events)) do
                if not byEvent[event] then
                    if pcall(listener.RegisterEvent, listener, event) then byEvent[event] = {}
                    else unknown[#unknown + 1] = event end
                end
                if byEvent[event] then
                    local list = byEvent[event]
                    list[#list + 1] = entry
                end
            end
        end
    end
    return unknown
end

-- the switched-on "at login" snippets, once
function S.RunLogin()
    for _, entry in ipairs(S.List()) do
        if type(entry) == "table" and entry.enabled and entry.when ~= "event" then S.Run(entry, "LOGIN") end
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    loggedIn = true
    S.Apply()
    S.RunLogin()
end)
function S.LoggedIn() return loggedIn end

-- ============================================================
-- SHARING
-- ============================================================
local SHARE = "ZacUISnippet"
local function Clean(entry)
    return { name = tostring(entry.name or "?"), enabled = false,
        when = entry.when == "event" and "event" or "login",
        events = table.concat(S.Events(entry.events), ", "),
        code = tostring(entry.code or "") }
end
S.Clean = Clean

function S.Share(entry)
    local P = ns.Profiles
    if not (P and P.PackString and type(entry) == "table") then return nil end
    return P.PackString(SHARE, { entry = Clean(entry) })
end

-- -> the new snippet (switched off), or nil and why not
function S.Import(text)
    local P = ns.Profiles
    if not (P and P.UnpackString) then return nil, "sharing is not available" end
    local data, err = P.UnpackString(SHARE, text)
    if not data then return nil, err end
    if type(data.entry) ~= "table" then return nil, "this is not a ZacUI snippet" end
    local entry = Clean(data.entry)
    local ok, why = S.Check(entry.code)
    if not ok then return nil, "its code does not compile: " .. tostring(why) end
    local list = S.List()
    list[#list + 1] = entry
    return entry
end
