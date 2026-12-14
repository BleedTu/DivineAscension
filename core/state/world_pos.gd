class_name WorldPos
extends RefCounted
## A place in the game: which world, and which tile in it. Every position in core/ is a WorldPos, so no code
## assumes there is only one map.

var world: int = 0
var cell: Vector2i = Vector2i.ZERO


static func at(world_index: int, tile: Vector2i) -> WorldPos:
	var pos: WorldPos = WorldPos.new()
	pos.world = world_index
	pos.cell = tile
	return pos


func equals(other: WorldPos) -> bool:
	return other != null and other.world == world and other.cell == cell


func duplicate_pos() -> WorldPos:
	return WorldPos.at(world, cell)


func to_dict() -> Dictionary:
	return {"w": world, "x": cell.x, "y": cell.y}


static func from_dict(data: Dictionary) -> WorldPos:
	return WorldPos.at(DictRead.get_int(data, "w"), Vector2i(DictRead.get_int(data, "x"), DictRead.get_int(data, "y")))


func _to_string() -> String:
	return "(%d: %d,%d)" % [world, cell.x, cell.y]
