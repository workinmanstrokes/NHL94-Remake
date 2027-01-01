# Zombie Hockey League 3.0

Arcade hockey for Android phones, held sideways. Godot 4.7.2, GDScript, no add-ons.

## Run it
- **Phone:** install the exported APK.
- **Godot:** open `project.godot` and press Play.
- **Build:** Project > Export > Android (preset included; add your own keystore).

## Controls
| | Touch | Keyboard | Gamepad |
|---|---|---|---|
| Skate | thumb anywhere on the left | WASD / arrows | left stick / D-pad |
| Pass, switch | PASS | K | A |
| Shoot (hold), check | SHOOT / CHECK | J or Space | X |
| Rage | RAGE | Shift | shoulder buttons |
| Unstoppable | skull | L | Y |
| Pause | top right, or Back | P / Esc | Start |

## Where things are
- `Scripts/GameManager.gd` match rules and every gameplay tuning number (`UNSTOPPABLE`, `RIVAL`, `GOALIE`)
- `Scripts/Rink.gd` arena, `Skater.gd` players, `Fx.gd` effects, `Hud.gd` match display, `Menu.gd` screens, `Style.gd` fonts and colours
- `Data/rosters.json` teams and players
- `Tools/make_audio.py` generates every sound in `Audio/`

## Test
`godot --headless --fixed-fps 120 -s res://Tests/unstoppable_test.gd`

Fonts are Metal Mania and Barlow Condensed, both under the SIL Open Font License (see `Fonts/`).
