-- FOL - ZacUI's own Onyxia's Lair boss module on WoW Forever: what each
-- piece does. Part of ZacUI (Zacui_RaidMods). Facts in Own\FOL_Data.lua,
-- built by Own\TBC_Kit.lua (T.Build); her casts are told apart by
-- Own\FV_Casts.lua. This is the last of Forever's raid files, so it also
-- hands the settings page its samples.
local ns = _G.ZacUI
local RM = ns and ns.RaidMods
local T = RM and RM.Own and RM.Own.TBC
if not (T and T.fv and T.facts.FOL) then return end

T.Build("FOL")

T.Samples({
    warnings = { { id = "SW:[Chillhowl] Frigid Squall PreWarn", left = 3, dur = 5 } },
    callouts = { { id = "SA:[Chillhowl] Frigid Squall", left = 2, dur = 3 },
        { id = "SA:[Onyxia] Deep Breath", left = 2.4, dur = 3 } },
    bars = { { id = "BT:[BD] Boss Timers", left = 18.5, dur = 50 } },
}, { { "Frigid Squall", 134400, 1302882 }, { "Deep Breath", 134400, 1297517 }, alert = "DEEP BREATH - MOVE" })
