-- Core_CustomMedia - your own files in every picker.
-- Part of ZacUI; load order is set by the TOC.
--
-- WHY (2026-11-30, Zac: "this needs to be super customizable basically
-- anyone should be able to do anything"). ZacUI's pickers (fonts, bar
-- textures, sounds) list what is registered with LibSharedMedia. Until now
-- the only way to get a file of your own into them was a media addon. Here
-- a file is named once (Fonts & Textures > Your files) and is then in every
-- picker of ZacUI and of any other addon that reads the shared list.
--
--   ns.CustomMedia.KINDS / KIND_NAME        what can be added
--   ns.CustomMedia.List()                   the saved entries { kind, name, path }
--   ns.CustomMedia.Path(text)               what was typed -> a path the game takes
--   ns.CustomMedia.Check(kind, name, path)  ok, or false and why not
--   ns.CustomMedia.Add(kind, name, path)    the new entry, or nil and why not
--   ns.CustomMedia.Remove(index)            the entry taken off the list
--   ns.CustomMedia.RegisterAll()            how many went into the shared list now
--
-- THE GAME'S RULES (not ZacUI's): it only opens files inside its own
-- Interface folder, so a file has to sit in an AddOns folder; a file added
-- while the game is running is not seen until the game is restarted; sounds
-- are .ogg or .mp3. What is typed can be the whole Windows path, the path
-- from Interface, or just "MyFolder\file.ttf" (taken as inside AddOns).
--
-- SAVED in ZacUIDB.customMedia, for the whole account and outside the
-- profiles: the files are on this computer, so they do not travel with a
-- shared profile. A name taken off the list stays in the shared list until
-- the next /reload (the library has no way to take one back).
--
-- COST. One pass over the list at login. Nothing afterwards.

local ADDON_NAME, ns = ...

local CM = {}
ns.CustomMedia = CM

CM.KINDS = { "font", "statusbar", "sound", "border", "background" }
CM.KIND_NAME = { font = "Font", statusbar = "Bar texture", sound = "Sound", border = "Border",
    background = "Background" }

local PICTURE = { tga = true, blp = true, png = true, jpg = true, jpeg = true }
local EXT = {
    font = { ttf = true, otf = true },
    sound = { ogg = true, mp3 = true },
    statusbar = PICTURE, border = PICTURE, background = PICTURE,
}
local PICTURE_SAY = "a picture file (.tga, .blp, .jpg or .png)"
local EXT_SAY = { font = ".ttf or .otf", sound = ".ogg or .mp3", statusbar = PICTURE_SAY,
    border = PICTURE_SAY, background = PICTURE_SAY }
-- (every language's clients: a font of your own is yours to judge)
local ALL_LOCALES = 255

local function LSM() return LibStub and LibStub("LibSharedMedia-3.0", true) end

function CM.List()
    if type(ZacUIDB) ~= "table" then return {} end
    if type(ZacUIDB.customMedia) ~= "table" then ZacUIDB.customMedia = {} end
    return ZacUIDB.customMedia
end

-- What was typed -> "Interface\AddOns\Folder\file.ext", nil for nothing.
function CM.Path(text)
    if type(text) ~= "string" then return nil end
    local p = text:match("^%s*(.-)%s*$"):gsub("/", "\\"):gsub("\\+", "\\")
    p = p:gsub('^"(.*)"$', "%1")
    if p == "" then return nil end
    -- a whole Windows path: from its Interface folder on
    local at = p:lower():find("\\interface\\", 1, true)
    if at then p = p:sub(at + 1) end
    p = p:gsub("^\\+", "")
    if p:lower():find("^interface\\") then
        return "Interface" .. p:sub(10)
    end
    if p:lower():find("^addons\\") then return "Interface\\AddOns" .. p:sub(7) end
    return "Interface\\AddOns\\" .. p
end

local function Mine(kind, name)
    for i, e in ipairs(CM.List()) do
        if e.kind == kind and e.name == name then return i end
    end
    return nil
end

function CM.Check(kind, name, path)
    if not CM.KIND_NAME[kind] then return false, "Pick what kind of file it is." end
    if type(name) ~= "string" or not name:match("%S") then return false, "Give it a name: that is what the pickers will list." end
    if not path then return false, "Type where the file is." end
    local ext = path:match("%.(%w+)$")
    if not ext then return false, "The file's name needs its ending (" .. EXT_SAY[kind] .. ")." end
    if not EXT[kind][ext:lower()] then
        return false, "A " .. CM.KIND_NAME[kind]:lower() .. " has to be " .. EXT_SAY[kind] .. "."
    end
    if not path:lower():match("^interface\\addons\\[^\\]+\\.+") then
        return false, "The file has to be inside a folder in Interface\\AddOns."
    end
    if Mine(kind, name) then return false, "You already have a " .. CM.KIND_NAME[kind]:lower() .. " with that name." end
    local lsm = LSM()
    if lsm and lsm:IsValid(kind, name) then
        return false, "Another addon already has a " .. CM.KIND_NAME[kind]:lower() .. " with that name."
    end
    return true
end

local function Register(e)
    local lsm = LSM()
    if not lsm or lsm:IsValid(e.kind, e.name) then return false end
    local ok, did = pcall(lsm.Register, lsm, e.kind, e.name, e.path, e.kind == "font" and ALL_LOCALES or nil)
    return (ok and did) and true or false
end

-- -> how many entries went into the shared list on this call
function CM.RegisterAll()
    local n = 0
    for _, e in ipairs(CM.List()) do
        if type(e) == "table" and CM.KIND_NAME[e.kind] and type(e.name) == "string" and type(e.path) == "string" then
            if Register(e) then n = n + 1 end
        end
    end
    return n
end

function CM.Add(kind, name, text)
    local path = CM.Path(text)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or name
    local ok, why = CM.Check(kind, name, path)
    if not ok then return nil, why end
    local e = { kind = kind, name = name, path = path }
    local list = CM.List()
    list[#list + 1] = e
    Register(e)
    return e
end

function CM.Remove(index)
    local list = CM.List()
    if not list[index] then return nil end
    return table.remove(list, index)
end

-- The saved settings are there from ADDON_LOADED. The shared list may come
-- with a later addon, so what could not go in then goes in at login.
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name ~= ADDON_NAME then return end
    CM.RegisterAll()
    if event == "PLAYER_LOGIN" then self:UnregisterAllEvents() end
end)
