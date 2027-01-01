extends CanvasLayer
# Title, team select, pause, options, help and results. Works by touch, keyboard and gamepad.

var game_mgr: Node2D
var root: Control; var shade: ColorRect; var wipe: ColorRect
var page: Control; var page_name: String = ""; var back_to: String = ""
var pick_home: String = "OOZ"; var pick_away: String = "BRN"; var busy: bool = false; var saved_scale: float = 1.0
var ui: Theme

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui = _make_theme()
	shade = ColorRect.new(); shade.set_anchors_preset(Control.PRESET_FULL_RECT); shade.color = Color(Style.INK, 0.0); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(shade)
	root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.theme = ui; root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(root)
	wipe = ColorRect.new(); wipe.set_anchors_preset(Control.PRESET_FULL_RECT); wipe.color = Color(Style.INK, 1.0); wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(wipe)
	create_tween().tween_property(wipe, "color:a", 0.0, 0.7)
	pick_home = game_mgr.home_key; pick_away = game_mgr.away_key; show_title()

func _box(col: Color, edge: Color, left: int, border: int = 0) -> StyleBoxFlat:
	var b = StyleBoxFlat.new(); b.bg_color = col; b.skew = Vector2(0.16, 0); b.border_color = edge; b.set_border_width_all(border)
	if left > 0: b.border_width_left = left
	b.content_margin_left = 34; b.content_margin_right = 30; b.content_margin_top = 8; b.content_margin_bottom = 8; b.anti_aliasing = true; return b

func _make_theme() -> Theme:
	var t = Theme.new(); t.default_font = Style.BOLD; t.default_font_size = 34
	t.set_font("font", "Button", Style.HEAVY); t.set_font_size("font_size", "Button", 46)
	for s in [["font_color", Style.BONE], ["font_hover_color", Style.BONE], ["font_focus_color", Style.INK], ["font_pressed_color", Style.INK], ["font_hover_pressed_color", Style.INK], ["font_disabled_color", Style.MOSS]]: t.set_color(s[0], "Button", s[1])
	t.set_stylebox("normal", "Button", _box(Color("2b4340"), Style.RUST, 10)); t.set_stylebox("hover", "Button", _box(Color(Style.MOSS, 0.96), Style.RUST, 10))
	t.set_stylebox("focus", "Button", _box(Style.LANTERN, Style.BONE, 14)); t.set_stylebox("pressed", "Button", _box(Style.BONE, Style.RUST, 22)); t.set_stylebox("disabled", "Button", _box(Color(Style.INK, 0.7), Style.SLATE, 10))
	t.set_color("font_color", "Label", Style.BONE); return t

func _button(text: String, cb: Callable, r: Rect2, sound: String = "ui_ok") -> Button:
	var b = Button.new(); b.text = text; b.position = r.position; b.size = r.size; b.pivot_offset = r.size * 0.5; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# the focus box is drawn over the normal one, so it must sit behind the text
	b.pressed.connect(func(): if not busy: AudioManager.play_sfx(sound); Settings.buzz(12); cb.call())
	b.focus_entered.connect(func(): AudioManager.play_sfx("ui_move", 0.7); b.add_theme_stylebox_override("normal", ui.get_stylebox("focus", "Button")); b.add_theme_stylebox_override("hover", ui.get_stylebox("focus", "Button")); b.add_theme_color_override("font_hover_color", Style.INK); create_tween().tween_property(b, "scale", Vector2(1.035, 1.035), 0.09).set_trans(Tween.TRANS_BACK))
	b.focus_exited.connect(func(): b.remove_theme_stylebox_override("normal"); b.remove_theme_stylebox_override("hover"); b.remove_theme_color_override("font_hover_color"); create_tween().tween_property(b, "scale", Vector2.ONE, 0.09))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	page.add_child(b); return b

func _art(cb: Callable) -> Control:
	var c = Control.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.draw.connect(cb.bind(c)); page.add_child(c); return c

func _open(name_: String, dark: float) -> void:
	if page: page.queue_free()
	page = Control.new(); page.set_anchors_preset(Control.PRESET_FULL_RECT); page.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(page); page_name = name_
	page.modulate.a = 0.0; page.position.x = 46
	var t = create_tween().set_parallel(); t.tween_property(page, "modulate:a", 1.0, 0.18); t.tween_property(page, "position:x", 0.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT); t.tween_property(shade, "color:a", dark, 0.2)

func close() -> void:
	if page: page.queue_free()
	page = null; page_name = ""; create_tween().tween_property(shade, "color:a", 0.0, 0.2)

func size() -> Vector2:
	return get_viewport().get_visible_rect().size

func _go(action: Callable) -> void:  # dip to black between scenes
	if busy: return
	busy = true; var t = create_tween(); t.tween_property(wipe, "color:a", 1.0, 0.22); t.tween_callback(action); t.tween_property(wipe, "color:a", 0.0, 0.35); t.tween_callback(func(): busy = false)

func go_back() -> void:  # the phone's back gesture, Esc and the B button
	if busy: return
	match page_name:
		"title": get_tree().quit()
		"teams": AudioManager.play_sfx("ui_back"); show_title()
		"options", "help": AudioManager.play_sfx("ui_back"); _return_from_sub()
		"pause": resume()
		"results": _go(_to_title)
		"": open_pause()

func _return_from_sub() -> void:
	if back_to == "pause": show_pause()
	else: show_title()

func _unhandled_input(e: InputEvent) -> void:
	if page_name != "" and e.is_action_pressed("ui_cancel"): go_back(); get_viewport().set_input_as_handled()
	elif page_name == "pause" and e.is_action_pressed("pause_game"): resume(); get_viewport().set_input_as_handled()

func _to_title() -> void:
	get_tree().paused = false; game_mgr.show_attract(); show_title()

# --- title ---
func show_title() -> void:
	_open("title", 0.30); var s = size(); _art(_draw_title)
	var x = 120.0; var y = s.y - 350.0
	var first = _button("PLAY", show_teams, Rect2(x + 34, y, 470, 92))
	_button("HOW TO PLAY", func(): back_to = "title"; show_help(), Rect2(x + 17, y + 104, 470, 76)); _button("OPTIONS", func(): back_to = "title"; show_options(), Rect2(x + 4, y + 192, 470, 76)); first.grab_focus()

func _draw_title(c: Control) -> void:
	var s = size()
	for band in [[0.0, 0.42, 0.97, 0.80], [0.42, 0.80, 0.80, 0.12]]:  # the rink fades out of the dark
		c.draw_polygon(PackedVector2Array([Vector2(s.x * band[0], 0), Vector2(s.x * band[1], 0), Vector2(s.x * band[1], s.y), Vector2(s.x * band[0], s.y)]), PackedColorArray([Color(Style.INK, band[2]), Color(Style.INK, band[3]), Color(Style.INK, band[3]), Color(Style.INK, band[2])]))
	var m = Vector2(s.x * 0.75, s.y * 0.50); var shadow = Color(0.02, 0.05, 0.05, 0.9)  # the league crest
	for q in [-1.0, 1.0]:
		for w in [[shadow, 36.0], [Color("7d5c31"), 22.0]]: c.draw_line(m + Vector2(q * 250, -250), m + Vector2(-q * 172, 232), w[0], w[1]); c.draw_line(m + Vector2(-q * 172, 232), m + Vector2(-q * 286, 222), w[0], w[1] + 10)
		c.draw_line(m + Vector2(-q * 205, 230), m + Vector2(-q * 262, 225), shadow, 24.0); c.draw_line(m + Vector2(q * 246, -245), m + Vector2(q * 205, -198), Style.BONE.darkened(0.2), 23.0)
	for o in [Vector2(-9, 0), Vector2(9, 0), Vector2(0, -9), Vector2(0, 11), Vector2(7, 9), Vector2(-7, 9)]: Style.skull(c, m + o, 9.6, shadow, shadow)
	Style.skull(c, m, 9.6, Style.BONE, Color("14201e"))
	c.draw_arc(m + Vector2(0, -3) * 9.6, 122.0, PI * 0.62, PI * 1.30, 28, Color(0.30, 0.28, 0.20, 0.26), 34.0)  # shaded side
	c.draw_polyline(PackedVector2Array([m + Vector2(52, -166), m + Vector2(38, -132), m + Vector2(56, -112), m + Vector2(40, -84), m + Vector2(50, -66)]), Color("14201e"), 6.0)  # cracked open
	for q in [-1.0, 1.0]:
		var e = m + Vector2(q * 58, -14); c.draw_circle(e, 15, Color(Style.LANTERN, 0.35)); c.draw_circle(e, 10, Style.LANTERN); c.draw_circle(e, 5, Color(1, 0.96, 0.8))
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(q * 8, -38), m + Vector2(q * 106, -74), m + Vector2(q * 102, -42), m + Vector2(q * 20, -18)]), Style.BONE.darkened(0.12))
	Style.text(c, Style.TITLE, Vector2(112, 262), "ZOMBIE", 236, Color("6d171c")); Style.text(c, Style.TITLE, Vector2(104, 252), "ZOMBIE", 236, Style.BONE)
	c.draw_colored_polygon(PackedVector2Array([Vector2(126, 290), Vector2(836, 290), Vector2(816, 378), Vector2(106, 378)]), Style.RUST); Style.text(c, Style.HEAVY, Vector2(146, 358), "HOCKEY LEAGUE", 82, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, 650)
	Style.text(c, Style.BODY, Vector2(112, 428), "Three periods. Six bodies a side. Nobody stays down.", 32, Style.DUST); Style.text(c, Style.BODY, Vector2(s.x - 330, s.y - 28), "Version 3.0", 26, Color(Style.DUST, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, 300)

# --- team select ---
func show_teams() -> void:
	_open("teams", 0.80); var s = size(); _art(func(c): Style.text(c, Style.TITLE, Vector2(0, 92), "CHOOSE YOUR CORPSES", 76, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, s.x); Style.text(c, Style.HEAVY, Vector2(0, s.y * 0.5 + 10), "VS", 84, Style.RUST, HORIZONTAL_ALIGNMENT_CENTER, s.x))
	var w = 690.0; var h = s.y - 290.0
	for side in [0, 1]:
		var card = Control.new(); card.set_script(load("res://Scripts/TeamCard.gd")); card.menu = self; card.side = side; card.position = Vector2(s.x * 0.5 - 90 - w if side == 0 else s.x * 0.5 + 90, 126); card.size = Vector2(w, h); page.add_child(card)
	_button("BACK", show_title, Rect2(s.x * 0.5 - 780, s.y - 128, 290, 88), "ui_back"); var go = _button("DROP THE PUCK", _start, Rect2(s.x * 0.5 - 250, s.y - 136, 520, 104)); go.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("RANDOM RIVAL", func(): pick_away = game_mgr.random_rival(pick_home), Rect2(s.x * 0.5 + 440, s.y - 128, 340, 88)).alignment = HORIZONTAL_ALIGNMENT_CENTER; go.grab_focus()

func cycle(side: int, step: int) -> void:
	var keys: Array = game_mgr.teams.keys(); var cur = pick_home if side == 0 else pick_away; var other = pick_away if side == 0 else pick_home; var i = keys.find(cur)
	i = posmod(i + step, keys.size())
	if keys[i] == other: i = posmod(i + step, keys.size())
	if side == 0: pick_home = keys[i]
	else: pick_away = keys[i]
	AudioManager.play_sfx("ui_move"); Settings.buzz(8)

func _start() -> void:
	Settings.set_value("home_team", pick_home); _go(func(): close(); game_mgr.start_match(pick_home, pick_away))

# --- pause ---
func open_pause() -> void:
	if busy or page_name != "" or game_mgr.state == game_mgr.GameState.MENU: return
	saved_scale = Engine.time_scale; Engine.time_scale = 1.0; game_mgr.release_controls(); get_tree().paused = true; AudioManager.play_sfx("ui_back"); show_pause()

func show_pause() -> void:
	_open("pause", 0.72); var s = size(); var x = s.x * 0.5 - 260; var y = s.y * 0.5 - 170; var g = game_mgr
	_art(func(c): Style.text(c, Style.TITLE, Vector2(0, y - 78), "PAUSED", 112, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, s.x); Style.text(c, Style.BOLD, Vector2(0, y - 28), "%s  %d - %d  %s     PERIOD %d" % [g.home_abbr, g.home_score, g.away_score, g.away_abbr, g.period], 34, Style.DUST, HORIZONTAL_ALIGNMENT_CENTER, s.x))
	var first = _button("RESUME", resume, Rect2(x, y, 520, 86)); _button("OPTIONS", func(): back_to = "pause"; show_options(), Rect2(x - 14, y + 98, 520, 78)); _button("HOW TO PLAY", func(): back_to = "pause"; show_help(), Rect2(x - 27, y + 188, 520, 78)); _button("QUIT TO MENU", func(): _go(_to_title), Rect2(x - 40, y + 278, 520, 78), "ui_back"); first.grab_focus()

func resume() -> void:
	close(); get_tree().paused = false; Engine.time_scale = saved_scale

# --- options ---
func show_options() -> void:
	_open("options", 0.84); var s = size(); var x = s.x * 0.5 - 520; var y = 142.0; var step = minf(82.0, (s.y - 280.0) / 7.0)
	_art(func(c): Style.text(c, Style.TITLE, Vector2(0, 96), "OPTIONS", 84, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, s.x))
	var pct = func(v): return "OFF" if v <= 0.001 else "%d%%" % roundi(v * 100.0)
	var onoff = func(v): return "ON" if v else "OFF"
	var levels = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
	var rows = [["MUSIC", "music", levels, pct], ["SOUND EFFECTS", "sfx", [0.0, 0.2, 0.4, 0.6, 0.8, 0.9, 1.0], pct], ["VIBRATION", "vibration", [false, true], onoff], ["SCREEN SHAKE", "shake", [0.0, 0.5, 1.0], pct], ["GRAPHICS", "quality", [0, 1, 2], func(v): return Settings.QUALITY_NAMES[v]], ["PERIOD LENGTH", "period_minutes", [1, 2, 3, 5], func(v): return "%d MIN" % v], ["SHOW FRAME RATE", "show_fps", [false, true], onoff]]
	for i in range(rows.size()):
		var r = Control.new(); r.set_script(load("res://Scripts/OptionRow.gd")); r.label = rows[i][0]; r.key = rows[i][1]; r.choices = rows[i][2]; r.show_as = rows[i][3]; r.position = Vector2(x, y + i * step); r.size = Vector2(1040, step - 10.0); page.add_child(r)
		if i == 0: r.grab_focus()
	_button("BACK", _return_from_sub, Rect2(s.x * 0.5 - 170, s.y - 112, 340, 80), "ui_back").alignment = HORIZONTAL_ALIGNMENT_CENTER

# --- help ---
func show_help() -> void:
	_open("help", 0.88); var s = size(); _art(_draw_help); var b = _button("GOT IT", _return_from_sub, Rect2(s.x * 0.5 - 170, s.y - 112, 340, 80)); b.alignment = HORIZONTAL_ALIGNMENT_CENTER; b.grab_focus()

func _draw_help(c: Control) -> void:
	var s = size(); Style.text(c, Style.TITLE, Vector2(0, 96), "HOW TO PLAY", 84, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, s.x); var x0 = s.x * 0.5 - 800
	var cards = [["pass", Color("3f8f52"), "PASS / SWITCH", "Pass to the ringed teammate. Without the puck, take over the nearest skater."], ["shoot", Style.RUST, "SHOOT", "Hold to wind up, let go to fire. Aim with the stick. Hard, close and to the corners beats the goalie."],
		["check", Style.RUST, "CHECK", "No puck? The same button throws a hit. Flatten the carrier to steal it."], ["rage", Color("8e2f4f"), "RAGE", "Hold to skate faster until the ring runs dry. It refills by itself."],
		["shoot", Style.LANTERN.darkened(0.2), "ONE-TIMER", "Shoot while a pass is on its way to you. The goalie hates it."], ["skull", Color("d3641a"), "UNSTOPPABLE", "Goals, hits and shots fill the skull. Tap it to plow through everyone. Shooting turns it into a Grave Breaker."]]
	var h = (s.y - 290.0) / 3.0
	for i in range(6):
		var p = Vector2(x0 + (i % 2) * 820, 132 + (i / 2) * h); c.draw_rect(Rect2(p, Vector2(790, h - 16)), Color(Style.SLATE, 0.9)); c.draw_rect(Rect2(p, Vector2(8, h - 16)), cards[i][1]); var m = p + Vector2(88, (h - 16) * 0.5)
		c.draw_circle(m, 54, Style.INK); c.draw_circle(m, 48, cards[i][1])
		if cards[i][0] == "skull": Style.skull(c, m, 1.3, Style.BONE, Style.INK)
		else: HudIcon.draw(c, cards[i][0], m, 1.05)
		Style.text(c, Style.HEAVY, p + Vector2(166, 52), cards[i][2], 42, Style.BONE); c.draw_multiline_string(Style.BODY, p + Vector2(166, 88), cards[i][3], HORIZONTAL_ALIGNMENT_LEFT, 600, 29, 3, Style.DUST)

# --- results ---
func show_results() -> void:
	_open("results", 0.80); _art(_draw_results); var s = size(); var y = s.y - 124
	var again = _button("REMATCH", func(): _go(func(): close(); game_mgr.start_match(pick_home, pick_away)), Rect2(s.x * 0.5 - 640, y, 410, 88)); _button("CHANGE TEAMS", func(): _go(func(): game_mgr.show_attract(); show_teams()), Rect2(s.x * 0.5 - 205, y, 410, 88)); _button("MAIN MENU", func(): _go(_to_title), Rect2(s.x * 0.5 + 230, y, 410, 88), "ui_back")
	for b in page.get_children():
		if b is Button: b.alignment = HORIZONTAL_ALIGNMENT_CENTER; b.disabled = true
	await get_tree().create_timer(0.7).timeout  # so a mashed button doesn't skip the result
	if page_name != "results": return
	for b in page.get_children():
		if b is Button: b.disabled = false
	again.grab_focus()

func _draw_results(c: Control) -> void:
	var s = size(); var g = game_mgr; var won = g.home_score > g.away_score; var tied = g.home_score == g.away_score; var cx = s.x * 0.5
	Style.text(c, Style.TITLE, Vector2(0, 142), "DEAD EVEN" if tied else ("VICTORY" if won else "DEVOURED"), 138, Style.LANTERN if won else (Style.BONE if tied else Color("d8483c")), HORIZONTAL_ALIGNMENT_CENTER, s.x)
	for i in range(2):
		var d = g.home_data if i == 0 else g.away_data; var col = Style.lively(d); var x = cx - 640 if i == 0 else cx + 40
		c.draw_rect(Rect2(x, 180, 600, 128), col); c.draw_rect(Rect2(x, 180, 600, 14), Color(1, 1, 1, 0.14)); var on = Style.on(col); var al = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		Style.text(c, Style.HEAVY, Vector2(x + 24 if i == 0 else x + 160, 262), d["name"], 44, on, al, 416); Style.text(c, Style.HEAVY, Vector2(x + 440 if i == 0 else x + 10, 288), str([g.home_score, g.away_score][i]), 118, on, HORIZONTAL_ALIGNMENT_CENTER, 150)
	var rows = [["SHOTS", g.home_sog, g.away_sog], ["HITS", g.stats["hits"][0], g.stats["hits"][1]], ["SAVES", g.stats["saves"][0], g.stats["saves"][1]]]; var step = minf(58.0, (s.y - 480.0) / 4.4)
	for i in range(3):
		var y = 366 + i * step; c.draw_rect(Rect2(cx - 640, y - step * 0.70, 1280, step - 6), Color(Style.SLATE, 0.8)); Style.text(c, Style.BOLD, Vector2(cx - 640, y), rows[i][0], 32, Style.DUST, HORIZONTAL_ALIGNMENT_CENTER, 1280); Style.text(c, Style.HEAVY, Vector2(cx - 600, y), str(rows[i][1]), 38, Style.BONE); Style.text(c, Style.HEAVY, Vector2(cx + 400, y), str(rows[i][2]), 38, Style.BONE, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	var tally = {}
	for e in g.goal_log:
		if e["who"] != "": tally[e["who"]] = tally.get(e["who"], 0) + 1
	var names = tally.keys(); names.sort_custom(func(a, b): return tally[a] > tally[b]); var line = ", ".join(names.slice(0, 4).map(func(n): return "%s %d" % [n, tally[n]]))
	if line != "": Style.text(c, Style.BOLD, Vector2(cx - 640, 366 + 3 * step + 4), "GOALS: " + line, 32, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, 1280)
