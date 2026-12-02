-- CB_AskAdd - "a consumable the bars do not know just landed in your
-- bags: add it?" The bars show every consumable of their own lists you
-- carry without being asked; this is for the ones outside those lists
-- (a new or seasonal item), which until now had to be added by item ID
-- on the Items tab. Yes puts it among your own items; no is remembered
-- for that item and it is never asked about again.
-- Off unless ticked (Consumables > Items > Your own items).
-- Part of ZacUI; load order is set by the TOC.
--
-- WHAT COUNTS: an item the game files as a consumable, that has a use
-- (GetItemSpell), is not in the bars' lists, not one of your own items
-- already and not one you said no to. Only an item that ARRIVES is asked
-- about: what the bags hold at the first look of a session is taken as
-- known. One question at a time, never in a fight.
-- COST: off, nothing. On (and a bar on): BAG_UPDATE_DELAYED only starts
-- one half-second timer; the look itself walks the bags once.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local D = ns.ConsData
local CB = ns.ConsBars
if not (D and CB) then return end

local AA = {}
CB.AskAdd = AA

local CONSUMABLE = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
local WAIT = 0.5

function AA.On()
    local c = CB.Cfg()
    if c.askToAdd ~= true then return false end
    for _, key in ipairs(CB.BARS) do
        if CB.Bar(key).enabled then return true end
    end
    return false
end

local function Declined(id)
    local t = CB.Cfg().askDeclined
    return type(t) == "table" and t[id] == true
end
local function IsCustom(id)
    local t = CB.Cfg().customItems
    return type(t) == "table" and t[id] ~= nil
end
-- an item the bars could be asked about
function AA.Candidate(id)
    if type(id) ~= "number" or id <= 0 then return false end
    if D.BY_ID[id] or IsCustom(id) or Declined(id) then return false end
    local classID
    if C_Item and C_Item.GetItemInfoInstant then classID = select(6, C_Item.GetItemInfoInstant(id))
    elseif GetItemInfoInstant then classID = select(6, GetItemInfoInstant(id)) end
    if classID ~= CONSUMABLE then return false end
    local spell
    if C_Item and C_Item.GetItemSpell then spell = C_Item.GetItemSpell(id)
    elseif GetItemSpell then spell = GetItemSpell(id) end
    return spell ~= nil
end

local function Slots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function ItemAt(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    return GetContainerItemID and GetContainerItemID(bag, slot) or nil
end
-- every candidate the bags hold now: { [id] = true }
function AA.InBags()
    local out = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, Slots(bag) do
            local id = ItemAt(bag, slot)
            if id and out[id] == nil and AA.Candidate(id) then out[id] = true end
        end
    end
    return out
end

local known = nil            -- what this session has seen (nil until the first look)
local queue, asking = {}, false
AA.Queue = function() return queue end

local function Name(id)
    local name, link
    if C_Item and C_Item.GetItemInfo then name, link = C_Item.GetItemInfo(id)
    elseif GetItemInfo then name, link = GetItemInfo(id) end
    return link or name or ("Item #" .. id), name
end

function AA.Add(id)
    local c = CB.Cfg()
    if type(c.customItems) ~= "table" then c.customItems = {} end
    local _, name = Name(id)
    c.customItems[id] = { name = name or ("Item #" .. id), category = "custom" }
    if ns.SettingsChanged then ns.SettingsChanged("consbars") end
end
function AA.Decline(id)
    local c = CB.Cfg()
    if type(c.askDeclined) ~= "table" then c.askDeclined = {} end
    c.askDeclined[id] = true
end
function AA.ForgetDeclined()
    CB.Cfg().askDeclined = nil
end
function AA.DeclinedCount()
    local n = 0
    for _ in pairs(type(CB.Cfg().askDeclined) == "table" and CB.Cfg().askDeclined or {}) do n = n + 1 end
    return n
end

local Next
local function Ask(id)
    asking = true
    local function Done()
        asking = false
        Next()
    end
    local UI = ns.UI
    if not (UI and UI.Confirm) then asking = false return end
    UI.Confirm({ title = "Consumables",
        text = "Add " .. (Name(id)) .. " to the consumables bar?\n\nNo is remembered for this item.",
        acceptText = "Add",
        onAccept = function() AA.Add(id) Done() end,
        onCancel = function() AA.Decline(id) Done() end })
end
AA.Ask = Ask
Next = function()
    if asking or not AA.On() then return end
    if InCombatLockdown and InCombatLockdown() then return end       -- (PLAYER_REGEN_ENABLED comes back here)
    while #queue > 0 do
        local id = table.remove(queue, 1)
        -- (still worth asking: not answered, added or gone meanwhile)
        if AA.Candidate(id) and AA.InBags()[id] then
            Ask(id)
            return
        end
    end
end
AA.Next = Next

-- one look at the bags
function AA.Look()
    if not AA.On() then return end
    local now = AA.InBags()
    if known == nil then
        known = now            -- the first look: what is there is not new
        return
    end
    for id in pairs(now) do
        if not known[id] then
            known[id] = true
            queue[#queue + 1] = id
        end
    end
    -- an item that left the bags is new again when it comes back
    for id in pairs(known) do
        if not now[id] then known[id] = nil end
    end
    Next()
end

local ev, pending = nil, false
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(WAIT, function()
        pending = false
        pcall(AA.Look)
    end)
end
function AA.Apply()
    if not AA.On() then
        if ev then ev:UnregisterAllEvents() end
        known = nil
        wipe(queue)
        return
    end
    if not ev then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_ENABLED" then Next() else Soon() end
        end)
    end
    ev:RegisterEvent("BAG_UPDATE_DELAYED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    Soon()
end
function AA.Registered(e) return ev ~= nil and ev:IsEventRegistered(e) or false end
function AA.Reset() known = nil wipe(queue) asking = false end

do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(2, function() pcall(AA.Apply) end)
    end)
end
