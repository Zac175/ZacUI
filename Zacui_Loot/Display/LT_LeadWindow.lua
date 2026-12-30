-- LT_LeadWindow - running the loot from one window: the item (shift-click
-- it in), the auction's numbers, then Start / Stop / Award for an auction
-- or a roll-off; a list of items for a multi-auction; the soft reserves to
-- import and share; and the pot so far.
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Lead, LM, W = LT and LT.Lead, LT and LT.LeadMulti, LT and LT.W
if not (Lead and LM and W) then return end
local Auction, Rolls = LT.Auction, LT.Rolls

local UI = ns.UI
local M, F = UI.M, UI.F

local Win = {}
LT.LeadWindow = Win

local WIDTH, HEIGHT = 470, 520
local PAD = 14
local frame
local queue = {}   -- the multi-auction's items, before it starts

local function Tell(ok, err) if not ok and err then LT.Print(err) end end

local function Section(f, text, y)
    local fs = UI.Font(f, F.CARD, { text = text })
    fs:SetPoint("TOPLEFT", PAD, y)
    W.Tint(fs, "gold")
    return fs
end

local function Number(f, label, key, x, y, width)
    local l = UI.Font(f, F.DESC, { text = label })
    l:SetPoint("TOPLEFT", x, y)
    W.Tint(l, "gray")
    local c = Lead.Cfg()
    local box = UI.EditBox(f, { width = width or 70, text = tostring(c[key]), onChange = function(text)
        local n = tonumber(text)
        if n and n >= 0 then Lead.Cfg()[key] = n end
    end })
    box:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
    return box
end

local function Link()
    local t = frame and frame.item.editBox:GetText() or ""
    return t:match("|Hitem:.-|h.-|h") and t or nil
end

local function Build()
    local f = UI.Window("ZacUILootLead", WIDTH, HEIGHT, "Run the loot")
    local y = -(f.headerHeight + 10)

    -- the item
    f.icon = W.ItemIcon(f, 30)
    f.icon:SetPoint("TOPLEFT", PAD, y)
    f.item = UI.EditBox(f, { width = WIDTH - PAD * 2 - 40, onChange = function() Win.Refresh() end })
    f.item:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
    UI.Tooltip(f.item, "The item", "Click in the box, then shift-click the item in the loot window or your bags.")
    y = y - 40

    -- the numbers (every auction from here uses them; they are kept)
    f.min = Number(f, "Minimum", "minimum", PAD, y)
    f.inc = Number(f, "Increment", "increment", PAD + 84, y)
    f.dur = Number(f, "Seconds", "duration", PAD + 168, y, 60)
    f.snipe = Number(f, "Anti-snipe", "antiSnipe", PAD + 242, y, 60)
    f.rolltime = Number(f, "Roll seconds", "rollTime", PAD + 316, y, 60)
    y = y - 52

    -- a single auction
    Section(f, "Auction", y)
    y = y - 20
    f.aStart = UI.Button(f, "Start auction", { width = 130, onClick = function()
        Tell(Lead.StartAuction(Link())) Win.Refresh()
    end })
    f.aStart:SetPoint("TOPLEFT", PAD, y)
    f.aStop = UI.Button(f, "Stop", { width = 80, onClick = function() Lead.StopAuction() end })
    f.aStop:SetPoint("LEFT", f.aStart, "RIGHT", 6, 0)
    f.aAward = UI.Button(f, "Award to top bidder", { width = 170, onClick = function()
        Tell(Lead.AwardAuction()) Win.Refresh()
    end })
    f.aAward:SetPoint("LEFT", f.aStop, "RIGHT", 6, 0)
    y = y - 28
    f.aState = UI.Font(f, F.DESC, { width = WIDTH - PAD * 2 })
    f.aState:SetPoint("TOPLEFT", PAD, y)
    f.aState:SetJustifyH("LEFT")
    y = y - 22

    -- a roll-off
    Section(f, "Roll-off", y)
    y = y - 20
    f.rStart = UI.Button(f, "Start roll-off", { width = 130, onClick = function()
        Tell(Lead.StartRolls(Link())) Win.Refresh()
    end })
    f.rStart:SetPoint("TOPLEFT", PAD, y)
    UI.Tooltip(f.rStart, "Start roll-off", "MS rolls 1-100 and OS 1-99, the higher bracket first.")
    f.rStop = UI.Button(f, "Stop", { width = 80, onClick = function() Lead.StopRolls() end })
    f.rStop:SetPoint("LEFT", f.rStart, "RIGHT", 6, 0)
    f.rAward = UI.Button(f, "Award to the winner", { width = 170, onClick = function()
        Tell(Lead.AwardRolls()) Win.Refresh()
    end })
    f.rAward:SetPoint("LEFT", f.rStop, "RIGHT", 6, 0)
    y = y - 28
    f.rState = UI.Font(f, F.DESC, { width = WIDTH - PAD * 2 })
    f.rState:SetPoint("TOPLEFT", PAD, y)
    f.rState:SetJustifyH("LEFT")
    y = y - 22

    -- a multi-auction
    Section(f, "Multi-auction", y)
    y = y - 20
    f.mAdd = UI.Button(f, "Add the item", { width = 130, onClick = function()
        local link = Link()
        if not link then LT.Print("Put an item in first (shift-click it).") return end
        local c = Lead.Cfg()
        queue[#queue + 1] = { link = link, minimum = c.minimum, increment = c.increment }
        f.item.editBox:SetText("")
        Win.Refresh()
    end })
    f.mAdd:SetPoint("TOPLEFT", PAD, y)
    UI.Tooltip(f.mAdd, "Add the item", "Adds it to the list with the minimum and increment above.")
    f.mStart = UI.Button(f, "Start", { width = 80, onClick = function()
        local ok, err = LM.Start(queue)
        Tell(ok, err)
        if ok then queue = {} end
        Win.Refresh()
    end })
    f.mStart:SetPoint("LEFT", f.mAdd, "RIGHT", 6, 0)
    UI.Tooltip(f.mStart, "Start", "Every item on the list goes up at once, for the multi-auction time on the Loot page.")
    f.mFinish = UI.Button(f, "Finish", { width = 80, onClick = function() LM.Finish() Win.Refresh() end })
    f.mFinish:SetPoint("LEFT", f.mStart, "RIGHT", 6, 0)
    UI.Tooltip(f.mFinish, "Finish", "Sells every open item to its top bidder now and says the total.")
    f.mClear = UI.Button(f, "Clear list", { width = 84, onClick = function() queue = {} Win.Refresh() end })
    f.mClear:SetPoint("LEFT", f.mFinish, "RIGHT", 6, 0)
    y = y - 28
    f.mState = UI.Font(f, F.DESC, { width = WIDTH - PAD * 2 })
    f.mState:SetPoint("TOPLEFT", PAD, y)
    f.mState:SetJustifyH("LEFT")
    y = y - 34

    -- soft reserves
    Section(f, "Soft reserves", y)
    y = y - 20
    f.sr = UI.EditBox(f, { width = WIDTH - PAD * 2 - 196 })
    f.sr:SetPoint("TOPLEFT", PAD, y)
    UI.Tooltip(f.sr, "softres.it", "Paste the Gargul export from softres.it here.")
    f.srImport = UI.Button(f, "Import", { width = 90, onClick = function()
        local ok, err = Lead.ImportSoftRes(f.sr.editBox:GetText())
        Tell(ok, err)
        if ok then f.sr.editBox:SetText("") end
        Win.Refresh()
    end })
    f.srImport:SetPoint("LEFT", f.sr, "RIGHT", 6, 0)
    f.srShare = UI.Button(f, "Share", { width = 90, onClick = function()
        local ok, err = Lead.ShareSoftRes()
        Tell(ok, err)
        if ok then LT.Print("Soft reserves shared with the group.") end
    end })
    f.srShare:SetPoint("LEFT", f.srImport, "RIGHT", 6, 0)
    y = y - 28
    f.srState = UI.Font(f, F.DESC, { width = WIDTH - PAD * 2 })
    f.srState:SetPoint("TOPLEFT", PAD, y)
    f.srState:SetJustifyH("LEFT")

    -- the pot
    f.pot = UI.Font(f, F.LABEL, { width = WIDTH - PAD * 2 - 130 })
    f.pot:SetPoint("BOTTOMLEFT", PAD, 16)
    f.pot:SetJustifyH("LEFT")
    local list = UI.Button(f, "Loot list", { width = 110, onClick = function()
        if LT.AwardsWindow then LT.AwardsWindow.Open() end
    end })
    list:SetPoint("BOTTOMRIGHT", -PAD, 12)

    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 0.5 then return end
        acc = 0
        Win.Refresh()
    end)
    return f
end

local function Paint()
    local f = frame
    local link = Link()
    f.icon:SetItem(link, link and LT.Icon(link) or 134400)

    local allowed = Lead.Allowed()
    local a = Auction.cur
    local mineA = a and LT.IsMe(a.initiator)
    UI.SetEnabled(f.aStart, allowed and not Auction.Running() and link ~= nil,
        allowed and "Put an item in first, and wait for the running auction to end." or "Only the master looter, the leader or an assistant.")
    UI.SetEnabled(f.aStop, mineA and a.running, "No auction of yours is running.")
    UI.SetEnabled(f.aAward, mineA and not a.running and a.top ~= nil and not a.awarded, "No finished auction of yours with a bid.")
    if a then
        local p = a.precision
        f.aState:SetText(a.item .. "  -  " .. (a.running and (W.Clock(Auction.TimeLeft()) .. " left") or "closed")
            .. "  -  " .. (a.top and (LT.Gold(a.top.bid, p) .. " by " .. LT.Colored(a.top.bidder)) or "no bids")
            .. (a.awarded and ("  -  " .. W.Hex("green") .. "awarded|r") or ""))
    else
        f.aState:SetText(W.Hex("gray") .. "No auction yet.|r")
    end

    local r = Rolls.cur
    local mineR = r and LT.IsMe(r.initiator)
    UI.SetEnabled(f.rStart, allowed and link ~= nil and not (mineR and r.running),
        "Put an item in first (as the master looter, the leader or an assistant).")
    UI.SetEnabled(f.rStop, mineR and r.running, "No roll-off of yours is running.")
    local w = Lead.RollWinner()
    UI.SetEnabled(f.rAward, mineR and not r.running and w ~= nil and not r.awarded, "No finished roll-off of yours with a roll.")
    if r then
        f.rState:SetText(r.item .. "  -  " .. (r.running and (W.Clock(Rolls.TimeLeft()) .. " left") or "closed")
            .. "  -  " .. (w and (LT.Colored(w.player) .. " " .. w.roll .. " (" .. w.bracket .. ")") or "no rolls")
            .. (r.awarded and ("  -  " .. W.Hex("green") .. "awarded|r") or ""))
    else
        f.rState:SetText(W.Hex("gray") .. "No roll-off yet.|r")
    end

    local running = LM.Running()
    UI.SetEnabled(f.mAdd, link ~= nil, "Put an item in first (shift-click it).")
    UI.SetEnabled(f.mStart, allowed and #queue > 0 and not running, "Add items first (and finish the running one).")
    UI.SetEnabled(f.mFinish, running, "No multi-auction of yours is running.")
    UI.SetEnabled(f.mClear, #queue > 0, "The list is empty.")
    if running then
        local open, sold = 0, 0
        for _, x in pairs(LM.state.auctions) do
            if not x.closed and x.endsAt > 0 then open = open + 1 elseif x.top and x.endsAt == 0 then sold = sold + x.top.amount end
        end
        f.mState:SetText(open .. " items open  -  sold so far " .. LT.Gold(sold) .. "  -  /zui bid shows the list")
    elseif #queue > 0 then
        local names = {}
        for i, q in ipairs(queue) do if i <= 6 then names[#names + 1] = q.link end end
        f.mState:SetText(#queue .. " on the list: " .. table.concat(names, " ") .. (#queue > 6 and " ..." or ""))
    else
        f.mState:SetText(W.Hex("gray") .. "Add items one by one, then Start: they all go up at once.|r")
    end

    local d = LT.SoftRes and LT.SoftRes.Data()
    UI.SetEnabled(f.srShare, allowed and d ~= nil and d.importString ~= nil, "Import the soft reserves first.")
    if d then
        local n = 0
        for _ in pairs(d.byItem) do n = n + 1 end
        if d.partial then
            -- a session on Gargul 9.0.0 that hides the reserves until it is locked
            f.srState:SetText("A hidden session run by " .. LT.Colored(d.host or d.from or "?")
                .. ": only your own reserves and the hard reserves are known until it is locked.")
        else
            f.srState:SetText(n .. " items reserved"
                .. (d.id and d.id ~= "" and not d.inGame and ("  -  softres.it/raid/" .. d.id) or "")
                .. (d.hidden and d.importString and "  -  hidden: shared only when you click Share" or ""))
        end
    else
        f.srState:SetText(W.Hex("gray") .. "None yet.|r")
    end

    local t = LT.Awards and LT.Awards.Totals()
    f.pot:SetText(t and (t.items .. " items given out  -  pot " .. W.Hex("coin") .. LT.Gold(t.pot) .. "|r") or "")
end

-- a shift-clicked item goes into the item box while it is being typed in
if hooksecurefunc and ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(text)
        if frame and frame:IsShown() and frame.item.editBox:HasFocus() and type(text) == "string"
            and text:find("|Hitem:", 1, true) then
            frame.item.editBox:SetText(text)
            frame.item.editBox:ClearFocus()
            Win.Refresh()
        end
    end)
end

function Win.Open()
    if not frame then frame = Build() end
    if not frame:IsShown() then W.Place(frame, "lead", "CENTER", 0, 0) end
    Paint()
    UI.OpenWindow(frame)
end

function Win.Close()
    if frame and frame:IsShown() then UI.CloseWindow(frame) end
end

function Win.Toggle()
    if frame and frame:IsShown() then Win.Close() else Win.Open() end
end

function Win.Refresh()
    if frame and frame:IsShown() then Paint() end
end

-- (tests)
Win._Frame = function() return frame end
Win._Queue = function() return queue end
