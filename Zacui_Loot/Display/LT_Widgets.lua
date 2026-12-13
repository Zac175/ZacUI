-- LT_Widgets - the pieces the loot windows share: the item icon with its
-- tooltip, the countdown bar, text colours from the theme, and each
-- window remembering where it was dragged.
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
if not (LT and LT.Comm) then return end

local UI = ns.UI
local W = {}
LT.W = W

local floor = math.floor

-- a theme colour onto a font string ("gold", "green", "red", "gray" ...)
function W.Tint(fs, key)
    local c = ns.GetColor("text", key or "normal") or ns.GetColor("text", "normal")
    fs:SetTextColor(c.r, c.g, c.b, c.a or 1)
end

function W.Hex(key)
    local c = ns.GetColor("text", key or "normal")
    return string.format("|cff%02x%02x%02x", floor(c.r * 255 + 0.5), floor(c.g * 255 + 0.5), floor(c.b * 255 + 0.5))
end

-- "1:05" / "12s"
function W.Clock(sec)
    sec = math.max(0, floor(sec + 0.5))
    if sec >= 60 then return string.format("%d:%02d", floor(sec / 60), sec % 60) end
    return sec .. "s"
end

-- an item icon in a thin edge; the item's tooltip while the mouse is on it
function W.ItemIcon(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints()
    if ns.Look and ns.Look.CropIcon then ns.Look.CropIcon(t) end
    b.icon = t
    b:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- shift-click puts the link in chat, as anywhere else in the game
    b:SetScript("OnClick", function(self)
        if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            ChatEdit_InsertLink(self.link)
        end
    end)
    function b:SetItem(link, icon)
        self.link = link
        self.icon:SetTexture(icon or LT.Icon(link))
    end
    return b
end

-- the time left as a bar that empties, with the seconds on it
function W.Countdown(parent, height)
    local holder = UI.Box(parent, "ui", "elementBg")
    holder:SetHeight(height or 16)
    local sb = CreateFrame("StatusBar", nil, holder)
    sb:SetPoint("TOPLEFT", 1, -1)
    sb:SetPoint("BOTTOMRIGHT", -1, 1)
    sb:SetStatusBarTexture((ns.Media and ns.Media.BarPath and ns.Media.BarPath(ns.Media.HouseBar()))
        or "Interface\\TargetingFrame\\UI-StatusBar")
    sb:SetMinMaxValues(0, 1)
    sb:SetValue(1)
    local text = UI.Font(sb, UI.F.SMALL, { text = "" })
    text:SetPoint("CENTER")
    holder.bar, holder.text = sb, text
    -- the accent while there is time, orange in the last 10 seconds
    function holder:Set(left, total)
        total = (total and total > 0) and total or 1
        self.bar:SetValue(math.min(1, left / total))
        local c = left <= 10 and ns.GetColor("text", "orange") or ns.GetColor("ui", "accent")
        self.bar:SetStatusBarColor(c.r, c.g, c.b, 0.8)
        self.text:SetText(W.Clock(left))
    end
    return holder
end

-- the window goes back where it was dragged (ZacUIDB.loot.pos[key])
function W.Place(f, key, point, x, y)
    local c = LT.Cfg()
    local p = c and c.pos[key]
    f:ClearAllPoints()
    if type(p) == "table" and p[1] then
        f:SetPoint(p[1], UIParent, p[1], tonumber(p[2]) or 0, tonumber(p[3]) or 0)
    else
        f:SetPoint(point or "CENTER", UIParent, point or "CENTER", x or 0, y or 0)
    end
    f._zOnMoved = function()
        local cfg = LT.Cfg()
        if not cfg then return end
        local pt, _, _, px, py = f:GetPoint(1)
        cfg.pos[key] = { pt or "CENTER", floor((px or 0) + 0.5), floor((py or 0) + 0.5) }
    end
end

-- A LIST WINDOW (2026-12-12, Zac, on a 34-item multi-auction: "cant scroll on this window and then no
-- resize handler"). The list's scroll range was never worked out - the scroll area asks to be told
-- when its content changes (scroll:Recalculate) and neither list window did - so the wheel and the
-- bar had nowhere to go. And the windows were one fixed size.
--   W.FitList(list, rowsShown, rowH)   the content's width and the scroll range; after every paint,
--                                      and by itself whenever the list's box changes size
--   W.Sizable(f, key, minW, minH)      a grip in the corner; the size is kept (ZacUIDB.loot.size[key])
function W.FitList(list, shown, rowH)
    if shown then list.shown, list.rowH = shown, rowH end
    local h = math.max(1, (list.shown or 0) * (list.rowH or 0))
    list.child:SetHeight(h)
    local w = list.scroll:GetWidth()
    if w and w > 0 then list.child:SetWidth(w) end
    list.scroll:Recalculate(h)
    if not list.fitHooked then
        list.fitHooked = true
        list.scroll:HookScript("OnSizeChanged", function() W.FitList(list) end)
    end
end
function W.Sizable(f, key, minW, minH)
    local c = LT.Cfg()
    local s = c and c.size[key]
    if type(s) == "table" and tonumber(s[1]) and tonumber(s[2]) then
        f:SetSize(math.max(minW, tonumber(s[1])), math.max(minH, tonumber(s[2])))
    end
    return UI.AttachResizeGrip(f, { minW = minW, minH = minH, maxW = 1200, maxH = 1000,
        onResizeStopped = function()
            local cfg = LT.Cfg()
            if cfg then cfg.size[key] = { floor(f:GetWidth() + 0.5), floor(f:GetHeight() + 0.5) } end
        end })
end

-- an amount typed in a box ("1500", "1.5k", "2k") -> gold
function W.Amount(text, precision)
    if type(text) ~= "string" then return nil end
    text = text:lower():gsub(",", "."):gsub("%s+", ""):gsub("g$", "")
    local n, k = text:match("^(%d*%.?%d+)(k?)$")
    n = tonumber(n)
    if not n then return nil end
    if k == "k" then n = n * 1000 end
    return LT.Floor(n, precision)
end
