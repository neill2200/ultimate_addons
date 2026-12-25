# Ultimate Addons

Addons by **Neill83** for **World of Warcraft: Forever** (Interface 16001).

## Overview

| Addon (folder) | Version | What it does | Command |
|---|---|---|---|
| [Ultimate Combat](#ultimate-combat-beta) (`UltimateCombat`) | 0.6.4-beta | Shared combat features for the class modules | `/uc` |
| [Ultimate Warrior](#ultimate-warrior) (`UltimateWarrior`) | 2.3.15 | Warrior module | `/uw` |
| [Ultimate Rogue](#ultimate-rogue-beta) (`UltimateRogue`) | 0.2.3-beta | Rogue module | `/ur` |
| [Ultimate BGs](#ultimate-bgs-beta) (`Ultimate Battlegrounds`) | 0.2.3-beta | Battleground helper | `/ubg` |
| [Ultimate Quest](#ultimate-quest) (`UltimateQuest`) | 2.11.0 | Quest information on map and tooltips | `/uq` |
| [Ultimate Panel](#ultimate-panel) (`UltimatePanel` + 12 modules) | 2.4.2 | Configurable info panel | `/up` |

## Installation

Copy the folders you want into `World of Warcraft/_forever_/Interface/AddOns/`.

- **Ultimate Warrior** and **Ultimate Rogue** need **Ultimate Combat**.
- Every **Ultimate Panel** module needs **Ultimate Panel**.
- **Ultimate Quest** and **Ultimate BGs** work on their own.

---

## Ultimate Combat (Beta)

The shared core of Ultimate Warrior and Ultimate Rogue, with one settings window for all of them.

- **Combat text:** scrolling damage and healing numbers, with a choice of fonts.
- **Announcer:** voice lines and splash text for entering combat, kill streaks, finishing blows, boss victories, deaths and wipes. Voices depend on race and gender.
- **Weapon skill bars:** main hand, off hand, ranged and Defense, with a "+1" on each skill-up.
- **Level-up banner:** your new level plus time played, kills and best kill streak for the last one.
- **Enemy nameplates:** three styles (berserk, plate, minimal) in faction colours, with a cast bar.
- **Racials:** icons and cooldowns for your race's abilities.
- **Spell alerts:** glowing crescents around your character while an ability is ready.
- Minimap button and data broker entry (Bazooka, Titan Panel and similar).

## Ultimate Warrior

Warrior module for Ultimate Combat.

- **Ability alerts:** large icons when an ability is ready, such as Overpower, Revenge, Execute and Victory Rush, plus reminders such as Battle Shout. Many more abilities can be switched on.
- **Momentum meter:** a bar that fills while you fight and drains when you stop, with five stages up to "BERSERK!".
- **Gore Drinker tracker:** time and uses left on the Fury talent's healing buff.

## Ultimate Rogue (Beta)

Rogue module for Ultimate Combat.

- **Ability alerts:** Riposte after a parry, and a Slice and Dice reminder.
- **Combo points:** shown on the target's nameplate or in a movable frame, with an optional energy bar. Styles follow the nameplate style.
- **Poison reminder:** out of combat, from level 20, warns when a weapon has no poison or it is about to run out.

## Ultimate BGs (Beta)

Battleground helper with its own settings window.

- **Queue alert:** your queues and waiting time, and a countdown when one pops.
- **Match timer and win prediction:** time to gate opening, match length, and who wins when in Arathi Basin and Darkspear Islands.
- **Objectives:** alerts, flag carriers (Warsong Gulch) and capture countdowns (Arathi Basin, Alterac Valley). These read English battleground messages, so they stay quiet on other client languages.
- **Match stats and score:** your own scoreboard line and the game's battleground score.
- **Map window:** the small battleground map and the trackers in one panel.
- **PvP gear and wallet:** gear for your class bought with honor and marks, with prices, your honor, marks and reputation.
- **Tweaks:** automatic spirit release and automatic leaving when the match ends.
- **Log window:** copyable debug output (`/ubg log`).

## Ultimate Quest

Keeps Blizzard's quest interface and adds the information it leaves out.

- Detailed quest tooltips on the minimap, world map, quest givers and quest items in your bags.
- Every available quest in your level range as a pin on the world map; click to set a waypoint.
- Sorting for the quest tracker, and optional sparkles on quest objects.
- Ships with its own quest database and translated quest data.

Commands and details: see `UltimateQuest/README.md`.

## Ultimate Panel

An info panel you place at a screen edge. Each feature below is a separate addon, so you can disable the ones you don't want. Right-click the panel for settings.

| Module | What it shows |
|---|---|
| `UltimatePanel` | The panel itself and its settings. Required by all modules. |
| `UltimatePanel_Addons` | Other addons' minimap buttons, bundled into one popup |
| `UltimatePanel_Auctions` | Active auctions of all your characters, with estimated time left |
| `UltimatePanel_Bags` | Free bag space, and a search of bags and banks across characters |
| `UltimatePanel_Coordinates` | Your map position, which you can post to chat |
| `UltimatePanel_Durability` | Equipment durability in percent, item by item on hover |
| `UltimatePanel_FlightTime` | Destination and time left on flight paths |
| `UltimatePanel_Gatherer` | Alternates Find Herbs and Find Minerals while you move, with node levels and sparkles |
| `UltimatePanel_Gold` | Total gold across your characters |
| `UltimatePanel_Professions` | Professions of all characters, and who still needs a recipe |
| `UltimatePanel_Ships` | Boat and zeppelin timers, learned by riding them |
| `UltimatePanel_Speed` | Movement speed as a percentage |
| `UltimatePanel_Time` | Local and server time |

---

## Credits and licenses

- Ultimate Quest is GPL-3.0-or-later. Its quest data comes from [QuestieDB](https://github.com/Questie/QuestieDB), and its object sparkle is based on Forever Loot Sparkles by Ashtar Senior.
- The fonts in `UltimateCombat/Media/Fonts` are under the SIL Open Font License 1.1.
- The Gatherer module is based on TrackingCycler. The Gold module uses code from AltGold 1.2.
