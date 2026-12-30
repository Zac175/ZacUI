-- QoL_BuffRemoverMore - the buff remover's starter lists, its name-clash
-- check, and lists sent to and taken from the group. Part of ZacUI; loads
-- after QoL_BuffRemover.lua (the TOC sets the order), which does the
-- removing and owns every setting. Nothing here removes a buff.
--
-- STARTER LISTS. A new list is empty, and knowing what to tick takes a
-- while. A starter list is a set of ticks for a kind of character (melee,
-- tank, caster) that is ADDED to what is ticked already: nothing ticked
-- is unticked, no macro is touched. The buffs that do no harm (a heal
-- over time, Thorns, a healer's set proc) come marked "only near the
-- cap", and adding such a list switches that rule on.
--
-- THE NAME CLASH. In a fight a buff can only be cancelled by its name, so
-- two buffs with one name stand or fall together there: Oil of
-- Immolation and the imp's shield are both "Fire Shield". The remover
-- already leaves a ticked name alone in combat while an unticked buff
-- shares it; this says so beside the tick, and says what a name tick
-- takes with it, so neither is a surprise.
--
-- SENT LISTS. The ticks (never the macros) travel to the raid or party as
-- the same line of text the export box makes, in pieces, on the addon
-- channel. Nothing sent is applied by itself: a list for your class waits
-- on the Buffs page until you add it, swap yours for it, or dismiss it.
-- A list for another class is not kept.

local ns = _G.ZacUI
if not ns then return end
local QoL = ns.QoL
local BR = QoL and QoL.BuffRemover
if not BR then return end
local Print = ns.Print

-- ============================================================
-- STARTER LISTS
-- ============================================================
-- keys are the list's (CS_BuffCapData: an entry's first spell id)
local CASTER_BUFFS = { 10157, 23028, 27841, 27681, 25290, 25918, 10170, 10174 }  -- int, spirit, wisdom, amplify, dampen
local UTILITY = { 131, 5697, 11743 }                -- water breathing, unending breath, detect invisibility
local HARMLESS = { 9858, 25315, 25299, 9910, 15359, 16237 }  -- regrowth, renew, rejuvenation, thorns, inspiration, ancestral fortitude
local SET_PROCS = { "Holy Power", "Armor of Faith", "Totemic Power", "Blessing of the Claw" }
local MIGHT = { 25291, 25916 }

local function Join(a, b)
    local out = {}
    for _, v in ipairs(a) do out[#out + 1] = v end
    for _, v in ipairs(b or {}) do out[#out + 1] = v end
    return out
end

BR.PRESETS = {
    { id = "melee", label = "Melee damage", classes = { WARRIOR = true, ROGUE = true },
      desc = "Intellect, Spirit and Wisdom buffs, Amplify and Dampen Magic and the breathing and detection buffs go. "
          .. "Heals over time, Thorns, Inspiration and the healers' set procs only go near the cap.",
      remove = Join(CASTER_BUFFS, UTILITY), room = HARMLESS, roomNames = SET_PROCS },
    { id = "tank", label = "Tank", classes = { WARRIOR = true, DRUID = true },
      desc = "Intellect, Spirit and Wisdom buffs, Amplify and Dampen Magic and the breathing and detection buffs go, "
          .. "and Blessing of Salvation while you tank. Heals, Thorns and armor procs are kept.",
      remove = Join(CASTER_BUFFS, UTILITY), salv = true },
    { id = "caster", label = "Caster or healer",
      classes = { MAGE = true, WARLOCK = true, PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true },
      desc = "Blessing of Might and the breathing and detection buffs go.",
      remove = Join(MIGHT, UTILITY) },
    { id = "fun", label = "Fun and utility",
      desc = "Everything in the list's \"Fun and utility\" group: Noggenfogger, costumes, holiday buffs.",
      cat = "fun" },
}

-- the starter lists this class can use
function BR.Presets()
    local out = {}
    local cls = BR.Class()
    for _, p in ipairs(BR.PRESETS) do
        if not p.classes or p.classes[cls] then out[#out + 1] = p end
    end
    return out
end

-- The preset as the line of text an import takes, for this class. Ids the
-- list does not know (another game version's list) are left out.
function BR.PresetText(p)
    local D = BR.Data()
    if not (p and D) then return nil end
    local remove, room = {}, {}
    local function known(id)
        local e = D.BY_ID[id]
        return e ~= nil and e.key == id and BR.Visible(e) and not BR.Fixed(e)
    end
    for _, id in ipairs(p.remove or {}) do if known(id) then remove[#remove + 1] = id end end
    for _, id in ipairs(p.room or {}) do
        if known(id) then
            remove[#remove + 1] = id
            room[#room + 1] = id
        end
    end
    if p.cat then
        for _, e in ipairs(D.ALL) do
            if e.cat == p.cat and e.key and not e.byName and BR.Visible(e) and not BR.Fixed(e) then
                remove[#remove + 1] = e.key
            end
        end
    end
    local parts = { BR.Class() }
    for i, v in ipairs(remove) do remove[i] = tostring(v) end
    for i, v in ipairs(room) do room[i] = tostring(v) end
    parts[#parts + 1] = "remove=" .. table.concat(remove, ",")
    local names = p.roomNames or {}
    parts[#parts + 1] = "names=" .. table.concat(names, ",")
    if #room > 0 then parts[#parts + 1] = "rmid=" .. table.concat(room, ",") end
    if #names > 0 then parts[#parts + 1] = "rmname=" .. table.concat(names, ",") end
    if p.salv then parts[#parts + 1] = "salv=1" end
    return BR.HEADER .. table.concat(parts, ";"), #remove + #names, (#room + #names) > 0
end

-- Adds the preset's ticks to the list in force. Returns ok, message.
function BR.ApplyPreset(id)
    local p
    for _, q in ipairs(BR.PRESETS) do if q.id == id then p = q break end end
    if not p then return false, "no such starter list" end
    local text, n, hasRoom = BR.PresetText(p)
    if not text then return false, "the buff list is not loaded" end
    if n == 0 then return false, "nothing in it applies to this character" end
    local ok, msg = BR.ApplyImport(text, "merge")
    if ok and hasRoom and BR.Cfg().roomOn ~= true then
        BR.Cfg().roomOn = true
        BR.Changed()
        msg = msg .. " \"Only near the cap\" is now on, for the ones marked that way."
    end
    return ok, msg
end

-- ============================================================
-- THE NAME CLASH
-- ============================================================
local index, indexAt
local function NameIndex()
    local now = GetTime()
    if index and indexAt and now - indexAt < 30 then return index end
    local D = BR.Data()
    index, indexAt = {}, now
    if not D then return index end
    for _, e in ipairs(D.ALL) do
        if BR.Visible(e) then
            for _, n in ipairs(BR.NamesOf(e)) do
                local t = index[n]
                if not t then
                    t = {}
                    index[n] = t
                end
                t[#t + 1] = e
            end
        end
    end
    return index
end

-- A tick from the list (by its key): another buff of the same name that
-- is not ticked. Returns the words for it, or nil.
function BR.ClashOfKey(key)
    local D = BR.Data()
    local e = D and D.BY_ID[key]
    if not e or e.byName then return nil end
    local c = BR.ClassCfg()
    local idx = NameIndex()
    for _, n in ipairs(BR.NamesOf(e)) do
        for _, other in ipairs(idx[n] or {}) do
            if other ~= e and not BR.Fixed(other) and c.remove[other.key] ~= true and c.names[n] ~= true then
                return "Shares the name \"" .. n .. "\" with " .. other.name .. ", which you keep. In a fight a buff "
                    .. "can only be cancelled by name, so this one is left alone there; out of combat it goes as ticked."
            end
        end
    end
    return nil
end

-- A name tick: the list's buffs of that name it takes with it.
function BR.ClashOfName(name)
    local D = BR.Data()
    if not D or (D.BY_NAME and D.BY_NAME[name]) then return nil end
    local found = {}
    for _, e in ipairs(NameIndex()[name] or {}) do
        if not BR.Fixed(e) and not e.byName then found[#found + 1] = e.name end
    end
    if #found == 0 then return nil end
    return "A name tick takes every buff called \"" .. name .. "\": " .. table.concat(found, ", ") .. "."
end

-- ============================================================
-- SENT LISTS
-- ============================================================
local PREFIX = "ZBuffList"
local CHUNK = 200
local MAX_PIECES = 60
local SEND_GAP = 15
local lastSend
local parts = {}             -- [sender .. id] = { n =, got =, at =, [i] = piece }
local inbox = {}             -- [sender] = { text =, n =, at = }
local inboxVer = 0
BR.SHARE_PREFIX = PREFIX

local function Me() return (UnitName("player")) end
local function Short(name)
    if type(name) ~= "string" then return nil end
    return Ambiguate and Ambiguate(name, "short") or (name:match("^[^-]+") or name)
end

-- Sends this list's ticks to the raid or party. Returns ok, message.
function BR.SendList()
    local channel = (IsInRaid and IsInRaid()) and "RAID" or ((IsInGroup and IsInGroup()) and "PARTY" or nil)
    if not channel then return false, "you are not in a group" end
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if not send then return false, "this game version has no addon channel" end
    local now = GetTime()
    if lastSend and now - lastSend < SEND_GAP then
        return false, "sent a moment ago - wait " .. math.ceil(SEND_GAP - (now - lastSend)) .. " s"
    end
    local text = BR.Export(true)
    local n = math.ceil(#text / CHUNK)
    if n > MAX_PIECES then return false, "the list is too long to send" end
    lastSend = now
    local id = string.format("%04x", math.random(0, 65535))
    for i = 1, n do
        send(PREFIX, id .. "\t" .. i .. "\t" .. n .. "\t" .. text:sub((i - 1) * CHUNK + 1, i * CHUNK), channel)
    end
    return true, "sent your list to the " .. (channel == "RAID" and "raid" or "party")
        .. ". It waits on each player's Buffs page until they add it."
end

local function Receive(sender, text)
    local id, i, n, piece = text:match("^(%x%x%x%x)\t(%d+)\t(%d+)\t(.*)$")
    i, n = tonumber(i), tonumber(n)
    if not id or not i or not n or n < 1 or n > MAX_PIECES or i < 1 or i > n then return end
    local now = GetTime()
    -- pieces of a list that never finished are dropped after a minute
    for k, p in pairs(parts) do
        if now - p.at > 60 then parts[k] = nil end
    end
    local key = sender .. id
    local p = parts[key]
    if not p or p.n ~= n then
        p = { n = n, got = 0, at = now }
        parts[key] = p
    end
    if p[i] == nil then p.got = p.got + 1 end
    p[i] = piece
    if p.got < n then return end
    parts[key] = nil
    local whole = {}
    for j = 1, n do whole[j] = p[j] end
    local full = table.concat(whole)
    local d = BR.Decode(full)
    -- kept only for this class: another class's ticks are not yours to take
    if not d or d.class ~= BR.Class() then return end
    local count = #d.remove + #d.names
    if count == 0 then return end
    local fresh = inbox[sender] == nil
    inbox[sender] = { text = full, n = count, at = now }
    inboxVer = inboxVer + 1
    if fresh then
        Print("buffs: " .. sender .. " sent a buff list (" .. count .. " buffs). It is on the Buffs page: "
            .. "add it, swap yours for it, or dismiss it.")
    end
end

-- the lists waiting: { { from =, n =, age = } }, newest first
function BR.Inbox()
    local out, now = {}, GetTime()
    for from, it in pairs(inbox) do out[#out + 1] = { from = from, n = it.n, age = now - it.at } end
    table.sort(out, function(x, y) return x.age < y.age end)
    return out
end
function BR.InboxVersion() return inboxVer end
-- mode "merge": added to your ticks. "ticks": yours replaced by it.
function BR.InboxApply(from, mode)
    local it = inbox[from]
    if not it then return false, "that list is gone" end
    local ok, msg = BR.ApplyImport(it.text, mode == "ticks" and "ticks" or "merge")
    if ok then
        inbox[from] = nil
        inboxVer = inboxVer + 1
    end
    return ok, msg
end
function BR.InboxDrop(from)
    if inbox[from] == nil then return end
    inbox[from] = nil
    inboxVer = inboxVer + 1
end

-- (nothing listens where the remover does not load: Core_Flavor's
-- buff_remover)
if not (ns.FeatureOn and not ns.FeatureOn("buff_remover")) and C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, _, prefix, text, _, sender)
        if prefix ~= PREFIX or type(text) ~= "string" then return end
        sender = Short(sender)
        if not sender or sender == Me() then return end
        if not (BR.Cfg().enabled and BR.Running()) then return end
        Receive(sender, text)
    end)
end
BR._Receive = Receive        -- (for the tests)
