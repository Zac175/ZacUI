-- LT_AwardsWindow - the raid's loot: what the loot master gave to whom
-- and for how much, newest first; the pot so far, the even share, what
-- you spent; and the items you soft-reserved.
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Awards = LT and LT.Awards
local W = LT and LT.W
if not (Awards and W) then return end

local UI = ns.UI
local M, F = UI.M, UI.F

local Win = {}
LT.AwardsWindow = Win

local WIDTH, HEIGHT = 480, 420
local PAD = 12
local ROW_H = 30
local MAX_MINE = 10
local frame

local function Row(list, i)
    if list.rows[i] then return list.rows[i] end
    local row = CreateFrame("Frame", nil, list.child)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT", list.child, "RIGHT", 0, 0)
    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints()
    stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
    row.icon = W.ItemIcon(row, 24)
    row.icon:SetPoint("LEFT", 6, 0)
    row.price = UI.Font(row, F.LABEL, { width = 80 })
    row.price:SetPoint("RIGHT", -8, 0)
    row.price:SetJustifyH("RIGHT")
    row.who = UI.Font(row, F.LABEL, { width = 120 })
    row.who:SetPoint("RIGHT", row.price, "LEFT", -8, 0)
    row.who:SetJustifyH("LEFT")
    row.name = UI.Font(row, F.LABEL)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.who, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    list.rows[i] = row
    return row
end

local function Paint()
    local f = frame
    if not f then return end
    local list = Awards.List()
    for i, a in ipairs(list) do
        local row = Row(f.list, i)
        row.icon:SetItem(a.link, LT.Icon(a.link or ("item:" .. a.itemID)))
        local tags = (a.sr and (W.Hex("gold") .. " SR|r") or "") .. (a.os and (W.Hex("gray") .. " OS|r") or "")
        row.name:SetText((a.link or ("item " .. a.itemID)) .. tags)
        row.who:SetText(LT.IsMe(a.to) and (W.Hex("green") .. "you|r") or LT.Colored(a.to))
        row.price:SetText(a.cost and a.cost > 0 and (W.Hex("coin") .. LT.Gold(a.cost) .. "|r") or "")
        row:Show()
    end
    for i = #list + 1, #f.list.rows do f.list.rows[i]:Hide() end
    W.FitList(f.list, #list, ROW_H)
    f.empty:SetShown(#list == 0)

    -- your soft reserves
    local mine = LT.SoftRes and LT.SoftRes.Mine() or {}
    for i = 1, MAX_MINE do
        local b = f.mine[i]
        local m = mine[i]
        if m then
            local link = select(2, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)("item:" .. m.id))
            b:SetItem(link or ("item:" .. m.id), LT.Icon("item:" .. m.id))
            b:Show()
        else
            b:Hide()
        end
    end
    f.mineLabel:SetText(#mine > 0 and "Your soft reserves" or "No soft reserves of yours shared yet")

    local t = Awards.Totals()
    local line = t.items .. " items  -  pot " .. W.Hex("coin") .. LT.Gold(t.pot) .. "|r"
    if t.size > 0 and t.pot > 0 then
        line = line .. "  -  even share " .. LT.Gold(math.floor(t.share)) .. " (" .. t.size .. " in the raid)"
    end
    line = line .. "  -  you spent " .. LT.Gold(t.spent)
    f.footer:SetText(line)
end

local function Build()
    local f = UI.Window("ZacUILootAwards", WIDTH, HEIGHT, "Loot this raid")
    local top = f.headerHeight + 10

    f.mineLabel = UI.Font(f, F.DESC, { text = "" })
    f.mineLabel:SetPoint("TOPLEFT", PAD, -top)
    W.Tint(f.mineLabel, "gray")
    f.mine = {}
    for i = 1, MAX_MINE do
        local b = W.ItemIcon(f, 26)
        b:SetPoint("TOPLEFT", PAD + (i - 1) * 30, -(top + 16))
        b:Hide()
        f.mine[i] = b
    end

    local holder = UI.Box(f, "ui", "cardBg")
    holder:SetPoint("TOPLEFT", PAD, -(top + 52))
    holder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 64)
    local scroll, child, bar = UI.ScrollArea(holder)
    scroll:SetPoint("TOPLEFT", 1, -1)
    scroll:SetPoint("BOTTOMRIGHT", -18, 1)
    bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -1, -1)
    bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
    f.list = { scroll = scroll, child = child, rows = {} }
    f.empty = UI.Font(holder, F.LABEL, { text = "Nothing given out yet." })
    f.empty:SetPoint("CENTER")
    W.Tint(f.empty, "gray")

    f.footer = UI.Font(f, F.DESC)
    f.footer:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", 0, -8)
    f.footer:SetPoint("TOPRIGHT", holder, "BOTTOMRIGHT", 0, -8)
    f.footer:SetJustifyH("LEFT")

    local note = UI.Font(f, F.DESC, {
        text = "The pot is the prices added up. The organiser's cut and how it is split are the loot master's call." })
    note:SetPoint("BOTTOMLEFT", PAD, 12)
    note:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(PAD + 120), 12)
    note:SetJustifyH("LEFT")
    W.Tint(note, "gray")

    local clear = UI.Button(f, "Clear", { width = 90,
        tooltip = "Empties this list (a new raid starts its own after 12 hours anyway).",
        onClick = function() Awards.Clear() end })
    clear:SetPoint("BOTTOMRIGHT", -(PAD + 10), 10)      -- (clear of the size grip in the corner)
    W.Sizable(f, "awards", 420, 260)
    return f
end

function Win.Open()
    if not frame then frame = Build() end
    if not frame:IsShown() then W.Place(frame, "awards", "CENTER", 0, 40) end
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
