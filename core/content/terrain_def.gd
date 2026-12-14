class_name TerrainDef
extends RefCounted
## One terrain type from data/terrain.json.

var id: String = ""
var name: String = ""
## Action points an army spends to enter a tile of this terrain.
var move_cost: int = 1
var passable: bool = true
## Placeholder colour until assets/terrain/<id>.png exists.
var color: Color = Color.MAGENTA
## Obstacles scattered over the middle of a battlefield fought on this terrain.
var battle: Array[BattleLayoutDef.Scatter] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> TerrainDef:
	var def: TerrainDef = TerrainDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.move_cost = DictRead.get_int(data, "move_cost", 1)
	def.passable = DictRead.get_bool(data, "passable", true)
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.MAGENTA)
	def.battle = BattleLayoutDef.Scatter.list_from(DictRead.get_dict_array(data, "battle"))
	if def.id.is_empty():
		errors.append("terrain entry without an id")
	if def.move_cost < 1:
		errors.append("terrain '%s': move_cost must be at least 1" % def.id)
	return def
