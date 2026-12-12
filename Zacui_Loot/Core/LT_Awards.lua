-- LT_Awards - what the loot master gave to whom, and for how much: the
-- raid's loot list, the pot so far (the GDKP prices added up), what you
-- won and what you owe.
-- Part of ZacUI; load order is set by the TOC.
--
-- ON THE WIRE (facts, not Gargul's code): action 35, content = a list of
--   { op = 1 (awarded) | 2 (changed), Award = { checksum, itemLink
--     ("item:..."), awardedTo, timestamp, GDKPCost, OS, SR, ... } }
--   { op = 3 (taken back), checksum }
-- The pot here is the GDKP prices added up. How it is split (the
-- organiser's cut, bonuses) is the loot master's to say; the even share
-- shown is only the pot over the raid's size.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local Comm = LT and LT.Comm
if not Comm then return end
local A = Comm.A

local Awards = {}
LT.Awards = Awards

local KEEP = 12 * 3600   -- an award older than this is from another raid

local function Changed()
    if LT.AwardsWindow and LT.AwardsWindow.Refresh then LT.AwardsWindow.Refresh() end
end

function Awards.Store()
    local c = LT.Char()
    if type(c.awards) ~= "table" then c.awards = {} end
    return c.awards
end

-- tonight's awards, newest first
function Awards.List()
    local out, now = {}, time()
    for _, a in pairs(Awards.Store()) do
        if now - (a.at or 0) <= KEEP then out[#out + 1] = a end
    end
    table.sort(out, function(x, y)
        if x.at ~= y.at then return x.at > y.at end
        return x.checksum < y.checksum
    end)
    return out
end

function Awards.Totals()
    local t = { pot = 0, spent = 0, items = 0, won = 0 }
    for _, a in ipairs(Awards.List()) do
        t.items = t.items + 1
        t.pot = t.pot + (a.cost or 0)
        if LT.IsMe(a.to) then
            t.won = t.won + 1
            t.spent = t.spent + (a.cost or 0)
        end
    end
    local size = IsInGroup() and GetNumGroupMembers() or 0
    t.share = size > 0 and (t.pot / size) or 0
    t.size = size
    return t
end

function Awards.Clear()
    LT.Char().awards = {}
    Changed()
end

local function Prune()
    local s, now = Awards.Store(), time()
    for k, a in pairs(s) do
        if now - (a.at or 0) > KEEP then s[k] = nil end
    end
end

local function Award(t, sender, edit)
    if type(t) ~= "table" or type(t.checksum) ~= "string" or type(t.awardedTo) ~= "string" then return end
    local id = LT.ItemID(t.itemLink)
    if not id then return end
    local s = Awards.Store()
    local had = s[t.checksum]
    local a = {
        checksum = t.checksum,
        itemID = id,
        link = had and had.link or nil,
        to = LT.Fqn(t.awardedTo),
        at = tonumber(t.timestamp) or time(),
        cost = tonumber(t.GDKPCost) or nil,
        os = t.OS and true or nil,
        sr = t.SR and true or nil,
        by = sender,
    }
    s[t.checksum] = a
    LT.Hydrate(t.itemLink, function(link)
        if link and s[t.checksum] == a then
            a.link = link
            Changed()
            if not edit and not had and LT.IsMe(a.to) then
                LT.Print("You won " .. link .. (a.cost and a.cost > 0 and (" for " .. LT.Gold(a.cost)) or "") .. ".")
            end
        end
    end)
end

Comm.On(A.broadcastAwardMutations, function(msg)
    if type(msg.content) ~= "table" then return end
    if not LT.MayRun(msg.sender) then return end
    Prune()
    for _, m in ipairs(msg.content) do
        if type(m) == "table" then
            if m.op == 3 and type(m.checksum) == "string" then
                Awards.Store()[m.checksum] = nil
            elseif (m.op == 1 or m.op == 2) and type(m.Award) == "table" then
                Award(m.Award, msg.sender, m.op == 2)
            end
        end
    end
    Changed()
end)
Awards._Award = Award   -- (tests)
