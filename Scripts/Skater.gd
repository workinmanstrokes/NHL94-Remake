extends CharacterBody2D

var team_id: int = 0
var role: String = "C"
var player_name: String = "PLAYER"
var jersey_num: String = "94"
var primary_color: Color = Color("008b8b")
var secondary_color: Color = Color("111622")
var trim_color: Color = Color.WHITE

var stat_spd: int = 4; var stat_sht: int = 4; var stat_acc: int = 4; var stat_chk: int = 4; var stat_pas: int = 4
var is_human: bool = false
var is_goalie: bool = false
var facing_dir: Vector2 = Vector2.RIGHT
var move_input: Vector2 = Vector2.ZERO
var turbo_active: bool = false
var shot_charge: float = 0.0
var is_charging_shot: bool = false
var check_timer: float = 0.0
var check_recovery: float = 0.0  # stops checks from being spammed
var shoot_anim_timer: float = 0.0
var stunned_timer: float = 0.0
var pickup_cooldown: float = 0.0
var anim_phase: float = 0.0
var celebrate_phase: float = 0.0
var goalie_save_pose: int = 0
var goalie_pose_timer: float = 0.0
var game_mgr: Node2D = null
var skin_color: Color = Color(0.55, 0.74, 0.50)
var missing_limb: bool = false
const DRAW_SCALE: float = 1.5  # drawing only, the collision size is unchanged

func setup_stats(data: Dictionary, t_id: int, p_col: Color, s_col: Color, tr_col: Color, mgr: Node2D) -> void:
	player_name = data.get("name", "SKATER")
	jersey_num = data.get("num", "94")
	role = data.get("role", "C")
	stat_spd = data.get("spd", 4); stat_sht = data.get("sht", 4); stat_acc = data.get("acc", 4)
	stat_chk = data.get("chk", 4); stat_pas = data.get("pas", 4)
	team_id = t_id; primary_color = p_col; secondary_color = s_col; trim_color = tr_col
	is_goalie = (role == "G"); game_mgr = mgr
	facing_dir = Vector2.RIGHT if team_id == 0 else Vector2.LEFT
	collision_layer = (2 | 8) if is_goalie else 2  # 8 = goalies, who stay solid to an unstoppable skater
	collision_mask = 1 | 2

func is_unstoppable() -> bool:
	return (is_human and game_mgr.is_unstoppable_active()) or game_mgr.is_rival_unstoppable(self)

func _physics_process(delta: float) -> void:
	if not game_mgr: return
	var unstoppable = is_unstoppable()
	collision_mask = (1 | 8) if unstoppable else (1 | 2)
	if unstoppable: stunned_timer = 0.0
	if pickup_cooldown > 0.0: pickup_cooldown -= delta
	if check_recovery > 0.0: check_recovery -= delta
	if shoot_anim_timer > 0.0: shoot_anim_timer -= delta
	if goalie_pose_timer > 0.0:
		goalie_pose_timer -= delta
		if goalie_pose_timer <= 0.0: goalie_save_pose = 0
	if game_mgr.state == game_mgr.GameState.GOAL_CELEBRATION:
		celebrate_phase += delta * 12.0
		if team_id == game_mgr.last_scoring_team and not is_goalie:
			var huddle = Vector2(550.0 if team_id == 0 else -550.0, 0.0)
			velocity = (huddle - global_position).normalized() * 140.0 if global_position.distance_to(huddle) > 65.0 else Vector2.ZERO
			move_and_slide()
		queue_redraw()
		return
	if stunned_timer > 0.0:
		stunned_timer -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 380.0 * delta)
		move_and_slide(); queue_redraw(); return
	if check_timer > 0.0: check_timer -= delta
	if game_mgr.state != game_mgr.GameState.PLAY:
		velocity = velocity.move_toward(Vector2.ZERO, 650.0 * delta)
		move_and_slide(); queue_redraw(); return
	if is_goalie:
		_process_goalie(delta); queue_redraw(); return
	if not is_human: _process_ai_role(delta)
	var boost = 1.30 if turbo_active else 1.0
	if unstoppable: boost = min(boost * game_mgr.UNSTOPPABLE["speed_mult"], game_mgr.UNSTOPPABLE["speed_cap"])
	if team_id == 1: boost *= game_mgr.rival_effort()
	var max_spd = (205.0 + stat_spd * 48.0) * boost * (1.07 if game_mgr.period >= 3 else 1.0)
	var accel = 520.0 + stat_spd * 75.0
	if check_timer <= 0.0:
		if move_input.length() > 0.1:
			facing_dir = move_input.normalized()
			if unstoppable and velocity.length() > 150.0 and velocity.normalized().dot(facing_dir) < 0.85: accel *= game_mgr.UNSTOPPABLE["turn_accel"]
			if velocity.length() > 150.0 and velocity.normalized().dot(facing_dir) < -0.45:
				velocity = velocity.move_toward(Vector2.ZERO, 1020.0 * delta)
				game_mgr.spawn_ice_spray(global_position + Vector2(0, 8), -facing_dir)
			else:
				velocity = velocity.move_toward(facing_dir * max_spd, accel * delta)
		else:
			velocity = velocity.move_toward(Vector2.ZERO, 175.0 * delta)
	if is_charging_shot: shot_charge = clamp(shot_charge + delta * 1.75, 0.25, 1.0)
	for other in game_mgr.get_all_skaters():
		if other != self and not unstoppable:
			var diff = global_position - other.global_position
			var d = diff.length()
			if d > 0.01 and d < 30.0: velocity += diff.normalized() * (30.0 - d) * 32.0 * delta
	move_and_slide()
	if unstoppable: _plow_opponents()
	_check_body_collisions()
	anim_phase += velocity.length() * delta * 0.052
	queue_redraw()

# Knocks each opponent aside once per activation. Goalies are never plowed.
func _plow_opponents() -> void:
	var cfg = game_mgr.UNSTOPPABLE; var hits = game_mgr.unstoppable_hit if is_human else game_mgr.rival_hit
	for s in game_mgr.get_all_skaters():
		if s.team_id == team_id or s.is_goalie or hits.has(s): continue
		var away = s.global_position - global_position
		if away.length() > cfg["plow_radius"]: continue
		if s.is_unstoppable():
			if is_human: game_mgr.on_unstoppable_clash(s)
			continue
		hits[s] = true
		var side = facing_dir.orthogonal() * (1.0 if away.dot(facing_dir.orthogonal()) >= 0.0 else -1.0)
		var push = (side + facing_dir * 0.35).normalized()  # mostly sideways, so nobody gets carried along in front
		s.stunned_timer = cfg["plow_stun"]; s.velocity = push * cfg["plow_force"]; s.check_timer = 0.0
		if game_mgr.puck.carrier == s: game_mgr.puck.carrier = self; s.pickup_cooldown = 0.70
		AudioManager.play_sfx("board_crack", 1.0)
		game_mgr.spawn_gore(s.global_position, push, false, s.skin_color)
		game_mgr.trigger_hit_feedback(0.035, 6.0)
		if is_human: game_mgr.on_unstoppable_smash(s.global_position)
		Input.vibrate_handheld(60)

func _process_goalie(delta: float) -> void:
	var puck = game_mgr.puck
	var net_x = -982.0 if team_id == 0 else 982.0
	var out_dir = 1.0 if team_id == 0 else -1.0
	facing_dir = Vector2(out_dir, 0.0)
	var depth_x = net_x + out_dir * clamp(32.0 - abs(puck.global_position.x - net_x) * 0.03, 12.0, 32.0)
	var carrier_close = puck.carrier != null and puck.carrier.team_id != team_id and global_position.distance_to(puck.global_position) < 210.0
	var target_y = clamp(puck.global_position.y * (0.85 if carrier_close else 0.65), -52.0, 52.0)
	if carrier_close: _try_poke(puck)
	global_position = global_position.move_toward(Vector2(depth_x, target_y), (175.0 + stat_spd * 38.0) * delta)
	if puck.carrier == null and pickup_cooldown <= 0.0:
		var reach = 42.0 if puck.is_shot_on_goal else 30.0
		if global_position.distance_to(puck.global_position) < reach:
			var shot_spd = puck.velocity.length()
			if puck.is_shot_on_goal and puck.last_team != team_id and randf() > save_chance(puck):
				pickup_cooldown = 0.60; goalie_save_pose = 2; goalie_pose_timer = 0.55  # beaten: the shot carries on to the net
				if puck.is_grave: game_mgr.spawn_gore(global_position, -facing_dir, true, skin_color); game_mgr.trigger_hit_feedback(0.06, 12.0)
				return
			pickup_cooldown = 0.28
			goalie_save_pose = (2 if shot_spd > 650.0 else 3) if abs(puck.global_position.y - global_position.y) > 22.0 else 1
			goalie_pose_timer = 0.55
			AudioManager.play_sfx("pad_save", 0.95)
			Input.vibrate_handheld(35)
			var corner_y = -280.0 if puck.global_position.y < 0.0 else 280.0
			var clear_dir = (Vector2(net_x + out_dir * 320.0, corner_y) - global_position).normalized()
			puck.launch(clear_dir, clamp(shot_spd * 0.48, 320.0, 520.0), true, team_id, false)
			game_mgr.banner_text = "GREAT SAVE BY #%s %s!" % [jersey_num, player_name]
			game_mgr.banner_timer = 1.0

# How likely the goalie is to stop this shot. Hard, close, well-placed and one-timed shots beat him.
func save_chance(puck: Node2D) -> float:
	var t = game_mgr.GOALIE; var dist = absf(puck.launch_pos.x - (-990.0 if team_id == 0 else 990.0))
	var p = t["base_save"]
	p -= t["power"] * clampf((puck.velocity.length() - 600.0) / 800.0, 0.0, 1.0)
	p -= t["corner"] * clampf(absf(puck.global_position.y) / 45.0, 0.0, 1.0)
	if dist < 260.0: p -= t["close"]
	elif dist > 620.0: p += t["far"]
	if puck.is_one_timer: p -= t["one_timer"]
	if puck.is_grave: p -= t["grave"]
	return clampf(p, 0.12, 0.98)

# One attempt per approach to knock the puck off a skater trying to go around him.
func _try_poke(puck: Node2D) -> void:
	if pickup_cooldown > 0.0 or global_position.distance_to(puck.global_position) > game_mgr.GOALIE["poke_reach"]: return
	pickup_cooldown = 0.80
	if randf() >= game_mgr.GOALIE["poke_chance"]: return
	var c = puck.carrier
	goalie_save_pose = 2; goalie_pose_timer = 0.55; c.pickup_cooldown = 0.45; c.is_charging_shot = false
	puck.launch(Vector2(facing_dir.x, -1.1 if puck.global_position.y < global_position.y else 1.1), 430.0, false, team_id, false)
	AudioManager.play_sfx("pad_save", 0.95)
	game_mgr.banner_text = "POKED AWAY BY #%s %s!" % [jersey_num, player_name]; game_mgr.banner_timer = 1.0

func _process_ai_role(_delta: float) -> void:
	var puck = game_mgr.puck
	var attack_dir = 1.0 if team_id == 0 else -1.0
	if puck.carrier == self:
		var slot_target = Vector2(720.0 * attack_dir, clamp(global_position.y * 0.5, -140.0, 140.0))
		move_input = (slot_target - global_position).normalized()
		var threat = null; var threat_d = 130.0
		for s in game_mgr.get_all_skaters():
			if s.team_id != team_id and not s.is_goalie and s.stunned_timer <= 0.0 and s.global_position.distance_to(global_position) < threat_d:
				threat = s; threat_d = s.global_position.distance_to(global_position)
		if threat and not is_unstoppable():
			move_input = (move_input + (global_position - threat.global_position).normalized() * (1.0 - threat_d / 130.0) * 0.7).normalized()
			if threat_d < 80.0 and randf() < 0.012 and game_mgr.has_open_mate(self): game_mgr.execute_pass(self); return
		if abs(990.0 * attack_dir - global_position.x) < (520.0 if team_id == 1 else 340.0) and abs(global_position.y) < 230.0 and randf() < (0.022 if team_id == 1 else 0.011):
			facing_dir = Vector2(attack_dir, randf_range(-0.9, 0.9)).normalized()
			shoot_anim_timer = 0.25; game_mgr.execute_shot(self, randf_range(0.70, 0.95))
		elif randf() < 0.009:
			game_mgr.execute_pass(self)
		return
	if game_mgr.is_closest_ai_chaser(self):
		var target_pt = puck.global_position
		if puck.carrier and puck.carrier.team_id != team_id:
			target_pt = puck.carrier.global_position.lerp(Vector2(-990.0 * attack_dir, 0.0), 0.14)
			if global_position.distance_to(puck.carrier.global_position) < 48.0 and randf() < 0.06:
				start_body_check()
		move_input = (target_pt - global_position).normalized()
		return
	var px = clamp(puck.global_position.x, -720.0, 720.0)
	var zone_shift = 130.0 if (puck.carrier != null and puck.carrier.team_id == team_id) else -95.0
	var anchor = Vector2.ZERO
	match role:
		"C":  anchor = Vector2(px + (zone_shift * 0.6) * attack_dir, clamp(puck.global_position.y * 0.4, -120.0, 120.0))
		"LW": anchor = Vector2(px + (zone_shift + 70.0) * attack_dir, -225.0)
		"RW": anchor = Vector2(px + (zone_shift + 70.0) * attack_dir, 225.0)
		"LD": anchor = Vector2(px + (zone_shift - 250.0) * attack_dir, -145.0)
		"RD": anchor = Vector2(px + (zone_shift - 250.0) * attack_dir, 145.0)
	anchor.x = clamp(anchor.x, -860.0, 860.0)
	var diff = anchor - global_position
	move_input = diff.normalized() if diff.length() > 28.0 else Vector2.ZERO

func start_body_check() -> void:
	if check_timer > 0.0 or stunned_timer > 0.0 or check_recovery > 0.0: return
	check_timer = 0.28; check_recovery = 0.65
	velocity = facing_dir * (460.0 + stat_chk * 45.0)
	AudioManager.play_sfx("pass", 0.65)
	if is_human: Input.vibrate_handheld(30)

func _check_body_collisions() -> void:
	if check_timer <= 0.0: return
	for s in game_mgr.get_all_skaters():
		if s != self and s.team_id != team_id and not s.is_goalie and s.stunned_timer <= 0.0 and not s.is_unstoppable():
			if global_position.distance_to(s.global_position) < 34.0:
				s.stunned_timer = 0.90; s.velocity = facing_dir * 540.0
				if is_human: game_mgr.add_unstoppable(game_mgr.UNSTOPPABLE["gain_check"])
				AudioManager.play_sfx("board_crack", 1.0)
				var pops_limb = (turbo_active or randf() < 0.30) and not s.missing_limb
				if pops_limb: s.missing_limb = true
				game_mgr.spawn_gore(s.global_position, facing_dir, pops_limb, s.skin_color)
				game_mgr.trigger_hit_feedback(0.055, 11.0)
				Input.vibrate_handheld(80)
				if game_mgr.puck.carrier == s:
					game_mgr.puck.carrier = self; s.pickup_cooldown = 0.70
				if abs(s.global_position.y) > 365.0 or abs(s.global_position.x) > 940.0:
					game_mgr.on_crushing_board_hit(self, s)

func _draw() -> void:
	var font = ThemeDB.fallback_font
	draw_set_transform(Vector2(0, 11) * DRAW_SCALE, 0.0, Vector2(1.45, 0.58) * DRAW_SCALE)
	draw_circle(Vector2.ZERO, 11.5, Color(0, 0, 0, 0.26))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * DRAW_SCALE)
	if is_unstoppable(): _draw_unstoppable_aura()
	if is_human:
		var ring_col = Color(1.0, 0.92, 0.15, 0.92) if game_mgr.puck.carrier == self else Color(0.15, 0.95, 1.0, 0.80)
		draw_arc(Vector2(0, 10), 19.0, 0, TAU, 24, ring_col, 2.8)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)  # unscaled, so the lettering stays sharp
		draw_string_outline(font, Vector2(-90, 58), "#%s %s" % [jersey_num, player_name], HORIZONTAL_ALIGNMENT_CENTER, 180, 15, 5, Color(0.02, 0.05, 0.04, 0.9))
		draw_string(font, Vector2(-90, 58), "#%s %s" % [jersey_num, player_name], HORIZONTAL_ALIGNMENT_CENTER, 180, 15, Color(0.92, 1.0, 0.90))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * DRAW_SCALE)
		if is_charging_shot:
			draw_rect(Rect2(-18, -33, 36, 6), Color(0.1, 0.1, 0.1, 0.85), true)
			draw_rect(Rect2(-17, -32, 34.0 * shot_charge, 4), Color(1.0, 0.3, 0.1), true)
			var aim_dir = Vector2(1.0 if team_id == 0 else -1.0, clamp(facing_dir.y * 0.45, -0.4, 0.4)).normalized()
			draw_dashed_line(Vector2.ZERO, aim_dir * 165.0, Color(1.0, 0.25, 0.15, 0.75), 2.5, 8.0)
	if is_goalie:
		_draw_goalie_sprite(); return
	if stunned_timer > 0.0:
		draw_rect(Rect2(-16, -4, 30, 13), primary_color, true)
		draw_rect(Rect2(-6, -4, 10, 13), secondary_color, true)
		draw_circle(Vector2(14, 2), 5.5, skin_color)
		return
	var spd_ratio = clamp(velocity.length() / 360.0, 0.0, 1.0)
	var stride_l = sin(anim_phase) * 6.5 * spd_ratio
	var stride_r = -sin(anim_phase) * 6.5 * spd_ratio
	var body_bob = abs(cos(anim_phase)) * 2.0 * spd_ratio
	if turbo_active and is_human:
		draw_circle(Vector2(0, -4), 21.0, Color(1.0, 0.1, 0.1, 0.16 + 0.10 * sin(anim_phase * 3.0)))
	draw_rect(Rect2(-9 + stride_l * 0.3, 6 + stride_l, 6, 5), Color(0.12, 0.12, 0.15), true)
	draw_rect(Rect2(3 + stride_r * 0.3, 6 + stride_r, 6, 5), Color(0.12, 0.12, 0.15), true)
	draw_rect(Rect2(-9, 0 - body_bob, 18, 7), secondary_color, true)
	draw_rect(Rect2(-10, -13 - body_bob, 20, 14), primary_color, true)
	draw_rect(Rect2(-10, -3 - body_bob, 20, 3), trim_color, true)
	draw_rect(Rect2(-11, -13 - body_bob, 22, 4), secondary_color, true)
	draw_string(font, Vector2(-10, -4 - body_bob), jersey_num, HORIZONTAL_ALIGNMENT_CENTER, 20, 9, trim_color)
	draw_colored_polygon(PackedVector2Array([Vector2(-10, 0 - body_bob), Vector2(10, 0 - body_bob), Vector2(8, 4 - body_bob), Vector2(5, 1 - body_bob), Vector2(2, 5 - body_bob), Vector2(-2, 1 - body_bob), Vector2(-5, 4 - body_bob), Vector2(-8, 1 - body_bob)]), primary_color)
	draw_rect(Rect2(-6, -21 - body_bob, 12, 8), primary_color, true)
	draw_rect(Rect2(-4 + facing_dir.x * 1.5, -18 - body_bob, 8, 5), skin_color, true)
	var eye_col = Color(1.0, 0.15, 0.1) if turbo_active else Color(0.98, 0.95, 0.35)
	draw_rect(Rect2(-3 + facing_dir.x * 1.5, -17 - body_bob, 2, 2), eye_col, true)
	draw_rect(Rect2(1 + facing_dir.x * 1.5, -17 - body_bob, 2, 2), eye_col, true)
	draw_line(Vector2(-3 + facing_dir.x * 1.5, -14 - body_bob), Vector2(3 + facing_dir.x * 1.5, -14 - body_bob), Color(0.15, 0.2, 0.12), 1.0)
	if missing_limb: draw_rect(Rect2(-12, -11 - body_bob, 3, 4), Color(0.62, 0.08, 0.10), true)
	else: draw_line(Vector2(-9, -10 - body_bob), Vector2(-12 + sin(anim_phase) * 1.5, 1 - body_bob + abs(sin(anim_phase))), skin_color, 3.0)
	if game_mgr.state == game_mgr.GameState.GOAL_CELEBRATION and team_id == game_mgr.last_scoring_team:
		draw_line(Vector2(-8, -12), Vector2(12, -26.0 + sin(celebrate_phase) * 5.0), Color(0.86, 0.72, 0.42), 3.2)
		return
	var stick_angle = facing_dir.angle()
	if is_charging_shot: stick_angle -= 1.15 * sign(facing_dir.x if facing_dir.x != 0 else 1.0)
	elif shoot_anim_timer > 0.0: stick_angle += 0.95 * sign(facing_dir.x if facing_dir.x != 0 else 1.0)
	var stick_dir = Vector2.from_angle(stick_angle)
	var stick_end = stick_dir * (25.0 + (11.0 if check_timer > 0.0 else 0.0)) + Vector2(0, 5)
	draw_line(Vector2(0, -3 - body_bob), stick_end, Color(0.86, 0.72, 0.42), 3.2)
	draw_line(stick_end, stick_end + stick_dir.rotated(0.45) * 7.5, trim_color, 3.8)

func _draw_unstoppable_aura() -> void:
	var mine = is_human
	var t = game_mgr.unstoppable_timer if mine else game_mgr.rival_timer
	var outer = Color(1.0, 0.36, 0.04, 0.72) if mine else Color(0.62, 0.05, 0.75, 0.75)
	var inner = Color(1.0, 0.80, 0.18, 0.70) if mine else Color(0.95, 0.30, 0.90, 0.65)
	if game_mgr.blink_on(t):
		var flame = PackedVector2Array(); var core = PackedVector2Array()
		for i in range(20):
			var a = TAU * i / 20.0
			var r = (27.0 + 4.0 * sin(t * 13.0 + i * 1.7)) if i % 2 == 0 else 21.0
			flame.append(Vector2(0, -5) + Vector2.from_angle(a) * r); core.append(Vector2(0, -5) + Vector2.from_angle(a) * r * 0.74)
		draw_colored_polygon(flame, outer); draw_colored_polygon(core, inner)
	var full = game_mgr.UNSTOPPABLE["duration"] if mine else game_mgr.RIVAL["duration"]
	draw_arc(Vector2(0, -5), 33.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(t / full, 0.0, 1.0), 32, inner, 3.0)

func _draw_goalie_sprite() -> void:
	var out = facing_dir.x
	if goalie_save_pose == 1:
		draw_rect(Rect2(-18, 2, 17, 8), trim_color, true)
		draw_rect(Rect2(1, 2, 17, 8), trim_color, true)
		draw_rect(Rect2(-16, 4, 32, 4), primary_color, true)
	elif goalie_save_pose == 2:
		draw_rect(Rect2(-18, -4, 28, 7), trim_color, true)
		draw_rect(Rect2(-18, 4, 28, 7), trim_color, true)
	else:
		draw_rect(Rect2(-11, -1, 9, 13), trim_color, true)
		draw_rect(Rect2(2, -1, 9, 13), trim_color, true)
		draw_rect(Rect2(-9, 1, 5, 9), primary_color, true)
		draw_rect(Rect2(4, 1, 5, 9), primary_color, true)
	draw_rect(Rect2(-12, -14, 24, 14), primary_color, true)
	draw_rect(Rect2(-12, -5, 24, 3), secondary_color, true)
	var glove_y = -18.0 if goalie_save_pose == 3 else -8.0
	draw_rect(Rect2(-16, -9, 6, 8), trim_color, true)
	draw_circle(Vector2(14, glove_y), 5.5, secondary_color)
	draw_arc(Vector2(14, glove_y), 5.5, 0, TAU, 12, trim_color, 1.8)
	draw_rect(Rect2(-6, -22, 12, 9), trim_color, true)
	draw_rect(Rect2(-4 + out * 1.5, -20, 8, 6), Color(0.25, 0.28, 0.32), true)
	draw_line(Vector2(-4, -22), Vector2(-1, -16), Color(0.1, 0.1, 0.12), 1.3)
	draw_line(Vector2(-1, -16), Vector2(3, -14), Color(0.1, 0.1, 0.12), 1.3)
	draw_rect(Rect2(1 + out * 1.5, -18, 2, 2), Color(0.4, 1.0, 0.4), true)
	var g_stick = Vector2(out * 18.0, 10.0)
	draw_line(Vector2(-6, -4), g_stick, Color(0.9, 0.76, 0.45), 4.2)
	draw_line(g_stick, g_stick + Vector2(out * 9.0, 0), primary_color, 4.5)
