-- LT_LeadMulti - running a multi-auction: many items up at once. Raiders
-- whisper their bids (and auto bids) to us; we keep the top bids, answer
-- each bid with a receipt, send everyone the changes once a second, move
-- an item's end when a bid comes in late, and sell each item to its top
-- bidder when its time is up.
-- Part of ZacUI; load order is set by the TOC.
--
-- AUTO BIDS are kept here, never sent to anyone: a raider's most. When
-- someone else leads an item, the auto bid with the highest most takes it
-- back, at one increment over the next best (never over its most). Two
-- equal mosts: the one set first wins. A bid by hand equal to someone's
-- most loses to that most.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
local Lead = LT and LT.Lead
if not (Comm and Lead and LT.Multi) then return end
local A = Comm.A

local LM = {}
LT.LeadMulti = LM

local floor, lower, abs = math.floor, string.lower, math.abs
local EPS = 0.0001
local LEEWAY = 2
local ENDS_AT_OFFSET = 1697932800

LM.state = nil   -- { auctions = { [id] = a }, antiSnipe, precision, dirty = {} }
local ticker

local function Key(name) return lower(LT.Fqn(name) or "") end

function LM.Running()
    local s = LM.state
    if not s then return false end
    local now = GetServerTime()
    for _, a in pairs(s.auctions) do if not a.closed and a.endsAt > 0 then return true end end
    return false
end

-- ============================================================
-- THE NUMBERS
-- ============================================================
local function Round(a, bid)
    if bid < a.minimum - EPS or a.increment <= 0 or abs(bid - a.minimum) < EPS then return bid end
    return a.minimum + LT.Floor((bid - a.minimum) / a.increment, LM.state.precision) * a.increment
end

local function Valid(a, bid)
    if bid < EPS then return false end
    if a.top then return bid >= a.top.amount + a.increment - EPS end
    return bid >= a.minimum - EPS
end

local function Set(a, player, amount)
    a.top = { player = player, amount = amount }
    if not a.bids[player] or a.bids[player] < amount then a.bids[player] = amount end
    LM.state.dirty[a.id] = true
end

-- the auto bids answer whoever leads now (see the top of the file)
local function Resolve(a)
    for _ = 1, 500 do
        local top = a.top
        local need = top and (top.amount + a.increment) or a.minimum
        -- the strongest challenger: highest most, set first on a tie
        local cp, c
        for p, au in pairs(a.autos) do
            if (not top or p ~= top.player) and au.max >= need - EPS then
                if not c or au.max > c.max + EPS or (abs(au.max - c.max) < EPS and au.at < c.at) then cp, c = p, au end
            end
        end
        if not c then return end
        local hold = top and a.autos[top.player]
        if not hold or hold.max < need - EPS then
            -- nobody defends: the challenger takes it at the least that counts
            Set(a, cp, need)
        elseif c.max > hold.max + EPS then
            -- the challenger's most is higher: one increment over the holder's
            Set(a, cp, math.min(c.max, hold.max + a.increment))
        elseif abs(c.max - hold.max) < EPS then
            -- equal mosts: the one set first has it, at that most
            if c.at < hold.at then Set(a, cp, c.max) else Set(a, top.player, hold.max) end
            return
        else
            -- the holder's most is higher: they keep it, one over the challenger
            Set(a, top.player, math.min(hold.max, c.max + a.increment))
            return
        end
    end
end
LM._Resolve = Resolve   -- (tests)

-- ============================================================
-- STARTING, SENDING, SELLING
-- ============================================================
local function Rows()
    local rows = {}
    for _, a in pairs(LM.state.auctions) do
        local bids = next(a.bids) and a.bids or nil
        rows[#rows + 1] = { a.id, LT.Dehydrate(a.link), a.minimum, a.increment, a.endsAt,
            a.top and { a.top.player, a.top.amount } or nil, bids }
    end
    table.sort(rows, function(x, y) return x[1] < y[1] end)
    return rows
end

local function Broadcast()
    local s = LM.state
    if not s or not next(s.dirty) then return end
    local out = {}
    for id in pairs(s.dirty) do
        local a = s.auctions[id]
        if a then
            out[id] = { a.top and a.top.amount or 0, a.endsAt > 0 and (a.endsAt - ENDS_AT_OFFSET) or a.endsAt,
                a.top and a.top.player or nil, a.bids }
        end
    end
    s.dirty = {}
    Comm.Send({ action = A.announceChangesForGDKPMultiAuction, channel = "GROUP", content = out })
end
LM._Broadcast = Broadcast   -- (tests)

local function Sell(a)
    a.closed = true
    a.endsAt = 0
    LM.state.dirty[a.id] = true
    if a.top then
        local winner = a.top.player
        local unit = LT.UnitOf(winner)
        local n, r
        if unit then n, r = UnitName(unit) end
        Lead.Award(a.link, n and ((r and r ~= "") and (n .. "-" .. r) or n) or winner, { cost = a.top.amount, quiet = true })
    end
end

local function Tick()
    local s = LM.state
    if not s then return end
    local now = GetServerTime()
    for _, a in pairs(s.auctions) do
        if not a.closed and a.endsAt > 0 and now >= a.endsAt + LEEWAY then Sell(a) end
    end
    Broadcast()
    if LT.LeadWindow and LT.LeadWindow.Refresh then LT.LeadWindow.Refresh() end
end

-- items = { { link, minimum, increment } ... }
function LM.Start(items, duration, antiSnipe)
    if not Lead.Allowed() then return false, "Only the master looter, the leader or an assistant can run a multi-auction." end
    if LM.Running() then return false, "A multi-auction of yours is running. Finish it first." end
    if type(items) ~= "table" or #items == 0 then return false, "Add some items first." end
    local c = Lead.Cfg()
    duration = floor(tonumber(duration or c.multiDuration) or 0)
    antiSnipe = floor(tonumber(antiSnipe or c.antiSnipe) or 0)
    if duration < 10 then return false, "Give it at least 10 seconds." end
    local ends = GetServerTime() + duration
    LM.state = { auctions = {}, antiSnipe = antiSnipe, precision = tonumber(c.precision) or 0, dirty = {} }
    -- (a step of 0 would let a bid take the top spot at the same price)
    local step = (tonumber(c.increment) or 0) >= EPS and tonumber(c.increment) or 1
    for i, it in ipairs(items) do
        local increment = tonumber(it.increment or it[3]) or step
        LM.state.auctions[i] = { id = i, link = it.link or it[1], minimum = tonumber(it.minimum or it[2]) or c.minimum,
            increment = increment >= EPS and increment or step, endsAt = ends, bids = {}, autos = {} }
    end
    Comm.Send({ action = A.startGDKPMultiAuction, channel = "GROUP", prio = "ALERT", content = {
        ItemDetails = Rows(), antiSnipe = antiSnipe, bth = "", precision = LM.state.precision } })
    if c.announce then
        Lead.Say("Multi-auction open: " .. #items .. " items for " .. floor(duration / 60) .. " min "
            .. (duration % 60) .. " s. Bid in the ZacUI or Gargul bid window (/zui bid or /gl bid).", true)
    end
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(1, Tick)
    if ns.Profiler and ns.Profiler.TrackTicker then ns.Profiler.TrackTicker(ticker, "Loot.multi") end
    return true
end

-- a shorter time on one item ("final call")
function LM.FinalCall(id, seconds)
    local a = LM.state and LM.state.auctions[id]
    if not (a and not a.closed) then return false end
    a.endsAt = GetServerTime() + math.max(1, floor(tonumber(seconds) or 10))
    LM.state.dirty[id] = true
    if Lead.Cfg().announce then Lead.Say("Final call on " .. a.link .. ": " .. (a.endsAt - GetServerTime()) .. " seconds.", true) end
    Broadcast()
    return true
end

-- sell it now
function LM.Close(id)
    local a = LM.state and LM.state.auctions[id]
    if not (a and not a.closed) then return false end
    Sell(a)
    Broadcast()
    return true
end

-- take it out: its bids are dropped
function LM.Remove(id)
    local a = LM.state and LM.state.auctions[id]
    if not (a and not a.closed) then return false end
    a.closed, a.endsAt, a.top, a.bids, a.autos = true, -1, nil, {}, {}
    LM.state.dirty[id] = true
    Broadcast()
    return true
end

-- close everything that is open and say the pot
function LM.Finish()
    local s = LM.state
    if not s then return false end
    local sold, n = 0, 0
    for _, a in pairs(s.auctions) do
        if not a.closed and a.endsAt > 0 then Sell(a) end
        if a.top and a.endsAt == 0 then sold, n = sold + a.top.amount, n + 1 end
    end
    Broadcast()
    if Lead.Cfg().announce then
        Lead.Say("Multi-auction finished: " .. n .. " items sold for " .. LT.Gold(sold, s.precision) .. ".", true)
    end
    if ticker then ticker:Cancel() ticker = nil end
    return true
end

-- ============================================================
-- THE RAIDERS' MESSAGES
-- ============================================================
Comm.On(A.bidOnGDKPMultiAuction, function(msg)
    local s = LM.state
    if not s then return end
    Comm.Confirm(msg)
    if type(msg.content) ~= "string" then return end
    local id, amount, auto = strsplit("|", msg.content)
    id, amount = tonumber(id), tonumber(amount) or 0
    local a = id and s.auctions[id]
    if not a or a.closed or a.endsAt <= 0 then return end
    local now = GetServerTime()
    if now > a.endsAt + LEEWAY then return end
    if not (LT.InGroup(msg.sender) or (not IsInGroup() and msg.isSelf)) then return end
    local who = Key(msg.sender)
    if amount == -1 then
        a.autos[who] = nil
        return
    end
    if a.endsAt - now <= s.antiSnipe then
        a.endsAt = now + s.antiSnipe
        s.dirty[id] = true
    end
    amount = Round(a, amount)
    if not Valid(a, amount) then return end
    if auto == "1" then
        a.autos[who] = { max = amount, at = GetTime() }
    else
        -- a bid by hand that equals someone's most loses to it
        local holder
        for p, au in pairs(a.autos) do
            if p ~= who and abs(au.max - amount) < EPS then holder = p end
        end
        if not a.bids[who] or a.bids[who] < amount then a.bids[who] = amount end
        if holder then Set(a, holder, amount) else Set(a, who, amount) end
    end
    Resolve(a)
end)

-- a raider back from a /reload asks what is running: the details, and
-- their auto bids are forgotten (they cannot see them any more)
Comm.On(A.requestRunningGDKPMultiAuctionDetails, function(msg)
    local s = LM.state
    if not s or msg.isSelf then return end
    local who = Key(msg.sender)
    for _, a in pairs(s.auctions) do a.autos[who] = nil end
    Comm.Respond(msg, { Auctions = Rows(), antiSnipe = s.antiSnipe, bth = "", initiator = LT.MyFqn(),
        precision = s.precision })
end)

-- which session runs: its hash names us as the one running it
Comm.On(A.requestRunningGDKPMultiAuctionHash, function(msg)
    if msg.isSelf or not LM.Running() then return end
    local sum = 0
    for id, a in pairs(LM.state.auctions) do sum = (sum * 31 + id * 7 + floor(a.top and a.top.amount or 0)) % 2147483647 end
    Comm.Respond(msg, (LM.state.antiSnipe or 0) .. "." .. Key(LT.MyFqn()) .. "." .. sum)
end)
