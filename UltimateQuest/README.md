# Ultimate Quest

An addon for **World of Warcraft: Forever** that keeps Blizzard's default quest UI but fills in the information it leaves out.

## Features

- **Minimap tooltips** – hovering a quest on the minimap adds level, difficulty, quest type (elite, group, dungeon, daily…), status, objectives with progress, storyline, zone, distance, rewards (XP, money, items) and whether it can be shared. Several quests under the cursor are shown in a compact form.
- **World map quests** – every quest available on the displayed map within your level range is shown as a pin, including the low-level quests Blizzard hides. Pins show the quest level in difficulty color, use the same tooltip as the minimap, and left-click sets a map waypoint.
- **Blizzard's own map quest pins** get the same extra details.
- **Quest giver tooltips** – hovering an NPC or quest object (wanted poster, chest, book…) in the world lists the quests they have for you, with quest level and required level.
- **Quest items in your bags** – an item that a quest in your log asks for shows that quest and your progress in its tooltip. A quest item that no quest in your log needs any more is marked, so you know you can delete it.
- **Quest tracker order** – sort the tracked quests by level (low to high or high to low) or by name, or leave them as tracked (General settings).
- **Quest item glow** – turns on the game's loot sparkle on quest items (outline mode off); needs a game restart.
- **Quest object sparkles** – objects your current quests need get a gold sparkle when you are close to them: bright when you can use them, grey when you can't yet. Off by default; doesn't work during combat.
- **Minimap button** (addon icon) – left-click opens the settings, right-click toggles map quests, Shift-left-click toggles minimap tooltips, drag to move. Also listed in the addon compartment.
- **Settings window** of its own (tabs World map / Tooltips / General / Sparkles / Additional languages): type `/uq`, left-click the minimap button, or use the addon compartment.

## Languages

The interface is translated into every language the WoW client supports (English, German, Spanish, Mexican Spanish, French, Italian, Korean, Brazilian Portuguese, Russian, Simplified and Traditional Chinese) and follows the game's language. Catalan can be chosen in the settings window under **Additional languages** (takes effect after reloading the interface).

Quest names, objectives and quest-giver names come in the game's language from `Data/Locale_*.lua` (built from QuestieDB's localized Forever lookups, including the new Forever quests). There is no Italian quest data, so an Italian client shows those in English. Catalan only changes the interface text, since the game itself has no Catalan quest texts.

## Installation

Copy the `UltimateQuest` folder into
`World of Warcraft/_forever_/Interface/AddOns/`.

## Slash commands

| Command | Effect |
|---|---|
| `/uq options` | Open options |
| `/uq pins` | Toggle available quests on the world map |
| `/uq tooltip` | Toggle minimap tooltip details |
| `/uq blizzard` | Toggle details on Blizzard's map quest pins |
| `/uq range 5 4` | Show quests from 5 levels below to 4 above you |
| `/uq id` | Toggle quest IDs |
| `/uq minimap` | Show/hide the minimap button |
| `/uq reset` | Reset settings |
| `/uq debug` | Print what the minimap tooltip matched (for troubleshooting) |
| `/uq sort` | Sort the quest tracker now and print the watch list (for troubleshooting) |
| `/uq api` | List the level-related quest functions this client exposes |

## Quest data

The Forever client doesn't give addons the list of available quests or quest givers, so the addon ships its own database (`Data/QuestData.lua`): quest name, required level, quest level, race/class limits, prerequisites and quest-giver positions. It is generated from the Forever database of the [QuestieDB](https://github.com/Questie/QuestieDB) project (GPL-3.0), which includes the quests that are new in WoW Forever. That data is maintained by the Questie team and comes from game traces, so a few quests may still be missing or placed slightly differently.

## "Dangerous!" on the minimap

Quest givers whose quests are above your level show as "Dangerous!" in the minimap tooltip. The addon leaves that line as it is and lists the giver's quests below it, each with quest level and required level. The client doesn't say which NPC a minimap blip belongs to, so the addon works out the world position under the cursor and matches the nearest quest giver from the database.

## World map icons

Quest givers with a quest in your level range get an icon on the world map: a yellow "!" for quests you can take now, a grey "!" for low-level quests and a blue "?" for givers that only have repeatable quests. Quests whose required level is above yours are not shown. Hover for the same quest list as the minimap; left-click sets a waypoint.

## Technical notes

- Built on the Mainline (12.x) API that Forever uses: `C_QuestLog`, `C_QuestLine`, `C_Map`, `C_SuperTrack`, the MapCanvas data-provider/pin system, and the `Settings` panel API. No Classic-era functions, no libraries.
- `## Interface: 16001` matches the Forever client. If the client reports a different number after a patch, check it with `/dump select(4, GetBuildInfo())` and update the `.toc`.
- All API calls are wrapped so a changed or missing function on the client doesn't throw errors; secret values from the restricted API are skipped.
- The world map list comes from `C_QuestLine.GetAvailableQuestLines`, i.e. what the client knows is available to you on that map. The game exposes no full quest database to addons, so quests outside a quest line the server reports won't appear.

## Credits

The quest object sparkle (soft-target handling and glint animation) is based on **Forever Loot Sparkles** by Ashtar Senior, licensed under GPL-3.0-or-later.

## License

GPL-3.0-or-later (see `LICENSE`). Includes data from the Questie project (GPL-3.0).
