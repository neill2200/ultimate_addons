## Short description

PvP battleground helper for WoW: Forever: flag carriers, base and tower timers, win prediction, BG score, honor, marks, reputation and queue timers in one map panel.

## Long description

# Ultimate Battlegrounds (Ultimate BGs)

**The all-in-one PvP battleground helper for WoW: Forever.** Flag carriers, base timers, tower timers, win prediction, score, honor, marks and reputation, all in one clean panel built around your battleground map. Works in **Warsong Gulch (WSG)**, **Arathi Basin (AB)**, **Alterac Valley (AV)** and Forever's own **Darkspear Islands**.

Styled like the rest of the Ultimate suite, and it works on its own (no other addon needed).

> **Beta:** some icons are still placeholders. Please report anything odd so it can be fixed.

## Features

### Battleground map panel
- Wraps the game's battleground map (**Shift+M**) in one clean panel.
- Match timer, score, flag carriers, base timers, towers, your stats and your reputation all live inside it. No loose frames all over your screen.
- Resize the panel, change the map opacity and show or hide your teammates on the map.
- **Hide map** and **Hide raid** buttons right on the panel. Hide raid uses the game's own hide, so it also works in combat.
- Open it with Shift+M, the **UB** button on the edge of the screen, the minimap button or `/ubg map`.

### Flag carriers, bases and towers
- **Warsong Gulch and Darkspear Islands:** see who carries each flag and for how long, even when you join late. Click a name to target the flag carrier.
- **Arathi Basin:** all five bases (Stables, Lumber Mill, Blacksmith, Gold Mine, Farm), who owns each one, and a capture timer while a base is being taken.
- **Alterac Valley:** every bunker, tower and graveyard: standing, under attack (with time left until it falls) or destroyed. Sections fold away with a click.
- **Darkspear Islands:** the four capture points (Shipwreck Cove, Abandoned Tower, Ruins, Camp) and who holds them.

### Win prediction
- **Arathi Basin and Darkspear Islands:** "Horde wins in 4:12" or "Alliance wins in 3:05", worked out from the score and the bases each side holds. Know right away if you need to push or defend.

### Battleground score
- The game's score (flags captured, resources, reinforcements) moved into the panel, with the game's own icons.

### Call for help in one click
- Each base has a horn button that posts "*Base* inc!" and a timer button that posts "*Base*: Captured in 01:45" to battleground chat.
- A win button posts the win prediction to your team.

### Announcements
- Big text in the middle of the screen when the match starts, when you win or lose, and for objectives (flags taken, dropped or captured, bases assaulted or taken).
- Choose the alerts for each battleground, and only get the ones that matter (for example only when the enemy takes *your* flag or attacks *your* base).
- Adjustable text size and how long it stays on screen.

### Match timer
- Countdown until the gates open, then how long the match has been running. Keeps counting after a `/reload`.

### Stats, honor and reputation
- Your own scoreboard line, updated during the match: killing blows, honorable kills, deaths, honor, damage and healing.
- A reputation bar for the battleground's faction, coloured by standing (for example *Friendly 3423/6000*).
- **Match summary:** when you leave a battleground, a window shows the result, the match length, your stats and the reputation you gained.

### Outside battlegrounds: honor, marks and reputation
- Your **honor** and your **marks of honor** for each battleground (Warsong Gulch, Arathi Basin, Alterac Valley, Darkspear Islands), with the game's tooltips.
- One reputation bar for each battleground faction (Silverwing / Warsong, League of Arathor / Defilers, Stormpike / Frostwolf, Theramore Expeditionary Force / Darkspear Raiders).

### Queue timer
- The panel lists up to three battleground queues with your time in queue and the estimated wait.
- Countdown when your queue pops, with a second warning before it expires.
- The panel opens by itself when you queue up and closes again when you are done.

### Tweaks
- Release your spirit automatically when you die in a battleground.
- Leave the battleground automatically when the match ends (hold **Shift** to stay).

### Quiet by design
- No extra sounds and no chat spam. The addon only posts to chat when you click one of its buttons.

### Languages
- English, German, French, Spanish, Italian, Portuguese, Russian, Korean, Simplified Chinese and Traditional Chinese, following your game's language.
- **Catalan** can be picked in the settings (General, Languages tab).

## Commands
| Command | What it does |
|---|---|
| `/ubg` | Open the settings |
| `/ubg map` | Open or close the battleground map panel |
| `/ubg lock` / `/ubg unlock` | Lock or move the frames |
| `/ubg minimap` | Show or hide the minimap button |
| `/ubg log` | Open the log window |
| `/ubg reset` | Reset this character's settings |
| `/ubg version` | Show the version |

## Feedback
Found a bug or a missing alert? Type `/ubg log` in a match, press **Record BG messages**, and send what it records in a comment. It helps a lot, especially for Darkspear Islands.
