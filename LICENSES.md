# Dependencies and asset licences

## Engine

| Dependency | Version | Licence |
|---|---|---|
| Godot Engine | 4.7.2 | MIT, https://godotengine.org/license |

There are no other code dependencies or plugins (ad and billing plugins arrive in Phase 8 and will be listed here).

## Assets

| Asset | Source | Licence |
|---|---|---|
| Bubble sprites, special-bubble overlays, icons, logo, backgrounds | Generated in code (`scripts/game/bubble_art.gd`, `scripts/ui/`) | Original, project-owned |
| App icon (`icon.svg`) | Hand-written SVG for this project | Original, project-owned |
| Sound effects and music | Synthesised at runtime (`autoload/audio.gd`) | Original, project-owned |
| UI font `assets/fonts/main.ttf` | Fredoka (variable, used at weight 600) by The Fredoka Project Authors, from https://github.com/google/fonts/tree/main/ofl/fredoka | SIL Open Font License 1.1 (full text in `assets/fonts/OFL.txt`). Free for commercial use; credited on the in-game About screen |

If you add files to `assets/` (Kenney, Freesound, OpenGameArt, Google Fonts...), add a row here with the source URL, author and licence. CC-BY assets also need credit on the in-game About screen.
