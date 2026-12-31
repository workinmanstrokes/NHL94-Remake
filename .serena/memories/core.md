# Ice Legends '94 (`NHL94-Remake`)

- Original-club '94-style arcade hockey game (Halcyon Frost vs Redwood Lanterns); v3.2.
- Main scene: `Scenes/MainRink.tscn`. Autoload: `AudioManager` (`Scripts/AudioManager.gd`).
- Top-level map:
  - `Scripts/` — core game loop (`GameManager.gd`), input (`GamepadManager.gd`), entities (`Skater.gd`, `Puck.gd`), camera (`OverheadCamera.gd`), UI/branding (`MenuController.gd`, `MenuLayout.gd`, `Brand.gd`, `IceLogo.gd`), audio (`AudioManager.gd`).
  - `Data/rosters.json` — 2 fictional clubs (`order` length 2), 6 roles each (`C`, `LW`, `RW`, `LD`, `RD`, `G`).
  - `Tests/audit.gd` — trademark, roster, brand URL, `project.godot`, and layout audit (`SceneTree` script).
  - `Tools/render_icons.gd` — icon rendering utility.
  - `docs/playtest_checklists.md` — live gamepad/feel/perf checklists and targets.
- Related memories:
  - Read `mem:tech_stack` for engine, renderer, display, and export preset details.
  - Read `mem:conventions` for gameplay tuning locations, banned-token trademark rules, and `project.godot` invariants.
  - Read `mem:suggested_commands` for Godot run, self-test, audit, and export commands on Windows.
  - Read `mem:task_completion` for the exact verification checks before considering code changes done.
