class_name HudIcon
# Control icons, shared by the match HUD and the help page.

static func draw(ci: CanvasItem, k: String, c: Vector2, s: float) -> void:
	var w = Style.BONE; var d = Style.INK
	match k:
		"pass":
			ci.draw_line(c + Vector2(-25, 8) * s, c + Vector2(10, -6) * s, w, 7.0 * s); ci.draw_colored_polygon(PackedVector2Array([c + Vector2(27, -13) * s, c + Vector2(4, -17) * s, c + Vector2(13, 6) * s]), w)
		"shoot":
			ci.draw_line(c + Vector2(16, -25) * s, c + Vector2(-6, 13) * s, w, 6.0 * s); ci.draw_line(c + Vector2(-6, 13) * s, c + Vector2(-25, 13) * s, w, 9.0 * s); ci.draw_circle(c + Vector2(19, 11) * s, 7.5 * s, d); ci.draw_arc(c + Vector2(19, 11) * s, 7.5 * s, 0, TAU, 16, w, 2.4)
		"check":
			var star = PackedVector2Array()  # a cartoon impact
			for i in range(18): star.append(c + Vector2.from_angle(i * TAU / 18.0 + 0.2) * ([29.0, 13.0, 23.0, 13.0][i % 4]) * s)
			ci.draw_colored_polygon(star, w); ci.draw_line(c + Vector2(-6, -6) * s, c + Vector2(6, 6) * s, d, 4.0 * s); ci.draw_line(c + Vector2(6, -6) * s, c + Vector2(-6, 6) * s, d, 4.0 * s)
		"switch":
			for q in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(-19 * q, 8 * q) * s, c + Vector2(9 * q, 8 * q) * s, w, 6.0 * s); ci.draw_colored_polygon(PackedVector2Array([c + Vector2(24 * q, 8 * q) * s, c + Vector2(7 * q, -4 * q) * s, c + Vector2(7 * q, 20 * q) * s]), w)
		"rage":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-16, 17) * s, c + Vector2(-20, -2) * s, c + Vector2(-9, -8) * s, c + Vector2(-5, -26) * s, c + Vector2(8, -10) * s, c + Vector2(13, -17) * s, c + Vector2(20, 2) * s, c + Vector2(14, 17) * s]), w); ci.draw_circle(c + Vector2(0, 9) * s, 8.0 * s, Color("8e2f4f"))
		"win": ci.draw_arc(c, 20 * s, 0, TAU, 28, w, 5.0 * s); ci.draw_circle(c, 8 * s, w)
