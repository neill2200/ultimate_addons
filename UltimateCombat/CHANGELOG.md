# Changelog

## 0.6.7-beta

### Changed
- **Nameplates: brighter health bars on enemies you have not targeted.** They were dimmed and greyed so much that the red nearly vanished against the black of the bar. Their health is now easy to compare across a pack, and the red itself is a little lighter.
- **Nameplates: your target is clearly bigger than all the others** (25% instead of 8%, with "Highlight your target" on).

### Added
- **Nameplates: "Extra size of your target".** Choose how much bigger your target's nameplate is, from 0 to 100% in steps of 5%. It works on the "Very minimalistic" plate too, where your target used to be the same size as the others.

## 0.6.6-beta

### Fixed
- **FPS drops in dungeons and big pulls with the nameplates on.** Every time an enemy's nameplate came into view, all its parts were built anew and the old ones stayed in memory until the next /reload, so the stutter got worse the longer you played. A nameplate now keeps its parts and uses them again for the next enemy.
- When many nameplates appear at once, they are dressed over several frames (your target first). For a moment a plate can still show the game's own look.
- Raid marker changes are spread over several frames too, and the search for the game's aura icon template no longer happens in one go.
- **Your spellbook is read once per change** instead of once for every ability that is looked up.

### Added
- `/uc perf`: starts measuring the addon; typed again, it shows which part took how long and the worst frames, in a window you can copy from.

## 0.6.5-beta

### Fixed
- **Fewer FPS drops in big pulls with the nameplates on.** The icons of all enemy plates were lined up again in the same frame, twice a second and at every debuff change. The work is now spread over several frames, debuff changes on one plate are handled at most every 0.2 seconds (plus a last look), threat changes redraw a plate only when something on it changes, and the game's icon frames are no longer searched for every time.
- **Your buff list is read once and shared.** The racial icons and the class modules each read the whole list several times, many times a second. It is now read again only when your buffs change, when combat starts or ends, and at least once a second.
- **Bouncing crits scale the text** instead of setting a new font size every frame.

## 0.6.4-beta

### Added
- **Weapon skill: ranged weapon bar.** A bar as big as the main hand's for your bow, gun, crossbow, thrown weapon or wand. It shows on its own: it comes up only when your ranged skill goes up (melee skill-ups don't bring it up, and a ranged skill-up doesn't bring up the melee bars), and fades after "Hide after" like the others. It sits below the off-hand bar, above Defense. New option "Show ranged weapon" (on by default). `/uc skills` lists the ranged skill too.
- **Spell Alerts.** Glowing animated crescents to the left, right and above your character while an ability is ready, like the game's own spell activation overlays. Your class module names the abilities, so the page only offers something once your class module supports it. The art (Horde, Alliance and one in the colour of each class, each in four looks) is in `Media\SpellAlerts`. New settings page "Spell Alerts" (off by default): one area each for top, left and right with a list to pick the ability it shows (or "None"), four looks (Full, Blade, Flare, Light), colour (your character's faction by default, or always the same one, named like "Horde" or "Yellow (Rogue)"), size, opacity, distance from the centre, vertical offset, only in combat, "Move" and a test that follows your changes live.
- For class modules: `UC.spellAlertAPI`, `UC:RegisterSpellAlerts(class, info)` and `UC:SetSpellAlert(class, key, active)`, described at the top of `Features\SpellAlerts.lua`. They only name their abilities and say when one is ready; `active` may be a hidden (secret) value. Class modules without spell alerts keep working unchanged.

## 0.6.3-beta

### Fixed
- **The game's combat text over your own character had wide gaps between letters** with a font picked (for example "O v e r p o w e r" with Combat). The addon copied the size the game reports for that text (over 100) and its fixed-height flags into the new font. It now sets the font at the game's normal size 25, with only the outline flags, and resets the letter spacing.

### Changed
- With "Game default" picked, the addon no longer writes the game's combat text font settings at all.
- New diagnostic command `/uc fontinfo`.

## 0.6.2-beta

### Fixed
- **Combat text over your own character had wide gaps between digits** ("2 7" instead of "27") with the font set to "Game default". The addon no longer touches the game's combat text font objects unless you pick a font.

## 0.6.1-beta

### Changed
- **Ultimate Combat's own scrolling combat text is back** (as in 0.5.2-beta, with all its settings), because players asked for it. It switches the game's combat text off again while it is on.
- **The font picker from 0.6.0-beta stays** and now also sets the font of Ultimate Combat's combat text, right away (no log out needed for it). The game's own combat text still needs a log out to the character screen and back in. The size of the game's numbers is shown only while Ultimate Combat's combat text is off; Ultimate Combat's text keeps its own size setting.
- `/uc ctcvars` and `/uc debug` are back.

## 0.6.0-beta

### Changed
- **Combat text: Ultimate Combat's own scrolling combat text is gone.** The game shows its own combat text again (the settings it had before Ultimate Combat switched it off are restored automatically). The Combat text page now only changes how the game's text looks: pick a font (Game default, the Announcer's two game fonts Combat and Warcraft, Cinzel Decorative, Russo One or Bebas Neue) and set the size. A new font shows after logging out to the character screen and back in; the size changes right away. A preview line on the page shows the selected font straight away. On Russian clients Cinzel Decorative and Bebas Neue are left out, and on Korean and Chinese clients all three bundled fonts, because they have no letters for those languages.
- The bundled fonts are under the SIL Open Font License 1.1 (licence texts in `Media\Fonts`).
- Removed `/uc ctcvars` and `/uc debug` (they belonged to the old combat text).

## 0.5.2-beta

### New
- **Racials: "Hide in battlegrounds".** A new option on the Racials settings page hides the racial icons while you are in a battleground (off by default).

### Fixed
- **Racials showed as if their buff was missing in battlegrounds.** There the game hides the names and spell IDs of your buffs (even out of combat), and that was read as "buff not on you": Find Treasure kept appearing although it was active, and racials with a buff showed their cooldown instead of the buff's time left. A hidden buff list is now treated as unknown: the buff is found through the game's direct look-ups where possible, otherwise its time is counted from your cast (or from its cooldown having just started), and Find Treasure stays hidden after you cast it until you die.
- **Racials whose buff was already on you when you entered a battleground** still showed as missing. The addon now keeps track of your racial buffs all the time (also while their icon is hidden), takes a last look before each loading screen, doesn't believe an empty buff list right after a loading screen or inside a battleground or arena, and remembers the buffs across a `/reload`.

## 0.5.1-beta

### Fixed
- **Announcer only said "Fight" in dungeons.** There the game hides which enemy is which and whether it is dead, so kills were only noticed through the experience message, and kills that give no experience (grey mobs, max level) were never counted: no "One", "Double Kill", "Killing Spree", "Executed" and so on. Now an enemy you fought whose nameplate disappears during the fight (or as it ends) counts as a kill. An enemy that only went out of sight and was never fought does not count.
- **"Game Over" played several times** after a wipe (again when you released your spirit, and when a group member's state changed). It now plays once per wipe.
- Kill tracker: your own combat state now comes from the game's combat events, which are never hidden (before, a hidden value could make it think you were out of combat).
- `/uc killdebug` also prints each kill it counts and how it was found.
- **Nameplate health percentage was 1% too low.** The value was cut off instead of rounded (99.6% showed as 99%). It now rounds, so a full-health mob shows 100%.
- **Crowd control icons on nameplates were sometimes missing** (mostly in dungeons, in combat). When the game hid whether its own crowd control icons were shown, they were counted as none and nothing was drawn; now the game's aura display looks for the unit's crowd control itself. A plate whose icons got locked by the game when combat started now switches to the in-combat icons within half a second, instead of waiting for the next change. A hidden value could also stop the whole icon layout of a plate with an error.

## 0.5.0-beta

### New
- **Settings profiles.** Settings → General → Profiles has a drop-down of your profiles and buttons for New, Rename and Delete. Every change is saved to the selected profile automatically, including the settings of Ultimate Warrior and Ultimate Rogue. Picking another profile switches all settings at once, without a reload. "New profile" asks for a name and starts from the default settings. Profiles are shared by all characters of the account; characters using the same profile share its settings.
- Existing settings are kept: on the first login after the update each character's settings become a profile. The first one is called "Default"; a character with the same settings joins it, any other gets a profile named after the character. New characters start on "Default".
- `/uc reset` now resets the selected profile to the defaults, right away (no reload). Collected data such as your crit record stays.
- **"Copy settings" is gone.** Profiles replace it: to use one character's settings on another, pick the same profile on both.

### Fixed
- **Settings of other characters could be deleted.** The clean-up of old character entries now only runs when the game tells the ruleset of the logged-in character. Before, when the ruleset was unknown, every other character's settings looked "old" and were removed at each login.
- **"The game blocked an action" was printed twice** for every blocked action (two handlers listened to the same event). It is now printed once, at most twice per session, and also for the class modules.
- Combat text: hits still waiting to be sorted when the module was switched off no longer pop up when it is switched on again.
- Italian changelog text: "I voci" corrected to "Voci".

### Performance
- Kill tracker: instead of asking about all 40 possible nameplates ten times a second in combat, it only looks at the nameplates that actually exist.
- Nameplates: unit events for party, raid, target and focus units (health, auras, casts, threat) are skipped right away instead of being checked against every plate. This matters most in groups and raids.

## 0.2.9-beta

### New
- **Cast bar on enemy nameplates.** Ultimate Combat now draws its own cast bar: a dark bar with an orange fill, the spell icon on the left and the spell name in the middle (grey for casts that cannot be interrupted). It sits right under the health bar, or under the name when the name is placed below the bar, and it copes with what the game hides in combat and in dungeons. The game's own cast bar is hidden while ours runs and comes back afterwards. Where the game gives no usable information at all, its own bar stays as it was.
- **Data broker entry.** Ultimate Combat shows up in bar addons such as Bazooka, ChocolateBar and Titan Panel, with the same clicks as the minimap button (left click: settings, right click: move mode). The minimap button can still be hidden with `/uc minimap`.
- The layout preview ("Preview on my target") shows a sample cast bar as well.
- New command `/uc castinfo` prints what the cast bar sees on your target's nameplate, for bug reports.

### Changes
- **Raid marker in dungeons.** When the game hides which marker a mob has, Ultimate Combat copies the game's own marker picture and shows it at the place you chose (the game's own marker is hidden). Before, the game's marker stayed on top of the name. A marker set to "default" stays where the game puts it.
- **Names in dungeons.** Nameplate names that the game hides from addons are now shown anyway.
- **"Executed" is stricter.** The sound only plays when the kill happens within half a second of your Execute (before: 2.5 seconds). It no longer plays when the Execute was missed, dodged, parried, blocked or resisted.
- The crowd control icons of your pets are looked for as well and follow the same setting as your own crowd control.
- The settings window can show a spell's own tooltip above an option's description (used by the class modules).

### Fixed
- **"The game blocked an action" in dungeons.** The nameplate layout no longer touches game frames that the game locks at that moment; those icons stay at the game's own place instead. If the game still reports a blocked action, Ultimate Combat now prints which of its actions it was.
- Possible "C stack overflow" in the game's nameplate code when plates disappear: Ultimate Combat's reactions to the game's frames now run a moment later, outside the game's own nameplate update.
- The game's cast bar no longer flashes up for a moment right after a cast has finished.
- A black empty bar under the name while nothing was cast.
- The name on the cast bar was hidden behind the orange fill.

## 0.2.8-beta

### New
- Settings: an option can show the game's own tooltip of a spell (like on the action bar) above its description. Class modules use this for their spell options.

### Changes
- Nameplates: crowd control of your pets and guardians is searched for too, and follows the same crowd control setting as your own. This depends on the name the game gives that frame; if a pet's stun still sits at the game's own spot, `/uc plateparts` (now also listing what is inside the aura and crowd control containers) shows what to point the setting at.

## 0.2.7-beta

### Fixed
- Announcer: "Executed" was silent in dungeons and groups. There the game hides who your target is, and kills are found through the experience message, which names no mob, so the Execute and the kill never matched. Now, when the mob's identity is hidden, the sound plays when a kill happens within 2.5 seconds of your Execute. When the identity is readable, it still has to be the same mob. Side effect: in a dungeon, a different mob dying within 2.5 seconds of your Execute can also play "Executed".

## 0.2.6-beta

### New
- Nameplates: the game's cast bar goes below the name (or the level) when that is placed below the bar, so the two no longer overlap. With the name above the bar, the cast bar stays where the game puts it.
- Nameplates: the layout preview also shows a sample cast bar.

### Changes
- Nameplates: the buffs and debuffs now join the row of icons. Where they share a place, the elite icon (and the raid marker and crowd control icons) push them along: to the right for left-side places, to the left for right-side places.

## 0.2.5-beta

### New
- Nameplates, layout: choose where the buffs and debuffs, the crowd control icons, the raid marker and the elite icon sit around the bar (above, below, left or right), each as its own setting. Needs the enemy nameplates option.
- Nameplates: new "Name position" (above or below the bar) and "Level position" (above, below, left or right). A level at the left or right comes first, before any icon.
- Nameplates: icons that share a place no longer overlap. They line up in this order: level, elite icon, raid marker, crowd control icons, buffs and debuffs. With several crowd control icons, each gets its own spot: a column at the left or right, a row above or below.
- Nameplates: "Preview on my target" shows a sample of every element at its chosen place for 12 seconds. It also works on friendly NPCs.
- Combat text: a heal you cast on another player is shown, with the player's name behind the number. New option "Show the game's own healing text" (periodic heals over time can only be shown that way; the own display can't track them).
- The settings window remembers where you closed it and opens on the same page and scroll position.

### Changes
- Nameplates: the elite icon is drawn from the game's own picture, so it matches the real dragon.
- Nameplates: the level colour follows the game's grey / green / yellow / orange / red difficulty rule, relative to your level.
- Nameplates: the game's buff, debuff, raid marker and crowd control icons are searched more thoroughly (also inside the game's aura containers) and put back when the game moves them, also in combat. `/uc plateparts` prints which frames were found.
- Announcer: a quest turn-in no longer counts as a kill (the experience fallback only counts in combat or just after it).

### Removed
- Combat text: the "new record" tag for critical hits. The game hides hit amounts from addons, so a record could not be tracked reliably.

### Fixed
- Combat text: the outgoing and incoming numbers keep the direction and size you set.

## 0.2.4-beta

### New
- New look for the settings window: a flat, dark style with thin borders, an amber accent, slide toggles for the options, round radio buttons, a slim scrollbar and new buttons, tabs, cards and list boxes.
- Class modules that are not installed now point you to CurseForge, for example "If you play Rogue, you can download Ultimate Rogue on CurseForge".
- Nameplates: the elite dragon is drawn next to the bar at a size that fits, and a raid marker (skull, X, ...) moves to the right end of the bar so it no longer hides the dragon.

### Changes
- Announcer: "Victory" is now only said when you kill a boss, no longer for every elite. The setting text changed in all 12 languages.
- Radio buttons and the plus / minus / close buttons are a little smaller; the click area of an option now covers its text too.

### Fixed
- Announcer: in a group or instance, kills (kill count, Double Kill, Victory, Executed) were not announced. In a group, any enemy that dies while you fight counts, so kills by your group mates count too. New `/uc killdebug` command prints what the game says about your target, in case kills are still missed.
- Nameplates: the level colour now follows the game's difficulty colours, and debuffs overlap the bar so they stay visible.
- The settings window always shows the Ultimate Combat emblem, never the emblem of a class module.

## 0.2.3-beta

### New
- New Ultimate Combat icon on the minimap button, and a new emblem in the top left corner of the settings window.
- Combat text: "Turn off in a group". In a party or raid, Ultimate Combat's combat text is off and the game's own combat text comes back. It switches back when you leave the group.
- Combat text: "Group: only my own hits (experimental)". Other players' hits on your target look like yours to the game. With this on, auto attacks in a group are only shown if they match your swing speed, and bleeds, poisons and procs are hidden.
- A class module can bring its own emblem for the settings window.

## 0.2.2-beta

### Fixed
- Nameplates: an error when a party member's faction changed. The nameplate code now ignores everything that is not a nameplate.

## 0.2.1-beta

### Fixed
- Combat text: abilities that are queued onto your next swing (Heroic Strike, Cleave, Raptor Strike, Maul) showed a 0. The game reports the cast as a hit of 0 and the real damage as the next hit. A hit of 0 now shows nothing, and the real damage is shown as the ability, with its colour and name.
- Combat text: removed the temporary /ucprobe diagnostic command.

## 0.2.0-beta

### New: enemy nameplates
A new "Nameplates" tab restyles the nameplates of enemies (friendly nameplates stay as they are). It is off by default.
- Three styles: **Berserk** (the flames of the Ultimate Warrior momentum meter around the bar), **Plate** (a gold plate like the settings window) and **Minimal** (a slim bar with a thin outline).
- Horde (red) or Alliance (blue) colours. Your own faction is the default.
- The enemy's level, coloured by difficulty (grey, green, yellow, orange, red; elites get a "+"), and its name above the bar.
- The health on the right of the bar and the percentage on the left. Each can be turned off.
- Your target stands out: bigger and brighter. Other enemies are a little dimmer.
- An enemy that is attacking you makes its plate blink.
- Neutral enemies have a yellow health bar until you attack them, then it turns red, like the game's own plates. An enemy tagged by another player is grey.
- The game's own cast bars, buff and debuff icons and raid markers stay visible.
- Adjustable bar width.

### Changes for players
- The card list on the left of the settings window now measures the longest class module name and is as narrow as it can be. Names that are still too long end with "...".
- The combat text tags "CRIT!" and "NEW RECORD!" are translated in every language, and some German and Spanish texts were corrected.
- New texts are available in all 12 languages.

### Notes
- Needs a full game restart: new texture files (nameplate art).

## 0.1.2-beta

### Changes for players
- The card list on the left of the settings window is narrower. Its width fits the longest class module name (for example "Ultimate Warlock"), so the settings area gets more room. Names that are still too long end with "...".

## 0.1.1-beta

### Changes for players
- The combat text tags "CRIT!" and "NEW RECORD!" are now translated in every language (German: KRIT! / NEUER REKORD!, Spanish: NUEVO RECORD!, and French, Italian, Portuguese, Russian, Korean, Chinese and Catalan).
- Small text fixes in German and Spanish: "Einstellungen öffnen", "Soundkanal", "Sounds abspielen" and "addons" instead of "accesorios".

## 0.1.0-beta

First release (beta) for World of Warcraft: Forever (Interface 16001).

Ultimate Combat is the shared base of Ultimate Warrior and Ultimate Rogue. The features both addons had in common now live here once, and the class addons became modules that depend on it.

### In Ultimate Combat
- Combat text, announcer, weapon skill bars, level-up banner and minimap button, for every class module.
- Announcer (from Ultimate Warrior): voice and splash text for fights, kill streaks, quick kills, victories, deaths and wipes. "Executed" plays when a finishing move of your class lands the killing blow (Execute for warriors, Eviscerate or Rupture for rogues).
- The settings window: a card for Ultimate Combat (General, Combat text, Announcer, Weapon skill, Level up, Languages) and one for your class module, each with its features as tabs.
- Slash command `/uc` (or `/ultimatecombat`). `/uw` and `/ur` still work and do the same.
- The kill tracker, the helpers for spells, buffs and the spellbook, and the translations of all shared texts.
- Class modules load on demand: Ultimate Combat loads only the one for your character's class. If the module is disabled for a character, a chat message says so.
- Works on every class: characters without a class module (other classes, or the module isn't installed) get the shared features and the settings window with the Ultimate Combat card. Their settings are saved per character in Ultimate Combat itself.

### Changes for players
- Settings are now per character. They are still saved in the class module's file (UltimateWarriorDB, UltimateRogueDB), with one entry per character, so a character can take over another one's settings.
- New on the General page: "Settings from another character". Pick one of your other characters of the same class and press "Use settings of ...": this character gets a copy of its settings and the interface reloads. Character data (level-up stats, skill values, crit record) stays. The logged-in character isn't in the list.
- All settings carry over: the first time each character logs in, it starts with the settings you had before the update.
- `/uc reset` now resets only the logged-in character.
- The backup of the game's combat text settings is now kept for the whole account (UltimateCombatDB), like the game's setting itself. The old copies are taken over on the first login after the update (that one time, every installed class module is loaded to find them).
- Warriors get the newer weapon skill bars from Ultimate Rogue, including the fix for "Attempt to access forbidden object from code tainted by an AddOn".
- Warriors get the level-up options from Ultimate Rogue: choose which stats the banner shows (time, kills, Executes, best streak), and the Test button fills stats that are still 0 with example values.
- Warriors' "Move" checkboxes became "Move it" buttons, like on all other pages.
- New icon for Ultimate Combat in the addon list. The minimap button shows your class module's icon.

### For class module authors
- `UltimateCombat:RegisterClass(token, info)` describes the class (colours, saved settings, slash commands, combat text spells, level-up stats). See Core.lua.
- `UC:RegisterModule(name, module, class)`, `UC:RegisterSettingsPage(def)`, `UC:AddLocale(class, enUS, translations)`.
- `UC.API` is 1. A class module states the version it was written for (`info.api`) and gets a clear message instead of errors if it doesn't match.

### Look and settings (added before release)
- Settings window with a new look: gold frame with the Ultimate Combat emblem and a close button in the corners, framed panels, cards with a selected state, tabs and section headings that grow with the text of every language, red buttons, and plus/minus buttons. It uses the game's newer scroll bar if the client has it.
- "Move mode" is now a "Move it" button; on the General tab the order is Minimap button, Move it, Test (the explanation of Test is its tooltip).
- Announcer tab: Enabled, Move it and Test come first. The Combat text accuracy note was removed.
- "Copy settings" (renamed from "Settings from another character") asks for confirmation before overwriting the current character's settings.
- Every installed class module has a card on every character; for another class it only says that the module is for that class.
- Class modules are normal addons now (not load on demand), so they can tell you when Ultimate Combat is missing. Other classes' modules do nothing.

