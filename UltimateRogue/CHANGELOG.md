# Changelog

## 0.2.3-beta

### Fixes
- **Combo points in dungeons:** in places where the game hides information from addons (reported for dungeons), the combo points could stay empty. The addon now copes with that: if the game hides which enemy your combo points belong to, they are shown on your current living target; if it hides the number of combo points itself, the dots fill straight from the game's value (plain red, without the berserk fire and the pulse at 5 points, because the addon can't read the number there).

### New
- `/uc combodebug` (or `/ur combodebug`) prints what the game currently hides about combo points and your target (also whether you are in an instance), for troubleshooting.

## 0.2.2-beta

### Combo points
- **Berserk fire:** in the berserk nameplate style the combo points burn like the Ultimate Warrior momentum meter. Every combo point fades in a bigger flame (grey glow, red embers, flames, a full blaze with sparks at 5 points, with a gentle pulse). The fire is red/orange for Horde and blue for Alliance, following the faction setting of the Ultimate Combat nameplates. The row sits a little lower in this style so the flames stay off the enemy's cast bar.
- **Red combo points:** the combo points are now red (a little brighter with each point) instead of the red-to-green colours, and the pulse at 5 points is orange. The small white shine on the dots is gone.
- **Plate style:** one joined gold plate with chamfered corners holds the five dots, with a matching thin plate for the energy bar.
- **Minimal style:** five slim rectangles with a thin outline instead of round dots, with a slim energy bar below.

## 0.2.1-beta

### Combo points
- New look: the combo points sit in frame images that follow the enemy nameplate style of Ultimate Combat - **berserk** (embers and a few flames at the bottom), **plate** (gold rims) or **minimal** (thin outlines). With the Ultimate Combat nameplates off, the gold plate look is used. There are separate images for with and without the energy bar ("Show energy bar below"), and the energy bar sits inside the frame.
- Fixed: on an enemy's nameplate the combo points covered its cast bar. They now sit below the cast bar.
- `/uc gamecombo` (or `/ur gamecombo`) now also opens a window with the parts of your target's nameplate that can be copied (for troubleshooting).

## 0.2.0-beta - now a module of Ultimate Combat

Ultimate Rogue now needs the addon **Ultimate Combat**, which holds the features all class modules share. Your settings stay as they are.

- Without Ultimate Combat, a window now tells you to download it from CurseForge (one shared window if both class modules are installed). The module itself does nothing on characters of another class.
- Settings are now per character. Each character starts with the settings you had before; on the General page you can give a character the settings of another one.
- Moved to Ultimate Combat: combat text, weapon skill bars, level-up banner, minimap button, settings window.
- New from Ultimate Combat: the announcer (voice and splash text for fights, kill streaks, victories, deaths and wipes; "Executed" for kills by Eviscerate or Rupture). Settings and slash commands work as before; `/uc` does the same as `/ur`.
- Weapon skill: reading the Skills window can no longer show a Lua error (it is now protected, as in Ultimate Warrior).

## 0.1.1-beta

### Fixes
- Weapon skill: fixed the error "calling 'IsVisible' on bad self (Attempt to access forbidden object from code tainted by an AddOn)". While looking for the Skills window, the addon no longer touches protected game frames (such as some nameplates).
- Combo points: the option "Hide the combo points on the target frame" also skips protected game frames, so it can't cause the same error.

## 0.1.0-beta

First release (beta) for World of Warcraft: Forever (Interface 16001).

### New
- Ability alerts (based on Ultimate Warrior's): big icons when an ability is ready - Riposte after you parried (with its cooldown on the icon), and a Slice and Dice reminder in combat when the buff is missing and you have the combo points to cast it. In play only abilities you have learned are shown; Test and Move it show all enabled ones. Pulse, names, icon size, side by side or below each other, Move it, Test. `/ur check` shows what was found.
- Combo points: five round pips, coloured red to green as you build combo points, glowing at maximum.
  - A small energy bar below the combo points (option "Show energy bar below").
  - Option to hide the game's own combo points on the target frame (the badge next to the target's portrait). `/ur gamecombo` lists what was found there.
  - Shown on your target's nameplate when nameplates are enabled and the target's nameplate is visible (option "Show on target's nameplate", with its own size setting).
  - Otherwise shown in a movable frame under your character, hidden out of combat when empty (optional).
  - When the target dies (or its nameplate briefly disappears) the points don't jump to the frame under your character.
  - Combo points belong to the enemy they were built on (WoW: Forever rule): they are only shown while that enemy is your target, and reset when it dies or you build points on another enemy. Switching back to the enemy that holds them shows them again.
- Combat text (copied from Ultimate Warrior): replaces the game's floating combat text with scrolling numbers - damage and healing you take on the left, your damage on your target on the right (yellow = your abilities, white = auto attacks and bleeds, green = poisons). Text size, direction (up / down, half circle), crit pop and "CRIT!" / "NEW RECORD!" tags, spell names or icons after ability hits. Test button. `/ur debug` prints how each hit was judged.
- Weapon skill (copied from Ultimate Warrior): a slim bar in your faction's style for the skill of the weapon in your main hand (icon, name, "187 / 200", fill), optional bars for the off-hand weapon and Defense, a "+1" on each skill-up, fades out after a while or when maxed. Its own Move option, sizes, Always show, Hide after, Test button. `/ur skills` shows what it knows for this character.
- Level-up banner (copied from Ultimate Warrior): a banner in your faction's style with your new level and how the last level went - time played, kills, best kill streak, plus rogue stats: finishing blows (kills by Eviscerate / Rupture), 5-point finishers, openers from Stealth and gold stolen with Pick Pocket (stats at 0 are left out). Each stat can be switched on or off ("Shown in the banner"). Option to hide the game's own level-up display, Move, size, Test button.
- Poison reminder: out of combat (from level 20), warns when a weapon has no poison or the poison has less than 5 minutes left (adjustable).
  - Main hand and off hand are separate: each has its own warning frame (with the weapon's icon, movable on its own) and its own on/off switch. The warning time is the same for both.
- Settings window (`/ur config`) in the same style as Ultimate Warrior: pages on the left (General, Ability alerts, Combo points, Combat text, Weapon skill, Level up, Poison reminder, Additional languages), resizable, remembers its size and page, closes with Escape and when combat starts.
  - A "Test" button on every module page, plus one on the General page that tests everything: show the frames with example values for 10 seconds (click again to stop). The combo points test builds from 0 to 5, holds 5 for 5 seconds, then fades away; its energy bar fills from 0 to 100 and decays a little before the end.
- Every module with frames on screen (Combo points, Combat text, Weapon skill, Level up, Poison reminder) has its own "Move it" button: shows only that module's frames so you can drag them. Click "Stop Moving it" or close the settings to stop.
- Every module page starts the same way: "Enabled", "Move it" and "Test".
- Minimap button: left-click for settings, right-click to unlock / lock frames, drag to move.
- Slash commands: `/ur` or `/ultimaterogue`. `/ur energy` prints what the game reports for your energy (for troubleshooting).
- Energy bars stay filled in combat even when the game hides the energy value from addons.
- Energy bars glide smoothly to each new value instead of jumping.
- Own icon in the style of Ultimate Warrior ("UR" on a dark stone tile with a rogue-yellow frame), used in the addon list, on the minimap button and on the combat text panels.
- Translated into English, German, French, Spanish, Italian, Brazilian Portuguese, Russian, Korean, Simplified and Traditional Chinese (follows the game's language), plus Catalan, which you can choose on the "Additional languages" settings page. Ability names always come from the game.
- Stays hidden and inactive on characters that aren't rogues.
