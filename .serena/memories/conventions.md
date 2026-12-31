# Conventions & Invariants

- **Trademark / banned-token rule**: `Tests/audit.gd` scans all filenames and text files (`.gd`, `.json`, `.tscn`, `.godot`, `.cfg`, `.md`, `.txt`, `.svg`; skips `.uid`, `.import`, dot-dirs, `android/`) for banned real-league/team/player tokens (e.g. `n`+`hl`, `zam`+`boni`, etc.). Keep the privacy URL exception exact (`Brand.PRIVACY_URL`). Never introduce real-league or real-player names in code, comments, or docs.
- **`project.godot` invariants**:
  - `config/name` must remain `"Ice Legends '94"`.
  - Do not set `package/unique_name` or `package=` in `project.godot` (Android package belongs in `export_presets.cfg` only).
- **Gameplay tuning locations**:
  - Named `TUNING` values (e.g., pass speed) live in `Scripts/GameManager.gd` rather than scattered magic numbers.
  - Shot charge rate and turbo drain/refill constants live in `Scripts/Skater.gd`.
- **Gamepad input**: `Scripts/GamepadManager.gd` owns pad handling (0.20 deadzone with rescaling, rest-drift sampling per pad). Wired into `GameManager` (`_input`, `_poll_gamepad`, `_poll_shoot_key`, `_turbo_held`) and menus.
- **Roster schema**: `Data/rosters.json` must have exactly 2 clubs in `order`, each with roles `C`, `LW`, `RW`, `LD`, `RD`, `G` and non-empty `name`, `abbr`, `city`.
- **Scope**: Original-club single-player arcade remix; online play, local 2P, extra modes, and difficulty settings are intentionally out of scope.
