# Dependencies and asset licences

## Engine

| Dependency | Version | Licence |
|---|---|---|
| Godot Engine | 4.7.2 | MIT, https://godotengine.org/license |

There are no other code dependencies or plugins in the repository. The game has no ads and no ad SDKs.

When real in-app purchases are switched on (see README, Phase 8), add this row:

| Dependency | Version | Licence |
|---|---|---|
| godot-google-play-billing (Godot SDK Integrations) | 3.x | MIT, https://github.com/godot-sdk-integrations/godot-google-play-billing |

## Assets

| Asset | Source | Licence |
|---|---|---|
| Bubble sprites, special-bubble overlays, icons, logo, backgrounds | Generated in code (`scripts/game/bubble_art.gd`, `scripts/ui/`) | Original, project-owned |
| App icon (`icon.svg`) | Hand-written SVG for this project | Original, project-owned |
| Sound effects | Synthesised at runtime (`autoload/audio.gd`) | Original, project-owned |
| Background music (menu and game loops) | Composed and synthesised at runtime (`scripts/audio/music_synth.gd`), cached in `user://audio_cache` | Original, project-owned |
| Particles, confetti, shockwaves, lightning beam, score popups | Drawn in code (`scripts/game/fx.gd`) | Original, project-owned |
| UI font `assets/fonts/main.ttf` | Fredoka (variable, used at weight 600) by The Fredoka Project Authors, from https://github.com/google/fonts/tree/main/ofl/fredoka | SIL Open Font License 1.1 (full text in `assets/fonts/OFL.txt`). Free for commercial use; credited on the in-game About screen |

If you add files to `assets/` (Kenney, Freesound, OpenGameArt, Google Fonts...), add a row here with the source URL, author and licence. CC-BY assets also need credit on the in-game About screen.
