class_name BattleLayoutDef
extends RefCounted
## What a site adds to the battlefields fought on it: scattered objects (houses, rubble) and an optional wall
## line with a gate in front of the defender. From the "layouts" list in data/battlefield.json.
## [BattleLayoutDef.Scatter] is also how terrain lists its obstacles (the "battle" list in data/terrain.json).

## Objects of one kind scattered over part of the field: a fixed [member count], or a [member density] (share of
## the squares in that part).
class Scatter:
	var object: String = ""
	var count: int = 0
	var density: float = 0.0

	static func list_from(entries: Array[Dictionary]) -> Array[Scatter]:
		var result: Array[Scatter] = []
		for entry: Dictionary in entries:
			var scatter: Scatter = Scatter.new()
			scatter.object = DictRead.get_string(entry, "object")
			scatter.count = maxi(DictRead.get_int(entry, "count"), 0)
			scatter.density = clampf(DictRead.get_float(entry, "density"), 0.0, 0.9)
			result.append(scatter)
		return result

var id: String = ""
## Placed in the defender's half of the field.
var scatter: Array[Scatter] = []
## Object id of the wall line; "" for no wall.
var wall: String = ""
## Object id of the gate in the middle of the wall line.
var gate: String = ""
var gate_size: int = 2
## How many percent of their strength defenders are worth behind this wall, for whoever weighs an attack.
var worth: int = 100


static func from_dict(data: Dictionary, errors: PackedStringArray) -> BattleLayoutDef:
	var def: BattleLayoutDef = BattleLayoutDef.new()
	def.id = DictRead.get_string(data, "id")
	def.scatter = Scatter.list_from(DictRead.get_dict_array(data, "scatter"))
	def.wall = DictRead.get_string(data, "wall")
	def.gate = DictRead.get_string(data, "gate", def.wall)
	def.gate_size = maxi(DictRead.get_int(data, "gate_size", 2), 0)
	def.worth = maxi(DictRead.get_int(data, "worth", 100), 1)
	if def.id.is_empty():
		errors.append("battle layout without an id")
	return def


## Every object id this layout uses.
func referenced_objects() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for entry: Scatter in scatter:
		ids.append(entry.object)
	if not wall.is_empty():
		ids.append(wall)
		ids.append(gate)
	return ids
