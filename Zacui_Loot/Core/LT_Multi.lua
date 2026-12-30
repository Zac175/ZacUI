-- LT_Multi - a multi-auction: many items up at once, each with its own
-- minimum, increment and end time. Bids go to the loot master by addon
-- whisper (not chat); the loot master sends everyone the top bids.
-- Part of ZacUI; load order is set by the TOC.
--
-- ON THE WIRE (facts, not Gargul's code):
--   start (20)   content.ItemDetails = a list of positional rows
--                  { auctionID, "item:..." link, minimum, increment,
--                    endsAt (server time), { player, amount } or nil,
--                    { [player] = their best bid } or nil }
--                plus antiSnipe, bth and precision
--   bid (29)     whispered to the loot master: "auctionID|amount", with
--                "|1" on the end for an auto bid up to that amount;
--                amount -1 stops an auto bid. The loot master sends a
--                receipt.
--   changes (30) content[auctionID] = { amount, endsAt - 1697932800 (when
--                above 0), top bidder, bids per player, new item }; an
--                endsAt of 0 is closed (sold when it has a bid), below 0
--                taken out. Players are "name-realm" in lower case.
--   catching up after a /reload: ask the group for the session's hash
--   (31; it carries who runs it) and that player for the details (32).

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
if not Comm then return end
local A = Comm.A

local Multi = {}
LT.Multi = Multi

local floor, max = math.floor, math.max
local EPS = 0.0001
local ENDS_AT_OFFSET = 1697932800

Multi.session = nil   -- { initiator, antiSnipe, precision, auctions = { [id] = auction } }

local function Changed(full)
    if LT.MultiWindow and LT.MultiWindow.Refresh then LT.MultiWindow.Refresh(full) end
end
Multi.Changed = Changed

-- ============================================================
-- THE NUMBERS (the client's own rules, so a bid sent is a bid taken)
-- ============================================================
function Multi.Get(id) return Multi.session and Multi.session.auctions[id] or nil end

function Multi.Open(id)
    local a = Multi.Get(id)
    return a and a.endsAt > GetServerTime() or false
end

function Multi.TopAmount(a) return a and a.top and tonumber(a.top.amount) or 0 end

-- the least the next bid may be
function Multi.MinimumBid(id)
    local a = Multi.Get(id)
    if not a then return 0 end
    local top = Multi.TopAmount(a)
    if top > 0 then return top + a.increment end
    return a.minimum
end

-- a bid snapped down onto the minimum + n x increment steps
function Multi.Round(id, bid)
    bid = tonumber(bid) or 0
    local a = Multi.Get(id)
    if not a or bid < a.minimum - EPS or a.increment <= 0 then return bid end
    if math.abs(bid - a.minimum) < EPS then return bid end
    local steps = LT.Floor((bid - a.minimum) / a.increment, Multi.session.precision)
    return a.minimum + steps * a.increment
end

function Multi.Valid(id, bid)
    bid = tonumber(bid) or 0
    if bid < EPS then return false end
    local a = Multi.Get(id)
    if not a then return false end
    local top = Multi.TopAmount(a)
    if top > EPS then return bid >= top + a.increment - EPS end
    return bid >= a.minimum - EPS
end

function Multi.IAmTop(a) return a and a.top and LT.IsMe(a.top.player) or false end

-- ============================================================
-- BIDDING
-- ============================================================
local function Send(id, text, onDone)
    local s = Multi.session
    if not s then return false end
    Comm.Send({ action = A.bidOnGDKPMultiAuction, content = text, channel = "WHISPER",
        recipient = s.initiator, prio = "ALERT",
        onConfirm = function(ok)
            if not ok then
                local a = Multi.Get(id)
                LT.Print("The loot master did not confirm your bid on " .. (a and a.link or "an item")
                    .. ". Try again; if it keeps failing, /reload.")
            end
            if onDone then onDone(ok) end
        end })
    return true
end

function Multi.Bid(id, amount)
    if not Multi.Open(id) then return false end
    amount = Multi.Round(id, amount)
    if not Multi.Valid(id, amount) then return false, Multi.MinimumBid(id) end
    return Send(id, id .. "|" .. amount)
end

function Multi.BidMinimum(id) return Multi.Bid(id, Multi.MinimumBid(id)) end

-- let the loot master bid for me up to `most`
function Multi.Auto(id, most)
    if not Multi.Open(id) then return false end
    most = Multi.Round(id, most)
    if not Multi.Valid(id, most) then return false, Multi.MinimumBid(id) end
    local a = Multi.Get(id)
    return Send(id, id .. "|" .. most .. "|1", function(ok)
        if ok and a then a.myAuto = most Changed() end
    end)
end

function Multi.StopAuto(id)
    local a = Multi.Get(id)
    if not a then return false end
    return Send(id, id .. "|-1", function(ok)
        if ok then a.myAuto = nil Changed() end
    end)
end

-- totals for the footer: items, sold, what I have won and what I lead
function Multi.Totals()
    local s = Multi.session
    local t = { items = 0, withBids = 0, sold = 0, mine = 0, leading = 0 }
    if not s then return t end
    local now = GetServerTime()
    for _, a in pairs(s.auctions) do
        if a.endsAt >= 0 then
            t.items = t.items + 1
            local top = Multi.TopAmount(a)
            if top > 0 then
                t.withBids = t.withBids + 1
                if a.endsAt <= now then
                    t.sold = t.sold + top
                    if Multi.IAmTop(a) then t.mine = t.mine + top end
                elseif Multi.IAmTop(a) then
                    t.leading = t.leading + top
                end
            end
        end
    end
    return t
end

-- ============================================================
-- THE SESSION
-- ============================================================
local function CleanBids(t)
    local out = {}
    if type(t) ~= "table" then return out end
    for player, bid in pairs(t) do
        bid = tonumber(bid)
        if type(player) == "string" and bid then out[player] = bid end
    end
    return out
end

local function Auction(id, link, minimum, increment, endsAt, top, bids)
    -- a step of 0 (a loot master on Gargul before 9.0.0 can send one)
    -- would let a bid take the top spot at the same price: 1, as on 9.0.0
    increment = tonumber(increment) or 1
    if increment < EPS then increment = 1 end
    return {
        id = id,
        link = link,
        itemID = LT.ItemID(link),
        icon = LT.Icon(link),
        minimum = tonumber(minimum) or 0,
        increment = increment,
        endsAt = tonumber(endsAt) or 0,
        top = top,
        bids = CleanBids(bids),
    }
end

-- the positional rows -> { [id] = auction }, once every link is loaded
local function Decode(rows, done)
    local out, left = {}, 0
    if type(rows) ~= "table" then return done(out) end
    for _ in pairs(rows) do left = left + 1 end
    if left == 0 then return done(out) end
    for _, row in pairs(rows) do
        if type(row) == "table" then
            local id, short = tonumber(row[1]), row[2]
            local cur = type(row[6]) == "table" and row[6] or nil
            LT.Hydrate(short, function(link)
                if id and link then
                    local top = cur and tonumber(cur[2]) and cur[1] and { player = cur[1], amount = tonumber(cur[2]) } or nil
                    out[id] = Auction(id, link, row[3], row[4], row[5], top, row[7])
                end
                left = left - 1
                if left == 0 then done(out) end
            end)
        else
            left = left - 1
            if left == 0 then return done(out) end
        end
    end
end
Multi._Decode = Decode   -- (tests)

local function Begin(initiator, content, auctions, quiet)
    Multi.session = {
        initiator = initiator,
        antiSnipe = tonumber(content.antiSnipe) or 0,
        precision = tonumber(content.precision) or 0,
        auctions = auctions,
    }
    LT.Char().multi = { initiator = initiator, at = time() }
    local now, any = GetServerTime(), false
    for _, a in pairs(auctions) do if a.endsAt > now then any = true end end
    local c = LT.Cfg()
    if any then
        if not quiet then LT.Alert(c and c.auction.sound) end
        if c and c.multi.window and LT.MultiWindow then LT.MultiWindow.Open() end
    end
    Changed(true)
end

Comm.On(A.startGDKPMultiAuction, function(msg)
    local c = msg.content
    if type(c) ~= "table" then return end
    if not LT.MayRun(msg.sender) then
        LT.Print(LT.Show(msg.sender) .. " tried to start a multi-auction but is not the loot master or an assistant.")
        return
    end
    Decode(c.ItemDetails, function(auctions)
        -- (a session with no item this part could read is not a session:
        -- Gargul's rows are not the ones known here. LT_Comm says so.)
        if next(auctions) == nil then return Comm.Unreadable(msg) end
        Begin(msg.sender, c, auctions)
    end)
end)

Comm.On(A.announceChangesForGDKPMultiAuction, function(msg)
    local s = Multi.session
    if not (s and LT.SameName(s.initiator, msg.sender)) then return end
    if type(msg.content) ~= "table" then return end
    local c = LT.Cfg()
    local outbid, added = false, false
    for id, ch in pairs(msg.content) do
        id = tonumber(id)
        if id and type(ch) == "table" then
            local amount, endsAt, bidder, bids, new = tonumber(ch[1]) or 0, tonumber(ch[2]), ch[3], ch[4], ch[5]
            -- a new item, with all its details in the last slot
            if type(new) == "table" and not msg.isSelf and type(new.link) == "string" then
                local top = type(new.CurrentBid) == "table" and new.CurrentBid.player and {
                    player = new.CurrentBid.player, amount = tonumber(new.CurrentBid.amount) or 0 } or nil
                s.auctions[id] = Auction(id, new.link, new.minimum, new.increment, new.endsAt, top, new.BidsPerPlayer)
                added = true
            end
            local a = s.auctions[id]
            if a then
                if type(bids) == "table" then a.bids = CleanBids(bids) end
                local wasMine = Multi.IAmTop(a)
                if amount > 0 and type(bidder) == "string" then
                    a.top = { player = bidder, amount = amount }
                else
                    a.top = nil
                end
                if wasMine and not Multi.IAmTop(a) and amount > 0 then
                    a.outbid = true
                    outbid = true
                elseif Multi.IAmTop(a) then
                    a.outbid = false
                end
                if endsAt then
                    a.endsAt = endsAt > 0 and (endsAt + ENDS_AT_OFFSET) or endsAt
                    if a.endsAt <= 0 then a.myAuto = nil end
                end
            end
        end
    end
    if outbid and c and c.multi.outbidSound then LT.OutbidSound() end
    if outbid and c and c.flash and FlashClientIcon then FlashClientIcon() end
    if added and c and c.multi.window and LT.MultiWindow then LT.MultiWindow.Open() end
    Changed(added)
end)

function Multi.Clear()
    Multi.session = nil
    LT.Char().multi = nil
    if LT.MultiWindow then LT.MultiWindow.Close() end
end

-- ============================================================
-- CATCHING UP (a /reload or a login in the middle of a session)
-- ============================================================
local function AskDetails(from)
    Comm.Send({ action = A.requestRunningGDKPMultiAuctionDetails, channel = "WHISPER", recipient = from,
        onResponse = function(reply)
            local r = reply.content
            if type(r) ~= "table" or type(r.initiator) ~= "string" or type(r.Auctions) ~= "table" then return end
            if Multi.session then return end
            if not LT.InGroup(r.initiator) then return end
            Decode(r.Auctions, function(auctions)
                -- (no row this part could read: no session, as on a start)
                if next(auctions) == nil then return Comm.Unreadable(reply) end
                if not Multi.session then Begin(LT.Fqn(r.initiator), r, auctions, true) end
            end)
        end })
end

local function Online(name)
    local unit = LT.UnitOf(name)
    return unit and UnitIsConnected(unit) and not UnitIsUnit(unit, "player")
end

-- ask the group which session is running (its hash carries who runs it);
-- trust a hash two players agree on, or the only other player's
local function AskGroup()
    local others = 0
    for _, unit in ipairs(ns.Roster.Units()) do
        if not UnitIsUnit(unit, "player") and UnitIsConnected(unit) then others = others + 1 end
    end
    if others < 1 then return end
    local count, from = {}, {}
    Comm.Send({ action = A.requestRunningGDKPMultiAuctionHash, channel = "GROUP",
        onResponse = function(reply)
            local h = reply.content
            if type(h) ~= "string" or h == "" or reply.isSelf then return end
            count[h] = (count[h] or 0) + 1
            from[h] = from[h] or reply.sender
        end })
    C_Timer.After(3, function()
        if Multi.session then return end
        local best, n = nil, 0
        for h, k in pairs(count) do if k > n then best, n = h, k end end
        if not best then return end
        if others > 1 and n < 2 then return end
        local initiator = best:match("^[^%.]*%.([^%.]+)%.")
        if not initiator then return end
        if Online(initiator) then AskDetails(initiator) end
    end)
end

function Multi.Rejoin()
    if not IsInGroup() then
        LT.Char().multi = nil
        return
    end
    C_Timer.After(3, function()
        if Multi.session or not LT.Running() then return end
        local last = LT.Char().multi
        if type(last) == "table" and type(last.initiator) == "string" and Online(last.initiator) then
            AskDetails(last.initiator)
        else
            AskGroup()
        end
    end)
end

-- leaving the group ends it (as Gargul does)
local roster = CreateFrame("Frame")
roster:RegisterEvent("GROUP_ROSTER_UPDATE")
roster:SetScript("OnEvent", function()
    if Multi.session and not IsInGroup() then Multi.Clear() end
end)
