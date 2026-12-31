# Ice Legends '94 — Agent Guide

- **Stack:** Godot 4.7.2 (GDScript), Web & Android exports (`export_presets.cfg`).
- **Project skills (`.claude/skills/`):** `godot-*`, `game-ai`, `game-feel`, `game-ui-ux`, `input-systems`, `performance-optimization`, `save-systems`.
- **Global skills to invoke when relevant:** `impeccable` (for menu/HUD/UI critique, layout, polish, and responsive audits), `superpowers:*` (brainstorming, debugging, verification).
- **Invariants:**
  - Never introduce banned real-league/team/player tokens checked by `Tests/audit.gd`.
  - Keep `config/name="Ice Legends '94"` and leave Android package unset in `project.godot`.
  - Verify with `Tests/audit.gd` and `--self-test` before finishing changes.
