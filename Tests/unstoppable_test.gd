extends SceneTree
# Run: godot --headless --fixed-fps 120 -s res://Tests/unstoppable_test.gd
var g: Node2D
var fails: int = 0

func _initialize() -> void:
	_run()

func Settings_node() -> Node:
	return root.get_node("Settings")

func ok(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond: fails += 1

func frames(n: int) -> void:
	for i in range(n): await physics_frame
	await process_frame

# Puts everyone far from the action, frozen, with the human at centre ice.
func reset() -> void:
	if g.state == g.GameState.MENU or g.state == g.GameState.GAME_OVER: g.menu.close(); g.start_match("OOZ", "BRN")
	g.end_unstoppable(); g._enter_faceoff(Vector2.ZERO, ""); g.state = g.GameState.PLAY
	g.period_clock = 120.0; g.auto_switch_cd = 9999.0; g.hitstop_timer = 0.0; Engine.time_scale = 1.0
	g.joy_vector = Vector2.ZERO; g.btn_c_held = false; g.unstoppable_meter = 0.0; g.powerplay_team = -1; g.end_rival(); g.rival_meter = 0.0
	for s in g.get_all_skaters():
		s.check_timer = 0.0; s.check_recovery = 0.0; s.pickup_cooldown = 0.0; s.stunned_timer = 0.0; s.velocity = Vector2.ZERO
		if s != g.active_human and not s.is_goalie: s.global_position = Vector2(-700, -300 + 60 * s.get_index()); s.stunned_timer = 9999.0
	g.active_human.global_position = Vector2(0, 0); g.puck.velocity = Vector2.ZERO; g.puck.carrier = g.active_human

func start() -> bool:
	g.unstoppable_meter = 1.0
	return g.try_start_unstoppable()

func touch(pos: Vector2, idx: int, down: bool) -> void:
	var e = InputEventScreenTouch.new(); e.position = pos; e.index = idx; e.pressed = down; g._input(e)

func top_speed(on: bool, rage: bool) -> float:
	reset(); g.active_human.global_position = Vector2(-600, 0); g.rage_meter = 1.0; g.btn_c_held = rage
	if on: start()
	g.joy_vector = Vector2.RIGHT; await frames(170)
	return g.active_human.velocity.length()

func _run() -> void:
	await process_frame
	g = load("res://Scenes/MainRink.tscn").instantiate(); root.add_child(g)
	await frames(2)
	reset(); var h = g.active_human
	g.unstoppable_meter = 0.9; ok(not g.try_start_unstoppable(), "won't start before the meter is full")
	var base = await top_speed(false, false); var up = await top_speed(true, false); var both = await top_speed(true, true)
	ok(absf(up / base - 1.25) < 0.02, "speed is +25%% (x%.2f)" % (up / base))
	ok(absf(both / base - 1.45) < 0.02, "with Rage it is capped (x%.2f)" % (both / base))
	reset(); start(); var n = 0
	while g.unstoppable_timer > 0.0 and n < 2000: await process_frame; n += 1
	ok(absf(n / 120.0 - 5.0) < 0.05, "lasts 5 seconds (%.2f)" % (n / 120.0))
	await frames(3)
	ok(h.collision_mask == 3 and not h.is_unstoppable(), "collision goes back to normal")
	var after = await top_speed(false, false); ok(absf(after - base) < 1.0, "top speed goes back to normal")

	# an opponent's body check, without and with the power-up
	for on in [false, true]:
		reset(); var foe = g.away_skaters[0]
		if on: start(); g.unstoppable_hit[foe] = true  # already plowed once: must still not be able to hurt us
		foe.stunned_timer = 0.0; foe.global_position = Vector2(30, 0); foe.facing_dir = Vector2.LEFT; foe.start_body_check(); foe._check_body_collisions()
		if on: ok(h.stunned_timer <= 0.0 and g.puck.carrier == h, "a check does nothing to you while active")
		else: ok(h.stunned_timer > 0.0 and g.puck.carrier == foe, "a check normally floors you and takes the puck")

	reset(); var foe2 = g.away_skaters[1]; foe2.global_position = Vector2(120, 0); foe2.stunned_timer = 0.6; start(); g.joy_vector = Vector2.RIGHT
	await frames(150)
	ok(g.unstoppable_hit.has(foe2) and h.global_position.x > foe2.global_position.x + 60.0 and absf(foe2.global_position.y) > 40.0, "knocks an opponent aside and leaves them behind")
	ok(g.puck.carrier == h, "keeps the puck after the hit")
	foe2.stunned_timer = 0.0; h.global_position = foe2.global_position; h._plow_opponents()
	ok(foe2.stunned_timer <= 0.0, "the same opponent is only plowed once")
	reset(); foe2.global_position = Vector2(20, 0); g.puck.carrier = foe2; start(); await frames(2)
	ok(g.puck.carrier == h, "plowing the puck carrier takes the puck")
	reset(); start(); h.stunned_timer = 0.9; await frames(2); ok(h.stunned_timer <= 0.0, "breaks out of a stun")
	reset(); start(); g.add_unstoppable(0.5); ok(g.unstoppable_meter == 0.0, "meter can't refill while active")
	g.unstoppable_meter = 1.0; var tl = g.unstoppable_timer; g.try_start_unstoppable(); ok(g.unstoppable_timer == tl, "can't be stacked")

	# boards, in every direction, with Rage held
	var inside = true
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2(1, 1), Vector2(-1, -1)]:
		reset(); h.global_position = Vector2(500 * sign(d.x + 0.01), 200); g.puck.carrier = null; g.puck.global_position = Vector2(0, -350); g.rage_meter = 1.0; g.btn_c_held = true; start(); g.joy_vector = d.normalized(); await frames(400)
		if absf(h.global_position.x) > 1101 or absf(h.global_position.y) > 441: inside = false
	ok(inside, "never goes through the boards")

	# skating straight at the goalie: his body must still block you
	var walked_in = 0
	for i in range(30):
		reset(); h.global_position = Vector2(700, 0); g.puck.global_position = Vector2(720, 0); start(); g.joy_vector = Vector2.RIGHT.rotated(randf_range(-0.12, 0.12))
		for f in range(300):
			await physics_frame
			if g.state == g.GameState.GOAL_CELEBRATION: walked_in += 1; break
	ok(walked_in == 0, "can't skate straight through the goalie (%d of 30 got in)" % walked_in)

	# finisher, smash streak, rival
	reset(); start(); g.execute_shot(h, 0.8); ok(g.puck.is_grave and g.unstoppable_timer == 0.0, "a shot while active is a Grave Breaker and uses up the power")
	reset(); g.execute_shot(h, 0.8); var plain = g.away_skaters.filter(func(s): return s.is_goalie)[0].save_chance(g.puck); g.puck.is_grave = true
	ok(g.away_skaters.filter(func(s): return s.is_goalie)[0].save_chance(g.puck) < plain, "Grave Breaker is harder to save")
	reset(); start(); var five = g.away_skaters.filter(func(s): return not s.is_goalie); var before = g.unstoppable_timer
	for s in five: s.global_position = Vector2(15, 0)
	h._plow_opponents(); ok(g.unstoppable_hit.size() == 5 and absf(g.unstoppable_timer - before - 1.5) < 0.01, "each smash adds 0.3 s, 5 at most")
	reset(); var rv = g.away_skaters[0]; rv.stunned_timer = 0.0; rv.global_position = Vector2(20, 0); g.puck.carrier = rv; g.start_rival(rv); rv._plow_opponents()
	ok(rv.is_unstoppable() and h.stunned_timer > 0.0, "an unstoppable rival knocks you down")
	reset(); rv.stunned_timer = 0.0; g.start_rival(rv); h.global_position = Vector2(0, 0); rv.global_position = Vector2(28, 0); h.facing_dir = Vector2.RIGHT; h.start_body_check(); h._check_body_collisions(); ok(rv.stunned_timer <= 0.0, "a rival shrugs off a normal check")
	reset(); rv.stunned_timer = 0.0; rv.global_position = Vector2(20, 0); g.puck.carrier = rv; g.start_rival(rv); start(); h._plow_opponents()
	ok(g.rival_timer == 0.0 and rv.stunned_timer > 1.0 and g.puck.carrier == h and h.stunned_timer <= 0.0, "you win a power clash")
	reset(); g.start_rival(rv); g.state = g.GameState.GOAL_CELEBRATION; await process_frame; await process_frame; ok(g.rival_timer == 0.0 and not rv.is_unstoppable(), "rival power ends on a goal")
	reset(); touch(g.btn_c_rect.get_center(), 3, true); touch(Vector2(900, 300), 3, false); ok(not g.btn_c_held, "RAGE lets go even if the finger slid off")
	reset(); touch(g.joy_center, 0, true); touch(g.btn_b_rect.get_center(), 1, true); touch(g.joy_center, 0, false); ok(g.active_human.is_charging_shot, "lifting the stick thumb doesn't fire the shot"); touch(g.btn_b_rect.get_center(), 1, false)

	reset(); start(); g._trigger_goal_celebration("", 1); ok(not h.is_unstoppable(), "off the instant a goal is scored")
	await process_frame; await process_frame; ok(g.unstoppable_timer == 0.0, "goal clears the timer")
	reset(); start(); g.period_clock = 0.0; await process_frame; await process_frame; ok(g.unstoppable_timer == 0.0, "period end clears it")
	reset(); start(); g.start_match(g.home_key, g.away_key); h = g.active_human; ok(g.unstoppable_timer == 0.0 and g.unstoppable_meter == 0.0, "new game resets timer and meter")
	reset(); start(); paused = true; var t0 = g.unstoppable_timer
	for i in range(60): await process_frame
	ok(g.unstoppable_timer == t0, "pausing freezes the timer"); paused = false
	reset(); start(); var mate = g.home_skaters[2]; g._set_active_human(mate); ok(mate.is_unstoppable() and not h.is_unstoppable(), "follows whoever you control")

	reset(); g.unstoppable_meter = 1.0; touch(g.btn_b_rect.get_center(), 1, true); touch(g.btn_u_rect.get_center(), 2, true)
	ok(g.unstoppable_timer > 0.0, "the button starts it"); touch(g.btn_u_rect.get_center(), 2, false)
	ok(g.active_human.is_charging_shot, "lifting that finger doesn't fire a charging shot")
	touch(g.btn_b_rect.get_center(), 1, false); ok(g.puck.carrier == null, "can still shoot while active")
	for b in [g.btn_a_rect, g.btn_b_rect, g.btn_c_rect]:
		ok(b.get_center().distance_to(g.btn_u_rect.get_center()) > (b.size.x + g.btn_u_rect.size.x) * 0.47 and not b.intersects(g.btn_u_rect), "button doesn't overlap its neighbour")
	# --- 3.0 systems ---
	await frames(2)
	g.menu.show_title(); ok(g.menu.page_name == "title", "title opens")
	g.menu.show_teams(); await frames(4); var was = g.menu.pick_home; g.menu.cycle(0, 1); ok(g.menu.pick_home != was and g.menu.pick_home != g.menu.pick_away, "team select moves and never mirrors the rival")
	for i in range(20): g.menu.cycle(1, 1)
	ok(g.menu.pick_home != g.menu.pick_away, "rival select never lands on your team")
	g.menu.close(); g.start_match("FLR", "SCB"); await frames(3)
	ok(g.home_abbr == "FLR" and g.away_abbr == "SCB" and g.home_skaters.size() == 6 and g.away_skaters.size() == 6 and g.y_sort_layer.get_child_count() == 13, "a new match swaps both teams cleanly")
	g.state = g.GameState.PLAY; g.joy_vector = Vector2.RIGHT; g.menu.open_pause(); var clock0 = g.period_clock
	for i in range(30): await process_frame
	ok(paused and g.period_clock == clock0 and g.joy_vector == Vector2.ZERO, "pause stops the clock and lets go of the stick")
	g.menu.back_to = "pause"; g.menu.show_options(); g.menu.go_back(); ok(g.menu.page_name == "pause", "options returns to pause"); g.menu.go_back(); ok(not paused and g.menu.page_name == "", "back resumes the match")
	var q0 = Settings_node().get_value("quality")
	for q in [0, 1, 2]: Settings_node().set_value("quality", q); g.fx.clear_all(); g.fx.goo(Vector2.ZERO, Vector2.RIGHT, 999); ok(g.fx.bits.size() == g.fx.CAPS[q], "effects stay capped at quality %d" % q)
	Settings_node().set_value("quality", q0)
	var saved = ConfigFile.new(); ok(saved.load("user://settings.cfg") == OK and saved.get_value("options", "quality") == q0, "options are saved to the device")
	reset(); touch(Vector2(430, 520), 5, true); ok(g.joy_center == Vector2(430, 520), "the stick appears under the thumb"); touch(Vector2(430, 520), 5, false); ok(g.joy_center == g.joy_rest and g.joy_vector == Vector2.ZERO, "and goes home when released")
	var held_in = true
	for c in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		reset(); g.puck.carrier = null; g.puck.global_position = c * Vector2(880, 260); g.puck.launch(c, 1400.0, false, 0); g.active_human.global_position = c * Vector2(760, 200); g.joy_vector = c.normalized(); await frames(240)
		for body in [g.puck, g.active_human]:
			var p = body.global_position.abs() - Vector2(930, 270)
			if body.global_position.abs().x > 1101 or body.global_position.abs().y > 441 or (p.x > 0 and p.y > 0 and p.length() > 176): held_in = false
	ok(held_in, "nothing gets through the rounded corners")
	reset(); g.period = 3; g.home_score = 2; g.away_score = 1; g.period_clock = 0.0; await frames(3); ok(g.state == g.GameState.GAME_OVER and g.menu.page_name == "results", "the final whistle shows the results")
	print("\n%s" % ("ALL PASSED" if fails == 0 else "%d FAILED" % fails))
	Engine.time_scale = 1.0; quit(1 if fails else 0)
