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
| 8 | Monetization: in-app purchases (no ads) | ✅ Done, tested (store plugin install pending, see below) |
| 9 | Performance (pooling, budget devices) | ✅ Done, tested |
| 10 | Testing and Android APK | ✅ Done — signed release APK (v1.2.0) |
| 11 | Story and rescue theme (70 chapters, caged animal friends, story cards) | ✅ Done, tested (not yet in an APK) |
| 12 | Home rebuilding (25 build steps paid with stars) | ✅ Done, tested (not yet in an APK) |
| 13 | 2,100 levels (1,800 generated, each proven clearable) | ✅ Done, tested (not yet in an APK) |
| 14 | On-device leaderboards (per level and weekly, pass-the-phone players) | ✅ Done, tested (not yet in an APK) |
| 15 | Play with Friends: 2-4 players, one phone, same board, results and match wins | ✅ Done, tested (not yet in an APK) |
| 16 | Global leaderboards (World tab: weekly points, stars, levels won, on the shared Baniantree boards) | ✅ Done, tested against a fake server (not yet in an APK; not tried against the live server) |
| 17 | Play Online: friends on different phones (Turn battle, Race), rooms with codes and links, friends list, rematch | ✅ Done, tested on the Firebase emulators (rules not deployed, not in an APK) |

There are **no ads** of any kind: no ad SDKs, ad slots or placeholders. Coins are earned by playing (level wins, achievements, daily rewards) and can also be bought as optional coin packs and power-bubble bundles through Google Play (Phase 8).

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
godot --headless --path . res://tests/phase8_test.tscn
godot --headless --path . res://tests/phase9_test.tscn
godot --headless --path . res://tests/resume_test.tscn
godot --headless --path . res://tests/event_test.tscn
godot --headless --path . res://tests/story_test.tscn
godot --headless --path . res://tests/home_test.tscn
godot --headless --path . res://tests/levels_test.tscn        # ~30 s: replays all 1,800 proofs
godot --headless --path . res://tests/leaderboard_test.tscn
godot --headless --path . res://tests/party_test.tscn
godot --headless --path . res://tests/global_boards_test.tscn
godot --headless --path . res://tests/online_test.tscn
```

Or all of them: `for t in phase1 phase2 phase3 phase4 phase5 phase6 phase7 phase8 phase9 resume event story home levels leaderboard party global_boards online; do godot --headless --path . res://tests/${t}_test.tscn || echo "$t FAILED"; done`

The exit code is 0 when every check passes. Tests use a throwaway save (`user://test_save.json`), never your real progress.

* **Phase 1** (10 checks): save/load, scene routing, the level intro, pause on back, the modal stack, quit confirmation.
* **Phase 2** (30 checks): hex-neighbour symmetry, cell/position round-trip, matching, floating detection, hit-test, snapping, wall-bounce trajectory, the aim guide and ghost. A bot then plays level 1 to the end through the real game, and the test forces a win (unlock + stars) and an out-of-moves loss.
* **Phase 3** (40 checks): which levels introduce each mechanic, stones never in the ceiling row, deterministic levels, barrier collision maths. Live shots with a bomb, lightning, rainbow and fireball, a bomb → bomb → lightning chain, stone rules, a shot bouncing off a barrier, the ceiling drop, and boosters (use, swap, buy when empty, HUD counts). The bot also plays levels 25, 45, 60 and 136 to the end.

* **Phase 4** (52 checks): the bundled font, navigation to and back from every screen (including returning to the map that opened the shop). Level map: 300 nodes, locks, current level, tap vs drag-to-scroll, preview card, Play. Settings: toggles switch the audio buses, sliders, reset keeps settings. Shop purchases and the can't-afford dialog. Daily streak date logic (same day, next day, missed day, 7-day loop across a month boundary) and the daily screen. Achievement unlock, claim and no double claim. Results star row and the pause sound toggle.

* **Phase 5** (17 checks): every one of the 300 hand levels is valid (inside the grid, nothing hanging loose at the start, at least 12 coloured bubbles, at most 10 rows, moves in range, star thresholds rising, a reachable goal, room for both barriers). All 12 formations and 4 goal types appear, there's a boss every 10th level, every budget covers its playtested need, and the move margin tightens world by world. Score, collect and free-the-stars goals each win in the real game.

* **Phase 6** (40 checks): all 18 sound effects exist and aren't clipped, the win/lose jingles. Music: both tracks render, loop over the whole track, are deterministic, are cached in `user://`, loop seamlessly and have headroom; menu screens play the menu track and gameplay the game track, with one player left after the crossfade. The Music, Sound, Vibration and Screen shake settings each switch their feature off and on. In a live level: pops burst sparks and play pops, a second match in a row shows the combo callout and the score popup, effects end and the effects layer goes back to sleep, a bomb explodes and shakes the screen (capped, settles, off when the setting is off), lightning draws its beam, wall bounces and drops play their sounds, a win rains confetti with the jingle, a loss plays the lose sound and flashes.

* **Phase 7** (52 checks): the versioned, checksummed file format. A full round trip of progress, stars, best scores, coins, boosters, settings, daily streak, achievements and stats. No temp file left, backup kept, sequence numbers. Recovery from a garbage, truncated, hand-edited or empty save, and from every copy damaged. Crashes mid-save (before the rename, between the renames, a half-written temp file). v1 → v2 migration, a save from a newer version, sanitising out-of-range or wrongly typed values. Daily rewards offline, including a clock set back. A settings toggle saved to disk.

* **Level resume** (17 checks, `resume_test`): backgrounding mid-level writes a snapshot, and reopening restores moves, score, every bubble and a loaded booster (not charged twice). Welcome Back offers Continue or Restart. Restart and winning clear the snapshot, starting another level abandons it, and damaged or junk snapshots are handled safely. The main menu offers "Continue Level N".

* **Weekly event** (20 checks, `event_test`): Monday-to-Sunday weeks, days left, seasonal names, five distinct already-opened levels that stay fixed all week and change the next, a win in the game counting, the chest opening once, progress surviving a reload, and the event screen.

* **Phase 8** (38 checks): the test store and catalogue (no ad products). Every product grants the right items, saved straight away. A one-time pack is owned, leaves the shop and can't be bought twice. The same purchase token is never granted twice, and a double tap opens one purchase. Cancelled, failed and offline purchases grant nothing and explain why. A pending payment is delivered once it clears. Restoring after a reinstall marks a one-time pack owned without granting it again. Reset Progress keeps purchases, and purchase records are validated on load. Shop UI: prices, test-store label, Thank You dialog. A release build without the plugin hides real-money items. The Google Play paths run against a fake BillingClient: connect, localised prices, purchase → grant → consume, one-time → acknowledge, cancel, already-owned → restore, pending skipped on startup, offline reconnect.

* **Story** (31 checks, `story_test`): 70 chapters with 70 different friends, all six Tamil seasons and all 14 animals, the text is original (no rival characters). Every chapter finale cages that chapter's friend and names it in the goal. All friends draw in code, caged and free. Level 1 opens with the chapter 1 card, then the level intro; seen cards stay seen after a reload and never show mid-chapter. Winning level 30 frees the friend and shows the closing card once; a generated finale is won by dropping just the cage. The story book lists the chapters reached and replays cards. A v1.2.0 (v2) save upgrades to 2,100 levels with past cards marked seen.

* **Home** (19 checks, `home_test`): 25 steps in 5 areas with rising costs, a new player can't build, building spends stars, steps go in order, every step can be built, finished areas stop, saved and reloaded, hand-edited data cleaned, Reset Progress resets the home. The Home screen's Build button rebuilds and redraws, and the menu badge shows when a step is affordable.

* **Levels** (23 checks, `levels_test`): at least 2,000 levels, levels 1-300 unchanged from v1.2.0 (checked against digests in `tests/hand_levels_v1.json`; the ten chapter finales only swap one bubble for the friend's cage), deterministic generation, all 2,100 levels valid (grid, connectivity, goals, cages, moves 10-75, stars), generated levels use every formation and goal with a difficulty ramp inside each chapter. **Every generated level's recorded winning run is replayed** through the real Board and must win within the level's moves. The paged level map, a generated level in the game, and winning level 2,100 by dropping its cage.

* **Leaderboards** (28 checks, `leaderboard_test`): players (trimmed and cleaned names, no duplicates, up to 8, switch, remove), level tables (best per player, ranks), weekly tables (sum of each player's best per level, a new week starts empty, 8 weeks kept), save round trip and junk data cleaned, Reset Progress keeps names but clears scores. The screen's tabs, adding a player from the screen, a refused duplicate, and the "#1 on this level" line on the level-complete card.

* **Play with Friends** (69 checks, `party_test`): lineup rules (2-4 players, names, no shared name or colour), the same seed giving the same board from the hand levels (never a cage finale, no barriers or dropping ceiling), turn order from any first player and the rotation on a rematch, scoring (unused shots paid when the board is cleared, clamping), the ranking (score, then clearing in fewer shots, full ties share a place, two winners on a tie for first), the wins tally (saved, cleaned, capped, removed with a player, cleared by Reset Progress). Then the real screens: menu button, setup (prefilled names, 4 rows, colour cycling, a refused duplicate), three turns with handoff cards, no boosters, identical first shots, the score to beat, results, the win on Scores · Friends, Rematch, and the setup and results fitting 360×640 and a 768×1024 tablet.

* **Phase 9** (17 checks): GL Compatibility and ETC2/ASTC. The bubble pool is reused across reloads, drops and shots. The particle pool is capped and never adds nodes, and a full pool updates within a frame. Board bubbles, the board and the effects layer stop processing when idle. Aiming for 120 frames creates no objects. Effects scale down after sustained slow frames. Node count stays flat across level restarts, and on the level map only the current one of 300 nodes animates.

To see every menu screen with sample progress: `godot --path . res://tests/screens_tour.tscn -- screen=shop` (or `menu`, `levels`, `daily`, `achievements`, `settings`, `preview`, `village`, `story`, `scores`, `storycard`, `party`, `party_turn`, `party_results`).

To look at a level, record a quick tour (aims, loads a bomb, fires):

```bash
godot --path . res://tests/visual_tour.tscn --write-movie /tmp/tour.png --fixed-fps 30 -- level=60
```

## Architecture

```
autoload/            Global singletons (project.godot → Autoload)
  game_data.gd       Crash-safe versioned save (user://bubblepop_save.json), settings, coins, progress
  audio.gd           Music/SFX buses, pooled players, procedural SFX, music crossfade + cache
  router.gd          Scene changes with fades, Android back button, modal stack, toasts
scenes/              Thin .tscn files; each attaches one screen script
scripts/audio/       music_synth.gd: original music composed and rendered in code (worker thread)
scripts/game/        Gameplay
  gc.gd              Constants + offset hex-grid maths (neighbours, cell positions)
  bubble_art.gd      Procedural glossy bubble textures + special overlays
  bubble.gd          One pooled bubble node
  board.gd           Grid storage, hit test, snapping, groups, floating, trajectory, falling
  shooter.gd         Launcher, dotted trajectory, landing ghost, next-bubble preview
  game_hud.gd        Moves badge, score/star bar, objective, swap hotspot, booster bar
  blocker.gd         Moving barrier obstacle (circle-vs-rect deflection)
  level_gen.gd       Deterministic level generator (300 hand levels + generated levels to 2,100)
  level_check.gd     Headless solver/checker: bot player, proof record + replay
  story.gd           Story text, chapters, seasons, friends, friend + cage drawing
  home.gd            Home rebuilding steps and the vector home scene
  party.gd           Play with Friends match: lineup checks, seeded board, turn order, ranking
  fx.gd              Pooled effects: sparks, confetti, shockwaves, lightning beam, flash, score popups, combo banner
  game.gd            Gameplay state machine: aim → fly → resolve → win/lose
scripts/ui/          Reusable UI kit: UI factory, AnimButton, Icon, Modal, NavyBackground, BubbleLogo,
                     StarRow, ToggleSwitch, CoinPill, LevelNode, BadgeDot
scripts/screens/     splash, main_menu, level_select, settings, shop, daily_rewards, achievements,
                     event, story (story book), village (home), scores (leaderboards),
                     party (Play with Friends setup), party_results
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
| Level map | 70 worlds × 30 levels in pages of 10 worlds, star totals per world, the friend each world rescues, locks, opens on your current level's page and scrolls to it, preview card before playing |
| Gameplay | Pause (resume, restart, music and sound toggles, quit), level-complete (animated stars, coins, new best), out-of-moves |
| Shop | Buy each power bubble, or a Power Pack of one of each, with coins |
| Weekly event | Five levels picked for the week (the same on every device, from levels already opened) under a seasonal name: Pongal Harvest, Puthandu Fest, Monsoon Splash, Festival of Lights, Margazhi Kolam and so on. Win all five before Sunday ends to open a chest (600 coins and one of each power bubble). Fully offline |
| Daily rewards | 7-day streak calendar; missing a day restarts it; countdown to the next reward |
| Achievements | 15 goals with progress bars and coin rewards |
| Story | The story book: every chapter reached, its season and friend (caged or free); tap Read to replay its cards |
| Home | Spend stars on Kayal's home: 25 build steps over five areas, drawn as a little village scene that fills in |
| Scores | On-device leaderboards: who's playing, This Week, By Level and Friends (match wins) tables |
| Play with Friends | 2-4 players on one phone, each with a name and colour, 10/15/20 shots each, then a turn each and the results |
| Settings | Music and sound toggles with volume, vibration, screen shake, full aim guide, colour-blind symbols, reset progress, about and credits |

## Story: the bubble storm of Thenkoodu

An original story (no characters from other games). A wild bubble storm has swept over **Thenkoodu**, a small Tamil village, and its animal friends are floating away inside giant bubbles. **Kayal** takes her grandfather's old bubble launcher to bring them all home, through the six Tamil seasons (Ilavenil, Muthuvenil, Kaar, Kuthir, Munpani, Pinpani).

* **70 chapters**, one per world of 30 levels. Each chapter rescues a different friend: 14 animals (calf, parrot, peacock, goat kid, squirrel, kitten, puppy, baby elephant, hen, rabbit, tortoise, myna, little monkey, duckling) with 35 Tamil names, so all 70 differ.
* **The rescue level**: every chapter's last level (30, 60, ... 2,100) holds the friend in a **caged bubble**. A cage can't be matched: clear what holds it up so it drops (a bomb blast frees it too). On the hand levels the goal stays "clear the board" (the cage falls with it); on generated finales the goal is **"Drop the cage to free <name>"**, and the level is won the moment the cage falls.
* **Story cards**: a chapter's opening card (season, the trapped friend, where they were seen; chapter 1 adds the prologue) shows before its first level, once. Its closing card shows after the finale is won for the first time. The **Story** screen replays them.
* **All art is drawn in code** (`Story.draw_friend`, `Story.draw_cage`): simple vector faces, ears, beaks and trunks, and wooden cage bars over a bubble.

## Play with Friends

Local pass-and-play for 2-4 people on one phone (no server, works offline). Tap **Play with Friends** on the main menu, set each player's name and colour, pick 10, 15 or 20 shots, and pass the phone round.

* **Everyone plays the same board.** One seed picks a hand-made level (12-150, never a chapter finale) and the opening shots; each player starts from that same fresh board with the same number of shots. A "pass the phone" card names whoever is next and shows the score to beat.
* **A turn ends** when the shots run out, the bubbles reach the line, or the board is cleared (unused shots then score 20 each). Barriers, the dropping ceiling and power bubbles are switched off, so only aim counts.
* **Results**: highest score wins; on equal scores, clearing the board in fewer shots ranks higher; a full tie shares the place. **Rematch** deals a new board and the next player goes first.
* **Leaderboard**: every match adds a match played for each player and a win for the winner(s), shown on **Scores · Friends**. Party scores are kept out of the level and weekly tables, which compare full levels played with boosters.

Why the same board rather than taking turns on one shared board: on a shared board each shot changes what the next player gets, so one player can set up a big drop that another player cashes in, and the last player gets whatever is left. Separate copies of one seeded board give a fair contest from any seat, every turn is a full little game, and the shot limit (about a minute a turn at 15) keeps the wait short.

## Home rebuilding

Stars earned in levels rebuild Kayal's family home (`scripts/game/home.gd`), shown on the **Home** screen as a vector scene that fills in step by step, with the sky brightening as the village heals.

| Area | Steps (stars) |
|---|---|
| Paati's House | palm fronds 6, mud-brick walls 10, clay-tile roof 16, blue door 20, thinnai porch 24 |
| Courtyard | level the yard 8, kolam 12, tulsi planter 16, brass lamp 20, swing 24 |
| Kitchen Garden | beds 10, banana 14, jasmine 18, drumstick tree 22, pumpkin vines 26 |
| Well and Pond | well wall 12, pulley 16, lotus pond 20, stepping stones 24, stone bench 28 |
| Cattle Shed | bamboo frame 12, palm thatch 18, hay 22, water trough 26, bells and marigolds 30 |

25 steps, 454 stars in all. Steps go in order within an area; areas can be built in any order. Stars are never taken from your level ratings: the home spends "stars earned minus stars already spent". Saved straight away in the save file (works offline); Reset Progress resets it.

## Leaderboards (on the device, no server)

For families sharing one phone. **Who's playing** (Scores screen → Switch) holds up to 8 player names; add, switch or remove players there. Every level win is recorded for whoever is playing:

* **By Level**: each player's best score on that level, best first (top 10).
* **This Week**: Monday to Sunday, each player's points = the sum of their best score on every level they won that week. The last 8 weeks are kept.
* The level-complete card shows "<name> · #N on this level".

Level progress (unlocked levels, stars, coins) is shared by everyone on the phone; the tables are per player. Reset Progress keeps the names but clears the scores.

## Levels and difficulty

There are **2,100 levels**. The first **300 are the hand-tuned campaign** and come first, unchanged from v1.2.0 apart from the caged friend on each chapter finale. Levels **301-2,100 are generated** (see "Generated levels" below). All of them come from `LevelGen.generate(n)`, which is deterministic: level 57 is the same board on every device, every time.

* **Formations (12):** full block, funnel, diamond, columns, sieve, snake channel, twin towers, ring, arch, scattered, hourglass, staircase. They unlock gradually over the first ~90 levels.
* **Goals:**
  * *Clear the board.*
  * *Score N points.*
  * *Pop N bubbles of a colour* (dropped ones count).
  * *Free all stars* (stars sit in the lower rows).
* **Progression:**
  * Colours go from 3 to 6. Hazards arrive at fixed levels (see the table above).
  * Each block of ten ramps up to a **boss level** (every 10th), followed by an easier breather level.
  * 10 worlds of 30 levels each (the hand campaign), then 60 generated worlds.
* **Playtested difficulty curve.** Each level's moves budget is calibrated by simulation, not guessed:
  1. `tests/calibrate_levels.gd` has a bot with casual-player skill play every level with unlimited moves. The bot aims well but makes a deliberate mistake 30% of the time and aims with a slight wobble.
  2. For each level it tries up to 8 seed variants of the same design, and keeps the one whose measured difficulty best fits a target curve. The target rises from ~14 shots at level 1 to ~48 at level 300, with boss levels 25% harder.
  3. The moves budget is that measured need × a margin, from 2.0× at level 1 to 1.0× at level 300, plus a flat bonus of 6 moves shrinking to 1. Barriers, the dropping ceiling and stones add a few more moves, because the simulator doesn't model them.
  4. The result is saved in `data/level_needs.json`. If you change the generator, run the calibrator again (`godot --headless --path . res://tests/calibrate_levels.tscn -- runs=4`, about 15–30 minutes).
* **Shot colours** are weighted toward colours you can actually reach (exposed bubbles). This avoids the classic frustration of being handed a colour that's buried.
* **Stars:** 2 stars at 24 points per coloured bubble, 3 stars at 40 (leftover moves add 20 points each). The bot earns 2 stars on most wins and 3 stars on about 40%.
* **Measured result** (bot makes a mistake 30% of the time, never uses boosters): worlds 1–4 win 87–95%. The move margin over the measured need tightens from 2.4× in world 1 to 1.3× in world 10. Every level's budget covers its playtested need, and the hardest level needs 63 shots.
* **Balance check:** `godot --headless --path . res://tests/balance_sim.tscn -- runs=2 step=5` reports win rate, moves used and star rates per world.

### Generated levels (301-2,100)

* **Same building blocks**: the 12 formations, colour clustering, stones, bomb and lightning bubbles, barriers, dropping ceilings and all goals. Each chapter borrows its parameters from a difficulty that ramps from mid-game (about level 120) to late game (level 300), with a boss every 10th level and the rescue finale at the end.
* **Validated clearable, headless**: `tests/calibrate_generated.gd` plays each level with `LevelCheck`, a bot that uses the game's own board, matching, chain reactions, dropping and ceiling drops (30% deliberate mistakes, aim jitter). It tries up to 12 seed variants and keeps one the bot wins twice within 58 shots, preferring the one closest to a target ramp (about 16 shots early in a chapter to 40 at the end). The worse run is the level's measured need; the moves budget is need × 1.25 + 2, plus the usual extra moves for stones, barriers and the dropping ceiling (moving barriers aren't simulated, same as the hand levels).
* **Proof stored**: the first winning run is saved in `data/gen_levels.json` as its colour seed and every aim angle (two characters per shot). `tests/levels_test.gd` replays all 1,800 runs through `Board.simulate` and checks each one wins within the level's moves. Shot colours in real play are random as usual, so the proof shows each level can be cleared, not that every game will be.
* **Re-run after changing the generator**: `godot --headless --path . res://tests/calibrate_generated.tscn` (about 70 minutes on one core; pass `-- from=301 to=500 out=/tmp/part.json` to split it across processes and merge the files).
* **Level map**: pages of 10 worlds (300 levels) with arrows, opening on the page with your current level, so the map never builds 2,100 nodes at once.

## Sound and effects

* **Sound effects** (all synthesised): shoot, land, pop (pitch rises along a chain), drop, wall bounce, barrier bump, combo (pitch rises with the combo), bomb, lightning, fireball, swap, power-up, ceiling rumble, coin, star, win jingle, lose phrase.
* **Music**: two original loops, a calm one for the menus and a livelier one for gameplay, composed in code (pad, bass, marimba arpeggio, bell melody, soft drums). They're rendered on a worker thread the first time, cached as raw PCM in `user://audio_cache/`, and crossfade when you move between menus and levels. The music ducks under the win and lose jingles.
* **Settings are respected**: Sound off mutes the SFX bus and skips playback. Music off mutes the Music bus and stops the player, so it does no mixing work. The sliders set the bus volumes. Vibration off disables every haptic (pops, bombs, lightning, ceiling drops, wins, losses). Screen shake off keeps the board still.
* **Visual feedback**: coloured spark bursts on every pop, splashes as dropped bubbles fall away, sparks on wall and barrier bounces, a landing ring, bomb shockwaves with debris and a flash, a lightning beam across the row, a fireball ember trail, floating score numbers, "Combo x3!" and "Avalanche!" callouts, confetti on a win and a red flash on a loss. Screen shake is capped, so stacked explosions never throw the board around.

## Save data (works fully offline)

* **What's saved**: unlocked level, stars and best score per level, coins, boosters, stats, achievements (ready/claimed), the daily-reward streak, story cards seen, home build steps, leaderboard players and tables, and every setting.
* **Format (v3)**: v3 adds the story, home and leaderboard sections and room for 2,100 levels. A v2 save (v1.2.0) upgrades automatically, with the story cards of chapters already finished marked as seen.
* **Envelope (since v2)**: a header line `#BUBBLEPOP <version> <md5 of body>` followed by the JSON body. The checksum catches truncated, damaged or hand-edited files.
* **Crash-safe writes**: the game writes `…json.tmp`, flushes it and reads it back to verify it. It then moves the current save to `…json.bak` and renames the temp file into place. A crash at any point leaves at least one complete copy.
* **Recovery**: at startup the main file, the backup and any leftover temp file are all verified, and the valid copy with the highest save sequence number wins. A damaged main file is kept as `…json.corrupt`, and the menu tells you the save was restored. If every copy is unreadable the game starts fresh instead of crashing.
* **Versioning**: `SAVE_VERSION` plus step-by-step migrations (`_migrate`). v1 saves (plain JSON) load and are rewritten as v2. Saves from a newer version load what they can. Every value is type-checked and clamped (`_sanitize`) after loading.
* **When it saves**: immediately on anything that matters (wins, coins, boosters, settings, daily claims, achievements). Stats are batched during play and flushed on every scene change, on a loss and when the app goes to the background (Android may kill a backgrounded app without warning).
* **Resume an interrupted level**: the board is recorded between turns, in memory only. When the app goes to the background (or the window closes), it is written to `user://bubblepop_save_resume.json` in the same checksummed format. If Android then kills the app, the next launch offers **Continue Level N** on the main menu, and the level opens with a **Welcome Back** card (Continue or Restart Level). Moves, score, every bubble, the dropped-ceiling depth, the shot queue (including a loaded booster, which isn't charged twice) and barrier positions come back. Winning, losing, Restart and Quit Level clear it, starting another level abandons it, and a damaged snapshot is ignored. To watch it: `godot --path . res://tests/resume_tour.tscn --always-on-top --write-movie /tmp/resume.png --fixed-fps 30`.
* **Daily rewards offline** use the device date. Setting the clock back before your last claim doesn't give an extra reward. You wait until the date catches up.

## In-app purchases (Phase 8, no ads)

Sold in the Shop under **Coins & Packs**, below the coin-priced items:

| Product id | Contents | List price | Type |
|---|---|---|---|
| `starter_pack` | 3,000 coins + 3 of every power bubble | $1.99 | One time (acknowledged, then leaves the shop) |
| `coins_small` | 1,500 coins | $0.99 | Consumable |
| `coins_medium` | 4,500 coins ("Popular") | $2.99 | Consumable |
| `coins_large` | 12,000 coins ("Best value") | $6.99 | Consumable |
| `power_box` | 5 of every power bubble | $1.99 | Consumable |

List prices are placeholders: in the store build the button shows Google Play's localised price. The catalogue lives in `autoload/billing.gd` (`PRODUCTS`).

* **How a purchase is delivered**: Play reports the purchase, the items are added, the purchase token and items are saved to disk together, then the purchase is consumed (a one-time pack is acknowledged). A crash at any point either redelivers on the next check or is recognised by its token, so nothing is lost and nothing is granted twice.
* **Pending payments** (for example cash or bank transfer) grant nothing until they clear. Delivery happens on the next store check, at startup and whenever the app returns to the front. **Restore purchases** in the shop runs the same check.
* **Reinstalling**: progress is local, so a reinstall starts fresh, but an owned Starter Pack is recognised (it doesn't reappear and isn't granted again).
* **Reset Progress** resets coins and levels but keeps purchase records.
* **Backends**: on Android with the plugin installed, real Google Play. Debug builds without it use a **test store**, clearly labelled "no real money", that goes through the same delivery code. A release build without the plugin hides real-money items entirely, so the current v1.2.0 APK simply has no Coins & Packs section.

**To switch on real purchases** (part of the store release):
1. Install the official plugin [godot-google-play-billing](https://github.com/godot-sdk-integrations/godot-google-play-billing) 3.x into `addons/GodotGooglePlayBilling/` and enable it under Project Settings → Plugins. `autoload/billing.gd` finds its `BillingClient` script automatically.
2. In the Android export preset turn on `gradle_build/use_gradle_build` (needs the Android build template) and the Internet permission. The game itself still plays fully offline; only purchases need a connection.
3. In Play Console create the five in-app products with the ids above, upload the build to a testing track and add licence testers.

## Performance (budget Android devices)

* **GL Compatibility** renderer on every platform, ETC2/ASTC textures.
* **Pooling**: bubble nodes are created once per level and recycled for shots, pops and drops. All effects live in one node with fixed-size packed arrays: up to 360 particles, 8 rings, 4 beams, 8 pooled score labels and a banner. They're drawn with one shared texture so they batch. When the pool is full, extra sparks are skipped instead of allocated.
* **No per-frame allocations** in the hot paths: bubble textures are looked up by index (no string keys), special-bubble shapes and stars are cached unit polygons drawn through a transform, and the launcher reuses its polygon arrays. The Phase 9 test checks that 120 frames of aiming create no objects.
* **Idle nodes sleep**: board bubbles never process (only a loaded bomb's fuse does), and the board processes only while bubbles fall. The effects layer stops as soon as the last effect ends, and on the level map only the current level node animates. The star row and moves badge stop redrawing once settled.
* **Adaptive effects**: if frames run slower than ~48 fps for two seconds, particle counts halve for the rest of the level. Gameplay isn't affected.
* **Audio**: 12 pooled SFX players with per-sound rate limiting. Music renders off the main thread and is cached after the first launch.

## Art and audio

All bubble art, icons, the logo and the sounds are **generated in code** and original to this project. There are no third-party assets. You can replace any of them by dropping in files. The game uses them automatically:

| Drop a file here | Replaces |
|---|---|
| `assets/bubbles/bubble_0.png` … `bubble_5.png` | bubble sprite for that colour (square PNG, transparent corners) |
| `assets/audio/<name>.ogg` or `.wav` | sound `<name>` (e.g. `click`, `pop`, `shoot`, `drop`, `bounce`, `combo`, `win`, `lose`) |
| `assets/audio/music_menu.ogg`, `music_game.ogg` | the menu or gameplay music loop |
| `assets/fonts/main.ttf` | UI font (currently Fredoka, see LICENSES.md) |

Free sources that fit: [Kenney](https://kenney.nl/assets) (CC0), [OpenGameArt](https://opengameart.org) and [Freesound](https://freesound.org). Check each file's licence and record it in `LICENSES.md`.

## Global leaderboards (World tab)

`autoload/global_boards.gd` puts the phone on the shared Baniantree boards (games.baniantreee.com, defined in that site's `src/data/boards.json`): `bubble-weekly` (this week: the best score on each level won, added up, for the best player on the phone; max 5,000,000), `bubble-stars` (max 6,300) and `bubble-levels` (levels won, max 2,100). It is the web SDK's standalone path in GDScript: an anonymous Firebase guest per install (Auth REST) and Firestore REST reads and writes of `bt_scores/{board}/{period}/{uid}` in the project `gopinath-apps`, with the server timestamp, only when the value beats the guest's best (the Firestore rules check the same). Entries show as "Player" + four letters; family names never leave the phone. It posts on launch and after each level win (never from Play with Friends), skips values already posted and retries after being offline. Headless runs (the tests) never post. The Android export asks for the INTERNET permission for this. `tests/global_boards_test.tscn` (36 checks) runs it against a fake server; `tests/world_tour.tscn` saves screenshots of the World tab (`godot --path . --resolution 360x780 res://tests/world_tour.tscn -- out=<dir>`).

Before release: the web API key must accept calls from the Android app (if it is restricted to websites, add an Android key or app restriction in the Firebase project), and Anonymous sign-in must stay enabled.

## Play Online (friends on different phones)

**Menu → ONLINE.** Everyone gets a generated nickname ("Swift Otter": two words from fixed lists, re-rolled with *New name*) and a colour. One player makes a room (Turn battle or Race, 2-4 players, 10/15/20 shots) and gets a **6-letter code** and a **share link** (`https://bubble-pop-web-ten.vercel.app/?room=CODE`; the web version opens straight into the room, so friends without the APK can join from a browser). Others type the code, paste the link, or accept an invite. The host taps Start.

* **Turn battle**: one shared board, players take turns (20 s timer). Each move is sent as `{angle, colour, swap, seq}` and every phone replays it. A player whose time runs out skips their own turn; if their phone is gone, anyone may skip them after 24 s (or at once if they left). Best score when the shots run out, the board is cleared (+500 to whoever clears it) or the bubbles reach the line.
* **Race**: everyone plays their own copy of the same seeded board at once (2.5 min max); scores and bubbles left show live. First to clear wins, else the best score.
* **Kid-safe**: no chat and no typed text anywhere. Names are two word indexes, reactions are six fixed faces (drawn in code), and the database rules refuse anything else.
* **Friends**: everyone you play online is remembered (record against them, most recent first) and can be invited from the lobby. Online wins go into **Scores · Friends** (rows say how many games were online). **Rematch**: the first player to tap it makes a new room and the others see *Join the rematch*.
* **Reconnect**: the room is remembered; *Back to game* rejoins it. A phone that comes back replays the moves it missed, or jumps to the latest snapshot when far behind.

**Determinism.** The live game's shot flies frame by frame and its board position depends on the screen, so online play uses `OnlineSim` (`scripts/online/online_sim.gd`): shots are resolved with `Board.simulate` on a board at fixed 720x1280 design coordinates, angles are quantised (`LevelCheck.Q`), the colour RNG is used only for shot colours, and colour picks walk the board in sorted order. Scoring follows game.gd. Every move also carries the board hash after it and the mover writes a full snapshot, so if a phone's maths ever differed by a bit it adopts the snapshot instead of drifting (`TurnMatch`).

**Backend: Firebase Realtime Database over REST** in the shared project `gopinath-apps`, under `bp_rooms` and `bp_inbox` only. Sign-in is an anonymous guest through the Identity Toolkit REST API (its own guest file, `user://online_guest.json`). Live updates come from the REST event stream (Server-Sent Events read with `HTTPClient`), falling back to polling once a second if a stream can't be opened. Plain HTTP works the same on Android and the web export: no plugin, no JavaScript SDK. RTDB was picked over Firestore because its REST API streams, it bills by bandwidth not by read (cheap for small frequent updates), and its rules can check turn order and move numbers within one multi-path write.

Data (`RoomLogic` documents it): `bp_rooms/{CODE}/{meta, slots, players, state, moves, snap, race, react, next}` and `bp_inbox/{uid}/{fromUid}`. Rules (`firebase/bp.rules.jsonc`): only members read a room (meta/slots/state are readable to signed-in guests so a code can be checked); seats are write-once and capped by the room size; nobody joins after the start; only the host starts; a move is write-once, numbered seq+1, comes with the new seq, turn and snapshot, and is made by the player whose turn it is (a skip by others only after 24 s or if that player left); at most players x shots moves; race rows are the player's own and only go forward; reactions are 0-5, one a second; rooms expire after 2 hours (no reads or writes after; anyone may delete or reuse an expired code); invites only from a member of a lobby. Expired rooms are not deleted automatically (no Cloud Functions on this project).

**Tests**
* `tests/online_test.tscn` (95 checks, no network): replaying the same moves gives the same board after every move (15 matches, 2-4 players), snapshots restore exactly, colour picks ignore insertion order, room state machine and turn order, the turn timer, move payloads, two phones through a pretend server staying identical, hash repair, catch-up, rollback, race standings, nicknames, friends and wins, and the screens fitting 360 px and a tablet.
* `sh scripts/rules/test-rules.sh`: the splicer (5 tests) and the rules on the emulator (22 tests), with a small stand-in for the shared rules (the real ones are never kept in this public repo). Needs Java 21 (`JAVA_HOME`, default `~/.local/jdk-21/Contents/Home`).
* `sh tests/e2e/run_e2e.sh`: two headless Godot processes against the Auth + Database emulators play a 2-player Turn battle to the end (the guest drops its connection for one turn, the host skips it, the guest comes back) and must end on the same board hash and winner.
* `sh tests/e2e/run_tour.sh <dir>`: screenshots at 360 px (lobby, a turn, results, a race) with an in-process friend. `tests/online_bot.tscn` is a headless friend for trying it by hand; the web build talks to the emulators when opened as `http://127.0.0.1:PORT/?emu=1`.

**Deploying the rules** (never deploy a file of this repo directly: the rules are shared with other apps): `node scripts/rules/merge-rules.mjs` reads the live rules with the signed-in Firebase CLI (it writes a temporary `.firebaserc`), swaps in only the BUBBLE POP block between its markers, checks no other app's rules changed, and writes `firebase/.build/database.rules.merged.json` (git-ignored) plus a live backup; then run the rules tests, re-read live to confirm nothing changed, and deploy with the `database:set` command it prints. Anonymous sign-in must stay enabled, and the web API key must accept calls from the Android app.
