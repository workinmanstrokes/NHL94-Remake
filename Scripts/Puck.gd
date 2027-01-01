extends CharacterBody2D

var carrier: Node2D = null
var last_team: int = -1
var pass_in_flight: bool = false
var one_timer_window: float = 0.0
var is_shot_on_goal: bool = false
var start_x_launch: float = 0.0
var trail_points: Array = []
var launch_pos: Vector2 = Vector2.ZERO; var is_one_timer: bool = false; var is_grave: bool = false; var shooter: Node2D = null

const ICE_FRICTION: float = 175.0
const BOUNCE_RESTITUTION: float = 0.76

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1

func _physics_process(delta: float) -> void:
	if one_timer_window > 0.0:
		one_timer_window -= delta
		if one_timer_window <= 0.0: pass_in_flight = false
	if carrier and is_instance_valid(carrier):
		var stick_pos = carrier.global_position + carrier.facing_dir * 31.0 + Vector2(0, 9)
		global_position = global_position.lerp(stick_pos, 0.62)
		velocity = carrier.velocity
		trail_points.clear()
	else:
		if velocity.length() > 380.0:
			trail_points.push_front(global_position)
			if trail_points.size() > 7: trail_points.pop_back()
		elif trail_points.size() > 0:
			trail_points.pop_back()
		velocity = velocity.move_toward(Vector2.ZERO, ICE_FRICTION * delta)
		var col = move_and_collide(velocity * delta)
		if col:
			velocity = velocity.bounce(col.get_normal()) * BOUNCE_RESTITUTION
			is_shot_on_goal = false
			var collider = col.get_collider()
			if collider and collider.is_in_group("GoalPosts"):
				AudioManager.play_sfx("post_ping", 1.0); get_tree().call_group("fx", "sparks", global_position, 12, Style.LANTERN)
				Settings.buzz(65)
			else:
				AudioManager.play_sfx("boards", clamp(velocity.length() / 900.0, 0.08, 0.9))
	queue_redraw()

func launch(dir: Vector2, speed: float, is_pass: bool, from_team: int, shot_on_net: bool = false) -> void:
	carrier = null
	last_team = from_team
	start_x_launch = global_position.x; launch_pos = global_position; is_one_timer = false; is_grave = false
	velocity = dir.normalized() * speed
	pass_in_flight = is_pass
	one_timer_window = 0.60 if is_pass else 0.0
	is_shot_on_goal = shot_on_net

func _draw() -> void:
	var hot = is_grave; var n = trail_points.size()
	if n > 1:  # tapered streak
		for i in range(n - 1):
			var k = 1.0 - float(i) / n
			draw_line(trail_points[i] - global_position, trail_points[i + 1] - global_position, Color(1.0, 0.45, 0.06, 0.75 * k) if hot else Color(0.80, 1.0, 0.70, 0.50 * k), (20.0 if hot else 11.0) * k)
	var glow = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
	draw_circle(Vector2.ZERO, 15.0 + 2.0 * glow, Color(1.0, 0.45, 0.05, 0.50) if hot else Color(0.62, 0.96, 0.36, 0.20 + 0.07 * glow))
	draw_set_transform(Vector2(1, 5), 0.0, Vector2(1.25, 0.7)); draw_circle(Vector2.ZERO, 8.0, Color(0, 0.03, 0.04, 0.45))
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.72)); draw_circle(Vector2.ZERO, 9.4, Color(0.74, 1.0, 0.46) if not hot else Color(1.0, 0.80, 0.35)); draw_circle(Vector2.ZERO, 7.8, Color(0.02, 0.03, 0.03))
	draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.0, 0.72)); draw_circle(Vector2.ZERO, 7.8, Color(0.13, 0.15, 0.15)); draw_circle(Vector2.ZERO, 5.0, Color(0.08, 0.09, 0.09)); draw_arc(Vector2.ZERO, 6.5, PI * 1.05, PI * 1.55, 8, Color(1, 1, 1, 0.55), 1.4)
	draw_set_transform(Vector2.ZERO)
