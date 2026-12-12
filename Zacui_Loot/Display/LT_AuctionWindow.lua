-- LT_AuctionWindow - the bid window for a single GDKP auction: the item,
-- the time left, the top bid and who has it, and the ways to bid -
-- the least that counts, an amount typed in, or an auto bid that keeps
-- you on top up to a maximum.
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Auction = LT and LT.Auction
local W = LT and LT.W
if not (Auction and W) then return end

local UI = ns.UI
local M, F = UI.M, UI.F

local Win = {}
LT.AuctionWindow = Win

local WIDTH, HEIGHT = 360, 214
local PAD = 12
local frame

local function Build()
    local f = UI.Window("ZacUILootAuction", WIDTH, HEIGHT, "GDKP auction")
    local top = f.headerHeight + 10

    local icon = W.ItemIcon(f, 38)
    icon:SetPoint("TOPLEFT", PAD, -top)
    f.icon = icon

    local name = UI.Font(f, F.CARD, { width = WIDTH - PAD * 2 - 48 })
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    f.name = name

    local rules = UI.Font(f, F.DESC, { width = WIDTH - PAD * 2 - 48 })
    rules:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -5)
    rules:SetJustifyH("LEFT")
    W.Tint(rules, "gray")
    f.rules = rules

    local clock = W.Countdown(f, 16)
    clock:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -10)
    clock:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    f.clock = clock

    local lead = UI.Font(f, F.LABEL, { width = WIDTH - PAD * 2 })
    lead:SetPoint("TOPLEFT", clock, "BOTTOMLEFT", 0, -9)
    lead:SetJustifyH("LEFT")
    f.lead = lead

    -- the least that counts, an amount of your own, and Bid
    local minBtn = UI.Button(f, "Minimum", { width = 120,
        tooltip = "Bids the least that counts right now: the minimum, or the top bid plus the increment.",
        onClick = function() Auction.BidMinimum() end })
    minBtn:SetPoint("TOPLEFT", lead, "BOTTOMLEFT", 0, -10)
    f.minBtn = minBtn

    local box = UI.EditBox(f, { width = 104, onEnter = function(text)
        local a = Auction.cur
        local n = a and W.Amount(text, a.precision)
        if n then Auction.Bid(n) end
    end })
    box:SetPoint("LEFT", minBtn, "RIGHT", 6, 0)
    f.box = box

    local bid = UI.Button(f, "Bid", { width = 98,
        tooltip = "Bids the amount in the box (1500, 1.5k and 2k all work). Enter in the box does the same.",
        onClick = function()
            local a = Auction.cur
            local n = a and W.Amount(box.editBox:GetText(), a.precision)
            if n then Auction.Bid(n) box.editBox:ClearFocus() end
        end })
    bid:SetPoint("LEFT", box, "RIGHT", 6, 0)
    bid:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)

    -- auto bid up to the amount in the box, and pass
    local autoBtn = UI.Button(f, "Auto bid", { width = 160,
        tooltip = "Keeps you the top bidder, one increment at a time, up to the amount in the box. "
            .. "Click again to stop.",
        onClick = function()
            if Auction.AutoMax() then Auction.StopAuto() return end
            local a = Auction.cur
            local n = a and W.Amount(box.editBox:GetText(), a.precision)
            if not n then
                LT.Print("Type your most in the box first, then Auto bid.")
                return
            end
            if not Auction.SetAuto(n) then
                LT.Print("That is under the next bid that counts (" .. LT.Gold(Auction.LowestValid(), a.precision) .. ").")
            end
        end })
    autoBtn:SetPoint("TOPLEFT", minBtn, "BOTTOMLEFT", 0, -6)
    f.autoBtn = autoBtn

    local pass = UI.Button(f, "Pass", { width = 98,
        tooltip = "Closes this window. The auction carries on; /zui loot opens it again.",
        onClick = function() UI.CloseWindow(f) end })
    pass:SetPoint("TOPRIGHT", bid, "BOTTOMRIGHT", 0, -6)
    f.pass = pass

    -- the time left, ten times a second while it runs
    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 0.1 then return end
        acc = 0
        local a = Auction.cur
        if a and a.running then
            f.clock:Set(Auction.TimeLeft(), math.max(a.duration, 1))
        elseif a and a.closedAt and GetTime() - a.closedAt > 8 and not f:IsMouseOver() then
            UI.CloseWindow(f)
        end
    end)
    return f
end

local function Paint()
    local f, a = frame, Auction.cur
    if not (f and a) then return end
    f.icon:SetItem(a.item, a.icon)
    f.name:SetText(a.item)
    f.rules:SetText("Minimum " .. LT.Gold(a.minimumBid, a.precision) .. "  -  increment "
        .. LT.Gold(a.increment, a.precision) .. "  -  run by " .. LT.Colored(a.initiator))
    local p = a.precision
    if a.top then
        local who = LT.IsMe(a.top.bidder) and (W.Hex("green") .. "you|r") or LT.Colored(a.top.bidder)
        f.lead:SetText((a.running and "Top bid " or "Sold for ") .. W.Hex("coin") .. LT.Gold(a.top.bid, p) .. "|r  by " .. who)
    else
        f.lead:SetText(a.running and "No bids yet" or "Closed with no bids")
    end
    if a.running and a.iBid and a.top and not LT.IsMe(a.top.bidder) then
        W.Tint(f.lead, "red")
    else
        W.Tint(f.lead, "normal")
    end
    f.minBtn:SetLabel("Bid " .. LT.Gold(Auction.LowestValid(), p))
    local most = Auction.AutoMax()
    f.autoBtn:SetLabel(most and ("Stop auto (" .. LT.Gold(most, p) .. ")") or "Auto bid")
    for _, b in ipairs({ f.minBtn, f.autoBtn }) do
        UI.SetEnabled(b, a.running, "The auction is closed.")
    end
    if a.running then
        f.clock:Show()
        f.clock:Set(Auction.TimeLeft(), math.max(a.duration, 1))
    else
        f.clock:Set(0, 1)
        f.clock.text:SetText("Closed")
    end
end

function Win.Open()
    if not Auction.cur then return end
    if not frame then frame = Build() end
    if not frame:IsShown() then W.Place(frame, "auction", "CENTER", 0, 180) end
    Paint()
    UI.OpenWindow(frame)
end

function Win.Close()
    if frame and frame:IsShown() then UI.CloseWindow(frame) end
end

function Win.Refresh()
    if frame and frame:IsShown() then Paint() end
end

-- outbid: the window comes back if it was passed on
function Win.Outbid()
    if frame and not frame:IsShown() and Auction.Running() then Win.Open() end
end

Win._Frame = function() return frame end   -- (tests)
