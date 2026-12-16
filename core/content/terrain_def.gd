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
## Another terrain whose art this one's tiles show as their ground when this one has none of its own (forests
## stand on the plains' grass); empty for none.
var ground: String = ""
## Whether this terrain's map decorations sway in the wind and take on the grass's warm light (trees); without,
## they stand still and are drawn as they are (hills).
var wind: bool = false
## How much larger than its tile each map decoration is drawn (it stands in the tile's lower part and reaches
## over the tiles around it).
var decor_scale: float = 1.3
## Where two terrains with art meet on the map, the one with the higher blend fades softly over the other's
## edge (grass over swamp, land over sea); 0 if not given.
var blend: int = 0


static func from_dict(data: Dictionary, errors: PackedStringArray) -> TerrainDef:
	var def: TerrainDef = TerrainDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.move_cost = DictRead.get_int(data, "move_cost", 1)
	def.passable = DictRead.get_bool(data, "passable", true)
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.MAGENTA)
	def.battle = BattleLayoutDef.Scatter.list_from(DictRead.get_dict_array(data, "battle"))
	def.burn_percent = clampi(DictRead.get_int(data, "burn_percent"), 0, 100)
	def.ground = DictRead.get_string(data, "ground")
	def.wind = DictRead.get_bool(data, "wind")
	def.decor_scale = clampf(DictRead.get_float(data, "decor_scale", 1.3), 0.5, 3.0)
	def.blend = DictRead.get_int(data, "blend")
	if def.id.is_empty():
		errors.append("terrain entry without an id")
	if def.move_cost < 1:
		errors.append("terrain '%s': move_cost must be at least 1" % def.id)
	return def
