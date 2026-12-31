# Tech Stack

- Engine: Godot `4.7.2` (GDScript only; no active Serena LSP language server configured).
- Renderer: `mobile`, `default_texture_filter=0`, `import_etc2_astc=true`.
- Display: `1920x864`, stretch `canvas_items` / `expand`, orientation `0`.
- Physics: `physics_ticks_per_second=120`.
- Export presets (`export_presets.cfg`):
  - Preset 0: `Android` (`com.diddlerrr.icelegends`, gradle build, `arm64-v8a` + `x86_64`, min SDK 24 / target SDK 35).
  - Preset 1: `Web` (`build/web/index.html`, gitignored, no extensions/threads).
- Encoding: UTF-8.
