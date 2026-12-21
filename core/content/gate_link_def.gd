class_name GateLinkDef
extends RefCounted
## Gates between two worlds from the "gates" list of data/worlds.json: which site marks each end, how many
## pairs to make, how far apart they stand, and who guards each end.

## Site (data/sites.json) placed at both ends.
var site: String = ""
## The two world ids the gates join.
var worlds: PackedStringArray = PackedStringArray()
## Gate pairs to make at the base size; grown on bigger maps as [member scale] says ([method WorldDef.scaled]).
var count: int = 1
var scale: String = WorldDef.SIDE
## Minimum tiles between two gate ends on the same world.
var spacing: int = 8
## Minimum tiles between a gate end and any player's start.
var min_start_distance: int = 6
## Independent group guarding the gate end on a world, by world id.
var guards: Dictionary[String, String] = {}
## Both ends on the same tile of their worlds, one straight above the other (a mountain reaching into the
## clouds); the second world's end gets ground under it when it has none ([method WorldGenerator.raise_ground]).
var stacked: bool = false
## Terrain the first world's end stands on (empty: any land).
var terrain: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> GateLinkDef:
	var def: GateLinkDef = GateLinkDef.new()
	def.site = DictRead.get_string(data, "site")
	def.worlds = DictRead.get_string_array(data, "worlds")
	def.count = maxi(DictRead.get_int(data, "count", 1), 0)
	def.scale = DictRead.get_string(data, "scale", WorldDef.SIDE)
	if not [WorldDef.AREA, WorldDef.SIDE, WorldDef.FIXED].has(def.scale):
		errors.append("gate '%s' scales by '%s' (area, side or fixed)" % [def.site, def.scale])
	def.spacing = maxi(DictRead.get_int(data, "spacing", 8), 0)
	def.min_start_distance = maxi(DictRead.get_int(data, "min_start_distance", 6), 0)
	def.stacked = DictRead.get_bool(data, "stacked")
	def.terrain = DictRead.get_string_array(data, "terrain")
	var guard_data: Dictionary = DictRead.get_dict(data, "guards")
	for key: Variant in guard_data.keys():
		def.guards[str(key)] = DictRead.get_string(guard_data, str(key))
	if def.site.is_empty():
		errors.append("gate entry without a site")
	if def.worlds.size() != 2 or def.worlds[0] == def.worlds[1]:
		errors.append("gate '%s' must join two different worlds" % def.site)
	return def


## The guard group at the end on [param world_id]; "" for none.
func guard_on(world_id: String) -> String:
	return guards[world_id] if guards.has(world_id) else ""
