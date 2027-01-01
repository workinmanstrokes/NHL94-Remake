extends Control
# One side of the team select. Tap an arrow, swipe, or press left and right while it is focused.

var menu: CanvasLayer; var side: int = 0; var shown: String = ""; var slide: float = 0.0; var dir: float = 1.0; var down_at: Vector2 = Vector2.ZERO; var bars: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var doll: Node2D

class Stage extends Node2D:  # the few things a skater looks up when it draws itself
	enum GameState { PLAY, GOAL_CELEBRATION, MENU }
	var state: int = GameState.MENU; var last_scoring_team: int = 0; var puck: Dictionary = {"carrier": null}; var active_human = null; var cam = null
	func is_unstoppable_active() -> bool: return false
	func is_rival_unstoppable(_s) -> bool: return false

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL; focus_entered.connect(func(): AudioManager.play_sfx("ui_move", 0.7)); _build()

func key() -> String:
	return menu.pick_home if side == 0 else menu.pick_away

func _build() -> void:
	shown = key(); slide = 1.0; var d = menu.game_mgr.teams[shown]
	if doll: doll.queue_free()
	doll = Stage.new(); add_child(doll); doll.position = Vector2(size.x * 0.5, size.y * 0.50); doll.scale = Vector2.ONE * (size.y / 158.0)
	var s = CharacterBody2D.new(); s.set_script(load("res://Scripts/Skater.gd"))
	s.setup_stats(d["players"][0], side, Color(d["primary"]), Color(d["secondary"]), Color(d["trim"]), doll); s.skin_color = Color(d.get("skin", "#7fae6a")); s.facing_dir = Vector2(1 if side == 0 else -1, 0.25).normalized(); s.reflects = false; s.flip = 1.0 if side == 0 else -1.0
	doll.add_child(s); s.set_physics_process(false); show_behind_parent = false

func _process(delta: float) -> void:
	if key() != shown: _build()
	slide = lerpf(slide, 0.0, 1.0 - exp(-13.0 * delta)); doll.position.x = size.x * 0.5 + slide * 180.0 * dir; doll.modulate.a = 1.0 - absf(slide)
	var s = doll.get_child(0); s.idle_phase += delta * 2.3; s.queue_redraw()
	var ps = menu.game_mgr.teams[shown]["players"]; var want = []
	for k in ["spd", "sht", "pas", "chk"]: want.append(ps.slice(0, 5).reduce(func(a, p): return a + p[k], 0.0) / 25.0)
	want.append((ps[5]["spd"] + ps[5]["sht"]) / 10.0)
	for i in range(5): bars[i] = lerpf(bars[i], want[i], 1.0 - exp(-9.0 * delta))
	queue_redraw()

func step(d: int) -> void:
	dir = float(d); menu.cycle(side, d)

func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_left"): step(-1); accept_event()
	elif e.is_action_pressed("ui_right"): step(1); accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: down_at = e.position; grab_focus()
		elif absf(e.position.x - down_at.x) > 60.0: step(-1 if e.position.x > down_at.x else 1)
		else: step(-1 if e.position.x < size.x * 0.5 else 1)
		accept_event()

func _draw() -> void:
	var d = menu.game_mgr.teams[shown]; var col = Style.lively(d); var w = size.x; var h = size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(Style.SLATE, 0.96)); draw_polygon(PackedVector2Array([Vector2(0, 84), Vector2(w, 84), Vector2(w, h * 0.72), Vector2(0, h * 0.72)]), PackedColorArray([Color(col, 0.50), Color(col, 0.50), Color(col, 0.03), Color(col, 0.03)]))
	draw_rect(Rect2(0, 0, w, 84), col); draw_rect(Rect2(0, 0, w, 12), Color(1, 1, 1, 0.13)); Style.text(self, Style.HEAVY, Vector2(20, 62), d["name"], 52, Style.on(col), HORIZONTAL_ALIGNMENT_CENTER, w - 40)
	Style.text(self, Style.BOLD, Vector2(22, 120), "YOU" if side == 0 else "RIVAL", 30, Style.BONE, HORIZONTAL_ALIGNMENT_LEFT, -1, 5)
	for q in [-1.0, 1.0]:
		var c = Vector2(w * 0.5 + q * (w * 0.5 - 62), h * 0.40); draw_circle(c, 44, Color(Style.INK, 0.72)); draw_colored_polygon(PackedVector2Array([c + Vector2(q * 20, 0), c + Vector2(-q * 11, -22), c + Vector2(-q * 11, 22)]), Style.LANTERN if has_focus() else Style.BONE)
	var names = ["SPEED", "SHOT", "PASS", "HITTING", "GOALIE"]; var y0 = h * 0.77; var bw = (w - 48.0) / 5.0
	for i in range(5):
		var x = 24 + i * bw; Style.text(self, Style.BOLD, Vector2(x, y0 + 4), names[i], 24, Style.DUST); draw_rect(Rect2(x, y0 + 14, bw - 14, 12), Style.INK); draw_rect(Rect2(x, y0 + 14, (bw - 14) * bars[i], 12), Style.LANTERN)
	draw_multiline_string(Style.BODY, Vector2(24, y0 + 64), d["style"], HORIZONTAL_ALIGNMENT_LEFT, w - 48, 29, 2, Style.BONE)
	if has_focus(): draw_rect(Rect2(Vector2.ZERO, size), Style.LANTERN, false, 6.0)
