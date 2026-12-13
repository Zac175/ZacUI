-- LT_Config - the GDKP and loot master page (Loot > GDKP and loot master):
-- on/off, which windows open by themselves and their sounds, and the
-- Gargul hand-over.
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end

local LT = ns.Loot
if not (LT and LT.Cfg) then return end

local UI = ns.UI
local M = UI.M

-- the words people type that are not on the page
ns.AddMenuKeywords("loot", "window windows sound sounds flash taskbar icon open close position "
    .. "middle reset pass minimum increment gml master loot opt in group loot greed need assign")

local function Check(L, label, value, fn, desc)
    local w = UI.Checkbox(L.current, label, value and true or false, fn)
    L:Row(w, 17)
    if desc then L:Desc(desc) end
    return w
end

ns.RegisterPage("Loot", function(L)
    L:Header("GDKP and loot master", "Bid, roll and run the loot - works alongside raiders and loot masters on Gargul")
    if LT.standDown then
        L:Notice("warn", "Gargul is turned on, so ZacUI's loot windows are standing down (both would put up a "
            .. "window for every auction). Turn Gargul off to use these.")
        L:Card("Gargul")
        local b = UI.Button(L.current, "Turn Gargul off + reload", { width = 220, onClick = LT.DisableGargul })
        L:Row(b, M.BUTTON_H + 8)
        L:EndCard()
        return
    end
    local c = LT.Cfg()

    L:Card("Loot")
    Check(L, "GDKP and loot master on", c.enabled, function(v)
        c.enabled = v and true or false
        if v then LT.Start() else LT.Stop() end
    end, "When a loot master starts an auction or a roll-off - with Gargul or with ZacUI - you get the window "
        .. "for it here: the item, the time left, the top bid and the buttons to bid or roll. Your bids count "
        .. "the same as a Gargul user's. /zui loot opens whatever is running.")
    Check(L, "Flash the game's icon when one starts", c.flash, function(v) c.flash = v and true or false end,
        "Lights up the game on the taskbar, for when you are tabbed out.")
    L:EndCard()

    L:Card("GDKP auctions")
    Check(L, "Open the bid window when an auction starts", c.auction.window, function(v)
        c.auction.window = v and true or false
    end, "Off: /zui loot opens it.")
    Check(L, "Raid warning sound when an auction starts or ends", c.auction.sound, function(v)
        c.auction.sound = v and true or false
    end)
    Check(L, "Sound when you are outbid", c.auction.outbidSound, function(v)
        c.auction.outbidSound = v and true or false
    end, "Not while an auto bid is answering for you.")
    L:EndCard()

    L:Card("Multi-auctions")
    Check(L, "Open the list when a multi-auction starts", c.multi.window, function(v)
        c.multi.window = v and true or false
    end, "Every item up at once, each with its own time and top bid. Off: /zui bid opens it.")
    Check(L, "Sound when you are outbid", c.multi.outbidSound, function(v)
        c.multi.outbidSound = v and true or false
    end)
    local open = UI.Button(L.current, "Open the list", { width = 160, onClick = function()
        if LT.MultiWindow then LT.MultiWindow.Open() end
    end })
    L:Row(open, M.BUTTON_H + 8)
    UI.SetEnabled(open, LT.Multi and LT.Multi.session ~= nil, "No multi-auction is running.")
    L:EndCard()

    L:Card("Roll-offs")
    Check(L, "Open the roll window when a roll-off starts", c.rolls.window, function(v)
        c.rolls.window = v and true or false
    end, "A button for each roll the loot master takes (MS, OS ...) and the rolls so far, best first.")
    Check(L, "Raid warning sound when a roll-off starts", c.rolls.sound, function(v)
        c.rolls.sound = v and true or false
    end)
    Check(L, "Close the window once you roll", c.rolls.closeAfterRoll, function(v)
        c.rolls.closeAfterRoll = v and true or false
    end)
    L:EndCard()

    -- Gargul Master Loot (LT_MasterLoot): group loot rolled for everyone
    -- who opted in, the way the master looter set it
    if LT.MasterLoot then
        L:Card("Gargul Master Loot")
        L:Desc("A leader or assistant on Gargul can master loot through group loot: everyone opts in, and from "
            .. "then on each loot roll is answered for you the way they set it - Greed, pass so they can hand the "
            .. "item out, or wait for them to pick who gets it. ZacUI asks before you are in, and takes part "
            .. "exactly as Gargul does. It stays on until they end it or you leave the group. /zui loot gml "
            .. "prints these lines. Starting one yourself still takes Gargul.")
        Check(L, "Opt in without asking when the master looter is in my guild", c.gml.autoGuild, function(v)
            c.gml.autoGuild = v and true or false
        end, "Off: you are asked every time.")
        for _, line in ipairs(LT.MasterLoot.Status()) do L:Desc((line:gsub("^%s+", ""))) end
        L:EndCard()
    end

    L:Card("Running the loot")
    L:Desc("For the master looter, the leader or an assistant: auctions, roll-offs and multi-auctions for raiders "
        .. "on ZacUI and on Gargul alike, handing each item to its winner, the pot, and the soft reserves. "
        .. "/zui loot run opens it.")
    local run = UI.Button(L.current, "Run the loot", { width = 160, onClick = function()
        if LT.LeadWindow then LT.LeadWindow.Open() end
    end })
    L:Row(run, M.BUTTON_H + 8)
    local lc = LT.Lead and LT.Lead.Cfg()
    if lc then
        Check(L, "Raid warnings for starts, ends and winners", lc.announce, function(v) lc.announce = v and true or false end)
        Check(L, "Count down the last seconds in raid chat", lc.countdown, function(v) lc.countdown = v and true or false end)
        Check(L, "Whisper a bid that does not count", lc.tellLow, function(v) lc.tellLow = v and true or false end,
            "Tells them the least that would count.")
        Check(L, "Take bids under the minimum while nobody has bid it", lc.acceptLower, function(v)
            lc.acceptLower = v and true or false
        end, "A bid under the minimum then leads until someone bids the minimum.")
        Check(L, "Send the soft reserves to raiders who ask", lc.shareSoftRes, function(v)
            lc.shareSoftRes = v and true or false
        end, "Raiders who join (or /reload) ask for them. Reserves hidden on softres.it are only sent when you click Share.")
        local md = UI.Slider(L.current, { width = 220, min = 30, max = 900, step = 30, value = lc.multiDuration,
            label = "Multi-auction time", format = function(v) return string.format("%d:%02d", v / 60, v % 60) end,
            onChange = function(v) lc.multiDuration = v end })
        L:Row(md, 40)
    end
    L:EndCard()

    L:Card("The raid's loot")
    L:Desc("What the loot master gave to whom and for how much, the pot so far and what you spent, and the "
        .. "items you soft-reserved. The soft reserves also show on each item's tooltip and in the roll window. "
        .. "/zui loot log opens it.")
    local log = UI.Button(L.current, "Open the loot list", { width = 180, onClick = function()
        if LT.AwardsWindow then LT.AwardsWindow.Open() end
    end })
    L:Row(log, M.BUTTON_H + 8)
    local sr = LT.SoftRes and LT.SoftRes.Data()
    local forget = UI.Button(L.current, "Forget the soft reserves", { width = 200, onClick = function()
        if LT.SoftRes then LT.SoftRes.Clear() end
        LT.Print("Soft reserves forgotten. The loot master's next share brings them back.")
        ns.RefreshConfig()
    end })
    L:Row(forget, M.BUTTON_H + 8)
    UI.SetEnabled(forget, sr ~= nil, "No soft reserves have been shared with you.")
    L:EndCard()

    -- which Gargul this speaks and whether anything could not be read
    -- (LT_Comm: Gargul is another author's addon and can change)
    if LT.Comm and LT.Comm.Status then
        L:Card("Keeping up with Gargul")
        L:Desc("Gargul is someone else's addon and its messages can change with an update. ZacUI never shows a "
            .. "message it is not sure it reads right: it leaves it alone and says so in chat. /zui loot check "
            .. "prints these lines.")
        for _, line in ipairs(LT.Comm.Status()) do L:Desc(line) end
        L:EndCard()
    end

    L:Card("Where the windows open")
    L:Desc("Drag a window by its title to move it; it opens there from then on.")
    local reset = UI.Button(L.current, "Back to the middle", { width = 180, onClick = function()
        c.pos = {}
        LT.Print("The loot windows open in their first spots again.")
    end })
    L:Row(reset, M.BUTTON_H + 8)
    L:EndCard()
end)
