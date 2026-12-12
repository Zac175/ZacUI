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

-- the actions this part uses (Gargul's numbers)
local A = {
    response = 6,
    requestAppVersion = 7,
    broadcastSoftRes = 3,
    requestSoftResData = 8,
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
}
Comm.A = A

local floor, lower = math.floor, string.lower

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
--         onResponse = fn(reply), onConfirm = fn(ok), prio }
function Comm.Send(msg)
    local channel, target = Route(msg.channel or "GROUP", msg.recipient)
    local payload = { a = msg.action, b = msg.content, c = LT.MyFqn() }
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
function Comm.Respond(received, content)
    if not (received and received.id) then return end
    Comm.Send({ action = A.response, content = content, channel = "WHISPER",
        recipient = received.sender, correspondenceID = received.id, prio = "NORMAL" })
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
        version = payload.v,
        channel = distribution,
        isSelf = LT.SameName(claimed, LT.MyFqn()),
    }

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
    if fn then
        local ok, err = pcall(fn, msg)
        -- (our own mistake, not the sender's: shown like any other error)
        if not ok then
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
