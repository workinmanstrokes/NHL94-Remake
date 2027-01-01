extends Control
# Everything drawn over the ice during a match: score, clock, banners, touch controls.

var game_mgr: Node2D
var pause_rect: Rect2 = Rect2(1806, 20, 92, 72)
var pops: Dictionary = {}          # button key -> time since pressed
var banner_shown: String = ""; var banner_age: float = 9.0; var banner_out: float = 1.0
var goal_age: float = 0.0; var fade: float = 1.0; var last_tick: int = -1
var score_bump: Array = [0.0, 0.0]; var score_seen: Array = [0, 0]
var vignette: ImageTexture

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img = Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)  # smooth darkening toward the edges, one texture
	for y in range(32):
		for x in range(64):
			var d = Vector2((x - 31.5) / 32.0, (y - 15.5) / 16.0).abs(); var v = clampf((pow(d.x, 3.2) + pow(d.y, 3.2)) * 0.78 - 0.10, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.01, 0.04, 0.05, v * 0.78))
	vignette = ImageTexture.create_from_image(img)
	resized.connect(_place_controls); _place_controls()

# Controls hang off the right and bottom edges, so they stay under the thumbs on any screen shape.
func _place_controls() -> void:
	var o = Vector2(maxf(size.x, 1200.0) - 1920.0, maxf(size.y, 700.0) - 864.0); var g = game_mgr
	g.btn_a_rect = Rect2(Vector2(1480, 668) + o, Vector2(144, 144)); g.btn_b_rect = Rect2(Vector2(1648, 462) + o, Vector2(156, 156))
	g.btn_c_rect = Rect2(Vector2(1700, 668) + o, Vector2(148, 148)); g.btn_u_rect = Rect2(Vector2(1478, 492) + o, Vector2(132, 132))
	pause_rect = Rect2(1806 + o.x, 20, 92, 72)
	g.joy_rest = g.JOY_HOME + Vector2(0, o.y)
	if g.joy_touch_id == -1: g.joy_center = g.joy_rest; g.joy_knob = g.joy_rest

func pop(key: String) -> void:
	pops[key] = 0.0

func _process(delta: float) -> void:
	if get_tree().paused: queue_redraw(); return
	var g = game_mgr; var real = delta / maxf(Engine.time_scale, 0.01)
	for k in pops: pops[k] += real
	var show_it = g.state != g.GameState.MENU and g.state != g.GameState.GAME_OVER
	fade = move_toward(fade, 1.0 if show_it else 0.0, real * 4.0)
	if g.banner_timer > 0.0 and g.banner_text != "":
		if g.banner_text != banner_shown or banner_out <= 0.0: banner_shown = g.banner_text; banner_age = 0.0
		banner_out = 1.0
	else: banner_out = maxf(0.0, banner_out - real * 6.0)
	banner_age += real
	goal_age = goal_age + real if g.state == g.GameState.GOAL_CELEBRATION else 0.0
	var now = [g.home_score, g.away_score]
	for i in range(2):
		if now[i] > score_seen[i]: score_bump[i] = 1.0
		score_seen[i] = now[i]; score_bump[i] = maxf(0.0, score_bump[i] - real * 1.4)
	var sec = int(ceilf(g.period_clock))
	if g.state == g.GameState.PLAY and sec <= 10 and sec != last_tick: last_tick = sec; AudioManager.play_sfx("ui_move", 0.9)
	queue_redraw()

func _panel(r: Rect2, col: Color, k: float = 14.0) -> void:
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x + k, r.position.y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)]), col)

func _draw() -> void:
	draw_texture_rect(vignette, Rect2(Vector2.ZERO, size), false)
	var g = game_mgr
	if g.period >= 3 and fade > 0.0: draw_rect(Rect2(Vector2.ZERO, size), Color(0.5, 0.0, 0.05, 0.06 * fade))
	if g.goal_flash_alpha > 0.01: draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.94, 0.84, g.goal_flash_alpha * 0.55))
	if Settings.get_value("show_fps"): Style.text(self, Style.BOLD, Vector2(24, 40), "%d FPS" % Engine.get_frames_per_second(), 26, Style.TOXIC, HORIZONTAL_ALIGNMENT_LEFT, -1, 6)
	if fade <= 0.01: return
	draw_set_transform(Vector2(0, -130.0 * (1.0 - fade))); _draw_score(); draw_set_transform(Vector2.ZERO)
	if g.state == g.GameState.ZAMBONI_INTERMISSION: _draw_break()
	elif g.state == g.GameState.GOAL_CELEBRATION: _draw_goal()
	else: _draw_banner()
	if g.state in [g.GameState.FACEOFF, g.GameState.PLAY] and not get_tree().paused: _draw_controls()

func _draw_score() -> void:
	var g = game_mgr; var cx = size.x * 0.5; var y = 16.0
	var hc = Style.lively(g.home_data); var ac = Style.lively(g.away_data)
	_panel(Rect2(cx - 404, y, 794, 72), Color(Style.INK, 0.90)); _panel(Rect2(cx - 398, y + 5, 268, 62), hc); _panel(Rect2(cx + 118, y + 5, 268, 62), ac)
	_panel(Rect2(cx - 398, y + 5, 268, 10), Color(1, 1, 1, 0.14)); _panel(Rect2(cx + 118, y + 5, 268, 10), Color(1, 1, 1, 0.14))
	Style.text(self, Style.HEAVY, Vector2(cx - 378, y + 53), g.home_abbr, 46, Style.on(hc)); Style.text(self, Style.HEAVY, Vector2(cx + 232, y + 53), g.away_abbr, 46, Style.on(ac), HORIZONTAL_ALIGNMENT_RIGHT, 142)
	for i in range(2):
		var b = score_bump[i]; var fs = int(58 + 26 * b * b); var px = cx - 236 if i == 0 else cx + 126
		Style.text(self, Style.HEAVY, Vector2(px, y + 57 + 7 * b), str([g.home_score, g.away_score][i]), fs, Style.on([hc, ac][i]), HORIZONTAL_ALIGNMENT_CENTER, 96)
	var late = g.period_clock <= 10.0 and g.state == g.GameState.PLAY; var t = maxf(0.0, g.period_clock)
	var clock = "%d:%02d" % [int(ceilf(t)) / 60, int(ceilf(t)) % 60]
	Style.text(self, Style.HEAVY, Vector2(cx - 126, y + 48), clock, 52 if not late else int(54 + 8 * (1.0 - fmod(1.0 - fmod(t, 1.0), 1.0))), Color(1.0, 0.34, 0.24) if late else Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, 240)
	for i in range(3):  # period pips
		var c = Vector2(cx - 30 + i * 26, y + 61); var on = i < g.period
		draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 0), c + Vector2(0, -4), c + Vector2(9, 0), c + Vector2(0, 4)]), Style.LANTERN if on else Style.MOSS)
	# row below: shots, and the rival's power building up
	_panel(Rect2(cx - 404, y + 76, 262, 24), Color(Style.INK, 0.72), 5); Style.text(self, Style.BOLD, Vector2(cx - 388, y + 95), "SHOTS  %d - %d" % [g.home_sog, g.away_sog], 20, Style.DUST)
	var full = g.rival_timer / g.RIVAL["duration"] if g.rival_timer > 0.0 else g.rival_meter
	_panel(Rect2(cx + 112, y + 76, 262, 24), Color(Style.INK, 0.72), 5); Style.text(self, Style.BOLD, Vector2(cx + 126, y + 95), "RIVAL POWER", 20, Style.DUST)
	_panel(Rect2(cx + 236, y + 83, 126, 10), Color(0, 0, 0, 0.7), 2); _panel(Rect2(cx + 236, y + 83, 126.0 * clampf(full, 0.0, 1.0), 10), Style.HEX if full < 1.0 or fmod(Time.get_ticks_msec() * 0.001, 0.5) < 0.25 else Style.BONE, 2)
	if g.powerplay_team != -1:
		_panel(Rect2(cx - 130, y + 76, 232, 24), Style.LANTERN, 5); Style.text(self, Style.BOLD, Vector2(cx - 130, y + 95), "%s POWER PLAY  %d" % [g.home_abbr if g.powerplay_team == 0 else g.away_abbr, int(ceilf(g.powerplay_clock))], 20, Style.INK, HORIZONTAL_ALIGNMENT_CENTER, 236)

func _draw_banner() -> void:
	if banner_shown == "" or banner_out <= 0.0: return
	var k = Style.ease_back(banner_age / 0.24); var a = banner_out; var cx = size.x * 0.5
	var w = Style.HEAVY.get_string_size(banner_shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x + 90.0
	draw_set_transform(Vector2(cx, 156), 0.0, Vector2(k, 1.0))
	_panel(Rect2(-w * 0.5, -25, w, 50), Color(Style.INK, 0.90 * a), 12); _panel(Rect2(-w * 0.5, -25, 10, 50), Color(Style.RUST, a), 12); _panel(Rect2(w * 0.5 - 10, -25, 10, 50), Color(Style.RUST, a), 12)
	Style.text(self, Style.HEAVY, Vector2(-w * 0.5 + 6, 13), banner_shown, 36, Color(Style.BONE, a), HORIZONTAL_ALIGNMENT_CENTER, w)
	draw_set_transform(Vector2.ZERO)

func _draw_goal() -> void:
	var g = game_mgr; var ours = g.last_scoring_team == 0; var data = g.home_data if ours else g.away_data; var col = Style.lively(data)
	var t = clampf((goal_age - 0.25) / 0.28, 0.0, 1.0); var out = clampf(g.state_timer / 0.3, 0.0, 1.0); var cy = size.y * 0.56; var sweep = (1.0 - pow(1.0 - t, 3.0)) * size.x
	if t <= 0.0: return
	draw_colored_polygon(PackedVector2Array([Vector2(0, cy - 112), Vector2(sweep + 60, cy - 112), Vector2(sweep, cy + 104), Vector2(0, cy + 104)]), Color(Style.INK, 0.86 * out))
	draw_colored_polygon(PackedVector2Array([Vector2(0, cy - 112), Vector2(sweep + 60, cy - 112), Vector2(sweep + 56, cy - 98), Vector2(0, cy - 98)]), Color(col, out)); draw_rect(Rect2(0, cy + 92, sweep, 12), Color(col, out))
	var s = Style.ease_back((goal_age - 0.38) / 0.26)
	if s > 0.01:
		draw_set_transform(Vector2(size.x * 0.33, cy + 54), 0.0, Vector2(s, s)); Style.text(self, Style.TITLE, Vector2(-420, 0), "GOAL!", 190, Color(Style.BONE if ours else Color(0.95, 0.42, 0.34), out), HORIZONTAL_ALIGNMENT_CENTER, 840, 18, Color(0.05, 0.02, 0.02, out)); draw_set_transform(Vector2.ZERO)
	var x = size.x * 0.56 + 90.0 * (1.0 - clampf((goal_age - 0.45) / 0.3, 0.0, 1.0)); var a = clampf((goal_age - 0.45) / 0.25, 0.0, 1.0) * out
	Style.text(self, Style.HEAVY, Vector2(x, cy - 14), g.goal_line, 66, Color(Style.BONE, a)); Style.text(self, Style.BOLD, Vector2(x, cy + 42), "%s   %d - %d" % [data["name"], g.home_score, g.away_score], 38, Color(Style.DUST, a))

func _draw_break() -> void:
	var g = game_mgr; var age = 3.8 - g.state_timer; var k = 1.0 - pow(1.0 - clampf(age / 0.35, 0.0, 1.0), 3.0); var a = k * clampf(g.state_timer / 0.3, 0.0, 1.0)
	var r = Rect2(size.x * 0.5 - 420, 190 + 40.0 * (1.0 - k), 840, 300); draw_rect(r, Color(Style.INK, 0.90 * a)); draw_rect(Rect2(r.position, Vector2(r.size.x, 8)), Color(Style.RUST, a))
	Style.text(self, Style.TITLE, r.position + Vector2(0, 82), "END OF PERIOD %d" % g.period, 64, Color(Style.BONE, a), HORIZONTAL_ALIGNMENT_CENTER, 840)
	var rows = [["SHOTS", g.home_sog, g.away_sog], ["HITS", g.stats["hits"][0], g.stats["hits"][1]], ["SAVES", g.stats["saves"][0], g.stats["saves"][1]]]
	for i in range(3):
		var y = r.position.y + 136 + i * 42
		Style.text(self, Style.HEAVY, Vector2(r.position.x + 90, y), str(rows[i][1]), 38, Color(Style.BONE, a), HORIZONTAL_ALIGNMENT_CENTER, 160); Style.text(self, Style.BOLD, Vector2(r.position.x, y), rows[i][0], 30, Color(Style.DUST, a), HORIZONTAL_ALIGNMENT_CENTER, 840); Style.text(self, Style.HEAVY, Vector2(r.end.x - 250, y), str(rows[i][2]), 38, Color(Style.BONE, a), HORIZONTAL_ALIGNMENT_CENTER, 160)
	Style.text(self, Style.BODY, Vector2(r.position.x, r.end.y - 18), "The Hearse-boni is laying the ice to rest", 26, Color(Style.DUST, a), HORIZONTAL_ALIGNMENT_CENTER, 840)

# --- touch controls ---
func _draw_controls() -> void:
	var g = game_mgr; var drop = g.state == g.GameState.FACEOFF; var held = g.joy_touch_id != -1; var ja = (0.95 if held else 0.62) * fade
	draw_circle(g.joy_center, 96, Color(Style.INK, 0.42 * ja)); draw_arc(g.joy_center, 94, 0, TAU, 48, Color(Style.BONE, 0.42 * ja), 3.0)
	for i in range(4): draw_colored_polygon(PackedVector2Array([g.joy_center + Vector2.from_angle(i * PI * 0.5) * 84, g.joy_center + Vector2.from_angle(i * PI * 0.5 + 0.13) * 70, g.joy_center + Vector2.from_angle(i * PI * 0.5 - 0.13) * 70]), Color(Style.BONE, 0.6 * ja))
	draw_circle(g.joy_knob, 43, Color(Style.INK, 0.85 * ja)); draw_circle(g.joy_knob, 38, Color(Style.MOSS, ja)); draw_arc(g.joy_knob, 38, 0, TAU, 32, Color(Style.BONE, ja), 3.0)
	var ours = g.puck.carrier != null and g.puck.carrier.team_id == 0
	var one = not ours and g.puck.pass_in_flight and g.puck.last_team == 0
	_button("a", g.btn_a_rect, Color("3f8f52"), "WIN" if drop else ("PASS" if ours else "SWITCH"), "win" if drop else ("pass" if ours else "switch"))
	_button("b", g.btn_b_rect, Style.RUST, "WIN" if drop else ("SHOOT" if ours else ("ONE-TIMER" if one else "CHECK")), "win" if drop else ("shoot" if ours or one else "check"), 1.0 if one and not drop else 0.0)
	_button("c", g.btn_c_rect, Color("8e2f4f"), "RAGE", "rage"); var cc = g.btn_c_rect.get_center(); var cr = g.btn_c_rect.size.x * 0.5
	draw_arc(cc, cr, -PI * 0.5, -PI * 0.5 + TAU * g.rage_meter, 40, Color(1.0, 0.36, 0.34) if g.rage_meter > 0.06 else Color(0.4, 0.2, 0.2), 7.0)
	_draw_power()
	var p = pause_rect; _panel(p, Color(Style.INK, 0.72), 8)
	for x in [32, 54]: draw_rect(Rect2(p.position + Vector2(x, 19), Vector2(11, 34)), Style.BONE)

func _button(key: String, r: Rect2, col: Color, label: String, icon: String, urge: float = 0.0) -> void:
	var held = key in game_mgr.btn_touch.values(); var t = pops.get(key, 9.0); var s = (0.91 if held else 1.0) + 0.13 * exp(-t * 9.0) * sin(t * 26.0)
	var c = r.get_center(); var rad = r.size.x * 0.5 * s
	if urge > 0.0: draw_circle(c, rad + 8 + 5 * sin(Time.get_ticks_msec() * 0.02), Color(Style.LANTERN, 0.45))
	draw_circle(c + Vector2(0, 5), rad, Color(0, 0.02, 0.02, 0.45)); draw_circle(c, rad, Color(Style.INK, 0.86)); draw_circle(c, rad - 7, Color(col.lightened(0.14) if held else col, 0.93)); draw_arc(c, rad - 11, PI * 1.15, PI * 1.85, 24, Color(1, 1, 1, 0.20), 4.0)
	HudIcon.draw(self, icon, c + Vector2(0, -13), s); Style.text(self, Style.HEAVY, Vector2(c.x - rad - 20, c.y + rad * 0.56), label, int((27 if label.length() < 7 else 22) * s), Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, rad * 2 + 36, 6)

func _draw_power() -> void:
	var g = game_mgr; var c = g.btn_u_rect.get_center(); var active = g.is_unstoppable_active(); var ready_now = g.unstoppable_meter >= 1.0 and not active; var tm = Time.get_ticks_msec() * 0.001
	var s = (0.91 if "u" in g.btn_touch.values() else 1.0) + (0.035 * sin(tm * 7.0) if ready_now else 0.0); var rad = g.btn_u_rect.size.x * 0.5 * s
	if ready_now:
		for i in range(12): var a = i * TAU / 12.0 + tm * 0.7; draw_line(c + Vector2.from_angle(a) * (rad + 5), c + Vector2.from_angle(a) * (rad + 15 + 4 * sin(tm * 7.0 + i)), Color(Style.LANTERN, 0.85), 5.0)
	draw_circle(c + Vector2(0, 5), rad, Color(0, 0.02, 0.02, 0.45)); draw_circle(c, rad, Color(Style.INK, 0.90)); draw_circle(c, rad - 11, Color("d3641a") if ready_now or active else Color(Style.SLATE, 0.95))
	var fill = clampf(g.unstoppable_timer / g.UNSTOPPABLE["duration"], 0.0, 1.0) if active else g.unstoppable_meter
	if fill > 0.005 and (not active or g.unstoppable_blink_on()): draw_arc(c, rad - 5.5, -PI * 0.5, -PI * 0.5 + TAU * fill, 48, Style.LANTERN, 8.0)
	Style.skull(self, c + Vector2(0, -11), 1.25 * s, Style.BONE if ready_now or active else Color(Style.DUST, 0.62), Style.INK)
	Style.text(self, Style.HEAVY, Vector2(c.x - rad, c.y + 41), "%.1f" % g.unstoppable_timer if active else ("SMASH" if ready_now else "%d%%" % int(g.unstoppable_meter * 100.0)), 25, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, rad * 2, 6)
