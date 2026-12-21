# Coliseum

A 2D action platformer set in a coliseum that is generated anew on every run. Fight wave after wave of enemies through five phases, beat the boss that closes each one, and **shift** between sword and blaster by rewinding time.

Made with Godot 4.7 for the **SHIFT** game jam.

![Rewind: the player jumps back to their shadow and switches weapon](Media/screenshot_rewind.jpg)

## Download and play

**[Download Coliseum for Windows (v1.0)](https://github.com/Alvaro05RB/Coliseum/releases/download/v1.0/Coliseum_Windows.zip)**

1. Unzip it and run `Coliseum/Coliseum.exe`. Nothing to install.
2. If Windows SmartScreen shows "Windows protected your PC" (the game isn't code-signed), click **More info**, then **Run anyway**.

A 45-second gameplay teaser is in [`Media/Coliseum_Teaser.mp4`](Media/Coliseum_Teaser.mp4).

## The SHIFT: rewind

The game always remembers where you were 2 seconds ago, and a purple shadow replays it. Press **Rewind** to:

- jump back to that shadow,
- get back all the HP you lost since then,
- and **shift form**: the sword becomes the blaster, or the other way round.

The two forms play differently:

- **Sword**: strong close-range slashes; the dash cuts through enemies, and a well-timed swing sends enemy shots back.
- **Blaster**: energy bolts from a distance, each one going through two enemies.

Rewind has a 10-second cooldown, so using it is a choice between escaping, healing and changing weapon at the right moment.

## Game modes

| Mode | What it is |
|---|---|
| **1 Player** | Five phases, each with its own enemies and a boss at the end, then an endless mode where bosses come in pairs. |
| **2 Players** | Local co-op with a shared camera. Revive your partner by standing next to them. The run ends when both are down. |
| **1 VS 1** | A local duel on a generated arena. First to 2 rounds wins; the sword deletes the other player's shots. |

**Difficulties:** Easy, Normal, Hard and Impossible. On Impossible, every enemy and boss gains a new ability.

## Bosses

1. **The Overseer**: a flying machine that fires plasma bolts from above.
2. **Inferno Rider**: a skeleton on a burning motorbike that rides out of fire portals.
3. **Omega-X**: a heavy brawler with a charging energy field.
4. **Iron Colossus**: a giant with a hammer and missile drones.
5. **The Apex**: the final boss, which enters with a leap slam.

![Two players against the Inferno Rider](Media/screenshot_boss.jpg)

## Power-ups

Power-ups appear at random spots on the map:

- **Magic shield**: blocks the next 2 hits.
- **First aid**: heals 25% of your max HP.
- **Piercing shots**: blaster bolts go through every enemy for 10 s.
- **Blood hunt**: sword hits heal you and you swing 50% faster for 10 s.
- **Explosive hits**: your hits explode and hurt the enemies around the target for 10 s.

There are also four achievements, one for beating The Apex on each difficulty.

## Controls

| Action | Player 1 | Player 2 | Gamepad |
|---|---|---|---|
| Move | A / D (or arrows) | Left / Right | Stick |
| Jump | W (or Space) | Up | A |
| Attack | J (or left click) | `.` | X |
| Dash | Shift | `/` | B |
| Rewind | C | `,` | Y |
| Pause | Esc | Esc | Start |

Every key can be rebound in the **Controls** menu.

## AI

- **Enemy pathfinding**: every arena is turned into a graph of floors, jumps and drops, and enemies find their way to the nearest player across platforms. In a crowd they queue up and spread out instead of piling up.
- **Bosses**: each boss is a state machine that picks its next attack from where the players are and how far away they are; several get new attacks as their health goes down.
- **Targeting**: in co-op, enemies and bosses switch to whichever player is closest.

## Procedural arenas

Each run builds a new coliseum from a random seed, in one of five themes: Neon Grid, Ember Forge, Toxic Lab, Crystal Vault and Royal Arena. The generator checks that every platform can be reached with the player's jump before the arena is used. Enemy spawners and power-ups are then placed on reachable spots.

## Run from source

1. Install [Godot 4.7](https://godotengine.org/download).
2. Clone this repository and open `project.godot`.
3. Press **F5** to play.

The full technical documentation (architecture, map generation, spawning, pathfinding, bosses) is in [`Documentation/Coliseum_Documentation.docx`](Documentation/Coliseum_Documentation.docx).

## Project structure

| Folder | Contents |
|---|---|
| `Scripts/` | All the game code (GDScript) |
| `Scenes/` | Player, enemies, bosses, projectiles and the main game scene |
| `Phases/` | The settings of each of the five phases |
| `Sprites/`, `Tilesets/` | Sprite sheets and tile sets |
| `Sounds/` | Music and sound effects |
| `Tools/` | Editor tools (bakes The Apex's sprite sheet) |
| `Documentation/` | Technical documentation |
| `Media/` | Teaser and screenshots |
