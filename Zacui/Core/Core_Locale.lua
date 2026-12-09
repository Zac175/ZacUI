-- Core_Locale - ZacUI in the game's language.
-- Part of ZacUI; load order is set by the TOC (after Core_Boot, before the
-- Locales\ files and everything that draws).
--
-- (2026-12-08, Zac: "finish it all" - languages, from the EllesmereUI
-- comparison.) Text is written in English everywhere in the code; a
-- language is a table of English -> its own words (Locales\<code>.lua,
-- added with Locale.Add). Every string ZacUI draws through UI.Font (the
-- settings window, its menus, buttons and fields, the windows) and every
-- tooltip through UI.Tooltip is looked up there as it is set: found, it
-- shows in the language; not found (a name, a number, a line not yet
-- translated), it shows as written. English needs nothing and costs
-- nothing: with no table for the language nothing is wrapped.
--
--   ZacUIDB.language  nil = the game's language (as shipped) | "enUS"
--
-- The language is settled when the saved settings are there (the first
-- string drawn after them); a change takes a reload.

local ADDON_NAME, ns = ...

local Locale = { tables = {} }
ns.Locale = Locale

Locale.NAMES = {
    enUS = "English", deDE = "Deutsch", frFR = "Français", esES = "Español", esMX = "Español (México)",
    ptBR = "Português (Brasil)", ruRU = "Русский", koKR = "한국어", zhCN = "简体中文", zhTW = "繁體中文",
}

function Locale.Add(code, words)
    Locale.tables[code] = words
end

-- the game's language, and the one ZacUI speaks (esMX reads the Spanish
-- table when it has none of its own)
function Locale.GameCode()
    local c = GetLocale()
    if c == "enGB" then c = "enUS" end
    return c
end
local settled, active
local function Settle()
    if settled or type(ZacUIDB) ~= "table" then return end
    settled = true
    local code = (ZacUIDB.language == "enUS") and "enUS" or Locale.GameCode()
    active = Locale.tables[code] or (code == "esMX" and Locale.tables.esES) or nil
    Locale.code = active and code or "enUS"
end
function Locale.Active()
    Settle()
    return active
end

local issecret = issecretvalue
-- a string in the language (as written when there is no word for it)
function ns.T(s)
    if not settled then Settle() end
    if not active or type(s) ~= "string" or (issecret and issecret(s)) then return s end
    return active[s] or s
end

-- a ZacUI string that speaks the language: what it is set to goes through ns.T
function Locale.Speak(fs)
    if not settled then Settle() end
    if not active then return end
    local set = fs.SetText
    fs.SetText = function(self, text, ...) return set(self, ns.T(text), ...) end
end

-- the Style page's choice
Locale.CHOICES = {
    { id = "auto", label = "The game's language" },
    { id = "enUS", label = "English" },
}
function Locale.Choice() return (type(ZacUIDB) == "table" and ZacUIDB.language == "enUS") and "enUS" or "auto" end
function Locale.SetChoice(id)
    if type(ZacUIDB) ~= "table" then return end
    ZacUIDB.language = (id == "enUS") and "enUS" or nil
end
-- the languages ZacUI has words for
function Locale.Spoken()
    local out = {}
    for code in pairs(Locale.tables) do out[#out + 1] = Locale.NAMES[code] or code end
    table.sort(out)
    return out
end
