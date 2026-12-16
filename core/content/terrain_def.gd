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
## Units standing here at the end of a month lose this share of their maximum hit points (lava); 0 for none.
var burn_percent: int = 0
## Fewest and most decorations (trees) the world map scatters over each tile, from assets/decor/<id>_<n>.png.
var decor: Vector2i = Vector2i.ZERO


static func from_dict(data: Dictionary, errors: PackedStringArray) -> TerrainDef:
	var def: TerrainDef = TerrainDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.move_cost = DictRead.get_int(data, "move_cost", 1)
	def.passable = DictRead.get_bool(data, "passable", true)
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.MAGENTA)
	def.battle = BattleLayoutDef.Scatter.list_from(DictRead.get_dict_array(data, "battle"))
	def.burn_percent = clampi(DictRead.get_int(data, "burn_percent"), 0, 100)
	var counts: Array = DictRead.get_array(data, "decor")
	if counts.size() == 2 and (counts[0] is float or counts[0] is int) and (counts[1] is float or counts[1] is int):
		var fewest: float = counts[0]
		var most: float = counts[1]
		def.decor = Vector2i(clampi(roundi(fewest), 0, 12), clampi(roundi(most), 0, 12))
		if def.decor.x > def.decor.y:
			errors.append("terrain '%s': decor must be [fewest, most]" % def.id)
	elif not counts.is_empty():
		errors.append("terrain '%s': decor must be [fewest, most]" % def.id)
	if def.id.is_empty():
		errors.append("terrain entry without an id")
	if def.move_cost < 1:
		errors.append("terrain '%s': move_cost must be at least 1" % def.id)
	return def
