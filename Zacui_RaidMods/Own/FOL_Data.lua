-- FOL_Data - the facts ZacUI's own Onyxia's Lair module is built from on
-- WoW Forever (40 players, open since 9 December 2026).
-- Data only; Own\FOL.lua builds the pieces. Sources and fields: see
-- FBD_Data.lua. Part of ZacUI (Zacui_RaidMods).
--
-- Her casts are told by their length: Wing Buffet about a second,
-- Bellowing Roar a second and a half, Flame Breath two seconds, the
-- Deep Breath five. Which phase she is in cannot be read on Forever
-- (her health is hidden in a fight), so each ability simply runs when
-- it is seen: the Roar's countdown starts with the first Roar.
-- Not here: her lair guards' Blast Nova and Ignite Weapon in the later
-- phases. The cast reader only watches boss units, and a guard is not
-- one.
local ns = _G.ZacUI
local RM = ns and ns.RaidMods
local T = RM and RM.Own and RM.Own.TBC
if not (T and T.fv) then return end

T.facts.FOL = {
    name = "Onyxia's Lair", short = "Ony", zone = { 249 }, src = "BWF (instance 249)",
    bosses = {
        { short = "Onyxia", name = "Onyxia", enc = 1084, npc = 10184,
          timers = {
            { name = "Flame Breath", spells = { 18435 }, role = "TANK", first = 10.5, every = 12.1, gap = 5,
              shape = { cast = { 1.75, 2.6 }, len = 2.0 }, call = false, src = "BWF (12.1 s apart on the ground at the start)", conf = "medium" },
            { name = "Wing Buffet", spells = { 18500 }, role = "TANK", first = 10.5, every = 17.0, gap = 5,
              shape = { cast = { 0.5, 1.25 } }, call = false, src = "BWF", conf = "medium" },
            { name = "Deep Breath", spells = { 1297517 }, gap = 10,
              shape = { cast = { 4.2, 6.0 }, len = 5.0 }, call = "DEEP BREATH - MOVE", say = "Deep breath", color = { 1, 0.3, 0.3, 1 },
              src = "BWF (a five second cast in the air)", conf = "high" },
            { name = "Bellowing Roar", bar = "Fear", spells = { 22686 }, every = 12.1, gap = 5,
              shape = { cast = { 1.25, 1.75 }, len = 1.5 }, call = "FEAR", say = "Fear", src = "BWF (the last phase)", conf = "medium" },
          } },
    },
}
