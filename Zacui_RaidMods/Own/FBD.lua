-- FBD - ZacUI's own Barrow Deeps boss module (WoW Forever): what each
-- piece does. Part of ZacUI (Zacui_RaidMods). Facts in Own\FBD_Data.lua,
-- built by Own\TBC_Kit.lua (T.Build); the abilities are told apart by
-- Own\FV_Casts.lua. Chillhowl, Elder Tangleclaw, Khalith, the Well of
-- Sorrow and Amethrax have timers; the three behind the door are listed
-- and wait for their first kills.
local ns = _G.ZacUI
local RM = ns and ns.RaidMods
local T = RM and RM.Own and RM.Own.TBC
if not (T and T.fv and T.facts.FBD) then return end

T.Build("FBD")
