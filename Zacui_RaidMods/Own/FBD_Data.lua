-- FBD_Data - the facts ZacUI's own Barrow Deeps module is built from
-- (WoW Forever's 10-player raid, open since 9 December 2026).
-- Data only; Own\FBD.lua builds the pieces (Own\TBC_Kit.lua, T.Build).
-- Part of ZacUI (Zacui_RaidMods).
--
-- Forever has no combat log for addons, so nothing here names a log
-- line: an ability says how it is SEEN (shape: Own\FV_Casts.lua) and
-- when it comes (first: seconds from the pull; every: seconds from one
-- to the next, start to start; restart: set by another ability).
--
-- Sources (facts only - ids, names, measured timings):
--   BWF   the Forever boss-mod pack players run (its encounter ids, spell
--         ids, first-cast and repeat timings and cast lengths, as
--         published 2026-12-12)
--   GUIDE the raid guides written from the first week's kills (boss
--         names and order, what each ability does)
-- conf: how sure a row is. A boss nobody has killed yet (the three
-- behind the Vord'anaar door) is listed by name with no timers.
local ns = _G.ZacUI
local RM = ns and ns.RaidMods
local T = RM and RM.Own and RM.Own.TBC
if not (T and T.fv) then return end

T.facts.FBD = {
    name = "Barrow Deeps", short = "BD", zone = { 3052 }, src = "BWF (instance 3052)",
    bosses = {
        { short = "Chillhowl", name = "Chillhowl", enc = 3491, npc = 259867,
          timers = {
            { name = "Rime Slam", spells = { 1302623 }, role = "TANK", first = 8.0, every = 9.0, gap = 6,
              shape = { cast = { 0.3, 1.25 } }, call = false,
              restart = { { after = "Frigid Squall", secs = 11.2 } }, src = "BWF", conf = "high" },
            { name = "Snowlder Toss", spells = { 1302770 }, first = 15.1, every = 20.5, gap = 15,
              shape = { cast = { 1.25 } }, call = "SNOWLDER", say = "Boulder",
              restart = { { after = "Frigid Squall", secs = 18.0 } }, src = "BWF", conf = "high" },
            { name = "Frigid Squall", spells = { 1302882 }, first = 30.4, every = 50.0, gap = 40, prewarn = 5,
              heads = "Frigid Squall", headsSay = "Squall soon",
              shape = { channel = 10 }, call = "PULL IN - RUN OUT", say = "Run out", castText = "Frigid Squall",
              src = "BWF (a ten second pull-in)", conf = "high" },
            { name = "Furious Smash", spells = { 1304936 }, gap = 40, window = 1.5,
              shape = { cast = { 0.5, 1.25 }, len = 1.0 }, call = "SMASH", say = "Smash",
              restart = { { after = "Frigid Squall", secs = 10 } }, src = "BWF (as the squall ends)", conf = "high" },
          } },
        { short = "Tangleclaw", name = "Elder Tangleclaw", enc = 3486, npc = 259904,
          timers = {
            { name = "Chain Lightning", spells = { 1302131 }, first = 4.4, every = 12.0, gap = 8,
              shape = { cast = { 0.3 } }, call = false, src = "BWF", conf = "high" },
            { name = "Summon Totem", bar = "Totems", spells = { 1298801 }, first = 12.9, every = 42.2, gap = 15,
              shape = { yell = true }, call = "TOTEMS", say = "Totems", src = "BWF (he yells as they come)", conf = "medium" },
          } },
        { short = "Khalith", name = "Khalith the Dreadspinner", enc = 3489, npc = 259902,
          timers = {
            { name = "Dreadful Pierce", spells = { 1292327 }, role = "TANK", first = 10.0, every = 12.1, gap = 10,
              shape = { cast = { 1.1, 3.1 } }, call = false, src = "BWF", conf = "high" },
            { name = "Ruinous Blight", spells = { 1292328 }, first = 19.8, src = "BWF (the first one; no repeat stated)", conf = "medium" },
            { name = "Coiled Gallows", spells = { 1308194 }, gap = 10,
              shape = { cast = { 3.1 } }, call = "COILED GALLOWS", say = "Gallows", src = "BWF (no timing stated)", conf = "medium" },
            { name = "Fixate", spells = { 1308207 }, every = 21.0, gap = 20,
              shape = { channel = true }, call = "FIXATE - KITE", say = "Fixate", castBar = false,
              src = "BWF (the small spider; 21 s between)", conf = "medium" },
          } },
        { short = "Well", name = "Well of Sorrow", enc = 3483, npc = 259866,
          berserk = { secs = 240, src = "BWF (a four minute race)", conf = "high" },
          timers = {
            { name = "Power Overwhelming", spells = { 1311134 }, first = 10.0, every = 30.0, gap = 20,
              shape = { cast = { 2.3 } }, call = "POWER OVERWHELMING", say = "Puddles", src = "BWF", conf = "high" },
            { name = "Merciless Flood", spells = { 1293569 }, first = 20.3, every = 22.9, gap = 18,
              shape = { cast = { 1.5, 2.3 } }, call = false, src = "BWF", conf = "high" },
            { name = "Summon Tears", bar = "Adds", spells = { 1293400 }, first = 30.0, every = 40.0, gap = 30,
              shape = { plates = true }, call = "ADDS", say = "Adds", src = "BWF", conf = "high" },
          } },
        { short = "Amethrax", name = "Amethrax", enc = 3484, npc = 259907,
          timers = {
            { name = "Geode Pulse", spells = { 1305867 }, first = 5.0, every = 11.9, gap = 8,
              shape = { cast = { 1.5, 2.2 } }, call = false,
              restart = { { after = "Amethyst Attunement", stop = true }, { after = "Amethyst Expulsion", secs = 8.6 } },
              src = "BWF", conf = "high" },
            { name = "Crystal Breaker", spells = { 1322304 }, role = "TANK", every = 9.0, gap = 6,
              shape = { cast = { 0.6, 1.5 } }, call = false,
              restart = { { after = "Amethyst Attunement", secs = 8.8 }, { after = "Amethyst Expulsion", stop = true } },
              src = "BWF (the frontal, while he is attuned)", conf = "high" },
            { name = "Amethyst Attunement", spells = { 1304518 }, phase = true, first = 30.0, every = 60.0, gap = 40, window = 12,
              shape = { cast = { 2.2 } }, call = "ATTUNEMENT", say = "Attunement",
              src = "BWF (thirty seconds in, then a minute apart)", conf = "medium" },
            { name = "Amethyst Expulsion", spells = { 1305127 }, phase = true, first = 60.0, every = 60.0, gap = 40, window = 12,
              shape = { cast = { 2.2 } }, call = "EXPULSION", say = "Expulsion",
              src = "BWF (half a minute after each Attunement)", conf = "medium" },
          } },
        -- behind the Vord'anaar door (the Watchers' Brooch): no kills yet, so no timings
        { short = "Ravus", name = "Ravus and Darlissa", enc = 3485, src = "BWF (encounter id); GUIDE" },
        { short = "Del'lynar", name = "Del'lynar Songwood", enc = 3487, src = "BWF (encounter id); GUIDE" },
        { short = "Sonya", name = "Sonya Darkhallow", enc = 3490, src = "BWF (encounter id); GUIDE" },
    },
}
