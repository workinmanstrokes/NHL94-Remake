extends Camera2D

const BASE_ZOOM: float = 1.5
var game_mgr: Node2D = null
var trauma: float = 0.0   # 0-1, the shake is its square so small hits stay small
var punch: float = 0.0    # brief zoom-in on big moments
var clock: float = 0.0
var noise: FastNoiseLite = FastNoiseLite.new()

func _ready() -> void:
	zoom = Vector2.ONE * BASE_ZOOM; noise.frequency = 1.0

func add_shake(amount: float) -> void:
	trauma = minf(1.0, maxf(trauma, sqrt(amount / 18.0)))

func add_punch(amount: float) -> void:
	punch = maxf(punch, amount)

func _process(delta: float) -> void:
	if not game_mgr or not game_mgr.puck: return
	clock += delta
	if game_mgr.state == game_mgr.GameState.MENU:
		global_position = Vector2(sin(clock * 0.10) * 420.0, sin(clock * 0.07) * 90.0 - 60.0)
		zoom = Vector2.ONE * 1.25; offset = Vector2.ZERO; return
	var puck = game_mgr.puck
	var human = game_mgr.active_human
	var focus = puck.global_position
	if human and is_instance_valid(human):
		focus = puck.global_position.lerp(human.global_position, 0.28)
	var lead = Vector2.ZERO
	if puck.carrier and is_instance_valid(puck.carrier):
		var attack_dir = 1.0 if puck.carrier.team_id == 0 else -1.0
		lead = puck.carrier.velocity * 0.42 + Vector2(attack_dir * 135.0, puck.carrier.facing_dir.y * 55.0)
	else:
		lead = puck.velocity * 0.32
	var target = focus + lead
	if game_mgr.state == game_mgr.GameState.ZAMBONI_INTERMISSION: target = Vector2(clampf(game_mgr.zamboni_pos.x * 0.7, -620.0, 620.0), -140.0)  # watch the hearse go by
	target.x = clamp(target.x, -760.0, 760.0)  # far enough that the net clears the touch buttons
	target.y = clamp(target.y, -215.0, 205.0)
	global_position = global_position.lerp(target, 1.0 - exp(-7.2 * delta))
	punch = move_toward(punch, 0.0, 0.35 * delta)
	var charge = human.shot_charge * 0.05 if human and human.is_charging_shot else 0.0
	zoom = zoom.lerp(Vector2.ONE * (BASE_ZOOM + punch + charge), 1.0 - exp(-9.0 * delta))
	trauma = move_toward(trauma, 0.0, 2.2 * delta)
	var s = trauma * trauma * 17.0 * Settings.get_value("shake")
	offset = Vector2(noise.get_noise_2d(clock * 31.0, 0.0), noise.get_noise_2d(0.0, clock * 31.0)) * s * 1.6
