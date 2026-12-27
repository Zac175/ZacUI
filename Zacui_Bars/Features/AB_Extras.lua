-- AB_Extras - the pet bar, the stance bar, the bag strip, the micro menu
-- and the XP / reputation strip, each on its own ZacUI header.
-- Part of ZacUI; load order is set by the TOC.
--
-- Pet and stance buttons are built from Blizzard's templates
-- (PetActionButtonTemplate, StanceButtonTemplate) so the secure click is
-- the client's; their event wiring is dropped and the display is driven
-- from the header's events instead, which keeps them independent of the
-- stock bars this system hides. Bag slots and micro buttons are
-- Blizzard's existing buttons, moved onto a ZacUI header and laid out
-- again whenever the client re-lays them.

local ADDON_NAME = ...
-- Zacui_Bars is a part of ZacUI: one namespace, published by Core_Boot.
local ns = _G.ZacUI
if not ns then return end

-- shared state from earlier ZacUI files
local AB = ns.Bars
local Print = ns.Print
local SkinSecureIcon = ns.SkinSecureIcon
local ZUI = ns.ZUI

local function CooldownSet(cd, start, duration, enable)
    if not cd then return end
    if CooldownFrame_Set then CooldownFrame_Set(cd, start, duration, enable)
    elseif cd.SetCooldown then
        if enable and enable ~= 0 and start and duration and duration > 0 then cd:SetCooldown(start, duration)
        else cd:Clear() end
    end
end

local function Hotkey(fs, key, hidden)
    if not fs then return end
    if key and not hidden then
        fs:SetText(AB.ShortKey(key))
        fs:Show()
        fs:SetAlpha(1)
        if AB.FitKey then AB.FitKey(fs) end     -- (a name wider than its box: AB_Core)
    else
        fs:SetText("")
        fs:SetAlpha(0)
    end
end

-- Keys on a Blizzard binding name are taken onto our button by override
-- (the mouse wheel onto its own click: AB.TakeKey, AB_ActionBars).
local function OverrideKeys(header, blizzName, buttonName)
    for k = 1, select("#", GetBindingKey(blizzName)) do
        local key = select(k, GetBindingKey(blizzName))
        if key then AB.TakeKey(header, key, buttonName) end
    end
end
-- The first key on a pet or stance button: its Blizzard name, else its own
-- CLICK name (where keybind mode puts a wheel).
local function KeyOn(blizzName, buttonName)
    return GetBindingKey(blizzName) or GetBindingKey("CLICK " .. buttonName .. ":LeftButton")
end
-- A pet or stance button that takes the wheel: its stock click runs on a
-- release only, and the wheel has none (AB.WheelReady).
local function WheelReady(header, btn)
    btn:RegisterForClicks("AnyUp", AB.WHEEL .. "Down")
    AB.WheelReady(header, btn, false)
end

local function SmallBarCommon(header, cfg, buttons, size, count, initial)
    header.cfg = cfg
    if not cfg.enabled then
        UnregisterStateDriver(header, "visibility")
        header:Hide()
        AB.RegisterFade(header, { fade = false, alpha = 1 })
        return false
    end
    AB.Place(header, cfg, initial)
    AB.LayoutButtons(header, buttons, cfg, size, count)
    -- (pet and stance are plain grids of same-sized buttons: Edit Mode's
    -- box is the buttons themselves, AB.BoxOf; the bags with their narrow
    -- slots and the taller micro buttons keep the overlay)
    header._zHug = header.styled and true or nil
    for _, b in ipairs(buttons) do b:EnableMouse(not cfg.clickthrough) end
    -- pet and stance buttons wear the bar's button look (bag slots and
    -- micro buttons are the client's own art and keep it)
    if header.styled then
        for _, b in ipairs(buttons) do AB.StyleButton(b, cfg) end
    end
    header:SetAlpha(cfg.alpha or 1)
    header:Show()
    UnregisterStateDriver(header, "visibility")
    RegisterStateDriver(header, "visibility", AB.VisibilityDriver(cfg))
    AB.RegisterFade(header, cfg)
    AB.MoverFor(header, cfg, function() if ns.RefreshConfig then ns.RefreshConfig() end end)
    return true
end

-- ============================================================
-- PET BAR
-- ============================================================
local pet
local function PetUpdate()
    if not (pet and pet:IsShown()) then return end
    local usable = GetPetActionsUsable and GetPetActionsUsable()
    local cfg = pet.cfg or {}
    for i, btn in ipairs(pet.buttons) do
        local name, texture, isToken, isActive, autoCastAllowed, autoCastEnabled = GetPetActionInfo(i)
        local icon = AB.Region(btn, "icon", "Icon")
        if name then
            if isToken and texture then texture = _G[texture] or texture end
            if icon then icon:SetTexture(texture) icon:Show() end
            btn:SetChecked(isActive and true or false)
            if icon then
                if usable == false then icon:SetVertexColor(AB.UnusableTint()) else icon:SetVertexColor(1, 1, 1) end
            end
            local castable = AB.Region(btn, "AutoCastable", "AutoCastable")
            if castable then castable:SetShown(autoCastAllowed and true or false) end
            local shine = AB.Region(btn, "AutoCastShine", "Shine")
            if shine and AutoCastShine_AutoCastStart and AutoCastShine_AutoCastStop then
                if autoCastEnabled then AutoCastShine_AutoCastStart(shine) else AutoCastShine_AutoCastStop(shine) end
            elseif btn.AutoCastOverlay and btn.AutoCastOverlay.ShowAutoCastEnabled then
                pcall(btn.AutoCastOverlay.ShowAutoCastEnabled, btn.AutoCastOverlay, autoCastEnabled and true or false)
            end
            btn:SetAlpha(1)
        else
            if icon then icon:SetTexture(nil) end
            btn:SetChecked(false)
            local castable = AB.Region(btn, "AutoCastable", "AutoCastable")
            if castable then castable:Hide() end
            btn:SetAlpha(cfg.showgrid and 1 or 0)
        end
        local start, duration, enable = GetPetActionCooldown(i)
        CooldownSet(AB.Region(btn, "cooldown", "Cooldown"), start, duration, enable)
        Hotkey(btn.zHotkey, KeyOn("BONUSACTIONBUTTON" .. i, "ZacUIPetButton" .. i), cfg.hideHotkey and not AB.keyMode)
    end
end

local function PetCooldowns()
    if not (pet and pet:IsShown()) then return end
    for i, btn in ipairs(pet.buttons) do
        local start, duration, enable = GetPetActionCooldown(i)
        CooldownSet(AB.Region(btn, "cooldown", "Cooldown"), start, duration, enable)
    end
end

local function CreatePetBar()
    pet = AB.NewHeader("pet", "ZacUIPetBar", "Pet bar")
    pet.buttons = {}
    pet.styled = true
    for i = 1, 10 do
        local name = "ZacUIPetButton" .. i
        local btn = CreateFrame("CheckButton", name, pet, "PetActionButtonTemplate")
        btn:SetID(i)
        btn:UnregisterAllEvents()
        btn:SetScript("OnEvent", nil)
        btn:SetAttribute("type", "pet")
        btn:SetAttribute("action", i)
        btn.commandName = "BONUSACTIONBUTTON" .. i      -- Quick Keybind Mode binds this
        WheelReady(pet, btn)
        btn.zHotkey = AB.Region(btn, "HotKey", "HotKey")
        if AB.KitCapture then AB.KitCapture(btn) end      -- (a game look's kit: AB_Core)
        SkinSecureIcon(btn)
        local cd = AB.Region(btn, "cooldown", "Cooldown")
        if cd and cd.SetDrawEdge then cd:SetDrawEdge(false) end
        pet.buttons[i] = btn
    end
    pet:RegisterEvent("PET_BAR_UPDATE")
    pet:RegisterEvent("PET_BAR_UPDATE_COOLDOWN")
    pet:RegisterEvent("PET_BAR_UPDATE_USABLE")
    pet:RegisterEvent("PLAYER_CONTROL_LOST")
    pet:RegisterEvent("PLAYER_CONTROL_GAINED")
    pet:RegisterEvent("PLAYER_FARSIGHT_FOCUS_CHANGED")
    pet:RegisterEvent("PLAYER_ENTERING_WORLD")
    pet:RegisterEvent("UNIT_PET")
    -- only the pet's own: unfiltered, every raider's aura change walked
    -- in here just to be thrown away
    pet:RegisterUnitEvent("UNIT_FLAGS", "pet")
    pet:RegisterUnitEvent("UNIT_AURA", "pet")
    pet:RegisterEvent("PET_UI_UPDATE")
    pet:RegisterEvent("UPDATE_BINDINGS")
    -- UNIT_AURA / UNIT_FLAGS / cooldowns fire often in a fight: coalesced
    -- onto a short timer rather than redrawn per event
    pet:SetScript("OnEvent", function(self, event, unit)
        if event == "PET_BAR_UPDATE_COOLDOWN" then
            if self._cdQueued then return end
            self._cdQueued = true
            C_Timer.After(0.1, function() self._cdQueued = nil PetCooldowns() end)
            return
        end
        if (event == "UNIT_AURA" or event == "UNIT_FLAGS") and unit ~= "pet" then return end
        if event == "UNIT_PET" and unit ~= "player" then return end
        if self._upQueued then return end
        self._upQueued = true
        C_Timer.After(0.1, function() self._upQueued = nil PetUpdate() end)
    end)
    return pet
end

local function ApplyPet(profile)
    local cfg = profile.pet
    local header = pet or CreatePetBar()
    ClearOverrideBindings(header)
    if SmallBarCommon(header, cfg, header.buttons, cfg.buttonSize or AB.PET_BUTTON, 10, cfg.initial) then
        for i = 1, 10 do OverrideKeys(header, "BONUSACTIONBUTTON" .. i, "ZacUIPetButton" .. i) end
        PetUpdate()
    end
    for i = 1, 10 do AB.TakeWheelKeys(header, "ZacUIPetButton" .. i) end
end
AB.RegisterApplier(ApplyPet)

-- ============================================================
-- STANCE BAR
-- ============================================================
local stance
local function StanceUpdate()
    if not stance then return end
    local num = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    local cfg = stance.cfg or {}
    for i, btn in ipairs(stance.buttons) do
        if i <= num then
            local texture, isActive, isCastable = GetShapeshiftFormInfo(i)
            local icon = AB.Region(btn, "icon", "Icon")
            if icon then
                icon:SetTexture(texture)
                if isCastable then icon:SetVertexColor(1, 1, 1) else icon:SetVertexColor(AB.UnusableTint()) end
            end
            btn:SetChecked(isActive and true or false)
            local start, duration, enable = GetShapeshiftFormCooldown(i)
            CooldownSet(AB.Region(btn, "cooldown", "Cooldown"), start, duration, enable)
            Hotkey(btn.zHotkey, KeyOn("SHAPESHIFTBUTTON" .. i, "ZacUIStanceButton" .. i), cfg.hideHotkey and not AB.keyMode)
        end
    end
end

local function CreateStanceBar()
    stance = AB.NewHeader("stance", "ZacUIStanceBar", "Stance bar")
    stance.buttons = {}
    stance.styled = true
    for i = 1, 10 do
        local name = "ZacUIStanceButton" .. i
        local btn = CreateFrame("CheckButton", name, stance, "StanceButtonTemplate")
        btn:SetID(i)
        btn:UnregisterAllEvents()
        btn:SetScript("OnEvent", nil)
        btn.commandName = "SHAPESHIFTBUTTON" .. i       -- Quick Keybind Mode binds this
        WheelReady(stance, btn)
        btn.zHotkey = AB.Region(btn, "HotKey", "HotKey")
        if AB.KitCapture then AB.KitCapture(btn) end      -- (a game look's kit: AB_Core)
        SkinSecureIcon(btn)
        local cd = AB.Region(btn, "cooldown", "Cooldown")
        if cd and cd.SetDrawEdge then cd:SetDrawEdge(false) end
        stance.buttons[i] = btn
    end
    stance:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
    stance:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    stance:RegisterEvent("UPDATE_SHAPESHIFT_USABLE")
    stance:RegisterEvent("UPDATE_SHAPESHIFT_COOLDOWN")
    stance:RegisterEvent("PLAYER_ENTERING_WORLD")
    stance:RegisterEvent("UPDATE_BINDINGS")
    stance:SetScript("OnEvent", function(self, event)
        if event == "UPDATE_SHAPESHIFT_FORMS" or event == "PLAYER_ENTERING_WORLD" then
            -- the number of forms changed (a trainer, a talent): relayout.
            -- A loading screen re-applies everything (it also re-takes the
            -- pet and stance keys after a rebind, and the loading screen
            -- hides the cost); UPDATE_SHAPESHIFT_FORMS can also fire on a
            -- plain stance swap, so it re-applies only when the count moved.
            local num = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
            if (event == "PLAYER_ENTERING_WORLD" or num ~= stance.appliedForms)
               and not InCombatLockdown() then
                AB.ApplyAll()
            else
                StanceUpdate()
            end
            return
        end
        if self._upQueued then return end
        self._upQueued = true
        C_Timer.After(0.05, function() self._upQueued = nil StanceUpdate() end)
    end)
    return stance
end

local function ApplyStance(profile)
    local cfg = profile.stance
    local header = stance or CreateStanceBar()
    ClearOverrideBindings(header)
    local num = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    header.appliedForms = num          -- what the layout was built for
    if num == 0 then
        -- nothing to show on this class (yet): the bar stands down
        UnregisterStateDriver(header, "visibility")
        header:Hide()
        AB.RegisterFade(header, { fade = false, alpha = 1 })
        header.cfg = cfg
        return
    end
    if SmallBarCommon(header, cfg, header.buttons, cfg.buttonSize or AB.PET_BUTTON, num, cfg.initial) then
        for i = 1, num do OverrideKeys(header, "SHAPESHIFTBUTTON" .. i, "ZacUIStanceButton" .. i) end
        StanceUpdate()
    end
    for i = 1, 10 do AB.TakeWheelKeys(header, "ZacUIStanceButton" .. i) end
end
AB.RegisterApplier(ApplyStance)

-- THE PET AND STANCE KEYS, taken again whenever the keys change (AB.
-- ReassignBindings runs this after UPDATE_BINDINGS, out of combat - it
-- queues itself for after the fight). Before, they were only taken when
-- the bars were applied, so a key moved off a pet or stance button kept
-- firing that button, over whatever it had been bound to, until the next
-- loading screen. Same keys, same buttons as ApplyPet / ApplyStance.
function AB.RebindSmallBars()
    if InCombatLockdown() then return end
    if pet then
        ClearOverrideBindings(pet)
        if pet.cfg and pet.cfg.enabled then
            for i = 1, 10 do OverrideKeys(pet, "BONUSACTIONBUTTON" .. i, "ZacUIPetButton" .. i) end
        end
        for i = 1, 10 do AB.TakeWheelKeys(pet, "ZacUIPetButton" .. i) end
    end
    if stance then
        ClearOverrideBindings(stance)
        local num = stance.appliedForms or 0
        if stance.cfg and stance.cfg.enabled and num > 0 then
            for i = 1, num do OverrideKeys(stance, "SHAPESHIFTBUTTON" .. i, "ZacUIStanceButton" .. i) end
        end
        for i = 1, 10 do AB.TakeWheelKeys(stance, "ZacUIStanceButton" .. i) end
    end
end

-- ============================================================
-- BAG BAR
-- ============================================================
local bagbar
local function BagButtons(cfg)
    local list = {}
    if cfg.onebag then
        if MainMenuBarBackpackButton then list[1] = MainMenuBarBackpackButton end
        return list
    end
    if cfg.keyring and KeyRingButton then list[#list + 1] = KeyRingButton end
    for _, name in ipairs({ "CharacterBag3Slot", "CharacterBag2Slot", "CharacterBag1Slot",
                            "CharacterBag0Slot", "MainMenuBarBackpackButton" }) do
        if _G[name] then list[#list + 1] = _G[name] end
    end
    return list
end

-- the client's own bag buttons and micro menu, read just before ZacUI
-- puts Blizzard's bars away (AB.HideBlizzard): the spots a never-placed
-- bag bar / micro menu takes (AB.SeatFromStock)
function AB.CaptureStockSpots()
    AB._stock = AB._stock or {}
    local p = AB.Profile and AB.Profile()
    local bags = BagButtons((p and p.bagbar) or {})
    local l, b, r, t = AB.StockRect(bags)
    if l then AB._stock.bagbar = { l, b, r, t } end
    local list = {}
    for _, name in ipairs(AB.MICRO_BUTTONS or {}) do if _G[name] then list[#list + 1] = _G[name] end end
    l, b, r, t = AB.StockRect(list)
    if l then AB._stock.micro = { l, b, r, t } end
    -- which micro buttons the GAME shows (2026-11-15, Zac's Forever row: the
    -- character button over bar 1's last slot, the help button over the
    -- key ring). The client only puts a button in its menu when the game's
    -- rules allow it (the store, housing ...); the rest exist and stay
    -- hidden. ZacUI showed every button that exists, so its row was two
    -- buttons wider than the game's and ran over both neighbours. Read
    -- here, before ZacUI takes the buttons.
    AB._microShown = {}
    local any = false
    for _, name in ipairs(AB.MICRO_BUTTONS or {}) do
        local mb = _G[name]
        if type(mb) == "table" and mb.IsShown then
            AB._microShown[name] = mb:IsShown() and true or false
            if AB._microShown[name] then any = true end
        end
    end
    -- (none shown at all: not a reading to act on)
    if not any then AB._microShown = nil end
end

-- ============================================================
-- THE GAME'S OWN MICRO MENU AND BAG BAR UNDER A GAME LOOK ON WOW FOREVER
-- ============================================================
-- (2026-11-15, Zac on his Forever client, three times in one night: the
-- character button under bar 1's last slot, the help button under the key
-- ring, the bag slots with half a border, the gryphon on the backpack.)
-- ZacUI took the micro buttons and the bag slots off the game's frames and
-- laid them out again itself, so every rule of the game's row had to be
-- rebuilt here - which buttons the game shows, the reagent slot beside the
-- key ring, the dividers, each slot's own size - and each one missed showed
-- as an overlap. The reference UI never takes them: the micro menu and the
-- bag bar stay the game's frames, where the game laid them, and it only
-- fades the box art the look has none of and hangs the end cap on the end
-- of the row. So, under a game look on Forever (the client that draws the
-- one-row strip):
--   - the game's MicroMenu and BagsBar are left exactly as the game has
--     them: never hidden, moved, re-parented or re-laid (the game's Edit
--     Mode moves them);
--   - WoW Forever's look: nothing else - the game's own frame, dividers and
--     slots are that look;
--   - Blizzard style and Classic WoW UI: the bronze box round each (the
--     menu's BorderArt and BackgroundArt, the bag bar's BorderArt and its
--     dividers) is faded - alpha only, on the game's own regions; Classic
--     also wears the 2004 buttons and slots (AB.ClassicMicro, ClassicBagSlot,
--     region calls as before);
--   - bar 1's right end cap rides the end of the game's row (AB.KitStripEnd
--     reads AB.GameExtraRows).
-- ZacUI's own look, and every other client, are as they were: ZacUI's own
-- micro menu and bag bar. Latched for the session (a look change reloads).
function AB.GameExtras()
    local v = AB._gameExtras
    if v == nil then
        v = (_G.ZACUI_IS_FOREVER == true and AB.Kit ~= nil and AB.Kit() ~= "zacui"
            and type(_G.MicroMenu) == "table" and type(_G.BagsBar) == "table") and true or false
        AB._gameExtras = v
    end
    return v
end
local GAME_BAGS = { "KeyRingButton", "CharacterReagentBag0Slot", "CharacterBag3Slot", "CharacterBag2Slot",
                    "CharacterBag1Slot", "CharacterBag0Slot", "MainMenuBarBackpackButton" }
-- the rows the game shows now: its micro buttons, its bag buttons
function AB.GameExtraRows()
    local m, g = {}, {}
    for _, name in ipairs(AB.MICRO_BUTTONS or {}) do
        local b = _G[name]
        if type(b) == "table" and b.IsVisible and b:IsVisible() then m[#m + 1] = b end
    end
    for _, name in ipairs(GAME_BAGS) do
        local b = _G[name]
        if type(b) == "table" and b.IsVisible and b:IsVisible() then g[#g + 1] = b end
    end
    return { m, g }
end
local function FadeOut(t)
    if type(t) == "table" and t.SetAlpha then t:SetAlpha(0) end
end
local function FadeDividers(bar)
    for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
        local pool = rawget(bar, key)
        if type(pool) == "table" and pool.EnumerateActive then
            for d in pool:EnumerateActive() do FadeOut(d) end
        end
    end
end
function AB.GameBagBar()
    local bar = _G.BagsBar
    if type(bar) ~= "table" then return end
    local kit = AB.Kit()
    if kit ~= "forever" then
        FadeOut(rawget(bar, "BorderArt"))
        FadeDividers(bar)
        -- (the bar lays its dividers out again when a bag slot changes)
        if not AB._gameBagHook and type(bar.UpdateDividers) == "function" then
            AB._gameBagHook = true
            hooksecurefunc(bar, "UpdateDividers", function(self) FadeDividers(self) end)
        end
    end
    if kit == "classic" and AB.Modern2004() then
        for _, name in ipairs(GAME_BAGS) do
            local b = _G[name]
            if type(b) == "table" then AB.ClassicBagSlot(b) end
        end
    end
    -- (pop-out bags on the game's own bar: POP-OUT BAGS, further down)
    if AB.GameBagPop then AB.GameBagPop() end
end
function AB.GameMicro()
    local mm = _G.MicroMenu
    if type(mm) ~= "table" then return end
    local kit = AB.Kit()
    if kit ~= "forever" then
        FadeOut(rawget(mm, "BorderArt"))
        FadeOut(rawget(mm, "BackgroundArt"))
    end
    if kit == "classic" and AB.Modern2004() then
        for _, name in ipairs(AB.MICRO_BUTTONS or {}) do
            local b = _G[name]
            if type(b) == "table" then AB.ClassicMicro(b) end
        end
    end
    -- the game lays its menu out again (a button shown or hidden): bar 1
    -- beside it, the end cap and the XP seat at the row's new end (a moment
    -- later, once, out of combat)
    if not AB._gameMicroHook then
        AB._gameMicroHook = true
        local function Later()
            if AB._dockQueued then return end
            AB._dockQueued = true
            C_Timer.After(0.2, function()
                AB._dockQueued = nil
                AB.AfterCombat("dockrow", function()
                    if AB.DockRow then pcall(AB.DockRow) end
                    if AB.KitStripEnd then pcall(AB.KitStripEnd) end
                    if AB.StatusReseat then pcall(AB.StatusReseat) end
                end)
            end)
        end
        AB.DockLater = Later
        for _, f in ipairs({ mm, _G.MicroMenuContainer }) do
            if type(f) == "table" and type(f.Layout) == "function" then hooksecurefunc(f, "Layout", Later) end
        end
    end
end

-- ============================================================
-- POP-OUT BAGS (2026-12-02, Zac: "elesmere had like a retail bag popout
-- thing added as well i want that". Facts from EllesmereUI 10.0.5's Retail
-- Bag Skin and retail's own bag bar, nothing of theirs copied: an arrow
-- beside the backpack tucks the bag slots away and brings them back, and
-- an item picked up brings them out.)
-- Bag bar > Bags > "Bags pop out from an arrow" (cfg.popout, off until
-- ticked). The arrow sits between the bags and the backpack, a narrow
-- slot of the row, pointing the way the bags go; a click tucks them (and
-- the key ring) away or brings them back, kept in cfg.collapsed. Tucked
-- away a slot is see-through and takes no clicks, and keeps its place in
-- the row: nothing moves and nothing protected is touched, so the arrow
-- works in a fight. While an item is on the cursor they are out, to drop
-- it on a bag. This part is ZacUI's own bag bar; WoW Forever under a
-- game look keeps the game's own bar, which has the same arrow from
-- AB.GameBagPop further down.
-- ============================================================
local popArrow
local cursorItem = false
local POP_W = 16
local function PopOn(cfg)
    return cfg and cfg.enabled and cfg.popout and not cfg.onebag and true or false
end
-- which way the backpack is from the arrow: "RIGHT" / "LEFT" / "DOWN" / "UP"
local function PopSide(cfg, count)
    local perRow = AB.LayoutShape(cfg, count)
    local _, v, h = AB.AnchorOf(cfg)
    if perRow == 1 then return (v == "TOP") and "DOWN" or "UP" end
    return (h == "LEFT") and "RIGHT" or "LEFT"
end
local function PaintPop()
    if not (bagbar and bagbar.cfg and popArrow) then return end
    local cfg = bagbar.cfg
    local on = PopOn(cfg)
    local out = (not on) or (not cfg.collapsed) or cursorItem
    for _, b in ipairs(bagbar.buttons or {}) do
        if b ~= popArrow and b ~= MainMenuBarBackpackButton then
            b:SetAlpha(out and 1 or 0)
            b:EnableMouse(out and not cfg.clickthrough)
        end
    end
    if not on then return end
    -- out: it points at the backpack (tuck them in); tucked: away from it
    local side = popArrow.side or "RIGHT"
    local toward = out
    local t = popArrow.tex
    if side == "RIGHT" or side == "LEFT" then
        t:SetTexture(ns.TEX_ARROWL)
        t:SetSize(9, 14)
        local pointsLeft = (side == "LEFT") == toward
        if pointsLeft then t:SetTexCoord(0, 1, 0, 1) else t:SetTexCoord(1, 0, 0, 1) end
    else
        t:SetTexture(ns.TEX_ARROW)
        t:SetSize(14, 9)
        local pointsDown = (side == "DOWN") == toward
        if pointsDown then t:SetTexCoord(0, 1, 0, 1) else t:SetTexCoord(0, 1, 1, 0) end
    end
    local c = ns.GetColor(popArrow:IsMouseOver() and "ui" or "text", popArrow:IsMouseOver() and "accent" or "normal")
    t:SetVertexColor(c.r, c.g, c.b, 1)
end
AB.PaintBagPop = PaintPop
local function PopArrow()
    if popArrow then return popArrow end
    local a = CreateFrame("Button", "ZacUIBagPopArrow", bagbar)
    a:RegisterForClicks("LeftButtonUp")
    a.tex = a:CreateTexture(nil, "ARTWORK")
    a.tex:SetPoint("CENTER")
    a:SetScript("OnClick", function()
        local cfg = bagbar and bagbar.cfg
        if not cfg then return end
        if cfg.collapsed then cfg.collapsed = nil else cfg.collapsed = true end
        PaintPop()
        if GameTooltip:IsOwned(a) then a:GetScript("OnEnter")(a) end
    end)
    a:SetScript("OnEnter", function(self)
        local cfg = bagbar and bagbar.cfg
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Bags")
        GameTooltip:AddLine((cfg and cfg.collapsed) and "Click: bring the bags out." or "Click: tuck the bags away.", 1, 1, 1)
        GameTooltip:AddLine("An item you pick up brings them out, to drop it on a bag.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
        PaintPop()
    end)
    a:SetScript("OnLeave", function() GameTooltip:Hide() PaintPop() end)
    -- an item on the cursor: the bags out while it is there (the game
    -- version's own cursor event; one call each, nothing on a timer)
    a:SetScript("OnEvent", function()
        local was = cursorItem
        cursorItem = (GetCursorInfo and GetCursorInfo() == "item") and true or false
        if cursorItem ~= was then PaintPop() end
    end)
    pcall(a.RegisterEvent, a, "CURSOR_CHANGED")
    pcall(a.RegisterEvent, a, "CURSOR_UPDATE")
    a:Hide()
    popArrow = a
    return a
end
-- the arrow's slot narrowed after each layout (like the key ring's)
local function PopFit(cfg, size)
    if not (popArrow and popArrow:IsShown() and PopOn(cfg)) then return end
    local side = PopSide(cfg, #bagbar.buttons)
    popArrow.side = side
    size = size or 37
    if side == "RIGHT" or side == "LEFT" then popArrow:SetSize(POP_W, size) else popArrow:SetSize(size, POP_W) end
    PaintPop()
end

-- POP-OUT BAGS ON THE GAME'S OWN BAG BAR (2026-12-05, Zac, on WoW Forever
-- under Classic WoW UI: "you never did the collapable bag menu thing i told
-- you about that ellesmereui does"). It was built for ZacUI's own bag bar
-- only; on WoW Forever under a game look ZacUI keeps the game's bar, and
-- the tick box was greyed out there - the one place he plays. Same tick,
-- same saved state (cfg.popout, cfg.collapsed): an arrow of ZacUI's on the
-- seam between the backpack and the first bag. The game's buttons are
-- never moved, hidden or re-parented: tucked away they are see-through and
-- take no clicks (alpha and mouse only), so the arrow works in a fight.
-- Under WoW Forever's own look the bar's frame and dividers go with them.
-- A client whose bag bar has an arrow of its own (retail's
-- BagBarExpandToggle) keeps that one: nothing is added there.
local gameArrow
local gameCursor = false
local function GameOwnToggle()
    local t = _G.BagBarExpandToggle
    return type(t) == "table" and t.IsShown and t:IsShown() and true or false
end
AB.GameBagOwnToggle = GameOwnToggle
local function GamePopOn(cfg)
    return cfg and cfg.popout and not GameOwnToggle() and true or false
end
-- the game's bag buttons that tuck away (every one of them but the backpack)
local function GameTuckable()
    local out = {}
    for _, name in ipairs(GAME_BAGS) do
        local b = _G[name]
        if type(b) == "table" and b ~= _G.MainMenuBarBackpackButton and b.SetAlpha then out[#out + 1] = b end
    end
    return out
end
-- the bag next to the backpack, as the game has laid the row out
local function GameNeighbour(pack)
    local px, py = pack:GetCenter()
    if not px then return nil end
    local best, bestD
    for _, b in ipairs(GameTuckable()) do
        if b.IsShown and b:IsShown() then
            local x, y = b:GetCenter()
            if x then
                local d = math.abs(x - px) + math.abs(y - py)
                if not bestD or d < bestD then best, bestD = b, d end
            end
        end
    end
    return best
end
local function GamePaint()
    local profile = AB.Profile and AB.Profile()
    local cfg = profile and profile.bagbar
    local pack = _G.MainMenuBarBackpackButton
    if not (cfg and type(pack) == "table") then return end
    local on = GamePopOn(cfg)
    local out = (not on) or (not cfg.collapsed) or gameCursor
    -- (only ever touched once the tick has been on: off from the start,
    -- the game's bar is exactly as the game has it)
    if on or AB._gamePopTouched then
        AB._gamePopTouched = on or nil
        local fight = InCombatLockdown and InCombatLockdown()
        for _, b in ipairs(GameTuckable()) do
            b:SetAlpha(out and 1 or 0)
            if not (fight and b.IsProtected and b:IsProtected()) then b:EnableMouse(out) end
        end
        local bar = _G.BagsBar
        if type(bar) == "table" and AB.Kit() == "forever" then
            local art = rawget(bar, "BorderArt")
            if type(art) == "table" and art.SetAlpha then art:SetAlpha(out and 1 or 0) end
            for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
                local pool = rawget(bar, key)
                if type(pool) == "table" and pool.EnumerateActive then
                    for d in pool:EnumerateActive() do if d.SetAlpha then d:SetAlpha(out and 1 or 0) end end
                end
            end
        end
    end
    local a = gameArrow
    if not a then return end
    local near = on and pack.IsVisible and pack:IsVisible() and GameNeighbour(pack) or nil
    if not near then a:Hide() return end
    -- where: on the seam between the backpack and the bag beside it, in the
    -- buttons' own units
    local s = (pack:GetEffectiveScale() or 1) / ((UIParent:GetEffectiveScale() or 1))
    if not (s > 0) then s = 1 end
    a:SetScale(s)
    a:SetFrameStrata(pack:GetFrameStrata() or "MEDIUM")
    a:SetFrameLevel((pack:GetFrameLevel() or 1) + 6)
    local px, py = pack:GetCenter()
    local nx, ny = near:GetCenter()
    local pw, ph = pack:GetWidth() or 37, pack:GetHeight() or 37
    local side
    a:ClearAllPoints()
    if math.abs(nx - px) >= math.abs(ny - py) then
        local left = nx < px
        local gap = left and ((pack:GetLeft() or 0) - (near:GetRight() or 0)) or ((near:GetLeft() or 0) - (pack:GetRight() or 0))
        gap = math.max(0, gap)
        side = left and "RIGHT" or "LEFT"
        a:SetSize(math.max(12, math.min(POP_W, gap)), math.floor(ph * 0.62 + 0.5))
        a:SetPoint("CENTER", pack, left and "LEFT" or "RIGHT", (left and -1 or 1) * gap / 2, 0)
    else
        local above = ny > py
        local gap = above and ((near:GetBottom() or 0) - (pack:GetTop() or 0)) or ((pack:GetBottom() or 0) - (near:GetTop() or 0))
        gap = math.max(0, gap)
        side = above and "DOWN" or "UP"
        a:SetSize(math.floor(pw * 0.62 + 0.5), math.max(12, math.min(POP_W, gap)))
        a:SetPoint("CENTER", pack, above and "TOP" or "BOTTOM", 0, (above and 1 or -1) * gap / 2)
    end
    a.side = side
    a:Show()
    -- out: it points at the backpack (tuck them in); tucked: away from it
    local t = a.tex
    if side == "RIGHT" or side == "LEFT" then
        t:SetTexture(ns.TEX_ARROWL)
        t:SetSize(8, 12)
        local pointsLeft = (side == "LEFT") == out
        if pointsLeft then t:SetTexCoord(0, 1, 0, 1) else t:SetTexCoord(1, 0, 0, 1) end
    else
        t:SetTexture(ns.TEX_ARROW)
        t:SetSize(12, 8)
        local pointsDown = (side == "DOWN") == out
        if pointsDown then t:SetTexCoord(0, 1, 0, 1) else t:SetTexCoord(0, 1, 1, 0) end
    end
    local hot = a:IsMouseOver()
    local c = ns.GetColor(hot and "ui" or "text", hot and "accent" or "normal")
    t:SetVertexColor(c.r, c.g, c.b, 1)
    a.plate:SetVertexColor(0, 0, 0, hot and 0.85 or 0.6)
end
AB.PaintGameBagPop = GamePaint
function AB.GameBagPop()
    local profile = AB.Profile and AB.Profile()
    local cfg = profile and profile.bagbar
    local pack = _G.MainMenuBarBackpackButton
    if not (cfg and type(pack) == "table") then return end
    if GamePopOn(cfg) and not gameArrow then
        local a = CreateFrame("Button", "ZacUIGameBagPopArrow", UIParent)
        a:RegisterForClicks("LeftButtonUp")
        a.plate = a:CreateTexture(nil, "BACKGROUND")
        a.plate:SetAllPoints()
        a.plate:SetTexture("Interface\\Buttons\\WHITE8X8")
        a.tex = a:CreateTexture(nil, "ARTWORK")
        a.tex:SetPoint("CENTER")
        a:SetScript("OnClick", function()
            local c = AB.Profile().bagbar
            if c.collapsed then c.collapsed = nil else c.collapsed = true end
            GamePaint()
            if GameTooltip:IsOwned(a) then a:GetScript("OnEnter")(a) end
        end)
        a:SetScript("OnEnter", function(self)
            local c = AB.Profile().bagbar
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Bags")
            GameTooltip:AddLine(c.collapsed and "Click: bring the bags out." or "Click: tuck the bags away.", 1, 1, 1)
            GameTooltip:AddLine("An item you pick up brings them out, to drop it on a bag.", 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
            GamePaint()
        end)
        a:SetScript("OnLeave", function() GameTooltip:Hide() GamePaint() end)
        -- an item on the cursor: the bags out while it is there (one call
        -- each, nothing on a timer)
        a:SetScript("OnEvent", function()
            local was = gameCursor
            gameCursor = (GetCursorInfo and GetCursorInfo() == "item") and true or false
            if gameCursor ~= was then GamePaint() end
        end)
        pcall(a.RegisterEvent, a, "CURSOR_CHANGED")
        pcall(a.RegisterEvent, a, "CURSOR_UPDATE")
        a:Hide()
        gameArrow = a
        -- the game lays its bags out again, or shows / hides the backpack:
        -- the arrow follows, and what is tucked stays tucked
        local bar = _G.BagsBar
        if type(bar) == "table" and type(bar.Layout) == "function" then
            hooksecurefunc(bar, "Layout", function() GamePaint() end)
        end
        if pack.HookScript then
            pack:HookScript("OnShow", function() GamePaint() end)
            pack:HookScript("OnHide", function() GamePaint() end)
        end
    end
    if not GamePopOn(cfg) then gameCursor = false end
    GamePaint()
end

local function ApplyBagBar(profile)
    local cfg = profile.bagbar
    if AB.GameExtras() then AB.GameBagBar() return end
    if not bagbar then
        bagbar = AB.NewHeader("bagbar", "ZacUIBagBar", "Bag bar")
        bagbar.buttons = {}
        if KeyRingButton then KeyRingButton:SetScript("OnShow", nil) end
        if BagsBar and BagsBar.Layout then
            hooksecurefunc(BagsBar, "Layout", function()
                if bagbar.cfg and bagbar.cfg.enabled and not InCombatLockdown() then
                    AB.LayoutButtons(bagbar, bagbar.buttons, bagbar.cfg, 37, #bagbar.buttons)
                    PopFit(bagbar.cfg, 37)
                    AB.HugButtons(bagbar, bagbar.buttons, bagbar.cfg, #bagbar.buttons)
                end
            end)
        end
    end
    -- hand back anything held that this layout no longer uses, to where
    -- the client had it (parent and anchors remembered on first takeover)
    local keep = {}
    if cfg.enabled then for _, b in ipairs(BagButtons(cfg)) do keep[b] = true end end
    for _, b in ipairs(bagbar.buttons) do
        if not keep[b] and b.zHome then
            b:SetParent(b.zHome.parent)
            b:ClearAllPoints()
            for _, pt in ipairs(b.zHome.points) do b:SetPoint(unpack(pt)) end
            if b.zHome.w then b:SetSize(b.zHome.w, b.zHome.h) end
        end
    end
    bagbar.buttons = {}
    -- (pop-out bags: the arrow comes and goes with its tick)
    if popArrow and not PopOn(cfg) then
        popArrow:Hide()
        cursorItem = false
    end
    if not cfg.enabled then
        SmallBarCommon(bagbar, cfg, bagbar.buttons, 37, 0, cfg.initial)
        return
    end
    -- a bar never placed (a fresh install): where the client's own bag
    -- buttons sit now, before they are taken (AB.SeatFromStock)
    local seated = false
    if cfg.point == nil and AB.SeatFromStock then
        seated = AB.SeatFromStock(cfg, BagButtons(cfg), 37, "bagbar")
    end
    for i, b in ipairs(BagButtons(cfg)) do
        if not b.zHome then
            local pts = {}
            for k = 1, b:GetNumPoints() do pts[k] = { b:GetPoint(k) } end
            b.zHome = { parent = b:GetParent(), points = pts, w = b:GetWidth(), h = b:GetHeight() }
        end
        b:SetParent(bagbar)
        b:SetFrameLevel(bagbar:GetFrameLevel() + 1)
        b:Show()
        bagbar.buttons[i] = b
        -- keepNormal: on a bag slot the NormalTexture IS the bag art
        SkinSecureIcon(b, { keepNormal = true })
        -- (2026-11-10, Zac on Retail: "black border around the thing i
        -- hovered") Retail rounds a bag slot's picture with a circle mask;
        -- inside ZacUI's square slot that left black corners all round.
        -- Under ZacUI's own look the mask comes off and the picture fills
        -- the square, cropped like every icon. Region calls only.
        if not (AB.Kit and AB.Kit() ~= "zacui") then
            local mask = rawget(b, "CircleMask")
            for _, key in ipairs({ "icon", "Icon", "IconTexture" }) do
                local ic = b[key]
                if type(ic) == "table" and ic.RemoveMaskTexture then
                    if mask then pcall(ic.RemoveMaskTexture, ic, mask) end
                    if ic.GetNumMaskTextures and ic.GetMaskTexture then
                        local okN, nMask = pcall(ic.GetNumMaskTextures, ic)
                        for k = (okN and type(nMask) == "number" and nMask or 0), 1, -1 do
                            local okM, mt = pcall(ic.GetMaskTexture, ic, k)
                            if okM and mt then pcall(ic.RemoveMaskTexture, ic, mt) end
                        end
                    end
                    if ic.ClearAllPoints and ic.GetTexture and ic:GetTexture() then
                        ic:ClearAllPoints()
                        ic:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                        ic:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
                    end
                end
            end
        end
    end
    -- (pop-out bags: the arrow between the bags and the backpack)
    if PopOn(cfg) then
        local a = PopArrow()
        local n = #bagbar.buttons
        table.insert(bagbar.buttons, n, a)
        a:SetFrameLevel(bagbar:GetFrameLevel() + 1)
    end
    SmallBarCommon(bagbar, cfg, bagbar.buttons, 37, #bagbar.buttons, cfg.initial)
    PopFit(cfg, 37)
    if KeyRingButton and cfg.keyring and not cfg.onebag then
        local kb = KeyRingButton
        if AB.Kit and AB.Kit() == "zacui" then
            -- (2026-11-08, Zac: "key ring in tbc is still wrong ... icon looks
            -- bad") ZacUI's look: a square slot like the bags beside it,
            -- wearing the key ring's own bag icon, cropped like every icon
            local first = bagbar.buttons[1] ~= kb and bagbar.buttons[1] or bagbar.buttons[2]
            local s = first and first.GetHeight and first:GetHeight() or 37
            if type(s) ~= "number" or s <= 0 then s = 37 end
            kb:SetSize(s, s)
            for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture" }) do
                local t = kb[get] and kb[get](kb)
                if t and t.SetTexture then
                    t:SetTexture("Interface\\ContainerFrame\\KeyRing-Bag-Icon")
                    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", kb, "TOPLEFT", 1, -1)
                    t:SetPoint("BOTTOMRIGHT", kb, "BOTTOMRIGHT", -1, 1)
                    t:SetAlpha(1)
                    if t.SetVertexColor then
                        if get == "GetPushedTexture" then t:SetVertexColor(0.75, 0.75, 0.75, 1) else t:SetVertexColor(1, 1, 1, 1) end
                    end
                end
            end
        elseif AB.Kit and AB.Kit() == "forever" and kb.zHome and (kb.zHome.w or 0) > 0 and (kb.zHome.h or 0) > 0 then
            -- (WoW Forever's key ring is a slot of its own, 33 x 45, beside
            -- the bags: the client's own size under its own look)
            kb:SetSize(kb.zHome.w, kb.zHome.h)
        else
            kb:SetSize(18, 37)
        end
    end
    -- a game look: each bag slot at the client's own size (the backpack
    -- bigger than the bag slots, the slot art never stretched); the row
    -- stays centred on its line (LayoutButtons chains side middles)
    if AB.Kit and AB.Kit() ~= "zacui" then
        for _, b in ipairs(bagbar.buttons) do
            local hm = b.zHome
            if hm and hm.w and hm.w > 0 and hm.h and hm.h > 0 and b ~= KeyRingButton then b:SetSize(hm.w, hm.h) end
            if AB.Kit() == "classic" and AB.Modern2004() and b ~= popArrow then AB.ClassicBagSlot(b) end
        end
    end
    -- (Edit Mode's box: the slots themselves, narrow ones and all - AB.HugButtons)
    AB.HugButtons(bagbar, bagbar.buttons, cfg, #bagbar.buttons)
    -- (just seated on the client's row: centred on it at the row's real size,
    -- and once more a frame later - AB.ReSeat)
    if seated then rawset(bagbar, "_zSeated", true) end
    if seated and AB.SeatTrue then AB.SeatTrue(bagbar, cfg, bagbar.buttons, "bagbar") end
    -- (WoW Forever: the bags sit in the action bar's frame)
    if AB.KitRowArt then AB.KitRowArt(bagbar, "bagbar", bagbar.buttons) end
    -- (tucked away or out, as it was left; and a bar that had the arrow
    -- and no longer has: every slot back to plain)
    if popArrow then PaintPop() end
end
AB.RegisterApplier(ApplyBagBar)

-- ============================================================
-- CLASSIC WOW UI ON A MODERN CLIENT: THE 2004 BAG SLOTS AND MICRO MENU
-- ============================================================
-- Era and TBC draw these in the 2004 art themselves. Forever and Retail
-- draw their bronze bag borders and micro buttons (Zac 2026-11-08: "they
-- still have Forever's gold/bronze borders"), so under Classic WoW UI on
-- those clients:
--   bag slots   the vanilla bag slot: the Quickslot ring (64 on a 37
--               slot, one down) as the slot's frame, the square hilight,
--               the checked hilight while its bag is open
--   micro menu  each button's vanilla file (UI-MicroButton-<name>-Up /
--               -Down, the 32 x 40 button in the lower 40 rows of its
--               32 x 64 sheet; the shared hilight), the character
--               button's portrait in the vanilla face window (18 x 25,
--               4 under the top, texcoords 0.2-0.8 / 0.0666-0.9); a
--               button with no vanilla file (professions, the store...)
--               or a client without the file keeps its art, gone grey.
-- Region calls only (the client's buttons; some are protected). The
-- client re-sets a micro button's atlases on press and release
-- (MainMenuBarMicroButtonMixin SetPushed / SetNormal): each puts ours
-- back after it. Under every other look none of this runs.
local QUICKSLOT = "Interface\\Buttons\\UI-Quickslot2"
local HILIGHT_SQ = "Interface\\Buttons\\ButtonHilight-Square"
local CHECK_HI = "Interface\\Buttons\\CheckButtonHilight"
local MICRO_HI = "Interface\\Buttons\\UI-MicroButton-Hilight"
local MICRO_TC = { 0, 1, 24 / 64, 1 }
-- the vanilla / TBC sheet each button wears (by the client's button name)
AB.MICRO_2004 = {
    CharacterMicroButton = "Character", SpellbookMicroButton = "Spellbook", TalentMicroButton = "Talents",
    QuestLogMicroButton = "Quest", SocialsMicroButton = "Socials", WorldMapMicroButton = "World",
    MainMenuMicroButton = "MainMenu", HelpMicroButton = "Help", LFDMicroButton = "LFG",
}

function AB.Modern2004()
    local P = ns.Look and ns.Look.Panels
    return (P and P.Modern and P.Modern()) and true or false
end
local function FileOK(path)
    local P = ns.Look and ns.Look.Panels
    if P and P.FileOK then return P.FileOK(path) end
    return true
end
local function Grey(t)
    local P = ns.Look and ns.Look.Panels
    if P and P.Grey then P.Grey(t) end
end
local function IsTex(t) return type(t) == "table" and t.SetTexture ~= nil end

local function Art(t, file, tc)
    if not IsTex(t) then return end
    t:SetTexture(file)
    if t.SetTexCoord then
        if tc then t:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) else t:SetTexCoord(0, 1, 0, 1) end
    end
    if t.SetDesaturated then t:SetDesaturated(false) end
    if t.SetVertexColor then t:SetVertexColor(1, 1, 1, 1) end
end

function AB.ClassicBagSlot(b)
    if type(b) ~= "table" or b == KeyRingButton then return end
    local w, h = b:GetWidth(), b:GetHeight()
    if type(w) ~= "number" or w <= 0 then w = 37 end
    if type(h) ~= "number" or h <= 0 then h = w end
    local nt = b.GetNormalTexture and b:GetNormalTexture()
    if not IsTex(nt) then nt = rawget(b, "NormalTexture") end
    if IsTex(nt) then
        Art(nt, QUICKSLOT)
        nt:SetAlpha(1)
        nt:ClearAllPoints()
        nt:SetSize(w * 64 / 37, h * 64 / 37)
        nt:SetPoint("CENTER", b, "CENTER", 0, -h / 37)
    end
    local hl = b.GetHighlightTexture and b:GetHighlightTexture()
    if IsTex(hl) then
        Art(hl, HILIGHT_SQ)
        if hl.SetBlendMode then hl:SetBlendMode("ADD") end
        hl:ClearAllPoints() hl:SetAllPoints(b)
    end
    local sh = rawget(b, "SlotHighlightTexture")
    if IsTex(sh) then
        Art(sh, CHECK_HI)
        if sh.SetBlendMode then sh:SetBlendMode("ADD") end
        sh:ClearAllPoints() sh:SetAllPoints(b)
    end
    rawset(b, "_zKit2004", nt or true)
    -- the client puts its own border back on some updates
    if not rawget(b, "_zKit2004Hook") then
        rawset(b, "_zKit2004Hook", true)
        for _, m in ipairs({ "SetNormalAtlas", "SetNormalTexture" }) do
            if type(b[m]) == "function" then
                hooksecurefunc(b, m, function(self)
                    if AB.Kit() == "classic" and AB.Modern2004() then AB.ClassicBagSlot(self) end
                end)
            end
        end
    end
end

-- the character button's portrait in the vanilla face window
local function MicroPortrait(b, pushed)
    local pt = rawget(b, "Portrait")
    if not IsTex(pt) then return end
    local mask = rawget(b, "PortraitMask")
    if mask and pt.RemoveMaskTexture then pcall(pt.RemoveMaskTexture, pt, mask) end
    local w, h = b:GetWidth(), b:GetHeight()
    if type(w) ~= "number" or w <= 0 then w = 32 end
    if type(h) ~= "number" or h <= 0 then h = 40 end
    local kw, kh = w / 32, h / 40
    pt:ClearAllPoints()
    pt:SetSize(18 * kw, 25 * kh)
    pt:SetPoint("TOP", b, "TOP", (pushed and 1 or 0) * kw, -(pushed and 5 or 4) * kh)
    if pt.SetTexCoord then pt:SetTexCoord(0.2, 0.8, 0.0666, 0.9) end
    for _, k in ipairs({ "Shadow", "PushedShadow" }) do
        local s = rawget(b, k)
        if s and s.SetAlpha then s:SetAlpha(0) end
    end
end

function AB.ClassicMicro(b)
    if type(b) ~= "table" then return end
    local name = b.GetName and b:GetName()
    local sheet = name and AB.MICRO_2004[name]
    local base = sheet and ("Interface\\Buttons\\UI-MicroButton-" .. sheet .. "-")
    local own = base and FileOK(base .. "Up") and FileOK(base .. "Down")
    local nt = b.GetNormalTexture and b:GetNormalTexture()
    local pt = b.GetPushedTexture and b:GetPushedTexture()
    local dt = b.GetDisabledTexture and b:GetDisabledTexture()
    local ht = b.GetHighlightTexture and b:GetHighlightTexture()
    if own then
        Art(nt, base .. "Up", MICRO_TC)
        Art(pt, base .. "Down", MICRO_TC)
        Art(dt, FileOK(base .. "Disabled") and (base .. "Disabled") or (base .. "Up"), MICRO_TC)
        if dt and dt.SetDesaturated and not FileOK(base .. "Disabled") then dt:SetDesaturated(true) end
        if FileOK(MICRO_HI) then
            Art(ht, MICRO_HI, MICRO_TC)
            if ht and ht.SetBlendMode then ht:SetBlendMode("ADD") end
        end
        for _, k in ipairs({ "Background", "PushedBackground" }) do
            local x = rawget(b, k)
            if x and x.SetAlpha then x:SetAlpha(0) end
        end
        if rawget(b, "Portrait") then MicroPortrait(b, rawget(b, "_zKitPushed")) end
        rawset(b, "_zKit2004", base)
    else
        Grey(nt) Grey(pt) Grey(dt) Grey(ht)
        Grey(rawget(b, "Background")) Grey(rawget(b, "PushedBackground"))
        rawset(b, "_zKit2004", "grey")
    end
    if not rawget(b, "_zKit2004Hook") then
        rawset(b, "_zKit2004Hook", true)
        local function again(self) if AB.Kit() == "classic" and AB.Modern2004() then AB.ClassicMicro(self) end end
        for _, m in ipairs({ "SetNormal", "SetPushed", "SetNormalAtlas", "SetPushedAtlas", "SetHighlightAtlas" }) do
            if type(b[m]) == "function" then
                hooksecurefunc(b, m, function(self)
                    if m == "SetPushed" then rawset(self, "_zKitPushed", true)
                    elseif m == "SetNormal" then rawset(self, "_zKitPushed", nil) end
                    again(self)
                end)
            end
        end
    end
end

-- ============================================================
-- MICRO MENU
-- ============================================================
local micro
local MICRO_BUTTONS = {
    "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
    "QuestLogMicroButton", "SocialsMicroButton", "WorldMapMicroButton",
    "MainMenuMicroButton", "HelpMicroButton",
}
-- WoW Forever's micro menu (2026-11-07; Blizzard_MicroMenu/Camelot):
-- professions, the Legacy system, guild, the group finder, collections,
-- the adventure guide and the store sit beside the ones above. Taken in
-- Blizzard's own order on that client only (Classic's list stays as it
-- is), each only when the client has it.
if _G.ZACUI_IS_FOREVER then
    MICRO_BUTTONS = {
        "CharacterMicroButton", "ProfessionMicroButton", "SpellbookMicroButton", "TalentMicroButton",
        "LegacyMicroButton", "QuestLogMicroButton", "SocialsMicroButton", "GuildMicroButton",
        "LFDMicroButton", "WorldMapMicroButton", "CollectionsMicroButton", "EJMicroButton",
        "HelpMicroButton", "StoreMicroButton", "MainMenuMicroButton",
    }
end
-- Retail's (2026-11-07; Blizzard_MicroMenu/Mainline/MainMenuBarMicroButtons.xml
-- on the live branch): the spellbook and talents are one PlayerSpells
-- button, achievements and housing have buttons of their own, and there
-- is no world map or socials button (the map is a key, friends are in
-- the Guild & Communities window). Each only when the client has it.
if _G.ZACUI_IS_RETAIL then
    MICRO_BUTTONS = {
        "CharacterMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton", "AchievementMicroButton",
        "QuestLogMicroButton", "HousingMicroButton", "GuildMicroButton", "LFDMicroButton",
        "CollectionsMicroButton", "EJMicroButton", "HelpMicroButton", "StoreMicroButton", "MainMenuMicroButton",
    }
end
AB.MICRO_BUTTONS = MICRO_BUTTONS
-- Lays a row (or column) of micro buttons out on `header`: shared by
-- the live menu and the preview's look-alikes. Micro buttons are 32 wide
-- and 40 tall; LayoutButtons sizes square, so it sizes by width and the
-- height is put back after.
function AB.LayoutMicro(header, buttons, cfg)
    local lay = { padding = cfg.padding, rows = cfg.vertical and #buttons or 1,
                  growH = cfg.growH, growV = cfg.growV }
    AB.LayoutButtons(header, buttons, lay, 32, #buttons)
    for _, b in ipairs(buttons) do b:SetSize(32, 40) end
    if header.overlay then header.overlay:SetHeight(math.max(header.overlay:GetHeight(), 48)) end
    -- (Edit Mode's box: the buttons themselves - AB.HugButtons; the preview's
    -- look-alike has no such box and is left alone)
    if header.block then AB.HugButtons(header, buttons, lay, #buttons) end
end

local function MicroLayout()
    if not (micro and micro.cfg and micro.cfg.enabled) or InCombatLockdown() then return end
    AB.LayoutMicro(micro, micro.buttons, micro.cfg)
    -- (the row's frame art follows the buttons the game shows now)
    if AB.KitRowArt then AB.KitRowArt(micro, "micro", micro.buttons) end
end

local function ApplyMicro(profile)
    local cfg = profile.micro
    if AB.GameExtras() then AB.GameMicro() return end
    if not micro then
        micro = AB.NewHeader("micro", "ZacUIMicroMenu", "Micro menu")
        micro.buttons = {}
        -- (a game look wears the game's own menu: only the buttons the
        -- game shows - AB.CaptureStockSpots; ZacUI's look as it always was)
        local shown = (AB.Kit and AB.Kit() ~= "zacui") and AB._microShown or nil
        for _, name in ipairs(MICRO_BUTTONS) do
            local b = _G[name]
            if b and not (shown and shown[name] == false) then micro.buttons[#micro.buttons + 1] = b end
        end
        if UpdateMicroButtons then hooksecurefunc("UpdateMicroButtons", MicroLayout) end
        if UpdateMicroButtonsParent then
            hooksecurefunc("UpdateMicroButtonsParent", function(parent)
                if parent ~= micro and micro.cfg and micro.cfg.enabled then
                    C_Timer.After(0, function()
                        if not InCombatLockdown() then
                            UpdateMicroButtonsParent(micro)
                            MicroLayout()
                        end
                    end)
                end
            end)
        end
        if _G.MicroMenu and _G.MicroMenu.SetParent then
            hooksecurefunc(_G.MicroMenu, "SetParent", function(_, parent)
                if micro.cfg and micro.cfg.enabled and not InCombatLockdown() then
                    for _, b in ipairs(micro.buttons) do b:SetParent(micro) end
                    MicroLayout()
                end
            end)
        end
    end
    if not cfg.enabled then
        -- give the buttons back to whoever the client wants them on
        if micro.owned then
            local home = _G.MicroMenu or _G.MainMenuBarArtFrame or UIParent
            for _, b in ipairs(micro.buttons) do b:SetParent(home) end
            if UpdateMicroButtonsParent and _G.MicroMenu then pcall(UpdateMicroButtonsParent, _G.MicroMenu) end
            micro.owned = nil
        end
        SmallBarCommon(micro, cfg, {}, 32, 0, cfg.initial)
        return
    end
    local seated = false
    if cfg.point == nil and not micro.owned and AB.SeatFromStock then
        seated = AB.SeatFromStock(cfg, micro.buttons, 32, "micro", 40)
    end
    -- (a game look keeps each button's own art: the game's micro menu)
    local stockArt = AB.Kit and AB.Kit() ~= "zacui"
    for _, b in ipairs(micro.buttons) do
        b:SetParent(micro)
        b:SetFrameLevel(micro:GetFrameLevel() + 1)
        if not stockArt then
            if ns.HideRegions then ns.HideRegions(b:GetName(), { "Border", "Flash" }) end
            if b.Background then b.Background:SetAlpha(0) end
            if b.PushedBackground then b.PushedBackground:SetAlpha(0) end
        end
        b:Show()
    end
    -- Forever: Blizzard's menu frame keeps its bar art (BorderArt and
    -- BackgroundArt) around a grid the buttons have left; away with it
    local mm = _G.MicroMenu
    if mm then
        if type(rawget(mm, "BorderArt")) == "table" then mm.BorderArt:SetAlpha(0) end
        if type(rawget(mm, "BackgroundArt")) == "table" then mm.BackgroundArt:SetAlpha(0) end
    end
    micro.owned = true
    if UpdateMicroButtonsParent then pcall(UpdateMicroButtonsParent, micro) end
    SmallBarCommon(micro, cfg, micro.buttons, 32, #micro.buttons, cfg.initial)
    MicroLayout()
    -- Classic WoW UI on Forever / Retail: the 2004 micro buttons (after
    -- the layout: the portrait is fitted to the laid-out button)
    if stockArt and AB.Kit() == "classic" and AB.Modern2004() then
        for _, b in ipairs(micro.buttons) do AB.ClassicMicro(b) end
    end
    -- (just seated on the client's row: centred on it at the row's real size,
    -- and once more a frame later - AB.ReSeat)
    if seated then rawset(micro, "_zSeated", true) end
    if seated and AB.SeatTrue then AB.SeatTrue(micro, cfg, micro.buttons, "micro") end
    -- (WoW Forever: the micro menu sits in the action bar's frame)
    if AB.KitRowArt then AB.KitRowArt(micro, "micro", micro.buttons) end
end
AB.RegisterApplier(ApplyMicro)

-- ============================================================
-- XP / REPUTATION STRIP
-- ============================================================
local status

-- ------------------------------------------------------------
-- THE GAME'S XP BARS ON A ZacUI HOLDER (2026-11-08, Zac: "xp bar is super
-- long by default and overlap the action bar"). The bars the player sees
-- are not StatusTrackingBarManager itself but its two children,
-- MainStatusTrackingBarContainer and SecondaryStatusTrackingBarContainer.
-- Each is an Edit Mode system of its own: Edit Mode anchors it to
-- UIParent (UpdateBottomActionBarPositions stacks it over the stock main
-- bar) and sizes it to the client's full width (Forever 1192, Era / TBC
-- 1024), and the bars inside it were sized once at load. Moving and
-- sizing the manager therefore moved nothing on screen. So the containers
-- themselves are seated: anchored on the holder, sized to it, their bars,
-- 20 dividers and frame art fitted to that width.
-- Taint care: widget calls only (SetPoint / SetWidth / SetFrameStrata), out
-- of combat; no Blizzard mixin method is called and no field is written on
-- a Blizzard frame (what is remembered lives in the weak tables below).
-- Edit Mode puts a container back on its layout passes; a hook on the
-- container's SetPoint / SetSize puts it back on the holder - at once out
-- of combat, after the fight in combat, and not at all while Edit Mode is
-- open (it is the player's to move then; the seat returns when it closes).
-- ------------------------------------------------------------
local STATUS_KEYS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }
local stockFit = setmetatable({}, { __mode = "k" })   -- container -> its stock geometry
local seatHooked = setmetatable({}, { __mode = "k" })
local seat = { on = false }                            -- the holder the bars sit on, while seated
local seatBusy = false

local function StatusContainers(mgr)
    local list = {}
    if not mgr then return list end
    for _, key in ipairs(STATUS_KEYS) do
        local c = rawget(mgr, key)
        if type(c) ~= "table" then c = _G[key] end
        if type(c) == "table" and c.SetPoint and c.GetWidth then list[#list + 1] = c end
    end
    return list
end

-- the container's own art, in its groups: Forever's frame atlas, Classic's
-- main-bar strip and standalone strip (each a row of pieces end to end)
local function ArtGroups(c)
    local out = {}
    local one = rawget(c, "BarFrameTexture")
    if type(one) == "table" and one.SetWidth then out[#out + 1] = { one } end
    for _, key in ipairs({ "MainMenuBarTextures", "StandaloneTextures" }) do
        local arr = rawget(c, key)
        if type(arr) == "table" then
            local g = {}
            for _, t in ipairs(arr) do
                if type(t) == "table" and t.SetWidth then g[#g + 1] = t end
            end
            if #g > 0 then out[#out + 1] = g end
        end
    end
    return out
end
-- a piece this narrow or less is an end or a tick (Classic's 16 px left edge,
-- its 9 px cap ticks): it keeps its size; the long pieces take the rest
local ART_FIXED = 32

-- read once, before anything is changed: the container's stock width, the
-- gap its bars leave inside it, and each art piece's width
local function StockFit(c)
    local o = stockFit[c]
    if o then return o end
    local w = c:GetWidth()
    if type(w) ~= "number" or w <= 0 then return nil end
    o = { w = w, inset = 0, art = {} }
    local bars = rawget(c, "bars")
    if type(bars) == "table" then
        for _, b in pairs(bars) do
            if type(b) == "table" and b.GetWidth then
                local bw = b:GetWidth()
                if type(bw) == "number" and bw > 0 and bw <= w then o.inset = w - bw break end
            end
        end
    end
    -- each group: its long pieces stretch so the row still spans what it
    -- spanned beyond (or short of) the container's own edges
    for _, g in ipairs(ArtGroups(c)) do
        local long, pieces = 0, {}
        for _, t in ipairs(g) do
            local tw = t:GetWidth()
            if type(tw) == "number" and tw > ART_FIXED then
                pieces[t] = tw
                long = long + tw
            end
        end
        if long > 0 then o.art[#o.art + 1] = { pieces = pieces, long = long, rest = w - long } end
    end
    stockFit[c] = o
    return o
end

-- one container at `w` (its own units): the container, its bars, its art,
-- and the dividers spread evenly across it again
local function FitContainer(c, w)
    local o = StockFit(c)
    if not o then return end
    c:SetWidth(w)
    local bw = math.max(1, w - o.inset)
    local bars = rawget(c, "bars")
    if type(bars) == "table" then
        for _, b in pairs(bars) do
            if type(b) == "table" and b.SetWidth then
                b:SetWidth(bw)
                local sb = rawget(b, "StatusBar")
                if type(sb) == "table" and sb.SetWidth then sb:SetWidth(bw) end
            end
        end
    end
    for _, g in ipairs(o.art) do
        local k = math.max(0, w - g.rest) / g.long
        for t, tw in pairs(g.pieces) do t:SetWidth(tw * k) end
    end
    local pool = rawget(c, "HorizontalDividersPool")
    if type(pool) == "table" and pool.EnumerateActive then
        local divs = {}
        for d in pool:EnumerateActive() do
            local x = d.GetPoint and select(4, d:GetPoint(1)) or 0
            divs[#divs + 1] = { d = d, x = tonumber(x) or 0 }
        end
        table.sort(divs, function(a, b) return a.x < b.x end)
        local step = w / (#divs + 1)
        for i, e in ipairs(divs) do
            e.d:ClearAllPoints()
            e.d:SetPoint("LEFT", c, "LEFT", step * i, 0)
        end
    end
end

-- every container onto the holder: the main bar at its bottom, the second
-- (a watched reputation beside the XP) right above it
local function Reseat()
    local mgr = _G.StatusTrackingBarManager
    local holder = seat.holder
    if not (seat.on and mgr and holder) then return end
    if InCombatLockdown() then return AB.AfterCombat("statusSeat", Reseat) end
    seatBusy = true
    local hs = holder:GetEffectiveScale() or 1
    local below
    for _, c in ipairs(StatusContainers(mgr)) do
        local cs = c:GetEffectiveScale() or 1
        local w = seat.w * hs / ((cs > 0) and cs or 1)
        pcall(FitContainer, c, w)
        c:ClearAllPoints()
        if below then
            c:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, 0)
        else
            c:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
        end
        below = c
    end
    seatBusy = false
end

local function OnStatusMoved()
    if seatBusy or not seat.on then return end
    local em = _G.EditModeManagerFrame
    if em and em.IsShown and em:IsShown() then return end
    if InCombatLockdown() then AB.AfterCombat("statusSeat", Reseat) return end
    Reseat()
end

local function HookStatus(mgr)
    for _, c in ipairs(StatusContainers(mgr)) do
        if not seatHooked[c] then
            seatHooked[c] = true
            hooksecurefunc(c, "SetPoint", OnStatusMoved)
            if c.SetSize then hooksecurefunc(c, "SetSize", OnStatusMoved) end
        end
    end
    -- Classic scales the manager on its own layout pass (UpdateBarVisuals)
    if not seatHooked[mgr] and mgr.SetScale then
        seatHooked[mgr] = true
        hooksecurefunc(mgr, "SetScale", OnStatusMoved)
    end
    local em = _G.EditModeManagerFrame
    if em and em.HookScript and not seatHooked[em] then
        seatHooked[em] = true
        em:HookScript("OnHide", function() C_Timer.After(0, OnStatusMoved) end)
    end
end

-- the manager and its bars on `holder` at `w` (holder units). strata: the
-- seat on bar 1 sits a layer under the bar (LOW), so bar 1's gryphons draw
-- over its ends as they do over the game's own; ZacUI's strip keeps the
-- manager's own MEDIUM.
local function SeatStatus(mgr, holder, w, strata)
    seat.on, seat.holder, seat.w = true, holder, w
    mgr:SetParent(holder)
    mgr:ClearAllPoints()
    mgr:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
    if mgr.SetFrameStrata then mgr:SetFrameStrata(strata or "MEDIUM") end
    mgr:SetWidth(w)
    HookStatus(mgr)
    Reseat()
    mgr:Show()
end
AB.StatusSeat = seat   -- (read by the tests)

local function ApplyStatus(profile)
    local cfg = profile.status
    local mgr = _G.StatusTrackingBarManager
    if not status then
        status = AB.NewHeader("status", "ZacUIStatusBar", "XP / reputation bar")
        status.content = CreateFrame("Frame", nil, status)
        status.content:SetFrameLevel(status:GetFrameLevel() + 1)
    end
    status.cfg = cfg
    -- A GAME LOOK'S SEAT (2026-11-08): with ZacUI's strip off, the game's
    -- own XP / reputation bars sit on top of bar 1's chrome at its width, as
    -- the game's main bar carries them (nothing saved; ZacUI's look and a
    -- strip of ZacUI's own are never moved). Its width is bar 1's FRAME:
    -- WoW Forever's frame art reaches past the buttons (AB.KIT_FRAME), the
    -- caps-only looks' frame is the button grid.
    local seatOn, seatFrame, seatFramed
    if not cfg.enabled and mgr and cfg.kitSeat ~= false and AB.Kit and AB.Kit() ~= "zacui" then
        local b1 = AB.actionBars and AB.actionBars[1]
        seatFrame, seatFramed = AB.KitGridFrame(b1)
        seatOn = seatFrame ~= nil and b1:IsShown()
    end
    if seatOn then
        local F = AB.KIT_FRAME
        local k = ((AB.actionBars[1].cfg and AB.actionBars[1].cfg.buttonSize or AB.BUTTON) / 45)
        local left = seatFramed and (F.l * k) or 0
        local w = seatFrame:GetWidth() + (seatFramed and ((F.r - F.l) * k) or 0)
        -- (WoW Forever's row: the micro menu and the bags continue bar 1, and
        -- the game's XP bar runs over the whole row - AB.KitStripEnd says
        -- how far the row reaches past bar 1; nothing in the row: 0)
        -- (2026-12-26, Zac's picture of Small screen: the XP bar lying across
        -- the tops of the menu and the bags. It was seated on bar 1's top
        -- alone; with bar 1 smaller than the game's menu and bags - a smaller
        -- Scale, the 36 px looks - the rest of the row stands higher than bar
        -- 1 does. The strip says how far, and the seat clears all of it.)
        local rise = 0
        if AB.KitStripEnd then
            local okS, reach, up = pcall(AB.KitStripEnd)
            if okS and type(reach) == "number" and reach > 0 then
                w = w + reach
                if type(up) == "number" and up > 0 then rise = up end
            end
        end
        local lift = (seatFramed and (F.t * k) or 0) + rise
        -- bar 1's units to the holder's (bar 1 may be scaled; the holder is not)
        status:SetScale(1)
        local ss = status:GetEffectiveScale() or 1
        local u = (seatFrame:GetEffectiveScale() or ss) / ((ss > 0) and ss or 1)
        status:SetFrameStrata("LOW")
        status:ClearAllPoints()
        status:SetPoint("TOPLEFT", seatFrame, "TOPLEFT", left * u, (lift + 14 + 1) * u)
        status.content:ClearAllPoints()
        status.content:SetPoint("TOPLEFT", status, "TOPLEFT", 0, 0)
        status.content:SetSize(w * u, 14)
        SeatStatus(mgr, status.content, w * u, "LOW")
        status.owned = true
        status:SetAlpha(1)
        status:Show()
        UnregisterStateDriver(status, "visibility")
        AB.RegisterFade(status, { fade = false, alpha = 1 })
        return
    end
    status:SetFrameStrata("MEDIUM")
    if not cfg.enabled or not mgr then
        seat.on = false
        UnregisterStateDriver(status, "visibility")
        status:Hide()
        AB.RegisterFade(status, { fade = false, alpha = 1 })
        if status.owned and mgr then
            mgr:SetParent(AB.Hider() or UIParent)
            if mgr.SetFrameStrata then mgr:SetFrameStrata("MEDIUM") end
            status.owned = nil
        end
        return
    end
    local w = cfg.width or 1024
    AB.Place(status, cfg, cfg.initial)
    status.content:ClearAllPoints()
    status.content:SetPoint("TOPLEFT", status, "TOPLEFT", 0, 0)
    status.content:SetSize(w, 14)
    SeatStatus(mgr, status.content, w, "MEDIUM")
    status.owned = true
    if status.overlay then
        status.overlay:ClearAllPoints()
        status.overlay:SetPoint("TOPLEFT", status, "TOPLEFT", -4, 4)
        status.overlay:SetSize(w + 8, 22)
    end
    status:SetAlpha(cfg.alpha or 1)
    status:Show()
    UnregisterStateDriver(status, "visibility")
    RegisterStateDriver(status, "visibility", AB.VisibilityDriver(cfg))
    AB.RegisterFade(status, cfg)
    AB.MoverFor(status, cfg, function() if ns.RefreshConfig then ns.RefreshConfig() end end)
end
AB.RegisterApplier(ApplyStatus)

-- the frame after an apply (AB.ApplyAll's settle): a bar seated on the
-- client's spot this login is centred on it again at its settled size, and
-- the game's XP bars are seated again at the row's settled width
function AB.ReSeat()
    for _, key in ipairs({ "micro", "bagbar" }) do
        local h = AB.headers and AB.headers[key]
        if h and rawget(h, "_zSeated") then
            -- (once: from here on the bar is the player's to move)
            rawset(h, "_zSeated", nil)
            if h.cfg and h.cfg.enabled ~= false and AB.SeatTrue then AB.SeatTrue(h, h.cfg, h.buttons, key) end
        end
    end
end
function AB.StatusReseat()
    if not (status and AB.Kit and AB.Kit() ~= "zacui") then return end
    local ok, p = pcall(AB.Profile)
    if ok and type(p) == "table" then ApplyStatus(p) end
end
