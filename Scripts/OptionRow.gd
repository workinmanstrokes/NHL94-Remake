extends Control
# A labelled setting with arrows on both sides of its value.

var label: String; var key: String; var choices: Array; var show_as: Callable

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL; focus_entered.connect(func(): AudioManager.play_sfx("ui_move", 0.7); queue_redraw()); focus_exited.connect(queue_redraw)

func index() -> int:
	var v = Settings.get_value(key)
	for i in range(choices.size()):
		if choices[i] == v or (v is float and is_equal_approx(choices[i], v)): return i
	return 0

func step(d: int) -> void:
	var i = index() + d
	i = posmod(i, choices.size()) if choices.size() == 2 else clampi(i, 0, choices.size() - 1)
	Settings.set_value(key, choices[i]); AudioManager.play_sfx("ui_ok"); Settings.buzz(20 if key == "vibration" else 8); queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_left"): step(-1); accept_event()
	elif e.is_action_pressed("ui_right") or e.is_action_pressed("ui_accept"): step(1); accept_event()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		grab_focus(); accept_event()
		if e.position.x > size.x * 0.5: step(-1 if e.position.x < size.x * 0.75 else 1)

func _draw() -> void:
	var on = has_focus(); var m = size.y * 0.5; draw_rect(Rect2(Vector2.ZERO, size), Color(Style.MOSS if on else Style.SLATE, 0.95)); draw_rect(Rect2(0, 0, 9, size.y), Style.LANTERN if on else Style.RUST)
	Style.text(self, Style.HEAVY, Vector2(34, m + 14), label, 40, Style.BONE); var i = index()
	Style.text(self, Style.HEAVY, Vector2(size.x * 0.5 + 60, m + 10), show_as.call(Settings.get_value(key)), 42, Style.LANTERN if on else Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.5 - 120)
	for q in [-1.0, 1.0]:
		var c = Vector2(size.x * 0.75 + q * (size.x * 0.25 - 40), m); var can = choices.size() == 2 or (i > 0 if q < 0 else i < choices.size() - 1); draw_colored_polygon(PackedVector2Array([c + Vector2(q * 14, 0), c + Vector2(-q * 9, -16), c + Vector2(-q * 9, 16)]), Style.BONE if can else Style.INK)
	var n = choices.size(); for_pips(n, i, m)

func for_pips(n: int, i: int, m: float) -> void:
	for k in range(n): draw_rect(Rect2(size.x * 0.75 - n * 13 + k * 26, m + 19, 20, 5), Style.LANTERN if k == i else Style.INK)
