-- HUD_Priest - the Priest HUD: native port of a Priest UI
-- WeakAura pack (a different author), re-expressed in the Warrior/Paladin
-- HUD framework: the WA's per-spec bars become one cooldown grid with
-- per-icon toggles, plus target debuffs (own only), reminders, and
-- mana / five-second-rule / wand bars.
-- 2026-11-09: on the per-spec presets (Class HUD v2's shape and storage,
-- HUD_V2_Sources / HUD_V2_Specs): Discipline / Holy / Shadow each start as
-- a strong player of that spec sets the HUD up, per game version (Classic
-- Era, TBC, WoW Forever); a self-buff row and the trinkets joined; every
-- entry is a tick. A save that was already in use keeps exactly what it
-- showed (frozen once, see Freeze below). The file stays hand-written:
-- its store's shape, its anchors and PR.LIVE are read elsewhere
-- (HUD_PreviewDrag, ZacLayout), so they are as they were.
-- Part of ZacUI; load order is set by the TOC.
-- Perf rules: events set flags/timestamps only; scans in the 0.2s core
-- ticker; countdown texts on the 0.1s text ticker.
local ADDON_NAME = ...
-- Zacui_HUD is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end
if not ns.HUD then return end   -- (the part stands down on this game version: HUD_Shared, Core_Flavor)
if ns.HUD.RETAIL then return end   -- (Retail: its own class HUD, HUD_Retail.lua; this Classic one never loads there)

-- a value WoW Forever hands back hidden (a secret value: no maths on it)
local function Hidden(v) return ns.IsSecret ~= nil and ns.IsSecret(v) or false end
local HUD = ns.HUD
local UI = ns.UI
local Print = ns.Print

ns.PriestHUD = ns.PriestHUD or {}
local PR = ns.PriestHUD

-- API compat shims come from HUD_Shared.
local GetSpellInfo       = HUD.GetSpellInfo
local CompatUnitAura     = HUD.UnitAura
local GetSpellCooldown_C = HUD.GetSpellCooldown
local IsUsableSpell_C    = HUD.IsUsableSpell
local IsSpellInRange_C   = HUD.IsSpellInRange
local GetSpellTexture_C  = HUD.GetSpellTexture
local GetItemCount_C     = HUD.GetItemCount

-- Storage: ZacUIDB.hud.priest
local DEFAULTS = {
    enabled = false,
    mainRow = {
        x = 0, y = -208, scale = 1,
        rows = {
            { limit = 7, w = 30, h = 30 },
            { limit = 9, w = 25, h = 25 },
            { limit = 8, w = 25, h = 25 },
        },
        rowCount = 2, fit = "shrink", growUp = false,   -- (HUD.GridPlan)
        spacing = 4,
        hidden = {},
        potionChoice = 1,
    },
    debuffRow = {
        enabled = true,
        x = 0, y = -120, iconSize = 26, spacing = 4,
        hidden = {},
    },
    -- the self-buff row (2026-11-09; the class HUDs' auraRow). Its spot is
    -- not a default of its own: it is the grid's, raised (SeatBuffRow)
    auraRow = {
        enabled = true,
        iconSize = 25, spacing = 4,
        hidden = {},
    },
    -- (shadowform has no default here: nil follows the spec - on for
    -- Shadow, off otherwise, as it always was; a tick is yours)
    reminders = {
        enabled = true,
        x = 0, y = 150, iconSize = 40, spacing = 6,
        innerFire = true, fort = true, spirit = true,
        candles = true,
    },
    resources = {
        manaBar = true,
        fsrBar  = true,
        wandBar = true,
        mana = { x = 0, y = -183, w = 300, h = 8 },
        wand = { x = 0, y = -196, w = 300, h = 8 },
    },
}

-- (PR.Store is further down, after the lists the freeze reads)

-- Static data (from the decoded WA)
local SPELL_IDS = {
    pws          = 17,    innerFocus  = 14751, fade         = 586,
    psychicScream = 8122, mindBlast   = 8092,  silence      = 15487,
    vampiric     = 15286, devouring   = 2944,  desperate    = 13908,
    fearWard     = 6346,  feedback    = 13896, powerInfusion = 10060,
    lightwell    = 724,   shackle     = 9484,  swp          = 589,
    hexWeakness  = 9035,  innerFire   = 588,   fortitude    = 1243,
    divineSpirit = 14752, shadowform  = 15473, mindFlay     = 15407,
}

-- The game version this runs as ("era" / "tbc" / "forever"): an entry
-- with `flavors` exists only on the versions it names.
local FLAVOR = ns.Flavor and ns.Flavor() or "era"

-- Spells only some game versions have (ids: TBC from Wowhead's TBC
-- tooltips, WoW Forever from warcraft.wiki.gg's per-spell pages). Aura-only
-- keys (the buff and debuff rows read them by name) sit here too.
local FLAVOR_SPELLS = {
    era = {},
    tbc = {
        prayerOfMending = 33076, circleOfHealing = 34861, shadowfiend = 34433,
        painSuppression = 33206, swDeath = 32379, symbolOfHope = 32548,
        vampiricTouch = 34914,
    },
    forever = {
        penance = 402174, prayerOfMending = 401859, swDeath = 1309595,
    },
}
-- (every version: the debuff Shadow Weaving leaves on the target - named
-- Shadow Vulnerability on Classic Era, read by the id's own name)
SPELL_IDS.shadowWeaving = 15258
for key, id in pairs(FLAVOR_SPELLS[FLAVOR] or {}) do SPELL_IDS[key] = id end

local function ForFlavor(list)
    local out = {}
    for _, e in ipairs(list) do
        if not e.flavors or e.flavors[FLAVOR] then out[#out + 1] = e end
    end
    return out
end

-- Target debuff row (WA "Priest - Debuffs", own debuffs only). The first
-- six are the row as it always was; `new` entries came with the spec
-- presets (off in the class baseline; their icons are made when first on).
local DEBUFF_ALL = {
    { key = "swp",          id = 589,   label = "Shadow Word: Pain" },
    { key = "hexWeakness",  id = 9035,  label = "Hex of Weakness" },
    { key = "devouring",    id = 2944,  label = "Devouring Plague" },
    { key = "psychicScream", id = 8122, label = "Psychic Scream" },
    { key = "vampiric",     id = 15286, label = "Vampiric Embrace" },
    { key = "shackle",      id = 9484,  label = "Shackle Undead" },
    { key = "shadowWeaving", id = 15258, label = "Shadow Weaving (stacks)", new = true, stacks = true },
    { key = "vampiricTouch", id = 34914, label = "Vampiric Touch", new = true, flavors = { tbc = true } },
}
local DEBUFF_DEFS = ForFlavor(DEBUFF_ALL)

-- Self-buff row (2026-11-09): your own buffs by the id's name; `harmful`
-- reads your debuffs instead (Weakened Soul after your own shield).
local BUFF_ALL = {
    { key = "innerFocus",     id = 14751, label = "Inner Focus", new = true },
    { key = "powerInfusion",  id = 10060, label = "Power Infusion", new = true },
    { key = "painSuppression", id = 33206, label = "Pain Suppression", new = true, flavors = { tbc = true } },
    { key = "weakenedSoul",   id = 6788,  label = "Weakened Soul", new = true, harmful = true },
    { key = "surgeOfLight",   id = 33151, label = "Surge of Light", new = true, flavors = { tbc = true } },
    { key = "clearcasting",   id = 34754, label = "Clearcasting (Holy Concentration)", new = true, flavors = { tbc = true } },
    { key = "spiritTap",      id = 15271, label = "Spirit Tap", new = true },
    { key = "zhc",            id = 24659, label = "Zandalarian Hero Charm", new = true, flavors = { era = true, forever = true } },
}
local BUFF_DEFS = ForFlavor(BUFF_ALL)
PR.DebuffList, PR.BuffList, PR.Flavor = DEBUFF_DEFS, BUFF_DEFS, FLAVOR

-- Grenade priority (WA Engi Nade custom list)
local NADE_LIST = {
    { id = 18641, icon = 133714 }, -- Dense Dynamite
    { id = 15993, icon = 133716 }, -- Thorium Grenade
    { id = 4390,  icon = 133716 }, -- Iron Grenade
    { id = 10507, icon = 133714 }, -- Solid Dynamite
}
local SAPPER_ID = 10646
local CANDLE_LOW  = 17028          -- Holy Candle
local CANDLE_HIGH = 17029          -- Sacred Candle
local SHOOT_ID = 5019              -- wand Shoot

-- One spell id per race; only the id matching the player's own race
-- resolves a name, so ResolveSpells' first hit is the only hit.
-- (28880 Gift of the Naaru, 28730 Arcane Torrent: the TBC races)
local RACIAL_IDS = { 20594, 20589, 20600, 20580, 7744, 20554, 28880, 28730 }

local RED_OOR = { 1, 0.2431, 0.2275 }
local GOLD_COUNT = { 1, 0.82, 0, 1 }
local MANA_BLUE = { 0, 0.44, 0.87 }
local FSR_RED   = { 1, 0, 0 }               -- WA five-second-rule color
local WAND_CYAN = { 0.7373, 1, 0.9765 }     -- WA wand bar color

local HUD_STRATA = "MEDIUM"

-- Live state
PR.State = {
    isPriest  = false,
    inCombat  = false,
    spells    = {},
    cds       = {},
    usable    = {},
    inRange   = {},
    buffs     = {},        -- player HELPFUL by lower(name)
    targetDebuffs = {},    -- MY debuffs on target by lower(name)
    targetAttackable = false,
    fsr       = { start = 0, duration = 0 },  -- five-second rule / tick
    wand      = { start = 0, duration = 0, active = false },
    items     = {},
    racial    = nil,
    candles   = 0,
    auraNames = {}, auraIcons = {},   -- the buff row's entries by key
    selfDebuffs = {},                 -- player HARMFUL by lower(name), read only while the buff row asks
    trinkets  = {},                   -- [13] / [14] = { texture, start, duration }, read only while a trinket icon is on
}
local S = PR.State

local dirty = { auras = true, targetAuras = true, bags = true, spells = true }
local playerGUID = nil

-- Resolution + scans
local WH = ns.WarriorHUD

local function ResolveSpells()
    for key, id in pairs(SPELL_IDS) do
        local name = GetSpellInfo and GetSpellInfo(id) or nil
        local known, icon = false, nil
        if name then
            local n2, _, tex = GetSpellInfo(name)
            known = n2 ~= nil
            icon = tex or (GetSpellTexture_C and GetSpellTexture_C(id))
        end
        S.spells[key] = { name = name, known = known, icon = icon }
    end
    for _, e in ipairs(BUFF_DEFS) do
        local name, _, icon = GetSpellInfo and GetSpellInfo(e.id)
        S.auraNames[e.key], S.auraIcons[e.key] = name, icon
    end
    S.racial = nil
    for _, id in ipairs(RACIAL_IDS) do
        local name = GetSpellInfo and GetSpellInfo(id) or nil
        if name then
            local n2, _, tex = GetSpellInfo(name)
            if n2 then
                S.racial = { name = name, icon = tex }
                break
            end
        end
    end
end

-- The entry for an aura name is kept between scans and its fields
-- rewritten (first application wins, as before); a scan runs up to five
-- times a second in a fight and used to make a fresh table per aura.
-- Entries not seen this pass are dropped afterwards, so a reader finds
-- exactly what a rebuilt table would hold.
local scanPass = 0
local function PutAura(out, lname, pass, name, icon, count, duration, expirationTime, hidden)
    local e = out[lname]
    if e and e.pass == pass then return end
    if not e then
        e = {}
        out[lname] = e
    end
    e.pass = pass
    e.name, e.icon, e.count, e.duration, e.expirationTime = name, icon, count, duration, expirationTime
    -- (WoW Forever: the game's aura table when its icon or timer is
    -- hidden - the row shows those straight from it)
    e.hidden = hidden
end
local function DropUnseen(out, pass)
    for lname, e in pairs(out) do
        if e.pass ~= pass then out[lname] = nil end
    end
end

-- the player's buffs come from ZacUI's shared read (ns.PlayerAuras)
local function ScanPlayerBuffs()
    scanPass = scanPass + 1
    local pass = scanPass
    local list = ns.PlayerAuras.Buffs()
    for i = 1, #list do
        local a = list[i]
        if a.name then
            PutAura(S.buffs, a.name:lower(), pass, a.name, a.icon, a.count, a.duration, a.expirationTime)
        end
    end
    DropUnseen(S.buffs, pass)
    -- your own debuffs, only while a buff row entry reads them
    if PR.wantSelfDebuffs then
        local dl = ns.PlayerAuras.Debuffs()
        for i = 1, #dl do
            local a = dl[i]
            if a.name then
                PutAura(S.selfDebuffs, a.name:lower(), pass, a.name, a.icon, a.count, a.duration, a.expirationTime)
            end
        end
        DropUnseen(S.selfDebuffs, pass)
    end
end

local function ScanTargetDebuffs()
    scanPass = scanPass + 1
    local pass = scanPass
    if HUD.HIDDEN_AURAS then
        -- WoW Forever: hidden details shown as they are; debuffs whose
        -- very names are hidden go to S.targetHidden (see the row)
        local extra = S.targetHidden
        if not extra then extra = {} S.targetHidden = extra end
        wipe(extra)
        if UnitExists("target") then
            HUD.EachMyTargetDebuff(function(name, a)
                if not name then
                    extra[#extra + 1] = a
                elseif ns.AuraFieldsHidden(a) then
                    PutAura(S.targetDebuffs, name:lower(), pass, name, a.icon, nil, nil, nil, a)
                else
                    PutAura(S.targetDebuffs, name:lower(), pass, name, a.icon, a.applications, a.duration, a.expirationTime)
                end
            end)
        end
        DropUnseen(S.targetDebuffs, pass)
        return
    end
    if UnitExists("target") then
        for i = 1, 40 do
            local name, icon, count, _, duration, expirationTime, source =
                CompatUnitAura("target", i, "HARMFUL")
            if not name then break end
            if source == "player" then
                PutAura(S.targetDebuffs, name:lower(), pass, name, icon, count, duration, expirationTime)
            end
        end
    end
    DropUnseen(S.targetDebuffs, pass)
end

local function ScanItems()
    wipe(S.items)
    local lists = { NADE_LIST }
    if WH and WH.POTION_LIST then lists[#lists + 1] = WH.POTION_LIST end
    for _, list in ipairs(lists) do
        for _, e in ipairs(list) do
            if S.items[e.id] == nil and GetItemCount_C then
                S.items[e.id] = GetItemCount_C(e.id) or 0
            end
        end
    end
    if GetItemCount_C then
        S.items[SAPPER_ID] = GetItemCount_C(SAPPER_ID) or 0
        S.candles = (GetItemCount_C(CANDLE_HIGH) or 0) + (GetItemCount_C(CANDLE_LOW) or 0)
    end
end

-- First item in the list with count > 0 wins; list order is priority.
local function FirstAvailable(list)
    for _, e in ipairs(list) do
        if (S.items[e.id] or 0) > 0 then return e, S.items[e.id] end
    end
    return nil, 0
end

-- GetItemCooldown is retail-only; Classic Era reads item cooldowns by
-- bag/slot. Shared cached tracker (same idea as the Warrior HUD core's
-- ScanBags cache): slots are found once and reused every tick, and the
-- cache is invalidated on BAG_UPDATE_DELAYED instead of re-scanning all
-- bags per icon per tick.
local itemCD = HUD.NewItemCDTracker()
local FindItemCooldown = itemCD.Get

-- Classic's GCD is ~1.5s; the small margin excludes pure-GCD cooldowns
-- from the desat/swipe/text logic below.
local GCD_MAX = 1.51

local function UpdateSpellSnapshot()
    for key, sp in pairs(S.spells) do
        if sp.known and sp.name then
            local start, duration, _, _, durObj = GetSpellCooldown_C(sp.name)
            start, duration = start or 0, duration or 0
            local cd = S.cds[key]
            if not cd then cd = {} S.cds[key] = cd end
            cd.start, cd.duration = start, duration
            cd.durObj = durObj   -- (WoW Forever: a hidden cooldown's swipe)
            cd.real = duration > GCD_MAX
            local us = S.usable[key]
            if not us then us = {} S.usable[key] = us end
            if IsUsableSpell_C then
                local usable, noPower = IsUsableSpell_C(sp.name)
                us.usable, us.noPower = usable and true or false, noPower and true or false
            else
                us.usable, us.noPower = true, false
            end
            if S.targetAttackable and IsSpellInRange_C then
                S.inRange[key] = IsSpellInRange_C(sp.name, "target")
            else
                S.inRange[key] = nil
            end
        end
    end
end

local function UpdateMisc()
    S.targetAttackable = (UnitExists("target") and UnitCanAttack("player", "target")
        and not UnitIsDeadOrGhost("target")) and true or false
    -- the equipped trinkets, only while a trinket icon is on the grid
    if PR.wantTrinkets then
        for slotIdx = 13, 14 do
            local t = S.trinkets[slotIdx]
            if not t then t = {} S.trinkets[slotIdx] = t end
            t.texture = GetInventoryItemTexture and GetInventoryItemTexture("player", slotIdx) or nil
            if GetInventoryItemCooldown then
                local start, duration = HUD.PlainCD(GetInventoryItemCooldown("player", slotIdx))
                t.start, t.duration = start or 0, duration or 0
            else
                t.start, t.duration = 0, 0
            end
        end
    end
end

-- Events: five-second rule + wand (timestamp writes only)
local lastMana = 0
local fsrCastAt = -10

local function OnManaEvent(event, spellId)
    local cur = UnitPower("player", 0) or 0
    -- hidden (WoW Forever): the five-second-rule reading sits out
    if Hidden(cur) then cur = nil end
    if not cur and event == "UNIT_POWER_FREQUENT" then lastMana = nil return end
    if event == "UNIT_POWER_FREQUENT" then
        local mx = UnitPowerMax("player", 0)
        if Hidden(mx) then mx = nil end
        if cur >= (mx or 0) then
            lastMana = cur
            return
        end
        -- Regen ticks only after the 5s rule, not while hardcasting (same rule as the paladin bar).
        if lastMana and cur > lastMana and GetTime() >= fsrCastAt + 5
            and not (UnitCastingInfo and UnitCastingInfo("player")) then
            S.fsr.start, S.fsr.duration = GetTime(), 2
        end
        lastMana = cur
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- Wand tracking (Shoot restarts the swing bar at ranged speed)
        if spellId == SHOOT_ID then
            local speed = UnitRangedDamage and UnitRangedDamage("player") or 0
            if Hidden(speed) then speed = nil end
            if S.wand.active and speed and speed > 0 then
                S.wand.start, S.wand.duration = GetTime(), speed
            end
        end
        if cur and lastMana and cur < lastMana then
            S.fsr.start, S.fsr.duration = GetTime(), 5
            fsrCastAt = GetTime()
        end
        lastMana = cur
    end
end

-- Display: anchors. Each anchor sits centred on an UNSCALED holder; the
-- holder is what ZacUI's mover registry positions, so a scaled anchor
-- still reports plain UIParent offsets when dragged.
local W

local holders = {}
-- the pieces a visibility rule can be given (the rule is saved under the anchor's key)
PR.VIS_PIECES = {
    { text = "Cooldown grid", value = "Main" }, { text = "Active buffs", value = "AuraRow" },
    { text = "Target debuffs", value = "Debuffs" }, { text = "Reminders", value = "Reminders" },
    { text = "Mana and five-second rule", value = "Mana" }, { text = "Wand bar", value = "Wand" },
    { text = "Cast bar", value = "CastBar" },
}
PR.VIS_NAME, PR.VisFrames = {}, {}
for _, piece in ipairs(PR.VIS_PIECES) do PR.VIS_NAME[piece.value] = piece.text end
local function MakeAnchor(key, w, h)
    local holder = CreateFrame("Frame", "ZacUIHUD_Priest_" .. key .. "_Holder", UIParent)
    holder:SetSize(w or 26, h or 26)
    holder:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    local f = CreateFrame("Frame", "ZacUIHUD_Priest_" .. key, holder)
    f:SetSize(w or 26, h or 26)
    f:SetFrameStrata(HUD_STRATA)
    f:SetPoint("CENTER", holder, "CENTER", 0, 0)
    holders[key] = holder
    -- when this piece shows (General > "When each piece shows"; nothing saved = never touched)
    if PR.VIS_NAME[key] and HUD.VisibilityRegister then
        PR.VisFrames[key] = f
        HUD.VisibilityRegister(f, function() return PR.Store and PR.Store() end, key, function() return PR.preview end)
    end
    return f
end

-- The colours the HUD draws with, as settings (Look tab); the defaults
-- are the WeakAura's.
local COLOR_DEFAULTS = {
    oor = HUD.RGBA(RED_OOR), count = HUD.RGBA(GOLD_COUNT),
    timer = { r = 1, g = 1, b = 1, a = 1 }, barText = { r = 1, g = 1, b = 1, a = 1 },
    mana = HUD.RGBA(MANA_BLUE), fsr = HUD.RGBA(FSR_RED), wand = HUD.RGBA(WAND_CYAN),
}
DEFAULTS.colors = COLOR_DEFAULTS

-- A VIEW is one drawn copy of the HUD: its anchors, icons, bars and the
-- state it draws from. LIVE is the one on screen; the settings preview
-- makes another on its canvas (V.sample) from made-up state, through the
-- very same Build / Refresh functions below.
local function NewView(state)
    return {
        S = state,
        memo = { main = {}, debuff = {}, remind = {}, buff = {} },
        mainIcons = {}, mainActive = {}, debuffIcons = {}, debuffActive = {}, remindIcons = {},
        buffIcons = {}, buffActive = {},
    }
end
local LIVE = NewView(S)
PR.LIVE = LIVE

-- The named anchor frames exist only for priests: on any other class
-- nothing in this file ever shows, so creating them would just park
-- named frames in the frame census forever.
local IS_PRIEST = select(2, UnitClass("player")) == "PRIEST"
if IS_PRIEST then
    LIVE.Main      = MakeAnchor("Main", 30, 30)
    LIVE.Debuffs   = MakeAnchor("Debuffs", 26, 26)
    LIVE.Reminders = MakeAnchor("Reminders", 40, 40)
    LIVE.Mana      = MakeAnchor("Mana", 300, 8)
    LIVE.Wand      = MakeAnchor("Wand", 300, 8)
    -- Invisible handle: dragging it in the UI mover moves the WHOLE HUD.
    LIVE.GroupHandle = MakeAnchor("GroupHandle", 170, 24)
end

local function ApplyAnchorPositions()
    if not LIVE.Main then return end      -- non-priest: no anchors exist
    local cfg = PR.Store()
    if not cfg then return end
    HUD.PlaceAnchor("prMainRow", holders.Main, cfg.mainRow)
    HUD.PlaceAnchor("prDebuffs", holders.Debuffs, cfg.debuffRow)
    HUD.PlaceAnchor("prReminders", holders.Reminders, cfg.reminders)
    HUD.PlaceAnchor("prMana", holders.Mana, cfg.resources.mana)
    HUD.PlaceAnchor("prWand", holders.Wand, cfg.resources.wand)
    if holders.AuraRow then HUD.PlaceAnchor("prAuraRow", holders.AuraRow, cfg.auraRow) end
    if cfg.group then HUD.PlaceAnchor("prGroup", holders.GroupHandle, cfg.group) end
    LIVE.Main:SetScale(cfg.mainRow.scale or 1)
    -- (2026-11-19: every piece has a scale now; nothing saved = 100 %)
    LIVE.Debuffs:SetScale(tonumber(cfg.debuffRow.scale) or 1)
    LIVE.Reminders:SetScale(tonumber(cfg.reminders.scale) or 1)
    LIVE.Mana:SetScale(tonumber(cfg.resources.mana.scale) or 1)
    LIVE.Wand:SetScale(tonumber(cfg.resources.wand.scale) or 1)
    if LIVE.Buffs and holders.AuraRow then LIVE.Buffs:SetScale(tonumber(cfg.auraRow.scale) or 1) end
end
-- a piece's scale setting as its mover's own size (Edit Mode)
-- (and its other sizes - the Look tab's own settings, ranges and call
-- after a change - as rows under the picked box)
local function PieceEntry(label, lo, hi, step, def, get, key, sizesOnly)
    return { label = label, unit = "px", min = lo, max = hi, step = step, fine = 1, def = def,
        get = function()
            local c = PR.Store()
            local t = c and get(c)
            return (type(t) == "table" and tonumber(t[key])) or def
        end,
        set = function(v)
            local c = PR.Store()
            local t = c and get(c)
            if type(t) ~= "table" then return end
            t[key] = v
            local D = PR.Display
            if not D then return end
            if sizesOnly and D.ApplySizes then D:ApplySizes() elseif D.Refresh then D:Refresh() end
        end }
end
local PIECE_SIZES = {
    Main = function()
        -- (a size for each row the grid has)
        local list = {}
        local cfg = PR.Store()
        for ri = 1, HUD.GridRowCount(cfg and cfg.mainRow) do
            local def = (ri == 1) and 30 or 25
            list[#list + 1] = { label = "Row " .. ri .. " icons", unit = "px", min = 16, max = 48, step = 1, fine = 1, def = def,
                get = function() local c = PR.Store() return (c and c.mainRow.rows[ri].w) or def end,
                set = function(v)
                    local c = PR.Store()
                    if not c then return end
                    local r = c.mainRow.rows[ri]
                    r.w, r.h = v, v
                    if PR.Display and PR.Display.Refresh then PR.Display:Refresh() end
                end }
        end
        list[#list + 1] = PieceEntry("Spacing", 0, 12, 1, 4, function(c) return c.mainRow end, "spacing")
        return list
    end,
    Debuffs = function() return {
        PieceEntry("Icon size", 16, 48, 1, 26, function(c) return c.debuffRow end, "iconSize"),
        PieceEntry("Spacing", 0, 12, 1, 4, function(c) return c.debuffRow end, "spacing") } end,
    AuraRow = function() return {
        PieceEntry("Icon size", 14, 48, 1, 25, function(c) return c.auraRow end, "iconSize"),
        PieceEntry("Spacing", 0, 12, 1, 4, function(c) return c.auraRow end, "spacing") } end,
    Reminders = function() return {
        PieceEntry("Icon size", 20, 64, 1, 40, function(c) return c.reminders end, "iconSize"),
        PieceEntry("Spacing", 0, 16, 1, 6, function(c) return c.reminders end, "spacing") } end,
    Mana = function() return {
        PieceEntry("Width", 100, 500, 10, 300, function(c) return c.resources.mana end, "w", true),
        PieceEntry("Height", 4, 20, 1, 8, function(c) return c.resources.mana end, "h", true) } end,
    Wand = function() return {
        PieceEntry("Width", 100, 500, 10, 300, function(c) return c.resources.wand end, "w", true),
        PieceEntry("Height", 4, 20, 1, 8, function(c) return c.resources.wand end, "h", true) } end,
}
local function PieceScaleOpt(get, piece)
    return { scale = HUD.ScaleOpt(function() local c = PR.Store() return c and get(c) end, "scale",
        function() ApplyAnchorPositions() end), sizes = piece and PIECE_SIZES[piece] or nil }
end

-- The "move all" handle's members; the buff row joins when it is made.
local groupMembers = {}
local moversDone = false
local function RegisterBuffMover(cfg)
    if not holders.AuraRow or holders.AuraRow._prMover then return end
    holders.AuraRow._prMover = true
    HUD.RegisterMover("prAuraRow", "Priest HUD Active Buffs", holders.AuraRow, cfg.auraRow,
        PieceScaleOpt(function(c) return c.auraRow end, "AuraRow"))
    groupMembers[#groupMembers + 1] = { key = "prAuraRow", holder = holders.AuraRow }
end

-- The buff row's anchor exists only once the row has something to show
-- (a save frozen as it was never makes it): the live one a named holder
-- with its own mover, a sample's a plain frame on the canvas.
local function EnsureBuffAnchor(V)
    if V.Buffs then return V.Buffs end
    if V.sample then
        V.Buffs = HUD.SampleAnchor(V.canvas, 25, 25)
    elseif V == LIVE and LIVE.Main then
        V.Buffs = MakeAnchor("AuraRow", 25, 25)
        local cfg = PR.Store()
        if cfg then
            HUD.PlaceAnchor("prAuraRow", holders.AuraRow, cfg.auraRow)
            V.Buffs:SetScale(tonumber(cfg.auraRow.scale) or 1)
            if moversDone then RegisterBuffMover(cfg) end
        end
    end
    return V.Buffs
end

-- The cast bar (HUD.CastBar, Shared\HUD_CastBar.lua; 2026-11-18): off
-- until turned on. Its anchor exists only once it is on - the live one a
-- named holder with its own mover, a sample's a plain frame on the canvas.
-- Settings: cfg.castbar (the bar's own table, nil while nothing is set).
local CAST_POS = { x = 0, y = -370 }       -- where its mover starts (never written)
local function CastCfg(cfg, create)
    local c = cfg and cfg.castbar
    if type(c) ~= "table" then
        if not (create and cfg) then return nil end
        c = {}
        cfg.castbar = c
    end
    return c
end
local function CastBarOn(cfg)
    local c = CastCfg(cfg)
    return (c and c.enabled) and true or false
end
local function RegisterCastMover()
    if not holders.CastBar or holders.CastBar._prMover then return end
    holders.CastBar._prMover = true
    HUD.RegisterMover("prCastBar", "Priest HUD Cast Bar", holders.CastBar, CAST_POS)
    groupMembers[#groupMembers + 1] = { key = "prCastBar", holder = holders.CastBar }
end
local function EnsureCastBar(V)
    if V.castBar then return V.castBar end
    local CB = HUD.CastBar
    if not CB then return nil end
    local w, h = CB.Size(CastCfg(PR.Store()))
    if V.sample then
        V.CastBar = HUD.SampleAnchor(V.canvas, w, h)
    elseif V == LIVE and LIVE.Main then
        V.CastBar = MakeAnchor("CastBar", w, h)
        HUD.PlaceAnchor("prCastBar", holders.CastBar, CAST_POS)
        if moversDone then RegisterCastMover() end
    else
        return nil
    end
    V.castBar = CB.New({
        anchor = V.CastBar,
        settings = function() return CastCfg(PR.Store()) end,
        sample = V.sample,
        -- the preview's made-up cast: Mind Blast
        sampleSpell = function()
            local sp = V.S.spells.mindBlast
            if sp then return sp.name, sp.icon end
        end,
    })
    return V.castBar
end

local function RegisterMovers()
    -- No priest mover entries cluttering move mode on other classes.
    local _, playerClass = UnitClass("player")
    if playerClass ~= "PRIEST" then return end
    local cfg = PR.Store()
    if not cfg then
        C_Timer.After(1, RegisterMovers)   -- saved vars not ready yet
        return
    end
    HUD.RegisterMover("prMainRow", "Priest HUD Cooldown Grid", holders.Main, cfg.mainRow,
        PieceScaleOpt(function(c) return c.mainRow end, "Main"))
    HUD.RegisterMover("prDebuffs", "Priest HUD Target Debuffs", holders.Debuffs, cfg.debuffRow,
        PieceScaleOpt(function(c) return c.debuffRow end, "Debuffs"))
    HUD.RegisterMover("prReminders", "Priest HUD Reminders", holders.Reminders, cfg.reminders,
        PieceScaleOpt(function(c) return c.reminders end, "Reminders"))
    HUD.RegisterMover("prMana", "Priest HUD Mana + FSR", holders.Mana, cfg.resources.mana,
        PieceScaleOpt(function(c) return c.resources and c.resources.mana end, "Mana"))
    HUD.RegisterMover("prWand", "Priest HUD Wand Bar", holders.Wand, cfg.resources.wand,
        PieceScaleOpt(function(c) return c.resources and c.resources.wand end, "Wand"))

    -- Whole-HUD mover: dragging the handle shifts every member anchor by
    -- the same delta (HUD_Shared carries the delta to the members).
    cfg.group = cfg.group or { x = (cfg.mainRow.x or 0),
                               y = (cfg.mainRow.y or -208) + 50 }
    HUD.PlaceAnchor("prGroup", holders.GroupHandle, cfg.group)
    for _, m in ipairs({
        { key = "prMainRow",   holder = holders.Main },
        { key = "prDebuffs",   holder = holders.Debuffs },
        { key = "prReminders", holder = holders.Reminders },
        { key = "prMana",      holder = holders.Mana },
        { key = "prWand",      holder = holders.Wand },
    }) do groupMembers[#groupMembers + 1] = m end
    HUD.RegisterGroup("prGroup", "Priest HUD: move all", holders.GroupHandle, cfg.group, groupMembers)
    moversDone = true
    RegisterBuffMover(cfg)
    RegisterCastMover()
    HUD.Debug("PriestHUD anchors registered with the mover registry")
end
C_Timer.After(2, function()
    ApplyAnchorPositions()
    RegisterMovers()
end)

-- Main grid definitions
-- Order here matches the WA's child order, which sets fill order in the grid.
local MAIN_DEFS = {
    { key = "pws",          kind = "spell", spell = "pws",          label = "Power Word: Shield" },
    { key = "innerFocus",   kind = "spell", spell = "innerFocus",   label = "Inner Focus", noRange = true },
    { key = "fade",         kind = "spell", spell = "fade",         label = "Fade", noRange = true },
    { key = "psychicScream", kind = "spell", spell = "psychicScream", label = "Psychic Scream", noRange = true },
    { key = "mindBlast",    kind = "spell", spell = "mindBlast",    label = "Mind Blast" },
    { key = "silence",      kind = "spell", spell = "silence",      label = "Silence" },
    { key = "vampiric",     kind = "spell", spell = "vampiric",     label = "Vampiric Embrace" },
    { key = "devouring",    kind = "spell", spell = "devouring",    label = "Devouring Plague" },
    { key = "desperate",    kind = "spell", spell = "desperate",    label = "Desperate Prayer", noRange = true },
    { key = "fearWard",     kind = "spell", spell = "fearWard",     label = "Fear Ward" },
    { key = "feedback",     kind = "spell", spell = "feedback",     label = "Feedback", noRange = true },
    { key = "powerInfusion", kind = "spell", spell = "powerInfusion", label = "Power Infusion" },
    { key = "lightwell",    kind = "spell", spell = "lightwell",    label = "Lightwell", noRange = true },
    { key = "racial",       kind = "racial", label = "Racial" },
    { key = "potion",       kind = "itemPotion", label = "Potion" },
    { key = "nade",         kind = "itemNade",   label = "Dynamite/Grenade" },
    { key = "sapper",       kind = "itemSapper", label = "Sapper" },
}
-- What came with the spec presets (2026-11-09), after the seventeen above
-- so everything that walks the list meets those first, as before. `new`:
-- off in the class baseline, its icon made the first time it is on.
local MAIN_NEW = {
    { key = "penance",         kind = "spell", spell = "penance",         label = "Penance", new = true, flavors = { forever = true } },
    { key = "prayerOfMending", kind = "spell", spell = "prayerOfMending", label = "Prayer of Mending", new = true, flavors = { tbc = true, forever = true } },
    { key = "circleOfHealing", kind = "spell", spell = "circleOfHealing", label = "Circle of Healing", new = true, flavors = { tbc = true } },
    { key = "painSuppression", kind = "spell", spell = "painSuppression", label = "Pain Suppression", new = true, flavors = { tbc = true } },
    { key = "swDeath",         kind = "spell", spell = "swDeath",         label = "Shadow Word: Death", new = true, flavors = { tbc = true, forever = true } },
    { key = "shadowfiend",     kind = "spell", spell = "shadowfiend",     label = "Shadowfiend", new = true, flavors = { tbc = true } },
    { key = "symbolOfHope",    kind = "spell", spell = "symbolOfHope",    label = "Symbol of Hope", new = true, noRange = true, flavors = { tbc = true } },
    { key = "trinket1",        kind = "trinket", slot = 13, label = "Trinket slot 1", new = true },
    { key = "trinket2",        kind = "trinket", slot = 14, label = "Trinket slot 2", new = true },
}
-- every entry of every game version (the freeze writes a tick for each)
local MAIN_ALL = {}
for _, def in ipairs(MAIN_DEFS) do MAIN_ALL[#MAIN_ALL + 1] = def end
for _, def in ipairs(MAIN_NEW) do MAIN_ALL[#MAIN_ALL + 1] = def end
for _, def in ipairs(ForFlavor(MAIN_NEW)) do MAIN_DEFS[#MAIN_DEFS + 1] = def end
PR.MainIconList = MAIN_DEFS

-- The grid's fill order: the seventeen in the order they always had, the
-- new ones among them (rotation first, then cooldowns, racial, trinkets,
-- items).

local MAIN_ORDER = {}
do
    local byKey = {}
    for _, def in ipairs(MAIN_DEFS) do byKey[def.key] = def end
    for _, key in ipairs({ "penance", "prayerOfMending", "circleOfHealing", "painSuppression",
        "pws", "innerFocus", "fade", "psychicScream", "mindBlast", "swDeath", "silence", "vampiric",
        "devouring", "shadowfiend", "desperate", "fearWard", "feedback", "powerInfusion", "lightwell",
        "symbolOfHope", "racial", "trinket1", "trinket2", "potion", "nade", "sapper" }) do
        local def = byKey[key]
        if def then
            MAIN_ORDER[#MAIN_ORDER + 1] = def
            byKey[key] = nil
        end
    end
    -- (anything the order above forgot goes last, in list order)
    for _, def in ipairs(MAIN_DEFS) do
        if byKey[def.key] then MAIN_ORDER[#MAIN_ORDER + 1] = def end
    end
end

-- ------------------------------------------------------------
-- Spec presets (the class HUDs' shape: HUD_V2_Sources' roles). Each spec's
-- default HUD - what a strong player of it presses and tracks; `show`
-- names the entries on per row (main = the grid, buffs, debuffs), the base
-- lists are Classic Era's and a spec's tbc / forever block replaces the
-- rows it names on that game. A spell the character does not know never
-- shows, so a list may name another build's talents. Sources: the audit
-- of 2026-11-09 (guide-based) and wowtbc.gg's Forever priest guides.
--   Healers lose the damage spells, the engineering items and the target
--   debuffs; they gain Inner Focus / Power Infusion / Weakened Soul on the
--   buff row. Shadow keeps Shadow Word: Pain and Shadow Weaving's stacks
--   on the target, drops Vampiric Embrace and Devouring Plague on Classic
--   Era (raid debuff slots) and gets the Shadowform reminder.
--   WoW Forever: Penance (Discipline), Prayer of Mending (Holy), Shadow
--   Word: Death and Devouring Plague for every race (Shadow). Binding Heal
--   has no cooldown and Litany of Light is passive: nothing to draw.
-- ------------------------------------------------------------
-- (2026-11-19, Zac: "for the trinket stuff on the huds i want slot 2 off by
-- default and only slot 1 showing but some people want it the other way
-- around": a spec shows Trinket slot 1; slot 2 is a tick on the page.)
local ROLE_DEFS = {
    { key = "discipline", label = "Discipline", tab = 1, show = {
          main = { "pws", "innerFocus", "powerInfusion", "fade", "desperate", "fearWard", "psychicScream",
                   "racial", "trinket1", "potion" },
          buffs = { "innerFocus", "powerInfusion", "weakenedSoul", "zhc" },
          debuffs = {} },
      tbc = { show = {
          main = { "painSuppression", "powerInfusion", "innerFocus", "shadowfiend", "pws", "prayerOfMending",
                   "fade", "desperate", "fearWard", "psychicScream", "symbolOfHope",
                   "racial", "trinket1", "potion" },
          buffs = { "innerFocus", "powerInfusion", "painSuppression", "weakenedSoul" } } },
      forever = { show = {
          main = { "penance", "powerInfusion", "innerFocus", "pws", "desperate", "fearWard", "fade",
                   "psychicScream", "racial", "trinket1", "potion" } } } },
    { key = "holy", label = "Holy", tab = 2, show = {
          main = { "pws", "innerFocus", "fade", "desperate", "fearWard", "lightwell", "psychicScream",
                   "racial", "trinket1", "potion" },
          buffs = { "innerFocus", "weakenedSoul", "zhc" },
          debuffs = {} },
      tbc = { show = {
          main = { "prayerOfMending", "circleOfHealing", "shadowfiend", "innerFocus", "pws", "fade",
                   "desperate", "fearWard", "lightwell", "psychicScream", "symbolOfHope",
                   "racial", "trinket1", "potion" },
          buffs = { "innerFocus", "surgeOfLight", "clearcasting", "weakenedSoul" } } },
      forever = { show = {
          main = { "prayerOfMending", "innerFocus", "pws", "fade", "desperate", "fearWard", "lightwell",
                   "psychicScream", "racial", "trinket1", "potion" } } } },
    { key = "shadow", label = "Shadow", tab = 3, reminders = { shadowform = true }, show = {
          main = { "mindBlast", "pws", "innerFocus", "fade", "silence", "psychicScream", "desperate", "fearWard",
                   "racial", "trinket1", "potion", "nade", "sapper" },
          buffs = { "innerFocus", "powerInfusion", "zhc" },
          debuffs = { "swp", "shadowWeaving" } },
      tbc = { show = {
          main = { "mindBlast", "swDeath", "shadowfiend", "innerFocus", "fade", "silence", "pws",
                   "psychicScream", "devouring", "desperate", "fearWard", "symbolOfHope",
                   "racial", "trinket1", "potion" },
          buffs = { "innerFocus", "powerInfusion" },
          debuffs = { "vampiricTouch", "swp", "vampiric", "shadowWeaving", "devouring" } } },
      forever = { show = {
          main = { "mindBlast", "swDeath", "devouring", "innerFocus", "pws", "fade", "silence", "psychicScream",
                   "desperate", "fearWard", "racial", "trinket1", "potion", "nade", "sapper" },
          debuffs = { "swp", "devouring", "vampiric", "shadowWeaving" } } } },
}
PR.RoleDefs = ROLE_DEFS

-- the presets for this game version: per row a set of keys
local ROLES = {}
for i, r in ipairs(ROLE_DEFS) do
    local over = type(r[FLAVOR]) == "table" and r[FLAVOR] or nil
    local rows = {}
    for row, keys in pairs(r.show or {}) do rows[row] = keys end
    if over then for row, keys in pairs(over.show or {}) do rows[row] = keys end end
    local show = {}
    for row, keys in pairs(rows) do
        local set = {}
        for _, k in ipairs(keys) do set[k] = true end
        show[row] = set
    end
    ROLES[i] = { key = r.key, label = r.label, tab = r.tab, show = show,
        reminders = (over and over.reminders) or r.reminders }
end
PR.Roles = ROLES
local ROLE_HOLDER = { roles = ROLES }   -- (the shape HUD.V2.GuessRole reads)

local function RoleByKey(key)
    for _, r in ipairs(ROLES) do if r.key == key then return r end end
    return nil
end

-- The spec the talents point at (HUD_V2_Sources reads them: the tree with
-- most points; WoW Forever: the trait group with most ranks), nil = none:
-- the class baseline. The talent events only note the time; the 0.2s tick
-- reads half a second after the last one and never in a fight.
local spec = { key = nil, at = nil }
local function ReadSpec()
    local V2 = HUD.V2
    if not (V2 and V2.GuessRole) then return nil end
    local ok, key = pcall(V2.GuessRole, ROLE_HOLDER)
    return ok and key or nil
end
function PR.DetectedSpec() return spec.key end

-- The spec in force for a view: the preview's pick (a sample only), your
-- pick on the page (cfg.v2.role; "baseline" = none), else the talents'.
-- nil = the class baseline: the HUD as it always was.
local function RoleFor(V, cfg)
    local pick = V and V.sample and V.previewSpec or nil
    if pick == nil then
        local v = cfg and cfg.v2
        pick = type(v) == "table" and v.role or nil
    end
    if pick == "baseline" then return nil end
    local r = pick and RoleByKey(pick)
    if r then return r end
    return spec.key and RoleByKey(spec.key) or nil
end

-- An entry off its row: your tick (true = off, false = on) first, then the
-- spec's preset for that row, then the entry's own default (the seventeen
-- and the six debuffs on, everything newer off).
-- (2026-11-19: the specs' lists no longer name Trinket slot 2. A save from
-- before that day - cfg.presets = 1, see Storage below - keeps it where it
-- was: on under a spec, until its own tick or "Reset to spec defaults".)
local slot2WithSpec = false
local function Off(role, row, hidden, def)
    local v = hidden and hidden[def.key]
    if v ~= nil then return v and true or false end
    local set = role and role.show[row]
    if set then
        if slot2WithSpec and row == "main" and def.key == "trinket2" then return false end
        return not set[def.key]
    end
    return def.new and true or false
end

-- a reminder on: your tick, else the spec's (Shadowform), else off
local function RemindOn(role, r, option)
    local v = r[option]
    if v ~= nil then return v and true or false end
    local rr = role and role.reminders
    return (rr and rr[option]) and true or false
end

-- ------------------------------------------------------------
-- Storage, and the one-time freeze. A save this HUD was already in use on
-- keeps exactly what it showed: every entry gets an explicit tick (the
-- ones that showed on, everything that came with the presets off) and the
-- Shadowform reminder its old "off", so no spec moves anything until
-- "Reset to spec defaults". cfg.presets marks a save as done, frozen or
-- fresh: 1 = from before 2026-11-19 (Trinket slot 2 was on every spec's
-- list: such a save keeps it on under a spec), 2 = from then on.
--   In use = the HUD is switched on, or it carries a tick of your own.
--   A save the HUD never read (ZacLayout writes spots into it) or one
--   that is off with nothing ticked has nothing on screen to keep: it
--   starts on the presets, keeping every position and size it holds.
-- ------------------------------------------------------------
local function InUse(raw)
    if type(raw) ~= "table" or raw.enabled == nil then return false end
    if raw.enabled then return true end
    for _, k in ipairs({ "mainRow", "debuffRow" }) do
        local t = raw[k]
        if type(t) == "table" and type(t.hidden) == "table" and next(t.hidden) ~= nil then return true end
    end
    local r = raw.reminders
    return (type(r) == "table" and r.shadowform) and true or false
end
PR.SaveInUse = InUse

local function Freeze(cfg)
    local function Ticks(hidden, list)
        for _, e in ipairs(list) do
            if e.new then
                hidden[e.key] = true
            elseif hidden[e.key] == nil then
                hidden[e.key] = false
            end
        end
    end
    Ticks(cfg.mainRow.hidden, MAIN_ALL)
    Ticks(cfg.debuffRow.hidden, DEBUFF_ALL)
    Ticks(cfg.auraRow.hidden, BUFF_ALL)
    if cfg.reminders.shadowform == nil then cfg.reminders.shadowform = false end
end

-- THE BUFF ROW SITS OVER THE GRID (2026-12-14, Zac: "active buff row that
-- was overlapped under abilities"). The row came after the rest of the HUD
-- with a spot of its own (0, -150: just over the grid where the grid starts,
-- at -208), so a HUD whose pieces stand anywhere else - every priest HUD
-- brought over from Readycheck has them all 58 higher, the grid at -150 -
-- got the row right on top of its grid. Its spot is the grid's, 58 higher,
-- as it is on a new HUD; nothing else writes it (a drag is the mover's).
local BUFF_ROW_ABOVE = 58
local function SeatBuffRow(cfg)
    local a, m = cfg and cfg.auraRow, cfg and cfg.mainRow
    if type(a) ~= "table" or type(m) ~= "table" then return end
    a.x, a.y = m.x or 0, (m.y or -208) + BUFF_ROW_ABOVE
end

function PR.Store()
    local root = type(ZacUIDB) == "table" and ZacUIDB.hud or nil
    local raw = type(root) == "table" and root.priest or nil
    if type(raw) == "table" and raw.presets then
        slot2WithSpec = raw.presets == 1
        local cfg = HUD.Store("priest", DEFAULTS)
        SeatBuffRow(cfg)
        return cfg
    end
    local inUse = InUse(raw)
    local cfg = HUD.Store("priest", DEFAULTS)
    if cfg and not cfg.presets then
        if inUse then Freeze(cfg) end
        cfg.presets = 2
    end
    SeatBuffRow(cfg)
    slot2WithSpec = false
    return cfg
end

-- "Reset to spec defaults": every tick of yours on the three rows and the
-- Shadowform reminder go, so the spec in force decides them again. The
-- spec pick, positions, sizes, colours and every other switch stay.
function PR:ResetToSpec()
    local cfg = PR.Store()
    if not cfg then return false end
    wipe(cfg.mainRow.hidden)
    wipe(cfg.debuffRow.hidden)
    wipe(cfg.auraRow.hidden)
    cfg.reminders.shadowform = nil
    cfg.presets = 2   -- (the lists as they ship now: Trinket slot 2 is a tick)
    slot2WithSpec = false
    for _, m in pairs(PR.LIVE.memo) do HUD.ForgetLayout(m) end
    if ns.SettingsChanged then ns.SettingsChanged("hud.role") end
    PR.Display:Refresh()
    return true
end

-- your spec pick: a preset's key, "baseline", or nil = follow the talents
function PR:SetSpecPick(key)
    local cfg = PR.Store()
    if not cfg then return end
    if key == nil or key == "auto" then
        if type(cfg.v2) == "table" then
            cfg.v2.role = nil
            if next(cfg.v2) == nil then cfg.v2 = nil end
        end
    else
        if type(cfg.v2) ~= "table" then cfg.v2 = {} end
        cfg.v2.role = key
    end
    for _, m in pairs(PR.LIVE.memo) do HUD.ForgetLayout(m) end
    PR.Display:Refresh()
end

-- The colour settings as { r, g, b, a } arrays, onto every piece of one
-- view that carries one; re-read whenever any setting changed.
local function Colors(V)
    if V.col and V._serial == HUD.serial then return V.col end
    local cfg = PR.Store()
    local src = (cfg and cfg.colors) or COLOR_DEFAULTS
    local col = {}
    for k, d in pairs(COLOR_DEFAULTS) do
        local r, g, b, a = HUD.Col(src[k], d)
        col[k] = { r, g, b, a }
    end
    V.col, V._serial = col, HUD.serial
    if V.built then
        if V.manaBar then
            V.manaBar:SetBarColor(unpack(col.mana))
            V.manaBar.text:SetTextColor(unpack(col.barText))
        end
        if V.fsrBar then V.fsrBar:SetBarColor(unpack(col.fsr)) end
        if V.wandBar then V.wandBar:SetBarColor(unpack(col.wand)) end
        for _, set in ipairs({ V.mainIcons, V.remindIcons, V.debuffIcons, V.buffIcons }) do
            for _, icon in pairs(set) do
                local t = icon.texts
                if t.p then t.p:SetTextColor(unpack(col.timer)) end
                if t.s then t.s:SetTextColor(unpack(col.timer)) end
                if t.count then t.count:SetTextColor(unpack(col.count)) end
            end
        end
    end
    return col
end

local function NewMainIcon(V, def)
    local icon = W.CreateIcon(V.Main, {
        width = 30, height = 30, zoom = W.ICON_ZOOM, keepAspect = true,
        inverse = true,
    })
    icon:SetFrameStrata(HUD_STRATA)
    icon:Hide()
    icon.def = def
    icon:AddText("p", "CENTER", 14, { 1, 1, 1, 1 })
    icon:SetText("p", "")
    if def.kind == "itemPotion" or def.kind == "itemNade" or def.kind == "itemSapper" then
        icon:AddText("count", "INNER_BOTTOMRIGHT", 12, GOLD_COUNT, 0, 0)
    end
    V.mainIcons[def.key] = icon
    return icon
end

-- The icons the HUD always had are made with the view; one that came
-- with the presets (def.new) is made the first time it is on, so a HUD
-- that never shows it carries no frame for it.
local function BuildMainIcons(V)
    for _, def in ipairs(MAIN_DEFS) do
        if not def.new then NewMainIcon(V, def) end
    end
end

local function NewDebuffIcon(V, def, size)
    local icon = W.CreateIcon(V.Debuffs, {
        width = size, height = size, zoom = W.ICON_ZOOM, keepAspect = true,
        inverse = true,
    })
    icon:SetFrameStrata(HUD_STRATA)
    icon:Hide()
    icon.def = def
    -- (Shadow Weaving: its stacks in the corner)
    if def.stacks then icon:AddText("count", "INNER_BOTTOMRIGHT", 12, GOLD_COUNT, 0, 0) end
    V.debuffIcons[def.key] = icon
    return icon
end

local function BuildDebuffIcons(V)
    local cfg = PR.Store()
    local size = (cfg and cfg.debuffRow.iconSize) or 26
    for _, def in ipairs(DEBUFF_DEFS) do
        if not def.new then NewDebuffIcon(V, def, size) end
    end
end

-- a buff row icon: time left under it, stacks in the corner (the class
-- HUDs' active buff row)
local function NewBuffIcon(V, def, size)
    local icon = W.CreateIcon(V.Buffs, {
        width = size, height = size, zoom = W.ICON_ZOOM, keepAspect = true,
        inverse = true,
    })
    icon:SetFrameStrata(HUD_STRATA)
    icon:Hide()
    icon.def = def
    icon:AddText("p", "BELOW", 14, { 1, 1, 1, 1 }, 0, 0)
    icon:AddText("s", "INNER_TOPRIGHT", 14, { 1, 1, 1, 1 }, 0, 0)
    V.buffIcons[def.key] = icon
    return icon
end

-- a lazily made icon takes the colour settings the others already carry
local function PaintIcon(V, icon)
    local col = V.col
    if not col then return end
    local t = icon.texts
    if t.p then t.p:SetTextColor(unpack(col.timer)) end
    if t.s then t.s:SetTextColor(unpack(col.timer)) end
    if t.count then t.count:SetTextColor(unpack(col.count)) end
end

-- Reminder icons: shown when something is missing (the WA's 46x46 reminder group).
local REMIND_DEFS = {
    { key = "innerFire",  option = "innerFire",  spell = "innerFire",
      label = "Inner Fire missing/expiring" },
    { key = "fort",       option = "fort",       spell = "fortitude",
      label = "Fortitude missing (self)" },
    { key = "spirit",     option = "spirit",     spell = "divineSpirit",
      label = "Divine Spirit missing (self)" },
    { key = "shadowform", option = "shadowform", spell = "shadowform",
      label = "Shadowform reminder" },
    { key = "candles",    option = "candles",
      label = "Low on candles (<10)" },
}
PR.ReminderList = REMIND_DEFS

local function BuildReminders(V)
    local cfg = PR.Store()
    local size = (cfg and cfg.reminders.iconSize) or 40
    for _, def in ipairs(REMIND_DEFS) do
        local icon = W.CreateIcon(V.Reminders, {
            width = size, height = size, zoom = W.ICON_ZOOM, keepAspect = true,
            noCooldown = true,
        })
        icon:SetFrameStrata(HUD_STRATA)
        icon:Hide()
        icon.def = def
        if def.key == "candles" then
            icon:AddText("count", "INNER_BOTTOMRIGHT", 12, GOLD_COUNT, 0, 0)
        end
        V.remindIcons[def.key] = icon
    end
end

local function BuildBars(V)
    local cfg = PR.Store()
    local r = cfg and cfg.resources or DEFAULTS.resources
    local VS = V.S
    local col = Colors(V)

    local manaBar = W.CreateBar(V.Mana, { width = r.mana.w, height = r.mana.h,
        barColor = col.mana })
    manaBar:SetFrameStrata(HUD_STRATA)
    manaBar:SetPoint("CENTER", V.Mana, "CENTER", 0, 0)
    -- Created on the StatusBar so it draws above the fill texture.
    local mt = HUD.Text(manaBar.bar, 10, "OUTLINE", "OVERLAY", "text")
    mt:SetPoint("CENTER", manaBar, "CENTER", 0, 0)
    mt:SetTextColor(1, 1, 1)
    manaBar.text = mt
    if HUD.BarText then HUD.BarText(mt, manaBar) end
    if V.sample then manaBar.readMana = function() return VS.mana or 0, VS.manaMax or 1 end end
    manaBar:SetScript("OnUpdate", HUD.ManaBarOnUpdate)
    manaBar:Hide()
    V.manaBar = manaBar

    -- FSR/tick bar: thin red drain directly under the mana bar
    -- (2026-11-19: the strip's height is resources.mana.fsrH; nothing saved = 3, as before)
    local fsrBar = W.CreateBar(V.Mana, { width = r.mana.w, height = (tonumber(r.mana.fsrH) or 3),
        barColor = col.fsr })
    fsrBar:SetFrameStrata(HUD_STRATA)
    fsrBar:SetPoint("TOP", manaBar, "BOTTOM", 0, -1)
    fsrBar:SetScript("OnUpdate", function(self)
        if V.preview then
            self.bar:SetValue(0.65)
            return
        end
        local dur = VS.fsr.duration or 0
        if dur <= 0 then
            self.bar:SetValue(0)
            return
        end
        local remaining = VS.fsr.start + dur - GetTime()
        -- the preview's sample runs its made-up window round and round
        if V.sample and remaining <= 0 then
            VS.fsr.start = GetTime()
            remaining = dur
        end
        self.bar:SetValue(remaining > 0 and (remaining / dur) or 0)
    end)
    fsrBar:Hide()
    V.fsrBar = fsrBar

    local wandBar = W.CreateBar(V.Wand, { width = r.wand.w, height = r.wand.h,
        spark = true, barColor = col.wand })
    wandBar:SetFrameStrata(HUD_STRATA)
    wandBar:SetPoint("CENTER", V.Wand, "CENTER", 0, 0)
    wandBar:SetScript("OnUpdate", function(self)
        if V.preview then
            self.bar:SetValue(0.65)
            if self.UpdateSpark then self:UpdateSpark(0.65) end
            return
        end
        local dur = VS.wand.duration or 0
        local remaining = dur > 0 and (VS.wand.start + dur - GetTime()) or 0
        if V.sample and dur > 0 and remaining <= 0 then
            VS.wand.start = GetTime()
            remaining = dur
        end
        local frac = (remaining > 0 and dur > 0) and (remaining / dur) or 0
        self.bar:SetValue(frac)
        if self.UpdateSpark then self:UpdateSpark(frac) end
    end)
    wandBar:Hide()
    V.wandBar = wandBar
end

-- Layouts: HUD.LayoutGrid / HUD.LayoutRow (HUD_Shared), laid out again
-- only when the shown icons or the sizes change.

-- The reads a sample answers from its own made-up state.
local function ItemCD(V, id)
    if V.sample then
        local c = V.S.itemCDs and V.S.itemCDs[id]
        if c then return c.start, c.duration end
        return 0, 0
    end
    return FindItemCooldown(id)
end

local function RacialCD(V)
    local rc = V.S.racial
    if not rc then return 0, 0 end
    if V.sample then return rc.start or 0, rc.duration or 0 end
    local start, duration = GetSpellCooldown_C(rc.name)
    return start or 0, duration or 0
end

local function FirstIn(V, list)
    for _, e in ipairs(list) do
        if (V.S.items[e.id] or 0) > 0 then return e, V.S.items[e.id] end
    end
    return nil, 0
end

-- Refresh
local function UpdateMainIcon(V, icon, def)
    local VS = V.S
    if def.kind == "spell" then
        local sp = VS.spells[def.spell]
        if not (sp and sp.known) then
            local st = sp and sp.name and PR.Store and PR.Store()
            if st and st.showUnlearned then return HUD.Ghost(icon, sp) end
            return false
        end
        local cd = VS.cds[def.spell]
        local us = VS.usable[def.spell] or {}
        local inRange = (not def.noRange) and VS.inRange[def.spell] or nil
        icon:SetIconTexture(sp.icon)
        if cd then icon:SetSwipe(cd.start, cd.duration, cd.durObj) end
        local desat = (cd and cd.real) or us.noPower or false
        local tint = nil
        if inRange == 0 then
            desat = true
            tint = Colors(V).oor
        end
        icon:SetDesat(desat)
        if tint then
            icon:SetIconColor(tint[1], tint[2], tint[3], tint[4])
        else
            icon:SetIconColor(1, 1, 1, 1)
        end
        return true
    elseif def.kind == "racial" then
        if not VS.racial then return false end
        icon:SetIconTexture(VS.racial.icon)
        local start, duration = RacialCD(V)
        icon:SetSwipe(start, duration)
        icon:SetDesat(duration > GCD_MAX)
        return true
    elseif def.kind == "trinket" then
        local t = VS.trinkets[def.slot]
        if not (t and t.texture) then return false end
        icon:SetIconTexture(t.texture)
        icon:SetSwipe(t.start or 0, t.duration or 0)
        icon:SetDesat((t.duration or 0) > GCD_MAX)
        return true
    elseif def.kind == "itemPotion" then
        local cfg = PR.Store()
        local item, count
        local sel = (WH and WH.POTION_DROPDOWN) and WH.POTION_DROPDOWN[cfg.mainRow.potionChoice or 1] or nil
        if sel and (VS.items[sel.id] or 0) > 0 then
            item, count = sel, VS.items[sel.id]
        elseif WH and WH.POTION_LIST then
            item, count = FirstIn(V, WH.POTION_LIST)
        end
        icon.curItem = item
        if not item or count == 0 then return false end
        icon:SetIconTexture(item.icon)
        icon:SetText("count", tostring(count))
        local start, duration = ItemCD(V, item.id)
        icon:SetSwipe(start, duration)
        icon:SetDesat(duration > GCD_MAX)
        return true
    elseif def.kind == "itemNade" then
        local item, count = FirstIn(V, NADE_LIST)
        icon.curItem = item
        if not item or count == 0 then return false end
        icon:SetIconTexture(item.icon)
        icon:SetText("count", tostring(count))
        local start, duration = ItemCD(V, item.id)
        icon:SetSwipe(start, duration)
        icon:SetDesat(duration > GCD_MAX)
        return true
    elseif def.kind == "itemSapper" then
        local count = VS.items[SAPPER_ID] or 0
        if count == 0 then return false end
        icon.curItem = { id = SAPPER_ID }
        icon:SetIconTexture(135826)
        icon:SetText("count", tostring(count))
        local start, duration = ItemCD(V, SAPPER_ID)
        icon:SetSwipe(start, duration)
        icon:SetDesat(duration > GCD_MAX)
        return true
    end
    return false
end

-- the HUD's pieces show while it is on - or always, on the preview's sample
local function On(V, cfg) return (cfg.enabled or V.sample) and true or false end

-- AN ICON'S OWN GLOW AND BORDER (2026-12-05, Zac: "it shouldnt just be for
-- active buffs i want that lvl of customization for all bars and stuff";
-- "if its not done ... finish it"). The Warrior HUD's own code does it for
-- this HUD's three rows too (HUD_Warrior_Display, D.ApplyRowLooks: the same
-- icons, the same settings shape - cfg.mainRow.looks, cfg.auraRow.looks,
-- cfg.debuffRow.looks). Nothing is done for a row with no look set. A view
-- that is not the live one (the page's sample) always shows a glow.
function PR.RowLooks(V, cfg, row, active)
    local WD = ns.WarriorHUD and ns.WarriorHUD.Display
    if not (WD and WD.ApplyRowLooks) then return end
    V.lookFlags = V.lookFlags or {}
    WD.ApplyRowLooks(cfg, row, active, (V ~= LIVE) or (PR.preview and true or false), V.lookFlags)
end
PR.lookPicks = {}

local function RefreshMainRow(V, cfg)
    local VS = V.S
    wipe(V.mainActive)
    local m = cfg.mainRow
    local role, trinkets = V.role, false
    for _, def in ipairs(MAIN_ORDER) do
        local icon = V.mainIcons[def.key]
        local shown = false
        if On(V, cfg) and not Off(role, "main", m.hidden, def) then
            if not icon then
                icon = NewMainIcon(V, def)
                PaintIcon(V, icon)
            end
            if def.kind == "trinket" then trinkets = true end
            if V.preview then
                local sp = def.spell and VS.spells[def.spell]
                local tr = def.slot and VS.trinkets[def.slot]
                icon:SetIconTexture((sp and sp.icon)
                    or (def.kind == "racial" and VS.racial and VS.racial.icon)
                    or (tr and tr.texture)
                    or (def.kind == "itemPotion" and 134856)
                    or (def.kind == "itemNade" and 133714)
                    or (def.kind == "itemSapper" and 135826) or 134400)
                icon:SetDesat(false)
                icon:ClearSwipe()
                shown = (not def.spell) or (sp and sp.known) or false
            else
                shown = UpdateMainIcon(V, icon, def)
            end
        end
        if icon then
            W.SetShownAnimated(icon, shown)
            if shown then V.mainActive[#V.mainActive + 1] = icon end
        end
    end
    -- (the equipped trinkets are read only while one is on the grid)
    if V == LIVE then PR.wantTrinkets = trinkets end
    PR.RowLooks(V, cfg, "main", V.mainActive)
    HUD.LayoutGrid(V.memo.main, V.mainActive, V.Main, m.rows or DEFAULTS.mainRow.rows,
        m.spacing or 4, m)
end

local function RefreshDebuffRow(V, cfg)
    local VS = V.S
    wipe(V.debuffActive)
    local d = cfg.debuffRow
    -- WoW Forever: your debuffs whose names the game hides take the row's
    -- free icons in the game's order (only their own icons tell them
    -- apart). nil on every other client.
    local extra = VS.targetHidden
    if extra and (#extra == 0 or V.preview or not On(V, cfg) or not d.enabled) then extra = nil end
    local role = V.role
    -- (a spec that watches no debuff - the healers' presets - shows none of
    -- these either; a row with any entry on, or any tick of yours, takes
    -- them as it always did)
    if extra then
        local used = false
        for _, def in ipairs(DEBUFF_DEFS) do
            if d.hidden[def.key] ~= nil or not Off(role, "debuffs", d.hidden, def) then used = true break end
        end
        if not used then extra = nil end
    end
    local free = extra and (V._freeIcons or {}) or nil
    if free then V._freeIcons = free wipe(free) end
    for _, def in ipairs(DEBUFF_DEFS) do
        local icon = V.debuffIcons[def.key]
        local shown = false
        if On(V, cfg) and d.enabled and not Off(role, "debuffs", d.hidden, def) then
            if not icon then
                icon = NewDebuffIcon(V, def, d.iconSize or 26)
                PaintIcon(V, icon)
            end
            if V.preview then
                local sp = VS.spells[def.key]
                icon:SetIconTexture(sp and sp.icon or 134400)
                icon:ClearSwipe()
                if def.stacks then icon:SetText("count", "") end
                shown = true
            else
                local sp = VS.spells[def.key]
                local name = sp and sp.name
                local b = name and VS.targetDebuffs[name:lower()] or nil
                if b and b.hidden then
                    icon:SetHiddenTexture(b.icon)
                    icon:SetHiddenSwipe("target", b.hidden)
                    if def.stacks then icon:SetHiddenCount("count", "target", b.hidden) end
                    shown = true
                elseif b then
                    icon:SetIconTexture(b.icon or (sp and sp.icon))
                    if (b.duration or 0) > 0 then
                        icon:SetSwipe(b.expirationTime - b.duration, b.duration)
                    else
                        icon:ClearSwipe()
                    end
                    if def.stacks then icon:SetText("count", (b.count or 0) > 0 and tostring(b.count) or "") end
                    shown = true
                end
            end
        end
        if not icon then
            -- (an entry of the presets never switched on: no frame for it)
        elseif free and not shown then
            free[#free + 1] = icon
        else
            W.SetShownAnimated(icon, shown)
            if shown then V.debuffActive[#V.debuffActive + 1] = icon end
        end
    end
    if free then
        for i, icon in ipairs(free) do
            local a = extra[i]
            if a then
                icon:SetHiddenTexture(a.icon)
                icon:SetHiddenSwipe("target", a)
                W.SetShownAnimated(icon, true)
                V.debuffActive[#V.debuffActive + 1] = icon
            else
                W.SetShownAnimated(icon, false)
            end
        end
    end
    local size = d.iconSize or 26
    PR.RowLooks(V, cfg, "debuffs", V.debuffActive)
    HUD.LayoutRow(V.memo.debuff, V.debuffActive, V.Debuffs, size, size, d.spacing or 4)
end

-- The self-buff row: your buffs (and, for a `harmful` entry, your own
-- debuffs) by name, with the time left and stacks. Nothing of it exists
-- until an entry is on.
local function RefreshBuffRow(V, cfg)
    local VS = V.S
    local a = cfg.auraRow
    local role = V.role
    local on = On(V, cfg) and a.enabled ~= false
    local any, harmful = false, false
    if on then
        for _, def in ipairs(BUFF_DEFS) do
            if not Off(role, "buffs", a.hidden, def) then
                any = true
                if def.harmful then harmful = true end
            end
        end
    end
    if V == LIVE and PR.wantSelfDebuffs ~= harmful then
        PR.wantSelfDebuffs = harmful
        if harmful then dirty.auras = true end
    end
    if any then EnsureBuffAnchor(V) end
    if not V.Buffs then return end
    wipe(V.buffActive)
    local size = a.iconSize or 25
    for _, def in ipairs(BUFF_DEFS) do
        local icon = V.buffIcons[def.key]
        local shown = false
        if on and not Off(role, "buffs", a.hidden, def) then
            if not icon then
                icon = NewBuffIcon(V, def, size)
                PaintIcon(V, icon)
            end
            if V.preview then
                icon:SetIconTexture(VS.auraIcons[def.key] or 134400)
                icon:ClearSwipe()
                icon.auraRef = nil
                shown = VS.auraNames[def.key] ~= nil
            else
                local name = VS.auraNames[def.key]
                local src = def.harmful and VS.selfDebuffs or VS.buffs
                local b = name and src[name:lower()] or nil
                if b then
                    icon:SetIconTexture(b.icon or VS.auraIcons[def.key])
                    if (b.duration or 0) > 0 then
                        icon:SetSwipe(b.expirationTime - b.duration, b.duration)
                    else
                        icon:ClearSwipe()
                    end
                    icon.auraRef = b
                    shown = true
                end
            end
        end
        if icon then
            W.SetShownAnimated(icon, shown)
            if shown then V.buffActive[#V.buffActive + 1] = icon end
        end
    end
    PR.RowLooks(V, cfg, "buffs", V.buffActive)
    HUD.LayoutRow(V.memo.buff, V.buffActive, V.Buffs, size, size, a.spacing or 4)
end

local function BuffUp(V, spellKey)
    local VS = V.S
    local sp = VS.spells[spellKey]
    local name = sp and sp.name
    return name and VS.buffs[name:lower()] or nil
end

local remindShown = {}
local function RefreshReminders(V, cfg)
    local VS = V.S
    local r = cfg.reminders
    local shownList = remindShown
    wipe(shownList)
    for _, def in ipairs(REMIND_DEFS) do
        local icon = V.remindIcons[def.key]
        local shown = false
        if On(V, cfg) and r.enabled and RemindOn(V.role, r, def.option) then
            if V.preview or V.sample then
                local sp = def.spell and VS.spells[def.spell]
                icon:SetIconTexture((sp and sp.icon) or 133750)
                shown = (not def.spell) or (sp and sp.known) or false
                if def.key == "candles" then icon:SetText("count", tostring(V.sample and VS.candles or 5)) end
            elseif def.key == "candles" then
                -- Only reminds when the spells that consume candles exist
                local fort = VS.spells.fortitude
                shown = (fort and fort.known and VS.candles > 0 and VS.candles < 10)
                    and true or false
                if shown then
                    icon:SetIconTexture(133750)   -- candle icon
                    icon:SetText("count", tostring(VS.candles))
                end
            else
                local sp = VS.spells[def.spell]
                if sp and sp.known then
                    local b = BuffUp(V, def.spell)
                    if def.key == "innerFire" then
                        -- missing, or expiring under 2 minutes
                        shown = (not b) or ((b.expirationTime or 0) > 0
                            and (b.expirationTime - GetTime()) < 120)
                    elseif def.key == "fort" then
                        local pray = VS.buffs["prayer of fortitude"]
                        shown = not (b or pray)
                    elseif def.key == "spirit" then
                        local pray = VS.buffs["prayer of spirit"]
                        shown = not (b or pray)
                    elseif def.key == "shadowform" then
                        shown = not b
                    end
                    if shown then icon:SetIconTexture(sp.icon) end
                end
            end
        end
        W.SetShownAnimated(icon, shown and true or false)
        if shown then shownList[#shownList + 1] = icon end
    end
    local size = r.iconSize or 40
    HUD.LayoutRow(V.memo.remind, shownList, V.Reminders, size, size, r.spacing or 6)
end

local function RefreshResources(V, cfg)
    local VS = V.S
    local r = cfg.resources
    local show = On(V, cfg)
    V.manaBar:SetShown(show and r.manaBar or false)
    V.fsrBar:SetShown(show and r.fsrBar or false)
    local wandShow = show and r.wandBar and (V.preview or VS.wand.active)
    V.wandBar:SetShown(wandShow or false)
end

-- the cast bar: made when first on, then told "the HUD is up" each pass
-- (its anchor follows the size on the page)
local function RefreshCastBar(V, cfg)
    local on = CastBarOn(cfg)
    if not (on or V.castBar) then return end
    local bar = EnsureCastBar(V)
    if not bar then return end
    if on then
        local w, h = HUD.CastBar.Size(CastCfg(cfg))
        if bar._w ~= w or bar._h ~= h then
            bar._w, bar._h = w, h
            V.CastBar:SetSize(w, h)
            if V == LIVE then holders.CastBar:SetSize(w, h) end
        end
    end
    bar:Update(On(V, cfg) and on, V.preview)
end

-- Builds a view the first time, then redraws it from its state.
local function RefreshView(V)
    if not V.Main then return end         -- non-priest: no anchors exist
    if not W then
        W = ns.WarriorHUD and ns.WarriorHUD.Widgets or nil
        if not W then return end
    end
    if not V.built then
        V.built = true
        BuildMainIcons(V)
        BuildDebuffIcons(V)
        BuildReminders(V)
        BuildBars(V)
        V.col = nil
        if V == LIVE then ApplyAnchorPositions() end
    end
    local cfg = PR.Store()
    if not cfg then return end
    Colors(V)
    V.role = RoleFor(V, cfg)
    RefreshMainRow(V, cfg)
    RefreshDebuffRow(V, cfg)
    RefreshBuffRow(V, cfg)
    RefreshReminders(V, cfg)
    RefreshResources(V, cfg)
    RefreshCastBar(V, cfg)
end

local function ApplyViewSizes(V, cfg)
    local r = cfg.resources
    -- Holders follow the bar size too: the mover proxy is sized from them.
    if V.manaBar then
        V.manaBar:SetSize(r.mana.w or 300, r.mana.h or 8)
        -- (the piece's box takes in the strip under the bar: 3 + 1 as before)
        local fsrH = tonumber(r.mana.fsrH) or 3
        V.fsrBar:SetSize(r.mana.w or 300, fsrH)
        V.Mana:SetSize(r.mana.w or 300, (r.mana.h or 8) + fsrH + 1)
        if V == LIVE then holders.Mana:SetSize(r.mana.w or 300, (r.mana.h or 8) + fsrH + 1) end
    end
    if V.wandBar then
        V.wandBar:SetSize(r.wand.w or 300, r.wand.h or 8)
        V.Wand:SetSize(r.wand.w or 300, r.wand.h or 8)
        if V == LIVE then holders.Wand:SetSize(r.wand.w or 300, r.wand.h or 8) end
    end
end

-- Display facade
PR.Display = {}

function PR.Display:Refresh()
    RefreshView(LIVE)
end

function PR.Display:HideAll()
    local V = LIVE
    if not V.built then return end
    for _, m in pairs(V.memo) do HUD.ForgetLayout(m) end
    for _, icon in pairs(V.mainIcons) do icon:Hide() end
    for _, icon in pairs(V.debuffIcons) do icon:Hide() end
    for _, icon in pairs(V.remindIcons) do icon:Hide() end
    for _, icon in pairs(V.buffIcons) do icon:Hide() end
    if V.manaBar then V.manaBar:Hide() end
    if V.fsrBar then V.fsrBar:Hide() end
    if V.wandBar then V.wandBar:Hide() end
    if V.castBar then V.castBar:Update(false) end
end

function PR.Display:ApplySizes()
    if not LIVE.built then return end
    local cfg = PR.Store()
    if not cfg then return end
    ApplyViewSizes(LIVE, cfg)
    ApplyAnchorPositions()
    PR.Display:Refresh()
end

-- Tickers
local textTicker = nil

local function CdRemaining(cd)
    if not cd or not cd.real then return 0 end
    return math.max(0, cd.start + cd.duration - GetTime())
end

local function TextTickView(V)
    local VS = V.S
    for _, icon in ipairs(V.mainActive) do
        local def = icon.def
        if def.kind == "spell" then
            local remaining = CdRemaining(VS.cds[def.spell])
            icon:SetText("p", remaining > 0 and W.FormatTime(remaining, 0) or "")
        elseif def.kind == "racial" and VS.racial then
            local start, duration = RacialCD(V)
            local remaining = 0
            if duration > GCD_MAX then
                remaining = math.max(0, start + duration - GetTime())
            end
            icon:SetText("p", remaining > 0 and W.FormatTime(remaining, 0) or "")
        elseif def.kind == "trinket" then
            local t = VS.trinkets[def.slot]
            local remaining = 0
            if t and (t.duration or 0) > GCD_MAX then
                remaining = math.max(0, t.start + t.duration - GetTime())
            end
            icon:SetText("p", remaining > 0 and W.FormatTime(remaining, 0) or "")
        end
    end
    -- the buff row: time left under the icon, stacks in its corner
    for _, icon in ipairs(V.buffActive) do
        local b = icon.auraRef
        if b and (b.expirationTime or 0) > 0 then
            icon:SetText("p", W.FormatTime(math.max(0, b.expirationTime - GetTime()), 0))
        else
            icon:SetText("p", "")
        end
        icon:SetText("s", (b and (b.count or 0) > 1) and tostring(b.count) or "")
    end
end

local function TextTick()
    if not PR:IsActive() then return end
    TextTickView(LIVE)
end

-- ------------------------------------------------------------
-- The settings preview's sample: a view on the dock's canvas, made-up
-- state, stacked top to bottom (reminders, debuffs, mana, wand, grid).
-- ------------------------------------------------------------
local SAMPLE_W, SAMPLE_H = 500, 112   -- the fitting sizes the canvas to the sample

local function NewSampleView(canvas)
    local VS = {
        inCombat = true, spells = {}, cds = {}, usable = {}, inRange = {}, buffs = {},
        targetDebuffs = {}, targetAttackable = true,
        fsr = { start = 0, duration = 0 }, wand = { start = 0, duration = 0, active = false },
        items = {}, itemCDs = {}, racial = nil, candles = 6,
        auraNames = {}, auraIcons = {}, selfDebuffs = {}, trinkets = {},
    }
    local V = NewView(VS)
    V.sample, V.canvas = true, canvas
    V.Main = HUD.SampleAnchor(canvas, 30, 30)
    V.Debuffs = HUD.SampleAnchor(canvas, 26, 26)
    V.Reminders = HUD.SampleAnchor(canvas, 40, 40)
    V.Mana = HUD.SampleAnchor(canvas, 300, 8)
    V.Wand = HUD.SampleAnchor(canvas, 300, 8)
    local tick = CreateFrame("Frame", nil, canvas)
    tick._acc = 0
    tick:SetScript("OnUpdate", function(f, el)
        f._acc = f._acc + (el or 0)
        if f._acc < 0.1 then return end
        f._acc = 0
        if V.built and W then TextTickView(V) end
    end)
    return V
end

local function FillSample(V, mode)
    local VS = V.S
    local now = GetTime()
    local combat = mode ~= "ready"
    VS.inCombat, VS.targetAttackable = combat, combat
    local i = 0
    for key, id in pairs(SPELL_IDS) do
        local name, _, icon = GetSpellInfo and GetSpellInfo(id)
        VS.spells[key] = { name = name or key, known = true,
            icon = icon or (GetSpellTexture_C and GetSpellTexture_C(id)) or 134400 }
    end
    for _, def in ipairs(MAIN_DEFS) do
        if def.kind == "spell" then
            i = i + 1
            local onCd = combat and i % 3 == 2
            VS.cds[def.spell] = { start = onCd and (now - 3 * i) or 0, duration = onCd and (20 + 10 * i) or 0, real = onCd }
            VS.usable[def.spell] = { usable = true, noPower = combat and i == 4 }
            VS.inRange[def.spell] = (combat and i == 5) and 0 or nil
        end
    end
    -- the first three debuffs of the list, as before, plus the ones that
    -- came with the presets where they are on; then the first three buffs
    local cfg = PR.Store()
    local role = RoleFor(V, cfg)
    V.role = role
    wipe(VS.targetDebuffs)
    wipe(VS.buffs)
    wipe(VS.selfDebuffs)
    for _, e in ipairs(BUFF_DEFS) do
        local name, _, icon = GetSpellInfo and GetSpellInfo(e.id)
        VS.auraNames[e.key] = name or e.label
        VS.auraIcons[e.key] = icon or (GetSpellTexture_C and GetSpellTexture_C(e.id)) or 134400
    end
    if combat then
        local k = 0
        for i, def in ipairs(DEBUFF_DEFS) do
            if (not def.new and i <= 3) or (def.new and cfg and not Off(role, "debuffs", cfg.debuffRow.hidden, def)) then
                k = k + 1
                local sp = VS.spells[def.key]
                local n = sp and sp.name or def.label
                -- (k = 1..3 as before; later ones go round the same three ends)
                VS.targetDebuffs[n:lower()] = { name = n, icon = sp and sp.icon, count = def.stacks and 5 or 0,
                    duration = 24, expirationTime = now + 24 - 5 * ((k - 1) % 3 + 1) }
            end
        end
        k = 0
        for _, def in ipairs(BUFF_DEFS) do
            if cfg and not Off(role, "buffs", cfg.auraRow.hidden, def) then
                k = k + 1
                if k > 3 then break end
                local n = VS.auraNames[def.key]
                local out = def.harmful and VS.selfDebuffs or VS.buffs
                out[n:lower()] = { name = n, icon = VS.auraIcons[def.key], count = 0,
                    duration = 15, expirationTime = now + 15 - 3 * k }
            end
        end
    end
    VS.trinkets[13] = { texture = 133447, start = combat and (now - 40) or 0, duration = combat and 120 or 0 }
    VS.trinkets[14] = { texture = 133434, start = 0, duration = 0 }
    wipe(VS.items)
    wipe(VS.itemCDs)
    local pot = WH and WH.POTION_LIST and WH.POTION_LIST[1]
    if pot then
        VS.items[pot.id] = 4
        if combat then VS.itemCDs[pot.id] = { start = now - 30, duration = 120 } end
    end
    VS.items[NADE_LIST[1].id] = 6
    VS.items[SAPPER_ID] = 2
    VS.candles = 6
    VS.racial = { name = "Racial", icon = 136225, start = combat and (now - 20) or 0, duration = combat and 180 or 0 }
    VS.mana, VS.manaMax = combat and 3900 or 6400, 7000
    VS.fsr.start, VS.fsr.duration = now - 1.5, combat and 5 or 2
    VS.wand.active = combat
    VS.wand.start, VS.wand.duration = now - 0.6, 1.7
end

-- the pieces exactly where the HUD puts them on screen (HUD.RealSample)
local function LayoutSample(V, cfg)
    local r = cfg.resources
    local pieces = {
        { a = V.Main, mover = "prMainRow", store = cfg.mainRow, scale = cfg.mainRow.scale or 1, on = true },
        { a = V.Debuffs, mover = "prDebuffs", store = cfg.debuffRow, scale = tonumber(cfg.debuffRow.scale) or 1, on = cfg.debuffRow.enabled },
        { a = V.Reminders, mover = "prReminders", store = cfg.reminders, scale = tonumber(cfg.reminders.scale) or 1, on = cfg.reminders.enabled },
        { a = V.Mana, mover = "prMana", store = r.mana, scale = tonumber(r.mana.scale) or 1, on = r.manaBar or r.fsrBar },
        { a = V.Wand, mover = "prWand", store = r.wand, scale = tonumber(r.wand.scale) or 1, on = r.wandBar },
    }
    -- (the buff row, once this sample has one)
    if V.Buffs then
        pieces[#pieces + 1] = { a = V.Buffs, mover = "prAuraRow", store = cfg.auraRow,
            scale = tonumber(cfg.auraRow.scale) or 1,
            on = cfg.auraRow.enabled ~= false and #V.buffActive > 0 }
    end
    -- (the cast bar, once this sample has one)
    if V.CastBar then
        pieces[#pieces + 1] = { a = V.CastBar, mover = "prCastBar", store = CAST_POS, on = CastBarOn(cfg) }
    end
    HUD.RealSample(V.canvas, pieces)
end

-- the preview strip's spec picker (never saved): this HUD's spec, each
-- preset, the class baseline
local function PreviewControls(holder, P)
    if not (ns.UI and ns.UI.Dropdown) then return end
    local items = {}
    local function Items()
        wipe(items)
        items[1] = { value = "current", text = "This HUD's spec" }
        for _, r in ipairs(ROLES) do items[#items + 1] = { value = r.key, text = r.label } end
        items[#items + 1] = { value = "baseline", text = "Class baseline" }
        return items
    end
    local function Text()
        local cur = P.store.v2spec or "current"
        for _, it in ipairs(Items()) do if it.value == cur then return it.text end end
        return "This HUD's spec"
    end
    local dd = ns.UI.Dropdown(holder, { width = 150, items = Items, selected = Text,
        selectedValue = function() return P.store.v2spec or "current" end,
        onSelect = function(v)
            P.store.v2spec = (v ~= "current") and v or nil
            if P.Update then P.Update() end
        end })
    dd:SetPoint("LEFT", holder, "LEFT", 0, 0)
    if dd.SetText then dd:SetText(Text()) end
    P.store.v2specDropdown = dd
end

local function PreviewSpec()
    return {
        key = "hud.priest", title = "Priest HUD",
        width = SAMPLE_W, height = SAMPLE_H,
        modes = { { id = "combat", label = "In combat" }, { id = "ready", label = "Out of combat" } },
        controls = PreviewControls,
        build = function(canvas, P) P.store.view = NewSampleView(canvas) end,
        update = function(canvas, P)
            local V = P.store.view
            local cfg = PR.Store()
            if not (V and cfg) then return end
            if V.previewSpec ~= P.store.v2spec then
                V.previewSpec = P.store.v2spec
                for _, m in pairs(V.memo) do HUD.ForgetLayout(m) end
            end
            HUD.CheckLook()
            FillSample(V, P.mode or "combat")
            RefreshView(V)
            if not V.built then return end
            V.col = nil
            Colors(V)
            ApplyViewSizes(V, cfg)
            LayoutSample(V, cfg)
            RefreshView(V)
            TextTickView(V)
        end,
        replay = function(canvas, P)
            local V = P.store.view
            if not (V and V.built) then return end
            HUD.ReplayIcons({ V.mainIcons, V.debuffIcons, V.remindIcons, V.buffIcons }, true)
        end,
    }
end

local function EnsureTextTicker()
    if textTicker then return end
    textTicker = HUD.Ticker(0.1, TextTick)
end

local coreTicker = nil

-- High-frequency events (mana ticks, casts, bag updates) are only
-- registered while the HUD actually runs; bound below the event frame.
local RegisterHotEvents, UnregisterHotEvents

local function CoreTick()
    local cfg = PR.Store()
    if not cfg or not cfg.enabled or not S.isPriest then return end
    if dirty.spells then dirty.spells = false ResolveSpells() end
    -- the spec, half a second after the last talent event, never in a fight
    if spec.at and not S.inCombat and GetTime() - spec.at >= 0.5 then
        spec.at = nil
        local key = ReadSpec()
        if key ~= spec.key then
            spec.key = key
            for _, m in pairs(LIVE.memo) do HUD.ForgetLayout(m) end
        end
    end
    if dirty.bags then dirty.bags = false ScanItems() end
    if dirty.auras then dirty.auras = false ScanPlayerBuffs() end
    UpdateMisc()
    if dirty.targetAuras then dirty.targetAuras = false ScanTargetDebuffs() end
    UpdateSpellSnapshot()
    PR.Display:Refresh()
end

local function StartTicker()
    if coreTicker then return end
    coreTicker = HUD.Ticker(0.2, CoreTick)
    EnsureTextTicker()
    if RegisterHotEvents then RegisterHotEvents() end
    -- The world moved on while the HUD was off; rescan everything.
    dirty.auras, dirty.targetAuras, dirty.bags, dirty.spells =
        true, true, true, true
    itemCD.MarkDirty()
end

local function StopTicker()
    if coreTicker then coreTicker:Cancel() coreTicker = nil end
    if textTicker then textTicker:Cancel() textTicker = nil end
    if UnregisterHotEvents then UnregisterHotEvents() end
end

function PR:SetEnabled(on)
    local cfg = PR.Store()
    if cfg then cfg.enabled = on and true or false end
    if on and S.isPriest then
        StartTicker()
    else
        StopTicker()
        PR.Display:HideAll()
    end
end

function PR:IsActive()
    local cfg = PR.Store()
    return (cfg and cfg.enabled and S.isPriest) and true or false
end

-- Event wiring
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")

-- Hot events live only while the HUD runs (see StartTicker/StopTicker).
RegisterHotEvents = function()
    lastMana = UnitPower("player", 0) or 0
    if Hidden(lastMana) then lastMana = nil end
    ev:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    ev:RegisterEvent("BAG_UPDATE_DELAYED")
end
UnregisterHotEvents = function()
    ev:UnregisterEvent("UNIT_POWER_FREQUENT")
    ev:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    ev:UnregisterEvent("BAG_UPDATE_DELAYED")
end

ev:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if event == "PLAYER_LOGIN" then
        local _, class = UnitClass("player")
        S.isPriest = class == "PRIEST"
        if not S.isPriest then
            ev:UnregisterAllEvents()
            return
        end
        playerGUID = UnitGUID("player")
        lastMana = UnitPower("player", 0) or 0
        if Hidden(lastMana) then lastMana = nil end
        S.inCombat = InCombatLockdown() or UnitAffectingCombat("player")

        ev:RegisterEvent("PLAYER_ENTERING_WORLD")
        -- the player's auras: ZacUI's shared read says when they moved;
        -- the target's stay on UNIT_AURA
        ns.PlayerAuras.On("PriestHUD", function() dirty.auras = true end)
        ev:RegisterUnitEvent("UNIT_AURA", "target")
        ev:RegisterEvent("PLAYER_TARGET_CHANGED")
        ev:RegisterEvent("SPELLS_CHANGED")
        ev:RegisterEvent("PLAYER_REGEN_DISABLED")
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
        ev:RegisterEvent("START_AUTOREPEAT_SPELL")
        ev:RegisterEvent("STOP_AUTOREPEAT_SPELL")
        -- UNIT_POWER_FREQUENT / UNIT_SPELLCAST_SUCCEEDED /
        -- BAG_UPDATE_DELAYED register in StartTicker, only while enabled.

        -- the spec: read now when out of combat (else at the fight's end),
        -- then whenever the talents move (the events only note the time)
        local sf = CreateFrame("Frame")
        local valid = C_EventUtils and C_EventUtils.IsEventValid
        for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED",
            "TRAIT_CONFIG_UPDATED", "PLAYER_LEVEL_UP" }) do
            if not valid or valid(e) then pcall(sf.RegisterEvent, sf, e) end
        end
        sf:SetScript("OnEvent", function() spec.at = spec.at or GetTime() end)
        if S.inCombat then spec.at = GetTime() else spec.key = ReadSpec() end

        local cfg = PR.Store()
        if cfg and cfg.enabled then StartTicker() end
        HUD.Debug("PriestHUD core initialized")
    elseif event == "UNIT_POWER_FREQUENT" then
        OnManaEvent(event)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- (unit, castGUID, spellId)
        OnManaEvent(event, arg3)
    elseif event == "START_AUTOREPEAT_SPELL" then
        S.wand.active = true
        local speed = UnitRangedDamage and UnitRangedDamage("player") or 0
        if Hidden(speed) then speed = nil end   -- (hidden on WoW Forever)
        -- WA-style short wind-up: the first Shoot lands quickly, then real swings take over.
        S.wand.start = GetTime()
        S.wand.duration = (speed and speed > 0) and math.min(speed, 0.6) or 0.6
    elseif event == "STOP_AUTOREPEAT_SPELL" then
        S.wand.active = false
        S.wand.duration = 0
    elseif event == "UNIT_AURA" then
        dirty.targetAuras = true           -- target only; the player's come via ns.PlayerAuras
    elseif event == "PLAYER_TARGET_CHANGED" then
        dirty.targetAuras = true
    elseif event == "BAG_UPDATE_DELAYED" then
        dirty.bags = true
        itemCD.MarkDirty()
    elseif event == "SPELLS_CHANGED" then
        dirty.spells = true
    elseif event == "PLAYER_REGEN_DISABLED" then
        S.inCombat = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        S.inCombat = false
    elseif event == "PLAYER_ENTERING_WORLD" then
        dirty.auras, dirty.targetAuras, dirty.bags, dirty.spells =
            true, true, true, true
        itemCD.MarkDirty()
    end
end)

-- Settings page: General | Look | Animation | Position | Advanced (the
-- Priest HUD draws no text that is not a timer or a count, so its Text
-- tab is the shared HUD text), with the HUD in the preview dock.
local Check, SliderPair, CheckGrid = HUD.CheckIndent, HUD.SliderPair, HUD.CheckGrid
local function Px(v) return v .. " px" end
local function Refresh() PR.Display:Refresh() end
-- Edit Mode shows the HUD itself while its boxes are placed
if HUD.EditPreview then
    HUD.EditPreview(function() local c = PR.Store() return c and c.enabled and true or false end,
        function() return PR.preview end,
        function(v)
            PR.preview = v and true or false
            LIVE.preview = PR.preview
            Refresh()
            -- (the pieces' visibility rules stand aside while everything is shown)
            if HUD.VisibilityRefreshAll then HUD.VisibilityRefreshAll() end
        end)
end

local function Tab_General(L, cfg)
    L:Card("Priest HUD")
    L:Desc("Native port of a Priest UI WeakAura pack, styled like the Warrior and "
        .. "Paladin HUDs. Cooldown grid, target debuffs, reminders, mana + "
        .. "five-second-rule bars and a wand swing bar. Priest characters only.")
    Check(L, "Enable Priest HUD", cfg.enabled, function(v)
        PR:SetEnabled(v)
    end)
    Check(L, "Show every element on screen (test)", PR.preview and true or false, function(v)
        PR.preview = v
        LIVE.preview = v
        Refresh()
        if HUD.VisibilityRefreshAll then HUD.VisibilityRefreshAll() end
    end, nil, "Forces every enabled piece visible where it sits, to line things up. Not saved.")
    L:EndCard()

    -- a rule per piece for when it shows (cfg.visibility; nothing saved = as it always was)
    if HUD.VisibilityCard then HUD.VisibilityCard(L, cfg, "priest", PR.VIS_PIECES, PR.VisFrames) end

    -- the spec in force for the ticks below (your pick, else the talents')
    local function Role() return RoleFor(LIVE, cfg) end

    L:Card("Spec defaults")
    L:Desc("The HUD starts the way a strong player of your spec sets it up: the icons, buffs, debuffs and "
        .. "trinkets that spec watches. Anything you tick or untick stays yours.")
    -- (the talents read here too, so the page names the spec with the HUD
    -- off; never in a fight - the tick reads at its end)
    if IS_PRIEST and spec.at == nil and not (InCombatLockdown and InCombatLockdown()) then
        spec.key = ReadSpec()
    end
    local items = {}
    do
        local d = spec.key and RoleByKey(spec.key)
        items[1] = { value = "auto", text = d and ("Automatic (" .. d.label .. ")") or "Automatic (class baseline)" }
        for _, r in ipairs(ROLES) do items[#items + 1] = { value = r.key, text = r.label } end
        items[#items + 1] = { value = "baseline", text = "Class baseline" }
    end
    HUD.Dropdown(L, 240, items,
        function()
            local pick = type(cfg.v2) == "table" and cfg.v2.role or "auto"
            for _, it in ipairs(items) do if it.value == pick then return it.text end end
            return items[1].text
        end,
        function(val)
            PR:SetSpecPick(val)
            HUD.RefreshPage()
        end, "Automatic follows your talents; Class baseline shows everything the HUD always showed.")
    HUD.Check(L, HUD.UNLEARNED_LABEL, cfg.showUnlearned, function(v)
        cfg.showUnlearned = v or nil
        HUD.RefreshPage()
    end, HUD.UNLEARNED_DESC)
    HUD.Button(L, "Reset to spec defaults", 200, function()
        PR:ResetToSpec()
        HUD.RefreshPage()
    end, "Clears your own ticks on the grid, the buff row and the debuff row (and the Shadowform reminder's), "
        .. "so the spec decides them again.")
    L:EndCard()

    L:Card("Cooldown grid")
    L:Desc("Untick an icon to remove it from the grid, tick one to add it.")
    CheckGrid(L, MAIN_DEFS,
        function(def) return def.label end,
        function(def) return not Off(Role(), "main", cfg.mainRow.hidden, def) end,
        function(def, v)
            -- a tick is yours for good: true = off, false = on
            cfg.mainRow.hidden[def.key] = not v
            Refresh()
        end)
    HUD.Label(L, "Potion icon")
    HUD.Dropdown(L, 220, HUD.PotionItems(),
        function() return HUD.PotionLabel(cfg.mainRow.potionChoice) end,
        function(value)
            cfg.mainRow.potionChoice = value
            Refresh()
        end, "Which potion the grid's potion icon tracks. Automatic shows the first one in your "
            .. "bags, in the standard priority order.")
    L:EndCard()

    L:Card("Active buff row")
    L:Desc("Your own buffs with the time left (Weakened Soul: after your own shield). Its spot is "
        .. "under Position once something on it is ticked.")
    Check(L, "Show the active buff row", cfg.auraRow.enabled ~= false, function(v)
        cfg.auraRow.enabled = v
        Refresh()
    end)
    CheckGrid(L, BUFF_DEFS,
        function(def) return def.label end,
        function(def) return not Off(Role(), "buffs", cfg.auraRow.hidden, def) end,
        function(def, v)
            cfg.auraRow.hidden[def.key] = not v
            Refresh()
        end)
    L:EndCard()

    L:Card("Target debuffs")
    Check(L, "Show my debuffs on the target", cfg.debuffRow.enabled, function(v)
        cfg.debuffRow.enabled = v
        Refresh()
    end)
    for _, def in ipairs(DEBUFF_DEFS) do
        Check(L, def.label, not Off(Role(), "debuffs", cfg.debuffRow.hidden, def), function(v)
            cfg.debuffRow.hidden[def.key] = not v
            Refresh()
        end, 16)
    end
    L:EndCard()

    L:Card("Reminders")
    Check(L, "Show reminders", cfg.reminders.enabled, function(v)
        cfg.reminders.enabled = v
        Refresh()
    end)
    for _, def in ipairs(REMIND_DEFS) do
        Check(L, def.label, RemindOn(Role(), cfg.reminders, def.option), function(v)
            cfg.reminders[def.option] = v and true or false
            Refresh()
        end, 16)
    end
    L:EndCard()

    L:Card("Mana, five-second rule and wand")
    local r = cfg.resources
    Check(L, "Mana bar", r.manaBar, function(v) r.manaBar = v Refresh() end)
    Check(L, "Five-second rule / tick bar", r.fsrBar, function(v) r.fsrBar = v Refresh() end)
    Check(L, "Wand swing bar (while wanding)", r.wandBar, function(v) r.wandBar = v Refresh() end)
    L:EndCard()

    if HUD.CastBar then
        -- (an emptied table goes, so a bar switched off again leaves the save as it was)
        local function Tidy()
            if type(cfg.castbar) == "table" and next(cfg.castbar) == nil then cfg.castbar = nil end
        end
        HUD.CastBar.Card(L, {
            get = function(create) return CastCfg(cfg, create) end,
            changed = function(structure)
                Tidy()
                Refresh()
                if structure then HUD.RefreshPage() end
            end,
            sizes = function()
                Tidy()
                Refresh()
            end,
        })
    end
end

local COLOR_LABELS = {
    { "oor", "Out of range tint" }, { "timer", "Timer text" }, { "count", "Count text" },
    { "barText", "Mana value text" }, { "mana", "Mana bar" }, { "fsr", "Five-second rule bar" },
    { "wand", "Wand bar" },
}

local function Tab_Look(L, cfg)
    local r = cfg.resources
    L:Card("Cooldown grid")
    HUD.GridSettings(L, cfg.mainRow, SliderPair, Refresh, { px = Px })
    L:EndCard()

    L:Card("Rows and bars")
    SliderPair(L,
        { "Target debuff icon size", 16, 48, cfg.debuffRow.iconSize, function(v) cfg.debuffRow.iconSize = v Refresh() end, Px },
        { "Target debuff spacing", 0, 12, cfg.debuffRow.spacing or 4, function(v) cfg.debuffRow.spacing = v Refresh() end, Px })
    SliderPair(L,
        { "Active buff icon size", 14, 48, cfg.auraRow.iconSize or 25, function(v) cfg.auraRow.iconSize = v Refresh() end, Px },
        { "Active buff spacing", 0, 12, cfg.auraRow.spacing or 4, function(v) cfg.auraRow.spacing = v Refresh() end, Px })
    SliderPair(L,
        { "Reminder icon size", 20, 64, cfg.reminders.iconSize, function(v) cfg.reminders.iconSize = v Refresh() end, Px },
        { "Reminder spacing", 0, 16, cfg.reminders.spacing or 6, function(v) cfg.reminders.spacing = v Refresh() end, Px })
    SliderPair(L,
        { "Mana bar width", 100, 500, r.mana.w, function(v) r.mana.w = v PR.Display:ApplySizes() end, Px },
        { "Mana bar height", 4, 20, r.mana.h, function(v) r.mana.h = v PR.Display:ApplySizes() end, Px })
    SliderPair(L,
        { "Five-second rule strip height", 1, 10, tonumber(r.mana.fsrH) or 3, function(v)
            r.mana.fsrH = (v ~= 3) and v or nil
            PR.Display:ApplySizes()
        end, Px })
    SliderPair(L,
        { "Wand bar width", 100, 500, r.wand.w, function(v) r.wand.w = v PR.Display:ApplySizes() end, Px },
        { "Wand bar height", 4, 20, r.wand.h, function(v) r.wand.h = v PR.Display:ApplySizes() end, Px })
    L:EndCard()

    L:Card("Colours")
    local entries = {}
    for _, c in ipairs(COLOR_LABELS) do
        local key = c[1]
        entries[#entries + 1] = { c[2],
            get = function() return HUD.Col(cfg.colors[key], COLOR_DEFAULTS[key]) end,
            set = function(rr, g, b, a)
                cfg.colors[key] = { r = rr, g = g, b = b, a = a or 1 }
                LIVE.col = nil
                Colors(LIVE)
            end }
    end
    HUD.ColorGrid(L, entries)
    L:EndCard()

    -- (a glow and a border for one icon of the grid, the buffs, the debuffs)
    local WHx = ns.WarriorHUD
    if WHx and WHx.LookCard then
        local function Items(list)
            local out = {}
            for _, def in ipairs(list or {}) do out[#out + 1] = { key = def.key, label = def.label or def.key } end
            return out
        end
        local wake = function() if PR.Display and PR.Display.Refresh then PR.Display:Refresh() end end
        WHx.LookCard(L, cfg, "main", { items = Items(PR.MainIconList), picks = PR.lookPicks, wake = wake })
        WHx.LookCard(L, cfg, "buffs", { items = Items(PR.BuffList), picks = PR.lookPicks, wake = wake })
        WHx.LookCard(L, cfg, "debuffs", { items = Items(PR.DebuffList), picks = PR.lookPicks, wake = wake })
    end

    HUD.SharedLookCards(L)
end

local function Tab_Position(L, cfg)
    L:Card("Position")
    L:Desc("Every piece of the HUD is its own anchor: drag them to line up with your unit frames.")
    HUD.UnlockButton(L, "pr")
    L:Gap(4)
    HUD.ScaleSlider(L, "Cooldown grid scale", cfg.mainRow, "scale", ApplyAnchorPositions)
    -- (2026-11-19) every other piece's scale
    HUD.ScaleSlider(L, "Active buffs scale", cfg.auraRow, "scale", ApplyAnchorPositions)
    HUD.ScaleSlider(L, "Target debuffs scale", cfg.debuffRow, "scale", ApplyAnchorPositions)
    HUD.ScaleSlider(L, "Reminders scale", cfg.reminders, "scale", ApplyAnchorPositions)
    HUD.ScaleSlider(L, "Mana bar scale", cfg.resources.mana, "scale", ApplyAnchorPositions)
    HUD.ScaleSlider(L, "Wand bar scale", cfg.resources.wand, "scale", ApplyAnchorPositions)
    L:EndCard()
end

local function Tab_Advanced(L, cfg)
    L:Card("Reset")
    HUD.Button(L, "Reset colours", 150, function()
        cfg.colors = ns.CopySetting(COLOR_DEFAULTS)
        LIVE.col = nil
        Colors(LIVE)
        ns.SettingsChanged("reset")
        HUD.RefreshPage()
    end, "Puts this HUD's colours back to the defaults.")
    HUD.ResetLookButton(L)
    L:EndCard()
end

local function BuildPage(L)
    L:Header("Priest HUD",
        "Cooldown grid, your buffs, target debuffs, reminders, mana + "
        .. "five-second-rule bars and a wand swing bar, set up for your spec")
    local cfg = PR.Store()
    if not cfg then
        L:Notice("missing", "The HUD settings are not available yet.")
        return
    end
    -- fitted after every update: in the dock's strata, inside the canvas
    L:Preview(HUD.FitSpec(PreviewSpec()))
    L:Tabs({
        { id = "general", label = "General",   build = function(L2) Tab_General(L2, cfg) end },
        { id = "look",    label = "Look",      build = function(L2) Tab_Look(L2, cfg) end },
        { id = "text",    label = "Text",      build = function(L2) HUD.SharedTextCards(L2) end },
        { id = "anim",    label = "Animation", build = function(L2) HUD.SharedAnimCards(L2) end },
        { id = "pos",     label = "Position",  build = function(L2) Tab_Position(L2, cfg) end },
        { id = "adv",     label = "Advanced",  build = function(L2) Tab_Advanced(L2, cfg) end },
    })
end

HUD.RegisterPage("priest", "Priest HUD",
    "priest hud class pack weakaura cooldown grid shield power word "
    .. "inner fire fortitude spirit shadowform wand five second rule fsr "
    .. "mana bar candles debuffs reminders potion grenade sapper "
    .. "spec defaults discipline holy shadow buffs inner focus power infusion weakened soul "
    .. "shadow weaving trinkets penance prayer of mending shadowfiend " .. HUD.PAGE_KEYWORDS,
    { PRIEST = true },
    BuildPage)
