-- ============================================================================
-- ZacUF - Groups.lua
-- Party and raid frames via Blizzard's SecureGroupHeaderTemplate.
--
-- The header owns unit assignment and show/hide (never touched in combat). For
-- each child it creates, a secure snippet sets size + click behavior, then
-- bridges to insecure Lua via CallMethod so we can build visuals exactly once.
-- Each child re-registers its OWN unit's events on reassignment, so a raid
-- frame only ever works for the one unit it currently shows.
--
-- A "mover" handle (shown in move mode) lets the whole header be dragged to a
-- new position even when the group is empty.
-- ============================================================================
local ADDON, ns = ...
-- ZacUI's shared services (roster), through the global: this part keeps
-- a private namespace
local Z = _G.ZacUI

-- (Re)bind a child's unit events for whatever unit it currently shows.
local function bindUnit(button)
    local unit = button:GetAttribute("unit")
    button.unit = unit
    if not unit then return end
    ns.RegisterFrameEvents(button)
    ns.UpdateAll(button)
end

-- Children eligible for range fading; populated once per child in styleChild,
-- consumed by the ticker at the bottom of this file.
local rangeButtons = {}
local function registerRangeButton(button)
    rangeButtons[#rangeButtons + 1] = button
end

-- Click wiring is the ONLY protected part of child styling (RegisterForClicks
-- on a protected frame is blocked in combat), so it lives apart from the rest
-- and gets deferred to PLAYER_REGEN_ENABLED when a child is built mid-fight
-- (someone joining the group in combat makes the secure header spawn a child
-- right then).
local function wireClicks(button)
    button:RegisterForClicks("AnyUp")
    -- Click-cast fallback: if Clique loaded *after* this header was created, the
    -- secure ref wasn't set when this child spawned, so the secure snippet in
    -- initialConfigFunction did nothing. Register insecurely here instead.
    -- Skipped when the secure path already handled it, to avoid double registration.
    if not button:GetParent().__cliqueSecure then
        ClickCastFrames = ClickCastFrames or {}
        ClickCastFrames[button] = true
    end
end

local pendingClicks = {}
local clickWaiter = CreateFrame("Frame")
clickWaiter:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    for button in next, pendingClicks do
        wireClicks(button)
    end
    wipe(pendingClicks)
end)

-- Build + wire a single child button (runs once, guarded). Everything here is
-- combat-safe - textures, fontstrings, scripts, event registration - EXCEPT
-- the click wiring, which defers itself when needed.
local function styleChild(button)
    if button.__leanInit then return end
    button.__leanInit = true
    button.isGroupUnit = true   -- ns.GetUnitFrame prefers group slots, like LibGetFrame

    ns.UI:FrameBackdrop(button, button.cfg.bgColor, button.cfg.borderColor)
    if InCombatLockdown() then
        pendingClicks[button] = true
        clickWaiter:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        wireClicks(button)
    end
    ns.BuildElements(button)
    registerRangeButton(button)

    button:SetScript("OnEvent", function(self, event, arg1, arg2)
        if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
            ns.UpdateHealth(self)
        elseif event == "UNIT_HEAL_PREDICTION" then
            ns.UpdateHealPrediction(self)
        elseif event == "UNIT_ABSORB_AMOUNT_CHANGED" then
            ns.UpdateAbsorbs(self)
        elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
            ns.UpdatePower(self)
        elseif event == "UNIT_NAME_UPDATE" then
            ns.UpdateName(self)
        elseif event == "UNIT_AURA" then
            ns.AuraDirty(self, arg2)     -- marks it; arg2 (the payload) lets a buff-only tick skip the walk
        elseif event == "UNIT_FLAGS" or event == "UNIT_FACTION"
            or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED"
            or event == "PLAYER_FLAGS_CHANGED"
            or event == "INCOMING_RESURRECT_CHANGED" then
            ns.UpdateIndicators(self)
        elseif event == "RAID_TARGET_UPDATE" then
            ns.UpdateRaidMarker(self)
        elseif string.find(event, "SPELLCAST", 1, true) then
            ns.CastbarEvent(self, event, arg1, arg2)
        else
            ns.UpdateAll(self)
        end
    end)

    -- Secure template uses OnAttributeChanged internally, so HOOK to catch unit
    -- reassignment (never overwrite).
    button:HookScript("OnAttributeChanged", function(self, name)
        if name == "unit" then bindUnit(self) end
    end)
    button:HookScript("OnShow", function(self) ns.UpdateAll(self) end)
    button:HookScript("OnEnter", function(self) self.hovered = true;  ns.UpdatePvP(self) ns.GroupBorder(self) end)
    button:HookScript("OnLeave", function(self) self.hovered = false; ns.UpdatePvP(self) ns.GroupBorder(self) end)
    -- (match pass: the target's white border follows target changes)
    if ns.GroupBorderWatch then ns.GroupBorderWatch() end

    bindUnit(button)
end
-- (the tank frames' header styles its children the same way: Tanks.lua)
ns.StyleGroupChild = styleChild

-- The drag handle. Parented to UIParent (not the host) so it stays visible and
-- clickable when the group is empty and the host has zero-ish size. `host` is the
-- position-owning frame (the container); `spanW` widens the handle to sit over
-- the whole grouped block instead of a single column.
local function ensureMover(host, kind, cfg, spanW)
    if host.mover then return host.mover end
    local m = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    -- (over the slots as they really draw: the look's own box for the party
    -- under a game look, Kit.lua's ns.GroupBox)
    local bw = cfg.width
    if ns.GroupBox then bw = ns.GroupBox(kind, cfg) end
    -- (a party in a row: over the whole row)
    if not spanW and ns.PartyRowSpan then spanW = ns.PartyRowSpan(kind, cfg) end
    m:SetSize(math.max(spanW or bw, 90), 22)
    m:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, 2)
    m:SetFrameStrata("HIGH")
    m:SetMovable(true)
    m:SetClampedToScreen(true)   -- the handle (and thus the group's anchor) can never leave the screen
    ns.UI:Backdrop(m, ns.db.colors.background, { 0.85, 0.65, 0.25, 1 })
    m.label = ns.UI:FS(m, 11)
    m.label:SetPoint("CENTER")
    m.label:SetText((kind == "party") and "Party (drag)" or "Raid (drag)")
    m.label:SetTextColor(1, 0.82, 0)
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    m:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() then self:StartMoving() end
    end)
    m:SetScript("OnMouseDown", function(self)
        if ns.SelectMoveFrame then ns.SelectMoveFrame(kind) end
    end)
    m:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        -- The handle's BOTTOMLEFT sits at the container's TOPLEFT (+2). Derive the
        -- container's TOPLEFT in UIParent-TOPLEFT coordinates from the HANDLE (which
        -- always has a size), so this works even when the group is empty.
        local left, bottom = self:GetLeft(), self:GetBottom()
        if left and bottom then
            -- (the handle is in the screen's units, the container's spot in its own)
            local k = ns.ScreenK and ns.ScreenK() or 1
            local x = (left - UIParent:GetLeft()) / k
            local y = ((bottom - 2) - UIParent:GetTop()) / k
            if ns.SnapValue then x, y = ns.SnapValue(x), ns.SnapValue(y) end
            cfg.point, cfg.x, cfg.y = "TOPLEFT", x, y
            if not InCombatLockdown() then
                host:ClearAllPoints()
                host:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
            end
        end
        self:ClearAllPoints()
        self:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, 2)
        if ns.UpdateMocks then ns.UpdateMocks() end
        if ns.RefreshMoveDialog then ns.RefreshMoveDialog() end
    end)
    m:Hide()
    host.mover = m
    return m
end

-- Secure visibility: which group types each header shows in. The roster
-- attributes alone don't hide a party header inside a raid (Blizzard falls
-- through to its showParty branch), so a visibility state driver gates it.
local function visibilityCond(kind, cfg)
    if kind == "raid" then
        return "[group:raid] show; hide"                       -- raid only
    elseif cfg.showInRaid then
        return "[group] show; hide"                            -- party AND raid
    else
        -- [group:party] is also true inside a raid (your subgroup counts as a
        -- party), so test raid first and hide explicitly. Otherwise both the
        -- party and raid headers show at once when in a raid.
        return "[group:raid] hide; [group:party] show; hide"  -- party only, never in a raid
    end
end

ns.GroupVisibility = visibilityCond     -- (the pets' header shows with its group: Pets.lua)

-- ----------------------------------------------------------------------------
-- One secure group header (a single subgroup in grouped mode, or the whole
-- roster in flat mode). Parented to the container so moving the container moves
-- every header with it.
-- ----------------------------------------------------------------------------
local function buildHeader(name, kind, cfg, container, groupFilter)
    local h = CreateFrame("Frame", name, container, "SecureGroupHeaderTemplate")
    h:SetClampedToScreen(true)

    -- Click-casting: register each child through Clique's own secure snippet via a
    -- frame ref to its header (global ClickCastHeader). Marks the header so we
    -- don't also register insecurely.
    if ClickCastHeader then
        SecureHandlerSetFrameRef(h, "clickcast_header", ClickCastHeader)
        h.__cliqueSecure = true
    end

    -- Insecure bridge the per-child secure snippet calls. `self` is THIS header,
    -- so per-group headers each build/style their own children.
    h.LeanStyleChild = function(self, childName)
        local child = _G[childName]
        if child then
            child.cfg = cfg
            styleChild(child)
        end
    end

    h:SetAttribute("template", "SecureUnitButtonTemplate,BackdropTemplate")
    h:SetAttribute("showSolo", false)
    h:SetAttribute("showPlayer", cfg.showPlayer and true or false)
    if kind == "party" then
        h:SetAttribute("showParty", true)
        h:SetAttribute("showRaid", false)
    else
        h:SetAttribute("showParty", false)
        h:SetAttribute("showRaid", true)
    end
    h:SetAttribute("groupFilter", groupFilter)

    -- Secure per-child snippet: size + clicks, then bridge to styling.
    local bw, bh = cfg.width, cfg.height
    if ns.GroupBox then bw, bh = ns.GroupBox(kind, cfg) end
    h:SetAttribute("initialConfigFunction", ns.ChildConfigSnippet(cfg, bw, bh))

    return h
end

-- The per-child snippet, rebuilt whenever the size changes so children the
-- header makes later come out at the new size. Sizes keep two decimals:
-- a raid fitted to the chat window's width is rarely a whole number.
-- w, h: the box the slots really draw when that is not the saved width and
-- height (the party under a game look, Kit.lua's ns.GroupBox). The header
-- sizes itself from its first child and centres every child on that width,
-- so a child made at the saved size and then given the look's box sat off
-- to one side until the next roster change laid the header out again.
function ns.ChildConfigSnippet(cfg, w, h)
    return ([[
        self:SetWidth(%.2f)
        self:SetHeight(%.2f)
        self:SetAttribute("*type1", "target")
        self:SetAttribute("*type2", "togglemenu")
        self:GetParent():CallMethod("LeanStyleChild", self:GetName())

        local cc = self:GetParent():GetFrameRef("clickcast_header")
        if cc then
            cc:SetAttribute("clickcast_button", self)
            cc:RunAttribute("clickcast_register")
        end
    ]]):format(w or cfg.width, h or cfg.height)
end

-- A PARTY IN A ROW (2026-12-06): cfg.growth "RIGHT" lays the party out
-- across, first member on the left, instead of a column. Raid frames keep
-- their own two settings (units down / up, columns right / left).
function ns.PartyInRow(kind, cfg)
    return kind == "party" and cfg and cfg.growth == "RIGHT" or false
end
-- how wide the whole row is, in the frames' own units (nil when it is a column)
function ns.PartyRowSpan(kind, cfg)
    if not ns.PartyInRow(kind, cfg) then return nil end
    local bw = cfg.width
    if ns.GroupBox then bw = ns.GroupBox(kind, cfg) end
    local n = cfg.showPlayer and 5 or 4
    return (n * bw + (n - 1) * (cfg.spacing or 0)) * (ns.ScreenK and ns.ScreenK() or 1)
end

-- WHO COMES FIRST (2026-12-06): cfg.sortFirst puts a kind of member ahead
-- of the rest, and "Sort by" (group order / name) then orders each kind
-- and everyone else. In a raid split by group this works inside each
-- group's column; with "Group by subgroup" off, across the whole raid.
--   "TANKS"  main tanks, then main assists (the raid's own marks)
--   "CLASS"  by class, in ns.CLASS_ORDER (or cfg.classOrder, the same list
--            written out by hand: class names, commas)
--   "ROLE"   tank, healer, damage - where the game has those roles
-- Returns the group header's groupBy and groupingOrder, or nil, nil.
ns.CLASS_ORDER = "WARRIOR,DEATHKNIGHT,PALADIN,DRUID,MONK,DEMONHUNTER,ROGUE,HUNTER,SHAMAN,EVOKER,PRIEST,MAGE,WARLOCK"
ns.SORT_FIRST = { "none", "TANKS", "CLASS", "ROLE" }
function ns.HasGroupRoles()
    local Z = _G.ZacUI
    local fl = Z and Z.DetectFlavor and Z.DetectFlavor()
    return (fl == "forever" or fl == "retail") and true or false
end
function ns.ClassOrder(cfg)
    local typed = cfg and type(cfg.classOrder) == "string" and cfg.classOrder:upper():gsub("[^%u,]", "") or ""
    local out, seen = {}, {}
    local function add(list)
        for tok in list:gmatch("[^,]+") do
            if not seen[tok] and ("," .. ns.CLASS_ORDER .. ","):find("," .. tok .. ",", 1, true) then
                seen[tok] = true
                out[#out + 1] = tok
            end
        end
    end
    add(typed) add(ns.CLASS_ORDER)      -- (a class left out of a typed list still has a place: after the typed ones)
    return table.concat(out, ",")
end
function ns.SortFirst(cfg)
    local first = cfg and cfg.sortFirst
    if first == "TANKS" then return "ROLE", "MAINTANK,MAINASSIST"
    elseif first == "CLASS" then return "CLASS", ns.ClassOrder(cfg)
    elseif first == "ROLE" and ns.HasGroupRoles() then return "ASSIGNEDROLE", "TANK,HEALER,DAMAGER,NONE" end
    return nil, nil
end

-- YOU FIRST (2026-12-08; cfg.meFirst, raid): you at the top of your group's
-- column (with "Group by subgroup" off, of the whole raid), everyone else
-- in the order "First" and "Sort by" give. The game's raid header sorts
-- only by index or name - or by a list of names, which is what it gets:
-- written out of combat from the roster, and again whenever the raid
-- changes (in a fight: once it ends; until then a newcomer waits outside
-- the list). The list orders everyone exactly as the header would: First's
-- kind, then group order or name (Order reverses that), you ahead of all.
local FIRST_RANK = {
    TANKS = function(i, unit, role) return (role == "MAINTANK" and 1) or (role == "MAINASSIST" and 2) or 3 end,
    ROLE = function(i, unit) local r = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
        return ({ TANK = 1, HEALER = 2, DAMAGER = 3 })[r] or 4 end,
}
local roster = {}
-- the names (comma list) in groups `groupFilter` ("1" or "1,2,...") in order
function ns.MeFirstList(cfg, groupFilter)
    local want = {}
    for g in tostring(groupFilter or ""):gmatch("%d+") do want[tonumber(g)] = true end
    local by = ns.SortFirst(cfg)
    local classRank
    if by == "CLASS" then
        classRank = {}
        local n = 0
        for tok in ns.ClassOrder(cfg):gmatch("[^,]+") do n = n + 1 classRank[tok] = n end
    end
    local first = (by == "ROLE" and FIRST_RANK.TANKS) or (by == "ASSIGNEDROLE" and FIRST_RANK.ROLE) or nil
    local byName = cfg.sortMethod == "Name"
    local desc = cfg.sortDir == "Descending"
    local n = 0
    for i = 1, (GetNumGroupMembers() or 0) do
        local name, _, group, _, _, class, _, _, _, role = GetRaidRosterInfo(i)
        if name and want[group] then
            n = n + 1
            local e = roster[n]
            if not e then e = {} roster[n] = e end
            local unit = "raid" .. i
            e.name, e.i = name, i
            e.me = UnitIsUnit(unit, "player") and 0 or 1
            e.kind = (classRank and (classRank[class] or 99)) or (first and first(i, unit, role)) or 0
        end
    end
    for i = n + 1, #roster do roster[i] = nil end
    table.sort(roster, function(a, b)
        if a.me ~= b.me then return a.me < b.me end
        if a.kind ~= b.kind then return a.kind < b.kind end
        local ka, kb
        if byName then ka, kb = a.name, b.name else ka, kb = a.i, b.i end
        if desc then return ka > kb end
        return ka < kb
    end)
    local names = {}
    for i = 1, n do names[i] = roster[i].name end
    return table.concat(names, ",")
end

-- THE RAID FRAMES' SIZE BY HOW BIG THE RAID IS (2026-12-06; cfg.bySize, a list
-- of up to three { upTo = players, scale = size }; nothing until one is added).
-- In a raid of up to that many players the whole block is drawn at that size
-- (text and all), from the corner it hangs on; a bigger raid, and no raid at
-- all, use the size the frames are set to. The block's own place and the
-- saved width and height are never touched: only the group headers' scale
-- is. A fight puts the change off until it ends (the headers are the game's
-- own secure frames). Not used with "Line up with chat", which sizes the
-- frames to the chat box.
ns.RAID_SIZE_MAX = 3
function ns.RaidSizeTiers(cfg)
    local out = {}
    for _, t in ipairs(type(cfg) == "table" and type(cfg.bySize) == "table" and cfg.bySize or {}) do
        local n, s = tonumber(t.upTo), tonumber(t.scale)
        if n and s and n >= 2 and n <= 39 and s >= 0.5 and s <= 2 and #out < ns.RAID_SIZE_MAX then
            out[#out + 1] = { upTo = math.floor(n), scale = s }
        end
    end
    table.sort(out, function(a, b) return a.upTo < b.upTo end)
    return out
end
-- the size for a raid of `count` players (1 = as the frames are set)
function ns.RaidSizeFor(count, cfg)
    count = tonumber(count) or 0
    if count < 1 or (cfg and cfg.fitChat) then return 1 end
    for _, t in ipairs(ns.RaidSizeTiers(cfg)) do
        if count <= t.upTo then return t.scale end
    end
    return 1
end
local raidSize, raidSizePending = 1, false
function ns.RaidSizeScale() return raidSize end
function ns.ApplyRaidSize(force)
    local c = ns.frames and ns.frames.raid
    local cfg = ns.db and ns.db.raid
    if not (c and cfg and c.headers) then return false end
    local count = (IsInRaid and IsInRaid()) and (GetNumGroupMembers and GetNumGroupMembers() or 0) or 0
    local want = ns.RaidSizeFor(count, cfg)
    if want == raidSize and not force then return false end
    if InCombatLockdown() then raidSizePending = true return false end
    raidSizePending = false
    raidSize = want
    for _, h in ipairs(c.headers) do
        if h.SetScale and math.abs((h:GetScale() or 1) - want) >= 0.0005 then h:SetScale(want) end
    end
    if c.ApplySize then c._sizeW = nil pcall(c.ApplySize, c) end     -- (the handle over the block follows)
    return true
end

-- Cheap, re-appliable layout attributes: row growth, sort, and (flat raid only)
-- the header's own column chunking. Structural attrs (template / filter / child
-- size) are set once in buildHeader. Safe out of combat; callers guard.
local function applyHeaderLayout(h, kind, cfg, grouped)
    local growUp = (cfg.growth == "UP")
    -- The GROUP header's child layout only understands TOP / BOTTOM / LEFT / RIGHT
    -- (getRelativePointAnchor); a corner like TOPLEFT collapses to CENTER and stairs
    -- the units diagonally. Each per-group header auto-sizes to one column and
    -- centers its frames on that width, so TOP/BOTTOM lands them in the right column.
    local point, xOff, yOff = growUp and "BOTTOM" or "TOP", 0, growUp and (cfg.spacing or 6) or -(cfg.spacing or 6)
    -- (a party in a row: each member to the right of the one before)
    if ns.PartyInRow(kind, cfg) then point, xOff, yOff = "LEFT", cfg.spacing or 6, 0 end
    -- in ZacUI's raid chat the party sits in one row across the chat box
    -- (FitPartyToChat), not a column of bars the box's whole width
    if kind == "party" and ns.partyChatRow then
        point, xOff, yOff = "LEFT", ns.partyChatRow, 0
    end
    -- Switching between a column and a row: the header re-anchors each
    -- child to the one before it but never drops the anchor the old layout
    -- gave it, so a child hung BELOW its neighbour and now also BESIDE it
    -- stairs off diagonally (2026-10-23, the party in chat). Children
    -- lose their old anchors first; the header then sets the new ones.
    -- The point goes in first: every re-lay after it (one per attribute)
    -- then uses the new anchor, which a later re-lay replaces rather than
    -- adds to.
    if h:GetAttribute("point") ~= point or h:GetAttribute("xOffset") ~= xOff
       or h:GetAttribute("yOffset") ~= yOff then
        for _, child in ipairs({ h:GetChildren() }) do child:ClearAllPoints() end
        h:SetAttribute("point", point)
        h:SetAttribute("xOffset", xOff)
        h:SetAttribute("yOffset", yOff)
    end
    -- (you first: the header gets the order as a list of names, ns.MeFirstList)
    local meFirst = kind == "raid" and cfg.meFirst
    if meFirst then
        h:SetAttribute("sortDir", "ASC")
        h:SetAttribute("sortMethod", "NAMELIST")
    else
        h:SetAttribute("sortMethod", (cfg.sortMethod == "Name") and "NAME" or "INDEX")
        h:SetAttribute("sortDir", (cfg.sortDir == "Descending") and "DESC" or "ASC")
        if h:GetAttribute("nameList") ~= nil then h:SetAttribute("nameList", nil) end
    end
    if (not grouped) and kind == "raid" then
        -- one header owns every group -> chunk by unit count into columns
        h:SetAttribute("unitsPerColumn", cfg.unitsPerColumn)
        h:SetAttribute("maxColumns", cfg.maxColumns)
        h:SetAttribute("columnSpacing", cfg.columnSpacing)
        h:SetAttribute("columnAnchorPoint", (cfg.columnGrowth == "LEFT") and "RIGHT" or "LEFT")
    end
    -- who comes first (ns.SortFirst). The order goes in before the kind and
    -- comes out after it: the header reads the order whenever a kind is set.
    local by, order = ns.SortFirst(cfg)
    if meFirst then by = nil end   -- (the list has the order already)
    if by then
        if h:GetAttribute("groupingOrder") ~= order then h:SetAttribute("groupingOrder", order) end
        if h:GetAttribute("groupBy") ~= by then h:SetAttribute("groupBy", by) end
    else
        if h:GetAttribute("groupBy") ~= nil then h:SetAttribute("groupBy", nil) end
        if h:GetAttribute("groupingOrder") ~= nil then h:SetAttribute("groupingOrder", nil) end
    end
    if meFirst then
        local list = ns.MeFirstList(cfg, h:GetAttribute("groupFilter"))
        if h:GetAttribute("nameList") ~= list then h:SetAttribute("nameList", list) end
    end
end

-- the lists again when the raid changes (ns.MeFirstList; in a fight, once it ends)
local meFirstWatch = CreateFrame("Frame")
local function MeFirstAgain()
    local c, cfg = ns.frames and ns.frames.raid, ns.db and ns.db.raid
    if not (c and cfg and cfg.meFirst and c.headers) then return end
    if InCombatLockdown() then meFirstWatch:RegisterEvent("PLAYER_REGEN_ENABLED") return end
    meFirstWatch:UnregisterEvent("PLAYER_REGEN_ENABLED")
    for _, h in ipairs(c.headers) do
        local list = ns.MeFirstList(cfg, h:GetAttribute("groupFilter"))
        if h:GetAttribute("nameList") ~= list then h:SetAttribute("nameList", list) end
    end
end
meFirstWatch:RegisterEvent("GROUP_ROSTER_UPDATE")
meFirstWatch:SetScript("OnEvent", MeFirstAgain)
ns.MeFirstAgain = MeFirstAgain

-- ----------------------------------------------------------------------------
-- Spawn a party or raid group. In grouped raid mode each subgroup gets its OWN
-- secure header so every group owns a column even when partially filled - a
-- single header chunks by unit count, packing e.g. a 1-man group 1 and a 3-man
-- group 2 into the same column. Party (and raid with grouping off) use one
-- header. Either way an insecure container owns the position + drag handle, so
-- the mover / mock / restyle code is identical for both layouts.
-- ----------------------------------------------------------------------------
function ns.SpawnHeader(kind)
    if ns.frames[kind] then return ns.frames[kind] end
    local cfg = ns.db[kind]
    local grouped = (kind == "raid") and cfg.groupBy and true or false

    local container = CreateFrame("Frame", "ZacUF_" .. kind .. "Header", UIParent)
    container:SetMovable(true)
    container:SetSize(cfg.width, cfg.height)
    -- (the pieces' one scale, Core.lua)
    if ns.ScreenK and ns.ScreenK() ~= 1 then container:SetScale(ns.ScreenK()) end
    container:ClearAllPoints()
    container:SetPoint(cfg.point or "TOPLEFT", UIParent, cfg.point or "TOPLEFT", cfg.x or 0, cfg.y or 0)
    container.grouped = grouped
    container.headers = {}

    -- Lay each subgroup header into a grid: one column per group, wrapping to a
    -- new block-row every `maxColumns` groups (Max columns = 4 -> groups 1-4 across
    -- the top, 5-8 below). Flat / party just pins the single header at the corner.
    local function positionHeaders()
        local colSpacing = cfg.columnSpacing or 0
        local dir    = (cfg.columnGrowth == "LEFT") and -1 or 1
        local growUp = (cfg.growth == "UP")
        local anchor = growUp and "BOTTOMLEFT" or "TOPLEFT"
        if grouped then
            local cols   = math.max(1, math.min(8, cfg.maxColumns or 8))
            -- Block-row height = one full 5-man column (5 units, 4 gaps) plus a
            -- columnSpacing gap, so the vertical gap between wrapped rows matches
            -- the horizontal gap between group columns.
            -- (Classic WoW UI, Kit.lua's raid kit: each group's column
            -- starts under its gold "Group N" title - titleH of room, 0
            -- under every other look, so nothing else moves a pixel)
            local Kit = ns.Kit
            local titleH = (kind == "raid" and Kit and Kit.RaidTitleH and Kit.RaidTitleH(cfg, grouped)) or 0
            local blockH = 5 * cfg.height + 4 * (cfg.spacing or 0) + colSpacing + titleH
            local spots = titleH > 0 and {} or nil
            for gi = 0, 7 do
                local h = container.headers[gi + 1]
                if h then
                    local col = gi % cols
                    local row = math.floor(gi / cols)
                    local x = dir * col * (cfg.width + colSpacing)
                    local y = growUp and (row * blockH) or -(row * blockH)
                    h:ClearAllPoints()
                    h:SetPoint(anchor, container, anchor, x, y - titleH)
                    if spots then spots[gi + 1] = { x, y } end
                end
            end
            if kind == "raid" and Kit and Kit.RaidTitles then Kit.RaidTitles(container, cfg, spots) end
        else
            local h = container.headers[1]
            if h then
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
            end
        end
    end

    -- Build the header(s). Header names feed the auto-generated child names
    -- (oUF_ZacUFRaidG2UnitButton3, ...), which match LibGetFrame's generic
    -- ^oUF_.-Raid / ^oUF_.-Party priority patterns - that is what makes
    -- WeakAuras' unit-frame anchoring pick these children deterministically
    -- instead of falling through to its unordered last-resort pick.
    local nameBase = "oUF_ZacUF" .. ((kind == "party") and "Party" or "Raid")
    if grouped then
        for g = 1, 8 do
            local h = buildHeader(nameBase .. "G" .. g, kind, cfg, container, tostring(g))
            applyHeaderLayout(h, kind, cfg, true)
            container.headers[g] = h
        end
    else
        local h = buildHeader(nameBase .. "Main", kind, cfg, container, "1,2,3,4,5,6,7,8")
        applyHeaderLayout(h, kind, cfg, false)
        container.headers[1] = h
    end

    positionHeaders()

    -- Pre-instantiate every child a header can ever need NOW, at spawn, out of
    -- combat: with a negative startingIndex the secure header's own math
    -- (numDisplayed = unitCount - (startingIndex - 1)) builds its full child
    -- complement even on an empty roster. A player joining mid-combat then
    -- reuses an existing, fully styled child instead of running
    -- initialConfigFunction + styling in combat - which trips
    -- ADDON_ACTION_BLOCKED on RegisterForClicks. Headers must be visible for
    -- their update to run, so this happens before the visibility driver takes
    -- over.
    local prebuild = grouped and 4 or ((kind == "party") and 4 or 39)
    for _, h in ipairs(container.headers) do
        h:Show()
        h:SetAttribute("startingIndex", -prebuild)
        h:SetAttribute("startingIndex", 1)
        RegisterStateDriver(h, "visibility", visibilityCond(kind, cfg))
    end

    -- Handle spans the whole grouped block so it's easy to grab.
    local spanW
    if grouped then
        local cols = math.max(1, math.min(8, cfg.maxColumns or 8))
        spanW = cols * cfg.width + (cols - 1) * (cfg.columnSpacing or 0)
    end
    ensureMover(container, kind, cfg, spanW and spanW * (ns.ScreenK and ns.ScreenK() or 1))

    -- Live restyle: re-apply media/colors to every child, re-apply the cheap
    -- layout attrs (sort + row/column spacing) and re-grid the headers, and
    -- show/hide the mover. Header COUNT (toggling group-by), child size, and
    -- showPlayer are structural and take effect on /reload.
    -- Child size, live (out of combat): resize every child, re-arm the
    -- snippet for children made later, and nudge each header to re-lay.
    container.ApplySize = function(self)
        if InCombatLockdown() then return false end
        -- (the box the slots really draw: the saved width and height, or the
        -- look's own box for the party under a game look - which the kit
        -- pass gives each slot, so sizing them to the saved one here only
        -- to have the kit size them back left the header laid out for the
        -- wrong width)
        local bw, bh = cfg.width, cfg.height
        if ns.GroupBox then bw, bh = ns.GroupBox(kind, cfg) end
        for _, h in ipairs(self.headers) do
            local changed = false
            for _, child in ipairs({ h:GetChildren() }) do
                local w, ht = child:GetWidth(), child:GetHeight()
                if math.abs((w or 0) - bw) > 0.01 or math.abs((ht or 0) - bh) > 0.01 then
                    child:SetSize(bw, bh)
                    changed = true
                end
            end
            if changed or self._sizeW ~= bw or self._sizeH ~= bh then
                h:SetAttribute("initialConfigFunction", ns.ChildConfigSnippet(cfg, bw, bh))
                h:SetAttribute("point", h:GetAttribute("point"))
            end
        end
        self._sizeW, self._sizeH = bw, bh
        if self.mover then
            local span = bw
            if grouped then
                local cols = math.max(1, math.min(8, cfg.maxColumns or 8))
                span = cols * cfg.width + (cols - 1) * (cfg.columnSpacing or 0)
            end
            local rowSpan = ns.PartyRowSpan(kind, cfg)
            -- (the raid drawn at another size for a small raid: ns.RaidSizeScale)
            if kind == "raid" then span = span * ns.RaidSizeScale() end
            self.mover:SetWidth(math.max(rowSpan or (span * (ns.ScreenK and ns.ScreenK() or 1)), 90))
        end
        return true
    end
    container._sizeW, container._sizeH = cfg.width, cfg.height
    if ns.GroupBox then container._sizeW, container._sizeH = ns.GroupBox(kind, cfg) end

    container.LeanRestyle = function(self)
        if not InCombatLockdown() then self:ApplySize() end
        for _, h in ipairs(self.headers) do
            if not InCombatLockdown() then
                applyHeaderLayout(h, kind, cfg, grouped)
                RegisterStateDriver(h, "visibility", visibilityCond(kind, cfg))
            end
            for _, child in ipairs({ h:GetChildren() }) do
                if child.__leanInit then
                    child.__rangeFaded = nil   -- re-applied at the next range check (its opacity may have changed)
                    ns.UI:FrameBackdrop(child, child.cfg.bgColor, child.cfg.borderColor)
                    ns.StyleElements(child)
                    ns.RegisterFrameEvents(child)
                    ns.UpdateAll(child)
                    ns.CastbarPreview(child, not ns.db.locked)  -- sample castbar in move mode
                end
            end
        end
        if not InCombatLockdown() then positionHeaders() end   -- live column/row spacing + growth
        if kind == "raid" then ns.ApplyRaidSize(true) end       -- (its size by raid size, when set)
        if self.mover then
            self.mover:SetShown(not ns.db.locked)
        end
    end

    ns.frames[kind] = container
    if not ns.db.locked then container.mover:Show() end
    return container
end

-- ----------------------------------------------------------------------------
-- Range fading: dim group children whose unit is out of (roughly) heal range.
-- UnitInRange is the ~40yd group-member check; classic makes it fuzzy at the
-- margins, but it's the honest signal available. When it can't judge (the
-- player's own frame, or a unit on another map) UnitIsVisible breaks the tie,
-- and offline units read as unreachable. Alpha only - SetAlpha is not
-- protected, so this is combat-safe on secure children.
-- ----------------------------------------------------------------------------
local RANGE_ALPHA    = 0.40   -- the default; each group's own is cfg.rangeAlpha
local RANGE_INTERVAL = 0.30

-- the opacity of an out-of-range member for a group's settings (the
-- settings preview fades its samples with this too)
function ns.RangeAlpha(cfg)
    local a = cfg and tonumber(cfg.rangeAlpha)
    if not a then return RANGE_ALPHA end
    return math.max(0, math.min(1, a))
end

local function applyRangeAlpha(button, faded)
    if button.__rangeFaded ~= faded then
        button.__rangeFaded = faded
        button:SetAlpha(faded and ns.RangeAlpha(button.cfg) or 1)
    end
end

local rangeElapsed = 0
local ranger = CreateFrame("Frame")
ranger:SetScript("OnUpdate", function(_, e)
    rangeElapsed = rangeElapsed + e
    if rangeElapsed < RANGE_INTERVAL then return end
    rangeElapsed = 0
    for i = 1, #rangeButtons do
        local b = rangeButtons[i]
        local unit = b.unit
        if not b.cfg.rangeFade or not unit or not b:IsVisible() then
            applyRangeAlpha(b, false)
        elseif not UnitIsConnected(unit) then
            applyRangeAlpha(b, true)
        else
            local inRange, checked = UnitInRange(unit)
            -- (WoW Forever hands the range back hidden: no fading on it)
            if issecretvalue ~= nil and (issecretvalue(inRange) or issecretvalue(checked)) then
                inRange, checked = true, true
            end
            if checked then
                applyRangeAlpha(b, not inRange)
            else
                applyRangeAlpha(b, not UnitIsVisible(unit))
            end
        end
    end
end)

-- Solo there is nothing to fade: the ticker only runs while in a group,
-- and leaving one puts every frame back to full alpha once.
local function rangeGate()
    if IsInGroup() then
        ranger:Show()
    elseif ranger:IsShown() then
        ranger:Hide()
        for i = 1, #rangeButtons do applyRangeAlpha(rangeButtons[i], false) end
    end
end
Z.Roster.On("ZacUF.rangeFade", rangeGate)
-- the raid grew or shrank: its size by raid size (ns.ApplyRaidSize), now or when the fight ends
Z.Roster.On("ZacUF.raidSize", function() ns.ApplyRaidSize() end)
do
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_REGEN_ENABLED")
    w:SetScript("OnEvent", function() if raidSizePending then ns.ApplyRaidSize(true) end end)
end
rangeGate()

-- ----------------------------------------------------------------------------
-- Fit the raid to the chat window (raid.fitChat): the grouped block's left
-- edge on the chat panel's left edge, its right edge on the right, frames
-- widened to fill (height untouched), and the bottom row raid.fitGap above
-- the panel. Measured live, so each character lines up with its own chat;
-- re-run on login, on UI scale or resolution changes and when the chat is
-- moved or resized. The panel is ZacUI's chat backdrop when it is skinned,
-- else ChatFrame1 itself. Out of combat only (secure children).
-- ----------------------------------------------------------------------------
local fitPending = false

local function ToUIParent(frame, v)
    return v * frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function Round2(v) return math.floor(v * 100 + 0.5) / 100 end

-- ZacUI's raid chat in a PARTY (2026-10-22, Zac: "can party frames also
-- go inside chat as well"): the party frames sit in the chat box's message
-- area in ONE ROW across it, side by side, as tall as a raid row would be
-- (2026-10-22, Zac: "the bars are super long" - they were one full-width
-- bar each). Their own place and size are kept in party.preChat and come
-- back once the box gives them up.
local PARTY_ROW_GAP, PARTY_ROW_MAX_H = 4, 46
local PARTY_GEO = { "point", "x", "y", "width", "height" }

-- MOVE MODE IN THE CHAT BOX (2026-10-24, Zac: "even if not in a raid or
-- party the mock frames to show moving should be moved to chat no?"):
-- with raid chat on, the move-mode preview shows the frames where they
-- will really be - the party row along the top of the chat box and the
-- raid grid filling the rest of it - instead of at their own spots.
-- Locking the frames again puts everything back.
local function ChatPreview()
    if not (ns.db and not ns.db.locked) then return false end
    local RCh = _G.ZacUIRaidChat
    if not (RCh and RCh.Enabled and RCh.Enabled() and RCh.Area) then return false end
    if RCh.IsActive and RCh.IsActive() then return false end
    return true
end
ns.ChatPreview = ChatPreview

function ns.FitPartyToChat()
    local cfg = ns.db and ns.db.party
    if not cfg then return false end
    if InCombatLockdown() then fitPending = true; return false end
    local c = ns.frames and ns.frames.party
    local RCh = _G.ZacUIRaidChat
    local kind = RCh and RCh.Kind and RCh.Kind()
    -- the preview: solo, move mode, the party in the box too
    local preview = ChatPreview() and not IsInGroup()
        and RCh.PartyEnabled and RCh.PartyEnabled() and true or false
    if (kind == "party" or preview) and cfg.growth ~= "UP" then
        local l, r, t, b = RCh.Area(true)
        -- (the box is measured in the screen's units; the frames live in
        -- their own, the pieces' one scale: everything from here is in theirs)
        local k = ns.ScreenK and ns.ScreenK() or 1
        local uiL, uiH = (UIParent:GetLeft() or 0) / k, UIParent:GetHeight() / k
        if l then l, r, t, b = l / k, r / k, t / k, b / k end
        local n = cfg.showPlayer and 5 or 4
        if l and r - l > 40 and t - b > 20 then
            local w = (r - l - (n - 1) * PARTY_ROW_GAP) / n
            local h = math.min(PARTY_ROW_MAX_H, t - b)
            if w >= 20 and h >= 8 then
                ns.partyChatRow = PARTY_ROW_GAP
                if type(cfg.preChat) ~= "table" or cfg.preChat.width == nil then
                    cfg.preChat = {}
                    for _, k in ipairs(PARTY_GEO) do cfg.preChat[k] = cfg[k] end
                end
                cfg.point = "TOPLEFT"
                cfg.x = Round2(l - uiL)
                cfg.y = Round2(t - uiH)
                cfg.width, cfg.height = Round2(w), Round2(h)
                if c then
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", UIParent, "TOPLEFT", cfg.x, cfg.y)
                    if c.LeanRestyle then c:LeanRestyle() end
                end
                return true
            end
        end
        return false
    end
    ns.partyChatRow = nil
    if type(cfg.preChat) == "table" then
        local p = cfg.preChat
        for _, k in ipairs(PARTY_GEO) do if p[k] ~= nil then cfg[k] = p[k] end end
        cfg.preChat = nil
        if c then
            c:ClearAllPoints()
            c:SetPoint(cfg.point or "TOPLEFT", UIParent, cfg.point or "TOPLEFT", cfg.x or 0, cfg.y or 0)
            if c.LeanRestyle then c:LeanRestyle() end
        end
    end
    return false
end

function ns.FitRaidToChat()
    pcall(ns.FitPartyToChat)
    local cfg = ns.db and ns.db.raid
    if not (cfg and cfg.fitChat) then return false end
    if InCombatLockdown() then fitPending = true; return false end
    if cfg.growth == "UP" or cfg.columnGrowth == "LEFT" then return false end
    -- ZacUI's raid chat: in a raid the chat box itself holds the raid
    -- frames, so they fill its message area (under whatever it keeps
    -- clear at the top) - the unit height is fitted to it, and the
    -- height from before comes back when the mode is off.
    local RCh = _G.ZacUIRaidChat
    local preview = ChatPreview() and not IsInRaid()
    -- (measured in the screen's units, kept in the frames' own: the pieces' one scale)
    local k = ns.ScreenK and ns.ScreenK() or 1
    local uiL, uiH = (UIParent:GetLeft() or 0) / k, UIParent:GetHeight() / k
    if RCh and ((RCh.IsActive and RCh.IsActive()) or preview) then
        local l, r, t, b = RCh.Area(true)
        if l then l, r, t, b = l / k, r / k, t / k, b / k end
        -- the preview shows the party row along the top as well: the raid
        -- grid goes under it
        if preview and ns.partyChatRow and l and ns.db.party then
            -- (the row as tall as its slots really are: Kit.lua's ns.GroupBox)
            local ph = ns.db.party.height or 0
            if ns.GroupBox then ph = select(2, ns.GroupBox("party", ns.db.party)) or ph end
            t = t - ph - 6
        end
        if l and r - l > 40 and t - b > 40 then
            local cols = math.max(1, math.min(8, cfg.maxColumns or 8))
            local cs = cfg.columnSpacing or 0
            local sp = cfg.spacing or 0
            local w = (r - l - (cols - 1) * cs) / cols
            local rows = math.ceil(8 / cols)
            local h = ((t - b + cs) / rows - cs - 4 * sp) / 5
            if w >= 20 and h >= 8 then
                if not cfg.preChatHeight then cfg.preChatHeight = cfg.height end
                cfg.height = Round2(h)
                cfg.width = Round2(w)
                cfg.point = "TOPLEFT"
                cfg.x = Round2(l - uiL)
                cfg.y = Round2(t - uiH)
                local c = ns.frames and ns.frames.raid
                if c then
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", UIParent, "TOPLEFT", cfg.x, cfg.y)
                    if c.LeanRestyle then c:LeanRestyle() end
                end
                if ns.UpdateMocks then ns.UpdateMocks() end
                return true
            end
        end
    elseif cfg.preChatHeight then
        cfg.height = cfg.preChatHeight
        cfg.preChatHeight = nil
    end
    local cf = _G.ChatFrame1
    local panel = cf and (cf._zui_chatbg or cf)
    if not (panel and panel:GetLeft() and panel:GetRight() and panel:GetTop()) then return false end
    local left  = ToUIParent(panel, panel:GetLeft()) / k
    local right = ToUIParent(panel, panel:GetRight()) / k
    local top   = ToUIParent(panel, panel:GetTop()) / k
    -- the chat's tab row stands on the panel's top edge (ZacUI's strip
    -- behind the tabs, Blizzard's own tabs): the raid sits above it, or
    -- its bottom row covers the tabs. The strip is hidden until the mouse
    -- is over the chat, so it counts from its height, not its rect.
    local head = _G.ZacUIChatHead
    if head and head.GetNumPoints and head:GetNumPoints() > 0 and (head:GetHeight() or 0) > 0 then
        local t = top - ToUIParent(head, 1) / k + ToUIParent(head, head:GetHeight()) / k
        if t > top then top = t end
    end
    local tab = _G.ChatFrame1Tab
    if tab and tab:IsShown() and tab:GetTop() then
        local t = ToUIParent(tab, tab:GetTop()) / k
        if t > top and t - top < 60 / k then top = t end
    end
    local cols = math.max(1, math.min(8, cfg.maxColumns or 8))
    local cs = cfg.columnSpacing or 0
    local w = (right - left - (cols - 1) * cs) / cols
    if w < 20 then return false end
    local rows = math.ceil(8 / cols)
    local blockH = 5 * cfg.height + 4 * (cfg.spacing or 0) + cs
    local totalH = rows * blockH - cs
    local gap = cfg.fitGap or 4
    local uiTop = uiH
    cfg.point = "TOPLEFT"
    cfg.x = Round2(left - uiL)
    cfg.y = Round2(top + gap + totalH - uiTop)
    cfg.width = Round2(w)
    local c = ns.frames and ns.frames.raid
    if c then
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", UIParent, "TOPLEFT", cfg.x, cfg.y)
        if c.LeanRestyle then c:LeanRestyle() end
    end
    if ns.UpdateMocks then ns.UpdateMocks() end
    return true
end

-- move mode on or off: re-fit when the preview comes or goes
do
    local lastPreview
    local hk = CreateFrame("Frame")
    hk:RegisterEvent("PLAYER_LOGIN")
    hk:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        if type(ns.UpdateMocks) ~= "function" then return end
        hooksecurefunc(ns, "UpdateMocks", function()
            local p = ChatPreview()
            if p ~= lastPreview then
                lastPreview = p
                C_Timer.After(0, function() pcall(ns.FitRaidToChat) end)
            end
        end)
    end)
end

local fitter = CreateFrame("Frame")
fitter:RegisterEvent("PLAYER_ENTERING_WORLD")
fitter:RegisterEvent("PLAYER_REGEN_ENABLED")
fitter:RegisterEvent("UI_SCALE_CHANGED")
fitter:RegisterEvent("DISPLAY_SIZE_CHANGED")
fitter:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if not fitPending then return end
        fitPending = false
    end
    -- the chat window and ZacUI's panel settle a beat after login; a fit
    -- that found no room yet (the box not measured, raid chat not up) is
    -- tried twice more, so a slow load does not leave the frames at
    -- their raw spot (2026-10-26)
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(2, function()
            if ns.FitRaidToChat() then return end
            C_Timer.After(2, function()
                if ns.FitRaidToChat() then return end
                C_Timer.After(3, ns.FitRaidToChat)
            end)
        end)
    else
        C_Timer.After(0.2, ns.FitRaidToChat)
    end
end)
-- Blizzard saves the chat window's place whenever it is moved or resized.
if FCF_SavePositionAndDimensions then
    hooksecurefunc("FCF_SavePositionAndDimensions", function(chatFrame)
        if chatFrame == _G.ChatFrame1 then C_Timer.After(0.1, ns.FitRaidToChat) end
    end)
end
