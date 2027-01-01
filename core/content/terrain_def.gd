class_name TerrainDef
extends RefCounted
## One terrain type from data/terrain.json.


## A rare, named shape among a terrain's map decorations (a crater among mountains): its art is
## assets/decor/<terrain id>_<id>.png; its name on the map is one word or phrase from each list of [member names],
## joined by spaces ("The Ashen" + "Maw").
class LandmarkKind:
	var id: String = ""
	var names: Array[PackedStringArray] = []

var id: String = ""
var name: String = ""
## Action points an army spends to enter a tile of this terrain.
var move_cost: int = 1
var passable: bool = true
## Placeholder colour until assets/terrain/<id>.png exists.
var color: Color = Color.MAGENTA
## Light this terrain gives off on the map (lava), as strong as its alpha; transparent for none. How much it
## shows depends on the world's light (glow in data/worlds.json look).
var glow: Color = Color(0, 0, 0, 0)
## Obstacles scattered over the middle of a battlefield fought on this terrain.
var battle: Array[BattleLayoutDef.Scatter] = []
## Units standing here at the end of a month lose this share of their maximum hit points (lava); 0 for none.
var burn_percent: int = 0
## Cold or heat: a player's army standing here at the end of a month without a shelter does not heal and loses
## [member harm_percent] of its hit points to [member harm_type] ("cold", "fire" or "pressure", see [Perils]); 0 for none.
var harm_type: String = ""
var harm_percent: int = 0
## Armies standing here are hidden from their enemies and ambush them ([Stealth]).
var conceals: bool = false
## Another terrain whose art this one's tiles show as their ground when this one has none of its own (forests
## stand on the plains' grass); empty for none.
var ground: String = ""
## Whether this terrain's map decorations sway in the wind and take on the grass's warm light (trees); without,
## they stand still and are drawn as they are (hills).
var wind: bool = false
## How they move instead of in the wind: "surge" (long plants that the water swings to and fro) or "steam" (they stand still, and
## steam rises from the mouths assets/decor/<terrain id>_steam.json names); "" for neither.
var motion: String = ""
## What shows on the sea above it ([constant Fishing.SIGNS]); "" for nothing.
var sign_above: String = ""
const SURGE: String = "surge"
const STEAM: String = "steam"
## How much larger than its tile each map decoration is drawn (it stands in the tile's lower part and reaches
## over the tiles around it).
var decor_scale: float = 1.3
## How far up in its tile each decoration stands, as a share of the tile: 0 on its lower edge (trees, whose crowns reach over the tile
## behind), more for one that should have its own ground on all sides.
var decor_lift: float = 0.0
## How bright its map decorations are drawn (1 as painted; mountains a little darker, to sit on the grass).
var decor_light: float = 1.0
## Its decorations are drawn in front of others they overlap, also those standing a row nearer (mountains over
## hills, so their rock never shows hill texture over it).
var decor_front: bool = false
## "shallow" or "deep" for water, drawn moving on the map ([WaterLayer]); empty for land.
var water: String = ""
## Where two terrains with art meet on the map, the one with the higher blend fades softly over the other's
## edge (grass over swamp, land over sea); 0 if not given.
var blend: int = 0
## The share of this terrain's tiles (percent) that show a landmark instead of an ordinary decoration, never two
## side by side, and the kinds of landmark.
var landmark_percent: int = 0
var landmarks: Array[LandmarkKind] = []
## The map draws no ground here: the world below shows through (open sky above the mortal world; see
## [member WorldDef.below]).
var see_through: bool = false
## Trait rules that let units cross it although it is impassable ("flying", "swimming": [constant TraitDef.RULES]).
var crossed_by: PackedStringArray = PackedStringArray()
## Ground beneath the sea ([Depths]): nobody flies over it.
var underwater: bool = false
## How thick the cloud drawn on this tile is, 0..1 (0: no cloud); clouds are drawn soft-edged over the world
## below by the map's cloud layer.
var cloud: float = 0.0


static func from_dict(data: Dictionary, errors: PackedStringArray) -> TerrainDef:
	var def: TerrainDef = TerrainDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.move_cost = DictRead.get_int(data, "move_cost", 1)
	def.passable = DictRead.get_bool(data, "passable", true)
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.MAGENTA)
	def.glow = Color.from_string(DictRead.get_string(data, "glow"), Color(0, 0, 0, 0))
	def.battle = BattleLayoutDef.Scatter.list_from(DictRead.get_dict_array(data, "battle"))
	def.burn_percent = clampi(DictRead.get_int(data, "burn_percent"), 0, 100)
	var harm: Dictionary = DictRead.get_dict(data, "harm")
	if not harm.is_empty():
		def.harm_type = DictRead.get_string(harm, "type")
		def.harm_percent = clampi(DictRead.get_int(harm, "percent"), 0, 100)
		if not Perils.SPARED_BY.has(def.harm_type):
			errors.append("terrain '%s': harm type must be one of %s" % [def.id, ", ".join(Perils.SPARED_BY.keys())])
	def.conceals = DictRead.get_bool(data, "conceals")
	def.ground = DictRead.get_string(data, "ground")
	def.wind = DictRead.get_bool(data, "wind")
	def.sign_above = DictRead.get_string(data, "sign_above")
	if not def.sign_above.is_empty() and not Fishing.SIGNS.has(def.sign_above):
		errors.append("terrain '%s': unknown sign_above '%s' (%s)" % [def.id, def.sign_above, ", ".join(Fishing.SIGNS)])
	def.motion = DictRead.get_string(data, "motion")
	if not def.motion.is_empty() and not [SURGE, STEAM].has(def.motion):
		errors.append("terrain '%s': unknown motion '%s' (%s or %s)" % [def.id, def.motion, SURGE, STEAM])
	def.decor_scale = clampf(DictRead.get_float(data, "decor_scale", 1.3), 0.5, 3.0)
	def.blend = DictRead.get_int(data, "blend")
	def.decor_lift = clampf(DictRead.get_float(data, "decor_lift", 0.0), 0.0, 1.0)
	def.decor_light = clampf(DictRead.get_float(data, "decor_light", 1.0), 0.2, 2.0)
	def.decor_front = DictRead.get_bool(data, "decor_front")
	def.water = DictRead.get_string(data, "water")
	if not def.water in ["", "shallow", "deep"]:
		errors.append("terrain '%s': water must be shallow or deep" % def.id)
	def.underwater = DictRead.get_bool(data, "underwater")
	def.see_through = DictRead.get_bool(data, "see_through")
	def.crossed_by = DictRead.get_string_array(data, "crossed_by")
	for rule: String in def.crossed_by:
		if not TraitDef.RULES.has(rule):
			errors.append("terrain '%s': crossed_by names unknown rule '%s'" % [def.id, rule])
	def.cloud = clampf(DictRead.get_float(data, "cloud"), 0.0, 1.0)
	def.landmark_percent = clampi(DictRead.get_int(data, "landmark_percent"), 0, 100)
	for entry: Dictionary in DictRead.get_dict_array(data, "landmarks"):
		var kind: LandmarkKind = LandmarkKind.new()
		kind.id = DictRead.get_string(entry, "id")
		for words: Variant in DictRead.get_array(entry, "names"):
			var list: PackedStringArray = PackedStringArray()
			if words is Array:
				var raw: Array = words
				list = PackedStringArray(raw)
			kind.names.append(list)
			if list.is_empty():
				errors.append("terrain '%s': landmark '%s' has an empty list of names" % [def.id, kind.id])
		if kind.id.is_empty() or kind.names.is_empty():
			errors.append("terrain '%s': a landmark needs an id and names" % def.id)
		def.landmarks.append(kind)
	if def.id.is_empty():
		errors.append("terrain entry without an id")
	if def.move_cost < 1:
		errors.append("terrain '%s': move_cost must be at least 1" % def.id)
	return def
