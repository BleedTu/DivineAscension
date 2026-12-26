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
## The room of a tower built of [member wall] with [member gate] inside the defender's zone, in squares across and down, instead of a
## wall line; (0, 0) for none.
var tower: Vector2i = Vector2i.ZERO
## A belt of an object that stings ([member BattleObjectDef.sting]) before the defenders, over the whole breadth of the field: which, how many squares
## deep, and on how many percent of its squares; "" for none.
var belt: String = ""
var belt_deep: int = 2
var belt_share: int = 100
## For how many rounds the defenders wait behind the belt before they attack.
var belt_patience: int = 20
## How many percent of their strength defenders are worth behind this wall or belt, for whoever weighs an attack.
var worth: int = 100


static func from_dict(data: Dictionary, errors: PackedStringArray) -> BattleLayoutDef:
	var def: BattleLayoutDef = BattleLayoutDef.new()
	def.id = DictRead.get_string(data, "id")
	def.scatter = Scatter.list_from(DictRead.get_dict_array(data, "scatter"))
	def.wall = DictRead.get_string(data, "wall")
	def.gate = DictRead.get_string(data, "gate", def.wall)
	def.gate_size = maxi(DictRead.get_int(data, "gate_size", 2), 0)
	var room: Array = DictRead.get_array(data, "tower")
	if room.size() == 2:
		def.tower = Vector2i(maxi(roundi(DictRead.to_float(room[0])), 1), maxi(roundi(DictRead.to_float(room[1])), def.gate_size))
		if def.wall.is_empty() or def.gate_size < 1:
			errors.append("battle layout '%s': a tower needs a wall and a gate" % def.id)
	var given: Dictionary = DictRead.get_dict(data, "belt")
	def.belt = DictRead.get_string(given, "object")
	def.belt_deep = clampi(DictRead.get_int(given, "deep", 2), 1, 8)
	def.belt_share = clampi(DictRead.get_int(given, "share", 100), 1, 100)
	def.belt_patience = maxi(DictRead.get_int(given, "patience", def.belt_patience), 0)
	def.worth = maxi(DictRead.get_int(data, "worth", 100), 1)
	if def.id.is_empty():
		errors.append("battle layout without an id")
	return def


## Every object id this layout uses.
func referenced_objects() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for entry: Scatter in scatter:
		ids.append(entry.object)
	if not belt.is_empty():
		ids.append(belt)
	if not wall.is_empty():
		ids.append(wall)
		ids.append(gate)
	return ids
