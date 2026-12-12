-- LT_SoftRes - the raid's soft reserves (softres.it), as the loot master
-- shares them: who reserved which item, shown on the item's tooltip and
-- in the roll window, and the items you reserved yourself.
-- Part of ZacUI; load order is set by the TOC.
--
-- ON THE WIRE (facts, not Gargul's code): action 3 carries the import
-- string the loot master pasted from softres.it. The "Gargul export" is
-- base64 of zlib of JSON:
--   { metadata = { id, updatedAt, hidden, ... },
--     softreserves = { { name, class, note, plusOnes, items = { { id } } } },
--     hardreserves = { { id, for, note } } }
-- An older export is CSV with a header line (ItemId, Name, Class, Note,
-- Plus columns). A raider who joins asks the master looter (or the leader)
-- with action 8, content { currentSoftResID, softResDataUpdatedAt }; the
-- answer comes back as action 3, unless the reserves are hidden.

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

-- -> { id, updatedAt, byItem = { [itemID] = { { name, class, n } } },
--      hard = { [itemID] = { who, note } } } or nil
local function FromJson(text)
    if not LibDeflate then return nil end
    local raw = Base64Decode(text:gsub("%s+", ""))
    if not raw or raw == "" then return nil end
    local json = LibDeflate:DecompressZlib(raw)
    if not json then return nil end
    local data = JsonDecode(json)
    if type(data) ~= "table" or type(data.softreserves) ~= "table" or type(data.metadata) ~= "table" then return nil end
    local out = { id = tostring(data.metadata.id or ""), updatedAt = tonumber(data.metadata.updatedAt) or 0,
        byItem = {}, hard = {}, hidden = data.metadata.hidden == true or nil }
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
    if type(data.hardreserves) == "table" then
        for _, h in pairs(data.hardreserves) do
            local id = type(h) == "table" and tonumber(h.id)
            if id and id > 0 then
                out.hard[id] = { who = h["for"] and tostring(h["for"]) or "", note = h.note and tostring(h.note) or "" }
            end
        end
    end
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
    local d = SR.Data()
    Comm.Send({ action = A.requestSoftResData, channel = "WHISPER", recipient = to,
        content = { currentSoftResID = d and d.id or nil, softResDataUpdatedAt = d and d.updatedAt or nil } })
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
