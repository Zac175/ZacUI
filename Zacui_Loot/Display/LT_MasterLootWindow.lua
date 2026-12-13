-- LT_MasterLootWindow - the question a raider gets when a leader or an
-- assistant starts Gargul Master Loot: opt in, or decline.
-- Part of ZacUI; load order is set by the TOC.

local ADDON_NAME = ...
local ns = _G.ZacUI
if not ns then return end
local LT = ns.Loot
local ML = LT and LT.MasterLoot
if not ML then return end

local UI = ns.UI

local Win = {}
LT.MasterLootWindow = Win

local WIDTH = 400
local CHECK_H = 24
local frame
local asking       -- { sessionID, fn, always }: the question on screen
local waiting = {} -- questions behind it (a second leader or assistant asking), oldest first
local Show

local function Build()
    local f = UI.Popup("ZacUILootMasterLoot", WIDTH, 220, "Gargul Master Loot", { strata = "DIALOG", close = false })
    f.message = UI.PopupText(f, "body", { justify = "LEFT", width = WIDTH - 2 * f.pad })
    f.message:SetPoint("TOPLEFT", f, "TOPLEFT", f.pad, -f.headerHeight)
    f.always = UI.Checkbox(f, "Always opt in when the master looter is in my guild", false, function(v)
        if asking then asking.always = v and true or false end
    end)
    f.always:SetPoint("TOPLEFT", f.message, "BOTTOMLEFT", 0, -10)
    UI.Tooltip(f.always, "Always opt in for guild master looters",
        "Settings > Loot > Gargul Master Loot changes this later.")
    local function Done(yes)
        local a = asking
        asking = nil
        UI.CloseWindow(f)
        if not a then return end
        if yes and a.always then
            local c = LT.Cfg()
            if c and c.gml then c.gml.autoGuild = true end
        end
        a.fn(yes)
        Show()
    end
    f:SetButtons({
        { text = "Decline", onClick = function() Done(false) end },
        { text = "Opt in", kind = "primary", onClick = function() Done(true) end },
    })
    -- closed any other way (Escape): the master looter is told "declined"
    -- rather than left waiting
    f:HookScript("OnHide", function()
        local a = asking
        asking = nil
        if a then
            a.fn(false)
            Show()
        end
    end)
    return f
end

-- the next question that is waiting, if none is up
function Show()
    if asking then return end
    local q = table.remove(waiting, 1)
    if not q then return end
    -- opted in to another session meanwhile: no question, the answer is
    -- "already in one" (LT_MasterLoot answers that to an opt-in)
    if ML.Active() then
        q.fn(true)
        return Show()
    end
    if not frame then frame = Build() end
    local info, fn = q.info, q.fn
    local who = LT.Colored(info.masterLooter)
    frame.message:SetText(who .. " wants to master loot through group loot.\n\n"
        .. "If you opt in, ZacUI answers every loot roll for you the way " .. who .. " set it: depending on the item "
        .. "it Greeds, passes so " .. who .. " can hand the item out, or waits for " .. who .. " to pick who gets it. "
        .. "The roll boxes go by themselves.\n\n"
        .. "It stays on until " .. who .. " ends it or you leave the group.")
    frame.always:SetShown(info.guild and true or false)
    if frame.always.SetChecked then frame.always:SetChecked(false) end
    local ok, h = pcall(frame.message.GetStringHeight, frame.message)
    h = math.ceil((ok and type(h) == "number") and h or 0)
    frame:FitHeight(math.max(h, 60) + (info.guild and (CHECK_H + 10) or 0))
    asking = { sessionID = info.sessionID, fn = fn, always = false }
    UI.OpenWindow(frame)
end

-- info = { sessionID, masterLooter, guild }; fn(true | false) once.
-- One question at a time: another one waits its turn.
function Win.Ask(info, fn)
    waiting[#waiting + 1] = { info = info, fn = fn }
    Show()
end

-- the master looter gave up on it: the question goes, unanswered
-- (sessionID nil: whichever is up)
function Win.Hide(sessionID)
    if sessionID then
        for i = #waiting, 1, -1 do
            if waiting[i].info.sessionID == sessionID then table.remove(waiting, i) end
        end
    end
    if not (frame and asking) then return end
    if sessionID and asking.sessionID ~= sessionID then return end
    asking = nil
    UI.CloseWindow(frame)
    Show()
end

-- the session started, was confirmed or ended: the Loot page shows it
function Win.Changed()
    local page = _G.ZacUIConfigFrame
    if ns.RefreshConfig and page and page:IsShown() then ns.RefreshConfig() end
end

Win._Frame = function() return frame end        -- (tests)
Win._Asking = function() return asking end
