# Suggested Commands (Windows)

- Open / run main scene: open `project.godot` in Godot 4.7.2 and run `Scenes/MainRink.tscn`.
- Built-in self-test (user arg `--self-test`):
  `godot --headless --path . -- --self-test`
  (Exercises title, two-input quick match, pause, restart, quit, gamepad manager, deadzone `0.20`, and tuning values.)
- Layout / brand / roster / trademark audit:
  `godot --headless --path . -s res://Tests/audit.gd`
- Web export (outputs to gitignored `build/web/index.html`):
  `godot --headless --path . --export-release "Web" build/web/index.html`
- Android export: use preset `"Android"` in `export_presets.cfg` (`com.diddlerrr.icelegends`).
- PowerShell note: repo root contains `.git`, `.godot`, `.claude`, `.serena`. Use PowerShell cmdlets (`Get-ChildItem`, `Select-String`, `Test-Path`) rather than POSIX `ls`/`grep`.
