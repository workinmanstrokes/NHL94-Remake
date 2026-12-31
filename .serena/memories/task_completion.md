# Task Completion Checklist

Before considering a coding task complete:

1. Run the audit script:
   `godot --headless --path . -s res://Tests/audit.gd`
   Must print `AUDIT OK` and exit `0`.
2. Run the built-in self-test:
   `godot --headless --path . -- --self-test`
   Must pass without errors.
3. If modifying controls, feel tuning, or Web export, note any live checks still pending in `docs/playtest_checklists.md` (do not claim untested live browser/pad measurements passed).
