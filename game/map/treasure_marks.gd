class_name TreasureMarks
extends Node2D
## The crosses on the player's map: buried treasures a map told them of ([member PlayerState.marks], [Treasures]). Drawn over the fog. The
## tile itself looks like any other.

const CROSS: Color = Color(0.86, 0.16, 0.12)
const EDGE: Color = Color(0.05, 0.03, 0.02, 0.9)

## The tiles with a cross.
var _places: Array[Rect2] = []


func clear() -> void:
	_places.clear()
	queue_redraw()


func add(rect: Rect2) -> void:
	_places.append(rect)


func _draw() -> void:
	for rect: Rect2 in _places:
		var middle: Vector2 = rect.get_center()
		var arm: Vector2 = rect.size * 0.27
		var ways: Array[Vector2] = [arm, Vector2(-arm.x, arm.y)]
		for way: Vector2 in ways:
			draw_line(middle - way, middle + way, EDGE, rect.size.x * 0.17)
		for way: Vector2 in ways:
			draw_line(middle - way * 0.94, middle + way * 0.94, CROSS, rect.size.x * 0.1)
