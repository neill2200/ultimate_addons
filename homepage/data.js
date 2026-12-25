/*
  All addon content lives here. Edit this file to add or update an addon;
  index.html, styles.css and app.js do not need to change.

  Screenshots: shot("folder/name", "what it shows") expects
  assets/img/folder/name.webp (1600 px wide) and name-800.webp (phones).
  A single file also works:  { src: "assets/img/ur/my.png", alt: "..." }
*/
function shot(path, alt) {
  return { src: "assets/img/" + path + ".webp", small: "assets/img/" + path + "-800.webp", alt: alt };
}

window.SITE = {
  author: "Neill83",
  allProjects: "https://www.curseforge.com/members/neill83/projects",

  // { name: "Discord", url: "https://..." }  The area stays hidden while this list is empty.
  socials: [],

  addons: [
    {
      id: "ultimate-combat",
      name: "Ultimate Combat",
      version: "0.6.4",
      beta: true,
      command: "/uc",
      logo: "assets/logos/uc.webp",
      curseforge: "https://www.curseforge.com/wow/addons/ultimate-combat",
      description: [
        "The shared core of Ultimate Warrior and Ultimate Rogue: combat text, voice announcer, weapon skill bars, level-up banner, enemy nameplates, racials and spell alerts.",
        "One settings window covers it and every class module."
      ],
      requirements: ["World of Warcraft: Forever (Interface 16001)", "Install the module for your class too: Ultimate Warrior or Ultimate Rogue."],
      features: [
        ["Combat text", "Scrolling damage and healing numbers, with a choice of fonts."],
        ["Announcer", "Voice lines and splash text for entering combat, kill streaks, finishing blows, boss victories, deaths and wipes. Voices depend on race and gender."],
        ["Weapon skill bars", "Main hand, off hand, ranged and Defense, with a +1 on each skill-up."],
        ["Level-up banner", "Your new level, plus time played, kills and best kill streak for the last one."],
        ["Enemy nameplates", "Three styles (berserk, plate, minimal) in faction colours, with a cast bar."],
        ["Racials", "Icons and cooldowns for your race's abilities."],
        ["Spell alerts", "Glowing crescents around your character while an ability is ready."],
        ["Settings profiles", "Save every setting in a profile and share it between characters."],
        ["Minimap button and data broker", "Also works with bar addons such as Bazooka and Titan Panel."]
      ],
      slides: [
        shot("uc/uc_combat_text", "Combat text: large damage numbers with NEW RECORD tags"),
        shot("uc/uc_announcer", "Announcer splash texts, from Fight and Double Kill to Victory and Game Over"),
        shot("uc/uc_weapon_skill", "Weapon skill bars for one-handed, dual wield and two-handed weapons"),
        shot("uc/uc_level_up", "Level-up banners in Horde red and Alliance blue"),
      ]
    },
    {
      id: "ultimate-warrior", color: "#c79c6e",
      name: "Ultimate Warrior",
      version: "2.3.15",
      beta: false,
      command: "/uw",
      logo: "assets/logos/uw.webp",
      curseforge: "https://www.curseforge.com/wow/addons/ultimate-warrior",
      description: [
        "The Warrior module for Ultimate Combat: large ability alerts, a momentum meter and a Gore Drinker tracker."
      ],
      requirements: ["World of Warcraft: Forever (Interface 16001)", "Ultimate Combat"],
      features: [
        ["Ability alerts", "Large icons when an ability is ready, such as Overpower, Revenge, Execute and Victory Rush, plus reminders such as Battle Shout. Many more abilities can be switched on."],
        ["Spell alerts", "Overpower, Execute, Revenge and Victory Rush can light up crescents around your character through Ultimate Combat."],
        ["Always show in combat", "Optionally keep every learned, enabled ability on screen, greyed out while you can't use it."],
        ["Momentum meter", "A bar that fills while you fight and drains when you stop, with five stages up to BERSERK!"],
        ["Gore Drinker tracker", "Time and uses left on the Fury talent's healing buff."]
      ],
      slides: [
        shot("uw/uw_ability_alerts", "Ability alert icons shown above a Warrior"),
        shot("uw/uw_momentum_meter", "Momentum meter stages from Warming up to BERSERK for Horde and Alliance"),
      ]
    },
    {
      id: "ultimate-rogue", color: "#fff569",
      name: "Ultimate Rogue",
      version: "0.2.3",
      beta: true,
      command: "/ur",
      logo: "assets/logos/ur.webp",
      curseforge: "https://www.curseforge.com/wow/addons/ultimate-rogue",
      description: [
        "The Rogue module for Ultimate Combat: Riposte and Slice and Dice alerts, combo points on the target's nameplate or in a movable frame, and a poison reminder."
      ],
      requirements: ["World of Warcraft: Forever (Interface 16001)", "Ultimate Combat"],
      features: [
        ["Ability alerts", "Riposte after a parry, and a Slice and Dice reminder."],
        ["Combo points", "On the target's nameplate or in a movable frame, with an optional energy bar. Styles follow the nameplate style."],
        ["Berserk fire", "In the berserk style the combo points burn, red for Horde and blue for Alliance."],
        ["Poison reminder", "Out of combat, from level 20, warns when a weapon has no poison or it is about to run out."]
      ],
      // Add screenshots here, for example: slides: [shot("ur/ur_banner", "Ultimate Rogue overview")],
      slides: []
    },
    {
      id: "ultimate-battlegrounds",
      name: "Ultimate BGs",
      version: "0.2.2",
      beta: true,
      command: "/ubg",
      logo: "assets/logos/ubg.webp",
      curseforge: "https://www.curseforge.com/wow/addons/ultimate-battlegrounds",
      description: [
        "A battleground helper for Warsong Gulch, Arathi Basin, Alterac Valley and Darkspear Islands: queue alerts, match timer and win prediction, flag and base objectives, enemy frames, map window, match stats, PvP gear and wallet."
      ],
      requirements: ["World of Warcraft: Forever (Interface 16001)", "Works on its own", "Objective alerts read English battleground messages, so they stay quiet on other client languages."],
      features: [
        ["Queue alert", "Your queues and waiting time, and a countdown when one pops."],
        ["Match timer and win prediction", "Time to gate opening, match length, and who wins when in Arathi Basin and Darkspear Islands."],
        ["Objectives", "Alerts, flag carriers (Warsong Gulch) and capture countdowns (Arathi Basin, Alterac Valley)."],
        ["Enemy frames", "A window next to the map panel shows the other team as raid-style boxes: class colors, health when the game shows it, greyed out when out of sight, and your target framed in white."],
        ["Target and call out", "Click an enemy to target them, Shift + click to post their name in battleground chat, Alt + click to mark them as a healer."],
        ["Enemy PvP ranks", "Each enemy box shows the PvP rank of players you have seen, with the rank name in the tooltip."],
        ["Enemy window settings", "Move and resize the window. It stays closed in Alterac Valley unless you turn that on."],
        ["Match stats and score", "Your own scoreboard line and the game's battleground score."],
        ["Map window", "The small battleground map and the trackers in one panel."],
        ["PvP gear and wallet", "Gear for your class bought with honor and marks, with prices, your honor, marks and reputation."],
        ["Exalted factions", "Optionally hide factions you are Exalted with from the reputation bars and the match summary."],
        ["Tweaks", "Automatic spirit release and automatic leaving when the match ends."],
        ["Log window", "Copyable debug output with /ubg log."]
      ],
      slides: [
        shot("ubg/ultimatebattlegrounds_banner", "Ultimate Battlegrounds overview: live panel, match summary and settings"),
        shot("ubg/ub_enemy_frames", "Enemy frames: class colors, health bars, PvP ranks, healer marks and click to target"),
        shot("ubg/ub_queue_panel", "Queue panel with honor, marks, reputation bars and queue times"),
        shot("ubg/ub_warsong_gulch", "Warsong Gulch flag carriers and match summary"),
        shot("ubg/ub_arathi_basin", "Arathi Basin base ownership and match summary"),
        shot("ubg/ub_alterac_valley", "Alterac Valley bunkers, towers and graveyards"),
        shot("ubg/ub_darkspear_islands", "Darkspear Islands flag and capture points"),
        shot("ubg/ub_gear_and_rewards", "PvP gear list with honor and mark costs"),
        shot("ubg/ub_settings", "Ultimate Battlegrounds settings window")
      ]
    },
    {
      id: "ultimate-quest",
      name: "Ultimate Quest",
      version: "2.11.0",
      beta: false,
      command: "/uq",
      logo: "assets/logos/uq.webp",
      curseforge: "https://www.curseforge.com/wow/addons/ultimate-quest",
      description: [
        "Keeps Blizzard's quest interface and adds what it leaves out: detailed tooltips, available quests as map pins with waypoints, tracker sorting and optional sparkles.",
        "It ships with its own quest database and translated quest data."
      ],
      requirements: ["World of Warcraft: Forever (Interface 16001)", "Works on its own"],
      features: [
        ["Minimap tooltips", "Level, difficulty, quest type, status, objectives with progress, storyline, zone, distance, rewards and whether the quest can be shared."],
        ["World map quests", "Every quest available in your level range as a pin, including the low-level quests Blizzard hides. Left-click sets a waypoint."],
        ["Blizzard's map pins", "The game's own quest pins get the same extra details."],
        ["Quest giver tooltips", "Hover an NPC or quest object to see its quests, with quest level and required level."],
        ["Quest items in your bags", "See which quest needs an item, and which quest items you can delete."],
        ["Tracker sorting", "Sort tracked quests by level or name."],
        ["Sparkles", "An optional gold sparkle on quest objects nearby (off by default, not in combat), and the game's loot glow on quest items."],
        ["Minimap button", "Open settings, toggle map quests and tooltips."],
        ["Languages", "Follows the game's language; Catalan can be chosen in the settings."]
      ],
      credits: [
        "Licensed under GPL-3.0-or-later.",
        "Quest data from QuestieDB.",
        "Object sparkle based on Forever Loot Sparkles by Ashtar Senior."
      ],
      slides: [
        shot("uq/uq_banner", "Ultimate Quest overview of map, minimap and quest giver tooltips"),
        shot("uq/uq_world_map", "World map tooltips for available and repeatable quests"),
        shot("uq/uq_map_pins", "Map pin on the world map and on the minimap"),
        shot("uq/uq_minimap", "Minimap tooltips with quest givers and objectives"),
        shot("uq/uq_quest_givers", "Tooltips on quest giver NPCs listing their quests"),
        shot("uq/uq_quest_details", "Quest details with level, zone, distance and rewards"),
        shot("uq/uq_sparkles", "Sparkles on a quest giver, a wanted poster and a quest item"),
        shot("uq/uq_settings", "Ultimate Quest settings window and minimap button")
      ]
    },
    {
      id: "ultimate-panel",
      name: "Ultimate Panel",
      version: "2.4.2",
      beta: false,
      command: "/up",
      logo: "assets/logos/up.webp",
      curseforge: "https://www.curseforge.com/wow/addons/ultimate-panel",
      description: [
        "An info panel for any screen edge, with 12 modules you can disable separately. Right-click the panel for settings."
      ],
      requirements: ["World of Warcraft: Forever (Interface 16001)", "Works on its own; every module needs the Ultimate Panel base addon."],
      featuresTitle: "Modules",
      features: [
        ["Addons", "Other addons' minimap buttons, bundled into one popup."],
        ["Auctions", "Active auctions of all your characters, with estimated time left."],
        ["Bags", "Free bag space, and a search of bags and banks across characters."],
        ["Coordinates", "Your map position, which you can post to chat."],
        ["Durability", "Equipment durability in percent, item by item on hover."],
        ["FlightTime", "Destination and time left on flight paths."],
        ["Gatherer", "Alternates Find Herbs and Find Minerals while you move, with node levels and sparkles."],
        ["Gold", "Total gold across your characters."],
        ["Professions", "Professions of all characters, and who still needs a recipe."],
        ["Ships", "Boat and zeppelin timers, learned by riding them."],
        ["Speed", "Movement speed as a percentage."],
        ["Time", "Local and server time."]
      ],
      credits: ["The Gatherer module is based on TrackingCycler.", "The Gold module uses code from AltGold 1.2."],
      slides: [
        shot("up/up_banner", "Ultimate Panel overview of its modules and tooltips"),
        shot("up/up_addons", "Addons module: minimap buttons collected in one popup"),
        shot("up/up_bags", "Bags module: space per character and bag search"),
        shot("up/up_coordinates", "Coordinates module with send to chat menu"),
        shot("up/up_flight_time", "Flight Time module showing destination and time remaining"),
        shot("up/up_gatherer", "Gatherer module switching between herbs and minerals"),
        shot("up/up_gold", "Gold module with totals for every character"),
        shot("up/up_professions", "Professions module and recipe tooltip"),
        shot("up/up_ships_zeppelins", "Ships and zeppelins module with arrival timers"),
        shot("up/up_speed", "Speed module standing still and running"),
        shot("up/up_time", "Time module with local and server time")
      ]
    }
  ]
};
