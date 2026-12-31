extends Node2D

## Paints the ice once into a SubViewport; View3D lays the picture on the rink.
## Same coordinates as the 2D match: 2200 x 880, centre at (0, 0).

const Logo = preload("res://Scripts/IceLogo.gd")

const ICE := Color("#BFD9DE")
const RED := Color("#B3202B")
const BLUE := Color("#2453A6")
const SLIME := Color("#5FA83A")

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 94
	draw_rect(Rect2(-1100, -440, 2200, 880), ICE, true)
	for i: int in range(70):
		var at: Vector2 = Vector2(rng.randf_range(-1080, 1080), rng.randf_range(-425, 425))
		draw_circle(at, rng.randf_range(30, 110), Color(0.90, 0.98, 1.0, 0.07))
	for i: int in range(190):
		var from: Vector2 = Vector2(rng.randf_range(-1060, 1060), rng.randf_range(-420, 420))
		draw_line(from, from + Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(25, 90), Color(0.97, 1.0, 1.0, 0.38), 2.0)
	for i: int in range(11):
		_splat(rng, Vector2(rng.randf_range(-900, 900), rng.randf_range(-380, 380)))
	for side: float in [-1.0, 1.0]:
		draw_circle(Vector2(side * 990.0, 0.0), 74.0, Color(0.36, 0.72, 0.42, 0.55))
		draw_arc(Vector2(side * 990.0, 0.0), 74.0, 0.0, TAU, 40, RED, 5.0)
		draw_line(Vector2(side * 990.0, -440), Vector2(side * 990.0, 440), RED, 6.0)
		draw_line(Vector2(side * 330.0, -440), Vector2(side * 330.0, 440), BLUE, 15.0)
		for y: float in [-200.0, 200.0]:
			draw_arc(Vector2(side * 640.0, y), 92.0, 0.0, TAU, 44, RED, 5.0)
			draw_circle(Vector2(side * 640.0, y), 11.0, RED)
	draw_line(Vector2(0, -440), Vector2(0, 440), RED, 14.0)
	draw_dashed_line(Vector2(0, -440), Vector2(0, 440), Color(0.95, 0.98, 1.0), 6.0, 20.0)
	draw_circle(Vector2.ZERO, 118.0, Color("#CFE6E6"))
	draw_arc(Vector2.ZERO, 118.0, 0.0, TAU, 56, BLUE, 7.0)
	Logo.draw_mark(self, Vector2.ZERO, 60.0, 0.0)
	for x: float in [-485.0, 165.0]:
		draw_string(font, Vector2(x - 150.0, 26.0), "THE CRYPT", HORIZONTAL_ALIGNMENT_CENTER, 620, 74, Color(0.10, 0.18, 0.20, 0.20))

func _splat(rng: RandomNumberGenerator, at: Vector2) -> void:
	var tint: Color = Color(SLIME.r, SLIME.g, SLIME.b, 0.42)
	draw_circle(at, rng.randf_range(12, 26), tint)
	for i: int in range(7):
		draw_circle(at + Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(20, 54), rng.randf_range(3, 9), tint)
