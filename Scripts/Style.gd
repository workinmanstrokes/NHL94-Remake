class_name Style
# One place for the game's type, colours and shared drawing helpers.

const TITLE: FontFile = preload("res://Fonts/MetalMania-Regular.ttf")
const HEAVY: FontFile = preload("res://Fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const BOLD: FontFile = preload("res://Fonts/BarlowCondensed-Bold.ttf")
const BODY: FontFile = preload("res://Fonts/BarlowCondensed-SemiBold.ttf")

const INK: Color = Color("0b1413")      # near-black green, panels
const SLATE: Color = Color("1a2a29")
const MOSS: Color = Color("35524c")
const BONE: Color = Color("ece5cf")     # main text
const DUST: Color = Color("9fb0a4")     # secondary text
const LANTERN: Color = Color("ffb347")  # focus, highlights
const RUST: Color = Color("c4481f")     # main actions
const TOXIC: Color = Color("9be15d")    # good, puck
const BLOOD: Color = Color("b3202c")
const HEX: Color = Color("c45be0")      # the rival's power

static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, outline: int = 0, outline_col: Color = Color(0.03, 0.05, 0.05, 0.9)) -> void:
	if outline > 0: ci.draw_string_outline(font, pos, s, align, width, size, outline, outline_col)
	ci.draw_string(font, pos, s, align, width, size, col)

static func on(c: Color) -> Color:
	return INK if c.get_luminance() > 0.42 else BONE

# A team colour that stays visible on a dark panel.
static func lively(team: Dictionary) -> Color:
	var p = Color(team["primary"])
	return p if p.get_luminance() > 0.06 else Color(team["trim"])

static func slant(r: Rect2, k: float) -> PackedVector2Array:
	return PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x + k, r.position.y), r.end - Vector2(k, 0) * 0.0, Vector2(r.position.x, r.end.y)])

static func skull(ci: CanvasItem, c: Vector2, k: float, ink: Color, dark: Color, horns: bool = true) -> void:
	if horns:
		for s in [-1.0, 1.0]:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 9, -13) * k, c + Vector2(s * 17, -12) * k, c + Vector2(s * 22, -16) * k, c + Vector2(s * 26, -27) * k, c + Vector2(s * 29, -15) * k, c + Vector2(s * 26, -6) * k, c + Vector2(s * 19, -2) * k, c + Vector2(s * 11, -2) * k]), ink)
	ci.draw_circle(c + Vector2(0, -3) * k, 14.5 * k, ink)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 5) * k, c + Vector2(9, 5) * k, c + Vector2(7.5, 18) * k, c + Vector2(-7.5, 18) * k]), ink)
	for s in [-1.0, 1.0]: ci.draw_circle(c + Vector2(s * 6, -1.5) * k, 4.2 * k, dark)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 2.5) * k, c + Vector2(-2.2, 7) * k, c + Vector2(2.2, 7) * k]), dark)
	for x in [-4.0, 0.0, 4.0]: ci.draw_line(c + Vector2(x, 11.5) * k, c + Vector2(x, 18) * k, dark, 1.3 * k)

static func ease_back(t: float) -> float:  # overshoots a little, then settles
	t = clampf(t, 0.0, 1.0) - 1.0
	return t * t * (2.70158 * t + 1.70158) + 1.0
