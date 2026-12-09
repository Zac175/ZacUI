-- ============================================================================
-- Zacui_UnitFrames - Pets.lua
-- PETS OF THE PARTY AND THE RAID (2026-12-06, Zac: "do all of it" after the
-- side by side with EllesmereUI: ZacUI's own group frames showed no pets).
-- A row of small frames for the group's pets, under the party or raid block
-- (or to its right), following it wherever it goes. Same cells as the
-- group's own (health, name, range fade, click to target, click-casting),
-- shorter, without the status icons, auras and cast bar.
--
-- OFF until switched on, per group (Unit frames > Position, with Party or
-- Raid picked: db.party.pets / db.raid.pets = { enabled, height, side, gap },
-- nil = off). Nothing is made while it is off.
--
-- A secure pet header does the picking (the game's own
-- SecureGroupPetHeaderTemplate), so pets come and go in a fight too. Making
-- the header, and moving or resizing it, waits for a fight to end.
-- Part of Zacui_UnitFrames; load order is set by the TOC (after Tanks).
-- ============================================================================
local ADDON, ns = ...

local PT = {}
ns.GroupPets = PT

PT.DEFAULTS = { height = 0, side = "BELOW", gap = 6 }
PT.SIDES = { { value = "BELOW", text = "Under the frames" }, { value = "RIGHT", text = "To their right" } }

-- a group's pet settings, when it has any and they say on (read: nothing written)
local function Settings(kind)
    local g = ns.db and ns.db[kind]
    local s = type(g) == "table" and g.pets
    if type(s) ~= "table" or not s.enabled or not g.enabled then return nil end
    return s
end
PT.Settings = Settings
function PT.Side(s) return (s and s.side == "RIGHT") and "RIGHT" or "BELOW" end
function PT.Gap(s) return math.max(0, math.min(60, tonumber(s and s.gap) or PT.DEFAULTS.gap)) end
-- a pet frame's height: the one set, or about two thirds of a member's
function PT.Height(kind, s)
    local g = ns.db[kind]
    local h = tonumber(s and s.height) or 0
    if h <= 0 then h = math.floor((g.height or 30) * 0.66 + 0.5) end
    return math.max(10, math.min(80, h))
end

-- what a pet cell reads for its settings: the group's own, with the few
-- things a pet frame does differently on top. Nothing is ever written to it.
local OVER = {
    showBuffs = false, showDebuffs = false, castbar = false, power = false, healPrediction = false,
    combatIcon = false, leaderIcon = false, roleIcon = false, pvpIcon = false, rezIcon = false,
    readyIcon = false, summonIcon = false, healthText = "none",
}
local function PetCfg(kind, s)
    local g = ns.db[kind]
    -- (no portrait, no buff spots, no missing-buff icons on a pet)
    local over = { height = PT.Height(kind, s), portrait = { enabled = false }, spots = false, missingBuffs = false }
    for k, v in pairs(OVER) do over[k] = v end
    return setmetatable(over, { __index = g })
end
PT.PetCfg = PetCfg

-- the group block's size in its own units (its samples' extents)
local function BlockSize(kind)
    local g = ns.db[kind]
    local bw, bh = g.width, g.height
    if ns.GroupBox then bw, bh = ns.GroupBox(kind, g) end
    if not ns.GroupLayout then return bw, bh end
    local count, place = ns.GroupLayout(kind, g, nil, true)
    local right, bottom = bw, bh
    for i = 1, count do
        local x, y = place(i)
        if x + bw > right then right = x + bw end
        if -y + bh > bottom then bottom = -y + bh end
    end
    return right, bottom
end
PT.BlockSize = BlockSize

local holders = {}

local function Place(kind)
    local c, s = holders[kind], Settings(kind)
    local host = ns.frames and ns.frames[kind]
    if not (c and s and host) or InCombatLockdown() then return false end
    local g = ns.db[kind]
    local cfg = c.cfg
    cfg.height = PT.Height(kind, s)
    local w, hgt, sp = g.width, cfg.height, g.spacing or 3
    local bw, bh = BlockSize(kind)
    local side, gap = PT.Side(s), PT.Gap(s)
    local h = c.header
    -- under the block: rows across its width; beside it: columns down its height
    local perLine, lines, point, xOff, yOff, colAnchor
    if side == "BELOW" then
        perLine = math.max(1, math.floor((bw + sp) / (w + sp)))
        lines = 8
        point, xOff, yOff, colAnchor = "LEFT", sp, 0, "TOP"
    else
        perLine = math.max(1, math.floor((bh + sp) / (hgt + sp)))
        lines = 8
        point, xOff, yOff, colAnchor = "TOP", 0, -sp, "LEFT"
    end
    if h:GetAttribute("point") ~= point or h:GetAttribute("xOffset") ~= xOff or h:GetAttribute("yOffset") ~= yOff then
        for _, child in ipairs({ h:GetChildren() }) do child:ClearAllPoints() end
        h:SetAttribute("point", point)
        h:SetAttribute("xOffset", xOff)
        h:SetAttribute("yOffset", yOff)
    end
    if h:GetAttribute("unitsPerColumn") ~= perLine then h:SetAttribute("unitsPerColumn", perLine) end
    if h:GetAttribute("maxColumns") ~= lines then h:SetAttribute("maxColumns", lines) end
    if h:GetAttribute("columnSpacing") ~= sp then h:SetAttribute("columnSpacing", sp) end
    if h:GetAttribute("columnAnchorPoint") ~= colAnchor then h:SetAttribute("columnAnchorPoint", colAnchor) end
    for _, child in ipairs({ h:GetChildren() }) do
        local cw, ch = child:GetWidth(), child:GetHeight()
        if math.abs((cw or 0) - w) > 0.01 or math.abs((ch or 0) - hgt) > 0.01 then child:SetSize(w, hgt) end
    end
    if c._sizeW ~= w or c._sizeH ~= hgt then
        c._sizeW, c._sizeH = w, hgt
        h:SetAttribute("initialConfigFunction", ns.ChildConfigSnippet(cfg, w, hgt))
    end
    c:SetSize(w, hgt)
    -- (a raid drawn at another size for a small raid: the pets with it)
    local rs = (kind == "raid" and ns.RaidSizeScale and ns.RaidSizeScale()) or 1
    if math.abs((c:GetScale() or 1) - rs) >= 0.0005 then c:SetScale(rs) end
    gap = gap / rs
    c:ClearAllPoints()
    if side == "BELOW" then c:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -(bh + gap))
    else c:SetPoint("TOPLEFT", host, "TOPLEFT", bw + gap, 0) end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c._side, c._perLine = side, perLine
    return true
end
PT.Place = Place

local function Visibility(kind, on)
    if not on then return "hide" end
    if ns.GroupVisibility then return ns.GroupVisibility(kind, ns.db[kind]) end
    return (kind == "raid") and "[group:raid] show; hide" or "[group:raid] hide; [group:party] show; hide"
end

local function Spawn(kind)
    local s = Settings(kind)
    if not s or holders[kind] then return holders[kind] end
    if InCombatLockdown() then PT._pending = true return nil end
    if not (ns.frames and ns.frames[kind] and ns.StyleGroupChild and ns.ChildConfigSnippet) then return nil end
    local cfg = PetCfg(kind, s)
    local c = CreateFrame("Frame", "ZacUF_" .. kind .. "PetsHolder", ns.frames[kind])
    c.cfg = cfg
    local h = CreateFrame("Frame", "oUF_ZacUF" .. ((kind == "party") and "Party" or "Raid") .. "Pets", c, "SecureGroupPetHeaderTemplate")
    c.header = h
    if ClickCastHeader then
        SecureHandlerSetFrameRef(h, "clickcast_header", ClickCastHeader)
        h.__cliqueSecure = true
    end
    h.LeanStyleChild = function(_, childName)
        local child = _G[childName]
        if child then
            child.cfg = cfg
            ns.StyleGroupChild(child)
            child.isGroupUnit = false      -- (a pet is nobody's raid cell: the frame lookup and the buff spots pass it by)
            child.isGroupPet = true
        end
    end
    h:SetAttribute("template", "SecureUnitButtonTemplate,BackdropTemplate")
    h:SetAttribute("showSolo", false)
    h:SetAttribute("showPlayer", true)
    h:SetAttribute("showParty", kind == "party")
    h:SetAttribute("showRaid", kind == "raid")
    h:SetAttribute("sortMethod", "INDEX")
    h:SetAttribute("initialConfigFunction", ns.ChildConfigSnippet(cfg, ns.db[kind].width, cfg.height))
    holders[kind] = c
    Place(kind)
    h:Show()
    RegisterStateDriver(h, "visibility", Visibility(kind, true))
    -- the block moved or changed its size: the pets follow
    local host = ns.frames[kind]
    if host.LeanRestyle then hooksecurefunc(host, "LeanRestyle", function() PT.Apply() end) end
    return c
end

-- live: on = made now (out of combat); off = the header's driver hides it;
-- the look of the cells follows the group's
function PT.Apply()
    if not ns.db then return end
    if InCombatLockdown() then PT._pending = true return end
    PT._pending = nil
    for _, kind in ipairs({ "party", "raid" }) do
        local s, c = Settings(kind), holders[kind]
        if s and not c then c = Spawn(kind) end
        if c then
            RegisterStateDriver(c.header, "visibility", Visibility(kind, s ~= nil))
            if s then
                Place(kind)
                for _, child in ipairs({ c.header:GetChildren() }) do
                    if child.__leanInit then
                        child.__rangeFaded = nil
                        ns.UI:FrameBackdrop(child, c.cfg.bgColor, c.cfg.borderColor)
                        ns.StyleElements(child)
                        ns.RegisterFrameEvents(child)
                        ns.UpdateAll(child)
                    end
                end
            end
        end
    end
end
PT.Holder = function(kind) return holders[kind] end

do
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_REGEN_ENABLED")
    w:SetScript("OnEvent", function() if PT._pending then PT.Apply() end end)
    -- started with the group frames (each header's spawn), and on every settings change
    local spawn = ns.SpawnHeader
    if spawn then
        ns.SpawnHeader = function(kind, ...)
            local r = spawn(kind, ...)
            if kind == "party" or kind == "raid" then pcall(PT.Apply) end
            return r
        end
    end
    local z = _G.ZacUI
    if z and z.OnSettingsChanged then z.OnSettingsChanged(function() if ns.db then pcall(PT.Apply) end end) end
    -- (the unit frames' own "settings changed": the page's controls, a profile switch)
    local apply = ns.ApplySettings
    if apply then
        ns.ApplySettings = function(...)
            apply(...)
            if ns.db then pcall(PT.Apply) end
        end
    end
end
