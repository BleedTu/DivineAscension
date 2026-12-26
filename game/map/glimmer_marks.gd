class_name GlimmerMarks
extends Node2D
## The hidden places the player knows of ([member SiteDef.glimmer], [Treasures]): a faint golden light that comes and goes, drawn over the fog
## so it is seen through the dark. Where they have never been, and know it only from a map, there is a cross as well.

## How long the light takes to come and go, in seconds, and how strong it is at its weakest and strongest.
const BREATH: float = 3.2
const LEAST: float = 0.18
const MOST: float = 0.75
const LIGHT: Color = Color(1.0, 0.82, 0.4)
const CROSS: Color = Color(0.86, 0.16, 0.12)
const EDGE: Color = Color(0.05, 0.03, 0.02, 0.9)

## The tiles as rectangles, and which of them have a cross.
var _places: Array[Rect2] = []
var _crossed: Array[bool] = []
var _time: float = 0.0


func clear() -> void:
	_places.clear()
	_crossed.clear()
	queue_redraw()


func add(rect: Rect2, cross: bool) -> void:
	_places.append(rect)
	_crossed.append(cross)


func _process(delta: float) -> void:
	_time += delta
	if not _places.is_empty() and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	for index: int in _places.size():
		var rect: Rect2 = _places[index]
		var middle: Vector2 = rect.get_center()
		var breath: float = 0.5 - 0.5 * cos((_time / BREATH + middle.x * 0.0137) * TAU)
		draw_texture_rect(ChestMarks.glow(), rect.grow(rect.size.x * 0.4), false, Color(LIGHT, lerpf(LEAST, MOST, breath)))
		if _crossed[index]:
			var arm: Vector2 = rect.size * 0.27
			for way: Vector2 in [arm, Vector2(-arm.x, arm.y)]:
				draw_line(middle - way, middle + way, EDGE, rect.size.x * 0.17)
			for way: Vector2 in [arm, Vector2(-arm.x, arm.y)]:
				draw_line(middle - way * 0.94, middle + way * 0.94, CROSS, rect.size.x * 0.1)
