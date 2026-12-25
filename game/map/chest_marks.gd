class_name ChestMarks
extends Node2D
## The chests on the map: items that lie on the ground ([member GameState.ground]). Easy to notice among armies, castles and trees without
## drawing all eyes: each has a pale edge and a soft golden glow that breathes slowly, and every few seconds it gives a small hop and its
## lock glints. Not all at once: when each hops depends on its tile.

## One hop every so many seconds, and how long hop and glint take of them.
const EVERY: float = 4.0
const HOP: float = 0.55
const GLINT: float = 0.5
const GLOW: Color = Color(1.0, 0.82, 0.36)
## How strong the glow is at its weakest and strongest.
const GLOW_LEAST: float = 0.4
const GLOW_MOST: float = 0.9


class Mark:
	var rect: Rect2 = Rect2()
	## The number of items beside it; 0 for none.
	var count: int = 0
	## Where in its rhythm it is, in seconds.
	var shift: float = 0.0


var marks: Array[Mark] = []
var _time: float = 0.0
static var _glow: GradientTexture2D


## Forgets all chests, before the map adds those it shows now.
func clear() -> void:
	marks.clear()
	queue_redraw()


## A chest in [param rect] for the tile [param cell], with the number [param count] beside it (0: none).
func add(rect: Rect2, cell: Vector2i, count: int) -> void:
	var mark: Mark = Mark.new()
	mark.rect = rect
	mark.count = count
	mark.shift = fposmod(cell.x * 1.37 + cell.y * 2.11, EVERY)
	marks.append(mark)


func _process(delta: float) -> void:
	_time += delta
	if not marks.is_empty() and is_visible_in_tree():
		queue_redraw()


## How far up a chest is [param at] seconds into its rhythm, in shares of its height: one hop and a smaller one after it.
static func hop(at: float) -> float:
	var part: float = at / HOP
	if part >= 1.0 or part < 0.0:
		return 0.0
	return sin(part / 0.65 * PI) * 0.24 if part < 0.65 else sin((part - 0.65) / 0.35 * PI) * 0.06


func _draw() -> void:
	var art: Texture2D = PlaceholderArt.smooth_texture("ui", "chest")
	for mark: Mark in marks:
		var at: float = fposmod(_time + mark.shift, EVERY)
		var side: float = mark.rect.size.x
		var middle: Vector2 = mark.rect.get_center()
		var breath: float = 0.5 - 0.5 * cos(at / EVERY * TAU)
		draw_texture_rect(glow(), Rect2(middle - Vector2.ONE * side * 1.15, Vector2.ONE * side * 2.3), false, Color(GLOW, lerpf(GLOW_LEAST, GLOW_MOST, breath)))
		var up: float = hop(at)
		# Pressed a little flat where it lands.
		var flat: float = 0.06 * maxf(1.0 - absf(at - HOP) / 0.09, 0.0)
		var box: Vector2 = Vector2(side * (1.0 + flat), side * (1.0 - flat))
		draw_texture_rect(art, Rect2(Vector2(middle.x - box.x * 0.5, mark.rect.end.y - box.y - up * side), box), false)
		_draw_glint(middle + Vector2(side * 0.02, -up * side), (at - HOP) / GLINT, side * 0.42)
		if mark.count > 1:
			_draw_number(Vector2(mark.rect.end.x - side * 0.02, mark.rect.end.y - side * 0.12), "%d" % mark.count)


## A star of four points that opens and closes while [param part] goes from 0 to 1.
func _draw_glint(at: Vector2, part: float, reach: float) -> void:
	if part <= 0.0 or part >= 1.0:
		return
	var long: float = maxf(sin(part * PI) * reach, 1.0)
	var points: PackedVector2Array = PackedVector2Array()
	for corner: int in 8:
		points.append(at + Vector2.from_angle(corner * TAU / 8.0 + part * 0.5) * (long if corner % 2 == 0 else long * 0.2))
	draw_colored_polygon(points, Color(1.0, 0.98, 0.85, 0.95))


func _draw_number(at: Vector2, number: String) -> void:
	draw_circle(at, 9.0, Color(0.07, 0.06, 0.06, 0.88))
	var wide: float = ThemeDB.fallback_font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(ThemeDB.fallback_font, at + Vector2(-wide * 0.5, 4.5), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.95, 0.82))


## A round light, full in the middle and gone at the edge.
static func glow() -> GradientTexture2D:
	if _glow == null:
		var fade: Gradient = Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = fade
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 64
		_glow.height = 64
	return _glow
