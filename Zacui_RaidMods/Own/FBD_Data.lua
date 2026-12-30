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
--         published 2026-12-27: all nine bosses, corrected against the
--         kills since the raid opened)
--   GUIDE the raid guides written from the first week's kills (boss
--         names and order, what each ability does)
-- conf: how sure a row is.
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
              shape = { cast = { 1.25 }, len = 1.5 }, call = "SNOWLDER", say = "Boulder",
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
            { name = "Chain Lightning", spells = { 1302131 }, first = 4.3, every = 12.1, gap = 8,
              shape = { cast = { 0.3 } }, call = false, src = "BWF", conf = "high" },
            { name = "Summon Totem", bar = "Totems", spells = { 1298801 }, first = 13.0, every = 42.4, gap = 15,
              shape = { yell = true }, call = "TOTEMS", say = "Totems", src = "BWF (he yells as they come)", conf = "medium" },
          } },
        { short = "Khalith", name = "Khalith the Dreadspinner", enc = 3489, npc = 259902,
          timers = {
            { name = "Dreadful Pierce", spells = { 1292327 }, role = "TANK", first = 10.0, every = 12.1, gap = 10,
              shape = { cast = { 1.1, 2.3 }, len = 2.0 }, call = false, src = "BWF (Arrax: a two second cast)", conf = "high" },
            { name = "Ruinous Blight", bar = "Poison", spells = { 1292328 }, first = 20.55, every = 25.54, loop = true, call = false,
              src = "BWF (on the clock while Arrax lives)", conf = "medium" },
            { name = "Coiled Gallows", bar = "Web", spells = { 1308194 }, gap = 10,
              shape = { cast = { 2.3 } }, call = "WEB", say = "Web", src = "BWF (Khalith's long cast; no timing stated)", conf = "medium" },
            { name = "Fixate", spells = { 1308207 }, every = 21.0, gap = 10,
              shape = { channel = true }, call = "FIXATE - KITE", say = "Fixate", castBar = false,
              src = "BWF (21 s between)", conf = "medium" },
          } },
        { short = "Well", name = "Well of Sorrow", enc = 3483, npc = 259866,
          berserk = { secs = 300, src = "BWF (a five minute race)", conf = "high" },
          timers = {
            { name = "Power Overwhelming", spells = { 1311134 }, first = 10.0, every = 30.0, gap = 20,
              shape = { cast = { 2.5 } }, call = "POWER OVERWHELMING", say = "Spread", src = "BWF", conf = "high" },
            { name = "Merciless Flood", spells = { 1293569 }, first = 20.3, every = 22.6, gap = 18,
              shape = { cast = { 1.5, 2.5 }, len = 2.0 }, call = false, src = "BWF (a two second cast)", conf = "high" },
            { name = "Summon Tears", bar = "Adds", spells = { 1293400 }, first = 30.0, every = 40.0, gap = 30,
              shape = { plates = true }, call = "ADDS", say = "Adds", src = "BWF", conf = "high" },
          } },
        { short = "Amethrax", name = "Amethrax", enc = 3484, npc = 259907,
          timers = {
            { name = "Geode Pulse", spells = { 1305867 }, first = 5.0, every = 12.0, gap = 8,
              shape = { cast = { 1.5, 2.2 } }, call = false,
              restart = { { after = "Amethyst Attunement", stop = true }, { after = "Amethyst Expulsion", secs = 8.6 } },
              src = "BWF", conf = "high" },
            { name = "Crystal Breaker", spells = { 1322304 }, role = "TANK", every = 9.2, gap = 6,
              shape = { cast = { 0.6, 1.5 } }, call = false,
              restart = { { after = "Amethyst Attunement", secs = 8.8 }, { after = "Amethyst Expulsion", stop = true } },
              src = "BWF (the frontal, while he is attuned)", conf = "high" },
            { name = "Amethyst Attunement", spells = { 1304518 }, phase = true, first = 30.0, every = 60.2, gap = 40, window = 12,
              shape = { cast = { 2.2 } }, call = "ATTUNEMENT", say = "Attunement",
              restart = { { after = "Amethyst Expulsion", secs = 30.3 } },
              src = "BWF (thirty seconds in, then a minute apart)", conf = "medium" },
            { name = "Amethyst Expulsion", spells = { 1305127 }, phase = true, first = 56.7, every = 60.2, gap = 40, window = 12,
              shape = { cast = { 2.2 } }, call = "EXPULSION", say = "Expulsion",
              restart = { { after = "Amethyst Attunement", secs = 26.7 } },
              src = "BWF (27 s after each Attunement)", conf = "medium" },
          } },
        -- behind the Vord'anaar door
        { short = "Ravus", name = "Ravus and Darlissa", enc = 3485, npc = 259905,
          timers = {
            { name = "Passion Nova", spells = { 1293180 }, first = 15.4, every = 17.0, gap = 10,
              shape = { cast = { 0.3 }, len = 2.0 }, call = "NOVA", say = "Nova", src = "BWF (a two second cast, either of them)", conf = "high" },
            { name = "Out With a Bang", bar = "Bombs", spells = { 1292397 }, first = 15.65, every = 30.41, loop = true,
              call = "BOMBS", say = "Bombs", src = "BWF (on the clock)", conf = "medium" },
            { name = "Primal Attraction", bar = "Mind control", spells = { 1292375 }, first = 25.0, every = 40.0, gap = 35, window = 5,
              shape = { yell = true }, call = "MIND CONTROL", say = "Mind control", src = "BWF (they yell as it comes)", conf = "medium" },
          } },
        { short = "Del'lynar", name = "Del'lynar Songwood", enc = 3487, npc = 259911,
          timers = {
            { name = "Arcane Orb", bar = "Orb", spells = { 1295752 }, first = 18.0, every = 20.2, gap = 15,
              shape = { cast = { 0.3 }, len = 3.5, aimed = true }, call = "ORB", say = "Orb",
              restart = { { after = "Inexorable Advance", secs = 31.4 } },
              src = "BWF (two a round: 20 s apart, the next 31 s after the teleport)", conf = "high" },
            { name = "Runic Tempest", spells = { 1296873 }, first = 25.1, call = "RUNIC TEMPEST", say = "Tempest",
              restart = { { after = "Inexorable Advance", secs = 38.6 } }, src = "BWF (on the clock from the teleport)", conf = "medium" },
            { name = "Inexorable Advance", bar = "Teleport", spells = { 1296945 }, phase = true, first = 42.2, every = 55.6, gap = 45, window = 6,
              shape = { yell = true }, call = "TELEPORT", say = "Teleport", src = "BWF (she yells as she goes)", conf = "medium" },
          } },
        { short = "Sonya", name = "Sonya Darkhallow", enc = 3490, npc = 259912,
          berserk = { secs = 390, src = "BWF (six and a half minutes)", conf = "high" },
          timers = {
            -- her casts are told by whether they are at someone and how
            -- long they run: at the tank = the kick; at nobody and over
            -- in under three quarters of a second = the knives; at nobody
            -- and still running = the intermission's opening cast
            { name = "Forceful Kick", bar = "Tank knockback", spells = { 1292753 }, role = "TANK", first = 15.0, every = 15.6, gap = 10,
              shape = { cast = { 0 }, aimed = true }, call = false,
              restart = { { after = "Enveloping Shadows", secs = 40.0, every = 20.5 } },
              src = "BWF (15.6 s apart; 20.5 once an intermission has been)", conf = "medium" },
            { name = "Fan of Knives", spells = { 1292396 }, first = 20.5, every = 25.1, gap = 10,
              shape = { cast = { 0, 0.75 }, aimed = false }, call = "FAN OF KNIVES", say = "Knives",
              restart = { { after = "Enveloping Shadows", secs = 45.5, every = 30.0 } },
              src = "BWF (25.1 s apart; 30 once an intermission has been)", conf = "medium" },
            -- the intermission comes with her health, so it has no
            -- countdown of its own; everything after it is timed from it
            { name = "Enveloping Shadows", bar = "Intermission", spells = { 1292989 }, phase = true, gap = 26,
              shape = { cast = { 0.75 }, len = 3.0, aimed = false }, call = "INTERMISSION", say = "Intermission",
              src = "BWF (a three second cast; the intermission lasts 26.5 s)", conf = "medium" },
            { name = "Shadow Barrage", bar = "Barrage", spells = { 1305053 }, loop = true,
              steps = { 6.0, 6.0, false, 6.0, 6.0, false, 6.0, 6.0 }, call = "BARRAGE", say = "Barrage",
              restart = { { after = "Enveloping Shadows", secs = 6.85 } },
              src = "BWF (three an intermission: 6.85 s in, then six seconds apart)", conf = "medium" },
            { name = "Mark of the Raven", bar = "Fixate", spells = { 1308915 }, every = 25.3, loop = true, call = "FIXATE", say = "Fixate",
              restart = { { after = "Enveloping Shadows", secs = 36.5 } },
              src = "BWF (on the clock after each intermission)", conf = "medium" },
          } },
        -- the hidden last boss
        { short = "Umbrinoth", name = "Umbrinoth", enc = 3488, npc = 259913,
          berserk = { secs = 510, src = "BWF (eight and a half minutes)", conf = "high" },
          timers = {
            { name = "Infernal Slash", bar = "Soak", spells = { 1295903 }, first = 10.0, every = 16.9, gap = 10,
              shape = { cast = { 0.3 }, len = 1.5, aimed = true }, call = "SOAK", say = "Soak", src = "BWF (a cast at the tank)", conf = "high" },
            { name = "Marks of the Legion", bar = "Marks", spells = { 1296016 }, first = 15.6, every = 40.1, gap = 38, window = 6,
              shape = { yell = true }, call = "MARKS", say = "Marks", src = "BWF (he yells as they come)", conf = "medium" },
            { name = "Rain of Chaos", spells = { 1295719 }, first = 30.0, every = 30.7, gap = 15,
              shape = { channel = 6.5 }, call = "RAIN OF CHAOS", say = "Raid damage", src = "BWF (a six and a half second channel)", conf = "high" },
            -- his long casts at nobody: three tears, then the cave-in,
            -- once (the Rain of Chaos starts with a short one, so a cast
            -- counts only once it has run a second and a half)
            { name = "Nether Tear", spells = { 1295984 }, gap = 15,
              shape = { cast = { 1.6 }, len = 3.0, aimed = false, max = 3 }, call = "NETHER TEAR", say = "Tear",
              src = "BWF (three of them, with his health; no timing stated)", conf = "medium" },
            { name = "Cave In", spells = { 1295983 }, phase = true, gap = 15,
              shape = { cast = { 1.6 }, len = 4.0, aimed = false, max = 1, after = { "Nether Tear", 3 } },
              call = "CAVE IN", say = "Cave in", color = { 1, 0.3, 0.3, 1 },
              src = "BWF (a four second cast after the third tear)", conf = "medium" },
          } },
    },
}
