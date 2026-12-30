-- LT_Comm - the loot channel: Gargul's addon prefix, read and written so
-- a loot master on Gargul and raiders on ZacUI (and the other way round)
-- see the same auctions, bids and roll-offs.
-- Part of ZacUI; load order is set by the TOC.
--
-- ON THE WIRE (facts, not Gargul's code; claude/gargul-wire-facts):
--   prefix "GargulComm2", carried by AceComm-3.0 (its usual splitting)
--   text   = LibDeflate EncodeForWoWAddonChannel(
--              CompressDeflate(LibSerialize(payload), level 5))
--   payload  a = action number, b = content, c = sender "Name-Realm",
--            d = correspondence id (when a reply or a receipt is wanted),
--            r = recipient (a whisper routed through the group)
--   a receipt ("confirm") is the correspondence id alone, encoded the
--   same way, whispered back; a reply is action 6 with the same id.
-- We send no version (v): Gargul only checks a version that is there.
-- We do not answer Gargul's version check (action 7): ZacUI is not
-- Gargul and should not be counted as some version of it.
-- THE ONE EXCEPTION is Gargul Master Loot (LT_MasterLoot): its master
-- looter only counts a raider whose answer carries a Gargul version at
-- least its minimum, so those messages carry BUILT_FOR - the release
-- whose behaviour this part follows to the letter, never a newer one.
--
-- WHEN GARGUL CHANGES (2026-12-12, Zac: "make sure if gargul updates it
-- wont break"). Gargul is another author's addon and its messages can
-- change with any release, so nothing read from the channel is trusted
-- to keep its shape:
--   * BUILT_FOR is the Gargul release these messages were last checked
--     against. Every Gargul message carries the oldest Gargul that can
--     still read it (m). One that needs a newer Gargul than BUILT_FOR is
--     left alone - exactly what an old Gargul does with it - and the
--     player is told once, so a changed auction is never half-shown.
--   * SHAPES holds, per action, what its content must at least be for
--     this part to use it. Content that is not that is left alone and
--     told the same way. Fields this part does not know are ignored, so
--     Gargul adding to a message changes nothing here.
--   * an action with no handler here (Gargul's newer features) is
--     dropped without a word.
--   * a handler that still trips over a message reaches the error
--     handler once per kind of message a session, not once a message.
--   * each sender's Gargul version is noted (v): the newest one seen is
--     kept for the Loot page, and one a whole step newer than BUILT_FOR
--     gets a single line in chat.
-- What cannot be promised: if Gargul changes how an auction or a
-- roll-off is sent, this part has to be updated to read the new form.
-- Until then it says so instead of showing something wrong.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
if not LT then return end

local LibStub = _G.LibStub
local AceComm = LibStub and LibStub("AceComm-3.0", true)
local LibSerialize = LibStub and LibStub("LibSerialize", true)
local LibDeflate = LibStub and LibStub("LibDeflate", true)
if not (AceComm and LibSerialize and LibDeflate) then return end

local Comm = {}
LT.Comm = Comm

Comm.PREFIX = "GargulComm2"
-- the Gargul release this part's messages were last checked against
-- (its Comm actions, its minimum version and the content of every
-- message read or sent here: claude/gargul-wire-facts)
Comm.BUILT_FOR = "9.0.0"

-- the actions this part uses (Gargul's numbers)
local A = {
    response = 6,
    requestAppVersion = 7,
    broadcastSoftRes = 3,
    requestSoftResData = 8,
    broadcastSoftResSession = 50,   -- (9.0.0) a session whose reserves are hidden: its state, our own reserves
    broadcastSoftResChanges = 52,   -- (9.0.0) the players whose reserves changed since the last list
    startRollOff = 10,
    stopRollOff = 11,
    startGDKPAuction = 17,
    stopGDKPAuction = 18,
    rescheduleGDKPAuction = 19,
    startGDKPMultiAuction = 20,
    broadcastGDKPSession = 22,
    broadcastGDKPMutation = 23,
    bidOnGDKPMultiAuction = 29,
    announceChangesForGDKPMultiAuction = 30,
    requestRunningGDKPMultiAuctionHash = 31,
    requestRunningGDKPMultiAuctionDetails = 32,
    broadcastAwardMutations = 35,
    requestRollOffBoostedRanges = 36,   -- the bonus-roll ranges, when a roll-off came without them
    -- Gargul Master Loot (since 8.1.6: group loot, rolled for everyone who
    -- opted in the way the master looter set it). LT_MasterLoot is the
    -- raider's side of it.
    gmlActivate = 38,
    gmlOptInRequest = 39,
    gmlPassReport = 40,
    gmlHeartbeat = 41,
    gmlStateChange = 42,
    gmlEnd = 43,
    gmlSyncRequest = 44,
    gmlAssign = 45,
    gmlRollReceived = 46,
    gmlActions = 47,
}
Comm.A = A

-- what each message this part reads is called when the player is told
-- one could not be read
local KIND = {
    [A.broadcastSoftRes] = "soft-reserve list", [A.requestSoftResData] = "soft-reserve request",
    [A.broadcastSoftResSession] = "soft-reserve session", [A.broadcastSoftResChanges] = "soft-reserve changes",
    [A.startRollOff] = "roll-off", [A.stopRollOff] = "roll-off",
    [A.startGDKPAuction] = "auction", [A.stopGDKPAuction] = "auction", [A.rescheduleGDKPAuction] = "auction",
    [A.startGDKPMultiAuction] = "multi-auction", [A.bidOnGDKPMultiAuction] = "multi-auction bid",
    [A.announceChangesForGDKPMultiAuction] = "multi-auction",
    [A.requestRunningGDKPMultiAuctionHash] = "multi-auction", [A.requestRunningGDKPMultiAuctionDetails] = "multi-auction",
    [A.broadcastAwardMutations] = "loot list",
    [A.gmlActivate] = "Gargul Master Loot start", [A.gmlOptInRequest] = "Gargul Master Loot request",
    [A.gmlEnd] = "Gargul Master Loot end", [A.gmlAssign] = "Gargul Master Loot assignment",
    [A.gmlActions] = "Gargul Master Loot rules",
}

-- THE LEAST EACH MESSAGE MUST BE to be used here (only the fields this
-- part cannot do without; anything more is Gargul's own business). An
-- action that is not listed carries nothing this part needs.
local function IsItem(v) return (type(v) == "string" and v ~= "") or type(v) == "number" end
-- a length of time in seconds: a real, positive number of a sane size
-- (not a text, not "not a number", not a week)
local function IsSecs(v) return type(v) == "number" and v == v and v > 0 and v < 86400 end
local SHAPES = {
    [A.broadcastSoftRes] = function(c) return type(c) == "string" end,
    [A.requestSoftResData] = function(c) return c == nil or type(c) == "table" end,
    [A.broadcastSoftResSession] = function(c) return type(c) == "table" and type(c.id) == "string" end,
    [A.broadcastSoftResChanges] = function(c)
        return type(c) == "table" and type(c.id) == "string" and type(c.Players) == "table"
    end,
    [A.startRollOff] = function(c) return type(c) == "table" and IsItem(c.item) and IsSecs(c.time) end,
    [A.startGDKPAuction] = function(c) return type(c) == "table" and IsItem(c.item) and IsSecs(c.duration) end,
    [A.rescheduleGDKPAuction] = function(c) local n = tonumber(c) return n ~= nil and n == n end,
    [A.startGDKPMultiAuction] = function(c) return type(c) == "table" and type(c.ItemDetails) == "table" end,
    [A.bidOnGDKPMultiAuction] = function(c) return type(c) == "string" end,
    [A.announceChangesForGDKPMultiAuction] = function(c) return type(c) == "table" end,
    [A.broadcastAwardMutations] = function(c) return type(c) == "table" end,
    -- Gargul Master Loot: every message names its session
    [A.gmlOptInRequest] = function(c) return type(c) == "table" and type(c.sessionID) == "string" end,
    [A.gmlActivate] = function(c) return type(c) == "table" and type(c.sessionID) == "string" end,
    [A.gmlEnd] = function(c) return type(c) == "table" and type(c.sessionID) == "string" end,
    [A.gmlActions] = function(c) return type(c) == "table" and type(c.sessionID) == "string" end,
    [A.gmlAssign] = function(c)
        return type(c) == "table" and type(c.sessionID) == "string" and type(c.winner) == "string" and IsItem(c.itemLink)
    end,
}
Comm.SHAPES = SHAPES

local floor, lower = math.floor, string.lower

-- ============================================================
-- GARGUL'S VERSIONS
-- ============================================================
-- "8.1.6" -> { 8, 1, 6 }; anything that is not numbers and dots: nil
local function Parts(v)
    if type(v) ~= "string" or not v:match("^%d+[%d%.]*$") then return nil end
    local out = {}
    for n in v:gmatch("%d+") do out[#out + 1] = tonumber(n) end
    return #out > 0 and out or nil
end
-- is a newer than b?  steps: how many leading numbers count (2: 8.2 is
-- newer than 8.1.6, 8.1.9 is not)
function Comm.Newer(a, b, steps)
    local x, y = Parts(a), Parts(b)
    if not (x and y) then return false end
    for i = 1, steps or math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q end
    end
    return false
end
local Newer = Comm.Newer

-- this session: who is on which Gargul, what could not be read
Comm.peers = {}      -- [sender] = version
Comm.unread = {}     -- [action] = { count, from, version, why }
local told = {}      -- one line in chat per thing, a session

-- the newest Gargul seen in a group, kept for the Loot page
local function Note(sender, v)
    if not Parts(v) then return end
    Comm.peers[sender] = v
    local c = LT.Cfg()
    if not c then return end
    local seen = type(c.gargulSeen) == "table" and c.gargulSeen or nil
    if not seen or Newer(v, seen.v) then
        c.gargulSeen = { v = v, who = sender, at = time and time() or 0 }
    end
    -- a whole step newer than what this was checked against: said once
    if Newer(v, Comm.BUILT_FOR, 2) and not told["v" .. v] then
        told["v" .. v] = true
        LT.Print(LT.Show(sender) .. " is on Gargul " .. v .. ", newer than the " .. Comm.BUILT_FOR
            .. " ZacUI's loot windows were checked with. They should still work; if an auction or a roll-off "
            .. "does not show, update ZacUI.")
    end
end

-- a message this part should have been able to use and could not
-- why: "needs" (Gargul says only a newer Gargul can read it), "shape"
-- (its content is not what this part knows), "error" (a handler tripped)
local function Unread(msg, why, need)
    local u = Comm.unread[msg.action]
    if not u then u = { count = 0 } Comm.unread[msg.action] = u end
    u.count, u.from, u.version, u.why = u.count + 1, msg.sender, msg.version, why
    local key = "u" .. msg.action
    if told[key] then return end
    told[key] = true
    local kind = KIND[msg.action] or "message"
    local who = LT.Show(msg.sender)
    local on = Parts(msg.version) and (" (Gargul " .. msg.version .. ")") or ""
    if why == "needs" then
        LT.Print("ZacUI can't show the " .. kind .. " from " .. who .. on .. ": it needs Gargul " .. tostring(need)
            .. " or newer, and ZacUI's loot windows speak Gargul " .. Comm.BUILT_FOR .. ". Update ZacUI; until then "
            .. "Gargul itself still works for this raid.")
    else
        LT.Print("ZacUI couldn't read the " .. kind .. " from " .. who .. on .. ": Gargul has probably changed how it "
            .. "sends these since " .. Comm.BUILT_FOR .. ". Update ZacUI; until then Gargul itself still works for this raid.")
    end
end

-- for a handler that finds, further in, that a message is not one it
-- can use (a multi-auction with no item it can read)
function Comm.Unreadable(msg) return Unread(msg, "shape") end

-- what the Loot page and /zui loot check say
function Comm.Status()
    local lines = { "ZacUI's loot windows speak Gargul " .. Comm.BUILT_FOR .. "'s messages." }
    local c = LT.Cfg()
    local seen = c and type(c.gargulSeen) == "table" and c.gargulSeen or nil
    if seen and Parts(seen.v) then
        local line = "Newest Gargul seen in your groups: " .. seen.v .. " (" .. LT.Show(tostring(seen.who)) .. ")"
        if Newer(seen.v, Comm.BUILT_FOR) then
            line = line .. (Newer(seen.v, Comm.BUILT_FOR, 2) and " - newer than checked; update ZacUI if something does not show."
                or " - a small update, read the same way.")
        end
        lines[#lines + 1] = line
    else
        lines[#lines + 1] = "No one on Gargul has been seen in your groups yet."
    end
    local n = 0
    for action, u in pairs(Comm.unread) do
        n = n + 1
        lines[#lines + 1] = "Not read this session: " .. u.count .. " x " .. (KIND[action] or ("message " .. action))
            .. " from " .. LT.Show(tostring(u.from)) .. (Parts(u.version) and (" (Gargul " .. u.version .. ")") or "") .. "."
    end
    if n == 0 then lines[#lines + 1] = "Every loot message this session was read." end
    return lines
end

-- ============================================================
-- ENCODING
-- ============================================================
function Comm.Encode(value)
    local ok, out = pcall(function()
        local s = LibSerialize:Serialize(value)
        local z = LibDeflate:CompressDeflate(s, { level = 5 })
        return LibDeflate:EncodeForWoWAddonChannel(z)
    end)
    return ok and out or nil
end

function Comm.Decode(text)
    local ok, value = pcall(function()
        local z = LibDeflate:DecodeForWoWAddonChannel(text)
        if not z then return nil end
        local s = LibDeflate:DecompressDeflate(z)
        if not s then return nil end
        local good, v = LibSerialize:Deserialize(s)
        if not good then return nil end
        return v
    end)
    return ok and value or nil
end

-- ============================================================
-- SENDING
-- ============================================================
local carrier = {}
AceComm:Embed(carrier)

local pending = {}   -- [correspondence id] = { onResponse, onConfirm, confirmed }
local nextID = 0
local function NewID()
    local now = floor(GetTime())
    repeat
        nextID = nextID + 1
    until not pending[now .. "." .. nextID]
    return now .. "." .. nextID
end

-- "GROUP" -> RAID / PARTY, or a whisper to ourselves when alone (so a
-- loot master can try things out solo, as Gargul does)
local function Route(channel, recipient)
    if channel == "GROUP" then
        if IsInRaid() then return "RAID", nil end
        if IsInGroup() then return "PARTY", nil end
        return "WHISPER", LT.me
    end
    return channel, recipient
end

-- a whisper target: the name alone for someone on our realm
local function WhisperTarget(name)
    if type(name) ~= "string" then return nil end
    local n, r = name:match("^([^%-]+)%-(.+)$")
    if n and (LT.forever or lower(r) == lower(LT.Realm())) then return n end
    return name
end
Comm.WhisperTarget = WhisperTarget

-- msg = { action, content, channel = "GROUP" | "WHISPER", recipient,
--         onResponse = fn(reply), onConfirm = fn(ok), prio,
--         asGargul = true: carries BUILT_FOR as its version (Gargul
--         Master Loot only; see the top of this file) }
function Comm.Send(msg)
    local channel, target = Route(msg.channel or "GROUP", msg.recipient)
    local payload = { a = msg.action, b = msg.content, c = LT.MyFqn() }
    if msg.asGargul then payload.v = Comm.BUILT_FOR end
    if msg.onResponse or msg.onConfirm or msg.wantsReply then
        local id = NewID()
        payload.d = id
        pending[id] = { onResponse = msg.onResponse, onConfirm = msg.onConfirm, at = GetTime() }
        if msg.onConfirm then
            C_Timer.After(3, function()
                local p = pending[id]
                if p and not p.confirmed and p.onConfirm then
                    p.onConfirm(false)
                    p.onConfirm = nil
                end
            end)
        end
        -- replies stop counting after a minute
        C_Timer.After(60, function() pending[id] = nil end)
    end
    if msg.correspondenceID then payload.d = msg.correspondenceID end
    local text = Comm.Encode(payload)
    if not text then return nil end
    if channel == "WHISPER" then target = WhisperTarget(target) end
    carrier:SendCommMessage(Comm.PREFIX, text, channel, target, msg.prio or "BULK")
    return payload.d
end

-- a reply to a received message (action 6, the same correspondence id)
function Comm.Respond(received, content, asGargul)
    if not (received and received.id) then return end
    Comm.Send({ action = A.response, content = content, channel = "WHISPER",
        recipient = received.sender, correspondenceID = received.id, prio = "NORMAL", asGargul = asGargul })
end

-- the receipt for a received message: its correspondence id, whispered
function Comm.Confirm(received)
    if not (received and received.id) then return end
    local text = Comm.Encode(received.id)
    if not text then return end
    carrier:SendCommMessage(Comm.PREFIX, text, "WHISPER", WhisperTarget(received.sender), "ALERT")
end

-- ============================================================
-- RECEIVING
-- ============================================================
local handlers = {}   -- [action] = fn(msg)
function Comm.On(action, fn) handlers[action] = fn end

-- Forever writes some names "First Last" and some "First-Last"
local function NameKey(s)
    return lower((s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("[%s%-]", "")))
end

local function Receive(prefix, text, distribution, sender)
    if prefix ~= Comm.PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
    local payload = Comm.Decode(text)
    if payload == nil then return end

    -- a receipt for something we sent
    if type(payload) == "string" then
        local p = pending[payload]
        if p and not p.confirmed then
            p.confirmed = true
            if p.onConfirm then p.onConfirm(true) p.onConfirm = nil end
        end
        return
    end
    if type(payload) ~= "table" then return end

    -- a whisper routed through the group for someone else
    if type(payload.r) == "string" and not LT.IsMe(payload.r) then return end

    -- the name inside must be the name the game says it came from
    local claimed = type(payload.c) == "string" and payload.c or sender
    local senderName = sender:match("^([^%-]+)") or sender
    if LT.forever then
        if NameKey(claimed):sub(1, #NameKey(senderName)) ~= NameKey(senderName) then return end
    elseif not LT.SameName(claimed, sender) then
        return
    end

    local action = tonumber(payload.a)
    if not action then return end

    local msg = {
        action = action,
        content = payload.b,
        sender = LT.Fqn(claimed),
        id = payload.d,
        version = type(payload.v) == "string" and payload.v or nil,
        channel = distribution,
        isSelf = LT.SameName(claimed, LT.MyFqn()),
    }
    if msg.version and not msg.isSelf then Note(msg.sender, msg.version) end

    if action == A.response then
        local p = msg.id and pending[msg.id]
        if p and p.onResponse then
            local ok, err = pcall(p.onResponse, msg)
            if not ok then
                local h = geterrorhandler and geterrorhandler()
                if h then h(err) end
            end
        end
        return
    end

    local fn = handlers[action]
    if not fn then return end   -- (not ours: Gargul's other features)

    -- only a newer Gargul can read this one, Gargul says: leave it alone
    if type(payload.m) == "string" and Newer(payload.m, Comm.BUILT_FOR) then
        return Unread(msg, "needs", payload.m)
    end
    -- not the content this part knows
    local shape = SHAPES[action]
    if shape and not shape(msg.content) then return Unread(msg, "shape") end

    local ok, err = pcall(fn, msg)
    if not ok then
        -- our own mistake or a message changed in a way SHAPES does not
        -- catch: the error once per kind of message, and the same line
        local first = not told["e" .. action]
        told["e" .. action] = true
        Unread(msg, "error")
        if first then
            local h = geterrorhandler and geterrorhandler()
            if h then h(err) end
        end
    end
end
Comm._Receive = Receive   -- (tests)

local started = false
function Comm.Start()
    if started then return end
    started = true
    carrier:RegisterComm(Comm.PREFIX, Receive)
end

function Comm.Stop()
    if not started then return end
    started = false
    carrier:UnregisterComm(Comm.PREFIX)
    wipe(pending)
end

-- (tests: a new session)
function Comm._Forget() wipe(told) wipe(Comm.unread) wipe(Comm.peers) end
