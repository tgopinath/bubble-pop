# Bubble Pop

A premium bubble shooter for Android, built with **Godot 4.7** and **GDScript** (portrait, 2D, plays fully offline).

## Build status

| Phase | Scope | Status |
|---|---|---|
| 1 | Project setup and architecture | ✅ Done, tested |
| 2 | Core gameplay (board, launcher, matching, dropping) | ✅ Done, tested |
| 3 | Physics and interactions (specials, chain reactions, obstacles, boosters) | ✅ Done, tested |
| 4 | UI/UX screens (levels, settings, shop, daily, achievements) | ✅ Done, tested |
| 5 | 300 generated levels and progression | ✅ Done, tested |
| 6 | Audio and visual effects | ✅ Done, tested |
| 7 | Save/load and offline | ✅ Done, tested |
| 8 | Monetization integration points | ⏳ Next |
| 9 | Performance (pooling, budget devices) | — |
| 10 | Testing and Android APK | — |

## Run it

1. Install Godot 4.7 (standard build, not .NET).
2. Open `project.godot` in Godot and press **F5**. The window starts at 405×720 (portrait preview).
3. **Esc** on desktop acts like the Android back button.

## Tests

Each phase has an integration test scene that drives the real game and prints `PASS` or `FAIL` per check:

```bash
godot --headless --path . res://tests/phase1_test.tscn
godot --headless --path . res://tests/phase2_test.tscn
godot --headless --path . res://tests/phase3_test.tscn
godot --headless --path . res://tests/phase4_test.tscn
godot --headless --path . res://tests/phase5_test.tscn
godot --headless --path . res://tests/phase6_test.tscn
godot --headless --path . res://tests/phase7_test.tscn
```

The exit code is 0 when every check passes. Tests use a throwaway save (`user://bp_tests_save.json`), never your real progress.

* **Phase 1** (10 checks): save/load, scene routing, the level intro, pause on back, the modal stack, quit confirmation.
* **Phase 2** (30 checks): hex-neighbour symmetry, cell/position round-trip, matching, floating detection, hit-test, snapping, wall-bounce trajectory, the aim guide and ghost. A bot then plays level 1 to the end through the real game, and the test forces a win (unlock + stars) and an out-of-moves loss.
* **Phase 3** (40 checks): which levels introduce each mechanic, stones never in the ceiling row, deterministic levels, barrier collision maths. Live shots with a bomb, lightning, rainbow and fireball, a bomb → bomb → lightning chain, stone rules, a shot bouncing off a barrier, the ceiling drop, and boosters (use, swap, buy when empty, HUD counts). The bot also plays levels 25, 45, 60 and 136 to the end.

* **Phase 4** (52 checks): the bundled font, navigation to and back from every screen (including returning to the map that opened the shop). Level map: 300 nodes, locks, current level, tap vs drag-to-scroll, preview card, Play. Settings: toggles switch the audio buses, sliders, reset keeps settings. Shop purchases and the can't-afford dialog. Daily streak date logic (same day, next day, missed day, 7-day loop across a month boundary) and the daily screen. Achievement unlock, claim and no double claim. Results star row and the pause sound toggle.

* **Phase 5** (17 checks): every one of the 300 levels is valid (inside the grid, nothing hanging loose at the start, at least 12 coloured bubbles, at most 10 rows, moves in range, star thresholds rising, a reachable goal, room for both barriers). All 12 formations and 4 goal types appear, there's a boss every 10th level, every budget covers its playtested need, and the move margin tightens world by world. Score, collect and free-the-stars goals each win in the real game.

* **Phase 6** (24 checks): all 17 sound effects exist and are used, both music tracks render on the worker thread, are cached, loop and have a healthy level, and the menu/game crossfade leaves one track playing. The effects pool stays inside its fixed size under a flood of effects and stops processing when idle. In real play: shot trail, landing ring, a particle burst per popped bubble, floating score, bomb explosion, lightning beam, fireball embers, booster flash, COMBO banner, and the win confetti and LEVEL CLEAR banner.

* **Phase 7** (45 checks): save header and checksum, round-trip, no leftover temp file, backup kept, changes in one frame written once. Recovery from a truncated save, a tampered byte and an empty file (via the backup); both files unreadable starts fresh and keeps a `.corrupt` copy. Version-1 migration. Hand-edited junk is clamped or dropped. An empty in-memory state never overwrites the save. Clock rollback gives no extra daily reward. No network APIs in game code. Resume: backgrounding writes a snapshot, reopening restores moves, score, every bubble and a loaded booster (not charged twice); Restart and winning clear it, a different level abandons it, damaged or junk snapshots are handled, and the main menu offers "Continue Level N".

To see every menu screen with sample progress: `godot --path . res://tests/screens_tour.tscn -- screen=shop` (or `menu`, `levels`, `daily`, `achievements`, `settings`, `preview`).

To look at a level, record a quick tour (aims, loads a bomb, fires):

```bash
godot --path . res://tests/visual_tour.tscn --write-movie /tmp/tour.png --fixed-fps 30 -- level=60
```

To watch the Phase 6 effects (big drop with a combo, lightning, bomb, win celebration):

```bash
godot --path . res://tests/fx_tour.tscn --always-on-top --write-movie /tmp/fx.png --fixed-fps 30
```

To see the resume flow (Unfinished Level prompt, then the Welcome Back card): `godot --path . res://tests/resume_tour.tscn --always-on-top --write-movie /tmp/resume.png --fixed-fps 30`.

On macOS keep `--always-on-top`: a hidden window stops drawing and the recording freezes.

## Architecture

```
autoload/            Global singletons (project.godot → Autoload)
  game_data.gd       Local JSON save (user://bubblepop_save.json), settings, coins, progress
  audio.gd           Music/SFX buses, pooled players, procedural sound synthesis
  router.gd          Scene changes with fades, Android back button, modal stack, toasts
scenes/              Thin .tscn files; each attaches one screen script
scripts/game/        Gameplay
  gc.gd              Constants + offset hex-grid maths (neighbours, cell positions)
  bubble_art.gd      Procedural glossy bubble textures + special overlays
  bubble.gd          One pooled bubble node
  board.gd           Grid storage, hit test, snapping, groups, floating, trajectory, falling
  shooter.gd         Launcher, dotted trajectory, landing ghost, next-bubble preview
  game_hud.gd        Moves badge, score/star bar, objective, swap hotspot, booster bar
  fx.gd              Pooled effects layer: particles, rings, beams, floating text, confetti
  blocker.gd         Moving barrier obstacle (circle-vs-rect deflection)
  level_gen.gd       Deterministic level generator
  game.gd            Gameplay state machine: aim → fly → resolve → win/lose
scripts/ui/          Reusable UI kit: UI factory, AnimButton, Icon, Modal, NavyBackground, BubbleLogo,
                     StarRow, ToggleSwitch, CoinPill, LevelNode, BadgeDot
scripts/screens/     splash, main_menu, level_select, settings, shop, daily_rewards, achievements
assets/              Optional drop-in overrides (see below)
tests/               Integration tests, run as scenes
```

Design rules:

* **Screens are built in code from the UI kit** (`UI.button`, `UI.card`, `Modal.open`, ...), so all screens share one look.
* **Back button**: Android back (and Esc) goes to `Router.handle_back()`. That closes the top modal first, otherwise it calls the current scene's `on_back()`.
* **App backgrounded**: Router saves, and calls `on_app_paused()` on the current scene (gameplay pauses).
* **Timers bound to nodes** (`await UI.wait(self, t)`), so a delayed callback never fires after its screen has closed.
* Rendering uses **GL Compatibility**, which runs on the widest range of Android devices, including budget ones.

## How to play (Phase 2)

* **Drag** anywhere above the launcher to aim. A dotted guide shows the path, wall bounces included, and a ghost marks where the bubble will land.
* **Release** (or tap) to shoot. Groups of 3 or more of the same colour pop, and anything left hanging drops for double points.
* **Tap the small bubble** next to the launcher to swap your current and next shot.
* Each shot costs a move. Clear the board to win; leftover moves add bonus points. You lose if you run out of moves or the bubbles reach the dashed line.
* Combos: hitting a match on consecutive shots multiplies the score (up to x8). Bank shots and big drops give bonuses.

### Power bubbles (boosters, bottom bar)

Tap one to load it in place of your current shot (the current shot moves to "next"). When a count shows **+**, you have none left and tapping offers to buy one with coins.

| Booster | Effect | Price |
|---|---|---|
| Bomb | Blasts every bubble within two rings of where it lands | 120 coins |
| Rainbow | Wildcard that completes every colour group it touches | 150 coins |
| Lightning | Clears the entire row it lands in | 180 coins |
| Fireball | Burns through the whole group it hits, even groups smaller than 3 | 180 coins |

### Board hazards

| From level | Hazard |
|---|---|
| 15 | **Bomb bubbles** in the formation explode when popped, and can set off chain reactions |
| 25 | **Stone bubbles** can't be matched; they only fall when what holds them up is cleared |
| 35 | **Lightning bubbles** in the formation clear their whole row when popped |
| 40 | **Moving barrier** deflects shots; a shot bounced back down is lost |
| 60 | **Dropping ceiling**: every few shots the whole formation moves down a row (counter under the pause button) |

## Screens

| Screen | What it does |
|---|---|
| Splash | Animated logo while bubble art and sounds are prepared |
| Main menu | Play, coins, and the Daily, Shop, Awards and Settings hub, with red dots when something is claimable. Offers the daily reward once per session |
| Level map | 10 worlds × 30 levels, star totals per world, locks, scrolls to your current level, preview card before playing |
| Gameplay | Pause (resume, restart, music and sound toggles, quit), level-complete (animated stars, coins, new best), out-of-moves |
| Shop | Buy each power bubble, or a Power Pack of one of each, with coins |
| Daily rewards | 7-day streak calendar; missing a day restarts it; countdown to the next reward |
| Achievements | 15 goals with progress bars and coin rewards |
| Settings | Music and sound toggles with volume, vibration, full aim guide, colour-blind symbols, reset progress, about and credits |

## Levels and difficulty

All 300 levels come from `LevelGen.generate(n)`, which is deterministic: level 57 is the same board on every device, every time. There are no level files to ship.

* **Formations (12):** full block, funnel, diamond, columns, sieve, snake channel, twin towers, ring, arch, scattered, hourglass, staircase. They unlock gradually over the first ~90 levels.
* **Goals:**
  * *Clear the board.*
  * *Score N points.*
  * *Pop N bubbles of a colour* (dropped ones count).
  * *Free all stars* (stars sit in the lower rows).
* **Progression:**
  * Colours go from 3 to 6. Hazards arrive at fixed levels (see the table above).
  * Each block of ten ramps up to a **boss level** (every 10th), followed by an easier breather level.
  * 10 worlds of 30 levels each.
* **Playtested difficulty curve.** Each level's moves budget is calibrated by simulation, not guessed:
  1. `tests/calibrate_levels.gd` has a bot with casual-player skill play every level with unlimited moves. The bot aims well but makes a deliberate mistake 30% of the time and aims with a slight wobble.
  2. For each level it tries up to 8 seed variants of the same design, and keeps the one whose measured difficulty best fits a target curve. The target rises from ~14 shots at level 1 to ~48 at level 300, with boss levels 25% harder.
  3. The moves budget is that measured need × a margin, from 2.0× at level 1 to 1.0× at level 300, plus a flat bonus of 6 moves shrinking to 1. Barriers, the dropping ceiling and stones add a few more moves, because the simulator doesn't model them.
  4. The result is saved in `data/level_needs.json`. If you change the generator, run the calibrator again (`godot --headless --path . res://tests/calibrate_levels.tscn -- runs=4`, about 15–30 minutes).
* **Shot colours** are weighted toward colours you can actually reach (exposed bubbles). This avoids the classic frustration of being handed a colour that's buried.
* **Stars:** 2 stars at 24 points per coloured bubble, 3 stars at 40 (leftover moves add 20 points each). The bot earns 2 stars on most wins and 3 stars on about 40%.
* **Measured result** (bot makes a mistake 30% of the time, never uses boosters): worlds 1–4 win 87–95%. The move margin over the measured need tightens from 2.4× in world 1 to 1.3× in world 10. Every level's budget covers its playtested need, and the hardest level needs 63 shots.
* **Balance check:** `godot --headless --path . res://tests/balance_sim.tscn -- runs=2 step=5` reports win rate, moves used and star rates per world.

## Effects and audio (Phase 6)

* **Effects layer** (`scripts/game/fx.gd`): one node draws everything from fixed, preallocated arrays (480 particles, 24 rings, 8 beams, 16 texts), so even a 60-bubble chain creates no nodes and no garbage. Two layers are used in-game: one in the world (shakes with the board) and one above the HUD and dialogs for banners and confetti. `Fx.density` scales particle counts (Phase 9 lowers it on slow phones).
* **What you see:** a glowing trail behind every shot (embers for the fireball), an impact ring on landing and on wall/barrier bounces, glossy shards per popped bubble, a splash where dropped bubbles leave, a floating score, explosions with shock rings and a flash, a jagged lightning beam across the row, a gold pulse on the score bar when a star is earned, COMBO x2…x8 banners plus GREAT! / AMAZING! / INCREDIBLE! for big clears and chains, confetti and a LEVEL CLEAR banner on a win, and a red flinch on a loss.
* **Sounds:** 17 synthesised effects. Pops rise in pitch along a chain and the combo chime rises with the combo. A hard limiter on the master bus keeps stacked sounds from clipping.
* **Music:** two original looping tracks: a calm menu loop (84 BPM) and an upbeat game loop (108 BPM, with drums), crossfading as you move between the menu and a level. They are rendered on a background thread on first launch (about 2.5 s on a laptop, longer on a phone; the menu track starts as soon as it is ready) and cached in `user://` afterwards. Settings and the pause dialog control them through the Music bus.

## Saving and offline play (Phase 7)

The game never needs a connection: there is no network code at all (a test checks this), and everything lives in the app's private storage (`user://`, which Android removes on uninstall).

* **File format:** `user://bubblepop_save.json` holds a header line `#BUBBLEPOP <version> <md5>` followed by the JSON body. A load only trusts a body whose checksum matches.
* **Safe writes:** each save is written to a `.tmp` file, read back and verified, then the previous good save becomes `.bak` and the new file takes its place. A power cut or crash mid-write can only ever lose the change in flight.
* **Recovery:** if the main file is missing, empty, truncated or fails its checksum, the backup is loaded and rewritten straight away. If both are unreadable, the game starts fresh and keeps the bad file as `.corrupt`.
* **Validation:** every value is type- and range-checked on load: coins 0–9,999,999, boosters 0–999, stars 0–3, volumes 0–1, real dates only, known achievements only. A level with stars always unlocks the next one. Unknown keys are dropped.
* **Never saves an empty state:** a save is refused until a load has run, which fixes the empty `{}` save seen earlier.
* **Fewer writes:** changes made together (for example a daily reward granting coins and a booster) are written once, at the end of the frame. Pending changes are flushed when the app is backgrounded or closed.
* **Migration:** version-1 saves (plain JSON) load with nothing lost and are rewritten in the new format.
* **Daily rewards and the clock:** setting the device clock back can't earn another reward; the streak resumes once the date catches up.
* **Resume an interrupted level:** the board is recorded between turns, in memory only. When Android sends the app to the background (or the window closes), it is written to `user://bubblepop_save_resume.json`. If the phone then kills the app, the next launch offers **Continue Level N**, and opening that level shows a **Welcome Back** card with Continue or Restart. Moves, score, every bubble, the dropped-ceiling depth, the shot queue (including a loaded booster, which isn't charged twice) and barrier positions are restored. Winning, losing, Restart and Quit Level clear it, and starting another level abandons it.

## Art and audio

All bubble art, icons, the logo and the sounds are **generated in code** and original to this project. There are no third-party assets. You can replace any of them by dropping in files. The game uses them automatically:

| Drop a file here | Replaces |
|---|---|
| `assets/bubbles/bubble_0.png` … `bubble_5.png` | bubble sprite for that colour (square PNG, transparent corners) |
| `assets/audio/<name>.ogg` or `.wav` | sound `<name>`: `click shoot hit pop bump bomb zap fire coin star combo drop swap power ceiling win lose` |
| `assets/audio/music_menu.ogg`, `music_game.ogg` | background music (looped automatically) |
| `assets/fonts/main.ttf` | UI font (currently Fredoka, see LICENSES.md) |

Free sources that fit: [Kenney](https://kenney.nl/assets) (CC0), [OpenGameArt](https://opengameart.org) and [Freesound](https://freesound.org). Check each file's licence and record it in `LICENSES.md`.
