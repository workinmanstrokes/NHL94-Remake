extends Node2D

enum GameState { FACEOFF, PLAY, GOAL_CELEBRATION, PENALTY_CALL, FIGHT, ZAMBONI_INTERMISSION, GAME_OVER, MENU }
var state: GameState = GameState.MENU
var state_timer: float = 2.0

var home_score: int = 0; var away_score: int = 0; var home_sog: int = 0; var away_sog: int = 0
var period: int = 1; var period_clock: float = 120.0
var powerplay_team: int = -1; var powerplay_clock: float = 0.0; var last_scoring_team: int = 0
var banner_text: String = ""; var banner_timer: float = 0.0
var faceoff_pos: Vector2 = Vector2.ZERO; var faceoff_won_by: int = -1
var zamboni_pos: Vector2 = Vector2(-950, 0); var hitstop_timer: float = 0.0; var goal_flash_alpha: float = 0.0

var y_sort_layer: Node2D; var puck: CharacterBody2D; var cam: Camera2D
var home_skaters: Array = []; var away_skaters: Array = []
var active_human: CharacterBody2D = null; var pass_target_mate: CharacterBody2D = null
var auto_switch_cd: float = 0.0
var home_key: String = "OOZ"; var away_key: String = "BRN"; var teams: Dictionary = {}
var home_data: Dictionary = {}; var away_data: Dictionary = {}
var home_abbr: String = "HOM"; var away_abbr: String = "AWY"; var home_name: String = "HOME"; var away_name: String = "AWAY"
var rage_meter: float = 1.0; var rink: Node2D; var fx: Node2D; var menu: CanvasLayer
var stats: Dictionary = {}; var goal_log: Array = []; var goal_line: String = ""; var clean_ice: bool = true

# --- Unstoppable power-up: every number worth tuning lives here ---
const UNSTOPPABLE: Dictionary = {
	"duration": 5.0,          # seconds of play time
	"smash_bonus": 0.3,       # extra seconds for each opponent knocked aside
	"grave_speed": 1.20,      # Grave Breaker: a shot while active hits harder, then uses up the power
	"speed_mult": 1.25,
	"speed_cap": 1.45,        # most that Rage + Unstoppable can add up to
	"turn_accel": 0.80,       # below 1.0 = wider turns while active
	"plow_radius": 38.0, "plow_stun": 0.90, "plow_force": 560.0,
	"warn_time": 1.0,         # blink for this long before it ends
	"gain_check": 0.10, "gain_goal": 0.35, "gain_shot": 0.04, "gain_one_timer": 0.15, "gain_pass": 0.03,
}
# The other team can build one too. It fills over time, when you hit them and when you score.
const RIVAL: Dictionary = {"duration": 3.5, "fill_seconds": 95.0, "gain_hit": 0.05, "gain_conceded": 0.20, "speed": 1.06, "catch_up": 0.03, "catch_up_max": 0.15}
const GOALIE: Dictionary = {
	"base_save": 0.97, "power": 0.20, "corner": 0.17, "close": 0.09, "far": 0.06, "one_timer": 0.18, "grave": 0.40,
	"poke_reach": 50.0, "poke_chance": 0.70,
}
var rival_meter: float = 0.0; var rival_timer: float = 0.0; var rival_skater: CharacterBody2D = null; var rival_hit: Dictionary = {}
var btn_touch: Dictionary = {}; var pad_moving: bool = false
var unstoppable_meter: float = 0.0; var unstoppable_timer: float = 0.0
var unstoppable_hit: Dictionary = {}; var unstoppable_trail: Array = []; var unstoppable_trail_cd: float = 0.0
var unstoppable_warned: bool = false
var btn_u_rect: Rect2 = Rect2(1482, 490, 124, 124)

const JOY_HOME: Vector2 = Vector2(175, 690)
var joy_center: Vector2 = JOY_HOME; var joy_rest: Vector2 = JOY_HOME; var joy_knob: Vector2 = JOY_HOME
var joy_touch_id: int = -1; var joy_vector: Vector2 = Vector2.ZERO

var btn_a_rect: Rect2 = Rect2(1490, 665, 138, 138)
var btn_c_rect: Rect2 = Rect2(1695, 645, 152, 152)
var btn_b_rect: Rect2 = Rect2(1660, 465, 146, 146)

var btn_b_held: bool = false; var btn_c_held: bool = false
var hud_layer: CanvasLayer; var hud_drawer: Control

func _ready() -> void:
	get_tree().quit_on_go_back = false
	rink = Node2D.new(); rink.set_script(load("res://Scripts/Rink.gd")); add_child(rink)
	_build_rink_collision()
	y_sort_layer = Node2D.new(); y_sort_layer.y_sort_enabled = true; add_child(y_sort_layer)
	fx = Node2D.new(); fx.set_script(load("res://Scripts/Fx.gd")); fx.z_index = 20; fx.add_to_group("fx"); add_child(fx)
	teams = JSON.parse_string(FileAccess.open("res://Data/rosters.json", FileAccess.READ).get_as_text())["teams"]
	puck = CharacterBody2D.new(); puck.set_script(load("res://Scripts/Puck.gd"))
	var pc = CollisionShape2D.new(); var ps = CircleShape2D.new(); ps.radius = 6.0; pc.shape = ps; puck.add_child(pc); y_sort_layer.add_child(puck)
	home_key = Settings.get_value("home_team")
	if not teams.has(home_key): home_key = "OOZ"
	away_key = random_rival(home_key); _spawn_teams()
	cam = Camera2D.new(); cam.set_script(load("res://Scripts/OverheadCamera.gd")); cam.game_mgr = self; add_child(cam)
	_build_hud()
	menu = CanvasLayer.new(); menu.set_script(load("res://Scripts/Menu.gd")); menu.game_mgr = self; menu.layer = 5; add_child(menu)
	show_attract()

func random_rival(key: String) -> String:
	return teams.keys().filter(func(k): return k != key).pick_random()

func show_attract() -> void:
	_reset_match(); _place_for_faceoff(Vector2.ZERO); state = GameState.MENU; banner_timer = 0.0
	rink.set_period(1, true); AudioManager.play_music("music_menu"); AudioManager.set_crowd(0.10)

func start_match(h: String, a: String) -> void:
	if h != home_key or a != away_key or home_skaters.is_empty(): home_key = h; away_key = a; _spawn_teams()
	_reset_match(); rink.set_period(1, true); rink.cheer = 0.7
	AudioManager.play_music("music_match"); AudioManager.set_crowd(0.34); AudioManager.play_sfx("bell", 0.8)
	_enter_faceoff(Vector2.ZERO, "TAP WIN WHEN THE RING TURNS GREEN")

func _reset_match() -> void:
	home_score = 0; away_score = 0; home_sog = 0; away_sog = 0; period = 1; period_clock = period_length(); powerplay_team = -1; powerplay_clock = 0.0
	stats = {"hits": [0, 0], "saves": [0, 0], "smashes": 0}; goal_log.clear(); rage_meter = 1.0
	end_unstoppable(); unstoppable_meter = 0.0; end_rival(); rival_meter = 0.0; fx.clear_all(); release_controls()
	hitstop_timer = 0.0; Engine.time_scale = 1.0

func period_length() -> float:
	return 60.0 * Settings.get_value("period_minutes")

func release_controls() -> void:
	joy_touch_id = -1; joy_center = joy_rest; joy_knob = joy_rest; joy_vector = Vector2.ZERO; btn_touch.clear(); btn_b_held = false; btn_c_held = false
	if active_human and is_instance_valid(active_human): active_human.is_charging_shot = false; active_human.shot_charge = 0.0

func on_hit_landed(hitter: CharacterBody2D, victim: CharacterBody2D) -> void:
	stats["hits"][hitter.team_id] += 1
	fx.sparks((hitter.global_position + victim.global_position) * 0.5 + Vector2(0, -10), 7, Color(1.0, 0.95, 0.75)); fx.ice_spray(victim.global_position + Vector2(0, 12), victim.velocity.normalized(), 6)
	rink.cheer = maxf(rink.cheer, 0.38)

func on_save(goalie: CharacterBody2D) -> void:
	stats["saves"][goalie.team_id] += 1; fx.ice_spray(goalie.global_position, goalie.facing_dir, 7); rink.cheer = maxf(rink.cheer, 0.3)
	AudioManager.play_sfx("crowd_groan" if goalie.team_id == 1 else "crowd_roar", 0.4)

func _build_rink_collision() -> void:
	var boards = StaticBody2D.new(); boards.collision_layer = 1; boards.add_to_group("Boards"); add_child(boards)
	for r in [Rect2(-1140, -480, 2280, 40), Rect2(-1140, 440, 2280, 40), Rect2(-1140, -480, 40, 960), Rect2(1100, -480, 40, 960)]:
		var c = CollisionShape2D.new(); var s = RectangleShape2D.new(); s.size = r.size; c.shape = s; c.position = r.position + r.size * 0.5; boards.add_child(c)
	rink.build_collision(boards)
	var posts = StaticBody2D.new(); posts.collision_layer = 1; posts.add_to_group("GoalPosts"); add_child(posts)
	for gp in [Vector2(-990, -54), Vector2(-990, 54), Vector2(990, -54), Vector2(990, 54)]:
		var pc = CollisionShape2D.new(); var ps = CircleShape2D.new(); ps.radius = 6.5; pc.shape = ps; pc.position = gp; posts.add_child(pc)

func _spawn_teams() -> void:
	for sk in get_all_skaters(): sk.queue_free()
	home_skaters.clear(); away_skaters.clear(); puck.carrier = null; active_human = null; pass_target_mate = null; end_rival()
	home_data = teams[home_key]; away_data = teams[away_key]
	home_abbr = home_data["abbr"]; away_abbr = away_data["abbr"]; home_name = home_data["name"]; away_name = away_data["name"]
	var h_skin = Color(home_data.get("skin", "#7fae6a")); var a_skin = Color(away_data.get("skin", "#7fae6a"))
	for p in home_data["players"]: home_skaters.append(_create_skater(p, 0, Color(home_data["primary"]), Color(home_data["secondary"]), Color(home_data["trim"]), h_skin))
	for p in away_data["players"]: away_skaters.append(_create_skater(p, 1, Color(away_data["primary"]), Color(away_data["secondary"]), Color(away_data["trim"]), a_skin))
	_set_active_human(home_skaters[0]); rink.rebuild_crowd(Style.lively(home_data), Style.lively(away_data))

func _create_skater(p_data: Dictionary, t_id: int, p_col: Color, s_col: Color, tr_col: Color, skin: Color) -> CharacterBody2D:
	var s = CharacterBody2D.new(); s.set_script(load("res://Scripts/Skater.gd")); s.setup_stats(p_data, t_id, p_col, s_col, tr_col, self); s.skin_color = skin
	var c = CollisionShape2D.new(); var sh = CircleShape2D.new(); sh.radius = 13.0; c.shape = sh; s.add_child(c); y_sort_layer.add_child(s)
	return s

func _set_active_human(skater: CharacterBody2D) -> void:
	if not skater or skater.is_goalie: return
	for s in home_skaters: s.is_human = false; s.is_charging_shot = false; s.turbo_active = false
	skater.is_human = true; active_human = skater

func trigger_hit_feedback(freeze_sec: float, shake: float) -> void:
	hitstop_timer = freeze_sec; Engine.time_scale = 0.08
	if cam: cam.add_shake(shake)

func spawn_ice_spray(pos: Vector2, dir: Vector2) -> void:
	fx.ice_spray(pos, dir, 2)

func spawn_gore(pos: Vector2, dir: Vector2, limb: bool, skin: Color) -> void:
	fx.goo(pos, dir, 8 if limb else 5)
	if limb: fx.limb(pos, dir, skin)

# Slows the game for a real-time moment. The bigger request wins.
func slow_motion(scale_to: float, seconds: float) -> void:
	hitstop_timer = seconds; Engine.time_scale = scale_to

func is_unstoppable_active() -> bool:
	return unstoppable_timer > 0.0 and state == GameState.PLAY

func is_rival_unstoppable(s: Node2D) -> bool:
	return rival_timer > 0.0 and s == rival_skater and state == GameState.PLAY

# Rivals skate a little harder when they trail, so a big lead still has to be defended.
func rival_effort() -> float:
	return RIVAL["speed"] + clampf((home_score - away_score) * RIVAL["catch_up"], 0.0, RIVAL["catch_up_max"])

func has_open_mate(s: CharacterBody2D) -> bool:
	var mate = _find_best_pass_target(s)
	if mate == null or s.facing_dir.dot((mate.global_position - s.global_position).normalized()) < 0.2: return false
	for o in get_all_skaters():
		if o.team_id != s.team_id and not o.is_goalie and o.global_position.distance_to(mate.global_position) < 90.0: return false
	return true

func start_rival(s: CharacterBody2D) -> void:
	rival_skater = s; rival_timer = RIVAL["duration"]; rival_meter = 0.0; rival_hit.clear()
	banner_text = "LOOK OUT! #%s %s IS UNSTOPPABLE!" % [s.jersey_num, s.player_name]; banner_timer = 1.6
	AudioManager.play_sfx("rival_start", 1.0); Settings.buzz(90)

func end_rival() -> void:
	rival_timer = 0.0; rival_skater = null; rival_hit.clear()

func _update_rival(delta: float) -> void:
	if state != GameState.PLAY: end_rival(); return
	if rival_timer > 0.0:
		rival_timer -= delta
		if rival_timer <= 0.0: end_rival()
		return
	rival_meter = min(1.0, rival_meter + delta / RIVAL["fill_seconds"])
	if rival_meter >= 1.0 and puck.carrier and puck.carrier.team_id == 1 and not puck.carrier.is_goalie: start_rival(puck.carrier)

# When the two meet, yours wins.
func on_unstoppable_clash(rival: CharacterBody2D) -> void:
	end_rival(); unstoppable_hit[rival] = true; rival.stunned_timer = 1.3
	rival.velocity = (rival.global_position - active_human.global_position).normalized() * 600.0
	if puck.carrier == rival: puck.carrier = active_human; rival.pickup_cooldown = 0.9
	banner_text = "POWER CLASH! RIVAL SHATTERED!"; banner_timer = 1.4
	spawn_gore(rival.global_position, active_human.facing_dir, true, rival.skin_color)
	fx.ring(rival.global_position, Style.HEX, 220.0)
	AudioManager.play_sfx("board_crack", 1.0); trigger_hit_feedback(0.08, 14.0); Settings.buzz(150)

func on_unstoppable_smash(pos: Vector2) -> void:
	unstoppable_timer += UNSTOPPABLE["smash_bonus"]; rival_meter = min(1.0, rival_meter + RIVAL["gain_hit"])
	var n = unstoppable_hit.size(); stats["smashes"] += 1
	fx.word(pos + Vector2(0, -70), "SMASH!" if n == 1 else ("SMASH x%d" % n if n < 5 else "TOTAL CARNAGE!"), Style.LANTERN, 38 + n * 4)

func blink_on(t: float) -> bool:
	return t > UNSTOPPABLE["warn_time"] or fmod(t, 0.4) > 0.2

func unstoppable_blink_on() -> bool:
	# 2.5 blinks a second, and only in the closing moments
	return blink_on(unstoppable_timer)

func add_unstoppable(amount: float) -> void:
	if unstoppable_timer > 0.0 or unstoppable_meter >= 1.0: return
	unstoppable_meter = min(1.0, unstoppable_meter + amount)
	if unstoppable_meter > 0.999:
		unstoppable_meter = 1.0; Settings.buzz(45)
		AudioManager.play_sfx("ready", 0.9)
		if banner_timer <= 0.0: banner_text = "UNSTOPPABLE READY - HIT THE SKULL!"; banner_timer = 1.4

func try_start_unstoppable() -> bool:
	if state != GameState.PLAY or unstoppable_meter < 1.0 or unstoppable_timer > 0.0 or not active_human: return false
	unstoppable_meter = 0.0; unstoppable_timer = UNSTOPPABLE["duration"]
	unstoppable_hit.clear(); unstoppable_trail.clear(); unstoppable_warned = false
	fx.ring(active_human.global_position, Style.LANTERN, 190.0); cam.add_punch(0.12)
	banner_text = "#%s %s IS UNSTOPPABLE!" % [active_human.jersey_num, active_human.player_name]; banner_timer = 1.3
	AudioManager.play_sfx("unstoppable_start", 1.0); Settings.buzz(120)
	if cam: cam.add_shake(7.0)
	return true

# Every way the power-up can finish comes through here.
func end_unstoppable() -> void:
	if unstoppable_timer > 0.0 and state == GameState.PLAY: AudioManager.play_sfx("unstoppable_end", 0.7)
	unstoppable_timer = 0.0; unstoppable_hit.clear(); unstoppable_trail.clear(); unstoppable_warned = false

func _update_unstoppable(delta: float) -> void:
	if unstoppable_timer <= 0.0: return
	if state != GameState.PLAY or unstoppable_timer <= delta: end_unstoppable(); return
	unstoppable_timer -= delta
	if unstoppable_timer <= UNSTOPPABLE["warn_time"] and not unstoppable_warned:
		unstoppable_warned = true; AudioManager.play_sfx("unstoppable_warn", 0.6)
	unstoppable_trail_cd -= delta
	if unstoppable_trail_cd <= 0.0 and active_human:
		unstoppable_trail_cd = 0.035; unstoppable_trail.push_front(active_human.global_position)
		if unstoppable_trail.size() > 9: unstoppable_trail.pop_back()

func _enter_faceoff(pos: Vector2, msg: String) -> void:
	_place_for_faceoff(pos)
	state = GameState.FACEOFF; state_timer = 1.65; faceoff_pos = pos; faceoff_won_by = -1
	banner_text = msg; banner_timer = 1.65 if msg != "" else 0.0
	AudioManager.play_sfx("whistle", 0.78)

func _place_for_faceoff(pos: Vector2) -> void:
	puck.carrier = null; puck.velocity = Vector2.ZERO; puck.global_position = pos; puck.trail_points.clear(); puck.is_grave = false
	var h_off = {"C": Vector2(-36, 0), "LW": Vector2(-105, -145), "RW": Vector2(-105, 145), "LD": Vector2(-245, -105), "RD": Vector2(-245, 105), "G": Vector2(-978 - pos.x, -pos.y)}
	var a_off = {"C": Vector2(36, 0),  "LW": Vector2(105, -145),  "RW": Vector2(105, 145),  "LD": Vector2(245, -105),  "RD": Vector2(245, 105),  "G": Vector2(978 - pos.x, -pos.y)}
	for s in home_skaters: s.global_position = pos + h_off.get(s.role, Vector2(-100, 0)); s.velocity = Vector2.ZERO; s.stunned_timer = 0.0; s.facing_dir = Vector2.RIGHT
	for s in away_skaters: s.global_position = pos + a_off.get(s.role, Vector2(100, 0)); s.velocity = Vector2.ZERO; s.stunned_timer = 0.0; s.facing_dir = Vector2.LEFT
	for s in get_all_skaters(): s.missing_limb = false
	_set_active_human(home_skaters[0])

func _process(delta: float) -> void:
	if hitstop_timer > 0.0:
		hitstop_timer -= delta / max(0.01, Engine.time_scale)
		if hitstop_timer <= 0.0: Engine.time_scale = 1.0
	if goal_flash_alpha > 0.0: goal_flash_alpha = move_toward(goal_flash_alpha, 0.0, 1.8 * delta)
	if banner_timer > 0.0: banner_timer -= delta
	if auto_switch_cd > 0.0: auto_switch_cd -= delta
	_poll_pad(); rink.follow(puck.global_position, delta)
	_update_unstoppable(delta); _update_rival(delta)
	var raging = btn_c_held and rage_meter > 0.05 and state == GameState.PLAY
	if raging: rage_meter = max(0.0, rage_meter - 0.34 * delta)
	else: rage_meter = min(1.0, rage_meter + 0.16 * delta)
	if active_human and is_instance_valid(active_human):
		active_human.move_input = joy_vector; active_human.turbo_active = raging
		pass_target_mate = _find_best_pass_target(active_human) if puck.carrier == active_human else null
	match state:
		GameState.FACEOFF:
			state_timer -= delta
			if state_timer <= 0.0: _resolve_faceoff_drop()
		GameState.PLAY:
			period_clock -= delta
			if powerplay_clock > 0.0:
				powerplay_clock -= delta
				if powerplay_clock <= 0.0: powerplay_team = -1
			_handle_puck_pickups_and_rules()
			_check_single_goal_scored()
			if (puck.carrier == null or puck.carrier.team_id != 0) and auto_switch_cd <= 0.0:
				var best = _find_nearest_home_skater(puck.global_position)
				if best and best != active_human and best.global_position.distance_to(puck.global_position) + 55.0 < active_human.global_position.distance_to(puck.global_position):
					_set_active_human(best); auto_switch_cd = 0.50
			if period_clock <= 0.0: _end_period()
		GameState.GOAL_CELEBRATION:
			state_timer -= delta
			if state_timer <= 0.0: _enter_faceoff(Vector2.ZERO, "TAP WIN WHEN THE RING TURNS GREEN")
		GameState.PENALTY_CALL, GameState.FIGHT:
			state_timer -= delta
			if state_timer <= 0.0: _enter_faceoff(faceoff_pos, "POWER PLAY FACEOFF!")
		GameState.ZAMBONI_INTERMISSION:
			state_timer -= delta; zamboni_pos.x += 580.0 * delta
			if state_timer <= 0.0: period += 1; period_clock = period_length(); rink.set_period(period); _enter_faceoff(Vector2.ZERO, "PERIOD %d" % period + (" - THE BLOOD MOON RISES!" if period >= 3 else " - MIDNIGHT"))
	queue_redraw()

func _resolve_faceoff_drop() -> void:
	state = GameState.PLAY; AudioManager.play_sfx("organ_charge", 0.55)
	var winner_team = faceoff_won_by if faceoff_won_by != -1 else (0 if randf() < 0.52 else 1)
	if winner_team == 0:
		var tm = home_skaters[1] if randf() < 0.5 else home_skaters[3]
		puck.launch((tm.global_position - faceoff_pos).normalized(), 460.0, true, 0, false); _set_active_human(tm)
	else:
		var ta = away_skaters[1] if randf() < 0.5 else away_skaters[3]
		puck.launch((ta.global_position - faceoff_pos).normalized(), 440.0, true, 1, false)

func _handle_puck_pickups_and_rules() -> void:
	if puck.carrier != null: return
	for s in get_all_skaters():
		if not s.is_goalie and s.pickup_cooldown <= 0.0 and s.stunned_timer <= 0.0:
			if s.global_position.distance_to(puck.global_position) < 28.0:
				if s.is_human and s.team_id == 0 and puck.pass_in_flight and puck.last_team == 0: add_unstoppable(UNSTOPPABLE["gain_pass"])
				puck.carrier = s; puck.is_shot_on_goal = false
				if s.team_id == 0: _set_active_human(s)
				return

func _check_single_goal_scored() -> void:
	if abs(puck.global_position.y) < 52.0:
		var by = puck.carrier if puck.carrier else puck.shooter
		if puck.global_position.x > 990.0 and puck.global_position.x < 1048.0:
			_log_goal(by, 0)
			home_score += 1; add_unstoppable(UNSTOPPABLE["gain_goal"]); rival_meter = min(1.0, rival_meter + RIVAL["gain_conceded"]); _trigger_goal_celebration("GOAL! %s SCORE!" % home_name, 0)
		elif puck.global_position.x < -990.0 and puck.global_position.x > -1048.0:
			_log_goal(by, 1)
			away_score += 1; _trigger_goal_celebration("GOAL! %s SCORE!" % away_name, 1)

func _log_goal(by: Node2D, team: int) -> void:
	var own = by == null or not is_instance_valid(by) or by.team_id != team
	goal_line = ("OFF A DEFLECTION" if own else "#%s %s" % [by.jersey_num, by.player_name])
	goal_log.append({"team": team, "who": "" if own else by.player_name, "period": period})

func _trigger_goal_celebration(msg: String, scoring_team: int) -> void:
	state = GameState.GOAL_CELEBRATION; state_timer = 3.8; last_scoring_team = scoring_team
	fx.goo(puck.global_position, Vector2(-signf(puck.global_position.x), 0), 14); fx.ring(puck.global_position, Style.BONE, 240.0)
	var data = home_data if scoring_team == 0 else away_data
	fx.bones(46 if scoring_team == 0 else 18, [Color(data["trim"]), Style.lively(data), Style.BONE]); rink.cheer = 1.6 if scoring_team == 0 else 0.5
	slow_motion(0.30, 0.55); cam.add_punch(0.16); AudioManager.play_sfx("crowd_roar" if scoring_team == 0 else "crowd_groan", 1.0)
	goal_flash_alpha = 0.65; banner_text = msg; banner_timer = 0.0; puck.carrier = null; puck.velocity = Vector2.ZERO
	if cam: cam.add_shake(16.0)
	if powerplay_team == scoring_team: powerplay_team = -1; powerplay_clock = 0.0
	AudioManager.play_sfx("goal_horn", 1.0); Settings.buzz(260)

func _end_period() -> void:
	if period < 3:
		state = GameState.ZAMBONI_INTERMISSION; state_timer = 3.8; zamboni_pos = Vector2(-1050, 0)
		banner_timer = 0.0; AudioManager.play_sfx("bell", 0.9); release_controls()
		AudioManager.play_sfx("organ_charge", 0.9)
	else:
		state = GameState.GAME_OVER; banner_timer = 0.0; release_controls(); rink.cheer = 2.0 if home_score > away_score else 0.3
		AudioManager.play_sfx("bell", 1.0); AudioManager.play_sfx("crowd_roar" if home_score > away_score else "crowd_groan", 1.0); AudioManager.play_music("music_menu"); menu.show_results()

func on_crushing_board_hit(hitter: CharacterBody2D, victim: CharacterBody2D) -> void:
	if state != GameState.PLAY: return
	var roll = randf()
	if roll < 0.16:
		state = GameState.FIGHT; state_timer = 2.6; faceoff_pos = Vector2.ZERO
		banner_text = "BITE OR BRAWL! #%s %s vs #%s %s!" % [hitter.jersey_num, hitter.player_name, victim.jersey_num, victim.player_name]; banner_timer = 2.6
		AudioManager.play_sfx("whistle", 0.9)
	elif roll < 0.32:
		state = GameState.PENALTY_CALL; state_timer = 2.2; powerplay_team = victim.team_id; powerplay_clock = 30.0
		faceoff_pos = Vector2(580 if victim.team_id == 0 else -580, -180)
		banner_text = "SENT TO THE CRYPT! POWER PLAY - BOARDING ON #%s %s" % [hitter.jersey_num, hitter.player_name]; banner_timer = 2.2
		AudioManager.play_sfx("whistle", 0.9)

func _find_best_pass_target(sender: CharacterBody2D) -> CharacterBody2D:
	var mates = home_skaters if sender.team_id == 0 else away_skaters
	var best_mate: CharacterBody2D = null; var best_score: float = -999.0
	for m in mates:
		if m != sender and not m.is_goalie:
			var to_m = m.global_position - sender.global_position
			var dist = to_m.length()
			if dist < 760.0:
				var score = sender.facing_dir.dot(to_m.normalized()) * 2.6 - (dist / 520.0)
				if score > best_score: best_score = score; best_mate = m
	return best_mate

func execute_pass(sender: CharacterBody2D) -> void:
	if puck.carrier != sender: return
	var best_mate = _find_best_pass_target(sender)
	var pass_dir = (best_mate.global_position + best_mate.velocity * 0.24 - sender.global_position).normalized() if best_mate else sender.facing_dir
	sender.pickup_cooldown = 0.32
	puck.launch(pass_dir, 590.0 + sender.stat_pas * 45.0, true, sender.team_id, false)
	AudioManager.play_sfx("pass", 0.85)
	if best_mate and sender.team_id == 0: _set_active_human(best_mate)
	Settings.buzz(20)

func execute_shot(shooter: CharacterBody2D, charge_ratio: float, is_one_timer: bool = false) -> void:
	if puck.carrier != shooter and not is_one_timer: return
	var target_x = 990.0 if shooter.team_id == 0 else -990.0
	var corner_y = clamp(shooter.facing_dir.y * 48.0, -42.0, 42.0)
	var spread = (5 - shooter.stat_acc) * 6.0
	var shot_dir = (Vector2(target_x, corner_y + randf_range(-spread, spread)) - puck.global_position).normalized()
	var final_spd = (740.0 + shooter.stat_sht * 78.0) * clamp(charge_ratio, 0.58, 1.0) * (1.28 if is_one_timer else 1.0)
	shooter.pickup_cooldown = 0.35; shooter.is_charging_shot = false; shooter.shot_charge = 0.0; shooter.shoot_anim_timer = 0.26
	var grave = shooter.is_human and shooter.is_unstoppable()
	puck.launch(shot_dir, final_spd * (UNSTOPPABLE["grave_speed"] if grave else 1.0), false, shooter.team_id, true)
	puck.is_one_timer = is_one_timer; puck.is_grave = grave; puck.shooter = shooter
	fx.ice_spray(shooter.global_position + shooter.facing_dir * 22.0 + Vector2(0, 10), shot_dir, 5); cam.add_shake(1.5 + 4.0 * charge_ratio)
	if grave:
		fx.ring(shooter.global_position, Style.LANTERN); cam.add_punch(0.10)
		end_unstoppable(); banner_text = "GRAVE BREAKER!"; banner_timer = 1.1; trigger_hit_feedback(0.06, 12.0)
	if shooter.is_human: add_unstoppable(UNSTOPPABLE["gain_one_timer"] if is_one_timer else UNSTOPPABLE["gain_shot"])
	if shooter.team_id == 0: home_sog += 1
	else: away_sog += 1
	if is_one_timer or charge_ratio > 0.8: trigger_hit_feedback(0.04, 8.5)
	AudioManager.play_sfx("onetimer" if is_one_timer else "slapshot", 1.0); Settings.buzz(65 if is_one_timer else 40)

func _input(event: InputEvent) -> void:
	if state == GameState.MENU or state == GameState.GAME_OVER: return
	if event is InputEventScreenTouch:
		var pos = event.position
		if event.pressed:
			if hud_drawer.pause_rect.has_point(pos): menu.open_pause()
			elif btn_a_rect.has_point(pos): _press(event.index, "a"); _on_button_a_pressed()
			elif btn_b_rect.has_point(pos): _press(event.index, "b"); btn_b_held = true; _on_button_b_pressed()
			elif btn_c_rect.has_point(pos): _press(event.index, "c"); btn_c_held = true; Settings.buzz(15)
			elif btn_u_rect.has_point(pos): _press(event.index, "u"); try_start_unstoppable()
			elif joy_touch_id == -1 and pos.x < hud_drawer.size.x * 0.42 and pos.y > 190.0:
				# the stick appears under the thumb, wherever it lands
				joy_touch_id = event.index; joy_center = Vector2(clampf(pos.x, 110.0, 700.0), clampf(pos.y, 300.0, hud_drawer.size.y - 105.0)); _update_joystick(pos)
		else:  # each finger only lets go of the button it pressed, wherever it is lifted
			if event.index == joy_touch_id: joy_touch_id = -1; joy_center = joy_rest; joy_knob = joy_rest; joy_vector = Vector2.ZERO
			var held = btn_touch.get(event.index, ""); btn_touch.erase(event.index)
			if held == "b": btn_b_held = false; _on_button_b_released()
			elif held == "c": btn_c_held = false
	elif event is InputEventScreenDrag and event.index == joy_touch_id:
		_update_joystick(event.position)
	elif (event is InputEventKey or event is InputEventJoypadButton) and not event.is_echo():
		if event.is_action_pressed("pause_game"): menu.open_pause()
		elif event.is_action_pressed("act_pass"): _on_button_a_pressed()
		elif event.is_action_pressed("act_shoot"): btn_b_held = true; _on_button_b_pressed()
		elif event.is_action_released("act_shoot"): btn_b_held = false; _on_button_b_released()
		elif event.is_action_pressed("act_rage"): btn_c_held = true
		elif event.is_action_released("act_rage"): btn_c_held = false
		elif event.is_action_pressed("act_power"): try_start_unstoppable()

func _press(finger: int, key: String) -> void:
	btn_touch[finger] = key; hud_drawer.pop(key)

func _poll_pad() -> void:  # keyboard and gamepad movement, when no thumb is on the glass
	if joy_touch_id != -1: return
	var v = Input.get_vector("move_left", "move_right", "move_up", "move_down", 0.2)
	if v != Vector2.ZERO: joy_vector = v; pad_moving = true
	elif pad_moving: joy_vector = Vector2.ZERO; pad_moving = false

func _notification(what: int) -> void:
	if not menu: return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST: menu.go_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if state != GameState.MENU and state != GameState.GAME_OVER: menu.open_pause()

func _update_joystick(touch_pos: Vector2) -> void:
	var delta = touch_pos - joy_center; var max_r = 84.0
	if delta.length() > max_r: delta = delta.normalized() * max_r
	joy_knob = joy_center + delta
	joy_vector = (delta / max_r) if delta.length() > 10.0 else Vector2.ZERO

func _on_button_a_pressed() -> void:
	if state == GameState.FACEOFF: _attempt_faceoff_timing_win(); return
	if not active_human: return
	if puck.carrier == active_human: execute_pass(active_human)
	else:
		var nearest = _find_nearest_home_skater(puck.global_position)
		if nearest: _set_active_human(nearest)
		Settings.buzz(20)

func _on_button_b_pressed() -> void:
	if state == GameState.FACEOFF: _attempt_faceoff_timing_win(); return
	if not active_human: return
	if puck.pass_in_flight and puck.last_team == 0 and active_human.global_position.distance_to(puck.global_position) < 105.0:
		puck.global_position = active_human.global_position + active_human.facing_dir * 22.0
		execute_shot(active_human, 1.0, true); banner_text = "BRAAAINS! ONE-TIMER BLAST!"; banner_timer = 1.1; return
	if puck.carrier == active_human: active_human.is_charging_shot = true; active_human.shot_charge = 0.32; Settings.buzz(20)
	else: active_human.start_body_check()

func _attempt_faceoff_timing_win() -> void:
	if faceoff_won_by != -1: return
	if state_timer < 0.62:
		faceoff_won_by = 0; state_timer = 0.05; banner_text = "FACEOFF WON!"; banner_timer = 0.9; Settings.buzz(35)
	else:
		faceoff_won_by = 1; banner_text = "TOO EARLY - FACEOFF LOST"; banner_timer = 0.9

func _on_button_b_released() -> void:
	if active_human and active_human.is_charging_shot:
		if puck.carrier == active_human: execute_shot(active_human, active_human.shot_charge, false)
		else: active_human.is_charging_shot = false

func _find_nearest_home_skater(pos: Vector2) -> CharacterBody2D:
	var best: CharacterBody2D = null; var best_d: float = 999999.0
	for s in home_skaters:
		if not s.is_goalie:
			var d = s.global_position.distance_to(pos)
			if d < best_d: best_d = d; best = s
	return best

func is_closest_ai_chaser(skater: CharacterBody2D) -> bool:
	var team_list = home_skaters if skater.team_id == 0 else away_skaters
	var my_d = skater.global_position.distance_to(puck.global_position)
	for s in team_list:
		if s != skater and not s.is_goalie and not s.is_human:
			if s.global_position.distance_to(puck.global_position) < my_d - 8.0: return false
	return true

func get_all_skaters() -> Array:
	return home_skaters + away_skaters

func _build_hud() -> void:
	hud_layer = CanvasLayer.new(); add_child(hud_layer)
	hud_drawer = Control.new(); hud_drawer.set_script(load("res://Scripts/Hud.gd")); hud_drawer.game_mgr = self; hud_layer.add_child(hud_drawer)

# Only the moving marks on the ice are drawn here; the rink itself lives in Rink.gd.
func _draw() -> void:
	var t_now = Time.get_ticks_msec() * 0.001
	if is_unstoppable_active():
		for i in range(unstoppable_trail.size()):
			var k = 1.0 - float(i) / unstoppable_trail.size()
			draw_circle(unstoppable_trail[i] + Vector2(0, 2), 9.0 + 14.0 * k, Color(1.0, 0.42, 0.05, 0.30 * k))
	if state == GameState.GOAL_CELEBRATION:
		var lx = 1068.0 if last_scoring_team == 0 else -1068.0; var pulse = absf(sin(state_timer * 7.0))
		draw_circle(Vector2(lx, 0), 60.0 + pulse * 40.0, Color(1.0, 0.16, 0.10, 0.16 * pulse)); draw_circle(Vector2(lx, 0), 24.0, Color(1.0, 0.2, 0.12, 0.55 + 0.35 * pulse)); draw_circle(Vector2(lx, 0), 11.0, Color(1.0, 0.72, 0.6))
	if state == GameState.PLAY and pass_target_mate and is_instance_valid(pass_target_mate):
		draw_set_transform(pass_target_mate.global_position + Vector2(0, 17), 0.0, Vector2(1.0, 0.56))
		for i in range(6): draw_arc(Vector2.ZERO, 31.0, i * TAU / 6.0 + t_now * 1.6, i * TAU / 6.0 + t_now * 1.6 + 0.62, 6, Style.TOXIC, 5.0)
		draw_set_transform(Vector2.ZERO)
	if puck.carrier and is_instance_valid(puck.carrier) and state == GameState.PLAY:
		var ap = puck.carrier.global_position + Vector2(0, -56.0 + 4.0 * sin(t_now * 6.0))
		draw_colored_polygon(PackedVector2Array([ap + Vector2(-14, -16), ap + Vector2(14, -16), ap + Vector2(0, 2)]), Style.INK)
		draw_colored_polygon(PackedVector2Array([ap + Vector2(-9.5, -13.5), ap + Vector2(9.5, -13.5), ap + Vector2(0, -2)]), Style.LANTERN if puck.carrier.team_id == 0 else Color(0.95, 0.25, 0.22))
	if state == GameState.FACEOFF:
		var k = clampf(state_timer / 1.65, 0.0, 1.0); var go = state_timer < 0.62; var col = Style.TOXIC if go else Style.LANTERN
		draw_arc(faceoff_pos, 36.0, 0, TAU, 40, Color(Style.INK, 0.6), 12.0); draw_arc(faceoff_pos, 36.0, 0, TAU, 40, Color(Style.TOXIC, 0.55), 5.0)
		draw_arc(faceoff_pos, 16.0 + k * 92.0, 0, TAU, 48, Color(Style.INK, 0.5), 10.0); draw_arc(faceoff_pos, 16.0 + k * 92.0, 0, TAU, 48, col, 6.0)
	if state == GameState.ZAMBONI_INTERMISSION: _draw_hearse(zamboni_pos, t_now)

func _draw_hearse(p: Vector2, t: float) -> void:
	draw_rect(Rect2(-1100, p.y - 46, maxf(0.0, p.x + 1030.0), 92), Color(0.75, 0.95, 0.95, 0.16))  # fresh wet stripe
	draw_set_transform(p + Vector2(0, sin(t * 22.0) * 0.8)); draw_rect(Rect2(-84, -32, 172, 78), Color(0, 0.03, 0.04, 0.35))
	draw_rect(Rect2(-90, -42, 168, 80), Color(0.05, 0.06, 0.07)); draw_rect(Rect2(-86, -38, 160, 72), Color(0.13, 0.14, 0.16))
	draw_rect(Rect2(-78, -30, 96, 56), Color(0.28, 0.17, 0.10)); draw_rect(Rect2(-72, -25, 84, 46), Color(0.44, 0.28, 0.16)); draw_line(Vector2(-54, -2), Vector2(-6, -2), Color(0.80, 0.66, 0.34), 5.0); draw_line(Vector2(-38, -16), Vector2(-38, 12), Color(0.80, 0.66, 0.34), 5.0)
	draw_rect(Rect2(26, -30, 30, 56), Color(0.45, 0.62, 0.66)); draw_rect(Rect2(26, -30, 30, 14), Color(0.70, 0.84, 0.84))
	for s in [-1.0, 1.0]:
		draw_circle(Vector2(78, s * 25 - 2), 8.0, Color(1.0, 0.86, 0.5)); draw_colored_polygon(PackedVector2Array([Vector2(82, s * 25 - 8), Vector2(260, s * 50 - 50), Vector2(260, s * 50 + 40), Vector2(82, s * 25 + 4)]), Color(1.0, 0.86, 0.5, 0.11))
	draw_set_transform(Vector2.ZERO)
