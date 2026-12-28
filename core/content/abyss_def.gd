class_name AbyssDef
extends RefCounted
## What goes on in the deep (data/bands.json "wildlife" "abyss"; the rules are in [Abyss]).

## The land that counts as the deep.
var terrain: PackedStringArray = PackedStringArray()
## The site a dead giant is; "": none ever sink. How likely one does each month in percent, how many lie there at once at most, and for how
## many months one lasts.
var whale: String = ""
var whale_chance: int = 0
var whales: int = 1
var whale_months: Vector2i = Vector2i(6, 9)
## The bands (data/bands.json) it draws, from how many tiles away they smell it, and how likely another one comes each month.
var draws: PackedStringArray = PackedStringArray()
var smelled: int = 12
var draw_chance: int = 0
## How far from it they appear: the least and the most tiles.
var draw_from: Vector2i = Vector2i(5, 10)
## The band that is the great beast, and the loot table (data/items.json) of what it has with it.
var beast: String = ""
var beast_treasure: String = ""
## The one Leviathan ([Leviathan]).
var leviathan: LeviathanDef = LeviathanDef.new()


static func from_dict(data: Dictionary) -> AbyssDef:
	var def: AbyssDef = AbyssDef.new()
	def.terrain = DictRead.get_string_array(data, "terrain")
	var fall: Dictionary = DictRead.get_dict(data, "whale_fall")
	def.whale = DictRead.get_string(fall, "site")
	def.whale_chance = clampi(DictRead.get_int(fall, "chance"), 0, 100)
	def.whales = maxi(DictRead.get_int(fall, "most", 1), 0)
	def.whale_months = MindsDef._pair(fall, "months", def.whale_months, 1)
	def.draws = DictRead.get_string_array(fall, "draws")
	def.smelled = maxi(DictRead.get_int(fall, "smelled", def.smelled), 0)
	def.draw_chance = clampi(DictRead.get_int(fall, "draw_chance"), 0, 100)
	def.draw_from = MindsDef._pair(fall, "draw_from", def.draw_from, 1)
	var alone: Dictionary = DictRead.get_dict(data, "beast")
	def.beast = DictRead.get_string(alone, "band")
	def.beast_treasure = DictRead.get_string(alone, "treasure")
	def.leviathan = LeviathanDef.from_dict(DictRead.get_dict(data, "leviathan"))
	return def


## Says what in it names something that does not exist.
func check(content: ContentDB) -> void:
	leviathan.check(content)
	for terrain_id: String in terrain:
		if not content.terrain.has(terrain_id):
			content.errors.append("the abyss names unknown terrain '%s'" % terrain_id)
	if not whale.is_empty() and not content.sites.has(whale):
		content.errors.append("the abyss names unknown site '%s'" % whale)
	for band_id: String in draws + (PackedStringArray([beast]) if not beast.is_empty() else PackedStringArray()):
		if not content.bands.has(band_id) or content.bands[band_id].animals == null or content.bands[band_id].hunts == null:
			content.errors.append("the abyss names '%s', which is no band of hunting animals" % band_id)
	if not beast_treasure.is_empty() and not content.loot_tables.has(beast_treasure):
		content.errors.append("the abyss names unknown loot table '%s'" % beast_treasure)
