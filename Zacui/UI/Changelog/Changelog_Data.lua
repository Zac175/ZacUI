-- Changelog_Data - ZacUI's version history, newest first.
-- Part of ZacUI; load order is set by the TOC (before Changelog).
--
-- One entry per version:
--   { version = "x.y.z", date = "YYYY-MM-DD", title = "...", sections = {
--       { type = "added" | "changed" | "fixed" | "removed", items = { "...", ... } },
--   } }
-- Newest at the top. The version must match ## Version in Zacui.toc (and
-- ZUI.VERSION in Core_Boot) for the "what's new" popup to show after an
-- update. Items are plain English for players: one short line per
-- change, no file, function or setting names. Do not comment entries.
--
-- AN ITEM FOR SOME GAME VERSIONS ONLY is a table instead of a string:
--   { "the line", feature = "buff_remover" }        shown where that feature runs
--   { "the line", feature = { "auction", "bags" } } shown where all of them run
--   { "the line", only = "tbc" }                    shown on that game version
--   { "the line", only = { "era", "tbc" } }         shown on any of those
-- feature ids are Core_Flavor's (the same table that hides a feature's
-- settings where it does not run); game versions are "era", "tbc",
-- "forever" and "retail". A plain string shows everywhere. Tag a line
-- only when it is plainly about one thing; a line about several things
-- stays a plain string. A version with nothing left for a game version
-- is not listed there, and brings no popup. A version may also carry
--   titles = { tbc = "...", retail = "..." }
-- for where its title names something that game version does not have.

local ADDON_NAME, ns = ...

ns.CHANGELOG = {
    {
        version = "3.0.37", date = "2026-12-29", title = "Ready for Gargul 9.0.0, a smarter buff remover, and fresh WoW Forever boss timers",
        titles = { era = "Ready for Gargul 9.0.0 and a smarter buff remover", tbc = "Ready for Gargul 9.0.0",
            forever = "Ready for Gargul 9.0.0 and fresh boss timers", retail = "Quieter logins" },
        sections = {
            { type = "added", items = {
                { "Buff remover: remove a buff only when you are near the buff cap, keep a list of its own for each raid, start from a ready-made list, keep a buff for now, see who keeps giving you the buffs you remove, and send your list to your group.", feature = "buff_remover" },
                { "Loot windows: up to three bonus-roll buttons, placed where the loot master put them. Soft reserves the loot master changes in game update as they change, and in a session with hidden reserves you see your own.", feature = "loot" },
            } },
            { type = "changed", items = {
                "The lines ZacUI prints at login show once after an install or an update, not at every login. After an update the line says what is new.",
                { "Boss timers for the WoW Forever raids are brought up to date, with Umbrinoth added in Barrow Deeps.", only = "forever" },
            } },
            { type = "fixed", items = {
                { "Gargul Master Loot with a master looter on Gargul 9.0.0: you were left out of the session as \"covers different items\".", feature = "loot" },
                { "Roll-offs: your bonus-roll button was missing from a loot master's second roll-off on.", feature = "loot" },
                { "Action bars: a chat line at login said the click handler is not the secure one when nothing was wrong.", feature = "bars" },
            } },
        },
    },
    {
        version = "3.0.36", date = "2026-12-26", title = "A tank check on nameplates, smoother windows, and your hits on WoW Forever",
        titles = { era = "A tank check on nameplates and smoother windows", tbc = "A tank check on nameplates and smoother windows" },
        sections = {
            { type = "added", items = {
                { "Nameplates: the name of who a mob is on now says whether that is a tank. A shield for a tank, a sword and a warning colour for anyone else in your group, and NOT A TANK on your target. Tanks are known from raid marks, tank abilities seen, and a list you keep with /zui tank. Nameplates page, \"Who has the mob: tank or not\".", feature = "nameplates" },
                "Windows, menus and Edit Mode open and close with a short fade, and windows rise into place. Appearance, Motion has \"Windows open with\" for a plain fade.",
                "Edit Mode: resting the mouse on a box shows its actions without a click, and a drag starts the moment you press and move.",
                { "Scrolling combat text shows your own hits and misses on the mob you are fighting, as plain numbers (the game gives addons no ability names there). In a group a hit shows only when the game reports that you acted, and \"Show your hits while in a group\" turns that off.", only = { "forever", "retail" } },
                { "Snowball button: an option to throw only one Snowball each time you are in the air.", feature = "snowball" },
            } },
            { type = "changed", items = {
                "Windows the game lets you close in a fight (trade, vendor, mail, the flight map and the rest) close from their X in a fight. A button that cannot open a game window in a fight now says so.",
                { "Game looks: the gryphons at the ends of the action bar stand on the bottom edge of the screen at every bar size.", feature = "bars" },
                { "Pick your layout: where the game keeps its own menu and bags, bar 1 joins their row, and under a look with no frame round the bar it is as tall as the bag slots.", only = "forever" },
            } },
            { type = "fixed", items = {
                { "Classic WoW UI style: a black box round the player and target frames.", feature = "unitframes" },
                { "Pick your layout: Big screen and Small screen now look like their pictures. Bars keep their own sizes, switched-off bars are left out, and nothing is placed over the game's own menu and bags.", feature = "tutorial" },
                { "Scrolling combat text: hits, heals and misses on you did not show in a fight.", only = { "forever", "retail" } },
            } },
        },
    },
    {
        version = "3.0.35", date = "2026-12-18", title = "Heroic Strike or Cleave",
        sections = {
            { type = "added", items = {
                { "Warrior Hesitation alerts: from 2 mobs in reach Cleave is the swing to queue, below that Heroic Strike, counted the same way as for Whirlwind. The wrong one left queued is called out, and the Warrior HUD's queued-swing icon shows the one to queue instead.", feature = "hesitation" },
            } },
            { type = "changed", items = {
                { "Party and raid frames: their buffs and debuffs, effects, buff spots and missing buffs share one read of each person's auras, so big raids cost less.", feature = "unitframes" },
            } },
            { type = "fixed", items = {
                { "Unit frame effects: switched off and back on, an effect could show for an aura that was already gone.", feature = "unitframes" },
            } },
        },
    },
    {
        version = "3.0.34", date = "2026-12-16", title = "Borders on the very edge",
        sections = {
            { type = "fixed", items = {
                "Classic WoW UI style: borders sit on the very edge of bars, buttons, slots, menus and windows instead of across them.",
                "Classic WoW UI style: player, target and other unit frames show their border again instead of a dark rim under the bars.",
                "Breath and fatigue bars: the word sits in the middle of the bar instead of over its top edge.",
            } },
        },
    },
    {
        version = "3.0.33", date = "2026-12-14", title = "Everyone's buffs on your raid frames, and the mouse wheel on your bars",
        sections = {
            { type = "added", items = {
                { "Missing buffs on party and raid frames can show everyone's buffs, not only yours: a buff counts when someone in the group gives it, talent buffs once someone has them, group-only buffs in that group only. Tick each buff on or off, and pick when they show, which way they grow, the gap and a nudge.", feature = "uf_missing_buffs" },
            } },
            { type = "fixed", items = {
                { "Action bars: binding the mouse wheel did nothing, and a wheel bind could not be made on most bars.", feature = "bars" },
                { "Click casting: a mouse-over key now does its action bar job when you are not over a unit frame, instead of nothing.", feature = "clicks" },
                { "Priest HUD: the buff row could sit on top of the abilities.", feature = "hud_classes" },
                { "Consumable bars: a staff got no Main Hand button, and no weapon got one on game clients in languages other than English.", feature = "consbars" },
                { "Consumable bars: stones and oils had picks in the item settings that changed nothing; the Weapons tab is where you pick them.", feature = "consbars" },
                "Profiles: the page would not open.",
            } },
        },
    },
    {
        version = "3.0.32", date = "2026-12-13", title = "WoW Forever: fights, and stones with Windfury",
        sections = {
            { type = "fixed", items = {
                { "Unit frames: an error in fights on WoW Forever, when the game hides a buff or debuff update.", only = "forever" },
                { "Consumable bars: with Windfury on your weapon the bars treated it as already done and never offered a stone or oil. On WoW Forever the two go together, so they are offered again.", only = "forever" },
            } },
        },
    },
    {
        version = "3.0.31", date = "2026-12-12", title = "Loot lists that scroll and resize",
        sections = {
            { type = "changed", items = {
                { "Loot: the multi-auction window and the Loot this raid window can be pulled bigger or smaller by the bottom right corner, and remember their size.", feature = "loot" },
            } },
            { type = "fixed", items = {
                { "Loot: the multi-auction list and the Loot this raid list could not be scrolled, so in a big sale only the first few items could be reached.", feature = "loot" },
            } },
        },
    },
    {
        version = "3.0.30", date = "2026-12-12", title = "WoW Forever's raids, priest shields on health bars, and auction buying that keeps going",
        titles = { era = "Priest shields on health bars, and auction buying that keeps going",
                   tbc = "Priest shields on health bars, and auction buying that keeps going",
                   retail = "Text that keeps its black edge" },
        sections = {
            { type = "added", items = {
                { "Raid mods: WoW Forever's raids - The Barrow Deeps, Hyjal Summit and Onyxia's Lair - with timer bars, call-outs and cast bars.", feature = "raidmods", only = "forever" },
                { "Consumables: the WoW Forever list is brought up to date with what raids use now.", feature = "consbars", only = "forever" },
                { "Unit frames: a priest's Power Word: Shield shows on the health bar as a pale bar that shrinks as it soaks hits.", feature = "unitframes", only = { "era", "tbc" } },
                { "Loot: Gargul's Master Loot. When the loot master turns it on you are asked once whether to join, and ZacUI then passes or rolls on those items the way the loot master set.", feature = "loot" },
                { "Loot: a note in chat if the loot master's Gargul is newer than this version of ZacUI knows, so you know to update.", feature = "loot" },
                { "Nameplates: friendly NPC names can take the game's own colours (green, yellow, red). With friendly NPC plates on, that gives guards and other NPCs a name with a black edge.", feature = "nameplates" },
            } },
            { type = "changed", items = {
                { "Auction house: when the row you are buying from runs out, buying carries on into the next row by itself. It stops and asks if the price jumps by a quarter or more.", feature = "auction" },
            } },
            { type = "fixed", items = {
                "Fonts: stack counts, key names, text on health bars and the zone name keep their black edge when Outlined text is off.",
                "Buff timers, counts on icons and item levels on the character window stay readable on bright icons.",
                { "Auction house: the buying window showed the wrong icon or a question mark.", feature = "auction" },
            } },
        },
    },
    {
        version = "3.0.29", date = "2026-12-11", title = "GDKP and loot master",
        sections = {
            { type = "added", items = {
                { "Loot: GDKP and loot master, which works with raiders and loot masters who use Gargul. A bid window for auctions, with the least bid that counts, your own amount and auto bid. A list for multi-auctions. Roll buttons for roll-offs, with the rolls so far.", feature = "loot" },
                { "Loot: soft reserves shared by the loot master show on item tooltips and in the roll window.", feature = "loot" },
                { "Loot: a list of who got what and for how much, with the pot so far and what you spent.", feature = "loot" },
                { "Loot: run the loot yourself - auctions, roll-offs and multi-auctions, handing each item to its winner, and sharing soft reserves.", feature = "loot" },
            } },
            { type = "changed", items = {
                "Settings: a Loot section in the menu holds Loot rolls and the new GDKP and loot master page.",
            } },
            { type = "fixed", items = {
                { "Nameplates: no more error spam in fights from the cast bar icon.", feature = "nameplates" },
                { "Raid frames: the resurrection icon no longer stays on players who are back up.", feature = "unitframes" },
            } },
        },
    },
    {
        version = "3.0.28", date = "2026-12-10", title = "Icon borders, and big profiles that import",
        sections = {
            { type = "added", items = {
                "Style: an Icons card with settings for each look - how far icons are zoomed in, the border round their edge (none to 3 pixels) and its colour.",
            } },
            { type = "changed", items = {
                "Icons: under ZacUI's look every icon has a thin border round its very edge, unless it already sits in a frame of its own. Set it to none on the Icons card if you prefer them bare.",
                "Profiles: profile, loadout and other shared strings are much shorter. Strings from older versions still import.",
            } },
            { type = "fixed", items = {
                "Profiles: importing a large profile no longer freezes or crashes the game.",
                { "Classic look: the borders round raid mod bars, timer bars and their icons now sit on their very edge instead of across the icon.", feature = "raidmods" },
                { "Buff reminders: the reminder icon's border shows again under the game's looks.", feature = "buffs" },
            } },
        },
    },
    {
        version = "3.0.27", date = "2026-12-09", title = "Nameplates of your own",
        sections = {
            { type = "added", items = {
                { "Nameplates: plate styles, whole plates of your own for bosses, elites, rares, totems, pets, players or creatures by name, each with its own sizes, texts and spots, and shared as text.", feature = "nameplates" },
                { "Nameplates: the name can be switched off on enemy and friendly plates.", feature = "nameplates" },
            } },
            { type = "changed", items = {
                { "Nameplates: sizes and texts can be copied onto any of your plates, and resetting the nameplates asks first.", feature = "nameplates" },
            } },
            { type = "fixed", items = {
                { "Nameplates: the threat bar and the small aura icons no longer draw stray lines round them.", feature = "nameplates" },
                { "Macros: a new macro no longer needs an icon picked before it can be saved.", feature = "windows" },
                { "Warrior HUD: a trinket no longer says WAIT once you have used it.", feature = "hud_warrior" },
            } },
            { type = "removed", items = {
                "Soft targeting: ZacUI no longer turns it on or marks it, and its arrows, its frame and its settings are gone. The game's own soft target settings go back to how you had them.",
            } },
        },
    },
    {
        version = "3.0.26", date = "2026-12-08", title = "Rings, rounded windows, and much more of ZacUI yours to set",
        sections = {
            { type = "added", items = {
                "Settings: undo and redo for the changes you make in the settings window (Ctrl+Z and Ctrl+Y).",
                "Profiles: an automatic backup of your settings each day to go back to, switched on under Profiles.",
                "Click a piece of your screen to open its settings: type /zui pick, or give it a key.",
                "A profile for each spec, worn when you switch.",
                "Language: menus, page names and buttons in your game's language; the rest is still in English.",
                "Style: rounded corners for windows, menus and tooltips.",
                "Style: square, rounded or round icons, and shading on bars.",
                "When something shows: up to three conditions together, and new ones for a party, playing solo, mounted and an enemy target.",
                { "Rings: up to eight spells, items or macros in a circle round your cursor, opened by a key, in fights too.", feature = "bars_rings" },
                { "Action bars: a panel behind a bar, and a glow on a buff's button while the buff is missing.", feature = "bars" },
                { "Unit frames: ready check marks and summon icons on the party and raid frames.", feature = "unitframes" },
                { "Unit frames: tanks, a class or a role first in the party and raid frames, and the party in a row.", feature = "unitframes" },
                { "Unit frames: You first, at the top of your group in the raid frames.", feature = "unitframes" },
                { "Unit frames: buff spots, small marks in the corners of party and raid frames for the buffs you pick.", feature = "uf_buff_spots" },
                { "Unit frames: health coloured by how much is left, raid frames sized by how big the raid is, and your group's pets.", feature = "unitframes" },
                { "Unit frames: up to three texts of your own on a frame.", feature = "unitframes" },
                { "Unit frames: health that fills from the right, the bottom or the top.", feature = "unitframes" },
                { "Unit frames: absorb shields on the health bar, in fights too.", feature = "unitframes", only = { "forever", "retail" } },
                { "Nameplates: a line at a health percent, enemy buffs beside the bar, and combo points on your target.", feature = "nameplates" },
                { "Nameplates: a mark on your focus.", feature = "nameplates", only = { "tbc", "forever", "retail" } },
                { "Nameplates: the colour for a mob that is attacking you while you deal damage can be changed.", feature = "nameplates" },
                { "Effects: a starter that gives a red border to someone with aggro in the raid.", feature = "unitframes" },
                { "Chat: info bars, up to four strips of your own made of the chat's information blocks.", feature = "chat" },
                { "Class HUD: rows of your own icons for spells, items, buffs and debuffs, for every class.", feature = "hud" },
                { "Class HUD: the cooldown grid's rows, sizes and what happens when the last row is full can all be set.", feature = { "hud_classes", "hud_warrior" } },
                { "Bags: groups of your own, for the items you choose.", feature = "bags" },
                { "Quests: ZacUI's own quest tracker.", feature = "qol", only = { "era", "tbc" } },
            } },
            { type = "changed", items = {
                { "Nameplates: a mob attacking you while you deal damage is now magenta instead of orange.", feature = "nameplates" },
                { "Class HUD: the cooldown grid keeps to two rows, and its last row's icons get smaller instead of spilling into another row.", feature = { "hud_classes", "hud_warrior" } },
            } },
            { type = "fixed", items = {
                { "Class HUD: icons no longer jump between the second and a third row as cooldowns come and go.", feature = { "hud_classes", "hud_warrior" } },
                { "Warrior HUD: Battle Squawk from several chickens shows each one.", feature = "hud_warrior" },
            } },
        },
    },
    {
        version = "3.0.25", date = "2026-12-05", title = "A setup you can see, and layouts made for your screen",
        sections = {
            { type = "added", items = {
                { "Setup: every style and every window style is drawn as a sample, with a new step to pick ZacUI's windows or the game's.", feature = "tutorial" },
                { "Setup: layouts are worked out for your own screen, each shown as one big picture of where everything goes.", feature = "tutorial" },
                { "Setup: a Healer layout with big raid frames at the bottom, the action bars either side, and you and your target just above.", feature = "tutorial" },
                { "Setup: the Motion step plays a window, a menu, a bar and HUD icons at each pace.", feature = "tutorial" },
                { "Setup: layouts give the class HUD its place between you and your target, with a switch for it on the layout step.", feature = { "tutorial", "hud" } },
                { "Layouts size the raid frames to your screen, and a new install starts with smaller raid frames.", feature = "unitframes" },
                { "Warrior HUD: every icon, and the rage and swing bars, can have their own border colour and glow.", feature = "hud_warrior" },
                { "Priest HUD: every icon can have its own border colour and glow.", feature = "hud_classes" },
                { "Unit frames: the old raid frames of the Classic WoW UI style can be made smaller or bigger as a whole.", feature = "unitframes" },
                { "Bag bar: the pop-out arrow also works on WoW Forever's own bag bar.", feature = "bars", only = "forever" },
                "General: Uninstall ZacUI switches every part off, next to the reset. Type /zui uninstall.",
                "Edit Mode: the names of boxes keep clear of each other, and a box's buttons go where they cover the least.",
            } },
            { type = "changed", items = {
                "Edit Mode: opening a box's settings steps out of Edit Mode, and closing the settings brings you back to it.",
                { "Edit Mode: a bar's box is exactly its buttons, so bars snap together without a gap.", feature = "bars" },
                { "Edit Mode: the warrior HUD shows what a usual fight looks like, and a hidden preview keeps its size.", feature = "hud_warrior" },
            } },
            { type = "fixed", items = {
                "Settings: buttons and other controls no longer run into each other on some pages.",
                { "Setup: text no longer runs into other text on the choices.", feature = "tutorial" },
                { "Minimap: the small buttons on its edge no longer touch the corner ones.", feature = "minimap" },
                { "World map: an error on WoW Forever.", feature = "worldmap", only = "forever" },
                { "Buffs: an error in a fight on WoW Forever.", feature = "buffs", only = "forever" },
                { "An error when opening the professions window on WoW Forever.", only = "forever" },
            } },
        },
    },
    {
        version = "3.0.24", date = "2026-12-02", title = "A better Edit Mode",
        sections = {
            { type = "added", items = {
                "Edit Mode: pieces that are switched on but have nothing to show right now (timers, reminders, alerts, the consumable bars, raid mod spots and more) show a sample while Edit Mode is open, so you can place them.",
                "Edit Mode: double-click a box to open its settings beside Edit Mode, scrolled to that piece.",
                "Edit Mode: Redo next to Undo (Ctrl+Y or Ctrl+Shift+Z).",
                "Edit Mode: save whole layouts by name, and load, rename or delete them.",
                "Edit Mode: lock a box so it cannot be moved by accident.",
                "Edit Mode: Ctrl+click to pick several boxes, then line them up, space them out, give them the same size or drag them together.",
                "Edit Mode: type a box's position, or center it. Alt+click reaches the box underneath, and Numbers shows every box's position.",
                { "Setup: two new steps, Motion and Layout. A first setup left unfinished opens again at your next login.", feature = "tutorial" },
                "Bag bar: your bags can tuck away behind an arrow and pop out when you click it or pick up an item.",
                { "Snowball: the mouse button can throw over windows, nameplates and raid frames too.", feature = "snowball" },
            } },
            { type = "fixed", items = {
                { "Threat meter and nameplates: a boss turning to a player to use an ability no longer sets off the aggro warning. The boss's own target only counts while the game's tank cannot be hit.", feature = "meter_threat" },
                { "Raid timer: Ahn'Qiraj runs now end when C'Thun dies, and a run left counting for hours is closed by itself.", feature = "raid_clear_timer" },
                "Edit Mode: opening a box's settings no longer closes Edit Mode.",
                { "Snowball: a click that misses the snowball no longer does the mouse button's usual job in the game.", feature = "snowball" },
            } },
        },
    },
    {
        version = "3.0.23", date = "2026-12-01", title = "New on-screen pieces, and nothing over an open window",
        sections = {
            { type = "added", items = {
                { "Quality of life > On screen: a bar for your target's next swing on you, with parry haste.", feature = "qol_enemy_swing" },
                { "Quality of life > On screen: a list of your group's healers and their mana.", feature = "qol_healer_mana" },
                { "Quality of life > On screen: a combat timer that shows how long the fight has run.", feature = "qol_combat_timer" },
                { "Type /zui cvars for a window with every game setting: search, change, pin the ones you want put back at login, and share them as text. It also has the spell queue window as a slider.", feature = "qol_game_settings" },
                { "Type /zcopy to get the text under your mouse in a box, ready to copy.", feature = "qol_copy_text" },
                { "Quality of life > Automation: keep the mouse inside the game window while you are in a fight.", feature = "qol_cursor_lock" },
                { "Consumable bars: ZacUI can ask to add a consumable it does not know when one lands in your bags.", feature = "consbars" },
            } },
            { type = "changed", items = {
                { "Threat meter: with a friendly target, it shows the enemy that player is fighting.", feature = "meter_threat" },
                { "Threat meter settings: drag the corner of the sample window to size the real one.", feature = "meter_threat" },
            } },
            { type = "fixed", items = {
                "Bars, icons, reminders and texts no longer draw over an open window: the game's options, the game menu, bags, panels and other addons' windows cover them, as the map already did. They come back when the window closes.",
                "Threat meter and nameplates: when a boss is hitting you while the game still counts a player it cannot hit as the tank (an Invulnerability potion, Ice Block, a bubble), they now show the boss is on you, with the aggro warning. That player's row says immune.",
            } },
        },
    },
    {
        version = "3.0.22",
        date = "2026-12-01",
        title = "Make it yours: effects, your own text, your own files and Lua",
        sections = {
            {
                type = "added",
                items = {
                    { "Nameplates > Scripts > Effects: when something is true of a plate (a certain NPC or cast, low health, your target, a boss, a raid mark, aggro), the plate can glow, change colour, show a word or a picture, grow, fade or play a sound. No code needed. There are ready-made ones, and an effect can be shared as text.", feature = "nameplates" },
                    { "Nameplates > NPCs & casts: for one creature, the name its plate shows, its size, or hide it. For one spell, the name on the cast bar and a sound when the cast starts. Add a spell by name to cover every rank. The NPC colours and cast alerts moved here from the Look tab.", feature = "nameplates" },
                    { "Unit frames > Effects: the same for unit frames. Low health or power, a buff or debuff, a class, a raid group, aggro, out of range, dead or offline can make a frame glow, change colour, show a word or a picture, or play a sound.", feature = "unitframes" },
                    { "Unit frames > Text: the name and the health text can also show level, class, race, raid group and power. You can write text pieces of your own in Lua.", feature = "unitframes" },
                    "Fonts & Textures > Your files: add a font, bar texture, sound, border or background of your own once, and it is in every list.",
                    "Profiles > Custom Lua: a few lines of your own Lua, run at login or when something happens in the game. An error in one never breaks the rest.",
                    { "Buffs: choose when the buff rows show (always, in or out of combat, in a group, with a target and more).", feature = "buffs" },
                    { "Warrior HUD: choose when each piece shows.", feature = "hud_warrior" },
                    { "Priest HUD: choose when each piece shows.", feature = "hud_classes" },
                },
            },
            {
                type = "changed",
                items = {
                    { "Consumable bars: your settings carry over to and from Zac's Consumable Bars.", feature = "consbars" },
                    { "Crosshair: your settings carry over to and from Zac's Crosshair.", feature = "nameplates" },
                },
            },
            {
                type = "fixed",
                items = {
                    { "Pull and break timers: a timer that was already running when you logged back in or joined the raid late did not show.", feature = "raid_timers" },
                    { "Classic raid frames: in a raid, your own party was drawn over Group 1.", feature = "unitframes" },
                },
            },
        },
    },
    {
        version = "3.0.21",
        date = "2026-11-27",
        title = "The website's new address, a raid timer that waits for the pull, and Oil of Immolation on the swing timer",
        titles = { forever = "The website's new address, and a raid timer that waits for the pull", retail = "The website's new address, and a raid timer that waits for the pull" },
        sections = {
            {
                type = "changed",
                items = {
                    "The website has a new address: zacaddons.com. The report, suggest and website buttons, and /zui report and /zui suggest, now open it.",
                },
            },
            {
                type = "fixed",
                items = {
                    { "Raid timer: a buff or ability used before the pull (a Bloodrage, say) started the clock early. It now starts at the first hit on an enemy.", feature = "raid_clear_timer" },
                    { "Swing timer: using Oil of Immolation starts your swing over, and the swing bar now shows that.", only = { "era", "tbc" } },
                },
            },
        },
    },
    {
        version = "3.0.20",
        date = "2026-11-25",
        title = "A website for reports and ideas, and lists that show every choice whole",
        sections = {
            {
                type = "added",
                items = {
                    "ZacUI has a website: what changed in every version, bug reports and feature suggestions. /zui report and /zui suggest give you the link with your version filled in. So do the buttons under Need help? on the Overview page and the headset button beside Discord and Twitch.",
                    { "Action bars: a key name too long for its button is drawn a little smaller so the whole name shows. A tick under Keys turns it off.", feature = "bars" },
                    "Tooltips: a skinnable corpse can show the skinning skill it needs. Off until you turn it on.",
                    { "Bags: items you cannot use can be tinted. Off until you turn it on.", feature = "bags" },
                    "Unit frames: the power bar can hide on a target that has no mana, rage or energy. Off until you turn it on.",
                    "Profiles: an exported profile remembers the screen it was made on, and importing it on a different screen says so.",
                    { "Scrolling text: the extra attacks line (Windfury) is offered on WoW Forever, and /zui combattext lists what the game reports there.", only = "forever" },
                },
            },
            {
                type = "changed",
                items = {
                    "Dropdown lists are as wide as their longest choice, so nothing in an open list is cut short.",
                },
            },
            {
                type = "fixed",
                items = {
                    "Searching the settings made the game stutter. It no longer does.",
                    "Dropdown lists opened bigger or smaller than their box when the settings window was not at 100%.",
                    "Settings window: two page descriptions were cut short, and one row in the unit frames preview's list stuck out.",
                    { "Auction house: the Auctions column heading was cut short.", feature = "auction" },
                },
            },
        },
    },
    {
        version = "3.0.19",
        date = "2026-11-22",
        title = "Timers that catch up when you join late, and easier bag pins",
        titles = { retail = "Timers that catch up when you join late" },
        sections = {
            {
                type = "added",
                items = {
                    "Pull and break timers: join a group late, or log in while one is running, and the bar catches up. A running break is asked from the group's ZacUI and DBM users, a pull countdown from its ZacUI users.",
                    "/zui timers shows what the pull and break timers asked for and what came back, for when a bar does not show.",
                    { "Bags: take an item out of the pinned row with the x in its corner while you hold Alt, or right-click the + for a list of everything pinned. The Bags page, Look tab, picks the key.", feature = "bags" },
                },
            },
            {
                type = "fixed",
                items = {
                    "A cooldown that began before your PC was restarted showed as a full, greyed cooldown on bag items, bars and trackers. It shows the time really left.",
                    { "Warrior HUD: the second trinket's icon shows its active time, and each trinket icon shows its own trinket's buff. Any trinket you use shows its active time.", feature = "hud_warrior" },
                    "Party frames under the Classic, WoW Forever and Blizzard styles: the samples in move mode and in the settings look like the real frames, and the real ones no longer sit off to one side after a size change.",
                    { "Seamless map: an error that could come up while the map window changed size.", feature = "worldmap" },
                },
            },
        },
    },
    {
        version = "3.0.18",
        date = "2026-11-20",
        title = "A chat window that stays put in raids",
        sections = {
            {
                type = "fixed",
                items = {
                    "With \"Same chat size and spot on every character\" on, the chat window could jump to the game's default place and back over and over in a raid, and the raid or party frames in the chat box went with it or were left out of place until the fight ended. The window stays on its spot.",
                },
            },
        },
    },
    {
        version = "3.0.17",
        date = "2026-11-20",
        title = "A size for every piece on screen, a macro cleaner, and boss loot",
        sections = {
            {
                type = "added",
                items = {
                    "One size for everything ZacUI puts on screen: a slider on the Movers page and in Edit Mode. It reaches the class HUD, trackers, timers, alerts, consumable bars, unit frames, action bars, nameplates and meter windows.",
                    "Edit Mode: each piece has its own size. Pick a piece to make it smaller or bigger, or to set its width, height, icon size and spacing right there.",
                    { "Class HUDs: every piece has its own scale, and the mana and energy tick strips have a height.", feature = "hud_classes" },
                    "Macro cleaner: every macro in one list with a tick. Delete many at once, see which ones nothing uses, and bring one back from the bin. Open it with /zui macros or the Clean up button on the macro window.",
                    "The macro cleaner can also delete by itself: macros another addon keeps making, or macros that have gone unused for a number of days. Off until you turn it on under Quality of life, Macros.",
                    "Boss loot: a small card of what a boss dropped and who got it. Off until you turn it on under Quality of life.",
                    "Loot rolls: a card style with the item's name, bind type and time left, and every part of it is a setting. A new install starts with it; yours stays as it was until you pick it.",
                    "Loot rolls: the need, greed and pass buttons can wear the game's 3D art or flat icons.",
                    { "Seamless map: Map style in its menu, to go back to the game's map or choose again.", feature = "worldmap" },
                    "Tooltips: a tick to hide the \"Made by\" line on crafted items.",
                },
            },
            {
                type = "changed",
                items = {
                    "Borders and thin lines are one screen pixel wide at every UI scale.",
                    { "Class HUDs: a new setup places the trinket row where every screen size shows it. A HUD already set up keeps its place.", feature = "hud_classes" },
                },
            },
            {
                type = "fixed",
                items = {
                    "Bars, timers and other pieces could draw over the open world map. They go behind it now and come back when it closes.",
                    { "Seamless map: dragging the map's header did not move the map.", feature = "worldmap" },
                    "Changing a meter window's scale from its header menu moved the window. It stays in place.",
                },
            },
        },
    },
    {
        version = "3.0.16",
        date = "2026-11-19",
        title = "Chat that keeps its place and its font, and icon sizes on nameplates",
        sections = {
            {
                type = "added",
                items = {
                    { "Nameplates: each debuff group has its own icon size, and icon rows have a setting for the space between icons. Raid mod icons have a size as well.", feature = "nameplates" },
                    { "Warrior HUD: the second trinket slot can be added to the buff row.", feature = "hud_warrior" },
                    { "Hunter HUD: the Auto Shot bar has its own width and height.", feature = "hud_classes" },
                },
            },
            {
                type = "changed",
                items = {
                    { "Class HUDs: a new setup starts with trinket slot 1 only, and slot 2 is a tick on the page. A HUD already set up keeps what it shows.", feature = "hud_classes" },
                },
            },
            {
                type = "fixed",
                items = {
                    "The chat window could jump back to the game's Edit Mode position after a portal, a summon or closing Edit Mode. It stays where you put it, and moving it in Edit Mode is kept.",
                    "The font picked on Fonts & Textures did not always reach the game's chat windows, or was gone after a reload.",
                    "A font, size or outline picked for chat messages on the Chat page could be lost after a loading screen.",
                    "An error at login when another addon's copy of a shared library was broken. The minimap button loads anyway.",
                },
            },
        },
    },
    {
        version = "3.0.15",
        date = "2026-11-19",
        title = "Looks you can pick: window finish, buttons, the minimap's pieces and the button tray",
        sections = {
            {
                type = "added",
                items = {
                    "Style page: the window finish is a choice. Pick a preset (soft depth, flat, dark bands, an accent line under title bars, textured) or set the depth, outlines and one of nine textures yourself.",
                    "Style page: button depth from flat to deeper, and a plain look for a window's main button.",
                    "Style page: mouse wheel speed, and smooth scrolling on or off.",
                    { "Minimap: the backing behind the clock, zone name and the other pieces is a choice: solid box, soft shadow, outline only, glass plate, edge fade, or your own.", feature = "minimap" },
                    { "Button tray: it can sit on any edge of the minimap, as a band on the map, or as a tab that opens a grid. It can come out while the mouse is on the map or stay out.", feature = "minimap" },
                    { "Class HUDs: totem timers for Shamans, your own spell, item, buff and debuff icons, marks and the cast's cost on the power bar, a cast bar, and icons that show only with a talent or in a stance or form. All off until you switch them on.", feature = "hud_classes" },
                    { "Class HUDs: the game's rotation helper can light the next spell.", only = { "forever", "retail" } },
                    { "A class resource bar: Holy Power, combo points, Chi, Soul Shards, Essence, Arcane Charges, runes, Stagger and soul fragments. Ironfur and Ignore Pain can show as a time-left bar. Spells with charges show their count.", only = "retail" },
                    { "Raid timer: \"The clock starts at\" picks between the first fight with a kill and the first time you enter combat.", only = { "era", "tbc" } },
                    { "Readycheck raid configs can hide the damage meter's windows while you are in that raid. The meter keeps counting.", feature = "meter_parser" },
                    { "Warrior HUD: a cooldown linked to a Readycheck boss reminder reads WAIT until that reminder goes off.", feature = "hud_warrior" },
                },
            },
            {
                type = "changed",
                items = {
                    { "Consumables bar: the Horde mode option is gone. One \"Weapon stones\" switch turns the bar's weapon buttons on or off, and \"Weapons shown\" picks which ones. The main hand button starts hidden only for Horde on Classic Era.", feature = "consbars" },
                    { "New installs start with a soft shadow behind the minimap's pieces and the button tray on the minimap's left edge. A setup already in use is unchanged.", feature = "minimap" },
                    { "Raid timer: a boss pull starts the clock even when you are not in combat yet, and it starts when you arrive in the middle of a fight.", feature = "raid_clear_timer" },
                },
            },
            {
                type = "fixed",
                items = {
                    { "Raid timer: a trash skip before the first pull started the clock. A fight with no kill no longer counts as the start.", only = { "era", "tbc" } },
                },
            },
        },
    },
    {
        version = "3.0.14",
        date = "2026-11-16",
        title = "WoW Forever: game styles that fit, and the game's own micro menu and bags",
        titles = { era = "Windows and buttons with more depth", tbc = "Windows and buttons with more depth",
                   retail = "Windows and buttons with more depth" },
        sections = {
            {
                type = "added",
                items = {
                    "ZacUI's windows have a little shading, lit edges and raised title bars instead of one flat colour. The Style page has a \"Surface finish\" slider; 0% brings the flat windows back.",
                    "Action bars page, Advanced tab: \"Arrange for this style\" lays your bars out again for the style you picked.",
                    { "Gear slots in the character and inspect windows show each item's level.", only = "forever" },
                    { "Blizzard style: party frames wear the live game's party frame.", only = { "forever", "retail" } },
                    { "Blizzard style: the quest tracker wears the live game's art.", only = "forever" },
                },
            },
            {
                type = "changed",
                items = {
                    "Buttons and the settings window's page rows stand out more: a brighter raised face, a clearer outline and a thin shadow underneath.",
                    "Popup buttons are raised like every other button. The main choice has a gold face, a destructive one a red face.",
                    "Bars you have not moved are laid out again when you pick another style. Bars you moved stay where you put them.",
                    { "Under a game style the micro menu and the bag bar are the game's own, where the game puts them. Move them in the game's Edit Mode.", only = "forever" },
                    { "Under a game style the first action bar stays beside the game's micro menu, with the end cap at the end of the row and the XP bar across it.", only = "forever" },
                    { "Under Classic WoW UI and Blizzard style the game's windows wear ZacUI's style. Bars, unit frames, chat, minimap and the quest tracker keep the style you picked.", only = "forever" },
                    { "The character and inspect windows are the game's own, in ZacUI's style.", only = "forever" },
                    { "The Reputation, Skills, Statistics, Currency and PvP pages are styled.", only = "forever" },
                    { "New installs start with ZacUI's focus frame on.", feature = "uf_focus" },
                    { "Under Classic WoW UI and Blizzard style ZacUI's focus frame is switched on once, so it matches the other frames.", only = "forever" },
                },
            },
            {
                type = "fixed",
                items = {
                    { "The merchant window showed an error and overlapped its title.", only = "forever" },
                    { "The quest window showed the game's frame through ZacUI's.", only = "forever" },
                    { "The trade window showed the other player's portrait over the header.", only = "forever" },
                    { "An error when a target's cast was interrupted.", only = "forever" },
                    { "The stance bar sat left of the gryphon under a game style.", only = "forever" },
                    { "Minimap zoom jittered.", only = { "forever", "retail" } },
                    { "Classic WoW UI: a window's bottom tabs were the wrong size.", only = { "forever", "retail" } },
                    { "Bags under a game style: doubled labels on the Groups and Sort buttons.", feature = "bags" },
                },
            },
        },
    },
    {
        version = "3.0.12",
        date = "2026-11-15",
        title = "Shorter loading screens, a faster threat meter, and game styles on more of the screen",
        titles = { retail = "Shorter loading screens and game styles on more of the screen" },
        sections = {
            {
                type = "added",
                items = {
                    "The settings window loads when you first open it, so logging in is quicker.",
                    { "The boss mods for the five Classic raids load when you walk into the raid, not at login.", feature = "raidmods", only = "era" },
                    { "Threat meter: your row, the tank's row and \"You pull at\" update the moment your threat changes.", feature = "meter_threat" },
                    { "Threat meter: \"Make my row stand out\", with a colour of its own. On the Damage meter page, General tab.", feature = "meter_threat" },
                    { "Warrior HUD: Blood Fury, Berserking, War Stomp and Will of the Forsaken. On for Horde warriors.", feature = "hud_warrior" },
                    { "Warrior HUD: Fetish of the Sand Reaver's buff shows on the buff row with the trinket's icon.", feature = "hud_warrior", only = "era" },
                    { "Bags: a side-rail window style with a keyring, a pinned row and All, Kind and New views. Bags page, Look tab.", feature = "bags" },
                    { "World map: a new install is asked which map style to use the first time the map opens.", feature = "worldmap" },
                    "Under WoW Forever, Blizzard style and Classic WoW UI, ZacUI's raid timers, flight timer, buff reminder tracker, HUD icons and the raid mods' bars and icons now wear that style.",
                    "/zui perf shows what ZacUI is costing you.",
                },
            },
            {
                type = "changed",
                items = {
                    "New installs open ZacUI's windows at 80% size, and popups follow the settings window's size.",
                    "Every scroll bar is the same grey.",
                    "The colour picker no longer stutters while you drag.",
                    { "Under a game style the world map is the game's own window. ZacUI's map window and the seamless map are ticks on the Maps page.", feature = "maps" },
                    { "Under a game style the auction house is the game's own.", feature = "auction" },
                    { "A new install that picks a game style starts on the game's own bags.", feature = "bags" },
                    { "Raid mods: bars and warnings match ZacUI's look under ZacUI's style.", feature = "raidmods" },
                    { "Warrior HUD: a buff that ends fades out where it stands. No more empty slot on the buff row.", feature = "hud_warrior" },
                    { "Horde warriors on Classic Era: the Salvation icons and \"Drop Salvation while tanking\" are gone. There are no paladins to give it.", only = "era" },
                    { "Weapon stones: the menu and tooltip show your pick even when you carry none, and which stone is used instead.", feature = "consbars", only = "era" },
                    "Chat and unit frames do less work while nothing is happening.",
                },
            },
            {
                type = "fixed",
                items = {
                    { "The on/off switches in the settings sidebar did nothing on WoW Forever.", only = "forever" },
                    { "An error from heal prediction on WoW Forever with OldRaidFrames installed.", only = "forever" },
                    { "An error from the seamless map when zoomed far in.", feature = "worldmap" },
                    { "A purple ring on weapon stone buffs on the buff bar.", feature = "buffs", only = "era" },
                    { "Quick Keybind Mode: Escape no longer leaves the mode, and the game's extra action button no longer takes your key presses.", feature = "bars" },
                    { "Dropping a spell on a bar in combat no longer raises an \"action blocked\" error. A chat line says to drop it after the fight.", feature = "bars" },
                    { "The trade window's header matches the other windows.", feature = "windows" },
                },
            },
        },
    },
    {
        version = "3.0.11",
        date = "2026-11-12",
        title = "A changelog for the game version you play",
        sections = {
            {
                type = "changed",
                items = {
                    "What's New and the Changelog page list only the changes for the game version you are playing.",
                },
            },
        },
    },
    {
        version = "3.0.10",
        date = "2026-11-12",
        title = "A world-buff switch for the buff remover, and a smoother warrior HUD",
        titles = { tbc = "Whirlwind over Execute, and a smoother warrior HUD",
                   forever = "Whirlwind over Execute, and a smoother warrior HUD",
                   retail = "A solid resize corner" },
        sections = {
            {
                type = "added",
                items = {
                    { "Buff remover: an \"Only while world buffs are out\" switch. With no world buff on you nothing ticked is cancelled; once you have one, everything ticked goes as usual.", feature = "buff_remover" },
                    { "Buff remover: while that switch is on, a buff can be marked \"even with no WBs\" so it always goes. Salvation while tanking always goes too.", feature = "buff_remover" },
                    { "Hesitation prompts: in execute range, Whirlwind is marked ahead of Execute when there are enough mobs for it. It has its own switch.", feature = "hesitation" },
                    { "Hesitation prompts: a Glide option. The icons over your target fade, slide and grow instead of jumping.", feature = "hesitation" },
                    { "With Readycheck installed, its route tracker can sit along the top of the chat box in a raid, above the raid frames. The switch is on the Chat page under \"In a raid\", with two more for how gear swaps show on it.", only = { "era", "tbc" } },
                },
            },
            {
                type = "changed",
                items = {
                    { "Warrior HUD: icons grow smoothly, and an icon that leaves keeps its place for a moment so the row does not jump twice.", feature = "hud_warrior" },
                    "Every window's resize corner is one solid corner that lights up under the mouse and while you drag it.",
                },
            },
            {
                type = "fixed",
                items = {
                    { "A first login no longer ticks buffs for removal on a warrior, changes attack macros or makes a macro called \"dummy\".", feature = "buff_remover" },
                    { "Hesitation prompts: an ability that comes off cooldown during the global cooldown counts as ready.", feature = "hesitation" },
                    { "Hesitation prompts: Arms warriors get Mortal Strike where Bloodthirst would be.", feature = "hesitation" },
                    { "Hesitation prompts: Whirlwind was rated too high with a fast main-hand weapon.", feature = "hesitation" },
                    "The map window's title bar no longer shows a lighter slab behind it.",
                    { "Auction house: the line saying what you bought no longer flickers while buying stacks.", feature = "auction" },
                },
            },
        },
    },
    {
        version = "3.0.9",
        date = "2026-11-11",
        title = "The old raid frames, and one look everywhere",
        sections = {
            {
                type = "added",
                items = {
                    "With the Classic WoW UI style your raid uses the old Blizzard raid frames: class colours, groups four across, pets and main tanks. /orf opens their options.",
                    "Edit Mode: a Previews button shows or hides what is drawn under the boxes, and each frame's preview can be switched on its own. Right-click a frame in the Frames list.",
                    "Edit Mode: the party preview and the raid preview each have their own switch.",
                    "The bags and the auction house show an icon on their title bar.",
                },
            },
            {
                type = "changed",
                items = {
                    "The game's Options window matches ZacUI's settings window.",
                    "Checkboxes, dropdowns, sliders, tabs and text boxes look the same everywhere, inside the settings window and out.",
                    "Game windows that ZacUI restyles have their title at the left in ZacUI's font, over the same flat header as ZacUI's own windows.",
                    "The bar under the chat and the button column beside it are solid. The chat itself stays see-through.",
                    "The damage meter's menu page is the same grey as the other windows.",
                    "Dark window colours saved by older versions give way to the new lighter ones. Colours you picked yourself are kept.",
                    "The first-time tips in the settings window open beside it instead of over the tabs.",
                },
            },
            {
                type = "fixed",
                items = {
                    { "Buff remover: going to Defensive Stance and straight back no longer cancels Salvation.", feature = "buff_remover" },
                    "Edit Mode: a small slip of the mouse while clicking a frame no longer moves it.",
                    { "The auction buying window keeps its size when you press Buy.", feature = "auction" },
                    "The damage meter preview's size note no longer sits under the Layout button.",
                    "The mail windows have ZacUI's scroll bars.",
                },
            },
        },
    },
    {
        version = "3.0.8",
        date = "2026-11-10",
        title = "TBC raid mods, and class HUDs for your spec",
        titles = { era = "Class HUDs for your spec, and a buff filter",
                   forever = "Class HUDs for your spec, and a buff filter",
                   retail = "A first class HUD for Retail, and a buff filter" },
        sections = {
            {
                type = "added",
                items = {
                    { "Every class HUD starts on your spec's own list, with separate lists for Classic Era, TBC and WoW Forever.", only = { "era", "tbc", "forever" } },
                    { "Warrior, priest and paladin HUDs follow your spec too. Characters that already use them keep exactly what they had.", feature = "hud_classes" },
                    { "Warrior HUD: a row for debuffs on your target, such as Sunder Armor stacks and Demoralizing Shout.", feature = "hud_warrior" },
                    { "Priest HUD: a row for your own buffs. Paladin HUD: a row for your judgements on the target.", feature = "hud_classes" },
                    "A \"Show spells you haven't learned yet\" option on every class HUD.",
                    { "A first class HUD for Retail, for all classes. It is off until you switch it on and has not been tested in the game yet.", only = "retail" },
                    "A filter for buffs and debuffs on unit frames and on the nameplates' simple debuff row: pick what shows, add spells to always or never show, and set limits. Your old settings carry over.",
                    "Edit Mode has a bar across the top, and the box you click shows its own actions. Class HUDs show their real icons while you place them.",
                    { "The raid mods' boxes stay out of Edit Mode until you press \"Raid mods\" on the bar.", feature = "raidmods" },
                    "Bags can be split into groups by kind with the Groups button. New items get a gold edge, and a small bar shows how full your bags are.",
                    { "The auction buy window shows the item's quality and a progress bar, and can list every auction it will buy.", feature = "auction" },
                    { "TBC raid mods are filled out for all nine raids, Karazhan to Sunwell: cast bars with a KICK mark, debuff lists, tank icons, stand-in-it alarms and many more boss timers.", only = "tbc" },
                    { "Buff reminders on TBC: Commanding Shout, Earth Shield and the Master Soulstone. Fear Ward for priests who know it.", only = "tbc" },
                    { "Buff reminders can be limited to TBC's raids.", only = "tbc" },
                    "Your own buffs and debuffs by the minimap can use the buff filter, and party and raid frames can have a filter of their own.",
                    "A \"Seen lately\" list on the filter page: always show or never show a buff with one click.",
                    "Bags: an option to put Search and Sort on the title bar.",
                },
            },
            {
                type = "changed",
                items = {
                    "The settings window has a new look: sidebar pages, tabs and buttons are proper buttons, and section titles have a line across the page.",
                    "Custom nameplate debuffs can be added by name as well as by spell ID.",
                    "The window's corner buttons (reload, size, fold, close) are small raised buttons.",
                    "Options that do nothing on a game version are hidden on that version.",
                    { "The Darkmoon Faire mark on the damage meter hides while you have the fortune yourself, and is offered on Classic Era only.", feature = "meter_dmf" },
                    "The \"What's New\" window and the scroll bars match Readycheck's.",
                    "The map and the skinned game windows have the same flat header as the rest of ZacUI.",
                    "Edit Mode is easier to use: a line under the bar says how it works, the list shows what you can move first, and the box you click only offers what it can do.",
                    "Windows outside the settings window are a lighter grey instead of near-black.",
                    { "The auction buying window is much smaller.", feature = "auction" },
                    "On a fresh install more frames start in spots where they don't overlap. Setups you already have are not moved.",
                    "The settings search remembers what it has read, so it no longer stalls the first time you search each session.",
                },
            },
            {
                type = "fixed",
                items = {
                    "Several class HUD icons that tracked the wrong spell or never lit up, mostly on TBC.",
                    "Updating no longer changes the nameplate sizes you already had.",
                    "Scrolling a long page no longer slows down near the top and bottom.",
                    "Slider handles were dark instead of gold.",
                    "A line no longer runs through the percent text on the nameplate threat bar.",
                    { "Retail: the backpack icon was invisible, bag icons had black corners, and a gold line crossed the character window.", only = "retail" },
                    "Typing in the bag search or the Edit Mode search no longer lags.",
                    "Text on the Edit Mode bar no longer overlaps.",
                    "Features that are switched on can be placed in Edit Mode before they first appear.",
                },
            },
        },
    },
    {
        version = "3.0.6",
        date = "2026-11-09",
        title = "Move the previews around",
        sections = {
            {
                type = "added",
                items = {
                    "Drag a settings preview to move it around while you're zoomed in.",
                },
            },
            {
                type = "fixed",
                items = {
                    "Releases reach CurseForge again: 3.0.3 to 3.0.5 never made it there, and everything in them is in this version.",
                },
            },
        },
    },
    {
        version = "3.0.5",
        date = "2026-11-08",
        title = "Clear nameplate bars",
        sections = {
            {
                type = "fixed",
                items = {
                    "Nameplates under the game styles show nothing behind the missing health - no grey backing or white wash.",
                    "Nameplates under the Forever and live styles use the game's own bar art.",
                    "The game options window under the 2004 style has one close button, not two.",
                    "Quest and gossip text under the game styles is no longer heavy black.",
                    "No more blocked-action error when hovering an action button in combat.",
                    { "Action bar icons under the live style on WoW Forever fill their slots again.", only = "forever" },
                },
            },
        },
    },
    {
        version = "3.0.4",
        date = "2026-11-08",
        title = "Party frames and a new buy window",
        sections = {
            {
                type = "added",
                items = {
                    "Scroll the mouse wheel over a settings preview to zoom it in and out.",
                },
            },
            {
                type = "changed",
                items = {
                    "Party frames wear the game's own small party frame under the Classic, WoW Forever and Blizzard styles.",
                    { "The auction house buy window is redesigned: the item with its icon, what you've bought and spent, and one clear price button.", feature = "auction" },
                    "The key ring is a square slot with its own icon, like the bags beside it.",
                },
            },
            {
                type = "fixed",
                items = {
                    "Nameplates under the game styles have nothing behind the health bar, and no white wash on your target.",
                    "Party power bars (rage, energy, mana) show under the game styles instead of a white bar.",
                },
            },
        },
    },
    {
        version = "3.0.3",
        date = "2026-11-08",
        title = "Sharper buttons and a Twitch link",
        sections = {
            {
                type = "added",
                items = {
                    "A Twitch button next to the Discord one in the settings.",
                    "Classic WoW UI: the original stone bar behind the main action bar.",
                },
            },
            {
                type = "changed",
                items = {
                    "Close buttons, switches and slider knobs are sharper at any UI scale.",
                    "Settings: Reload and the window's size are small icons in the header; the bar along the bottom is gone.",
                    "The colour picker is smooth, and right-clicking a colour box resets it.",
                    "Small popups have a smaller close button, and their buttons always show.",
                    "Chat: the icons sit in a column joined to the chat's left side and show when the mouse is over the chat (the Chat page can keep them always up). The Party / Chat / Hide msgs buttons over the chat are gone - the icons do the same jobs.",
                    "Style page: a part ticked under a look can be unticked again.",
                    "The \"Move in Edit Mode\" tag on the settings pages is gone; Edit Mode is in the sidebar.",
                    "Windows use the flat header from the settings, with no sparkle.",
                    "Bags under the WoW Forever and Blizzard looks use the game's own bag window: the portrait, rim, title, close button and coin box.",
                    { "Classic WoW UI on WoW Forever: the minimap gets the 2004 grey ring and zone bar, the character pane and spellbook the 2004 look, and the bag bar and menu buttons their 2004 art.", only = "forever" },
                    "Nameplates: the hesitation icons sit above the mob's name instead of on it, and Demoralizing Shout shows with your other debuffs under the bar.",
                    "The changelog window is more compact.",
                    { "Classic WoW UI on WoW Forever: the game's own windows (character, spellbook, vendors, quests, mail, bank, friends, options, popups, tooltips and more) wear the 2004 border, gold title, round close button, old tabs and old buttons.", only = "forever" },
                    "Known issue: a few windows may still not fully match the look you picked (the world map keeps ZacUI's own frame). Keep sending screenshots.",
                },
            },
            {
                type = "fixed",
                items = {
                    { "Buffs and the bag bar were not getting ZacUI's look on Era and TBC.", only = { "era", "tbc" } },
                    { "A second close button on the loot window on Era and TBC.", only = { "era", "tbc" } },
                    "Square corners on the nameplate target glow.",
                    { "The colour picker's colour wheel was blank on Era and TBC, and the picker could open behind the settings.", only = { "era", "tbc" } },
                    { "The mount button on Era and TBC used a call that only works on WoW Forever and never mounted you; it uses your mount from your bags again.", only = { "era", "tbc" } },
                    { "The auction house buy window: the Buy button no longer covers the text, and it shows the amount and price again.", feature = "auction" },
                    "An error in the unit frame preview.",
                },
            },
        },
    },
    {
        version = "3.0.2",
        date = "2026-11-08",
        title = "Quieter starting settings",
        sections = {
            {
                type = "changed",
                items = {
                    "A fresh install starts with the warrior HUD, the hesitation prompts, the threat screen glow and scrolling combat text off. Each one can be turned on in the settings.",
                },
            },
        },
    },
    {
        version = "3.0.1",
        date = "2026-11-08",
        title = "A smoother setup and better starting settings",
        sections = {
            {
                type = "added",
                items = {
                    "A Discord button to contact Zac for help.",
                    "Chat: buttons on the rail to swap between the chat and the raid frames.",
                },
            },
            {
                type = "changed",
                items = {
                    "The first-time setup is one flow: pick a look, pick your parts, done.",
                    "Popups and their headers match the new settings window.",
                    "Bags and the bank follow the look you pick.",
                    "The chat rail sits on the right of the chat and never changes the chat's size.",
                    "A fresh install starts with one damage meter window, the threat window closed and the minimap button tray off.",
                    "A fresh install under the ZacUI look gets a clean action bar layout, shorter unit frames and cleaner nameplates, and the game's own damage meter stays hidden.",
                    "The XP bar is never wider than the main action bar.",
                },
            },
            {
                type = "fixed",
                items = {
                    { "An error from nameplates on WoW Forever.", only = "forever" },
                    "An error from the chat rail at login.",
                    "Tooltip boxes in the settings showing white.",
                    "Overlapping pieces in the settings preview.",
                },
            },
        },
    },
    {
        version = "3.0.0",
        date = "2026-11-08",
        title = "Looks, a new settings window and a polish pass on everything",
        sections = {
            {
                type = "added",
                items = {
                    "Pick a look: ZacUI, Classic WoW UI, WoW Forever (on Forever) or Blizzard style. Each one draws the unit frames, nameplates, action bars, buffs and windows in that style, and starts out looking like the real thing.",
                    "Classic WoW UI: the original player, target and target-of-target frames with round portraits, the original action buttons and the gryphons at the ends of the main bar.",
                    "WoW Forever and Blizzard style: the client's own frame, button, bar and nameplate art.",
                    "The look cards on the Style page and in the setup wizard preview the style before you reload.",
                    "Chat: an icon rail beside the chat with friends (and how many are online), copy chat, chat settings and scroll to newest. Guild, durability, channels and the chat menu can be added. Everything can be turned off.",
                    "Chat: a polished style for the panel, tabs and text, on by default and one switch to turn off.",
                    { "Damage meter: on WoW Forever and Retail, the game's own meter is used by default under the Forever and Blizzard looks. The Meter page lets you pick either one.", only = { "forever", "retail" } },
                    "Damage meter: a Classic-style meter for the Classic look.",
                    "Quests: hand-in and accept for you (never picks a reward or pays gold), objective and quest-complete sounds, progress told to your party, and the quest tracker hidden in raids.",
                    "Alerts: entering and leaving combat, group members dying, the instance reset line, and the screenshot text hidden.",
                    "Reminders for no pet, a pet on passive, nothing tracked, and low mana on a ready check.",
                    "A junk window listing your cheapest items to delete when your bags are full.",
                    "Character stats on screen, cursor rings, a target distance readout, and clock, coordinates, XP and supplies blocks for the chat bar.",
                    "Repair from guild funds, the skill a herb or ore node needs on its tooltip, and item level and BoE on gear in your bags.",
                    "Game art settings for the action bars: the gryphons and the bar frame can be turned on or off per bar.",
                },
            },
            {
                type = "changed",
                items = {
                    "A new settings window: bigger, with a sidebar, search, a pinned page title, banded rows and new round switches and sliders.",
                    "Turning a part on or off from the sidebar uses a small switch.",
                    "Unit frames, nameplates, action bars, buffs, consumables and buff reminders were reworked to a cleaner, sharper look under the ZacUI look.",
                    "Dragging things in the settings preview is much more accurate: pieces follow the cursor exactly, snapping only grabs nearby pieces, icons swap at the right moment and Escape cancels a drag.",
                    "Damage meter: the header no longer cuts off the name, mode tiles read in full on narrow windows, and the breakdown is now an easy-to-read table.",
                    "Icons are cropped a little more so the game's icon border never shows.",
                    "Bag bar and micro menu start where the game's own sat on a fresh install.",
                },
            },
            {
                type = "fixed",
                items = {
                    "Text on unit frames keeps its black outline.",
                    "Frames you had placed or sized are never moved or resized by an update.",
                    "A Classic setup no longer picks up ZacUI-look styling.",
                    "Several checkboxes that could not be turned off now can.",
                    "Reset ZacUI now opens the setup wizard afterwards.",
                    "A minimap button error some players saw at login.",
                },
            },
        },
    },
    {
        version = "2.0.0",
        date = "2026-11-01",
        title = "Changelog",
        sections = {
            {
                type = "added",
                items = {
                    "A changelog. What is new in each version shows here, and once after you update.",
                },
            },
        },
    },
}

-- A TAGGED LINE WRITES ITSELF AS ITS TEXT. The release notes are made by
-- joining each line onto "- " (the release tool, outside the addon), and a
-- tagged line is a table: joined as it stood, 3.0.12's and 3.0.13's notes
-- could not be written and those versions were never packaged. With this a
-- tagged line joins as its words, wherever lines are joined into text.
local LINE = {
    __concat = function(a, b)
        if type(a) == "table" then a = a[1] or "" end
        if type(b) == "table" then b = b[1] or "" end
        return a .. b
    end,
    __tostring = function(t) return t[1] or "" end,
}
for _, entry in ipairs(ns.CHANGELOG) do
    for _, sec in ipairs(entry.sections or {}) do
        for _, item in ipairs(sec.items or {}) do
            if type(item) == "table" and getmetatable(item) == nil then setmetatable(item, LINE) end
        end
    end
end
