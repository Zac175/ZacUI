-- LT_MultiWindow - the multi-auction list: every item up for bids, its
-- top bid and who has it, its time left, and a row of ways to bid on it
-- (the least that counts, an amount typed in, or an auto bid the loot
-- master keeps going for you up to a maximum).
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Multi = LT and LT.Multi
local W = LT and LT.W
if not (Multi and W) then return end

local UI = ns.UI
local M, F = UI.M, UI.F

local Win = {}
LT.MultiWindow = Win

local WIDTH, HEIGHT = 640, 440
local PAD = 12
local ROW_H = 44
local frame
local filter = { hideClosed = false, text = "" }

local function Visible()
    local s = Multi.session
    local out = {}
    if not s then return out end
    local now = GetServerTime()
    local needle = filter.text ~= "" and filter.text:lower() or nil
    for _, a in pairs(s.auctions) do
        local open = a.endsAt > now
        if a.endsAt >= 0 and (open or not filter.hideClosed) then
            local name = a.link and (a.link:match("%[(.-)%]") or a.link) or ""
            if not needle or name:lower():find(needle, 1, true) then out[#out + 1] = a end
        end
    end
    table.sort(out, function(x, y)
        local xo, yo = x.endsAt > now, y.endsAt > now
        if xo ~= yo then return xo end
        if xo and x.endsAt ~= y.endsAt then return x.endsAt < y.endsAt end
        return x.id < y.id
    end)
    return out
end

local function Status(a, now)
    local p = Multi.session and Multi.session.precision or 0
    local top = Multi.TopAmount(a)
    local open = a.endsAt > now
    if top > 0 then
        local who = Multi.IAmTop(a) and (W.Hex("green") .. "you|r") or LT.Colored(a.top.player)
        local lead = (open and "Top " or "Sold ") .. W.Hex("coin") .. LT.Gold(top, p) .. "|r  " .. who
        if a.outbid and open then lead = lead .. "  " .. W.Hex("red") .. "outbid|r" end
        if a.myAuto and open then lead = lead .. W.Hex("gray") .. "  (auto to " .. LT.Gold(a.myAuto, p) .. ")|r" end
        return lead
    end
    if not open then return W.Hex("gray") .. "Closed, no bids|r" end
    return W.Hex("gray") .. "No bids  -  minimum " .. LT.Gold(a.minimum, p) .. ", +" .. LT.Gold(a.increment, p) .. "|r"
end

local function Typed(row)
    local p = Multi.session and Multi.session.precision or 0
    return W.Amount(row.box.editBox:GetText(), p)
end

local function Tell(ok, least)
    if ok == false and least then
        LT.Print("That bid does not count: the least now is " .. LT.Gold(least, Multi.session and Multi.session.precision or 0) .. ".")
    end
end

local function Row(list, i)
    if list.rows[i] then return list.rows[i] end
    local row = CreateFrame("Frame", nil, list.child)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT", list.child, "RIGHT", 0, 0)
    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints()
    stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)

    row.icon = W.ItemIcon(row, 32)
    row.icon:SetPoint("LEFT", 6, 0)

    row.name = UI.Font(row, F.LABEL)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.lead = UI.Font(row, F.DESC)
    row.lead:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)
    row.lead:SetJustifyH("LEFT")
    row.lead:SetWordWrap(false)

    row.auto = UI.Button(row, "Auto", { width = 56, height = 22,
        tooltip = "The loot master's addon bids for you, one increment at a time, up to the amount in the box. "
            .. "Click again to stop.",
        onClick = function()
            local a = row.auction
            if not a then return end
            if a.myAuto then Multi.StopAuto(a.id) return end
            local n = Typed(row)
            if not n then LT.Print("Type your most in the box first, then Auto.") return end
            Tell(Multi.Auto(a.id, n))
        end })
    row.auto:SetPoint("RIGHT", -6, 0)
    row.bid = UI.Button(row, "Bid", { width = 44, height = 22,
        tooltip = "Bids the amount in the box (1500, 1.5k and 2k all work).",
        onClick = function()
            local a = row.auction
            local n = a and Typed(row)
            if n then Tell(Multi.Bid(a.id, n)) row.box.editBox:ClearFocus() end
        end })
    row.bid:SetPoint("RIGHT", row.auto, "LEFT", -4, 0)
    row.box = UI.EditBox(row, { width = 66, height = 22, onEnter = function()
        local a = row.auction
        local n = a and Typed(row)
        if n then Tell(Multi.Bid(a.id, n)) end
    end })
    row.box:SetPoint("RIGHT", row.bid, "LEFT", -4, 0)
    row.min = UI.Button(row, "", { width = 84, height = 22,
        tooltip = "Bids the least that counts right now.",
        onClick = function()
            local a = row.auction
            if a then Tell(Multi.BidMinimum(a.id)) end
        end })
    row.min:SetPoint("RIGHT", row.box, "LEFT", -6, 0)
    row.time = UI.Font(row, F.LABEL, { width = 54 })
    row.time:SetPoint("RIGHT", row.min, "LEFT", -6, 0)
    row.time:SetJustifyH("RIGHT")
    -- (the name and the line under it take what the window's width leaves:
    -- each a second corner at its own height, 15 off the row's middle)
    row.name:SetPoint("TOPRIGHT", row.time, "LEFT", -6, 15)
    row.lead:SetPoint("BOTTOMRIGHT", row.time, "LEFT", -6, -15)

    list.rows[i] = row
    return row
end

local function PaintRow(row, a, now)
    local p = Multi.session and Multi.session.precision or 0
    row.auction = a
    row.icon:SetItem(a.link, a.icon)
    row.name:SetText(a.link)
    row.lead:SetText(Status(a, now))
    local open = a.endsAt > now
    row.time:SetText(open and W.Clock(a.endsAt - now) or (Multi.TopAmount(a) > 0 and "Sold" or "Closed"))
    W.Tint(row.time, open and ((a.endsAt - now) <= 10 and "orange" or "normal") or "gray")
    row.min:SetLabel(LT.Gold(Multi.MinimumBid(a.id), p))
    row.auto:SetLabel(a.myAuto and "Stop" or "Auto")
    for _, b in ipairs({ row.min, row.bid, row.auto }) do UI.SetEnabled(b, open, "Bidding on this item has closed.") end
    row.box:SetShown(open)
    row:Show()
end

local function Paint()
    local f = frame
    if not f then return end
    local now = GetServerTime()
    local list = Visible()
    for i, a in ipairs(list) do PaintRow(Row(f.list, i), a, now) end
    for i = #list + 1, #f.list.rows do f.list.rows[i]:Hide() f.list.rows[i].auction = nil end
    W.FitList(f.list, #list, ROW_H)
    f.empty:SetShown(#list == 0)

    local s = Multi.session
    local t = Multi.Totals()
    local p = s and s.precision or 0
    f.footer:SetText(t.items .. " items  -  sold " .. W.Hex("coin") .. LT.Gold(t.sold, p) .. "|r"
        .. "  -  won by you " .. W.Hex("green") .. LT.Gold(t.mine, p) .. "|r"
        .. "  -  you lead " .. LT.Gold(t.leading, p)
        .. (s and ("  -  run by " .. LT.Colored(s.initiator)) or ""))
end

-- only the clocks and the times change between messages
local function Tick()
    local f = frame
    if not f then return end
    local now = GetServerTime()
    for _, row in ipairs(f.list.rows) do
        local a = row:IsShown() and row.auction
        if a and a.endsAt > now then
            row.time:SetText(W.Clock(a.endsAt - now))
            W.Tint(row.time, (a.endsAt - now) <= 10 and "orange" or "normal")
        elseif a and row.box:IsShown() then
            PaintRow(row, a, now)
        end
    end
end

local function Build()
    local f = UI.Window("ZacUILootMulti", WIDTH, HEIGHT, "Multi-auction")
    local top = f.headerHeight + 10

    local search = UI.EditBox(f, { width = 220, onChange = function(text)
        filter.text = text or ""
        Paint()
    end })
    search:SetPoint("TOPLEFT", PAD, -top)
    UI.Tooltip(search, "Find an item", "Type part of an item's name.")
    f.search = search

    local hide = UI.Checkbox(f, "Hide closed items", filter.hideClosed, function(v)
        filter.hideClosed = v and true or false
        Paint()
    end)
    hide:SetPoint("LEFT", search, "RIGHT", 14, 0)

    local holder = UI.Box(f, "ui", "cardBg")
    holder:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -10)
    holder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 34)
    local scroll, child, bar = UI.ScrollArea(holder)
    scroll:SetPoint("TOPLEFT", 1, -1)
    scroll:SetPoint("BOTTOMRIGHT", -18, 1)
    bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -1, -1)
    bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
    f.list = { scroll = scroll, child = child, rows = {} }

    f.empty = UI.Font(holder, F.LABEL, { text = "Nothing here yet." })
    f.empty:SetPoint("CENTER")
    W.Tint(f.empty, "gray")

    f.footer = UI.Font(f, F.DESC)
    f.footer:SetPoint("BOTTOMLEFT", PAD, 13)
    f.footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(PAD + 12), 13)
    f.footer:SetJustifyH("LEFT")
    f.footer:SetWordWrap(false)
    W.Sizable(f, "multi", 560, 220)

    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 0.25 then return end
        acc = 0
        Tick()
    end)
    return f
end

function Win.Open()
    if not Multi.session then return end
    if not frame then frame = Build() end
    if not frame:IsShown() then W.Place(frame, "multi", "CENTER", 0, 60) end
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

Win._Frame = function() return frame end   -- (tests)
