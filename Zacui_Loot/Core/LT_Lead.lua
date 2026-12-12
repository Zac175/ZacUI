-- LT_Lead - running the loot: a GDKP auction, a roll-off, handing an
-- item to its winner (and the pot), and sharing the soft reserves. What
-- goes out is what Gargul's raiders expect, so a raid with some on Gargul
-- and some on ZacUI works the same for both.
-- Part of ZacUI; load order is set by the TOC.
--
-- AN AUCTION, run from here:
--   start  (17) to the group; everyone - us included - starts it on hearing it
--   bids   in raid chat, read by everyone; we answer a bid that does not
--          count (a whisper with the least that would), and a bid in the
--          last seconds moves the end (anti-snipe: 19 with the time left)
--   end    when the time runs out (2 seconds' grace for lag): stop (18)
--   award  the top bidder, by hand: an award (35) for everyone's list
--          and the pot, a raid warning, and the item itself when it is
--          in the loot window and we are the master looter
-- A ROLL-OFF: start (10) with the rolls it takes, stop (11) when the time
-- runs out; the winner is the best first roll in the highest bracket.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
if not (Comm and LT.Auction and LT.Rolls) then return end
local A = Comm.A
local Auction, Rolls = LT.Auction, LT.Rolls

local Lead = {}
LT.Lead = Lead

local floor, max, format = math.floor, math.max, string.format
local LEEWAY = 2            -- seconds past the end before it stops
local COUNTDOWN = { [10] = true, [5] = true, [4] = true, [3] = true, [2] = true, [1] = true }

-- ============================================================
-- SETTINGS - ZacUIDB.loot.lead
-- ============================================================
local DEFAULTS = {
    minimum = 500,
    increment = 100,
    duration = 30,
    antiSnipe = 10,
    precision = 0,
    acceptLower = false,
    announce = true,        -- raid warnings for starts, ends and winners
    countdown = true,       -- "5 seconds left" and so on in raid chat
    tellLow = true,         -- whisper a bid that does not count
    rollTime = 20,
    rolls = { { "MS", 1, 100 }, { "OS", 1, 99 } },
    multiDuration = 300,
    shareSoftRes = true,    -- answer a raider's request for the reserves
}
Lead.DEFAULTS = DEFAULTS

function Lead.Cfg()
    local c = LT.Cfg()
    if not c then return nil end
    if type(c.lead) ~= "table" then c.lead = {} end
    for k, v in pairs(DEFAULTS) do
        if c.lead[k] == nil then
            if type(v) == "table" then
                local copy = {}
                for i, r in ipairs(v) do copy[i] = { r[1], r[2], r[3] } end
                c.lead[k] = copy
            else
                c.lead[k] = v
            end
        end
    end
    return c.lead
end

function Lead.Allowed() return LT.MayRun(LT.MyFqn()) end

-- raid warning when we may, raid or party chat when not
function Lead.Say(text, warn)
    if IsInRaid() then
        local canWarn = warn and (UnitIsGroupLeader("player") or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")))
        SendChatMessage(text, canWarn and "RAID_WARNING" or "RAID")
    elseif IsInGroup() then
        SendChatMessage(text, "PARTY")
    else
        LT.Print(text)
    end
end

local function Refresh()
    if LT.LeadWindow and LT.LeadWindow.Refresh then LT.LeadWindow.Refresh() end
end
Lead.Refresh = Refresh

-- ============================================================
-- A GDKP AUCTION
-- ============================================================
local ticker
local said = {}

-- -> true, or false and why
function Lead.StartAuction(link, o)
    o = o or {}
    local c = Lead.Cfg()
    if not Lead.Allowed() then return false, "Only the master looter, the leader or an assistant can run an auction." end
    if Auction.Running() then return false, "An auction is running already." end
    if type(link) ~= "string" or not LT.ItemID(link) then return false, "Put an item in first (shift-click it)." end
    local min = tonumber(o.minimum or c.minimum) or 0
    local inc = tonumber(o.increment or c.increment) or 0
    local dur = floor(tonumber(o.duration or c.duration) or 0)
    local snipe = floor(tonumber(o.antiSnipe or c.antiSnipe) or 0)
    if min < 0 or inc <= 0 then return false, "The minimum cannot be below 0 and the increment must be above 0." end
    if dur < 5 then return false, "Give it at least 5 seconds." end
    if snipe < 0 then snipe = 0 end
    Comm.Send({ action = A.startGDKPAuction, channel = "GROUP", prio = "ALERT", content = {
        item = link, minimumBid = min, minimumIncrement = inc, duration = dur, antiSnipe = snipe,
        bth = "", precision = tonumber(c.precision) or 0, Bids = {}, TopBid = {},
        Settings = { acceptBidsLowerThanMinimum = c.acceptLower and true or false },
    } })
    return true
end

local function Tick()
    local a = Auction.cur
    if not (a and a.running and LT.IsMe(a.initiator)) then
        if ticker then ticker:Cancel() ticker = nil end
        return
    end
    local left = a.endsAt - GetTime()
    local whole = math.ceil(left)
    local c = Lead.Cfg()
    if c.countdown and COUNTDOWN[whole] and not said[whole] and left > 0 then
        said[whole] = true
        Lead.Say(whole .. (whole == 1 and " second" or " seconds") .. " left to bid on " .. a.item)
    end
    if left <= -LEEWAY then Lead.StopAuction() end
end

-- (LT_Auction: our own start came back to us)
function Lead.AuctionStarted()
    local a = Auction.cur
    said = {}
    if Lead.Cfg().announce then
        Lead.Say("Bidding on " .. a.item .. ": minimum " .. LT.Gold(a.minimumBid, a.precision) .. ", raise by at least "
            .. LT.Gold(a.increment, a.precision) .. ". Bid a number in raid chat.", true)
    end
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(0.2, Tick)
    if ns.Profiler and ns.Profiler.TrackTicker then ns.Profiler.TrackTicker(ticker, "Loot.lead") end
    Refresh()
end

-- a bid that counts: a late one moves the end back to the anti-snipe time
function Lead.HeardBid(sender, bid)
    local a = Auction.cur
    if not a or a.antiSnipe <= 0 then return end
    if a.endsAt - GetTime() < a.antiSnipe then
        Comm.Send({ action = A.rescheduleGDKPAuction, channel = "GROUP", prio = "ALERT", content = a.antiSnipe })
        said = {}
    end
end

function Lead.LowBid(sender, least)
    if not Lead.Cfg().tellLow or LT.IsMe(sender) then return end
    local a = Auction.cur
    SendChatMessage("That bid does not count: the least now is " .. LT.Gold(least, a and a.precision) .. ".",
        "WHISPER", nil, Comm.WhisperTarget(LT.Fqn(sender)))
end

function Lead.StopAuction()
    local a = Auction.cur
    if not (a and a.running and LT.IsMe(a.initiator)) then return false end
    Comm.Send({ action = A.stopGDKPAuction, channel = "GROUP", prio = "ALERT" })
    -- (our own stop comes back too; ending here keeps a lost echo harmless)
    Auction.End()
    return true
end

function Lead.AuctionEnded()
    if ticker then ticker:Cancel() ticker = nil end
    local a = Auction.cur
    if a and Lead.Cfg().announce then
        if a.top then
            Lead.Say("Bidding closed on " .. a.item .. ": " .. LT.Show(a.top.bidder) .. " has it for "
                .. LT.Gold(a.top.bid, a.precision) .. ".", true)
        else
            Lead.Say("Bidding closed on " .. a.item .. " with no bids.", true)
        end
    end
    Refresh()
end

-- ============================================================
-- HANDING IT OUT
-- ============================================================
local seq = 0
local function Checksum(link, who)
    seq = seq + 1
    return format("z%x%x%04x", GetServerTime(), (LT.ItemID(link) or 0) % 65536, seq)
end

-- the item from the open loot window to `who`, when we are master looter
function Lead.GiveLoot(link, who)
    if not (GetNumLootItems and GiveMasterLoot and GetMasterLootCandidate) then return false end
    local ml = LT.MasterLooterName()
    if not (ml and LT.IsMe(ml)) then return false end
    local id = LT.ItemID(link)
    for slot = 1, GetNumLootItems() do
        local l = GetLootSlotLink(slot)
        if l and LT.ItemID(l) == id then
            for i = 1, 40 do
                local cand = GetMasterLootCandidate(slot, i)
                if cand and LT.SameName(cand, who) then
                    GiveMasterLoot(slot, i)
                    return true
                end
            end
        end
    end
    return false
end

-- o = { cost, os, sr, quiet (no raid warning) }
function Lead.Award(link, who, o)
    o = o or {}
    if not Lead.Allowed() then return false, "Only the master looter, the leader or an assistant can hand out loot." end
    if type(link) ~= "string" or not LT.ItemID(link) then return false, "No item." end
    if type(who) ~= "string" or not (LT.InGroup(who) or LT.IsMe(who)) then return false, "They are not in the group." end
    local cost = tonumber(o.cost)
    Comm.Send({ action = A.broadcastAwardMutations, channel = "GROUP", content = { {
        op = 1,
        Award = {
            checksum = Checksum(link, who),
            itemLink = LT.Dehydrate(link),
            awardedTo = LT.Fqn(who),
            timestamp = GetServerTime(),
            GDKPCost = cost and cost > 0 and cost or nil,
            OS = o.os and true or nil,
            SR = o.sr and true or nil,
            Rolls = {},
        },
    } } })
    if Lead.Cfg().announce and not o.quiet then
        Lead.Say(LT.Show(who) .. " gets " .. link .. (cost and cost > 0 and (" for " .. LT.Gold(cost)) or "") .. ".", true)
    end
    local given = Lead.GiveLoot(link, who)
    return true, given
end

-- take an award back (a mistake): it leaves everyone's list and the pot
function Lead.Unaward(checksum)
    if type(checksum) ~= "string" then return false end
    Comm.Send({ action = A.broadcastAwardMutations, channel = "GROUP", content = { { op = 3, checksum = checksum } } })
    return true
end

function Lead.AwardAuction()
    local a = Auction.cur
    if not (a and not a.running and a.top) then return false, "No finished auction with a bid." end
    if a.awarded then return false, "Already handed out." end
    local ok, err = Lead.Award(a.item, a.top.bidder, { cost = a.top.bid })
    if ok then a.awarded = true Refresh() end
    return ok, err
end

-- ============================================================
-- A ROLL-OFF
-- ============================================================
local rollTimer
function Lead.StartRolls(link, o)
    o = o or {}
    local c = Lead.Cfg()
    if not Lead.Allowed() then return false, "Only the master looter, the leader or an assistant can start a roll-off." end
    if type(link) ~= "string" or not LT.ItemID(link) then return false, "Put an item in first (shift-click it)." end
    local t = floor(tonumber(o.time or c.rollTime) or 0)
    if t < 5 then return false, "Give it at least 5 seconds." end
    local brackets = {}
    for i, b in ipairs(o.rolls or c.rolls) do
        if type(b) == "table" and b[1] and tonumber(b[3]) then
            brackets[#brackets + 1] = { tostring(b[1]), floor(tonumber(b[2]) or 1), floor(tonumber(b[3])), i }
        end
    end
    if #brackets == 0 then return false, "No rolls set up." end
    local note = type(o.note) == "string" and o.note ~= "" and o.note or nil
    Comm.Send({ action = A.startRollOff, channel = "GROUP", prio = "NORMAL", content = {
        item = LT.Dehydrate(link), time = t, note = note, bth = "", SupportedRolls = brackets,
    } })
    if c.announce then
        local parts = {}
        for _, b in ipairs(brackets) do parts[#parts + 1] = b[1] .. " /roll " .. (b[2] == 1 and b[3] or (b[2] .. "-" .. b[3])) end
        Lead.Say("Roll for " .. link .. ": " .. table.concat(parts, ", ") .. (note and (" - " .. note) or "")
            .. " (" .. t .. " seconds)", true)
    end
    if rollTimer then rollTimer:Cancel() end
    rollTimer = C_Timer.NewTimer(t, function()
        rollTimer = nil
        Lead.StopRolls(true)
    end)
    return true
end

function Lead.StopRolls(timeUp)
    local r = Rolls.cur
    if not (r and LT.IsMe(r.initiator)) then return false end
    if rollTimer then rollTimer:Cancel() rollTimer = nil end
    if r.running or timeUp then
        Comm.Send({ action = A.stopRollOff, channel = "GROUP", prio = "NORMAL" })
        Rolls.End()
        local w = Lead.RollWinner()
        if Lead.Cfg().announce then
            Lead.Say(w and ("Rolls closed on " .. r.item .. ": " .. LT.Show(w.player) .. " rolled " .. w.roll
                .. " (" .. w.bracket .. ").") or ("Rolls closed on " .. r.item .. ": nobody rolled."), true)
        end
    end
    Refresh()
    return true
end

-- the best first roll in the best bracket (a second roll does not count)
function Lead.RollWinner()
    local r = Rolls.cur
    if not r then return nil end
    for _, x in ipairs(Rolls.Sorted()) do
        if not x.again and (x.bracket ~= (x.low .. "-" .. x.high)) then return x end
    end
    return nil
end

function Lead.AwardRolls()
    local r = Rolls.cur
    local w = Lead.RollWinner()
    if not (r and not r.running and w) then return false, "No finished roll-off with a roll." end
    if r.awarded then return false, "Already handed out." end
    local sr = false
    if LT.SoftRes then
        local list = LT.SoftRes.ForItem(r.itemID)
        for _, e in ipairs(list or {}) do if LT.SameName(e.name, w.player) then sr = true end end
    end
    local ok, err = Lead.Award(r.item, w.player, { os = w.bracket == "OS", sr = sr })
    if ok then r.awarded = true Refresh() end
    return ok, err
end

-- ============================================================
-- SOFT RESERVES: import, share, answer requests
-- ============================================================
function Lead.ImportSoftRes(text)
    local SR = LT.SoftRes
    if not SR then return false, "Soft reserves are not loaded." end
    text = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
    local d = SR.Parse(text)
    if not d then return false, "That is not a softres.it export (use its Gargul export button)." end
    d.importString, d.from, d.at = text, LT.MyFqn(), time()
    LT.Char().softres = d
    return true
end

function Lead.ShareSoftRes()
    local d = LT.SoftRes and LT.SoftRes.Data()
    if not (d and d.importString) then return false, "Import the soft reserves first." end
    if not Lead.Allowed() then return false, "Only the master looter, the leader or an assistant can share them." end
    Comm.Send({ action = A.broadcastSoftRes, channel = "GROUP", content = d.importString })
    return true
end

-- a raider asks: send ours, unless theirs is the same and as new, or ours
-- are marked hidden on softres.it
Comm.On(A.requestSoftResData, function(msg)
    if msg.isSelf or not Lead.Cfg().shareSoftRes then return end
    local d = LT.SoftRes and LT.SoftRes.Data()
    if not (d and d.importString) or d.hidden then return end
    if not IsInGroup() or not LT.InGroup(msg.sender) then return end
    local theirs = type(msg.content) == "table" and msg.content or {}
    if theirs.currentSoftResID == d.id and (tonumber(theirs.softResDataUpdatedAt) or 0) >= (d.updatedAt or 0)
        and (d.updatedAt or 0) > 0 then
        return
    end
    Comm.Send({ action = A.broadcastSoftRes, channel = "WHISPER", recipient = msg.sender, content = d.importString })
end)
