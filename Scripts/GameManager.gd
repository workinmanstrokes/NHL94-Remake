extends Node2D

enum GameState { FACEOFF, PLAY, GOAL_CELEBRATION, PENALTY_CALL, FIGHT, ZAMBONI_INTERMISSION, GAME_OVER }
var state: GameState = GameState.FACEOFF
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
var auto_switch_cd: float = 0.0; var ice_sprays: Array = []; var skate_scratches: Array = []
const HOME_TEAM_KEY: String = "OOZ"  # change to MCD, DDW, BRN, NYV, FLR, PNG or SCB to play as another team
var home_data: Dictionary = {}; var away_data: Dictionary = {}
var home_abbr: String = "HOM"; var away_abbr: String = "AWY"; var home_name: String = "HOME"; var away_name: String = "AWAY"
var rage_meter: float = 1.0; var gore_bits: Array = []; var frozen_bones: Array = []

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
var smash_text: String = ""; var smash_timer: float = 0.0; var smash_pos: Vector2 = Vector2.ZERO
var splats: Array = []; var tombstones: Array = []; var btn_touch: Dictionary = {}
var unstoppable_meter: float = 0.0; var unstoppable_timer: float = 0.0
var unstoppable_hit: Dictionary = {}; var unstoppable_trail: Array = []; var unstoppable_trail_cd: float = 0.0
var unstoppable_burst: float = 0.0; var unstoppable_burst_pos: Vector2 = Vector2.ZERO; var unstoppable_warned: bool = false
var btn_u_rect: Rect2 = Rect2(1482, 490, 124, 124)

var joy_center: Vector2 = Vector2(155, 715); var joy_knob: Vector2 = Vector2(155, 715)
var joy_touch_id: int = -1; var joy_vector: Vector2 = Vector2.ZERO

var btn_a_rect: Rect2 = Rect2(1490, 665, 138, 138)
var btn_c_rect: Rect2 = Rect2(1695, 645, 152, 152)
var btn_b_rect: Rect2 = Rect2(1660, 465, 146, 146)

var btn_b_held: bool = false; var btn_c_held: bool = false
var hud_layer: CanvasLayer; var hud_drawer: Control

func _ready() -> void:
	for i in range(55):
		skate_scratches.append({"p1": Vector2(randf_range(-940, 940), randf_range(-380, 380)), "dir": Vector2.from_angle(randf_range(0, TAU)) * randf_range(22, 55)})
	for i in range(20):
		frozen_bones.append({"p": Vector2(randf_range(-1000, 1000), randf_range(-390, 390)), "ang": randf_range(0, TAU), "skull": i % 4 == 0})
	for i in range(26):
		tombstones.append({"p": Vector2(randf_range(-1450, 1450), (-545.0 if i % 2 == 0 else 545.0) + randf_range(-25, 45)) if i < 14 else Vector2((-1.0 if i % 2 == 0 else 1.0) * randf_range(1190, 1420), randf_range(-420, 420)), "h": randf_range(34, 54)})
	_build_rink_collision()
	y_sort_layer = Node2D.new(); y_sort_layer.y_sort_enabled = true; add_child(y_sort_layer)
	_spawn_puck_and_teams()
	cam = Camera2D.new(); cam.set_script(load("res://Scripts/OverheadCamera.gd")); cam.game_mgr = self; add_child(cam)
	_build_hud()
	_enter_faceoff(Vector2.ZERO, "TAP [WIN] WHEN GREEN RING HITS THE DOT!")

func _build_rink_collision() -> void:
	var boards = StaticBody2D.new(); boards.collision_layer = 1; boards.add_to_group("Boards"); add_child(boards)
	for r in [Rect2(-1140, -480, 2280, 40), Rect2(-1140, 440, 2280, 40), Rect2(-1140, -480, 40, 960), Rect2(1100, -480, 40, 960)]:
		var c = CollisionShape2D.new(); var s = RectangleShape2D.new(); s.size = r.size; c.shape = s; c.position = r.position + r.size * 0.5; boards.add_child(c)
	var posts = StaticBody2D.new(); posts.collision_layer = 1; posts.add_to_group("GoalPosts"); add_child(posts)
	for gp in [Vector2(-990, -54), Vector2(-990, 54), Vector2(990, -54), Vector2(990, 54)]:
		var pc = CollisionShape2D.new(); var ps = CircleShape2D.new(); ps.radius = 6.5; pc.shape = ps; pc.position = gp; posts.add_child(pc)

func _spawn_puck_and_teams() -> void:
	puck = CharacterBody2D.new(); puck.set_script(load("res://Scripts/Puck.gd"))
	var pc = CollisionShape2D.new(); var ps = CircleShape2D.new(); ps.radius = 6.0; pc.shape = ps; puck.add_child(pc); y_sort_layer.add_child(puck)
	var roster_file = FileAccess.open("res://Data/rosters.json", FileAccess.READ)
	var r_json = JSON.parse_string(roster_file.get_as_text())
	var teams: Dictionary = r_json["teams"]
	var keys: Array = teams.keys()
	var home_key: String = HOME_TEAM_KEY if teams.has(HOME_TEAM_KEY) else keys[0]
	var others: Array = keys.filter(func(k): return k != home_key)
	var away_key: String = others[randi() % others.size()]
	home_data = teams[home_key]; away_data = teams[away_key]
	home_abbr = home_data["abbr"]; away_abbr = away_data["abbr"]; home_name = home_data["name"]; away_name = away_data["name"]
	var h_skin = Color(home_data.get("skin", "#7fae6a")); var a_skin = Color(away_data.get("skin", "#7fae6a"))
	for p in home_data["players"]: home_skaters.append(_create_skater(p, 0, Color(home_data["primary"]), Color(home_data["secondary"]), Color(home_data["trim"]), h_skin))
	for p in away_data["players"]: away_skaters.append(_create_skater(p, 1, Color(away_data["primary"]), Color(away_data["secondary"]), Color(away_data["trim"]), a_skin))
	_set_active_human(home_skaters[0])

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
	if ice_sprays.size() > 24: return
	ice_sprays.append({"pos": pos + Vector2(randf_range(-6, 6), randf_range(-6, 6)), "vel": dir * randf_range(35, 95), "life": 0.28})

func spawn_gore(pos: Vector2, dir: Vector2, limb: bool, skin: Color) -> void:
	for i in range(6 if limb else 4):
		if gore_bits.size() > 48: break
		gore_bits.append({"pos": pos + Vector2(randf_range(-5, 5), randf_range(-8, 4)), "vel": dir.rotated(randf_range(-0.9, 0.9)) * randf_range(60, 190), "life": randf_range(0.5, 1.0), "limb": false, "r": randf_range(2.0, 4.2)})
	if limb: gore_bits.append({"pos": pos, "vel": dir.rotated(randf_range(-0.5, 0.5)) * 210.0, "life": 1.6, "limb": true, "r": 5.0, "skin": skin})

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
	AudioManager.play_sfx("rival_start", 1.0); Input.vibrate_handheld(90)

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
	unstoppable_burst = 1.0; unstoppable_burst_pos = rival.global_position
	AudioManager.play_sfx("board_crack", 1.0); trigger_hit_feedback(0.08, 14.0); Input.vibrate_handheld(150)

func on_unstoppable_smash(pos: Vector2) -> void:
	unstoppable_timer += UNSTOPPABLE["smash_bonus"]; rival_meter = min(1.0, rival_meter + RIVAL["gain_hit"])
	var n = unstoppable_hit.size(); smash_pos = pos; smash_timer = 0.9
	smash_text = "SMASH!" if n == 1 else ("SMASH x%d" % n if n < 5 else "TOTAL CARNAGE!")

func blink_on(t: float) -> bool:
	return t > UNSTOPPABLE["warn_time"] or fmod(t, 0.4) > 0.2

func unstoppable_blink_on() -> bool:
	# 2.5 blinks a second, and only in the closing moments
	return blink_on(unstoppable_timer)

func add_unstoppable(amount: float) -> void:
	if unstoppable_timer > 0.0 or unstoppable_meter >= 1.0: return
	unstoppable_meter = min(1.0, unstoppable_meter + amount)
	if unstoppable_meter > 0.999:
		unstoppable_meter = 1.0; Input.vibrate_handheld(45)
		if banner_timer <= 0.0: banner_text = "UNSTOPPABLE READY!"; banner_timer = 1.2

func try_start_unstoppable() -> bool:
	if state != GameState.PLAY or unstoppable_meter < 1.0 or unstoppable_timer > 0.0 or not active_human: return false
	unstoppable_meter = 0.0; unstoppable_timer = UNSTOPPABLE["duration"]
	unstoppable_hit.clear(); unstoppable_trail.clear(); unstoppable_warned = false
	unstoppable_burst = 1.0; unstoppable_burst_pos = active_human.global_position
	banner_text = "#%s %s IS UNSTOPPABLE!" % [active_human.jersey_num, active_human.player_name]; banner_timer = 1.3
	AudioManager.play_sfx("unstoppable_start", 1.0); Input.vibrate_handheld(120)
	if cam: cam.add_shake(7.0)
	return true

# Every way the power-up can finish comes through here.
func end_unstoppable() -> void:
	if unstoppable_timer > 0.0 and state == GameState.PLAY: AudioManager.play_sfx("unstoppable_end", 0.7)
	unstoppable_timer = 0.0; unstoppable_hit.clear(); unstoppable_trail.clear(); unstoppable_warned = false

func _update_unstoppable(delta: float) -> void:
	if smash_timer > 0.0: smash_timer -= delta; smash_pos.y -= 45.0 * delta
	if unstoppable_burst > 0.0: unstoppable_burst = max(0.0, unstoppable_burst - delta * 2.6)
	if unstoppable_timer <= 0.0: return
	if state != GameState.PLAY or unstoppable_timer <= delta: end_unstoppable(); return
	unstoppable_timer -= delta
	if unstoppable_timer <= UNSTOPPABLE["warn_time"] and not unstoppable_warned:
		unstoppable_warned = true; AudioManager.play_sfx("unstoppable_warn", 0.6)
	unstoppable_trail_cd -= delta
	if unstoppable_trail_cd <= 0.0 and active_human:
		unstoppable_trail_cd = 0.035; unstoppable_trail.push_front(active_human.global_position)
		if unstoppable_trail.size() > 9: unstoppable_trail.pop_back()

func _txt_on(c: Color) -> Color:
	return Color(0.06, 0.07, 0.10) if c.get_luminance() > 0.5 else Color.WHITE

func _enter_faceoff(pos: Vector2, msg: String) -> void:
	state = GameState.FACEOFF; state_timer = 1.65; faceoff_pos = pos; faceoff_won_by = -1
	banner_text = msg; banner_timer = 1.65; puck.carrier = null; puck.velocity = Vector2.ZERO; puck.global_position = pos
	AudioManager.play_sfx("whistle", 0.78)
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
	for i in range(ice_sprays.size() - 1, -1, -1):
		ice_sprays[i]["pos"] += ice_sprays[i]["vel"] * delta; ice_sprays[i]["life"] -= delta
		if ice_sprays[i]["life"] <= 0.0: ice_sprays.remove_at(i)
	for i in range(gore_bits.size() - 1, -1, -1):
		var g = gore_bits[i]
		g["pos"] += g["vel"] * delta; g["vel"] = g["vel"].move_toward(Vector2.ZERO, 260.0 * delta); g["life"] -= delta
		if g["life"] <= 0.0:
			if not g["limb"] and splats.size() < 40: splats.append({"pos": g["pos"], "r": g["r"] * 1.7, "life": 9.0})
			gore_bits.remove_at(i)
	for i in range(splats.size() - 1, -1, -1):
		splats[i]["life"] -= delta
		if splats[i]["life"] <= 0.0: splats.remove_at(i)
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
			if state_timer <= 0.0: _enter_faceoff(Vector2.ZERO, "CENTER ICE FACEOFF - TAP [WIN] ON GREEN!")
		GameState.PENALTY_CALL, GameState.FIGHT:
			state_timer -= delta
			if state_timer <= 0.0: _enter_faceoff(faceoff_pos, "POWER PLAY FACEOFF!")
		GameState.ZAMBONI_INTERMISSION:
			state_timer -= delta; zamboni_pos.x += 580.0 * delta
			if state_timer <= 0.0: period += 1; period_clock = 120.0; _enter_faceoff(Vector2.ZERO, "PERIOD %d FACEOFF!" % period + (" - THE FULL MOON RISES!" if period >= 3 else ""))
	queue_redraw()
	if hud_drawer: hud_drawer.queue_redraw()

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
		if puck.global_position.x > 990.0 and puck.global_position.x < 1048.0:
			home_score += 1; add_unstoppable(UNSTOPPABLE["gain_goal"]); rival_meter = min(1.0, rival_meter + RIVAL["gain_conceded"]); _trigger_goal_celebration("GOAL! %s SCORE!" % home_name, 0)
		elif puck.global_position.x < -990.0 and puck.global_position.x > -1048.0:
			away_score += 1; _trigger_goal_celebration("GOAL! %s SCORE!" % away_name, 1)

func _trigger_goal_celebration(msg: String, scoring_team: int) -> void:
	state = GameState.GOAL_CELEBRATION; state_timer = 3.8; last_scoring_team = scoring_team
	for i in range(4): spawn_gore(puck.global_position, Vector2.from_angle(randf_range(0, TAU)), false, Color.WHITE)
	goal_flash_alpha = 0.65; banner_text = msg; banner_timer = 3.8; puck.carrier = null; puck.velocity = Vector2.ZERO
	if cam: cam.add_shake(16.0)
	if powerplay_team == scoring_team: powerplay_team = -1; powerplay_clock = 0.0
	AudioManager.play_sfx("goal_horn", 1.0); Input.vibrate_handheld(260)

func _end_period() -> void:
	if period < 3:
		state = GameState.ZAMBONI_INTERMISSION; state_timer = 3.8; zamboni_pos = Vector2(-1050, 0)
		banner_text = "END OF PERIOD %d - THE HEARSE-BONI RESURFACES THE ICE" % period; banner_timer = 3.8
		AudioManager.play_sfx("organ_charge", 0.9)
	else:
		state = GameState.GAME_OVER; banner_text = "FINAL: %s %d - %d %s (TAP TO PLAY AGAIN)" % [home_abbr, home_score, away_score, away_abbr]; banner_timer = 999.0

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
	Input.vibrate_handheld(20)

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
	puck.is_one_timer = is_one_timer; puck.is_grave = grave
	if grave:
		unstoppable_burst = 1.0; unstoppable_burst_pos = shooter.global_position
		end_unstoppable(); banner_text = "GRAVE BREAKER!"; banner_timer = 1.1; trigger_hit_feedback(0.06, 12.0)
	if shooter.is_human: add_unstoppable(UNSTOPPABLE["gain_one_timer"] if is_one_timer else UNSTOPPABLE["gain_shot"])
	if shooter.team_id == 0: home_sog += 1
	else: away_sog += 1
	if is_one_timer or charge_ratio > 0.8: trigger_hit_feedback(0.04, 8.5)
	AudioManager.play_sfx("onetimer" if is_one_timer else "slapshot", 1.0); Input.vibrate_handheld(65 if is_one_timer else 40)

func _input(event: InputEvent) -> void:
	if state == GameState.GAME_OVER and event is InputEventScreenTouch and event.pressed:
		home_score = 0; away_score = 0; home_sog = 0; away_sog = 0; period = 1; period_clock = 120.0
		end_unstoppable(); unstoppable_meter = 0.0; end_rival(); rival_meter = 0.0; splats.clear()
		_enter_faceoff(Vector2.ZERO, "NEW GAME FACEOFF!"); return
	if event is InputEventScreenTouch:
		var pos = event.position
		if event.pressed:
			if pos.distance_to(joy_center) < 195.0: joy_touch_id = event.index; _update_joystick(pos)
			elif btn_a_rect.has_point(pos): _on_button_a_pressed()
			elif btn_b_rect.has_point(pos): btn_touch[event.index] = "b"; btn_b_held = true; _on_button_b_pressed()
			elif btn_c_rect.has_point(pos): btn_touch[event.index] = "c"; btn_c_held = true; Input.vibrate_handheld(15)
			elif btn_u_rect.has_point(pos): try_start_unstoppable()
		else:  # each finger only lets go of the button it pressed, wherever it is lifted
			if event.index == joy_touch_id: joy_touch_id = -1; joy_knob = joy_center; joy_vector = Vector2.ZERO
			var held = btn_touch.get(event.index, ""); btn_touch.erase(event.index)
			if held == "b": btn_b_held = false; _on_button_b_released()
			elif held == "c": btn_c_held = false
	elif event is InputEventScreenDrag and event.index == joy_touch_id:
		_update_joystick(event.position)

func _update_joystick(touch_pos: Vector2) -> void:
	var delta = touch_pos - joy_center; var max_r = 82.0
	if delta.length() > max_r: delta = delta.normalized() * max_r
	joy_knob = joy_center + delta
	joy_vector = (delta / max_r) if delta.length() > 12.0 else Vector2.ZERO

func _on_button_a_pressed() -> void:
	if state == GameState.FACEOFF: _attempt_faceoff_timing_win(); return
	if not active_human: return
	if puck.carrier == active_human: execute_pass(active_human)
	else:
		var nearest = _find_nearest_home_skater(puck.global_position)
		if nearest: _set_active_human(nearest)
		Input.vibrate_handheld(20)

func _on_button_b_pressed() -> void:
	if state == GameState.FACEOFF: _attempt_faceoff_timing_win(); return
	if not active_human: return
	if puck.pass_in_flight and puck.last_team == 0 and active_human.global_position.distance_to(puck.global_position) < 105.0:
		puck.global_position = active_human.global_position + active_human.facing_dir * 22.0
		execute_shot(active_human, 1.0, true); banner_text = "BRAAAINS! ONE-TIMER BLAST!"; banner_timer = 1.1; return
	if puck.carrier == active_human: active_human.is_charging_shot = true; active_human.shot_charge = 0.32; Input.vibrate_handheld(20)
	else: active_human.start_body_check()

func _attempt_faceoff_timing_win() -> void:
	if faceoff_won_by != -1: return
	if state_timer < 0.62:
		faceoff_won_by = 0; state_timer = 0.05; banner_text = "FACEOFF WON CLEANLY!"; banner_timer = 0.9; Input.vibrate_handheld(35)
	else:
		faceoff_won_by = 1; banner_text = "JUMPED EARLY - FACEOFF LOST!"; banner_timer = 0.9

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
	hud_drawer = Control.new(); hud_drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE; hud_drawer.draw.connect(_draw_hud); hud_layer.add_child(hud_drawer)

func _draw() -> void:
	var font = ThemeDB.fallback_font
	var t_now = Time.get_ticks_msec() * 0.001
	draw_rect(Rect2(-1600, -760, 3200, 1520), Color(0.035, 0.06, 0.05), true)
	for ts in tombstones:
		var tp: Vector2 = ts["p"]; var th: float = ts["h"]
		draw_circle(tp + Vector2(0, -th), 17.0, Color(0.20, 0.26, 0.24)); draw_rect(Rect2(tp.x - 17, tp.y - th, 34, th), Color(0.20, 0.26, 0.24), true)
		draw_line(tp + Vector2(0, -th - 7), tp + Vector2(0, -th + 14), Color(0.09, 0.13, 0.12), 4.0); draw_line(tp + Vector2(-8, -th), tp + Vector2(8, -th), Color(0.09, 0.13, 0.12), 4.0)
	draw_rect(Rect2(-1100, -440, 2200, 880), Color(0.42, 0.57, 0.50), true)
	for b in frozen_bones:
		var bp: Vector2 = b["p"]; var bcol = Color(0.72, 0.84, 0.76, 0.22)
		if b["skull"]:
			draw_circle(bp, 10.0, bcol); draw_rect(Rect2(bp.x - 6, bp.y + 6, 12, 8), bcol, true)
			draw_circle(bp + Vector2(-4, -1), 2.6, Color(0.25, 0.4, 0.34, 0.45)); draw_circle(bp + Vector2(4, -1), 2.6, Color(0.25, 0.4, 0.34, 0.45))
		else:
			var bd = Vector2.from_angle(b["ang"]) * 15.0
			draw_line(bp - bd, bp + bd, bcol, 3.0); draw_circle(bp - bd, 3.6, bcol); draw_circle(bp + bd, 3.6, bcol)
	for sc in skate_scratches: draw_line(sc["p1"], sc["p1"] + sc["dir"], Color(0.62, 0.78, 0.70, 0.45), 1.6)
	for sl in splats: draw_circle(sl["pos"], sl["r"], Color(0.16, 0.42, 0.08, clampf(sl["life"] / 3.0, 0.0, 0.75)))
	if is_unstoppable_active():
		for i in range(unstoppable_trail.size()):
			var k = 1.0 - float(i) / unstoppable_trail.size()
			draw_circle(unstoppable_trail[i] + Vector2(0, 2), 7.0 + 11.0 * k, Color(1.0, 0.42, 0.05, 0.34 * k))
	if unstoppable_burst > 0.0:
		draw_arc(unstoppable_burst_pos, 24.0 + (1.0 - unstoppable_burst) * 130.0, 0, TAU, 40, Color(1.0, 0.55, 0.08, unstoppable_burst * 0.9), 3.0 + 9.0 * unstoppable_burst)
	for sp in ice_sprays: draw_circle(sp["pos"], 3.2, Color(1.0, 1.0, 1.0, sp["life"] * 2.5))
	for g in gore_bits:
		if g["limb"]: draw_rect(Rect2(g["pos"] + Vector2(-5, -2), Vector2(10, 4)), g["skin"], true)
		else: draw_circle(g["pos"], g["r"], Color(0.35, 0.80, 0.20, clamp(g["life"] * 1.6, 0.0, 0.85)))
	for i in range(7):
		var fp = Vector2(sin(t_now * 0.12 + i * 1.9) * 780.0, cos(t_now * 0.09 + i * 2.7) * 300.0)
		draw_circle(fp, 190.0 + 30.0 * sin(t_now * 0.3 + i), Color(0.75, 1.0, 0.85, 0.055))
	draw_line(Vector2(-990, -440), Vector2(-990, 440), Color(0.82, 0.15, 0.15, 0.75), 4.0)
	draw_line(Vector2(990, -440), Vector2(990, 440), Color(0.82, 0.15, 0.15, 0.75), 4.0)
	draw_line(Vector2(-330, -440), Vector2(-330, 440), Color(0.12, 0.38, 0.86, 0.82), 11.0)
	draw_line(Vector2(330, -440), Vector2(330, 440), Color(0.12, 0.38, 0.86, 0.82), 11.0)
	draw_line(Vector2(0, -440), Vector2(0, 440), Color(0.84, 0.12, 0.14, 0.82), 10.0)
	draw_dashed_line(Vector2(0, -440), Vector2(0, 440), Color(0.92, 0.96, 1.0, 0.9), 6.0, 18.0)
	draw_circle(Vector2.ZERO, 118.0, Color(0.30, 0.85, 0.40, 0.20))
	draw_arc(Vector2.ZERO, 118.0, 0, TAU, 48, Color(0.12, 0.38, 0.86, 0.85), 5.0)
	draw_rect(Rect2(-46, -28, 92, 56), Color(0.05, 0.16, 0.10, 0.88), true)
	draw_rect(Rect2(-46, -28, 92, 56), Color(0.35, 0.90, 0.40), false, 3.0)
	draw_circle(Vector2(0, -8), 12.0, Color(0.90, 0.95, 0.85)); draw_rect(Rect2(-7, 0, 14, 8), Color(0.90, 0.95, 0.85), true)
	draw_circle(Vector2(-4.5, -9), 3.2, Color(0.05, 0.16, 0.10)); draw_circle(Vector2(4.5, -9), 3.2, Color(0.05, 0.16, 0.10))
	draw_string(font, Vector2(-44, 22), "ZHL", HORIZONTAL_ALIGNMENT_CENTER, 88, 14, Color(0.55, 1.0, 0.5))
	for dot in [Vector2(-640, -200), Vector2(-640, 200), Vector2(640, -200), Vector2(640, 200)]:
		draw_arc(dot, 92.0, 0, TAU, 36, Color(0.84, 0.12, 0.14, 0.72), 3.5); draw_circle(dot, 8.0, Color(0.84, 0.12, 0.14))
	_draw_pro_goal_net(Vector2(-990, 0), -1.0); _draw_pro_goal_net(Vector2(990, 0), 1.0)
	if state == GameState.GOAL_CELEBRATION:
		var lamp_x = 1068.0 if last_scoring_team == 0 else -1068.0
		var pulse = abs(sin(state_timer * 14.0))
		draw_circle(Vector2(lamp_x, 0), 26.0 + pulse * 18.0, Color(1.0, 0.1, 0.1, 0.55 * pulse)); draw_circle(Vector2(lamp_x, 0), 10.0, Color(1.0, 0.25, 0.2))
	if state == GameState.PLAY and pass_target_mate and is_instance_valid(pass_target_mate):
		draw_arc(pass_target_mate.global_position + Vector2(0, 10), 22.0, 0, TAU, 20, Color(0.15, 0.95, 0.35, 0.88), 2.8)
	if puck.carrier and is_instance_valid(puck.carrier) and state == GameState.PLAY:
		var ap = puck.carrier.global_position + Vector2(0, -58.0 + 5.0 * sin(t_now * 6.0))
		var acol = Color(1.0, 0.90, 0.20) if puck.carrier.team_id == 0 else Color(1.0, 0.30, 0.25)
		draw_colored_polygon(PackedVector2Array([ap + Vector2(-14, -16), ap + Vector2(14, -16), ap + Vector2(0, 2)]), Color(0.03, 0.05, 0.04))
		draw_colored_polygon(PackedVector2Array([ap + Vector2(-10, -14), ap + Vector2(10, -14), ap + Vector2(0, -2)]), acol)
	if smash_timer > 0.0:
		var sz = 34 if smash_text.length() < 12 else 44
		draw_string_outline(font, smash_pos + Vector2(-200, -88), smash_text, HORIZONTAL_ALIGNMENT_CENTER, 400, sz, 10, Color(0.15, 0.03, 0.0, clampf(smash_timer * 2.5, 0.0, 1.0)))
		draw_string(font, smash_pos + Vector2(-200, -88), smash_text, HORIZONTAL_ALIGNMENT_CENTER, 400, sz, Color(1.0, 0.82, 0.20, clampf(smash_timer * 2.5, 0.0, 1.0)))
	if state == GameState.FACEOFF:
		var ring_r = clamp((state_timer / 1.65) * 85.0, 8.0, 85.0)
		var ring_col = Color(0.15, 0.95, 0.35, 0.95) if state_timer < 0.62 else Color(1.0, 0.85, 0.15, 0.85)
		draw_arc(faceoff_pos, ring_r, 0, TAU, 28, ring_col, 4.0)
	draw_rect(Rect2(-1100, -440, 2200, 880), Color(0.95, 0.80, 0.15), false, 8.0)
	draw_rect(Rect2(-1112, -452, 2224, 904), Color(0.95, 0.96, 0.98), false, 14.0)
	draw_rect(Rect2(-1120, -460, 2240, 920), Color(0.85, 0.14, 0.14), false, 5.0)
	for gx in range(-1000, 1050, 200):
		draw_line(Vector2(gx, -444), Vector2(gx, -468), Color(0.7, 0.85, 0.95, 0.65), 3.0)
		draw_line(Vector2(gx, 444), Vector2(gx, 468), Color(0.7, 0.85, 0.95, 0.65), 3.0)
	if state == GameState.ZAMBONI_INTERMISSION:
		draw_rect(Rect2(zamboni_pos.x - 70, zamboni_pos.y - 32, 140, 64), Color(0.07, 0.07, 0.09), true)
		draw_rect(Rect2(zamboni_pos.x + 22, zamboni_pos.y - 26, 40, 52), Color(0.22, 0.25, 0.30), true)
		draw_rect(Rect2(zamboni_pos.x - 62, zamboni_pos.y - 22, 74, 44), Color(0.45, 0.30, 0.18), true)
		draw_rect(Rect2(zamboni_pos.x - 62, zamboni_pos.y - 22, 74, 44), Color(0.75, 0.62, 0.30), false, 3.0)
		draw_circle(Vector2(zamboni_pos.x + 70, zamboni_pos.y), 9.0, Color(0.5, 1.0, 0.5, 0.8))

func _draw_pro_goal_net(post_center: Vector2, dir_sign: float) -> void:
	draw_circle(post_center, 54.0, Color(0.06, 0.26, 0.14, 0.80))
	draw_arc(post_center, 54.0, -PI*0.5 if dir_sign < 0 else PI*0.5, PI*0.5 if dir_sign < 0 else PI*1.5, 24, Color(0.84, 0.12, 0.14, 0.85), 3.0)
	var p_top = post_center + Vector2(0, -54); var p_bot = post_center + Vector2(0, 54)
	var b_top = post_center + Vector2(dir_sign * 46.0, -42); var b_bot = post_center + Vector2(dir_sign * 46.0, 42)
	draw_colored_polygon(PackedVector2Array([p_top, b_top, b_bot, p_bot]), Color(0.05, 0.13, 0.08, 0.85))
	for m in range(1, 6):
		var t = float(m) / 6.0
		draw_line(p_top.lerp(p_bot, t), b_top.lerp(b_bot, t), Color(0.65, 0.7, 0.75, 0.7), 1.5)
		draw_line(p_top.lerp(b_top, t), p_bot.lerp(b_bot, t), Color(0.65, 0.7, 0.75, 0.7), 1.5)
	draw_polyline(PackedVector2Array([p_top, b_top, b_bot, p_bot]), Color(0.86, 0.12, 0.14), 5.0)
	draw_circle(p_top, 5.5, Color(0.9, 0.15, 0.15)); draw_circle(p_bot, 5.5, Color(0.9, 0.15, 0.15))

func _draw_hud() -> void:
	var font = ThemeDB.fallback_font
	var hc = Color(home_data["primary"]); var ac = Color(away_data["primary"])
	var vs = hud_drawer.size
	_draw_vignette(vs)
	if period >= 3: hud_drawer.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.55, 0.0, 0.08, 0.10), true)
	if goal_flash_alpha > 0.01:
		hud_drawer.draw_rect(Rect2(Vector2.ZERO, vs), Color(1.0, 0.2, 0.2, goal_flash_alpha * 0.45), true)
	hud_drawer.draw_rect(Rect2(490, 14, 940, 82), Color(0.05, 0.07, 0.12, 0.84), true)
	hud_drawer.draw_rect(Rect2(494, 18, 250, 74), Color(hc, 0.9), true)
	hud_drawer.draw_rect(Rect2(1176, 18, 250, 74), Color(ac, 0.9), true)
	hud_drawer.draw_rect(Rect2(490, 14, 940, 82), Color(0.95, 0.82, 0.2, 0.9), false, 3.0)
	hud_drawer.draw_string(font, Vector2(505, 58), "%s  %d" % [home_abbr, home_score], HORIZONTAL_ALIGNMENT_CENTER, 230, 36, _txt_on(hc))
	hud_drawer.draw_string(font, Vector2(1185, 58), "%d  %s" % [away_score, away_abbr], HORIZONTAL_ALIGNMENT_CENTER, 230, 36, _txt_on(ac))
	hud_drawer.draw_string(font, Vector2(750, 52), "P%d   %02d:%02d" % [period, int(period_clock) / 60, int(period_clock) % 60], HORIZONTAL_ALIGNMENT_CENTER, 420, 32, Color(1.0, 0.94, 0.25))
	var sub_str = "SHOTS ON GOAL:  %d  -  %d" % [home_sog, away_sog]
	if powerplay_team != -1: sub_str = "POWER PLAY (%s): %02ds  |  SHOTS: %d-%d" % [home_abbr if powerplay_team == 0 else away_abbr, int(powerplay_clock), home_sog, away_sog]
	hud_drawer.draw_string(font, Vector2(750, 84), sub_str, HORIZONTAL_ALIGNMENT_CENTER, 420, 20, Color(0.82, 0.94, 1.0))
	if banner_timer > 0.0 and banner_text != "":
		hud_drawer.draw_rect(Rect2(580, 112, 760, 38), Color(0.04, 0.05, 0.09, 0.68), true)
		hud_drawer.draw_rect(Rect2(580, 112, 760, 38), Color(1.0, 0.85, 0.2, 0.75), false, 2.0)
		hud_drawer.draw_string(font, Vector2(590, 138), banner_text, HORIZONTAL_ALIGNMENT_CENTER, 740, 21, Color.WHITE)
	hud_drawer.draw_circle(joy_center, 86.0, Color(0.04, 0.06, 0.08, 0.52))
	hud_drawer.draw_arc(joy_center, 86.0, 0, TAU, 32, Color(0.9, 0.95, 1.0, 0.42), 3.0)
	hud_drawer.draw_circle(joy_knob, 36.0, Color(0.55, 0.95, 0.35, 0.75))
	var on_offense = (puck and puck.carrier != null and puck.carrier.team_id == 0)
	var lbl_a = "WIN!" if state == GameState.FACEOFF else ("PASS" if on_offense else "SWITCH")
	var lbl_b = "WIN!" if state == GameState.FACEOFF else ("SHOOT" if on_offense else ("1-TIMER!" if (puck and puck.pass_in_flight) else "CHECK"))
	_draw_arcade_btn(btn_a_rect, Color(0.08, 0.60, 0.25, 0.72), lbl_a, font)
	_draw_arcade_btn(btn_b_rect, Color(0.85, 0.16, 0.14, 0.72), lbl_b, font)
	_draw_arcade_btn(btn_c_rect, Color(0.50, 0.10, 0.60, 0.72), "RAGE", font)
	_draw_unstoppable_btn(font)
	hud_drawer.draw_arc(btn_c_rect.get_center(), btn_c_rect.size.x * 0.47, -PI * 0.5, -PI * 0.5 + TAU * rage_meter, 32, Color(1.0, 0.22, 0.28), 9.0)
	# rival meter, under the away team's score
	hud_drawer.draw_rect(Rect2(1176, 98, 250, 7), Color(0, 0, 0, 0.6), true)
	hud_drawer.draw_rect(Rect2(1176, 98, 250.0 * (rival_timer / RIVAL["duration"] if rival_timer > 0.0 else rival_meter), 7), Color(0.85, 0.25, 0.95), true)

func _draw_vignette(vs: Vector2) -> void:
	var d = Color(0.0, 0.03, 0.02, 0.62); var n = Color(0.0, 0.03, 0.02, 0.0); var m = Vector2(300, 170)
	var o = [Vector2.ZERO, Vector2(vs.x, 0), vs, Vector2(0, vs.y)]
	var i = [m, Vector2(vs.x - m.x, m.y), vs - m, Vector2(m.x, vs.y - m.y)]
	for k in range(4):
		var j = (k + 1) % 4
		hud_drawer.draw_polygon(PackedVector2Array([o[k], o[j], i[j], i[k]]), PackedColorArray([d, d, n, n]))

func _draw_unstoppable_btn(font: Font) -> void:
	var c = btn_u_rect.get_center(); var r = btn_u_rect.size.x * 0.47
	var active = is_unstoppable_active(); var ready_now = unstoppable_meter >= 1.0 and not active
	var fill = unstoppable_timer / UNSTOPPABLE["duration"] if active else unstoppable_meter
	var pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	if ready_now: hud_drawer.draw_circle(c, r + 5.0 + 6.0 * pulse, Color(1.0, 0.62, 0.10, 0.38))
	hud_drawer.draw_circle(c, r, Color(0.90, 0.40, 0.04, 0.88) if (ready_now or active) else Color(0.16, 0.12, 0.10, 0.62))
	hud_drawer.draw_arc(c, r - 3.0, 0, TAU, 32, Color(0, 0, 0, 0.55), 9.0)
	if fill > 0.005 and (not active or unstoppable_blink_on()):
		hud_drawer.draw_arc(c, r - 3.0, -PI * 0.5, -PI * 0.5 + TAU * fill, 40, Color(1.0, 0.86, 0.25), 7.0)
	# horned skull icon
	var ink = Color(1, 1, 1, 0.98) if (ready_now or active) else Color(1, 1, 1, 0.42)
	var s = c + Vector2(0, -13)
	hud_drawer.draw_colored_polygon(PackedVector2Array([s + Vector2(-10, -4), s + Vector2(-27, -17), s + Vector2(-20, 5), s + Vector2(-9, 6)]), ink)
	hud_drawer.draw_colored_polygon(PackedVector2Array([s + Vector2(10, -4), s + Vector2(27, -17), s + Vector2(20, 5), s + Vector2(9, 6)]), ink)
	hud_drawer.draw_circle(s, 12.0, ink); hud_drawer.draw_rect(Rect2(s + Vector2(-7, 7), Vector2(14, 9)), ink, true)
	hud_drawer.draw_circle(s + Vector2(-4.5, 0), 3.2, Color(0.12, 0.06, 0.04)); hud_drawer.draw_circle(s + Vector2(4.5, 0), 3.2, Color(0.12, 0.06, 0.04))
	var label = "%.1f" % unstoppable_timer if active else ("SMASH!" if ready_now else "%d%%" % int(unstoppable_meter * 100.0))
	hud_drawer.draw_string(font, Vector2(btn_u_rect.position.x + 1, c.y + 29), label, HORIZONTAL_ALIGNMENT_CENTER, btn_u_rect.size.x, 20, Color(0, 0, 0, 0.75))
	hud_drawer.draw_string(font, Vector2(btn_u_rect.position.x, c.y + 28), label, HORIZONTAL_ALIGNMENT_CENTER, btn_u_rect.size.x, 20, Color.WHITE)

func _draw_arcade_btn(r: Rect2, col: Color, text: String, font: Font) -> void:
	var c = r.position + r.size * 0.5
	hud_drawer.draw_circle(c, r.size.x * 0.47, col)
	hud_drawer.draw_arc(c, r.size.x * 0.47, 0, TAU, 28, Color(1.0, 1.0, 1.0, 0.85), 4.0)
	hud_drawer.draw_string(font, Vector2(r.position.x + 2, c.y + 11), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, Color(0, 0, 0, 0.75))
	hud_drawer.draw_string(font, Vector2(r.position.x, c.y + 9), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, Color.WHITE)
