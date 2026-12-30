-- FHS_Data - the facts ZacUI's own Hyjal Summit module is built from
-- (WoW Forever's 20-player raid, open since 9 December 2026 - not TBC's
-- Battle for Mount Hyjal, which is Own\HY_Data.lua).
-- Data only; Own\FHS.lua builds the pieces. Sources and fields: see
-- FBD_Data.lua. Part of ZacUI (Zacui_RaidMods).
--
-- Several of these fights change with the boss's health or form, which
-- Forever hides from addons in a fight. Where a later phase's timings
-- hang on that, only what can be seen is here: the cast is called out
-- when it comes and no countdown is promised (conf says so).
local ns = _G.ZacUI
local RM = ns and ns.RaidMods
local T = RM and RM.Own and RM.Own.TBC
if not (T and T.fv) then return end

T.facts.FHS = {
    name = "Hyjal Summit", short = "Hyjal", zone = { 2981 }, src = "BWF (instance 2981)",
    bosses = {
        { short = "Bandalar", name = "Bandalar, Summit Guardian", enc = 3337, npc = 249790,
          timers = {
            { name = "Wild Slash", spells = { 1250494 }, role = "TANK", first = 10.3, every = 16.6, gap = 10, window = 5,
              shape = { cast = { 0.3 } }, call = false, src = "BWF (the frontal)", conf = "medium" },
            { name = "Force of Nature", spells = { 1250316 }, first = 20.5, every = 60.7, gap = 30,
              shape = { channel = 10 }, call = "FORCE OF NATURE", say = "Adds", src = "BWF (a ten second channel)", conf = "high" },
            { name = "Entangling Roots", spells = { 1250381 }, first = 45.9, every = 60.7, gap = 30, window = 5,
              shape = { cast = { 0.3 } }, call = "ROOTS", say = "Roots", src = "BWF", conf = "medium" },
            { name = "Heaven's Wrath", bar = "Bombs", spells = { 1250387 }, first = 49.5, every = 60.7, gap = 30, window = 4,
              shape = { cast = { 0.3 } }, call = "BOMBS", say = "Bombs", src = "BWF", conf = "medium" },
          } },
        { short = "Decay", name = "Ancient of Decay", enc = 3344, npc = 250076,
          timers = {
            { name = "Mycosis", bar = "Disease", spells = { 1258747 }, first = 8.1, call = false,
              restart = { { after = "Putrefaction", secs = 8.6 } }, src = "BWF (on the clock from the pull and from each Putrefaction)", conf = "medium" },
            { name = "Rotting Breath", bar = "Breath", spells = { 1258572 }, role = "TANK", first = 14.5, call = false,
              restart = { { after = "Putrefaction", secs = 8.0 } }, src = "BWF (on the clock from the pull and from each Putrefaction)", conf = "medium" },
            { name = "Putrefaction", bar = "Explosions", spells = { 1258974 }, first = 23.2, every = 48.1, gap = 20, prewarn = 5,
              heads = "Putrefaction", headsSay = "Explosions soon",
              shape = { channel = 8 }, call = "PUTREFACTION", say = "Explosions", src = "BWF (an eight second channel)", conf = "high" },
          } },
        { short = "Battalion", name = "Time-Lost Battalion", enc = 3339, npc = 250081,
          timers = {
            { id = "ADDS", name = "Adds", spells = { 1289449 }, first = 20, every = 60, loop = true, call = "ADDS", say = "Adds",
              src = "BWF (on the clock: twenty seconds in, then every minute)", conf = "medium" },
            { name = "Fel Kindling", spells = { 1290729 }, first = 10.0, every = 41.3, gap = 8,
              shape = { cast = { 1.2, 1.75 } }, call = "FEL KINDLING - DISPEL", say = "Dispel", src = "BWF (Vaelorian)", conf = "medium" },
            { name = "Metamorphosis", spells = { 1291019 }, first = 29.5, every = 53.4, gap = 15,
              shape = { cast = { 2.5, 3.5 } }, call = "METAMORPHOSIS", say = "Metamorphosis", src = "BWF (Vaelorian)", conf = "medium" },
            { name = "Boulder Toss", spells = { 1291080 }, every = 15.0, gap = 8,
              shape = { cast = { 1.75, 2.5 } }, call = false, src = "BWF (Basaltus)", conf = "medium" },
            { name = "Avalanche Wave", bar = "Knockback", spells = { 1291107 }, every = 25.1, gap = 15,
              shape = { cast = { 3.5 } }, call = "KNOCKBACK", say = "Knockback", src = "BWF (Basaltus)", conf = "medium" },
            { name = "Prismatic Aegis", spells = { 1291148 }, gap = 20,
              shape = { channel = true }, call = "PRISMATIC AEGIS", say = "Shield", castBar = false, src = "BWF (Astraea; no timing from the pull)", conf = "medium" },
          } },
        { short = "Sylvestris", name = "Sylvestris and Stormwraith", enc = 3340, npc = 257638,
          timers = {
            { name = "Ricochet", spells = { 1272758 }, first = 8.1, every = 8.1, gap = 6,
              shape = { cast = { 1.5, 2.8 } }, call = false, src = "BWF", conf = "high" },
            { name = "Charged Shot", spells = { 1272771 }, role = "TANK", first = 10.4, every = 14.1, gap = 12,
              shape = { cast = { 3.2 } }, call = "CHARGED SHOT", say = "Charged shot", src = "BWF (the tank hit)", conf = "high" },
          } },
        { short = "Gloomlurker", name = "Old Gloomlurker", enc = 3338, npc = 250070,
          timers = {
            { name = "Gruesome Wail", spells = { 1271848 }, first = 15.6, every = 15.6, loop = true, call = false,
              src = "BWF (on the clock: it has no cast bar)", conf = "medium" },
            { name = "Beseech the Mists", bar = "Add", spells = { 1315307 }, first = 30.3, every = 43.7, gap = 20, window = 8,
              shape = { cast = { 0.3 }, len = 3.0 }, call = "ADD", say = "Add", src = "BWF (a three second cast)", conf = "high" },
            { name = "Mournful Blow", bar = "Tank knockback", spells = { 1306438 }, role = "TANK", first = 35.2, every = 35.2, loop = true, call = false,
              src = "BWF (on the clock)", conf = "medium" },
          } },
        { short = "Gharalis", name = "Gharalis the Abyssal", enc = 3345, npc = 250075,
          timers = {
            { name = "Rotting Spit", bar = "Pools", spells = { 1263726 }, first = 7.6, every = 15.4, gap = 15, window = 6,
              shape = { cast = { 0.3 } }, call = false, src = "BWF", conf = "medium" },
            { name = "Boiling Scream", spells = { 1263086 }, first = 11.2, gap = 17.5,
              shape = { cast = { 0.3 }, len = 2.0 }, call = "BOILING SCREAM", say = "Scream", src = "BWF (a two second cast; no repeat stated)", conf = "medium" },
          } },
        { short = "Kathris", name = "Kathris the Haunted", enc = 3346, npc = 250077,
          timers = {
            { name = "Shrouding Bolt", spells = { 1269404 }, role = "TANK", first = 4.2, gap = 12,
              shape = { cast = { 1.2, 1.8 } }, call = false, castBar = false, src = "BWF (a 1.5 s cast; no repeat stated)", conf = "medium" },
            { name = "Shriek", spells = { 1269546 }, first = 5.2, gap = 4,
              shape = { cast = { 1.8, 2.4 }, len = 2.0 }, call = "SHRIEK - KICK", say = "Kick", src = "BWF (a 2 s cast; kick it)", conf = "high" },
            { name = "Haunt", spells = { 1269872 }, first = 20.0, every = 42.0, gap = 15, window = 7,
              shape = { channel = 5 }, call = "HAUNT", say = "Haunt", src = "BWF (a five second channel)", conf = "high" },
            { name = "Soul Tether", spells = { 1270498 }, gap = 34,
              shape = { channel = 30 }, call = "SOUL TETHER", say = "Tether", src = "BWF (a thirty second channel; no timing from the pull)", conf = "medium" },
          } },
        { short = "Anara", name = "Priestess of the Eclipse", enc = 3341, npc = 249787,
          timers = {
            -- Two halves that take turns: the lunar half runs from the
            -- pull and again after each Singularity, the umbral half
            -- starts as the Lunar Cascade ends. The marks and tank bombs
            -- of both halves are the same second-and-a-half cast, and the
            -- Bulwark and the Singularity the same two second cast: the
            -- one whose countdown is nearest its end is the one seen.
            { name = "Lunar Fire", bar = "Tank bomb", spells = { 1270650 }, role = "TANK", first = 8.4, every = 31.6, gap = 25, window = 5,
              shape = { cast = { 1.2, 1.8 } }, call = false, castBar = false,
              restart = { { after = "Astral Bulwark", stop = true }, { after = "Singularity", secs = 10.8 } },
              src = "BWF (the lunar half)", conf = "medium" },
            { name = "Lunar Mark", bar = "Marks", spells = { 1271351 }, first = 12.1, every = 21.9, gap = 15, window = 5,
              shape = { cast = { 1.2, 1.8 } }, call = "MARKS", say = "Marks", castBar = false,
              restart = { { after = "Astral Bulwark", stop = true }, { after = "Singularity", secs = 14.5 } },
              src = "BWF (the lunar half)", conf = "medium" },
            { name = "Starfall", spells = { 1286114 }, first = 18.2, every = 18.2, gap = 14,
              shape = { cast = { 2.3, 2.8 }, len = 2.5 }, call = "STARFALL", say = "Starfall",
              restart = { { after = "Astral Bulwark", stop = true }, { after = "Singularity", secs = 20.6 } },
              src = "BWF (the lunar half)", conf = "medium" },
            { name = "Astral Bulwark", spells = { 1271632 }, phase = true, first = 60.7, gap = 30, window = 10,
              shape = { cast = { 1.8, 2.3 }, len = 2.0 }, call = "ASTRAL BULWARK", say = "Bulwark",
              restart = { { after = "Singularity", secs = 63.1 } },
              src = "BWF (a minute into each lunar half; the Lunar Cascade follows)", conf = "medium" },
            { name = "Lunar Cascade", bar = "Knockbacks", spells = { 1288388 }, gap = 15,
              shape = { channel = 10 }, call = "LUNAR CASCADE", say = "Cascade",
              restart = { { after = "Astral Bulwark", secs = 3.6 } }, src = "BWF (a ten second channel)", conf = "medium" },
            { name = "Umbral Mark", bar = "Marks", spells = { 1271352 }, every = 31.6, gap = 15, window = 5,
              shape = { cast = { 1.2, 1.8 } }, call = "MARKS", say = "Marks", castBar = false,
              restart = { { after = "Lunar Cascade", secs = 20.6 }, { after = "Singularity", stop = true } },
              src = "BWF (the umbral half: six seconds in, twice)", conf = "medium" },
            { name = "Umbral Fire", bar = "Tank bomb", spells = { 1270651 }, role = "TANK", every = 31.6, gap = 25, window = 5,
              shape = { cast = { 1.2, 1.8 } }, call = false, castBar = false,
              restart = { { after = "Lunar Cascade", secs = 30.3 }, { after = "Singularity", stop = true } },
              src = "BWF (the umbral half)", conf = "medium" },
            { name = "Singularity", bar = "Pull in", spells = { 1293989 }, phase = true, gap = 30, window = 10,
              shape = { cast = { 1.8, 2.3 }, len = 2.0 }, call = "PULL IN", say = "Pull in",
              restart = { { after = "Lunar Cascade", secs = 78.9 } },
              src = "BWF (ends the umbral half, 64 s into it)", conf = "medium" },
          } },
        { short = "Ala'ro", name = "The Restoration of Ala'ro", enc = 3342, npc = 253861,
          timers = {
            { id = "SMALL", name = "Sentinels", spells = { 1315286 }, first = 20, every = 20, loop = true, call = false,
              src = "BWF (on the clock)", conf = "medium" },
            { id = "BIG", name = "Big add", spells = { 1331089 }, first = 60, every = 60, loop = true, call = "BIG ADD", say = "Big add",
              src = "BWF (on the clock)", conf = "medium" },
            { name = "Debilitate", spells = { 1307882 }, first = 35, every = 30, loop = true, call = false, src = "BWF (on the clock)", conf = "medium" },
            { name = "Lucent Beam", bar = "Beams", spells = { 1288490 }, first = 15.5, every = 31.1, gap = 10,
              shape = { cast = { 0.7, 1.3 }, len = 1.0 }, call = "BEAMS", say = "Beams", castBar = false, src = "BWF", conf = "medium" },
            { name = "Lunar Rage", spells = { 1306794 }, gap = 10,
              shape = { cast = { 4.0, 6.0 }, len = 5.0 }, call = "LUNAR RAGE", say = "Lunar rage", src = "BWF (a five second cast; no timing from the pull)", conf = "medium" },
          } },
        { short = "Stillwind", name = "Tracker Stillwind", enc = 3343, npc = 250074,
          berserk = { secs = 270, src = "BWF", conf = "high" },
          timers = {
            -- He changes weapons on the clock: fire from the pull, frost
            -- 46.6 s in, and back and forth every 46.6 s after. Each set
            -- of weapons has its own abilities, timed from the change.
            { id = "FROST", name = "Frosted Armaments", bar = "Frost weapons", spells = { 1294274 }, phase = true, first = 46.6, every = 93.2, loop = true,
              call = "FROST WEAPONS", say = "Frost", src = "BWF (on the clock)", conf = "medium" },
            { id = "FIERY", name = "Fiery Armaments", bar = "Fire weapons", spells = { 1294270 }, phase = true, first = 93.2, every = 93.2, loop = true,
              call = "FIRE WEAPONS", say = "Fire", src = "BWF (on the clock)", conf = "medium" },
            { name = "Serrated Barb", bar = "Bleeds", spells = { 1287976 }, first = 10.5, every = 20.5, loop = true, call = false,
              restart = { { after = "FIERY", secs = 10.8 }, { after = "FROST", secs = 15.0 } },
              src = "BWF (20.5 s apart)", conf = "medium" },
            { name = "Multi-Shot", spells = { 1288961 }, first = 10.0, gap = 10,
              shape = { channel = 4 }, call = "MULTI-SHOT", say = "Multi shot",
              restart = { { after = "FIERY", secs = 10.0 }, { after = "FROST", stop = true } },
              src = "BWF (a four second channel, ten seconds into each fire set)", conf = "medium" },
            { name = "Freezing Arrow", bar = "Traps", spells = { 1288850 }, every = 16.0, loop = true, call = "TRAPS", say = "Traps",
              restart = { { after = "FROST", secs = 5.6 }, { after = "FIERY", stop = true } },
              src = "BWF (the frost set: 5.6 s in, then 16 s apart)", conf = "medium" },
            { name = "Howling Wind", bar = "Winds", spells = { 1285990 }, every = 28.0, gap = 15,
              shape = { cast = { 2.5, 3.5 }, len = 3.0 }, call = "WINDS", say = "Winds",
              restart = { { after = "FROST", secs = 9.8 }, { after = "FIERY", stop = true } },
              src = "BWF (a three second cast; the frost set)", conf = "medium" },
            { name = "Pierce Armor", bar = "Tank debuff", spells = { 1288908 }, role = "TANK", every = 20.5, loop = true, call = false,
              restart = { { after = "FROST", secs = 15.6 }, { after = "FIERY", stop = true } },
              src = "BWF (the frost set)", conf = "medium" },
          } },
        { short = "Council", name = "Council of Thorns", enc = 3347, npc = 250082,
          timers = {
            { name = "Starsurge", spells = { 1280472 }, first = 15.1, every = 23.0, gap = 15,
              shape = { cast = { 2.2 } }, call = false, src = "BWF", conf = "medium" },
            { name = "Tranquility", spells = { 1280634 }, first = 20.2, every = 20.0, gap = 15,
              shape = { channel = true }, call = "TRANQUILITY - KICK", say = "Kick", castBar = false, src = "BWF (kick it)", conf = "medium" },
            { name = "Force of Nature", bar = "Adds", spells = { 1281765 }, first = 21.8, every = 35.1, gap = 24,
              shape = { plates = true }, call = "ADDS", say = "Adds", src = "BWF", conf = "medium" },
            { name = "Hurricane", spells = { 1289129 }, first = 30.0, every = 48.2, loop = true, call = "HURRICANE", say = "Hurricane",
              src = "BWF (on the clock)", conf = "medium" },
            { name = "Barkskin", spells = { 1289128 }, first = 10.9, every = 20.65, loop = true, call = false, src = "BWF (on the clock)", conf = "medium" },
            { name = "Mass Insect Swarm", bar = "Poison", spells = { 1289133 }, first = 46.25, every = 46.16, loop = true, call = "POISON", say = "Poison",
              src = "BWF (on the clock)", conf = "medium" },
            -- Baelin changes form on the clock: a cat five seconds in, a
            -- bear thirty seconds after, a cat again forty after that.
            -- A stun on him moves it, which cannot be seen from here.
            { name = "Dire Cat Form", bar = "Cat form", spells = { 1289136 }, phase = true, first = 5.0, loop = true, call = false,
              restart = { { after = "Dire Bear Form", secs = 40.0 } }, src = "BWF (on the clock)", conf = "low" },
            { name = "Dire Bear Form", bar = "Bear form", spells = { 1289137 }, phase = true, loop = true, call = false,
              restart = { { after = "Dire Cat Form", secs = 30.0 } }, src = "BWF (on the clock)", conf = "low" },
            { name = "Rip", bar = "Bleed", spells = { 1289141 }, role = "TANK", call = false,
              restart = { { after = "Dire Cat Form", secs = 10.9 } }, src = "BWF (in cat form)", conf = "low" },
            { name = "Tiger's Fury", bar = "Enrage", spells = { 1289238 }, call = false,
              restart = { { after = "Dire Cat Form", secs = 15.8 } }, src = "BWF (in cat form)", conf = "low" },
            { name = "Empowering Roar", bar = "Roar", spells = { 1289145 }, first = 61.8, call = false,
              restart = { { after = "Dire Bear Form", secs = 25.8 } }, src = "BWF (in bear form)", conf = "low" },
          } },
        { short = "Nythus", name = "Nythus the Dreambound", enc = 3348, npc = 250078,
          timers = {
            { name = "Emerald Lightning", spells = { 1296416 }, first = 8.0, every = 13.1, gap = 10,
              shape = { cast = { 1.6, 2.5 } }, call = false,
              restart = { { after = "Dreamless Waking", secs = 10.0 } }, src = "BWF", conf = "high" },
            { name = "Breath of Decay", bar = "Breath", spells = { 1315237 }, role = "TANK", first = 12.1, every = 16.0, gap = 12,
              shape = { cast = { 2.5, 4.0 } }, call = "BREATH", say = "Breath",
              restart = { { after = "Dreamless Waking", secs = 10.0 } }, src = "BWF", conf = "high" },
            { name = "Crushing Brambles", bar = "Adds", spells = { 1271000 }, first = 30.0, every = 50.0, gap = 45,
              shape = { plates = true }, call = "ADDS", say = "Adds", src = "BWF", conf = "medium" },
            { name = "Unstable Dream", spells = { 1270643 }, phase = true, first = 47.0, gap = 30,
              shape = { cast = { 4.0 }, len = 5.0 }, call = "UNSTABLE DREAM", say = "Dream", src = "BWF (a five second cast)", conf = "medium" },
            { name = "Dreamless Waking", bar = "Weakened", spells = { 1270648 }, phase = true, loop = true, call = "WEAKENED - BURN", say = "Burn",
              restart = { { after = "Unstable Dream", secs = 35.0 } }, src = "BWF (thirty five seconds after the Dream begins)", conf = "medium" },
          } },
        { short = "Wild King", name = "The Wild King", enc = 3349, npc = 250079,
          timers = {
            -- until his Wild Form he goes in and out of his beast form on
            -- the clock: 23 s in for thirty seconds, the next one 35 s
            -- and then 44 s after the last began, turn about
            { id = "BEAST", name = "Beast form", spells = { 1269868 }, phase = true, first = 23.1, loop = true,
              steps = { 35.1, 43.7, 35.1, 43.7, 35.1, 43.7, 35.1, 43.7, 35.1, 43.7 }, call = "BEAST FORM", say = "Beast form",
              restart = { { after = "Wild Form", stop = true } }, src = "BWF (on the clock)", conf = "medium" },
            { id = "HUMAN", name = "Human form", spells = { 1269150 }, phase = true, call = false,
              restart = { { after = "BEAST", secs = 30.0 }, { after = "Wild Form", stop = true } }, src = "BWF (thirty seconds a beast)", conf = "medium" },
            { name = "Savage Slam", spells = { 1269868 }, gap = 5,
              shape = { cast = { 2.5, 10 } }, call = "SAVAGE SLAM", say = "Slam", src = "BWF (no timing from the pull)", conf = "medium" },
            { name = "Wild Form", spells = { 1269150 }, phase = true, gap = 30,
              shape = { cast = { 10 } }, call = "WILD FORM - FEAR AFTER", say = "Wild form", src = "BWF (a long cast; the Dreadful Screech follows it)", conf = "medium" },
          } },
    },
}
