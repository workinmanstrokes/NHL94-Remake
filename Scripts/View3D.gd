extends Node3D

## 3D picture of the match. The 2D game (GameManager, Skater, Puck) still owns
## rules, physics, AI and input; this node only reads it, once per frame.
## 36 match units are one metre; 2D y (down) is 3D z (towards the camera).

const ZombieScript = preload("res://Scripts/Zombie3D.gd")
const IceSheetScript = preload("res://Scripts/IceSheet.gd")

const UNIT := 1.0 / 36.0
const HALF_X := 1100.0 * UNIT
const HALF_Z := 440.0 * UNIT
const SKINS: Array[Color] = [Color("#8FC07A"), Color("#A9A2C4")]
const SLIME := Color("#8CFF4A")

const CAM_FOV := 42.0
const CAM_OFFSET := Vector3(0.0, 12.0, 13.6)
# Wide enough that the puck stays in the picture in every corner of the rink.
const CAM_LIMIT := Vector2(800.0, 240.0)

var gm: Node2D = null
var cam: Camera3D = null
var focus: Vector2 = Vector2.ZERO
var zombies: Dictionary = {}
var puck_node: Node3D = null
var trail: Array[MeshInstance3D] = []
var spray: MultiMeshInstance3D = null
var human_ring: MeshInstance3D = null
var pass_ring: MeshInstance3D = null
var faceoff_ring: MeshInstance3D = null
var faceoff_mat: StandardMaterial3D = null
var aim: Node3D = null
var hearse: Node3D = null
var lamps: Array[OmniLight3D] = []
var lamp_mats: Array[StandardMaterial3D] = []
var crowd: Array[MultiMeshInstance3D] = []
var hit_burst: CPUParticles3D = null
var goal_burst: CPUParticles3D = null
var time: float = 0.0
var goal_shown: bool = false

func setup(manager: Node2D) -> void:
	gm = manager
	_build_world()
	_build_rink()
	_build_stands()
	_build_graveyard()
	_build_actors()

func to3(p: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(p.x * UNIT, height, p.y * UNIT)

# --- every frame -----------------------------------------------------------

func _process(delta: float) -> void:
	if gm == null:
		return
	visible = gm.app_mode == gm.AppMode.MATCH
	if not visible or gm.paused or gm.puck == null or not is_instance_valid(gm.puck):
		return
	time += delta
	var celebrating: bool = gm.state == gm.GameState.GOAL_CELEBRATION
	_sync_zombies(delta, celebrating)
	_sync_puck()
	_sync_markers()
	_sync_effects(celebrating)
	_sync_camera(delta)

func _sync_zombies(delta: float, celebrating: bool) -> void:
	var seen: Dictionary = {}
	for s: Node2D in gm.get_all_skaters():
		var id: int = s.get_instance_id()
		seen[id] = true
		if not zombies.has(id):
			var fresh: Node3D = ZombieScript.new()
			fresh.name = "Zombie" + str(s.name)
			add_child(fresh)
			fresh.setup(s, SKINS[int(s.team_id) % SKINS.size()])
			zombies[id] = fresh
		var z: Node3D = zombies[id]
		z.position = to3(s.global_position)
		var cheers: bool = celebrating and s.team_id == gm.last_scoring_team
		if z.sync(delta, cheers):
			hit_burst.position = to3(s.global_position, 1.0)
			hit_burst.restart()
	for id: int in zombies.keys():
		if not seen.has(id):
			zombies[id].queue_free()
			zombies.erase(id)

func _sync_puck() -> void:
	puck_node.position = to3(gm.puck.global_position, 0.05)
	var points: Array = gm.puck.trail_points
	for i: int in range(trail.size()):
		trail[i].visible = i < points.size()
		if i < points.size():
			trail[i].position = to3(points[i], 0.08)

func _sync_markers() -> void:
	var human: Node2D = gm.active_human
	var has_human: bool = human != null and is_instance_valid(human)
	human_ring.visible = has_human
	aim.visible = has_human and human.is_charging_shot
	if has_human:
		human_ring.position = to3(human.global_position, 0.05)
		var side: float = 1.0 if human.team_id == 0 else -1.0
		var dir: Vector2 = Vector2(side, clampf(human.facing_dir.y * 0.45, -0.4, 0.4)).normalized()
		aim.position = to3(human.global_position, 0.06)
		aim.rotation.y = atan2(dir.x, dir.y)
	var mate: Node2D = gm.pass_target_mate
	pass_ring.visible = mate != null and is_instance_valid(mate) and gm.state == gm.GameState.PLAY
	if pass_ring.visible:
		pass_ring.position = to3(mate.global_position, 0.05)
	faceoff_ring.visible = gm.state == gm.GameState.FACEOFF
	if faceoff_ring.visible:
		var radius: float = clampf(gm.state_timer / 1.65, 0.1, 1.0) * 85.0 * UNIT
		faceoff_ring.position = to3(gm.faceoff_pos, 0.07)
		faceoff_ring.scale = Vector3(radius, 1.0, radius)
		var tint: Color = Color("#3DFF6A") if gm.state_timer < 0.62 else Color("#FFD23A")
		faceoff_mat.albedo_color = tint
		faceoff_mat.emission = tint
	hearse.visible = gm.state == gm.GameState.INTERMISSION
	if hearse.visible:
		hearse.position = to3(gm.resurfacer_pos)

func _sync_effects(celebrating: bool) -> void:
	var drops: Array = gm.ice_sprays
	var count: int = mini(drops.size(), spray.multimesh.instance_count)
	spray.multimesh.visible_instance_count = count
	for i: int in range(count):
		var life: float = clampf(float(drops[i]["life"]) / 0.28, 0.0, 1.0)
		var size: Basis = Basis.IDENTITY.scaled(Vector3.ONE * (0.5 + life))
		spray.multimesh.set_instance_transform(i, Transform3D(size, to3(drops[i]["pos"], 0.10 + (1.0 - life) * 0.35)))
	for i: int in range(lamps.size()):
		# lamp 0 hangs over the left net, where the away team scores
		var lit: bool = celebrating and i == (1 if gm.last_scoring_team == 0 else 0)
		var pulse: float = 0.35 + 0.65 * absf(sin(time * 9.0)) if lit else 0.0
		lamps[i].light_energy = pulse * 7.0
		lamp_mats[i].emission_energy_multiplier = 0.15 + pulse * 4.0
	if celebrating and not goal_shown:
		goal_burst.position = Vector3((990.0 if gm.last_scoring_team == 0 else -990.0) * UNIT, 0.6, 0.0)
		goal_burst.restart()
	goal_shown = celebrating
	var energy: float = 0.34 if celebrating else 0.09
	var pace: float = 10.0 if celebrating else 3.2
	for i: int in range(crowd.size()):
		crowd[i].position.y = absf(sin(time * pace + float(i) * 1.7)) * energy

func _sync_camera(delta: float) -> void:
	var puck: Node2D = gm.puck
	var target: Vector2 = puck.global_position
	if gm.active_human != null and is_instance_valid(gm.active_human):
		target = target.lerp(gm.active_human.global_position, 0.28)
	target += puck.velocity * 0.22
	target.x = clampf(target.x, -CAM_LIMIT.x, CAM_LIMIT.x)
	target.y = clampf(target.y, -CAM_LIMIT.y, CAM_LIMIT.y)
	focus = focus.lerp(target, 1.0 - exp(-5.5 * delta))
	var shake: float = float(gm.cam.shake_amount) * 0.016
	var jolt: Vector3 = Vector3(randf_range(-shake, shake), randf_range(-shake, shake), 0.0)
	cam.position = to3(focus) + CAM_OFFSET + jolt

## Called by the HUD: name, shot power and turbo of the player's skater.
func draw_overlay(canvas: CanvasItem) -> void:
	var human: Node2D = gm.active_human
	if human == null or not is_instance_valid(human) or gm.paused:
		return
	var font: Font = ThemeDB.fallback_font
	var feet: Vector2 = cam.unproject_position(to3(human.global_position + Vector2(0, 16)))
	var top: Vector2 = cam.unproject_position(to3(human.global_position, 2.5))
	var plate: String = "#%s %s" % [human.jersey_num, human.player_name]
	draw_label(canvas, font, feet + Vector2(-140, 34), plate)
	if human.is_charging_shot:
		_bar(canvas, top + Vector2(0, -20), float(human.shot_charge), Color("#FF5A2A"))
	if human.turbo_meter < 1.0:
		_bar(canvas, top, float(human.turbo_meter), Color("#38A6FF"))

func draw_label(canvas: CanvasItem, font: Font, at: Vector2, text: String) -> void:
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 280, 24, 8, Color(0.02, 0.04, 0.05, 0.9))
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 280, 24, Color("#F4FFE9"))

func _bar(canvas: CanvasItem, center: Vector2, value: float, color: Color) -> void:
	canvas.draw_rect(Rect2(center.x - 47, center.y - 7, 94, 14), Color(0.02, 0.03, 0.05, 0.85), true)
	canvas.draw_rect(Rect2(center.x - 45, center.y - 5, 90.0 * clampf(value, 0.0, 1.0), 10), color, true)

# --- building --------------------------------------------------------------

func _build_world() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0A1218")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8FB4C4")
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("#1C3A34")
	env.fog_density = 0.008
	env.glow_enabled = true
	env.glow_intensity = 0.55
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "World"
	world.environment = env
	add_child(world)

	var moon: DirectionalLight3D = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color("#DCEBFF")
	moon.light_energy = 0.58
	moon.rotation_degrees = Vector3(-62.0, -28.0, 0.0)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 48.0
	add_child(moon)
	for spot: Array in [[-17.0, -9.0, Color("#7DFF6A")], [17.0, -9.0, Color("#FF9A3A")]]:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = Vector3(float(spot[0]), 5.0, float(spot[1]))
		lamp.light_color = spot[2]
		lamp.light_energy = 1.7
		lamp.light_specular = 0.1
		lamp.omni_range = 15.0
		add_child(lamp)

	cam = Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = CAM_FOV
	cam.far = 120.0
	add_child(cam)
	cam.position = CAM_OFFSET
	cam.rotation.x = -atan2(CAM_OFFSET.y, CAM_OFFSET.z + 1.4)
	cam.current = true

func _build_rink() -> void:
	var paint: SubViewport = SubViewport.new()
	paint.name = "IcePaint"
	paint.size = Vector2i(2200, 880)
	paint.disable_3d = true
	paint.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(paint)
	var sheet: Node2D = IceSheetScript.new()
	sheet.position = Vector2(1100, 440)
	paint.add_child(sheet)
	var ice: StandardMaterial3D = StandardMaterial3D.new()
	ice.albedo_texture = paint.get_texture()
	ice.roughness = 0.32
	ice.metallic_specular = 0.6
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(HALF_X * 2.0, HALF_Z * 2.0)
	_mesh(self, plane, Vector3.ZERO, ice)
	_box(self, Vector3(120.0, 0.2, 80.0), Vector3(0.0, -0.16, 0.0), _mat(Color("#17231F")))

	var white: StandardMaterial3D = _mat(Color("#D9DDD2"))
	var kick: StandardMaterial3D = _mat(Color("#D9A81E"))
	var cap: StandardMaterial3D = _mat(Color("#8E1F2A"))
	var glass: StandardMaterial3D = _glow(Color(0.65, 1.0, 0.85, 0.09), 0.0)
	# The near boards are low, so that they never hide the puck.
	for wall: Array in [
		[Vector3(0, 0, -HALF_Z - 0.1), Vector3(HALF_X * 2.0 + 0.4, 1.1, 0.2), true],
		[Vector3(0, 0, HALF_Z + 0.1), Vector3(HALF_X * 2.0 + 0.4, 0.5, 0.2), false],
		[Vector3(-HALF_X - 0.1, 0, 0), Vector3(0.2, 1.1, HALF_Z * 2.0), true],
		[Vector3(HALF_X + 0.1, 0, 0), Vector3(0.2, 1.1, HALF_Z * 2.0), true],
	]:
		var at: Vector3 = wall[0]
		var size: Vector3 = wall[1]
		_box(self, size, at + Vector3(0, size.y * 0.5, 0), white)
		_box(self, Vector3(size.x + 0.04, 0.2, size.z + 0.04), at + Vector3(0, 0.1, 0), kick)
		_box(self, Vector3(size.x + 0.08, 0.08, size.z + 0.08), at + Vector3(0, size.y, 0), cap)
		if wall[2]:
			var pane: MeshInstance3D = _box(self, Vector3(size.x, 1.5, 0.04) if size.x > 1.0 else Vector3(0.04, 1.5, size.z), at + Vector3(0, size.y + 0.75, 0), glass)
			pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x: float in [-18.0, -6.0, 6.0, 18.0]:
		_sign("THE CRYPT", Vector3(x, 0.66, -HALF_Z + 0.03), 0.0060, Color("#24402F"))
	for side: float in [-1.0, 1.0]:
		_build_net(side)
		_build_lamp(side)

func _build_net(side: float) -> void:
	var bone: StandardMaterial3D = _mat(Color("#C22A33"))
	var web: StandardMaterial3D = _glow(Color(0.92, 0.97, 1.0, 0.26), 0.0)
	var x: float = side * 990.0 * UNIT
	var back: float = side * 1036.0 * UNIT
	var half: float = 54.0 * UNIT
	var half_back: float = 42.0 * UNIT
	var tall: float = 1.35
	for z: float in [-1.0, 1.0]:
		_rod(Vector3(x, 0.0, z * half), Vector3(x, tall, z * half), 0.07, bone)
		_rod(Vector3(back, 0.05, z * half_back), Vector3(x, 0.06, z * half), 0.04, bone)
		_rod(Vector3(back, 0.05, z * half_back), Vector3(x, tall, z * half), 0.04, bone)
	_rod(Vector3(x, tall, -half), Vector3(x, tall + 0.001, half), 0.07, bone)
	_rod(Vector3(back, 0.05, -half_back), Vector3(back, 0.051, half_back), 0.04, bone)
	for i: int in range(1, 9):
		var t: float = float(i) / 9.0
		_rod(Vector3(back, 0.05, lerpf(-half_back, half_back, t)), Vector3(x, tall, lerpf(-half, half, t)), 0.014, web)
	for i: int in range(1, 6):
		var t: float = float(i) / 6.0
		var wide: float = lerpf(half_back, half, t)
		var mid: Vector3 = Vector3(lerpf(back, x, t), lerpf(0.05, tall, t), 0.0)
		_rod(mid + Vector3(0, 0, -wide), mid + Vector3(0, 0.001, wide), 0.014, web)

func _build_lamp(side: float) -> void:
	var at: Vector3 = Vector3(side * (HALF_X + 0.1), 2.9, 0.0)
	var m: StandardMaterial3D = _glow(Color("#FF2A2A"), 0.15)
	_ball(self, 0.28, at, m)
	var light: OmniLight3D = OmniLight3D.new()
	light.position = at + Vector3(-side * 1.2, 0.2, 0.0)
	light.light_color = Color("#FF3030")
	light.omni_range = 13.0
	light.light_energy = 0.0
	add_child(light)
	lamps.append(light)
	lamp_mats.append(m)

func _build_stands() -> void:
	var stone: StandardMaterial3D = _mat(Color("#2C3A3C"))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 13
	var seats: Array[Vector3] = []
	for row: int in range(4):
		var y: float = 0.9 + float(row) * 0.75
		var z: float = -HALF_Z - 1.6 - float(row) * 1.2
		_box(self, Vector3(HALF_X * 2.0 + 6.0, y, 1.2), Vector3(0.0, y * 0.5, z), stone)
		var x: float = -HALF_X - 1.5
		while x < HALF_X + 1.5:
			if rng.randf() < 0.86:
				seats.append(Vector3(x + rng.randf_range(-0.12, 0.12), y, z))
			x += 0.95
	var torso: CapsuleMesh = CapsuleMesh.new()
	torso.radius = 0.26
	torso.height = 0.95
	torso.radial_segments = 8
	torso.rings = 2
	var skull: SphereMesh = SphereMesh.new()
	skull.radius = 0.19
	skull.height = 0.38
	skull.radial_segments = 8
	skull.rings = 4
	var clothes: Array[Color] = [Color("#5E6EF2"), Color("#D4653E"), Color("#4A5A52"), Color("#6E4A72"), Color("#8A7A3A")]
	var skins: Array[Color] = [Color("#86B06E"), Color("#9BB08A"), Color("#A79FBE")]
	# Two halves that bob out of step, each a body mesh and a head mesh.
	for half: int in range(2):
		var mine: Array[Vector3] = []
		for i: int in range(half, seats.size(), 2):
			mine.append(seats[i])
		var group_bodies: MultiMeshInstance3D = _crowd_mesh(torso, mine, 0.47, clothes, rng)
		var group_heads: MultiMeshInstance3D = _crowd_mesh(skull, mine, 1.10, skins, rng)
		remove_child(group_heads)
		group_bodies.add_child(group_heads)
		crowd.append(group_bodies)

func _crowd_mesh(mesh: Mesh, seats: Array[Vector3], lift: float, colors: Array[Color], rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = seats.size()
	for i: int in range(seats.size()):
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, seats[i] + Vector3(0, lift, 0)))
		multi.set_instance_color(i, colors[rng.randi() % colors.size()].darkened(0.25))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = multi
	var m: StandardMaterial3D = _mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## Props behind the end boards. A GLB saved as res://models/<name>.glb takes the
## place of the simple shape built here; without the files nothing is missing.
func _build_graveyard() -> void:
	for side: float in [-1.0, 1.0]:
		_prop("large-crypt", Vector3(side * (HALF_X + 7.5), 0.0, -4.0), -side * 90.0, 1.0)
		for z: float in [-9.0, 2.5, 5.5, 8.5, 11.5]:
			_prop("gravestone", Vector3(side * (HALF_X + 2.4), 0.0, z), -side * 90.0 + z * 3.0, 1.5)
		for z: float in [-10.5, 7.0]:
			_prop("spooky-bare-tree", Vector3(side * (HALF_X + 4.6), 0.0, z), z * 40.0, 1.0)
		_prop("old-street-lamp", Vector3(side * (HALF_X + 1.6), 0.0, -7.0), -side * 90.0, 1.3)
		for z: float in [-HALF_Z - 0.1, HALF_Z + 0.1]:
			_prop("jack-o-lantern", Vector3(side * (HALF_X + 0.1), 1.14 if z < 0.0 else 0.54, z), -side * 45.0, 2.2)

func _prop(file: String, at: Vector3, turn: float, size: float) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = file.to_pascal_case()
	holder.position = at
	holder.rotation_degrees.y = turn
	holder.scale = Vector3.ONE * size
	add_child(holder, true)
	var path: String = "res://models/%s.glb" % file
	if ResourceLoader.exists(path):
		var packed: PackedScene = load(path)
		if packed != null:
			holder.add_child(packed.instantiate())
			return
	var stone: StandardMaterial3D = _mat(Color("#6F7F80"))
	var dark: StandardMaterial3D = _mat(Color("#1D2A2B"))
	match file:
		"large-crypt":
			_box(holder, Vector3(7.0, 3.0, 6.0), Vector3(0, 1.5, 0), stone)
			_box(holder, Vector3(7.8, 0.4, 6.8), Vector3(0, 3.2, 0), dark)
			_box(holder, Vector3(5.0, 0.7, 5.0), Vector3(0, 3.7, 0), stone)
			_box(holder, Vector3(1.7, 2.2, 0.2), Vector3(0, 1.1, 3.0), _glow(Color("#6BE24A"), 1.2))
		"gravestone":
			_box(holder, Vector3(0.66, 0.70, 0.18), Vector3(0, 0.35, 0), stone)
			var top: CylinderMesh = CylinderMesh.new()
			top.top_radius = 0.33
			top.bottom_radius = 0.33
			top.height = 0.18
			top.radial_segments = 16
			var arch: MeshInstance3D = _mesh(holder, top, Vector3(0, 0.70, 0), stone)
			arch.rotation.x = PI * 0.5
		"spooky-bare-tree":
			var bark: StandardMaterial3D = _mat(Color("#3A2E33"))
			_rod(Vector3.ZERO, Vector3(0.1, 3.0, 0), 0.17, bark, holder)
			for tip: Vector3 in [Vector3(1.2, 4.3, 0.2), Vector3(-1.1, 4.1, -0.3), Vector3(0.3, 4.6, 0.9), Vector3(-0.4, 4.4, -1.0)]:
				_rod(Vector3(0.05, 2.3, 0), tip, 0.07, bark, holder)
		"old-street-lamp":
			_rod(Vector3.ZERO, Vector3(0, 3.0, 0), 0.06, dark, holder)
			_ball(holder, 0.22, Vector3(0, 3.15, 0), _glow(Color("#FFC45A"), 2.4))
		"jack-o-lantern":
			var rind: MeshInstance3D = _ball(holder, 0.17, Vector3(0, 0.14, 0), _glow(Color("#F07A1C"), 0.5))
			rind.scale.y = 0.85
			for x: float in [-0.06, 0.06]:
				_ball(holder, 0.03, Vector3(x, 0.17, 0.15), _glow(Color("#FFE36B"), 3.0))
			_box(holder, Vector3(0.15, 0.03, 0.03), Vector3(0, 0.08, 0.145), _glow(Color("#FFE36B"), 3.0))

func _build_actors() -> void:
	puck_node = Node3D.new()
	puck_node.name = "Puck3D"
	add_child(puck_node)
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 0.17
	disc.bottom_radius = 0.17
	disc.height = 0.09
	disc.radial_segments = 20
	_mesh(puck_node, disc, Vector3.ZERO, _mat(Color("#0C0D11")))
	_ring(puck_node, 0.25, 0.035, _glow(SLIME, 1.6))
	for i: int in range(7):
		var ghost: MeshInstance3D = _ball(self, 0.13 * (1.0 - float(i) * 0.1), Vector3.ZERO, _glow(Color(SLIME.r, SLIME.g, SLIME.b, 0.45 - float(i) * 0.055), 1.0))
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.visible = false
		trail.append(ghost)
	human_ring = _ring(self, 0.62, 0.05, _glow(Color("#FFE23A"), 1.5))
	pass_ring = _ring(self, 0.62, 0.05, _glow(Color("#3DFF6A"), 1.3))
	faceoff_mat = _glow(Color("#FFD23A"), 1.5)
	faceoff_ring = _ring(self, 1.0, 0.05, faceoff_mat)
	aim = Node3D.new()
	aim.name = "Aim"
	add_child(aim)
	for i: int in range(7):
		_box(aim, Vector3(0.09, 0.02, 0.34), Vector3(0, 0, 0.9 + float(i) * 0.6), _glow(Color("#FF4A2A"), 1.4))

	hearse = Node3D.new()
	hearse.name = "IceHearse"
	add_child(hearse)
	_box(hearse, Vector3(4.2, 0.9, 1.8), Vector3(0, 0.75, 0), _mat(Color("#2A2233")))
	_box(hearse, Vector3(2.4, 0.9, 1.6), Vector3(-0.6, 1.6, 0), _mat(Color("#5B2F6B")))
	_box(hearse, Vector3(1.9, 0.4, 0.8), Vector3(-0.6, 2.25, 0), _mat(Color("#8A5A32")))
	for z: float in [-0.6, 0.6]:
		_ball(hearse, 0.16, Vector3(2.12, 0.85, z), _glow(Color("#FFF0B0"), 3.0))
	hearse.visible = false

	var flake: BoxMesh = BoxMesh.new()
	flake.size = Vector3.ONE * 0.09
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = flake
	multi.instance_count = 32
	multi.visible_instance_count = 0
	spray = MultiMeshInstance3D.new()
	spray.name = "IceSpray"
	spray.multimesh = multi
	spray.material_override = _glow(Color("#F2FCFF"), 0.4)
	add_child(spray)
	hit_burst = _burst("HitBurst", 22, 5.5, 0.09)
	goal_burst = _burst("GoalBurst", 90, 10.0, 0.13)

func _burst(node_name: String, amount: int, speed: float, size: float) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = node_name
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 1.0
	p.direction = Vector3.UP
	p.spread = 62.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -13.0, 0)
	var bit: BoxMesh = BoxMesh.new()
	bit.size = Vector3.ONE * size
	bit.material = _glow(SLIME, 0.9)
	p.mesh = bit
	add_child(p)
	return p

func _mat(color: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m

func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = _mat(color)
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = Color(color.r, color.g, color.b)
		m.emission_energy_multiplier = energy
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)
	return node

func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, at, material)

func _ball(parent: Node3D, radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	return _mesh(parent, mesh, at, material)

func _ring(parent: Node3D, radius: float, thick: float, material: Material) -> MeshInstance3D:
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = radius - thick
	mesh.outer_radius = radius + thick
	mesh.rings = 36
	mesh.ring_segments = 6
	var node: MeshInstance3D = _mesh(parent, mesh, Vector3.ZERO, material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _rod(a: Vector3, b: Vector3, radius: float, material: Material, parent: Node3D = null) -> void:
	# b must not lie below a: a half turn from Vector3.UP has no single axis.
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 8
	mesh.rings = 1
	var node: MeshInstance3D = _mesh(parent if parent != null else self, mesh, (a + b) * 0.5, material)
	node.quaternion = Quaternion(Vector3.UP, (b - a).normalized())

func _sign(text: String, at: Vector3, pixel: float, color: Color) -> void:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = pixel
	label.modulate = color
	label.position = at
	add_child(label)
