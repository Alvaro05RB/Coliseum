# Co-op 2P plan

Decision: one shared dynamic camera (not split screen). The arena is a single closed 40x22 tile room, so both players share the same space; split screen would halve the view and duplicate HUD/camera for no gain.

## Phase 1 - Minimum functional
- `Players` helper (Scripts/players.gd): player count, per-player input actions, nearest living target.
- Player 2 = duplicate of Player (Scripts/coop_manager.gd), own HP bar, buff bars, rewind shadow/tether.
- Input P1: WASD/Space, J or click, Shift, C. P2: arrows, `.` attack, `/` dash, `,` rewind. F2 toggles 1P/2P.
- Shared camera (Scripts/coop_camera.gd): follows midpoint, zooms out to fit both, keeps players on screen.
- Enemies, projectiles and bosses target the nearest living player; beams/spikes/shockwaves/contact hurt every player.
- Run ends only when both are dead.

## Phase 2 - Polish
- P1/P2 tint, name tags, P2 HP bar bottom-left.
- Revive: the living player stays within 110 px of the corpse for 2 s, returns with 40% HP and 1.5 s invulnerability.
- Boss HP x1.75 and +2 enemies per spawner in 2P.
- Start menu with 1P/2P selection, gamepads (needs per-device polling, `InputMap` does not filter by device), friendly-fire option: not done.

## Phase 2 additions
- Start menu (1P/2P, editable names saved in user://players.cfg); Esc reopens it, F2 toggles mode.
- Per-player score (kills credited to last hitter: sword, dash, bolts, rewind) shown beside each HP bar with the personal BEST, saved by name in user://highscore.cfg [players].
