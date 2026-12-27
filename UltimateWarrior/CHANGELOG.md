# Changelog

## 2.3.16

### Fixed
- **Less work in big fights.** Victory Rush's search for dying enemies on all nameplates runs at most ten times a second, instead of up to 50.

## 2.3.15

### Added
- **Spell alerts for Overpower, Execute, Revenge and Victory Rush.** Ultimate Combat can now show glowing crescents around your character while one of these abilities is ready. They also work when the icon of that ability is switched off, and in other stances if you ticked those stances for the ability in the Ability alerts settings. This needs a version of Ultimate Combat with spell alerts; you also set them up there.

### Changed
- **Alerts react faster.** They are checked again as soon as the game reports a change in usable abilities, cooldowns, rage, target or stance, instead of only every 0.1 seconds.

### Fixed
- **Overpower comes back during a long fight.** In a stance you ticked for Overpower, its icon shows for 5 seconds and then pauses. With Bloodthrill refreshing all the time it often stayed away until combat ended, also for the next enemies. Now it comes back after a 5 second pause, and right away with a new target or after you used Overpower.
- **A dodge right after switching target is no longer lost.** In other stances the addon remembers which enemy dodged. Right after a switch, or when the enemy's nameplate came and went, it took the same enemy for another one and Overpower didn't show.
- **Overpower with Bloodthrill follows the game's own answer.** The addon now asks the game whether the Overpower rank you know can be used, instead of also trusting a Bloodthrill buff it had seen. So a Bloodthrill proc counts without a dodge, and the alert ends when Overpower is used, runs out or you change target.

The in-game changelog is translated into all 12 languages.

## 2.3.14

### Added
- **Slam** has an alert. It shows in combat while Slam is ready and an enemy is in melee range, and is hidden during its 15 second cooldown (12.5 or 10 seconds with Improved Slam). It is off by default - switch it on in the Ability alerts settings.

### Fixed
- **Cooldowns now take your talents into account.** In combat the game hides cooldowns, so the addon counts them itself, and it always used the full cooldown. Improved Shield Wall, Improved Intercept, Improved Disarm and Improved Whirlwind now shorten the cooldown by the rank you have, so these alerts come back when the ability is really ready.
- **Shield Wall, Retaliation and Last Stand use their WoW: Forever cooldowns** (15, 15 and 3 minutes) instead of the longer Classic ones, and Thunder Clap uses 6 seconds instead of 4.
- **Rage costs now take your talents into account.** Improved Heroic Strike, Improved Thunder Clap, Improved Sunder Armor, Improved Execute, Focused Rage and Booming Voice lower the cost by the rank you have, so an alert no longer waits for more rage than the ability needs. The Momentum meter uses the same costs.

The in-game changelog is translated into all 12 languages.

## 2.3.13

### Fixed
- **Overpower now shows in dungeons in Berserker and Defensive Stance.** In a group a dodge only counts when it comes right with one of your own attacks on the same target. In dungeons the game hides which enemy your target is, so the "same target" check always failed and the icon never showed. The addon now recognizes the target the same way the Rend reminder does. Dodges of your auto-attacks still can't be told apart from other players' dodges in a group, so those only show in Battle Stance.

The in-game changelog is translated into all 12 languages.

## 2.3.12

### Added
- **Spearing Strike** (Arms talent) has an alert. It shows in combat in Battle Stance while the ability is ready and an enemy is in melee range, and is hidden during its 20 second cooldown. It only shows if you have the talent, and it is off by default - switch it on in the Ability alerts settings. It also works with "Always show all abilities in combat".

The in-game changelog is translated into all 12 languages.

## 2.3.11

### Fixed
- **Battle Shout reminder no longer comes back early with Permanence.** In combat the game hides your buffs, so the addon has to guess when Battle Shout runs out, and it always guessed 2 minutes. With the legacy talent Permanence, Battle Shout lasts 6 minutes, so the reminder popped up while the buff was still on you. The addon now remembers how long your own Battle Shout really lasts (per character, also after a reload or relog), and until it has seen it once it starts from 3 minutes, made longer when you have Permanence.
- **Overpower in a group shows again in Berserker and Defensive Stance.** Since 2.3.10, a dodge in a group only counted when the game confirmed it was your attack, but WoW Forever never sends that confirmation, so the icon didn't show at all. A dodge now counts when it comes right with one of your own attacks, such as Heroic Strike, Slam or Bloodthirst. The game doesn't tell addons whose auto-attack was dodged, so in a group those dodges still only show in Battle Stance. Solo play is unchanged.

The in-game changelog is translated into all 12 languages.

## 2.3.10

### Fixed
- **Overpower no longer shows after other players' attacks are dodged.** In a party or raid, with Overpower switched on for Berserker or Defensive Stance, the icon appeared whenever your target dodged anyone's attack. In Battle Stance the game itself only allows Overpower after your own attack is dodged, so the icon showed in your other stances when Overpower could not actually be used. In a group a dodge now only counts when the game confirms it was your own attack. Solo play is unchanged.
- **Rend is no longer hidden on a mob because of another player's "Immune".** In a group, when another player's attack on your target showed "Immune" right after you cast Rend, the addon could take it as your Rend being immune and hide the Rend reminder for that kind of enemy from then on. In a group an "Immune" now only counts when the game confirms it was your own Rend.

The in-game changelog is translated into all 12 languages.

## 2.3.9

### Fixed
- **Battle Shout reminder no longer shows while you have the buff.** In combat the game hides your buffs, so the addon only knew about Battle Shouts you cast yourself. A shout from another warrior during a fight, or a buff the addon couldn't read, left the reminder on screen. The buff is now also checked by spell ID and followed as it lands, refreshes or runs out, also in combat.

The in-game changelog is translated into all 12 languages.

## 2.3.8

### Fixed
- **Revenge in Battle and Berserker Stance now shows after blocks too.** With "show in this stance" switched on, the Revenge icon only appeared after a dodge, a parry or a block that stopped the whole hit. Most shield blocks only stop part of the damage, and those were missed, so the icon seemed to show only some of the time. Every block now counts.

The in-game changelog is translated into all 12 languages.

## 2.3.7

### Added
- **Catalan description:** the addon's description in the game's AddOns list now has a Catalan version too.

### Fixed
- **Execute kills always give the bigger Momentum bonus**, also when Ultimate Combat reports them as finishing blows.
- **Missing translations:** the Bloodthrill hint about Blizzard's Cooldown Manager and the line about remembered immune enemies now appear in all 12 languages instead of English only.

### Changed
- **Less work in combat:** the ability alerts and the Momentum meter do less work while you fight, and the kill watch for Victory Rush only runs while that alert is on. Nothing changes in what you see.

The in-game changelog is translated into all 12 languages.

## 2.3.6

### Added
- **Reckless Swings** (new Fury talent) has an alert. It shows in combat while the ability is ready and is hidden during its 15 second cooldown, in any stance and without a target. It is off by default - switch it on in the Ability alerts settings. It also works with "Always show all abilities in combat".
- **Gore Drinker tracker** (new Fury talent): an icon with the seconds left of the effect inside it, and one marker underneath for each of the 3 uses that are left. It starts when you use Bloodthirst, Berserker Rage, Bloodrage, Death Wish or Reckless Swings (or Enrage starts) and counts down with every heal. It has its own page in the settings: switch it on or off, move it, change the icon size, show or hide the time and the markers, and keep it on screen greyed out while it isn't active. It only shows if you have the talent.

The in-game changelog is translated into all 12 languages.

## 2.3.5

### Added
- **New cooldown alerts: Berserker Rage, Recklessness, Bloodrage, Retaliation, Shield Wall, Last Stand, Challenging Shout, Intimidating Shout, Concussion Blow, Disarm, Taunt, Mocking Blow, Pummel, Shield Bash and Intercept.** All are off by default - switch on the ones you want in the Ability alerts settings. Each icon shows in combat while the ability is ready (in range, and with a shield equipped where one is needed) and is hidden while it is on cooldown. Abilities that need a stance show in the right stance, with the usual per-stance options. They also work with "Always show all abilities in combat". Pummel, Shield Bash and Taunt show whenever they are ready, because the game doesn't tell the addon what your target is casting. Translated into all 12 languages.

### Fixed
- **Execute not showing in Defensive Stance** (with the option for that stance switched on). In combat the game hides the target's health, and Execute can't be used in Defensive Stance, so the addon had nothing to go on. It now lets the game itself fade the icon in when the target is below 20% health. It shows only with enough rage. Battle and Berserker Stance are unchanged.

## 2.3.4

### Added
- **Always show all abilities in combat** (Ability alerts settings, off by default). In combat, every ability you switched on and have learned stays on screen. When it can't be used right now (on cooldown, not enough rage, no target, wrong stance...) it is greyed out, with the cooldown seconds when they are known. Out of combat nothing extra is shown. Translated into all 12 languages.

### Fixed
- **Rend, Thunder Clap, Demoralizing Shout and Sunder Armor icons popping up again right after you cast them in a group or dungeon.** The game's "your target dodged / parried / missed" message doesn't say whose attack it was, so another player's miss on the same mob was taken as your spell failing, and the timer was removed. In a group or dungeon a miss now only counts when the game's own message about your spell ("Your Rend missed ...", "... was dodged by ...") confirms it. Solo, it works as before.

## 2.3.3

### Fixed
- **Overpower stays on screen too long in other stances.** In a stance where Overpower can't be used (shown there because you ticked that stance), the icon now shows once per trigger for the trigger's time (5 seconds, with the countdown), then stays away until the trigger is over and a 5 second cooldown has passed. A refreshed Bloodthrill buff, or the game still reporting Overpower as usable, no longer keeps it on screen.

## 2.3.2

### Added
- **Overpower with Bloodthrill shows the time left.** While the buff is on you, the Overpower icon shows a yellow countdown with the seconds left of the buff (5 at the start, and it starts over when the buff is refreshed). When the game gives the buff's end time, that time is used; when the addon only gets Blizzard's signals (the glow on the Overpower button or the Cooldown Manager icon), it counts 5 seconds from the moment the signal appeared.
- `/uw rend` prints short lines about Rend on your target: your casts, any miss, dodge or parry the game reports right after them, how the mob is told apart, and whether the icon is shown or hidden. It is meant to find out why Rend shows up in dungeons although the mob has it. Run it again to switch it off.

### Fixed
- With Bloodthrill active, Overpower no longer shows as a greyed-out icon with a cooldown number. While Overpower is on its cooldown the icon is hidden, and it comes back normal (with the buff timer) as soon as it can be used.

## 2.3.1

### Fixed
- **"The game blocked an action" in dungeons** when using Thunder Clap or Demoralizing Shout. The game restricts the distance check these two alerts used in combat, in groups and in instances. The addon now only uses it when that is safe, treats an unreadable range as "unknown" (never "too far"), and stops using it for the rest of the session if the game ever blocks something. Nothing is scanned at all while the alert is switched off.
- **Battle Shout reminder**: when the game answers your cast with "A more powerful spell is already active" (another warrior's stronger Battle Shout is on you), the reminder now goes away. It comes back after 60 seconds, because the addon can't see how long the other buff lasts. Other spells and other error messages don't affect it.
- **Execute in another stance** (the "show in Defensive Stance" option) was never shown in combat, because the game hides the target's health there. The addon now uses the health percentage the game still provides.

### Changed
- Thunder Clap and Demoralizing Shout still note the other mobs they hit, even where the restricted distance check can't be used: nearby mobs are now told apart by whether they are in melee range of you (a spell range check, which the game does not restrict).

## 2.3.0

### Added
- **Shield Slam** as a new ability alert. It shows in combat when a shield is equipped, an enemy is in melee range, the ability is off cooldown and you have enough rage. Off by default: switch it on in the Ability alerts settings.
- `/uw overpower` prints one short line about Overpower (stance, whether Bloodthrill was seen, whether the icon is shown or hidden). Run it again to switch it off.

### Fixed
- **Overpower with Bloodthrill** is now detected in combat. The game hides the buff from addons there, so the addon now uses two signals Blizzard shows itself: the glow on the Overpower button, and the Bloodthrill icon of Blizzard's Cooldown Manager ("Tracked Buffs", with "hide inactive" on; the addon tells you in chat if that is needed). Before, the buff was only noticed when it could be read.
- Overpower with Bloodthrill ignored the "show in Berserker / Defensive Stance" options, because the game says Overpower is usable in every stance. The options are now always respected: in Berserker or Defensive Stance the icon only shows if you ticked that stance.

## 2.2.0

### Added
- Five new ability alerts: **Bloodthirst**, **Mortal Strike**, **Whirlwind**, **Death Wish** and **Sweeping Strikes**. Each icon shows in combat once the ability can really be used: off cooldown, enough rage, right stance. It hides again while the ability is on cooldown (the addon keeps its own timer when the game hides the cooldown). Bloodthirst and Mortal Strike also need an enemy in melee range, Whirlwind needs an enemy close by, and Death Wish needs no target. Whirlwind works in Berserker Stance, with the usual "show in other stance" options. Talents you haven't learned are never shown. All five are off by default: switch on the ones you want in the Ability alerts settings.

### Fixed
- Rend, Demoralizing Shout, Thunder Clap, Sunder Armor and the "Immune" memory: the addon now links a creature's GUID to its nameplate. Before, a creature selected while its GUID was readable (out of combat) was not recognised again in combat, when only its nameplate can be read, so its icon showed again after switching targets. The same applied the other way round. Timers, Sunder Armor stacks and immunity now stay with the creature.

## 2.1.0

### Fixed
- Target switching: Rend, Demoralizing Shout, Thunder Clap and Sunder Armor icons no longer pop up again after you switch back to a mob you already put them on. When the game hides who your target is (for example in dungeons), the mob is now told apart by its own nameplate, so even mobs with the same name are tracked separately. Rend timers, Sunder Armor stacks and "Immune" are kept per mob.
- Right after switching target, the debuff icons wait half a second while the addon finds out which mob it is, instead of flashing.
- Abilities shown in a stance where they can't be used (the "show in other stance" options) were shown even without enough rage. They now check the rage first.

### Changed
- Thunder Clap can be used in Battle and Defensive Stance: only Berserker Stance is left as an extra option.
- Victory Rush can be used in all stances: no stance badge and no extra option any more.
- Enemy nameplates are switched on when the Ability alerts module is enabled (the addon needs them to tell mobs apart). Switching the module off does not turn them off again. The Enabled switch on the Ability alerts page explains this in a tooltip.
- Hovering an ability in the settings shows the game's own tooltip of that spell (needs the current Ultimate Combat).
- `/uw immune` also shows under which key each target's debuffs are kept and what is known about it.

## 2.0.9

### Fixed
- Error "bad argument #1 to 'tostring'" when casting Rend, Demoralizing Shout, Thunder Clap or Sunder Armor on a player (for example in PvP). Players have no creature id, and that case was not handled.

## 2.0.8

### Fixed
- Rend, Demoralizing Shout, Thunder Clap and Sunder Armor: every mob is now tracked on its own, also with several mobs in combat. The mob you target is found through its nameplate when the game hides the target itself, so switching between mobs keeps each mob's timer (and Sunder Armor stacks).
- Immune mobs are remembered again: by mob id and name, and for the current target even when the game hides who it is. "Immune" is matched to the ability you just cast, also when the game reports it before the cast.
- Missed casts (dodge, parry, miss) no longer count as applied: the icon comes back at once, and a missed Sunder Armor adds no stack.

### Changed
- Thunder Clap and Demoralizing Shout also mark the other mobs close to you.
- When the game does show a debuff list (on the target or its nameplate), it is used first.
- `/uw immune` now also tells how the target was identified.

## 2.0.7

### Fixed
- Rend reminder: in a group or an instance the Rend icon stayed on screen although Rend was on the mob. There the game can return an empty debuff list, which was read as "Rend ran out". An empty list no longer ends Rend in a group or instance; your own cast timer decides.

## 2.0.1

### Fixed
- Ability alerts: Revenge and Overpower no longer stay on screen while they are on cooldown. When WoW: Forever hides the cooldown from addons (for example when you block nonstop in Defensive Stance, so Revenge counts as usable all the time), the icon now greys out and counts down its 5 seconds on its own timer, like Victory Rush. Shield Block keeps hiding during its cooldown.
- Ability alerts: for abilities shown in a stance where they can't be used, a cooldown the game doesn't report could show "0" instead of the seconds left.

## 2.0.0 - now a module of Ultimate Combat

Ultimate Warrior now needs the addon **Ultimate Combat**, which holds the features all class modules share. Your settings stay as they are.

- Without Ultimate Combat, a window now tells you to download it from CurseForge (one shared window if both class modules are installed). The module itself does nothing on characters of another class.
- Settings are now per character. Each character starts with the settings you had before; on the General page you can give a character the settings of another one.
- Moved to Ultimate Combat: combat text, announcer, weapon skill bars, level-up banner, minimap button, settings window. Settings and slash commands work as before; `/uc` does the same as `/uw`.
- Weapon skill: the newer version from Ultimate Rogue, with the fix for "Attempt to access forbidden object from code tainted by an AddOn".
- Level-up banner: choose which stats it shows (time, kills, Executes, best streak). The Test button fills stats that are still 0 with example values.
- Announcer and Momentum: "Move" is now a "Move it" button, like everywhere else.
- Removed the unused swing timer file (it was never loaded).
- Ability alerts: new "Move it" button. On the Ability alerts and Momentum meter tabs, "Move it" and "Test" now sit directly below "Enabled", and the test button is just called "Test".
- Settings window: new look (gold frame, cards, buttons, plus and minus buttons), see Ultimate Combat.

## 1.0.3

### Changed
- Combat text: hits are now only named when they can be matched to one of your casts (Mortal Strike, Overpower, Heroic Strike...). Each cast names exactly one hit. This removes the wrong labels on Rend ticks and white hits.
- Combat text: auto attacks, Rend, Deep Wounds and weapon proc damage are shown without a name. Physical damage is white, magic damage is coloured by school (e.g. poisons in green).
- Combat text: damage on your target is shown while you are fighting it. Other players hitting the same mob can appear, without a name.

## 1.0.2

### Fixes
- Combat text: Rend, Deep Wounds and poison ticks are no longer mislabelled as Heroic Strike (or another ability) when they land at the same moment.
- Combat text: each ability cast is now matched to a single hit only.

## 1.0.1

### New
- Combat text: option "Show spell names" adds the spell name in parentheses after your ability numbers, e.g. `245 (Mortal Strike)`.
- Combat text: Rend and Deep Wounds ticks on your target are now shown.
- Combat text: damage from weapon procs (e.g. Stinging Viper) and their poison ticks is now shown, with the proc's name.

### Fixes
- Combat text: damage-over-time ticks are now tracked per target, so they keep showing after switching between mobs.

## 1.0.0

First release.

- Ability alerts for Overpower, Revenge, Execute, Victory Rush (with its 20 s countdown), Battle Shout and Shield Block; shown only when you have the rage to use them.
- Combat text replacing the game's own: incoming damage, heals and avoids; your damage on your target (white = auto attacks, yellow = abilities); other players' hits filtered out; no overlapping numbers; scroll up, down or along a half circle.
- Settings window with tabs (General, Ability alerts, Combat text, Additional languages), resizable.
- Minimap button: left-click to move frames, right-click for settings.
- Translated into English, German, French, Spanish, Italian, Brazilian Portuguese, Russian, Korean, Simplified and Traditional Chinese, plus Catalan.
- Stays hidden and inactive on characters that aren't warriors.
