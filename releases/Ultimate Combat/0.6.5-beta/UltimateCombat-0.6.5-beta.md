## Ultimate Combat 0.6.5-beta

### Fixed
- **Nameplates: less load in big pulls.** The icons on the enemy nameplates are no longer all lined up at the same moment. The work is spread over several frames, which should reduce FPS drops in dungeons. Nothing changes in how the nameplates look.
- **Racials and class addons: less work in the background.** Your buffs are now read once and shared, instead of being searched again for every icon many times a second.
- **Combat text: bouncing crits are lighter on the game.** The text is now scaled, instead of being drawn in a new font size every frame.
