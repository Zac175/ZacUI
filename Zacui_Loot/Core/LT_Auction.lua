-- LT_Auction - one GDKP auction at a time: an item, a minimum bid, an
-- increment and a timer, with the bids made in raid (or party) chat.
-- Every raider's client reads the same chat, so everyone agrees on the
-- top bid without the loot master having to send it.
-- Part of ZacUI; load order is set by the TOC.
--
-- THE RULES (as Gargul keeps them, so both sides agree on every bid):
--   * a bid is a number in raid, raid leader, party or party leader
--     chat (a whisper when the loot master is alone, trying it out).
--     "1,5" is 1.5. A "k" straight after the digits is a thousand.
--     A bare "5" while the minimum is 5000 means 5k (the number alone,
--     a minimum of 500 or more, at most 100, and the thousands under
--     2.5 x the minimum). A message with more than 7 other characters
--     round the number is talk, not a bid. Lines that start
--     "{rt3} gargul :" are the loot master's own announcements.
--   * a bid counts when the bidder is in the group and it is at least
--     the minimum and at least the top bid plus the increment. The loot
--     master may allow bids under the minimum: then one under it still
--     counts while there is no bid at the minimum, as long as it beats
--     the top bid.
--   * only the master looter, the leader or a raid assistant starts an
--     auction, and only whoever started it may stop it or move its end.
--     Its end moves when a late bid comes in (anti-snipe): the loot
--     master sends the new time left.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
if not Comm then return end
local A = Comm.A

local Auction = {}
LT.Auction = Auction

local floor, max, lower = math.floor, math.max, string.lower
local EPS = 0.0001
local AUTO_BID_GAP = 0.6   -- seconds between two of our own auto bids

Auction.cur = nil          -- the auction on screen (running or just closed)
local auto = nil           -- { max = n } while auto-bidding
local lastBidAt = 0
local listening = false
local events = CreateFrame("Frame")

local function Changed()
    if LT.AuctionWindow and LT.AuctionWindow.Refresh then LT.AuctionWindow.Refresh() end
end
Auction.Changed = Changed

-- ============================================================
-- READING A BID FROM CHAT
-- ============================================================
local function Distance(a, b)
    local la, lb = #a, #b
    if la == 0 then return lb end
    if lb == 0 then return la end
    local prev, cur = {}, {}
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        cur[0] = i
        local ca = a:byte(i)
        for j = 1, lb do
            local cost = (ca == b:byte(j)) and 0 or 1
            local v = prev[j] + 1
            if cur[j - 1] + 1 < v then v = cur[j - 1] + 1 end
            if prev[j - 1] + cost < v then v = prev[j - 1] + cost end
            cur[j] = v
        end
        prev, cur = cur, prev
    end
    return prev[lb]
end
Auction._Distance = Distance

-- the game's "drunk" text (SLURRED_SPEECH, "%s...hic!") as a pattern
local slurred
do
    local s = _G.SLURRED_SPEECH
    if type(s) == "string" and s:find("%%s") then
        local p = s:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)")
        slurred = "^" .. p .. "$"
    end
end

-- the bid a chat line makes against `minBid`, or 0
function Auction.ParseBid(message, minBid, precision)
    if type(message) ~= "string" then return 0 end
    message = lower(message):gsub(",", ".")
    if slurred then message = message:match(slurred) or message end
    local match = message:match("(%d*%.?%d+)")
    if not match or match == "" then return 0 end
    local bid = tonumber(match)
    if not bid then return 0 end
    local k = message:find("%d+k") and true or false
    local distance = Distance(match, message)
    minBid = tonumber(minBid) or 0
    if distance == 0 and minBid >= 500 and bid < minBid - EPS and bid <= 100 + EPS
        and (bid * 1000) / minBid < 2.5 then
        k = true
    elseif distance > 7 then
        return 0
    end
    if k then bid = bid * 1000 end
    return LT.Floor(bid, precision)
end

-- ============================================================
-- THE NUMBERS
-- ============================================================
local function TopBid() return Auction.cur and Auction.cur.top and Auction.cur.top.bid or 0 end

-- the least a new bid may be
function Auction.LowestValid()
    local a = Auction.cur
    if not a then return 0 end
    local top = TopBid()
    if top < a.minimumBid - EPS then return a.minimumBid end
    return max(top + (a.increment or 0), a.minimumBid)
end

function Auction.Running() return Auction.cur and Auction.cur.running or false end

function Auction.IAmTop()
    local a = Auction.cur
    return a and a.top and LT.IsMe(a.top.bidder) or false
end

function Auction.TimeLeft()
    local a = Auction.cur
    if not (a and a.running) then return 0 end
    return max(0, a.endsAt - GetTime())
end

function Auction.AutoMax() return auto and auto.max or nil end

-- ============================================================
-- BIDDING
-- ============================================================
local function Number(n)
    if n == floor(n) then return tostring(floor(n)) end
    return (string.format("%.4f", n):gsub("0+$", ""):gsub("%.$", ""))
end

-- say a bid in the group (or whisper it to a loot master who is alone)
function Auction.Bid(amount)
    local a = Auction.cur
    if not (a and a.running) then return false end
    amount = LT.Floor(tonumber(amount) or 0, a.precision)
    if amount <= 0 then return false end
    local text = Number(amount)
    if IsInRaid() then
        SendChatMessage(text, "RAID")
    elseif IsInGroup() then
        SendChatMessage(text, "PARTY")
    else
        SendChatMessage(text, "WHISPER", nil, Comm.WhisperTarget(a.initiator))
    end
    lastBidAt = GetTime()
    return true
end

function Auction.BidMinimum() return Auction.Bid(Auction.LowestValid()) end

local autoTimer
local function StopAuto(why)
    if not auto then return end
    auto = nil
    if autoTimer then autoTimer:Cancel() autoTimer = nil end
    if why then LT.Print(why) end
    Changed()
end
Auction.StopAuto = function() StopAuto() end

local function AutoBid()
    if not (auto and Auction.Running()) then return end
    if Auction.IAmTop() then return end
    local need = Auction.LowestValid()
    if need > auto.max + EPS then
        StopAuto("Auto bid stopped: the next bid (" .. LT.Gold(need, Auction.cur.precision)
            .. ") is over your maximum of " .. LT.Gold(auto.max, Auction.cur.precision) .. ".")
        return
    end
    local wait = AUTO_BID_GAP - (GetTime() - lastBidAt)
    if wait > 0 then
        -- too soon after our last bid: look again in a second
        if autoTimer then autoTimer:Cancel() end
        autoTimer = C_Timer.NewTimer(1, function()
            autoTimer = nil
            AutoBid()
        end)
        return
    end
    Auction.Bid(need)
end

-- bid for me up to `most`; false when `most` is already too low
function Auction.SetAuto(most)
    most = tonumber(most)
    if not (most and Auction.Running()) then return false end
    if most < Auction.LowestValid() - EPS then return false end
    auto = { max = most }
    if not Auction.IAmTop() then Auction.BidMinimum() end
    Changed()
    return true
end

-- ============================================================
-- READING THE GROUP'S BIDS
-- ============================================================
local function Accept(message, sender)
    local a = Auction.cur
    if not (a and a.running) then return end
    if type(message) ~= "string" or type(sender) ~= "string" then return end
    if lower(message):find("^{rt3} gargul :") then return end

    local bid = Auction.ParseBid(message, Auction.LowestValid(), a.precision)
    if bid <= 0 then return end
    if not LT.InGroup(sender) and not (not IsInGroup() and LT.IsMe(sender)) then return end

    local top = TopBid()
    local least = max(a.minimumBid, top > 0 and (top + a.increment) or 0)
    local tooLow = bid < least - EPS
    -- (running it ourselves: LT_Lead answers a low bid and moves the end)
    local mine = LT.Lead and LT.IsMe(a.initiator)
    if tooLow and (top >= a.minimumBid - EPS or bid <= top + EPS or not a.acceptLower) then
        if mine then LT.Lead.LowBid(sender, least) end
        return
    end
    if mine then LT.Lead.HeardBid(sender, bid) end

    local wasTop = Auction.IAmTop()
    local entry = { bidder = LT.Fqn(sender), bid = bid, at = time() }
    a.bids[#a.bids + 1] = entry
    a.top = entry
    if LT.IsMe(sender) then a.iBid = true end
    if wasTop and not Auction.IAmTop() then
        local c = LT.Cfg()
        if c and c.auction.outbidSound and not auto then LT.OutbidSound() end
        if LT.AuctionWindow and LT.AuctionWindow.Outbid then LT.AuctionWindow.Outbid() end
    end
    Changed()
    AutoBid()
end
Auction._Accept = Accept   -- (tests)

local CHAT = { "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }
events:SetScript("OnEvent", function(_, event, message, sender)
    Accept(message, sender)
end)

local function Listen(on)
    if on == listening then return end
    listening = on
    if on then
        for _, e in ipairs(CHAT) do events:RegisterEvent(e) end
        if not IsInGroup() then events:RegisterEvent("CHAT_MSG_WHISPER") end
    else
        events:UnregisterAllEvents()
    end
end

-- ============================================================
-- THE LOOT MASTER'S MESSAGES
-- ============================================================
-- a bid entry as it travels (Gargul's shape) -> ours
local function EntryFrom(e)
    if type(e) ~= "table" then return nil end
    local bid = tonumber(e.bid)
    if not bid then return nil end
    local who = e.bidder
    if type(who) ~= "string" or who == "" then
        local B = type(e.Bidder) == "table" and e.Bidder or nil
        who = B and B.name and (B.realm and B.realm ~= "" and (B.name .. "-" .. B.realm) or B.name) or nil
    end
    if type(who) ~= "string" then return nil end
    return { bidder = LT.Fqn(who), bid = bid, at = tonumber(e.createdAt) or time() }
end

local function Started(msg, link)
    local c = msg.content
    local a = Auction.cur
    local bids = {}
    if type(c.Bids) == "table" then
        for _, e in ipairs(c.Bids) do
            local b = EntryFrom(e)
            if b then bids[#bids + 1] = b end
        end
    end
    local top = EntryFrom(c.TopBid)
    local settings = type(c.Settings) == "table" and c.Settings or {}
    local same = a and a.item == link and LT.SameName(a.initiator, msg.sender)
    if not same then auto = nil end
    Auction.cur = {
        item = link,
        itemID = LT.ItemID(link),
        icon = LT.Icon(link),
        initiator = msg.sender,
        minimumBid = tonumber(c.minimumBid) or 0,
        increment = tonumber(c.minimumIncrement) or 1,
        duration = floor(tonumber(c.duration) or 0),
        antiSnipe = floor(tonumber(c.antiSnipe) or 0),
        precision = tonumber(c.precision) or 0,
        acceptLower = settings.acceptBidsLowerThanMinimum and true or false,
        bids = bids,
        top = top,
        iBid = same and a.iBid or false,
        running = true,
        endsAt = GetTime() + floor(tonumber(c.duration) or 0),
        startedAt = GetTime(),
    }
    lastBidAt = 0
    Listen(true)
    local cfg = LT.Cfg()
    LT.Alert(cfg and cfg.auction.sound)
    if cfg and cfg.auction.window and LT.AuctionWindow then LT.AuctionWindow.Open() end
    if LT.Lead and LT.IsMe(msg.sender) then LT.Lead.AuctionStarted() end
    Changed()
end

Comm.On(A.startGDKPAuction, function(msg)
    local c = msg.content
    if type(c) ~= "table" or type(c.duration) ~= "number" or not c.item then return end
    -- one auction at a time: a start while one runs is ignored (Gargul's rule)
    if Auction.Running() then return end
    if not LT.MayRun(msg.sender) then
        LT.Print(LT.Show(msg.sender) .. " tried to start an auction but is not the loot master or an assistant.")
        return
    end
    LT.Hydrate(c.item, function(link)
        if link and not Auction.Running() then Started(msg, link) end
    end)
end)

-- closed: no more bids; the window shows who has it for a moment
function Auction.End(silent)
    local a = Auction.cur
    if not a then return end
    a.running = false
    a.closedAt = GetTime()
    StopAuto()
    Listen(false)
    if silent then
        Auction.cur = nil
        if LT.AuctionWindow then LT.AuctionWindow.Close() end
        return
    end
    local c = LT.Cfg()
    LT.Alert(c and c.auction.sound)
    if LT.Lead and LT.IsMe(a.initiator) then LT.Lead.AuctionEnded() end
    Changed()
end

Comm.On(A.stopGDKPAuction, function(msg)
    local a = Auction.cur
    if not (a and a.running) then return end
    if not LT.SameName(msg.sender, a.initiator) then return end
    Auction.End()
end)

Comm.On(A.rescheduleGDKPAuction, function(msg)
    local a = Auction.cur
    if not (a and a.running) then return end
    if not LT.SameName(msg.sender, a.initiator) then return end
    local t = tonumber(msg.content) or 0
    -- (a real length of time: under a second, or longer than a day, is not one)
    if t < 1 or t >= 86400 then return end
    a.endsAt = GetTime() + t
    a.duration = max(a.duration, t)
    Changed()
end)
