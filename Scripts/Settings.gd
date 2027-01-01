extends Node
# Player options, saved on the device. Autoloaded as "Settings".

signal changed

const PATH: String = "user://settings.cfg"
const QUALITY_NAMES: Array = ["LOW", "MEDIUM", "HIGH"]
const DEFAULTS: Dictionary = {
	"music": 0.6, "sfx": 0.9, "vibration": true, "shake": 1.0, "quality": 2, "show_fps": false, "period_minutes": 2, "home_team": "OOZ",
}
var values: Dictionary = DEFAULTS.duplicate()

func _ready() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key in DEFAULTS:
			var v = cfg.get_value("options", key, DEFAULTS[key])
			if typeof(v) == typeof(DEFAULTS[key]): values[key] = v

func get_value(key: String) -> Variant:
	return values[key]

func set_value(key: String, v: Variant) -> void:
	if values[key] == v: return
	values[key] = v
	var cfg = ConfigFile.new()
	for k in values: cfg.set_value("options", k, values[k])
	cfg.save(PATH)
	changed.emit()

func buzz(ms: int) -> void:
	if values["vibration"]: Input.vibrate_handheld(ms)
