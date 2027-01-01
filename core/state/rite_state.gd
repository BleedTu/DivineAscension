class_name RiteState
extends RefCounted
## A ritual that takes more movement than an army has in one month, while it is going on ([Rites]).

var ritual: String = ""
## How many people are to be sacrificed.
var count: int = 0
## The movement still to be spent.
var left: int = 0
## Who performs it (unit id), and where.
var unit: int = 0
var pos: WorldPos = null


func to_dict() -> Dictionary:
	return {"ritual": ritual, "count": count, "left": left, "unit": unit, "pos": pos.to_dict()}


static func from_dict(data: Dictionary) -> RiteState:
	var rite: RiteState = RiteState.new()
	rite.ritual = DictRead.get_string(data, "ritual")
	rite.count = maxi(DictRead.get_int(data, "count"), 0)
	rite.left = maxi(DictRead.get_int(data, "left"), 0)
	rite.unit = DictRead.get_int(data, "unit")
	rite.pos = WorldPos.from_dict(DictRead.get_dict(data, "pos"))
	return rite
