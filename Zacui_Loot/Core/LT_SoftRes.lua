-- LT_SoftRes - the raid's soft reserves (softres.it), as the loot master
-- shares them: who reserved which item, shown on the item's tooltip and
-- in the roll window, and the items you reserved yourself.
-- Part of ZacUI; load order is set by the TOC.
--
-- ON THE WIRE (facts, not Gargul's code): action 3 carries the import
-- string the loot master pasted from softres.it. The "Gargul export" is
-- base64 of zlib of JSON:
--   { metadata = { id, updatedAt (or updated_at), hidden, ... },
--     softreserves = { { name, class, note, plusOnes, items = { { id } } } },
--     hardreserves = { { id, for, note } } }
-- An older export is CSV with a header line (ItemId, Name, Class, Note,
-- Plus columns). A raider who joins asks the master looter (or the leader)
-- with action 8, content { currentSoftResID, softResDataUpdatedAt,
-- revision, partial }; the answer comes back as action 3, unless the
-- reserves are hidden.
--
-- GARGUL 9.0.0 lets a loot master change reserves in game and run a
-- "session" raiders reserve in. What that adds on the wire:
--   * a list changed in game carries metadata.gargul = { revision,
--     Session = { host, locked, hideReserves, ... }, ... }; the revision
--     goes up with every change and decides which copy is newer.
--   * changes (52), to the group: { id, previous, revision, at, Players =
--     { { name = the player's key, Entry = { name, class, Items = { item
--     ids } } or nothing: no reserves left } } }. They fit a list at
--     revision "previous" or later; a raider behind that asks for the
--     whole list. A full list follows once the session is locked.
--   * session (50), while the reserves are hidden (until the session is
--     locked nobody but the host knows them all): { id, revision, inGame,
--     Session, HardReserves, Own = this raider's entry (only in a whisper
--     to them), empty }; { id, closed = true } when the host ends it.
-- Read here; reserving through the addon (51) is Gargul's own window.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
if not Comm then return end
local A = Comm.A

local LibStub = _G.LibStub
local LibDeflate = LibStub and LibStub("LibDeflate", true)

local SR = {}
LT.SoftRes = SR

local byte, char, sub, lower = string.byte, string.char, string.sub, string.lower
local floor = math.floor

-- ============================================================
-- BASE64 (the standard alphabet; padding and line breaks allowed)
-- ============================================================
local B64 = {}
do
    local abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    for i = 1, 64 do B64[byte(abc, i)] = i - 1 end
    B64[byte("-")] = 62   -- (the URL-safe alphabet too)
    B64[byte("_")] = 63
end

local function Base64Decode(s)
    local out, acc, bits = {}, 0, 0
    for i = 1, #s do
        local c = byte(s, i)
        local v = B64[c]
        if v then
            acc = acc * 64 + v
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local p = 2 ^ bits
                local b = floor(acc / p)
                out[#out + 1] = char(b)
                acc = acc - b * p
            end
        elseif c == 61 then   -- "="
            break
        elseif c ~= 10 and c ~= 13 and c ~= 32 and c ~= 9 then
            return nil
        end
    end
    return table.concat(out)
end
SR._Base64Decode = Base64Decode

-- ============================================================
-- JSON (enough for softres.it's export: objects, arrays, strings with
-- escapes, numbers, true / false / null)
-- ============================================================
local function Utf8(cp)
    if cp < 0x80 then return char(cp) end
    if cp < 0x800 then return char(0xC0 + floor(cp / 0x40), 0x80 + cp % 0x40) end
    if cp < 0x10000 then
        return char(0xE0 + floor(cp / 0x1000), 0x80 + floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
    end
    return char(0xF0 + floor(cp / 0x40000), 0x80 + floor(cp / 0x1000) % 0x40,
        0x80 + floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
end

local ESC = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function JsonDecode(s)
    local i = 1
    local Value
    local function Skip() i = s:find("[^ \t\r\n]", i) or (#s + 1) end
    local function Fail() error("bad JSON at " .. i, 0) end
    local function String()
        i = i + 1
        local parts = {}
        while true do
            local j = s:find('["\\]', i)
            if not j then Fail() end
            parts[#parts + 1] = sub(s, i, j - 1)
            if sub(s, j, j) == '"' then i = j + 1 break end
            local e = sub(s, j + 1, j + 1)
            if e == "u" then
                local cp = tonumber(sub(s, j + 2, j + 5), 16)
                if not cp then Fail() end
                i = j + 6
                -- a surrogate pair
                if cp >= 0xD800 and cp <= 0xDBFF and sub(s, i, i + 1) == "\\u" then
                    local lo = tonumber(sub(s, i + 2, i + 5), 16)
                    if lo and lo >= 0xDC00 and lo <= 0xDFFF then
                        cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
                        i = i + 6
                    end
                end
                parts[#parts + 1] = Utf8(cp)
            else
                if not ESC[e] then Fail() end
                parts[#parts + 1] = ESC[e]
                i = j + 2
            end
        end
        return table.concat(parts)
    end
    Value = function()
        Skip()
        local c = sub(s, i, i)
        if c == "{" then
            i = i + 1
            local t = {}
            Skip()
            if sub(s, i, i) == "}" then i = i + 1 return t end
            while true do
                Skip()
                if sub(s, i, i) ~= '"' then Fail() end
                local k = String()
                Skip()
                if sub(s, i, i) ~= ":" then Fail() end
                i = i + 1
                t[k] = Value()
                Skip()
                local d = sub(s, i, i)
                i = i + 1
                if d == "}" then return t end
                if d ~= "," then Fail() end
            end
        elseif c == "[" then
            i = i + 1
            local t = {}
            Skip()
            if sub(s, i, i) == "]" then i = i + 1 return t end
            while true do
                t[#t + 1] = Value()
                Skip()
                local d = sub(s, i, i)
                i = i + 1
                if d == "]" then return t end
                if d ~= "," then Fail() end
            end
        elseif c == '"' then
            return String()
        elseif sub(s, i, i + 3) == "true" then i = i + 4 return true
        elseif sub(s, i, i + 4) == "false" then i = i + 5 return false
        elseif sub(s, i, i + 3) == "null" then i = i + 4 return nil
        else
            local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
            if not num or num == "" then Fail() end
            i = i + #num
            return tonumber(num)
        end
    end
    local ok, v = pcall(Value)
    if not ok then return nil end
    return v
end
SR._JsonDecode = JsonDecode

-- ============================================================
-- READING AN IMPORT STRING
-- ============================================================
local function Key(name) return lower((tostring(name or ""):gsub("%s+", ""))) end
-- Gargul's key for a player in a list (Forever writes one name two ways)
local function PlayerKey(name)
    name = lower(tostring(name or ""))
    if LT.forever then name = name:gsub("[%s%-]", "") end
    return name
end

-- a list's reserves, one player at a time
local function Drop(d, key)
    for id, list in pairs(d.byItem) do
        for i = #list, 1, -1 do
            if PlayerKey(list[i].name) == key then table.remove(list, i) end
        end
        if #list == 0 then d.byItem[id] = nil end
    end
end
-- entry = { name, class, Items = { item ids, one per reserve } }
local function Put(d, entry)
    if type(entry) ~= "table" or type(entry.name) ~= "string" or entry.name == "" or type(entry.Items) ~= "table" then
        return
    end
    local counts = {}
    for _, id in ipairs(entry.Items) do
        id = tonumber(id)
        if id and id > 0 and id == floor(id) then counts[id] = (counts[id] or 0) + 1 end
    end
    for id, n in pairs(counts) do
        local list = d.byItem[id] or {}
        d.byItem[id] = list
        list[#list + 1] = { name = entry.name, class = type(entry.class) == "string" and entry.class or nil, n = n }
    end
end
local function Hard(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for _, h in pairs(list) do
        local id = type(h) == "table" and tonumber(h.id)
        if id and id > 0 then
            out[id] = { who = h["for"] and tostring(h["for"]) or "", note = h.note and tostring(h.note) or "" }
        end
    end
    return out
end

-- -> { id, updatedAt, byItem = { [itemID] = { { name, class, n } } },
--      hard = { [itemID] = { who, note } }, rev = Gargul's revision of a
--      list changed in game, host = who runs its session } or nil
local function FromJson(text)
    if not LibDeflate then return nil end
    local raw = Base64Decode(text:gsub("%s+", ""))
    if not raw or raw == "" then return nil end
    local json = LibDeflate:DecompressZlib(raw)
    if not json then return nil end
    local data = JsonDecode(json)
    if type(data) ~= "table" or type(data.softreserves) ~= "table" or type(data.metadata) ~= "table" then return nil end
    local meta = data.metadata
    local shared = type(meta.gargul) == "table" and meta.gargul or nil
    local session = shared and type(shared.Session) == "table" and shared.Session or nil
    local out = { id = tostring(meta.id or ""), updatedAt = tonumber(meta.updated_at or meta.updatedAt) or 0,
        byItem = {}, hard = {}, hidden = meta.hidden == true or nil,
        rev = shared and (tonumber(shared.revision) or 1) or nil,
        inGame = shared and shared.inGame == true or nil,
        host = session and type(session.host) == "string" and session.host ~= "" and session.host or nil }
    for _, e in pairs(data.softreserves) do
        if type(e) == "table" and type(e.name) == "string" and type(e.items) == "table" then
            local counts = {}
            for _, it in pairs(e.items) do
                local id = tonumber(type(it) == "table" and it.id or it)
                if id and id > 0 then counts[id] = (counts[id] or 0) + 1 end
            end
            for id, n in pairs(counts) do
                local list = out.byItem[id] or {}
                out.byItem[id] = list
                list[#list + 1] = { name = e.name, class = type(e.class) == "string" and e.class or nil, n = n }
            end
        end
    end
    out.hard = Hard(data.hardreserves)
    return out
end

local function FromCsv(text)
    local cols, out, first = {}, { id = "csv", updatedAt = 0, byItem = {}, hard = {} }, true
    local seen = {}
    for line in text:gmatch("[^\r\n]+") do
        local cells = {}
        for cell in (line .. ","):gmatch("([^,]*),") do cells[#cells + 1] = cell end
        if first then
            for i, name in ipairs(cells) do cols[name] = i end
            first = false
        else
            local id = tonumber(cols.ItemId and cells[cols.ItemId])
            local name = cols.Name and cells[cols.Name]
            if id and id > 0 and name and name ~= "" then
                local k = id .. ":" .. Key(name)
                if seen[k] then
                    seen[k].n = seen[k].n + 1
                else
                    local list = out.byItem[id] or {}
                    out.byItem[id] = list
                    local e = { name = name, class = cols.Class and cells[cols.Class] or nil, n = 1 }
                    list[#list + 1] = e
                    seen[k] = e
                end
            end
        end
    end
    return next(out.byItem) and out or nil
end

function SR.Parse(text)
    if type(text) ~= "string" or text == "" then return nil end
    if text:find(",", 1, true) then return FromCsv(text) end
    return FromJson(text)
end

-- ============================================================
-- KEEPING THEM (per character: a raid's reserves are not a setting)
-- ============================================================
function SR.Data()
    local d = LT.Char().softres
    return type(d) == "table" and d or nil
end

function SR.Clear()
    LT.Char().softres = nil
end

-- only our own reserves are known: the session hides the others for now
function SR.Hidden()
    local d = SR.Data()
    return d ~= nil and d.partial == true
end

-- who reserved this item: a list of { name, class, n }, and the hard
-- reserve if there is one
function SR.ForItem(itemID)
    local d = SR.Data()
    if not (d and itemID) then return nil, nil end
    return d.byItem[itemID], d.hard[itemID]
end

function SR.Mine()
    local d = SR.Data()
    local out = {}
    if not d then return out end
    local me = Key(LT.me)
    for id, list in pairs(d.byItem) do
        for _, e in ipairs(list) do
            if Key(e.name) == me or Key(e.name):match("^" .. me .. "%-") then out[#out + 1] = { id = id, n = e.n } end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- "Bob (x2), Cat" in class colours
function SR.Names(list)
    local parts = {}
    for _, e in ipairs(list or {}) do
        local name = e.name:sub(1, 1):upper() .. e.name:sub(2)
        local unit = LT.UnitOf(name)
        local s = unit and LT.Colored(name) or name
        if e.n and e.n > 1 then s = s .. " (x" .. e.n .. ")" end
        parts[#parts + 1] = s
    end
    return table.concat(parts, ", ")
end

local function Take(text, sender)
    local d = SR.Parse(text)
    if not d then
        LT.Print("Could not read the soft reserves " .. LT.Show(sender) .. " shared.")
        return
    end
    -- the list we already hold, sent again (Gargul 9.0.0 sends the whole
    -- list after changes and to whoever asks): only a newer copy counts
    local old = SR.Data()
    local same = old and d.id ~= "" and old.id == d.id
    if same and d.rev and not old.partial then
        if d.rev <= (old.rev or 0) then return end
        d.from, d.at = sender, time()
        LT.Char().softres = d
        return
    end
    -- a copy without the changes made in game that we know about
    if same and not d.rev and (old.rev or 0) > 0 and d.updatedAt <= (old.updatedAt or 0) then return end
    d.from, d.at = sender, time()
    local n = 0
    for _ in pairs(d.byItem) do n = n + 1 end
    LT.Char().softres = d
    local mine = SR.Mine()
    LT.Print("Soft reserves from " .. LT.Colored(sender) .. ": " .. n .. " items reserved"
        .. (#mine > 0 and (", " .. #mine .. " of them by you") or "") .. ".")
end
SR._Take = Take   -- (tests)

Comm.On(A.broadcastSoftRes, function(msg)
    if msg.isSelf then return end
    if type(msg.content) ~= "string" or msg.content == "" then return end
    -- shared with the group by the loot master, or sent to us on request
    if msg.channel ~= "WHISPER" and not LT.MayRun(msg.sender) then return end
    Take(msg.content, msg.sender)
end)

-- ask someone for the raid's reserves; what we hold goes along, so they
-- only answer when theirs is newer
local function Request(to)
    local d = SR.Data()
    Comm.Send({ action = A.requestSoftResData, channel = "WHISPER", recipient = to,
        content = { currentSoftResID = d and d.id or nil, softResDataUpdatedAt = d and d.updatedAt or nil,
            revision = d and d.rev or nil, partial = d and d.partial or nil } })
end
-- (a change we cannot place: not everyone asks at the same moment)
local requestTimer
local function RequestSoon(to)
    if requestTimer or LT.IsMe(to) then return end
    requestTimer = C_Timer.NewTimer(1 + math.random() * 3, function()
        requestTimer = nil
        if IsInGroup() then Request(to) end
    end)
end

-- the loot master changed some players' reserves
Comm.On(A.broadcastSoftResChanges, function(msg)
    local c = msg.content
    if msg.isSelf or not LT.MayRun(msg.sender) then return end
    local d = SR.Data()
    if not d or d.id ~= c.id then return RequestSoon(msg.sender) end
    -- hidden reserves come one raider at a time; during a session only its host decides
    if d.partial or (d.host and not LT.SameName(d.host, msg.sender)) then return end
    if (tonumber(c.previous) or 0) > (d.rev or 0) then return RequestSoon(msg.sender) end
    for _, p in pairs(c.Players) do
        if type(p) == "table" and type(p.name) == "string" and p.name ~= "" then
            Drop(d, PlayerKey(p.name))
            Put(d, p.Entry)
        end
    end
    d.rev = math.max(d.rev or 0, tonumber(c.revision) or 0)
    d.updatedAt = math.max(d.updatedAt or 0, tonumber(c.at) or time())
    d.at = time()
    d.importString = nil   -- (a list we imported ourselves is theirs now: ours no longer says what is reserved)
end)

-- a session whose reserves are hidden: its hard reserves and our own
local askedOwn = {}
Comm.On(A.broadcastSoftResSession, function(msg)
    local c = msg.content
    if msg.isSelf or not LT.MayRun(msg.sender) then return end
    local d = SR.Data()
    local same = d ~= nil and d.id == c.id
    if c.resumed then return end                      -- (between two hosts)
    if c.closed then
        if not (same and d.host) then return end
        -- nothing is left of a list made in game, or of one we only held our part of
        if d.partial or d.inGame then
            SR.Clear()
            LT.Print(LT.Colored(msg.sender) .. " closed the soft-reserve session.")
        else
            d.host = nil
        end
        return
    end
    local session = c.Session
    if type(session) ~= "table" or type(session.host) ~= "string" or session.host == "" then return end
    local rev = tonumber(c.revision) or 1
    if same and rev < (d.rev or 0) then return end
    local keeps = same and not d.partial
    local own
    if type(c.Own) == "table" then
        own = { byItem = {} }
        Put(own, c.Own)
        own = own.byItem
    elseif c.Own == nil and same and not c.empty then
        own = false                                   -- (not said: what we hold stays)
    end
    local me = PlayerKey(LT.me)
    if keeps then
        if own ~= false then
            Drop(d, me)
            Drop(d, PlayerKey(LT.MyFqn()))
            for id, list in pairs(own or {}) do
                d.byItem[id] = d.byItem[id] or {}
                for _, e in ipairs(list) do table.insert(d.byItem[id], e) end
            end
        end
    else
        local first = not same
        d = { id = c.id, updatedAt = time(), partial = true, hidden = true, inGame = c.inGame == true or nil,
            byItem = (own == false and d.byItem) or own or {}, from = msg.sender }
        LT.Char().softres = d
        if first then
            LT.Print(LT.Colored(msg.sender) .. " runs a soft-reserve session with hidden reserves: you see your own "
                .. "and the hard reserves until it is locked.")
        end
    end
    d.hard, d.rev, d.host, d.at, d.importString = Hard(c.HardReserves), rev, session.host, time(), nil
    -- we may be on a list the host imported: only the host can tell
    local sid = tostring(session.id or c.id)
    if c.Own == nil and not c.empty and not askedOwn[sid] then
        askedOwn[sid] = true
        RequestSoon(session.host)
    end
end)

-- ask the master looter (or the leader) for the raid's reserves
function SR.Ask()
    if not IsInGroup() then return end
    local to = LT.MasterLooterName()
    if not to then
        for _, unit in ipairs(ns.Roster.Units()) do
            if UnitIsGroupLeader(unit) then
                local n, r = UnitName(unit)
                to = n and ((r and r ~= "") and (n .. "-" .. r) or n)
                break
            end
        end
    end
    if not to or LT.IsMe(to) then return end
    Request(to)
end

-- joining a group (or logging in to one): ask once
local wasInGroup = false
local group = CreateFrame("Frame")
group:RegisterEvent("GROUP_ROSTER_UPDATE")
group:RegisterEvent("PLAYER_ENTERING_WORLD")
group:SetScript("OnEvent", function()
    local now = IsInGroup()
    if now and not wasInGroup and LT.Running() then C_Timer.After(5, SR.Ask) end
    wasInGroup = now
end)

-- ============================================================
-- THE TOOLTIP: who reserved the item
-- ============================================================
local function AddLines(tt, data)
    if not LT.Running() or not tt then return end
    local id = data and data.id
    if not id and tt.GetItem then
        local _, link = tt:GetItem()
        id = LT.ItemID(link)
    end
    if not id then return end
    local list, hard = SR.ForItem(id)
    if not (list or hard) then return end
    if hard then
        local c = ns.GetColor("text", "red")
        tt:AddLine("Hard-reserved" .. ((hard.who ~= "") and (" for " .. hard.who) or "")
            .. ((hard.note ~= "") and (": " .. hard.note) or ""), c.r, c.g, c.b, true)
    end
    if list then
        local c = ns.GetColor("text", "gold")
        tt:AddLine("Soft-reserved by " .. SR.Names(list), c.r, c.g, c.b, true)
    end
    if tt.Show then tt:Show() end
end
SR._AddLines = AddLines   -- (tests)

local hooked = false
function SR.HookTooltips()
    if hooked then return end
    hooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            if tt == GameTooltip or tt == ItemRefTooltip then AddLines(tt, data) end
        end)
        return
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript and (not tt.HasScript or tt:HasScript("OnTooltipSetItem")) then
            pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self) AddLines(self, nil) end)
        end
    end
end
