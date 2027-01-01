extends Node2D
# The arena. Everything here is drawn once and kept by the engine; only shaders, lanterns and the crowd move.

const HALF: Vector2 = Vector2(1100, 440)
const CORNER: float = 170.0
# [world tint, shaded ice, lit ice] for dusk, midnight and the blood moon
const PHASES: Array = [
	[Color(1.0, 1.0, 1.0), Color(0.17, 0.32, 0.345), Color(0.60, 0.77, 0.755)],
	[Color(0.90, 0.95, 1.08), Color(0.11, 0.20, 0.37), Color(0.48, 0.63, 0.84)],
	[Color(1.06, 0.92, 0.92), Color(0.155, 0.075, 0.115), Color(0.56, 0.405, 0.43)]]
var ice_now: Array = [Color(0.17, 0.32, 0.345), Color(0.60, 0.77, 0.755)]
const UNDER_ICE_ADS: Array = [["GRAVE-ADE", Vector2(-520, -318)], ["MAGGOT MOTORS", Vector2(520, -318)], ["ROT & SONS FUNERALS", Vector2(-520, 352)], ["BRAIN FREEZE CONES", Vector2(520, 352)]]
const BOARD_ADS: Array = ["CRYPT CREDIT UNION", "OPEN CASKET PIZZA", "TOMBSTONE TIRES", "LAST BREATH MINTS", "SKELETON KEYS & LOCK"]

var ice_mat: ShaderMaterial; var fog_mat: ShaderMaterial; var crowd_mat: ShaderMaterial
var crowd: MultiMeshInstance2D; var fog: Polygon2D; var lanterns: Array = []; var beam: Sprite2D
var tint: CanvasModulate; var glow_tex: GradientTexture2D
var cheer: float = 0.0; var clock: float = 0.0; var team_a: Color = Color.ORANGE; var team_b: Color = Color.PURPLE

const ICE_SHADER: String = """
shader_type canvas_item;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 deep = vec3(0.17,0.32,0.345);
uniform vec3 pale = vec3(0.60,0.77,0.755);
varying vec2 w;
void vertex(){ w = VERTEX; }
void fragment(){
	float n = texture(noise, w*0.0011).r;
	float fine = texture(noise, w*vec2(0.0062,0.0049)).r;
	float scrape = texture(noise, vec2(w.x*0.0009, w.y*0.016)).r;
	// rows of arena lights: bright pools down the middle, falling off to the boards
	float pool = 0.0;
	for(int i=-2;i<=2;i++){ vec2 d=(w-vec2(float(i)*470.0,-40.0))/vec2(300.0,300.0); pool += exp(-dot(d,d)); }
	float light = clamp(0.14 + pool*0.70 + (n-0.5)*0.30, 0.0, 1.0);
	vec3 c = mix(deep, pale, light);
	c += (fine-0.5)*0.050 + smoothstep(0.60,0.78,scrape)*0.050;
	// long soft reflections of the lights standing in the wet ice
	for(int i=-2;i<=2;i++){ float dx=abs(w.x-float(i)*470.0)/34.0; c += vec3(0.95,1.0,0.92)*exp(-dx*dx)*0.055*smoothstep(-440.0,160.0,w.y)*(0.6+0.8*n); }
	float edge = min(1100.0-abs(w.x), 440.0-abs(w.y));
	c *= mix(0.60, 1.0, smoothstep(0.0, 95.0, edge));
	COLOR = vec4(c,1.0);
}"""
const FOG_SHADER: String = """
shader_type canvas_item;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec2 w;
void vertex(){ w = VERTEX; }
void fragment(){
	float a = texture(noise, w*0.00085 + vec2(TIME*0.010, TIME*0.004)).r;
	float b = texture(noise, w*0.0016 - vec2(TIME*0.013, -TIME*0.003)).r;
	float out_ice = smoothstep(-60.0, 150.0, max(abs(w.x)-1100.0, abs(w.y)-440.0));
	float f = smoothstep(0.42, 0.86, a*0.6+b*0.4+0.10);
	COLOR = vec4(0.66,0.84,0.78, f*mix(0.13,0.34,out_ice));
}"""
const CROWD_SHADER: String = """
shader_type canvas_item;
uniform float cheer = 0.0;
varying float eye;
void vertex(){
	float ph = INSTANCE_CUSTOM.x*6.283, sp = 1.1+INSTANCE_CUSTOM.y*1.5;
	float idle = sin(TIME*sp+ph);
	float jump = abs(sin(TIME*(6.0+INSTANCE_CUSTOM.y*3.0)+ph));
	VERTEX.x += idle*1.6*(1.0-UV.y);
	VERTEX.y -= mix(idle*1.1, jump*17.0, cheer)*(0.5+INSTANCE_CUSTOM.y*0.5);
	VERTEX.y -= UV.x > 1.5 ? mix(0.0, 19.0, cheer) : 0.0;
	eye = (UV.x > 0.5 && UV.x < 1.5) ? INSTANCE_CUSTOM.z : 0.0;
	if (UV.x > 0.5 && UV.x < 1.5 && INSTANCE_CUSTOM.z < 0.5) VERTEX = vec2(0.0);
}
void fragment(){ COLOR = eye > 0.5 ? vec4(0.86,0.92,0.42,1.0) : COLOR; }"""

static func rounded(half: Vector2, r: float, steps: int = 12) -> PackedVector2Array:
	var pts = PackedVector2Array()
	for q in range(4):
		var sx = 1.0 if q in [0, 3] else -1.0; var sy = 1.0 if q < 2 else -1.0
		for i in range(steps + 1): pts.append(Vector2(sx * (half.x - r), sy * (half.y - r)) + Vector2.from_angle((q + float(i) / steps) * PI * 0.5) * r)
	return pts

static func build_collision(boards: StaticBody2D) -> void:
	# solid rounded corners, matching the drawing
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var c = Vector2(sx * (HALF.x - CORNER), sy * (HALF.y - CORNER)); var prev = c + Vector2(sx * CORNER, 0)
			for i in range(1, 9):
				var a = PI * 0.5 * i / 8.0; var p = c + Vector2(sx * cos(a), sy * sin(a)) * CORNER
				var n = ((prev + p) * 0.5 - c).normalized() * 90.0
				var poly = ConvexPolygonShape2D.new(); poly.points = PackedVector2Array([prev, p, p + n, prev + n])
				var cs = CollisionShape2D.new(); cs.shape = poly; boards.add_child(cs); prev = p

func _ready() -> void:
	z_index = -10
	var fn = FastNoiseLite.new(); fn.seed = 94; fn.frequency = 0.018; fn.fractal_octaves = 4
	var img = fn.get_seamless_image(256, 256); img.generate_mipmaps(); var noise = ImageTexture.create_from_image(img)
	var g = Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0)); g.add_point(0.35, Color(1, 1, 1, 0.42))
	glow_tex = GradientTexture2D.new(); glow_tex.gradient = g; glow_tex.fill = GradientTexture2D.FILL_RADIAL; glow_tex.fill_from = Vector2(0.5, 0.5); glow_tex.fill_to = Vector2(1.0, 0.5); glow_tex.width = 128; glow_tex.height = 128
	tint = CanvasModulate.new(); add_child(tint)
	_layer(_draw_grounds)
	crowd = MultiMeshInstance2D.new(); crowd_mat = _shader(CROWD_SHADER, null); crowd.material = crowd_mat; add_child(crowd)
	var ice = Polygon2D.new(); ice.polygon = rounded(HALF, CORNER); ice_mat = _shader(ICE_SHADER, noise); ice.material = ice_mat; add_child(ice)
	_layer(_draw_markings)
	beam = _light(Vector2.ZERO, 5.2, Color(0.72, 0.95, 0.86, 0.17))
	for p in [Vector2(-1150, -300), Vector2(-1150, 300), Vector2(1150, -300), Vector2(1150, 300), Vector2(-620, -462), Vector2(0, -462), Vector2(620, -462), Vector2(-320, 470), Vector2(320, 470)]:
		lanterns.append({"s": _light(p + Vector2(0, -16), 3.1, Color(1.0, 0.56, 0.18, 0.42)), "ph": randf() * 9.0})
	_layer(_draw_boards)
	fog = Polygon2D.new(); fog.polygon = PackedVector2Array([Vector2(-1700, -900), Vector2(1700, -900), Vector2(1700, 900), Vector2(-1700, 900)]); fog_mat = _shader(FOG_SHADER, noise); fog.material = fog_mat; add_child(fog)
	Settings.changed.connect(_apply_quality); rebuild_crowd(team_a, team_b); _apply_quality()

func _shader(code: String, noise: Texture2D) -> ShaderMaterial:
	var s = Shader.new(); s.code = code; var m = ShaderMaterial.new(); m.shader = s
	if noise: m.set_shader_parameter("noise", noise)
	return m

func _layer(cb: Callable) -> void:
	var n = Node2D.new(); n.draw.connect(cb.bind(n)); add_child(n)

func _light(pos: Vector2, size: float, col: Color) -> Sprite2D:
	var s = Sprite2D.new(); s.texture = glow_tex; s.position = pos; s.scale = Vector2(size, size * 0.8); s.modulate = col
	var m = CanvasItemMaterial.new(); m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; s.material = m; add_child(s); return s

func _apply_quality() -> void:
	var q = Settings.get_value("quality"); fog.visible = q >= 1; beam.visible = q >= 1
	crowd.multimesh.visible_instance_count = -1 if q >= 2 else int(crowd.multimesh.instance_count * (0.66 if q == 1 else 0.4))

func set_period(p: int, instant: bool = false) -> void:
	var to = PHASES[clampi(p - 1, 0, 2)]; var from = [tint.color, ice_now[0], ice_now[1]]
	if instant: _blend_phase(1.0, from, to)
	else: create_tween().tween_method(_blend_phase.bind(from, to), 0.0, 1.0, 1.6)

func _blend_phase(k: float, from: Array, to: Array) -> void:
	tint.color = from[0].lerp(to[0], k); ice_now = [from[1].lerp(to[1], k), from[2].lerp(to[2], k)]
	for i in range(2): ice_mat.set_shader_parameter(["deep", "pale"][i], Vector3(ice_now[i].r, ice_now[i].g, ice_now[i].b))

func _process(delta: float) -> void:
	clock += delta; cheer = move_toward(cheer, 0.0, delta * 0.34)
	crowd_mat.set_shader_parameter("cheer", clampf(cheer, 0.0, 1.0))
	for l in lanterns:
		var f = 0.86 + 0.09 * sin(clock * 7.3 + l["ph"]) + 0.06 * sin(clock * 17.1 + l["ph"] * 3.0)
		l["s"].modulate.a = 0.42 * f

func follow(pos: Vector2, delta: float) -> void:
	beam.position = beam.position.lerp(pos, 1.0 - exp(-8.0 * delta))

func rebuild_crowd(a: Color, b: Color) -> void:
	team_a = a; team_b = b
	var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_2D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = _fan_mesh()
	var seats: Array = []; var rng = RandomNumberGenerator.new(); rng.seed = 7
	for row in range(4):
		var x = -1080.0 + (row % 2) * 17.0
		while x < 1085.0: seats.append([Vector2(x + rng.randf_range(-4, 4), -500.0 - row * 40.0), 1.0]); x += 35.0
	for row in range(3):
		var y = -400.0 + (row % 2) * 20.0
		while y < 420.0:
			seats.append([Vector2(-1168.0 - row * 44.0, y + rng.randf_range(-4, 4)), 1.0]); seats.append([Vector2(1168.0 + row * 44.0, y + rng.randf_range(-4, 4)), 1.0]); y += 40.0
	for row in range(4):
		var x = -1080.0 + (row % 2) * 17.0
		while x < 1085.0: seats.append([Vector2(x + rng.randf_range(-4, 4), 522.0 + row * 40.0), 0.0]); x += 35.0
	for i in range(seats.size() - 1, 0, -1):  # shuffled, so lower quality thins the crowd evenly
		var j = rng.randi_range(0, i); var t = seats[i]; seats[i] = seats[j]; seats[j] = t
	mm.instance_count = seats.size()
	for i in range(seats.size()):
		var p: Vector2 = seats[i][0]; var roll = rng.randf()
		var col = Color(0.17, 0.22, 0.21).lerp(Color(0.26, 0.31, 0.27), rng.randf())
		if roll < 0.24: col = team_a.darkened(0.42).lerp(col, 0.25)
		elif roll < 0.34: col = team_b.darkened(0.42).lerp(col, 0.25)
		mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ONE * rng.randf_range(0.92, 1.14), 0.0, p)); mm.set_instance_color(i, col)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), seats[i][1], 0))
	crowd.multimesh = mm; _apply_quality()

func _fan_mesh() -> ArrayMesh:
	var v = PackedVector2Array(); var c = PackedColorArray(); var uv = PackedVector2Array()
	var poly = func(pts: Array, shade: float, tag: float, root_y: float) -> void:
		for i in range(1, pts.size() - 1):
			for p in [pts[0], pts[i], pts[i + 1]]: v.append(p); c.append(Color(shade, shade, shade)); uv.append(Vector2(tag, root_y))
	var disc = func(o: Vector2, r: float, n: int, shade: float, tag: float) -> void:
		var pts: Array = []
		for i in range(n): pts.append(o + Vector2.from_angle(TAU * i / n) * r)
		poly.call(pts, shade, tag, 0.0)
	poly.call([Vector2(-16, 18), Vector2(-14, 1), Vector2(-7, -5), Vector2(7, -5), Vector2(14, 1), Vector2(16, 18)], 0.80, 0.0, 1.0)
	poly.call([Vector2(-15, 10), Vector2(-17, -6), Vector2(-12, -8), Vector2(-10, 4)], 0.66, 2.0, 0.0); poly.call([Vector2(15, 10), Vector2(17, -6), Vector2(12, -8), Vector2(10, 4)], 0.66, 2.0, 0.0)
	disc.call(Vector2(0, -11), 8.6, 10, 1.12, 0.0)
	disc.call(Vector2(-3.2, -11), 1.5, 6, 1.0, 1.0); disc.call(Vector2(3.2, -11), 1.5, 6, 1.0, 1.0)
	var arr = []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_TEX_UV] = uv
	var m = ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

func _draw_grounds(n: Node2D) -> void:
	n.draw_rect(Rect2(-1900, -1100, 3800, 2200), Color("0c1615"))
	for row in range(5):  # terraces, darker the further back they are
		var k = 1.0 - row * 0.17; var d = 52.0 + row * 42.0
		n.draw_polyline(_closed(rounded(HALF + Vector2(d, d), CORNER + d)), Color(0.10 * k, 0.15 * k, 0.145 * k), 42.0)
		n.draw_polyline(_closed(rounded(HALF + Vector2(d + 20, d + 20), CORNER + d + 20)), Color(0.045, 0.07, 0.068), 3.0)
	var rng = RandomNumberGenerator.new(); rng.seed = 21
	for i in range(34):  # the graveyard behind each end
		var s = -1.0 if i % 2 == 0 else 1.0; var p = Vector2(s * rng.randf_range(1345, 1600), rng.randf_range(-640, 700)); var h = rng.randf_range(30, 52); var w = rng.randf_range(13, 18); var c = Color(0.19, 0.25, 0.235)
		n.draw_set_transform(p, rng.randf_range(-0.14, 0.14))
		n.draw_circle(Vector2(0, 2), w * 1.5, Color(0, 0, 0, 0.28)); n.draw_rect(Rect2(-w - 3, -h + 3, w * 2 + 6, h), Color(0.07, 0.10, 0.095)); n.draw_circle(Vector2(0, -h + 2), w + 3, Color(0.07, 0.10, 0.095))
		n.draw_rect(Rect2(-w, -h + 2, w * 2, h - 4), c); n.draw_circle(Vector2(0, -h + 3), w, c); n.draw_arc(Vector2(0, -h + 3), w - 2, PI * 1.05, PI * 1.6, 10, c.lightened(0.28), 2.0)
		n.draw_line(Vector2(0, -h - 5), Vector2(0, -h + 17), Color(0.09, 0.13, 0.12), 3.5); n.draw_line(Vector2(-6, -h + 1), Vector2(6, -h + 1), Color(0.09, 0.13, 0.12), 3.5)
	n.draw_set_transform(Vector2.ZERO)
	for t in [Vector2(-1420, -250), Vector2(1440, 190), Vector2(1390, -520), Vector2(-1470, 380)]: _tree(n, t, -PI * 0.5, 62.0, 11.0, rng, 5)

func _tree(n: Node2D, p: Vector2, a: float, l: float, w: float, rng: RandomNumberGenerator, depth: int) -> void:
	var e = p + Vector2.from_angle(a) * l; n.draw_line(p, e, Color(0.055, 0.075, 0.07), w)
	if depth > 0:
		for s in [-1.0, 1.0]: _tree(n, e, a + s * rng.randf_range(0.28, 0.62), l * rng.randf_range(0.62, 0.80), w * 0.66, rng, depth - 1)

func _closed(p: PackedVector2Array) -> PackedVector2Array:
	p.append(p[0]); return p

func _draw_markings(n: Node2D) -> void:
	var rng = RandomNumberGenerator.new(); rng.seed = 5
	for i in range(26):  # things frozen under the surface
		var p = Vector2(rng.randf_range(-1000, 1000), rng.randf_range(-370, 370)); var col = Color(0.86, 0.95, 0.90, 0.13)
		if i % 5 == 0: Style.skull(n, p, rng.randf_range(0.8, 1.3), col, Color(0.20, 0.34, 0.34, 0.20), false)
		else:
			var d = Vector2.from_angle(rng.randf() * TAU) * 15.0; n.draw_line(p - d, p + d, col, 3.6)
			for e in [p - d, p + d]: n.draw_circle(e, 4.2, col)
	for i in range(150):  # skate cuts
		var p = Vector2(rng.randf_range(-1030, 1030), rng.randf_range(-400, 400)); var a = rng.randf() * TAU; var r = rng.randf_range(40, 170)
		n.draw_arc(p, r, a, a + rng.randf_range(0.15, 0.6), 8, Color(0.90, 1.0, 0.98, rng.randf_range(0.07, 0.20)), 1.4)
	for ad in UNDER_ICE_ADS: Style.text(n, Style.HEAVY, ad[1] - Vector2(300, 0), ad[0], 54, Color(0.10, 0.24, 0.26, 0.26), HORIZONTAL_ALIGNMENT_CENTER, 600)
	var red = Color(0.70, 0.13, 0.15, 0.80); var blue = Color(0.13, 0.33, 0.60, 0.80)
	for x in [-990.0, 990.0]: n.draw_line(Vector2(x, -430), Vector2(x, 430), red, 4.0)
	for x in [-330.0, 330.0]: n.draw_line(Vector2(x, -440), Vector2(x, 440), blue, 13.0)
	n.draw_line(Vector2(0, -440), Vector2(0, 440), red, 12.0)
	for i in range(23): n.draw_rect(Rect2(-3, -432 + i * 38, 6, 20), Color(0.80, 0.92, 0.90, 0.75))
	n.draw_circle(Vector2.ZERO, 128, Color(0.16, 0.34, 0.34, 0.62)); n.draw_arc(Vector2.ZERO, 128, 0, TAU, 64, blue, 6.0); n.draw_arc(Vector2.ZERO, 118, 0, TAU, 64, Color(0.85, 0.93, 0.86, 0.30), 1.6)
	for s in [-1.0, 1.0]:  # crossed sticks behind the skull
		n.draw_line(Vector2(s * 84, -58), Vector2(-s * 66, 68), Color(0.50, 0.40, 0.25, 0.85), 8.0); n.draw_line(Vector2(-s * 66, 68), Vector2(-s * 92, 66), Color(0.50, 0.40, 0.25, 0.85), 11.0)
	Style.skull(n, Vector2(0, -4), 2.9, Color(0.84, 0.90, 0.80, 0.92), Color(0.09, 0.19, 0.19), true)
	for dot in [Vector2(-640, -215), Vector2(-640, 215), Vector2(640, -215), Vector2(640, 215)]:
		n.draw_arc(dot, 96, 0, TAU, 48, red, 3.6); n.draw_circle(dot, 9, red)
		for s in [-1.0, 1.0]:
			for q in [-1.0, 1.0]: n.draw_polyline(PackedVector2Array([dot + Vector2(s * 46, q * 11), dot + Vector2(s * 17, q * 11), dot + Vector2(s * 17, q * 27)]), red, 3.0)
	for s in [-1.0, 1.0]: _net(n, s)

func _net(n: Node2D, s: float) -> void:
	var c = Vector2(s * 990, 0); var a0 = PI * 0.5 if s > 0 else -PI * 0.5
	var crease = PackedVector2Array([c])
	for i in range(21): crease.append(c + Vector2.from_angle(a0 + PI * i / 20.0) * 78.0)
	n.draw_colored_polygon(crease, Color(0.24, 0.52, 0.30, 0.62)); n.draw_arc(c, 78, a0, a0 + PI, 28, Color(0.70, 0.13, 0.15, 0.85), 3.0)
	var t = c + Vector2(0, -54); var b = c + Vector2(0, 54); var tb = c + Vector2(s * 50, -40); var bb = c + Vector2(s * 50, 40)
	n.draw_colored_polygon(PackedVector2Array([t + Vector2(6 * s, 8), tb + Vector2(10 * s, 12), bb + Vector2(10 * s, 14), b + Vector2(6 * s, 10)]), Color(0, 0, 0, 0.25))
	n.draw_colored_polygon(PackedVector2Array([t, tb, bb, b]), Color(0.05, 0.10, 0.10, 0.80))
	for i in range(1, 9): n.draw_line(t.lerp(b, i / 9.0), tb.lerp(bb, i / 9.0), Color(0.82, 0.88, 0.80, 0.42), 1.4)
	for i in range(1, 5): n.draw_line(t.lerp(tb, i / 5.0), b.lerp(bb, i / 5.0), Color(0.82, 0.88, 0.80, 0.42), 1.4)
	for w in [[Color(0.16, 0.02, 0.03), 10.0], [Color(0.80, 0.13, 0.14), 6.0]]: n.draw_polyline(PackedVector2Array([t, tb, bb, b]), w[0], w[1])
	for p in [t, b]: n.draw_circle(p, 8.5, Color(0.16, 0.02, 0.03)); n.draw_circle(p, 6.0, Color(0.88, 0.18, 0.17)); n.draw_circle(p + Vector2(-1.5, -2), 2.0, Color(1, 0.72, 0.62))

func _draw_boards(n: Node2D) -> void:
	for l in [[3.0, 9.0, Color("d9a62e")], [16.0, 24.0, Color("ccd0bf")], [29.0, 5.0, Color("7c1f22")], [33.0, 4.0, Color("2a1010")]]:
		n.draw_polyline(_closed(rounded(HALF + Vector2(l[0], l[0]), CORNER + l[0])), l[2], l[1])
	n.draw_polyline(_closed(rounded(HALF - Vector2(5, 5), CORNER - 5)), Color(0.02, 0.06, 0.07, 0.34), 9.0)  # contact shadow on the ice
	for side in [-1.0, 1.0]:
		for i in range(5): Style.text(n, Style.BOLD, Vector2(-950 + i * 380, side * 456 + 6.5), BOARD_ADS[(i + (0 if side < 0 else 2)) % 5], 19, [Color("1d4a46"), Color("8a2420"), Color("3b2f52")][i % 3], HORIZONTAL_ALIGNMENT_CENTER, 380)
		for gx in range(-880, 881, 160):  # glass stanchions
			n.draw_line(Vector2(gx, side * 444), Vector2(gx, side * 470), Color(0.35, 0.44, 0.42), 2.5)
		for gy in range(-240, 241, 120): n.draw_line(Vector2(side * 1104, gy), Vector2(side * 1130, gy), Color(0.35, 0.44, 0.42), 2.5)
	for l in lanterns:
		var p: Vector2 = l["s"].position + Vector2(0, 16)
		n.draw_line(p + Vector2(0, 14), p + Vector2(0, -26), Color(0.06, 0.07, 0.07), 5.0); n.draw_rect(Rect2(p + Vector2(-9, -28), Vector2(18, 22)), Color(0.09, 0.08, 0.07)); n.draw_rect(Rect2(p + Vector2(-6, -25), Vector2(12, 16)), Color(1.0, 0.76, 0.36))
		n.draw_colored_polygon(PackedVector2Array([p + Vector2(-12, -28), p + Vector2(0, -38), p + Vector2(12, -28)]), Color(0.09, 0.08, 0.07))
