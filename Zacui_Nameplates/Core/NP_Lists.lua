-- NP_Lists - what you decided about ONE creature or ONE spell: the list of
-- NPCs (its bar colour, the name its plate shows, its size, hidden or not)
-- and the list of casts (the cast bar's colour, the name the bar shows, a
-- sound as the cast starts), with both lists going to someone else as text.
-- Part of ZacUI; load order is set by the TOC.
--
-- WHY (2026-11-30, Zac: "this needs to be super customizable basically anyone
-- should be able to do anything"; 11-28: "plater level customization"). The
-- plates already kept a bar colour per NPC (npcColors) and a cast bar colour
-- per spell id (castAlerts), on the Look tab. This is the rest of what a
-- list per creature / per spell is for, and a tab of its own for it
-- (Nameplates > NPCs & casts, Zacui_Options Config_PagesNPLists).
--
--   SAVED, in the nameplates' own settings (with the profile):
--     npcColors[npcId] = { r, g, b }                 as before
--     npcMore[npcId]   = { name = "text", scale = 1.3, hide = true }
--     npcNames[npcId]  = "the creature's own name"   learned as plates appear
--     castAlerts[key]  = { r, g, b }                 as before, and now also
--     castMore[key]    = { name = "text", sound = ref }
--   A cast's key is a spell id (a number) or a spell's name in lower case (a
--   string): on Classic every rank is another id, a name covers them all.
--   An id's entry is asked first.
--
--   Lists.Npc(npcId)                        its "more" record, or nil
--   Lists.NpcSet(npcId, field, value)       name / scale / hide (nil = as it is)
--   Lists.NpcColor(npcId[, r, g, b])        read, set, or take off (false)
--   Lists.NpcIds() / NpcAdd(id, name) / NpcRemove(id) / NpcSummary(id)
--   Lists.CastKey(text)                     a typed id or name -> its key
--   Lists.CastColorByName(d, name)          for the cast bar's colour pass
--   Lists.CastMore(spellID, name)           its "more" record, or nil
--   Lists.CastSet(key, field, value) / CastColor(key[, r, g, b])
--   Lists.CastKeys() / CastAdd(key) / CastRemove(key) / CastLabel(key)
--   Lists.CastStarted(spellID, name)        the sound of a cast that begins
--   Lists.Share(kind) / Import(text)        kind: "npcs" | "casts"
--
-- WHERE IT IS ASKED. NP_Core's size and opacity passes (PlateScale,
-- PlateAlpha) and NP_Health's FillName ask Lists.Npc for the plate's NPC;
-- NP_Cast asks for the cast's colour, name and sound. Each is one table
-- read for a plate / a cast that is not in a list.
--
-- A HIDDEN PLATE is fully see-through, not gone: it can still be clicked
-- where it would be. (A plate cannot be taken away from the game in a fight.)

local ADDON_NAME = ...
-- Zacui_Nameplates is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end

local NP = ns.Nameplates
if not NP then return end

local L = {}
NP.Lists = L

L.SCALE_MIN, L.SCALE_MAX = 0.5, 2
L.SOUND_GAP = 1            -- seconds before the same cast's sound may play again

local function DB() return NP.DB() end
local function Table(d, key)
    local t = d[key]
    if type(t) ~= "table" then t = {} d[key] = t end
    return t
end
local function Text(v)
    if type(v) ~= "string" then return nil end
    v = v:gsub("^%s+", ""):gsub("%s+$", "")
    return v ~= "" and v or nil
end

-- ============================================================
-- NPCS
-- ============================================================
function L.Npc(npcId)
    local m = DB().npcMore
    return m and m[npcId] or nil
end

-- field: "name" (text), "scale" (times, 1 = as it is), "hide" (true)
function L.NpcSet(npcId, field, value)
    local d = DB()
    local more = Table(d, "npcMore")
    local rec = more[npcId]
    if field == "name" then value = Text(value)
    elseif field == "scale" then
        value = tonumber(value)
        if value then
            if value < L.SCALE_MIN then value = L.SCALE_MIN elseif value > L.SCALE_MAX then value = L.SCALE_MAX end
            if math.abs(value - 1) < 0.005 then value = nil end
        end
    elseif field == "hide" then value = value and true or nil
    else return end
    if value == nil and not rec then return end
    if not rec then rec = {} more[npcId] = rec end
    rec[field] = value
    -- (a record that says nothing is not kept)
    if next(rec) == nil then more[npcId] = nil end
end

-- r given: set; r == false: take the colour off; nothing: read
function L.NpcColor(npcId, r, g, b)
    local d = DB()
    local colors = Table(d, "npcColors")
    if r == false then colors[npcId] = nil return nil end
    if r then colors[npcId] = { r, g, b } end
    local c = colors[npcId]
    if c then return c[1], c[2], c[3] end
    return nil
end

-- every NPC in the list (a colour, something more, or just added), by name
function L.NpcIds()
    local d = DB()
    local seen, out = {}, {}
    for _, key in ipairs({ "npcColors", "npcMore", "npcListed" }) do
        for id in pairs(type(d[key]) == "table" and d[key] or {}) do
            if type(id) == "number" and not seen[id] then
                seen[id] = true
                out[#out + 1] = id
            end
        end
    end
    local names = d.npcNames or {}
    table.sort(out, function(a, b)
        local na, nb = names[a], names[b]
        if na and nb and na ~= nb then return na < nb end
        if (na ~= nil) ~= (nb ~= nil) then return na ~= nil end
        return a < b
    end)
    return out
end

-- An NPC put in the list with nothing decided yet stays listed (npcListed)
-- until something is decided or it is removed.
function L.NpcAdd(npcId, name)
    npcId = tonumber(npcId)
    if not npcId or npcId <= 0 or npcId ~= math.floor(npcId) then return nil, "that is not an NPC id" end
    local d = DB()
    Table(d, "npcListed")[npcId] = true
    name = Text(name)
    if name then Table(d, "npcNames")[npcId] = name end
    return npcId
end
function L.NpcRemove(npcId)
    local d = DB()
    for _, key in ipairs({ "npcColors", "npcMore", "npcListed" }) do
        if type(d[key]) == "table" then d[key][npcId] = nil end
    end
end
function L.NpcListed(npcId)
    local d = DB()
    return (d.npcColors and d.npcColors[npcId] ~= nil) or (d.npcMore and d.npcMore[npcId] ~= nil)
        or (d.npcListed and d.npcListed[npcId] ~= nil) or false
end

-- Is this one of the colours ZacUI came with (or an old save's) for a
-- creature this game has never shown? It has a colour and nothing else: no
-- name learned, nothing more set, not added by hand. The page counts these
-- in one line instead of a row each - there are hundreds.
function L.NpcDormant(npcId)
    local d = DB()
    if d.npcNames and d.npcNames[npcId] then return false end
    if d.npcMore and d.npcMore[npcId] then return false end
    if d.npcListed and d.npcListed[npcId] then return false end
    return (d.npcColors and d.npcColors[npcId] ~= nil) or false
end

-- the creature's own name as it was last seen, or nil
function L.NpcName(npcId)
    local n = DB().npcNames
    return n and n[npcId] or nil
end
-- a plate appeared: learn the name of a listed creature (NP_Core)
function L.NpcSeen(npcId, name)
    if not npcId or not L.NpcListed(npcId) then return end
    local d = DB()
    local names = Table(d, "npcNames")
    if not names[npcId] and type(name) == "string" and name ~= "" then names[npcId] = name end
end

-- what the list says about it, in words, for its row
function L.NpcSummary(npcId)
    local d = DB()
    local parts = {}
    if d.npcColors and d.npcColors[npcId] then parts[#parts + 1] = "its own colour" end
    local rec = d.npcMore and d.npcMore[npcId]
    if rec then
        if rec.name then parts[#parts + 1] = "shown as \"" .. rec.name .. "\"" end
        if rec.scale then parts[#parts + 1] = math.floor(rec.scale * 100 + 0.5) .. "% size" end
        if rec.hide then parts[#parts + 1] = "hidden" end
    end
    if #parts == 0 then return "nothing set yet" end
    return table.concat(parts, ", ")
end

-- ============================================================
-- CASTS
-- ============================================================
-- A typed id or name -> the key it is kept under. A number the game knows
-- as a spell is that id; anything else is taken as a name.
function L.CastKey(text)
    if type(text) == "number" then return text end
    text = Text(text)
    if not text then return nil end
    local id = tonumber(text)
    if id then
        if id > 0 and id == math.floor(id) then return id end
        return nil
    end
    return text:lower()
end

-- Are there entries kept under a name? Counted once per settings table and
-- per change (Lists.Changed), so a cast asks the name lists only when one
-- exists - and never lower-cases a spell's name for nothing.
local namedFor, namedAlerts, namedMore = nil, false, false
local function Named(d)
    if namedFor ~= d then
        namedFor, namedAlerts, namedMore = d, false, false
        for k in pairs(type(d.castAlerts) == "table" and d.castAlerts or {}) do
            if type(k) == "string" then namedAlerts = true break end
        end
        for k in pairs(type(d.castMore) == "table" and d.castMore or {}) do
            if type(k) == "string" then namedMore = true break end
        end
    end
    return namedAlerts, namedMore
end
function L.Changed() namedFor = nil end

-- the cast bar's colour for a spell listed by its name (its id was asked
-- by the caller already), or nil
function L.CastColorByName(d, name)
    local alerts = Named(d)
    if not alerts or type(name) ~= "string" then return nil end
    return d.castAlerts[name:lower()]
end

function L.CastMore(spellID, name)
    local d = DB()
    local more = d.castMore
    if not more then return nil end
    local rec = spellID and more[spellID]
    if rec then return rec end
    local _, named = Named(d)
    if named and type(name) == "string" then return more[name:lower()] end
    return nil
end

-- field: "name" (text), "sound" (what ZacUI's sound picker gives)
function L.CastSet(key, field, value)
    if key == nil then return end
    local d = DB()
    local more = Table(d, "castMore")
    local rec = more[key]
    if field == "name" then value = Text(value)
    elseif field == "sound" then
        if value == "" or value == "none" then value = nil end
    else return end
    if value == nil and not rec then return end
    if not rec then rec = {} more[key] = rec end
    rec[field] = value
    if next(rec) == nil then more[key] = nil end
    L.Changed()
end

function L.CastColor(key, r, g, b)
    if key == nil then return nil end
    local d = DB()
    local alerts = Table(d, "castAlerts")
    if r == false then alerts[key] = nil L.Changed() return nil end
    if r then alerts[key] = { r, g, b } L.Changed() end
    local c = alerts[key]
    if c then return c[1], c[2], c[3] end
    return nil
end

function L.CastKeys()
    local d = DB()
    local seen, ids, names = {}, {}, {}
    for _, tkey in ipairs({ "castAlerts", "castMore", "castListed" }) do
        for k in pairs(type(d[tkey]) == "table" and d[tkey] or {}) do
            if not seen[k] then
                seen[k] = true
                if type(k) == "number" then ids[#ids + 1] = k
                elseif type(k) == "string" then names[#names + 1] = k end
            end
        end
    end
    table.sort(names)
    table.sort(ids)
    local out = {}
    for _, k in ipairs(names) do out[#out + 1] = k end
    for _, k in ipairs(ids) do out[#out + 1] = k end
    return out
end

function L.CastAdd(text)
    local key = L.CastKey(text)
    if key == nil then return nil, "type a spell's name or its id" end
    if type(key) == "number" and not (GetSpellInfo and GetSpellInfo(key)) then
        return nil, "that is not a spell id this game knows"
    end
    Table(DB(), "castListed")[key] = true
    return key
end
function L.CastRemove(key)
    local d = DB()
    for _, tkey in ipairs({ "castAlerts", "castMore", "castListed" }) do
        if type(d[tkey]) == "table" then d[tkey][key] = nil end
    end
    L.Changed()
end

-- "Fireball (133)" for an id, the name as typed for a name
function L.CastLabel(key)
    if type(key) == "number" then
        local name = GetSpellInfo and GetSpellInfo(key)
        return (name or "?") .. "  |cff888888(" .. key .. ")|r"
    end
    return tostring(key) .. "  |cff888888(every rank)|r"
end

function L.CastSummary(key)
    local d = DB()
    local parts = {}
    if d.castAlerts and d.castAlerts[key] then parts[#parts + 1] = "its own colour" end
    local rec = d.castMore and d.castMore[key]
    if rec then
        if rec.name then parts[#parts + 1] = "shown as \"" .. rec.name .. "\"" end
        if rec.sound then parts[#parts + 1] = "a sound" end
    end
    if #parts == 0 then return "nothing set yet" end
    return table.concat(parts, ", ")
end

-- a NEW cast began on a plate (NP_Cast): its sound, if it has one
local lastSound = {}
function L.CastStarted(spellID, name)
    local rec = L.CastMore(spellID, name)
    local what = rec and rec.sound
    if not what or not ns.PlaySoundRef then return false end
    local key = spellID or name
    local now = GetTime and GetTime() or 0
    if lastSound[key] and now - lastSound[key] < L.SOUND_GAP then return false end
    lastSound[key] = now
    return ns.PlaySoundRef(what) and true or false
end

-- ============================================================
-- AS TEXT
-- ============================================================
local SHARE = { npcs = "ZacUINpcs", casts = "ZacUICasts" }
local function Colour(c)
    if type(c) ~= "table" then return nil end
    local r, g, b = tonumber(c[1]), tonumber(c[2]), tonumber(c[3])
    if not (r and g and b) then return nil end
    local function U(v) return v < 0 and 0 or (v > 1 and 1 or v) end
    return { U(r), U(g), U(b) }
end

-- the whole list of a kind as text, or nil when it is empty
function L.Share(kind)
    local P = ns.Profiles
    if not (P and P.PackString and SHARE[kind]) then return nil end
    local d = DB()
    local out = {}
    if kind == "npcs" then
        for _, id in ipairs(L.NpcIds()) do
            local rec = d.npcMore and d.npcMore[id] or {}
            out[#out + 1] = { id = id, color = Colour(d.npcColors and d.npcColors[id]), name = rec.name,
                scale = rec.scale, hide = rec.hide, known = d.npcNames and d.npcNames[id] }
        end
    else
        for _, key in ipairs(L.CastKeys()) do
            local rec = d.castMore and d.castMore[key] or {}
            out[#out + 1] = { key = key, color = Colour(d.castAlerts and d.castAlerts[key]), name = rec.name,
                sound = rec.sound }
        end
    end
    if #out == 0 then return nil end
    return P.PackString(SHARE[kind], { list = out })
end

-- Text someone sent: either list. What it holds is ADDED to yours; an entry
-- you already have is replaced by theirs. -> "npcs" | "casts", how many;
-- or nil and why not.
function L.Import(text)
    local P = ns.Profiles
    if not (P and P.UnpackString) then return nil, "sharing is not available" end
    if type(text) ~= "string" or not text:find("%S") then return nil, "nothing to import" end
    local kind = text:match("^%s*ZacUINpcs:") and "npcs" or (text:match("^%s*ZacUICasts:") and "casts") or nil
    if not kind then return nil, "this is not a list of NPCs or casts from ZacUI" end
    local data, err = P.UnpackString(SHARE[kind], text)
    if not data then return nil, err end
    if type(data.list) ~= "table" then return nil, "the list in it is empty" end
    local n = 0
    for _, e in ipairs(data.list) do
        if type(e) == "table" then
            if kind == "npcs" then
                local id = L.NpcAdd(e.id, type(e.known) == "string" and e.known or nil)
                if id then
                    local c = Colour(e.color)
                    if c then L.NpcColor(id, c[1], c[2], c[3]) end
                    L.NpcSet(id, "name", e.name)
                    L.NpcSet(id, "scale", e.scale)
                    L.NpcSet(id, "hide", e.hide == true)
                    n = n + 1
                end
            else
                local key = type(e.key) == "number" and e.key or L.CastKey(type(e.key) == "string" and e.key or nil)
                if key ~= nil and (type(key) ~= "number" or (key > 0 and key == math.floor(key))) then
                    Table(DB(), "castListed")[key] = true
                    local c = Colour(e.color)
                    if c then L.CastColor(key, c[1], c[2], c[3]) end
                    L.CastSet(key, "name", e.name)
                    L.CastSet(key, "sound", type(e.sound) == "string" and e.sound or nil)
                    n = n + 1
                end
            end
        end
    end
    L.Changed()
    if n == 0 then return nil, "nothing in it could be read" end
    return kind, n
end
