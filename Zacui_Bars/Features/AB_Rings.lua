-- AB_Rings - rings: spells, items or macros in a circle round the cursor, on a key.
-- Part of Zacui_Bars; load order is set by the TOC (after AB_Uprank).
--
-- (2026-12-08, Zac: "finish it all" - the radial menu from the EllesmereUI
-- comparison.) ZacUIDB.bars.rings, a list of up to RG.MAX_RINGS rings:
--   { name, key, hold, size, radius, slots = { { kind, value }, ... } }
--   kind  "spell" (its name), "item" (its name or item:ID) or "macro" (one
--         of your macros, by name); up to RG.MAX_SLOTS a ring
--   key   the key that opens it ("ALT-Q"); hold: open only while it is held
-- Nothing until a ring is added (Bars > Rings).
--
-- HOW IT WORKS IN A FIGHT. The key is bound (an override binding, set out
-- of combat) to a secure button whose restricted snippet shows the ring at
-- the cursor ("$cursor") and hides it again - legal in combat, no addon code
-- runs for it. Each slot is a secure action button with its spell, item or
-- macro set out of combat; clicking it uses it and closes the ring. A ring
-- changed during a fight is set up again when the fight ends.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local AB = ns.Bars
if not AB then return end

local Print = ns.Print
local RG = {}
AB.Rings = RG

local OWN_ID = "bars_rings"
RG.MAX_RINGS, RG.MAX_SLOTS = 4, 8
RG.KINDS = { { text = "Spell", value = "spell" }, { text = "Item", value = "item" }, { text = "Macro", value = "macro" } }
RG.SIZE, RG.RADIUS = 36, 70   -- a new ring's icon size and how far its icons sit from the middle

local EMPTY = {}
local function Cfg()
    local d = ZacUIDB and ZacUIDB.bars
    local r = type(d) == "table" and d.rings
    return type(r) == "table" and r or EMPTY
end
local function Writable()
    local d = AB.DB()
    if type(d.rings) ~= "table" then d.rings = {} end
    return d.rings
end
RG.Cfg, RG.Writable = Cfg, Writable
function RG.On()
    return not (ns.FeatureOn and not ns.FeatureOn(OWN_ID))
end

-- what a slot uses, as the action button's attributes, and its icon
local function SlotUse(s)
    local v = type(s) == "table" and type(s.value) == "string" and s.value:match("^%s*(.-)%s*$") or ""
    if v == "" then return nil end
    if s.kind == "item" then return "item", "item", v end
    if s.kind == "macro" then return "macro", "macro", v end
    return "spell", "spell", v
end
function RG.Icon(s)
    local kind, _, v = SlotUse(s)
    if not kind then return nil end
    if kind == "item" then
        local id = GetItemInfoInstant and GetItemInfoInstant(v)
        return id and GetItemIcon(id) or nil
    elseif kind == "macro" then
        local _, icon = GetMacroInfo(v)
        return icon
    end
    return GetSpellTexture(v)
end

-- ============================================================
-- THE FRAMES (made out of combat, once a ring needs them)
-- ============================================================
local owner = CreateFrame("Frame")   -- holds the override bindings
local built = {}                     -- ring index -> { opener, ring, slots }

-- the opener's restricted snippet: the ring at the cursor, or away
local OPEN = [[
    local ring = self:GetFrameRef("ring")
    if self:GetAttribute("hold") then
        if down then
            ring:ClearAllPoints()
            ring:SetPoint("CENTER", "$cursor")
            ring:Show()
        else
            ring:Hide()
        end
    elseif down then
        if ring:IsShown() then
            ring:Hide()
        else
            ring:ClearAllPoints()
            ring:SetPoint("CENTER", "$cursor")
            ring:Show()
        end
    end
]]

local function Paint(b)
    for _, slot in ipairs(b.slots) do
        local s = slot._zSlot
        if slot:IsShown() and s then
            local kind, _, v = SlotUse(s)
            local start, dur = 0, 0
            if kind == "spell" then
                start, dur = GetSpellCooldown(v)
            elseif kind == "item" then
                local id = GetItemInfoInstant(v)
                if id then start, dur = C_Container.GetItemCooldown(id) end
                local n = GetItemCount(v)
                slot.count:SetText((n and n > 1) and n or "")
            end
            if (dur or 0) > 1.5 then slot.cd:SetCooldown(start, dur) else slot.cd:Clear() end
        end
    end
end

local function Build(i)
    local b = built[i]
    if b then return b end
    local ring = CreateFrame("Frame", "ZacUIRing" .. i, UIParent, "SecureHandlerStateTemplate")
    ring:SetFrameStrata("DIALOG")
    ring:Hide()
    local opener = CreateFrame("Button", "ZacUIRingOpen" .. i, UIParent, "SecureHandlerClickTemplate")
    opener:RegisterForClicks("AnyDown", "AnyUp")
    opener:SetAttribute("_onclick", OPEN)
    opener:SetFrameRef("ring", ring)
    ring.title = ns.UI.Font(ring, 12, { text = "", cat = "text", key = "white" })
    ring.title:SetPoint("CENTER")
    b = { ring = ring, opener = opener, slots = {} }
    for j = 1, RG.MAX_SLOTS do
        local slot = CreateFrame("Button", "ZacUIRing" .. i .. "Slot" .. j, ring, "SecureActionButtonTemplate")
        slot:RegisterForClicks("AnyUp")
        slot.icon = slot:CreateTexture(nil, "ARTWORK")
        slot.icon:SetAllPoints()
        slot.cd = CreateFrame("Cooldown", nil, slot, "CooldownFrameTemplate")
        slot.cd:SetAllPoints()
        -- (outlined whatever "Outlined text" says: it is over the icon)
        slot.count = ns.UI.Font(slot, 11, { text = "", cat = "text", key = "white", outline = "OUTLINE" })
        slot.count:SetPoint("BOTTOMRIGHT", -2, 2)
        -- used: the ring closes (restricted, so in a fight too)
        ring:WrapScript(slot, "OnClick", "", "self:GetParent():Hide()")
        slot:Hide()
        b.slots[j] = slot
    end
    -- its cooldowns while it shows (only reads; nothing secure)
    local acc = 0
    ring:SetScript("OnShow", function() acc = 0 Paint(b) end)
    ring:SetScript("OnUpdate", function(_, e)
        acc = acc + e
        if acc >= 0.25 then acc = 0 Paint(b) end
    end)
    built[i] = b
    return b
end

-- one ring's frames from its settings (out of combat)
local function Lay(b, r)
    local size = tonumber(r.size) or RG.SIZE
    local radius = tonumber(r.radius) or RG.RADIUS
    local used = {}
    for _, s in ipairs(type(r.slots) == "table" and r.slots or EMPTY) do
        if SlotUse(s) and #used < RG.MAX_SLOTS then used[#used + 1] = s end
    end
    local ring = b.ring
    ring:SetSize(2 * (radius + size), 2 * (radius + size))
    ring.title:SetText(r.name or "")
    b.opener:SetAttribute("hold", r.hold and true or nil)
    for j, slot in ipairs(b.slots) do
        local s = used[j]
        if s then
            local a = math.rad(90 - (j - 1) * 360 / #used)
            slot:ClearAllPoints()
            slot:SetPoint("CENTER", ring, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
            slot:SetSize(size, size)
            local ty, attr, v = SlotUse(s)
            slot:SetAttribute("type", ty)
            slot:SetAttribute("spell", nil) slot:SetAttribute("item", nil) slot:SetAttribute("macro", nil)
            slot:SetAttribute(attr, v)
            slot.icon:SetTexture(RG.Icon(s) or 134400)
            if ns.Look and ns.Look.CropIcon then ns.Look.CropIcon(slot.icon, size, size, { border = true }) end
            slot.count:SetText("")
            slot._zSlot = s
            slot:Show()
        else
            slot._zSlot = nil
            slot:SetAttribute("type", nil)
            slot:Hide()
        end
    end
    return #used
end

-- ============================================================
-- APPLY: every ring's frames and keys (out of combat; in a fight, after it)
-- ============================================================
local waiting = false
local waiter = CreateFrame("Frame")
function RG.Apply()
    if InCombatLockdown() then
        waiting = true
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    waiting = false
    waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
    ClearOverrideBindings(owner)
    local list = RG.On() and Cfg() or EMPTY
    for i = 1, RG.MAX_RINGS do
        local r = list[i]
        local b = built[i]
        if type(r) == "table" then
            b = Build(i)
            b.ring:Hide()
            local n = Lay(b, r)
            if n > 0 and type(r.key) == "string" and r.key ~= "" then
                SetOverrideBindingClick(owner, true, r.key, b.opener:GetName(), "LeftButton")
            end
        elseif b then
            b.ring:Hide()
            for _, slot in ipairs(b.slots) do slot._zSlot = nil slot:SetAttribute("type", nil) slot:Hide() end
        end
    end
    return true
end
waiter:SetScript("OnEvent", function() if waiting then RG.Apply() end end)

-- a ring's key taken by another ring: the name of that ring, else nil
function RG.KeyTakenBy(key, exceptIndex)
    for i, r in ipairs(Cfg()) do
        if i ~= exceptIndex and type(r) == "table" and r.key == key then return r.name or ("Ring " .. i) end
    end
    return nil
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function() RG.Apply() end)
if ns.OnSettingsChanged then ns.OnSettingsChanged(function() RG.Apply() end) end

-- ============================================================
-- THE PAGE: Bars > Rings
-- ============================================================
local function Changed()
    RG.Apply()
    if ns.RefreshConfig then ns.RefreshConfig() end
end

local function RingCard(L, i, r)
    local UI = ns.UI
    L:Card(r.name and r.name ~= "" and r.name or ("Ring " .. i))
    local name = UI.EditBox(L.current, { width = 220, text = r.name or "", hint = "its name (shown in the middle)",
        onChange = function(v) r.name = (v and v:match("%S")) and v or nil RG.Apply() end })
    L:Row(name, 30)
    local key = UI.KeyCapture(L.current, r.key, function(k)
        local other = RG.KeyTakenBy(k, i)
        if other then Print("Rings: " .. k .. " already opens " .. other .. ".") return end
        r.key = k
        Changed()
    end, { none = "Click here, then press its key" })
    L:Row(key, 30)
    local hold = UI.Checkbox(L.current, "Only while the key is held", r.hold == true, function(v)
        r.hold = v or nil
        RG.Apply()
    end, { tooltip = "Held: the ring shows while you hold the key; click an icon before letting go. "
        .. "Otherwise the key opens it and closes it again, and using an icon closes it." })
    L:Row(hold, 17)
    local sz = UI.Slider(L.current, { width = 200, min = 24, max = 56, step = 1, value = tonumber(r.size) or RG.SIZE,
        label = "Icon size", format = function(v) return v .. " px" end,
        onChange = function(v) r.size = v RG.Apply() end })
    local rad = UI.Slider(L.current, { width = 200, min = 40, max = 160, step = 2, value = tonumber(r.radius) or RG.RADIUS,
        label = "Ring size", format = function(v) return v .. " px" end,
        onChange = function(v) r.radius = v RG.Apply() end })
    L:Row(sz, 40)
    L:Row(rad, 40)
    r.slots = type(r.slots) == "table" and r.slots or {}
    for j, s in ipairs(r.slots) do
        local kind = UI.Dropdown(L.current, { width = 100,
            items = function() return RG.KINDS end,
            selectedValue = function() return s.kind or "spell" end,
            selected = function()
                for _, it in ipairs(RG.KINDS) do if it.value == (s.kind or "spell") then return it.text end end
                return RG.KINDS[1].text
            end,
            onSelect = function(v) s.kind = v RG.Apply() end })
        L:Row(kind, 28)
        local val = UI.EditBox(L.current, { width = 220, text = s.value or "",
            hint = (s.kind == "item" and "the item's name") or (s.kind == "macro" and "your macro's name") or "the spell's name",
            onChange = function(v) s.value = v RG.Apply() end })
        L:Row(val, 30)
        local del = UI.Button(L.current, "Remove", { width = 90, onClick = function()
            table.remove(r.slots, j)
            Changed()
        end })
        L:Row(del, 30)
    end
    if #r.slots < RG.MAX_SLOTS then
        local add = UI.Button(L.current, "Add an icon", { width = 140, onClick = function()
            r.slots[#r.slots + 1] = { kind = "spell", value = "" }
            Changed()
        end })
        L:Row(add, 30)
    end
    local drop = UI.Button(L.current, "Remove this ring", { width = 160, onClick = function()
        table.remove(Writable(), i)
        Changed()
    end })
    L:Row(drop, 30)
    L:EndCard()
end

ns.AddPageTab("bars", "rings", "Rings", function(L)
    if not RG.On() then return end
    local UI = ns.UI
    L:Card("Rings")
    L:Desc("A ring is up to " .. RG.MAX_SLOTS .. " spells, items or macros in a circle round your cursor, opened by "
        .. "a key - in a fight too. Click an icon to use it. Up to " .. RG.MAX_RINGS .. " rings; keys you give "
        .. "a ring are only taken while it has an icon.")
    local list = Cfg()
    if #list < RG.MAX_RINGS then
        local add = UI.Button(L.current, "Add a ring", { width = 140, onClick = function()
            local w = Writable()
            w[#w + 1] = { name = "Ring " .. (#w + 1), slots = {} }
            Changed()
        end })
        L:Row(add, 30)
    end
    if InCombatLockdown() then L:Desc("In a fight: changes take hold when it ends.") end
    L:EndCard()
    for i, r in ipairs(list) do
        if type(r) == "table" then RingCard(L, i, r) end
    end
end)
ns.AddMenuKeywords("bars", "rings ring radial menu wheel circle spells items macros key cursor")
