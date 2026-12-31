## Ultimate Combat 0.6.6-beta

### Fixed
- **Nameplates: fewer FPS drops in dungeons and big pulls.** Every time an enemy nameplate came into view, all its parts were built again and the old ones stayed in memory, so it got worse the longer you played. Each nameplate now keeps its parts and uses them again for the next enemy.
- **Nameplates: many enemies at once.** When many nameplates appear at the same moment, they are set up over several frames, your target first. Some may show the game's own look for a moment.
- **Racials and class addons: your spellbook is read less often.** When your spells change, it is read once for all abilities instead of once for each of them.
