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
var reflects: bool = true; var lean: float = 0.0; var flip: float = 1.0; var idle_phase: float = randf() * TAU; var fall_dir: float = 1.0; var stun_total: float = 0.9; var skate_sfx: float = 0.0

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
	_update_pose(delta)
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
				game_mgr.spawn_ice_spray(global_position + Vector2(0, 10), velocity.normalized())
				if is_human and skate_sfx > -900.0: skate_sfx = -1000.0; AudioManager.play_sfx("skate_stop", 0.9)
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
	if is_human and velocity.length() > 90.0:
		skate_sfx -= velocity.length() * delta
		if skate_sfx <= 0.0: skate_sfx = 120.0; AudioManager.play_sfx("skate", 0.8); game_mgr.spawn_ice_spray(global_position + Vector2(0, 12), -velocity.normalized())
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
		AudioManager.play_sfx("board_crack", 1.0); game_mgr.on_hit_landed(self, s)
		game_mgr.spawn_gore(s.global_position, push, false, s.skin_color)
		game_mgr.trigger_hit_feedback(0.035, 6.0)
		if is_human: game_mgr.on_unstoppable_smash(s.global_position)
		Settings.buzz(60)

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
			Settings.buzz(35)
			if puck.is_shot_on_goal and puck.last_team != team_id: game_mgr.on_save(self)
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
	if is_human: Settings.buzz(30)

func _update_pose(delta: float) -> void:
	idle_phase += delta * 2.3
	if absf(facing_dir.x) > 0.25: flip = signf(facing_dir.x)
	lean = lerpf(lean, clampf(velocity.x / 360.0, -1.0, 1.0) * (1.25 if turbo_active else 1.0), 1.0 - exp(-10.0 * delta))
	if stunned_timer <= 0.0: stun_total = 0.0; fall_dir = 1.0 if velocity.x >= 0.0 else -1.0
	else: stun_total = maxf(stun_total, stunned_timer)

func _check_body_collisions() -> void:
	if check_timer <= 0.0: return
	for s in game_mgr.get_all_skaters():
		if s != self and s.team_id != team_id and not s.is_goalie and s.stunned_timer <= 0.0 and not s.is_unstoppable():
			if global_position.distance_to(s.global_position) < 34.0:
				s.stunned_timer = 0.90; s.velocity = facing_dir * 540.0
				if is_human: game_mgr.add_unstoppable(game_mgr.UNSTOPPABLE["gain_check"])
				AudioManager.play_sfx("board_crack", 1.0); game_mgr.on_hit_landed(self, s)
				var pops_limb = (turbo_active or randf() < 0.30) and not s.missing_limb
				if pops_limb: s.missing_limb = true
				game_mgr.spawn_gore(s.global_position, facing_dir, pops_limb, s.skin_color)
				game_mgr.trigger_hit_feedback(0.055, 11.0)
				Settings.buzz(80)
				if game_mgr.puck.carrier == s:
					game_mgr.puck.carrier = self; s.pickup_cooldown = 0.70
				if abs(s.global_position.y) > 365.0 or abs(s.global_position.x) > 940.0:
					game_mgr.on_crushing_board_hit(self, s)

const OUT: Color = Color("0a1110")

# --- drawing ---------------------------------------------------------------
# Units are pre-scale: feet at y 11, top of the helmet near y -27. Shapes are laid down
# twice, once fattened in near-black, so every zombie reads against any ice.

func _shape(pts: Array, col: Color, fat: float = 1.5) -> void:
	var p = PackedVector2Array(pts)
	if fat > 0.0:
		p.append(p[0]); draw_polyline(p, OUT, fat * 2.0); p.remove_at(p.size() - 1)
	draw_colored_polygon(p, col)

func _limb(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(a, b, OUT, w + 2.6); draw_circle(b, w * 0.5 + 1.3, OUT); draw_line(a, b, col, w); draw_circle(a, w * 0.5, col); draw_circle(b, w * 0.5, col)

func _draw() -> void:
	if game_mgr.cam and absf(global_position.x - game_mgr.cam.global_position.x) > 820.0: return  # out of view, nothing to draw
	var S = Vector2.ONE * DRAW_SCALE
	draw_set_transform(Vector2(3, 17), 0.0, Vector2(1.55, 0.55) * DRAW_SCALE); draw_circle(Vector2.ZERO, 11.5, Color(0.01, 0.05, 0.06, 0.36))
	if reflects and Settings.get_value("quality") >= 1:  # smeared reflection in the ice
		draw_set_transform(Vector2(0, 27), 0.0, Vector2(0.95, 0.95) * DRAW_SCALE); draw_circle(Vector2.ZERO, 9.0, Color(primary_color.lightened(0.2), 0.10))
	draw_set_transform(Vector2.ZERO, 0.0, S)
	if is_unstoppable(): _draw_unstoppable_aura()
	if is_human and game_mgr.state != game_mgr.GameState.MENU:
		var has = game_mgr.puck.carrier == self; var col = Style.LANTERN if has else Color(0.55, 0.95, 1.0)
		draw_set_transform(Vector2(0, 17), 0.0, Vector2(1.0, 0.56) * DRAW_SCALE)
		draw_arc(Vector2.ZERO, 19.5, 0, TAU, 36, Color(OUT, 0.55), 5.0); draw_arc(Vector2.ZERO, 19.5, 0, TAU, 36, col, 2.8)
		var fa = facing_dir.angle(); draw_colored_polygon(PackedVector2Array([Vector2.from_angle(fa) * 29.0, Vector2.from_angle(fa + 0.26) * 21.5, Vector2.from_angle(fa - 0.26) * 21.5]), col)
		draw_set_transform(Vector2.ZERO)
		Style.text(self, Style.BOLD, Vector2(-110, 52), "%s  %s" % [jersey_num, player_name], 17, Style.BONE, HORIZONTAL_ALIGNMENT_CENTER, 220, 6)
		if is_charging_shot:
			var aim = Vector2(1.0 if team_id == 0 else -1.0, clamp(facing_dir.y * 0.45, -0.4, 0.4)).normalized()
			for i in range(1, 9): draw_circle(aim * (34.0 + i * 27.0 * (0.55 + 0.45 * shot_charge)), 4.6 - i * 0.36, Color(Style.LANTERN.lerp(Style.RUST, shot_charge), 0.95 - i * 0.09))
			draw_arc(Vector2(0, -8), 46.0, -PI * 0.5, -PI * 0.5 + TAU * shot_charge, 32, Style.LANTERN.lerp(Color(1.0, 0.25, 0.12), shot_charge), 5.0)
	if is_goalie: _draw_goalie(); return
	var tilt = lean * 0.16; var base = Vector2.ZERO
	if stunned_timer > 0.0:  # tumble down, lie there, scramble up
		var down = clampf((stun_total - stunned_timer) / 0.14, 0.0, 1.0); var up = clampf(stunned_timer / 0.26, 0.0, 1.0); var k = minf(down, up); k = k * k * (3.0 - 2.0 * k)
		tilt = fall_dir * 1.45 * k; base = Vector2(-fall_dir * 9.0, 9.0) * k * DRAW_SCALE
	elif check_timer > 0.0: tilt = flip * 0.42
	elif is_charging_shot: tilt = -flip * 0.14
	_draw_zombie(tilt, base)

func _draw_zombie(tilt: float, base: Vector2) -> void:
	var spd = clampf(velocity.length() / 340.0, 0.0, 1.0); var back = facing_dir.y < -0.62 and absf(facing_dir.x) < 0.72
	var cheer = game_mgr.state == game_mgr.GameState.GOAL_CELEBRATION and team_id == game_mgr.last_scoring_team
	var hop = absf(sin(celebrate_phase * 0.6)) * 7.0 if cheer else 0.0
	var breathe = sin(idle_phase) * 0.55 * (1.0 - spd); var bob = absf(cos(anim_phase)) * 1.9 * spd + breathe
	draw_set_transform(base + Vector2(0, -hop) * DRAW_SCALE, tilt, Vector2(DRAW_SCALE * flip, DRAW_SCALE))
	var st = sin(anim_phase) * 6.5 * spd; var dirx = absf(facing_dir.x); var pants = secondary_color.darkened(0.15) if secondary_color.get_luminance() > 0.05 else Color(0.16, 0.18, 0.20)
	for leg in [[-1.0, -st], [1.0, st]]:
		var foot = Vector2(leg[0] * 4.6 + leg[1] * (0.35 + 0.65 * dirx), 9.2 - absf(leg[1]) * 0.16 - (2.4 * spd if leg[1] > 2.0 else 0.0))
		_limb(Vector2(leg[0] * 3.6, -1.0 - bob), foot + Vector2(0, -2.5), pants, 5.4)
		draw_line(foot + Vector2(0, -4.6), foot + Vector2(0, -2.6), trim_color, 5.2)
		_shape([foot + Vector2(-3, -2.4), foot + Vector2(3, -2.4), foot + Vector2(5.2, 1.0), foot + Vector2(-3, 1.0)], Color(0.14, 0.15, 0.16), 1.0); draw_line(foot + Vector2(-3.4, 2.5), foot + Vector2(5.8, 2.5), Color(0.84, 0.92, 0.94), 1.3)
	var y = -bob
	var hand = Vector2(7.5, -3.5 + y)
	if not back: _draw_stick(hand, cheer)
	# far arm
	_limb(Vector2(7.5, -10.5 + y), hand if not cheer else Vector2(12, -24 + y), primary_color.darkened(0.28), 4.8)
	# jersey
	var sway = sin(anim_phase * 0.5) * 0.8 * spd - lean * flip * 1.2
	_shape([Vector2(-8.2, -14 + y), Vector2(8.2, -14 + y), Vector2(9.8, -7 + y), Vector2(9.0 + sway, 2.4 + y), Vector2(5.5 + sway, 0.6 + y), Vector2(3 + sway, 4.2 + y), Vector2(-0.5 + sway, 1.0 + y), Vector2(-3.6 + sway, 4.4 + y), Vector2(-6 + sway, 1.2 + y), Vector2(-9.2 + sway, 3.0 + y), Vector2(-9.8, -7 + y)], primary_color)
	draw_colored_polygon(PackedVector2Array([Vector2(-9.3, -3.6 + y), Vector2(9.3, -3.6 + y), Vector2(9.1, -0.6 + y), Vector2(-9.2, -0.6 + y)]), trim_color)
	draw_colored_polygon(PackedVector2Array([Vector2(-8.4, -14 + y), Vector2(8.4, -14 + y), Vector2(9.6, -9.6 + y), Vector2(-9.6, -9.6 + y)]), secondary_color if secondary_color != primary_color else trim_color)
	draw_colored_polygon(PackedVector2Array([Vector2(-8.2, -14 + y), Vector2(-4.2, -14 + y), Vector2(-5.2, 1.6 + y), Vector2(-9.2, 2.4 + y), Vector2(-9.8, -7 + y)]), Color(0.0, 0.03, 0.05, 0.26))  # shaded side
	draw_line(Vector2(7.6, -13.2 + y), Vector2(9.0, -7 + y), Color(1, 1, 0.9, 0.35), 1.2)
	# head
	var h = Vector2(2.2, -20.5 + y * 1.25 + sin(idle_phase * 0.8 + 1.0) * 0.3)
	var shell = primary_color if primary_color.get_luminance() > 0.03 else Color(0.20, 0.21, 0.22)
	draw_circle(h, 8.1, OUT)
	if back:
		draw_circle(h, 6.6, shell); draw_line(h + Vector2(0, -6), h + Vector2(0, 2.5), secondary_color.lightened(0.1), 2.2); draw_line(h + Vector2(-5.6, 3.2), h + Vector2(5.6, 3.2), shell.darkened(0.35), 1.8)
	else:
		draw_circle(h + Vector2(0.6, 1.0), 6.2, skin_color); draw_circle(h + Vector2(-1.8, 2.4), 4.2, skin_color.darkened(0.22)); draw_circle(h + Vector2(1.2, 1.6), 4.8, skin_color)
		var dome = PackedVector2Array()
		for i in range(11): dome.append(h + Vector2.from_angle(PI + 0.06 + (PI - 0.12) * i / 10.0) * 6.9 + Vector2(0, -0.6))
		draw_colored_polygon(dome, shell); draw_line(h + Vector2(-6.6, -0.8), h + Vector2(7.2, -0.8), secondary_color.lightened(0.12), 1.7); draw_arc(h, 5.4, -PI * 0.42, -PI * 0.12, 6, Color(1, 1, 1, 0.42), 1.3)
		if int(jersey_num) % 3 == 0:  # cracked helmet
			draw_circle(h + Vector2(-2.6, -4.9), 2.5, OUT); draw_circle(h + Vector2(-2.6, -4.9), 1.8, Color(0.86, 0.46, 0.52))
		var hot = turbo_active or is_unstoppable(); var eye = Color(1.0, 0.24, 0.12) if hot else Color(0.98, 0.95, 0.45)
		draw_circle(h + Vector2(0.3, 1.7), 1.7, skin_color.darkened(0.55)); draw_circle(h + Vector2(4.7, 1.7), 1.5, skin_color.darkened(0.55))
		if fmod(idle_phase, 9.0) > 0.25 and stunned_timer <= 0.0: draw_circle(h + Vector2(0.5, 1.8), 1.2, eye); draw_circle(h + Vector2(4.8, 1.8), 1.05, eye)
		draw_line(h + Vector2(-1.6, -0.3), h + Vector2(2.0, 1.1), OUT, 1.3); draw_line(h + Vector2(6.6, -0.3), h + Vector2(3.6, 1.1), OUT, 1.3)  # scowl
		var gape = 1.0 + (1.4 if check_timer > 0.0 or cheer or hot else 0.0)
		draw_rect(Rect2(h + Vector2(0.2, 4.2), Vector2(5.0, gape + 0.6)), OUT); draw_line(h + Vector2(0.8, 4.5), h + Vector2(4.6, 4.5), Style.BONE, 0.9)
	# near arm, or what is left of it
	if missing_limb: _shape([Vector2(-10.6, -12 + y), Vector2(-7.4, -12.6 + y), Vector2(-7.6, -7.6 + y), Vector2(-10.2, -6.8 + y)], Color(0.60, 0.10, 0.12), 1.2)
	else:
		var grip = Vector2(4.4, 2.2 + y) if not cheer else Vector2(-12, -23 + y); var elbow = Vector2(-10.2, -2.6 + y) if not cheer else Vector2(-11, -14 + y)
		_limb(Vector2(-7.8, -11.0 + y), elbow, primary_color, 5.0); _limb(elbow, grip, primary_color.lightened(0.05), 4.0); draw_circle(grip, 3.7, OUT); draw_circle(grip, 2.6, skin_color if int(jersey_num) % 2 == 0 else secondary_color.lightened(0.2))
	if back: _draw_stick(hand, cheer)
	if stunned_timer <= 0.0:  # numbers are never mirrored
		draw_set_transform(base + Vector2(0, -hop) * DRAW_SCALE, tilt, Vector2.ONE / 4.0)  # big type scaled down stays sharp when zoomed
		Style.text(self, Style.BOLD, Vector2(-19, -5.5 + y * 1.5) * 4.0, jersey_num, 60, Style.on(primary_color), HORIZONTAL_ALIGNMENT_CENTER, 152)
	else:  # dizzy bones
		draw_set_transform(Vector2.ZERO)
		for i in range(3): draw_circle(Vector2(cos(idle_phase * 2.6 + i * TAU / 3.0) * 20.0 + fall_dir * 20.0, -12.0 + sin(idle_phase * 2.6 + i * TAU / 3.0) * 6.0), 3.2, Color(Style.BONE, 0.9))

func _draw_stick(hand: Vector2, cheer: bool) -> void:
	var f = Vector2(facing_dir.x * flip, facing_dir.y); var a = f.angle()
	if cheer: a = -1.2
	elif is_charging_shot: a = f.angle() - 1.5 * (0.45 + 0.55 * shot_charge)
	elif shoot_anim_timer > 0.0: a = f.angle() - 1.3 + 2.0 * clampf(1.0 - shoot_anim_timer / 0.26, 0.0, 1.0)
	elif game_mgr.puck.carrier == self: a += sin(anim_phase * 1.4) * 0.14  # stickhandling
	var d = Vector2.from_angle(a); var tip = hand + d * (19.0 + (7.0 if check_timer > 0.0 else 0.0)) + (Vector2(0, 5.5) if not cheer else Vector2.ZERO)
	draw_line(hand - d * 7.0, tip, OUT, 4.6); draw_line(hand - d * 7.0, tip, Color("b98d4f"), 2.6)
	var blade = tip + d.rotated(0.5) * 7.5; draw_line(tip, blade, OUT, 6.0); draw_line(tip, blade, Style.BONE, 3.6); draw_line(tip.lerp(blade, 0.3), tip.lerp(blade, 0.8), OUT, 2.0)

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
	draw_circle(Vector2(0, -5), 33.0, Color(outer, 0.10))
	var full = game_mgr.UNSTOPPABLE["duration"] if mine else game_mgr.RIVAL["duration"]
	draw_arc(Vector2(0, -5), 33.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(t / full, 0.0, 1.0), 32, inner, 3.0)

func _draw_goalie() -> void:
	flip = signf(facing_dir.x) if absf(facing_dir.x) > 0.1 else flip
	var pose = goalie_save_pose; var y = sin(idle_phase) * 0.5; var drop = 4.0 if pose > 0 else 0.0
	draw_set_transform(Vector2(0, drop * DRAW_SCALE), 0.0, Vector2(DRAW_SCALE * flip, DRAW_SCALE))
	var pad = Style.BONE
	_limb(Vector2(-7, -4), Vector2(-15, 8), Color("b98d4f"), 2.6)
	if pose == 2:  # stacked pads
		for py in [-1.0, 6.0]: _shape([Vector2(-12, py - 3), Vector2(19, py - 3), Vector2(21, py), Vector2(19, py + 3), Vector2(-12, py + 3)], pad); draw_line(Vector2(-4, py), Vector2(14, py), primary_color, 2.0)
	elif pose > 0:  # butterfly
		for sx in [-1.0, 1.0]: _shape([Vector2(sx * 2, 0), Vector2(sx * 19, 4), Vector2(sx * 19, 9), Vector2(sx * 2, 8)], pad); draw_line(Vector2(sx * 5, 5), Vector2(sx * 16, 6.6), primary_color, 2.2)
	else:
		for sx in [-1.0, 1.0]: _shape([Vector2(sx * 1.4, -3), Vector2(sx * 9.6, -3), Vector2(sx * 10.6, 11), Vector2(sx * 2.0, 11)], pad); draw_line(Vector2(sx * 6, -1), Vector2(sx * 6.4, 9), primary_color, 2.6); draw_line(Vector2(sx * 2.4, 4), Vector2(sx * 10, 4), secondary_color.lightened(0.15), 1.4)
	_shape([Vector2(-10.5, -16 + y), Vector2(10.5, -16 + y), Vector2(12.5, -7 + y), Vector2(10.5, 0.5), Vector2(-10.5, 0.5), Vector2(-12.5, -7 + y)], primary_color)
	draw_colored_polygon(PackedVector2Array([Vector2(-11.8, -5 + y), Vector2(11.8, -5 + y), Vector2(11, -2), Vector2(-11, -2)]), trim_color)
	draw_colored_polygon(PackedVector2Array([Vector2(-10.5, -16 + y), Vector2(-6, -16 + y), Vector2(-7, 0.5), Vector2(-10.5, 0.5), Vector2(-12.5, -7 + y)]), Color(0, 0.03, 0.05, 0.26))
	_shape([Vector2(-18, -12 + y), Vector2(-10.5, -12 + y), Vector2(-10.5, -2 + y), Vector2(-18, -2 + y)], pad); draw_line(Vector2(-16, -7 + y), Vector2(-12, -7 + y), secondary_color.lightened(0.15), 2.0)  # blocker
	var g = Vector2(15, (-20.0 if pose == 3 else -8.0) + y); draw_circle(g, 7.4, OUT); draw_circle(g, 5.9, secondary_color.lightened(0.14)); draw_arc(g, 5.0, -0.6, 2.6, 12, trim_color, 1.8); draw_circle(g + Vector2(-0.6, 0.4), 2.6, OUT)
	# skull-painted mask
	var h = Vector2(1.2, -22 + y); draw_circle(h, 8.6, OUT); draw_circle(h, 7.1, trim_color if trim_color.get_luminance() > 0.5 else Style.BONE); draw_arc(h, 6.2, PI * 1.1, PI * 1.9, 12, primary_color if primary_color.get_luminance() > 0.03 else Color(0.3, 0.3, 0.3), 2.4)
	for ex in [-1.6, 3.4]: draw_circle(h + Vector2(ex, 0.4), 2.1, OUT); draw_circle(h + Vector2(ex + 0.3, 0.4), 1.0, Color(0.55, 1.0, 0.45))
	for bx in [-1.4, 1.0, 3.4]: draw_line(h + Vector2(bx, 3.4), h + Vector2(bx, 6.2), OUT, 1.1)
