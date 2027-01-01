extends Node2D
# All short-lived effects share one capped pool, so a busy moment can't flood the phone.

const CAPS: Array = [70, 130, 220]
var bits: Array = []
var rings: Array = []
var splats: Array = []
var words: Array = []

func cap() -> int:
	return CAPS[Settings.get_value("quality")]

func clear_all() -> void:
	bits.clear(); rings.clear(); splats.clear(); words.clear()

func add(kind: String, pos: Vector2, vel: Vector2, life: float, r: float, col: Color, grav: float = 0.0) -> void:
	if bits.size() >= cap(): return
	bits.append({"k": kind, "p": pos, "v": vel, "l": life, "m": life, "r": r, "c": col, "g": grav, "h": 0.0, "hv": randf_range(60, 190) if grav > 0.0 else 0.0, "a": randf() * TAU})

func ice_spray(pos: Vector2, dir: Vector2, n: int = 2) -> void:
	for i in range(n): add("snow", pos + Vector2(randf_range(-7, 7), randf_range(-4, 4)), dir.rotated(randf_range(-0.55, 0.55)) * randf_range(60, 210), randf_range(0.18, 0.42), randf_range(1.8, 4.2), Color(0.93, 1.0, 0.99))

func goo(pos: Vector2, dir: Vector2, n: int) -> void:
	for i in range(n): add("goo", pos + Vector2(randf_range(-5, 5), randf_range(-8, 4)), dir.rotated(randf_range(-0.9, 0.9)) * randf_range(70, 260), randf_range(0.35, 0.8), randf_range(2.4, 5.2), Color(0.42, 0.72, 0.16), 420.0)

func limb(pos: Vector2, dir: Vector2, skin: Color) -> void:
	add("limb", pos, dir.rotated(randf_range(-0.5, 0.5)) * 240.0, 1.8, 6.0, skin, 420.0)

func sparks(pos: Vector2, n: int, col: Color) -> void:
	for i in range(n): add("spark", pos, Vector2.from_angle(randf() * TAU) * randf_range(140, 460), randf_range(0.12, 0.32), 2.2, col)

func bones(n: int, colors: Array) -> void:
	for i in range(n): add("bone", Vector2(randf_range(-620, 620), randf_range(-330, 330)), Vector2(randf_range(-50, 50), randf_range(-30, 30)), randf_range(1.6, 3.0), randf_range(4, 7), colors.pick_random(), 150.0)

func ring(pos: Vector2, col: Color, size: float = 130.0) -> void:
	rings.append({"p": pos, "l": 1.0, "c": col, "s": size})

func word(pos: Vector2, s: String, col: Color, size: int = 40) -> void:
	words.append({"p": pos, "s": s, "c": col, "z": size, "l": 0.95})

func _process(delta: float) -> void:
	for i in range(bits.size() - 1, -1, -1):
		var b = bits[i]
		b["l"] -= delta; b["p"] += b["v"] * delta; b["v"] *= exp(-3.2 * delta); b["a"] += delta * 7.0
		if b["g"] > 0.0:
			b["hv"] -= b["g"] * delta; b["h"] = maxf(0.0, b["h"] + b["hv"] * delta)
			if b["h"] <= 0.0: b["v"] *= exp(-9.0 * delta)
		if b["l"] <= 0.0:
			if b["k"] == "goo" and splats.size() < 34: splats.append({"p": b["p"], "r": b["r"] * 1.7, "l": 9.0})
			bits.remove_at(i)
	for i in range(splats.size() - 1, -1, -1):
		splats[i]["l"] -= delta
		if splats[i]["l"] <= 0.0: splats.remove_at(i)
	for i in range(rings.size() - 1, -1, -1):
		rings[i]["l"] -= delta * 2.4
		if rings[i]["l"] <= 0.0: rings.remove_at(i)
	for i in range(words.size() - 1, -1, -1):
		words[i]["l"] -= delta; words[i]["p"].y -= 42.0 * delta
		if words[i]["l"] <= 0.0: words.remove_at(i)
	queue_redraw()

func _draw() -> void:
	for r in rings:
		var k = 1.0 - r["l"]; k = 1.0 - (1.0 - k) * (1.0 - k)
		draw_arc(r["p"], 18.0 + k * r["s"], 0, TAU, 40, Color(r["c"], r["l"] * 0.85), 2.0 + 10.0 * r["l"])
	for b in bits:
		var t = b["l"] / b["m"]; var p = b["p"] - Vector2(0, b["h"]); var c: Color = b["c"]
		match b["k"]:
			"snow": draw_circle(p, b["r"] * (0.4 + 0.6 * t), Color(c, t * 0.85))
			"goo":
				draw_circle(b["p"] + Vector2(0, 2), b["r"] * 0.8, Color(0, 0, 0, 0.18)); draw_circle(p, b["r"], Color(c.darkened(0.25), 0.95)); draw_circle(p - Vector2(1, 1.2), b["r"] * 0.45, Color(c.lightened(0.35), 0.9))
			"spark": draw_line(p, p - b["v"] * 0.035, Color(c, t), 2.6)
			"limb", "bone":
				var d = Vector2.from_angle(b["a"]) * b["r"]; var a = minf(1.0, t * 4.0)
				draw_line(p - d, p + d, Color(c, a), b["r"] * 0.7); draw_circle(p - d, b["r"] * 0.48, Color(c, a)); draw_circle(p + d, b["r"] * 0.48, Color(c, a))
	for w in words:
		var age = 0.95 - w["l"]; var size = int(w["z"] * Style.ease_back(age / 0.16)); var a = clampf(w["l"] * 3.0, 0.0, 1.0)
		if size > 3: Style.text(self, Style.HEAVY, w["p"] - Vector2(220, 0), w["s"], size, Color(w["c"], a), HORIZONTAL_ALIGNMENT_CENTER, 440, 9, Color(0.10, 0.03, 0.02, a))
