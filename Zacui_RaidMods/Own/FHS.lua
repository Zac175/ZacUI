-- FHS - ZacUI's own Hyjal Summit boss module (WoW Forever): what each
-- piece does. Part of ZacUI (Zacui_RaidMods). Facts in Own\FHS_Data.lua,
-- built by Own\TBC_Kit.lua (T.Build); the abilities are told apart by
-- Own\FV_Casts.lua. All thirteen encounters, from Bandalar to the Wild
-- King.
local ns = _G.ZacUI
local RM = ns and ns.RaidMods
local T = RM and RM.Own and RM.Own.TBC
if not (T and T.fv and T.facts.FHS) then return end

T.Build("FHS")
