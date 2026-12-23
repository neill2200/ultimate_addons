## Ultimate Warrior 2.3.15

### Added
- **Spell alerts for Overpower, Execute, Revenge and Victory Rush.** Ultimate Combat can now show glowing crescents around your character while one of these abilities is ready. They also work when the icon of that ability is switched off, and in other stances if you ticked those stances for the ability in the Ability alerts settings. This needs a version of Ultimate Combat with spell alerts; you also set them up there.

### Changed
- **Alerts react faster.** They are checked again as soon as the game reports a change in usable abilities, cooldowns, rage, target or stance, instead of only every 0.1 seconds.

### Fixed
- **Overpower comes back during a long fight.** In a stance you ticked for Overpower, its icon shows for 5 seconds and then pauses. With Bloodthrill refreshing all the time it often stayed away until combat ended, also for the next enemies. Now it comes back after a 5 second pause, and right away with a new target or after you used Overpower.
- **A dodge right after switching target is no longer lost.** In other stances the addon remembers which enemy dodged. Right after a switch, or when the enemy's nameplate came and went, it took the same enemy for another one and Overpower didn't show.
- **Overpower with Bloodthrill follows the game's own answer.** The addon now asks the game whether the Overpower rank you know can be used, instead of also trusting a Bloodthrill buff it had seen. So a Bloodthrill proc counts without a dodge, and the alert ends when Overpower is used, runs out or you change target.
