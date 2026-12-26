## Ultimate BGs 0.2.4-beta

### Added
- **PvP gear: pieces you have outgrown are greyed out.** A blue armor piece turns grey when you already wear or carry a better epic one for that slot, and a seal turns grey once you have that slot's epic piece. The tooltip names the item you have.
- **Enemy rank in the chat post.** Shift + click on an enemy now also posts their PvP rank once it is known, for example "(Rank 8 Knight-Captain)".

### Changed
- **Enemy frames in groups of 5.** Like the raid frames, the enemies are shown in groups of 5, one column per group. The window gets wider for each group, and the corner grip still scales it.

### Fixed
- **Enemy frames stay empty after the match started.** Showing the window with an empty list now asks the game for the scoreboard again (with both teams), and keeps asking every few seconds until the enemies appear.
- **Healer mark in combat.** Marking an enemy as a healer with Alt + click during a fight now changes the Shift + click post right away (it used to say "is HEALER" only after the fight).
