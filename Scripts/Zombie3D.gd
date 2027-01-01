extends Node3D

## One zombie skater, built from primitives and posed from the state of the 2D
## skater it follows. It never writes to the match: the 2D game stays in charge.
## The model looks along +Z.

const BODY_SCALE := 1.25
const HIP_Y := 0.86
const EYE_COLOR := Color("#C8FF5A")

var skater: Node2D = null
var body: Node3D = null
var torso: Node3D = null
var head: Node3D = null
var arms: Node3D = null
var leg_l: Node3D = null
var leg_r: Node3D = null
var fall: float = 0.0
var hop_time: float = 0.0
var was_down: bool = false

func setup(source: Node2D, skin: Color) -> void:
	skater = source
	scale = Vector3.ONE * BODY_SCALE
	var primary: Color = source.primary_color
	var secondary: Color = source.secondary_color
	var trim: Color = source.trim_color
	var goalie: bool = source.is_goalie
	var m_skin: StandardMaterial3D = _mat(skin)
	var m_jersey: StandardMaterial3D = _mat(primary)
	var m_pants: StandardMaterial3D = _mat(secondary.lightened(0.08))
	var m_trim: StandardMaterial3D = _mat(trim)
	var m_boot: StandardMaterial3D = _mat(Color("#15161C"))
	var m_wood: StandardMaterial3D = _mat(Color("#C9A060"))
	var m_eye: StandardMaterial3D = _mat(EYE_COLOR)
	m_eye.emission_enabled = true
	m_eye.emission = EYE_COLOR
	m_eye.emission_energy_multiplier = 2.2

	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	leg_l = _make_leg(-1.0, m_pants, m_trim, m_boot, goalie)
	leg_r = _make_leg(1.0, m_pants, m_trim, m_boot, goalie)

	torso = Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0.0, HIP_Y, 0.0)
	body.add_child(torso)
	_box(torso, Vector3(0.40, 0.22, 0.27), Vector3(0.0, 0.03, 0.0), m_pants)
	_box(torso, Vector3(0.46, 0.44, 0.29), Vector3(0.0, 0.34, 0.0), m_jersey)
	_box(torso, Vector3(0.475, 0.07, 0.30), Vector3(0.0, 0.20, 0.0), m_trim)
	for side: float in [-1.0, 1.0]:
		_ball(torso, 0.15, Vector3(side * 0.25, 0.51, 0.0), m_jersey)

	var number: Label3D = Label3D.new()
	number.text = str(source.jersey_num)
	number.font_size = 72
	number.outline_size = 14
	number.pixel_size = 0.0040
	number.modulate = trim
	number.outline_modulate = secondary
	number.position = Vector3(0.0, 0.38, -0.155)
	number.rotation.y = PI
	torso.add_child(number)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 0.62, 0.05)
	head.scale = Vector3.ONE * 1.45
	torso.add_child(head)
	_ball(head, 0.15, Vector3(0.0, 0.13, 0.0), m_skin)
	_box(head, Vector3(0.17, 0.08, 0.15), Vector3(0.0, 0.02, 0.06), m_skin)
	_box(head, Vector3(0.12, 0.022, 0.02), Vector3(0.0, 0.045, 0.138), m_boot)
	for side: float in [-1.0, 1.0]:
		_ball(head, 0.030, Vector3(side * 0.058, 0.14, 0.132), m_eye)
	var helmet: MeshInstance3D = _ball(head, 0.158, Vector3(0.0, 0.225, -0.045), m_trim if goalie else m_jersey)
	helmet.scale = Vector3(1.0, 0.82, 1.0)

	arms = Node3D.new()
	arms.name = "Arms"
	arms.position = Vector3(0.0, 0.50, 0.0)
	torso.add_child(arms)
	var hand_l: Vector3 = Vector3(-0.10, -0.30, 0.36)
	var hand_r: Vector3 = Vector3(0.14, -0.14, 0.26)
	_limb(arms, Vector3(-0.27, 0.0, 0.0), Vector3(-0.32, -0.24, 0.14), 0.066, m_skin)
	_limb(arms, Vector3(-0.32, -0.24, 0.14), hand_l, 0.052, m_skin)
	_limb(arms, Vector3(0.27, 0.0, 0.0), Vector3(0.34, -0.20, 0.08), 0.066, m_skin)
	_limb(arms, Vector3(0.34, -0.20, 0.08), hand_r, 0.052, m_skin)
	_ball(arms, 0.078, hand_l, m_trim)
	_ball(arms, 0.078, hand_r, m_trim)
	var blade: Vector3 = Vector3(-0.22, -1.18, 0.66)
	_limb(arms, Vector3(0.20, -0.03, 0.18), blade, 0.021, m_wood)
	_box(arms, Vector3(0.05, 0.09 if not goalie else 0.16, 0.28), blade + Vector3(0.0, 0.0, 0.10), m_boot if not goalie else m_trim)
	if goalie:
		_box(arms, Vector3(0.24, 0.30, 0.07), Vector3(0.36, -0.16, 0.24), m_trim)
		_ball(arms, 0.14, Vector3(-0.38, -0.14, 0.24), m_pants)

## Returns true in the frame in which the skater gets knocked down.
func sync(delta: float, celebrating: bool) -> bool:
	var down: bool = skater.stunned_timer > 0.0
	var new_hit: bool = down and not was_down
	was_down = down
	var facing: Vector2 = skater.facing_dir
	rotation.y = lerp_angle(rotation.y, atan2(facing.x, facing.y), 1.0 - exp(-14.0 * delta))
	fall = move_toward(fall, 1.0 if down else 0.0, delta * (7.0 if down else 3.4))

	var glide: float = clampf(skater.velocity.length() / 360.0, 0.0, 1.0)
	var stride: float = sin(skater.anim_phase) * glide
	var ease_in: float = 1.0 - exp(-16.0 * delta)
	var lean: float = 0.16 + 0.34 * glide
	var swing: float = 0.0
	var lift: float = 0.0
	var sink: float = 0.0
	var roll: float = 0.0
	var splay: float = 0.10 + 0.16 * glide

	if skater.check_timer > 0.0:
		lean = 0.78
	if skater.is_charging_shot:
		swing = -1.15 * float(skater.shot_charge)
	elif skater.shoot_anim_timer > 0.0:
		swing = 0.90
	if skater.is_goalie:
		lean = 0.24
		stride = 0.0
		splay = 0.16
		match int(skater.goalie_save_pose):
			1:
				splay = 0.95
				sink = -0.30
			2:
				roll = 0.95
				sink = -0.22
			3:
				lift = -0.55
				splay = 0.32
	hop_time = hop_time + delta if celebrating else 0.0
	var hop: float = absf(sin(hop_time * 7.0)) * 0.24 if celebrating else 0.0
	if celebrating:
		lean = -0.12
		lift = -1.75

	leg_l.rotation.x = lerpf(leg_l.rotation.x, stride * 0.62, ease_in)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, -stride * 0.62, ease_in)
	leg_l.rotation.z = lerpf(leg_l.rotation.z, -splay, ease_in)
	leg_r.rotation.z = lerpf(leg_r.rotation.z, splay, ease_in)
	torso.rotation.x = lerpf(torso.rotation.x, lean, ease_in)
	torso.rotation.z = lerpf(torso.rotation.z, stride * 0.10, ease_in)
	head.rotation.x = lerpf(head.rotation.x, -lean * 0.7, ease_in)
	head.rotation.z = 0.16 + sin(skater.anim_phase * 0.5) * 0.07
	arms.rotation.x = lerpf(arms.rotation.x, lift - lean * 0.55, ease_in)
	arms.rotation.y = lerpf(arms.rotation.y, swing, ease_in)
	body.rotation.x = -fall * PI * 0.5
	body.rotation.z = lerpf(body.rotation.z, roll, ease_in)
	body.position.y = lerpf(body.position.y, sink, ease_in) + fall * 0.03
	position.y = hop + fall * 0.16
	return new_hit

func _make_leg(side: float, pants: Material, trim: Material, boot: Material, goalie: bool) -> Node3D:
	var hip: Node3D = Node3D.new()
	hip.name = "LegL" if side < 0.0 else "LegR"
	hip.position = Vector3(side * 0.12, HIP_Y, 0.0)
	body.add_child(hip)
	_limb(hip, Vector3.ZERO, Vector3(0.0, -0.40, 0.03), 0.092, pants)
	_limb(hip, Vector3(0.0, -0.40, 0.03), Vector3(0.0, -0.74, 0.0), 0.070, trim)
	_box(hip, Vector3(0.11, 0.10, 0.27), Vector3(0.0, -0.76, 0.05), boot)
	_box(hip, Vector3(0.022, 0.05, 0.30), Vector3(0.0, -0.835, 0.05), _mat(Color("#D7E2EA")))
	if goalie:
		_box(hip, Vector3(0.23, 0.68, 0.11), Vector3(side * 0.03, -0.44, 0.13), trim)
	return hip

func _mat(color: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m

func _add(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)
	return node

func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, at, material)

func _ball(parent: Node3D, radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _add(parent, mesh, at, material)

func _limb(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> void:
	# Always built from the lower end to the upper one, so the turn from
	# Vector3.UP is never a half turn (which has no single axis).
	var low: Vector3 = a if a.y < b.y else b
	var high: Vector3 = b if a.y < b.y else a
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.86
	mesh.height = low.distance_to(high) + radius * 0.5
	mesh.radial_segments = 8
	mesh.rings = 1
	var node: MeshInstance3D = _add(parent, mesh, (low + high) * 0.5, material)
	node.quaternion = Quaternion(Vector3.UP, (high - low).normalized())
