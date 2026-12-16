class_name RegionLayoutDef
extends RefCounted
## The composition of a world made by the "regions" generator (data/worlds.json, generator "type": "regions"),
## as in Hell: a background terrain, a border around the map, regions placed roughly where the config says
## (each a ragged blob of its own terrain), winding passages joining them and wider patches along the passages.
## A region can be a wall of impassable terrain with narrow passages carved through it (a mountain range). What
## is random is the exact shape of everything; the composition stays the same in every game.
##
## Positions and sizes are shares of the map (0..1), so the same layout works at any map size.

## Region id given to passage and patch tiles outside every region, for site rules ("regions": ["passages"]).
const PASSAGES: String = "passages"

## One region: where it sits and its terrain.
class Region:
	var id: String = ""
	var terrain: String = ""
	## Centre, as shares of the map's width and height.
	var at: Vector2 = Vector2(0.5, 0.5)
	## Half-width and half-height, as shares of the map.
	var size: Vector2 = Vector2(0.1, 0.1)
	## Passages carved through the region (for impassable regions): their terrain and how many cross it.
	var passage_terrain: String = ""
	var passage_count: int = 0

## Terrain everywhere nothing else is.
var fill: String = ""
## Border around the map: terrain, width in tiles, and up to how many tiles further in it reaches at random.
var border_terrain: String = ""
var border_width: int = 1
var border_ragged: int = 1
var regions: Array[Region] = []
## How far (share of the map) each region's centre may move from its place.
var jitter: float = 0.03
## How ragged region edges are: 0 for ellipses.
var ragged: float = 0.35
## Passages between regions: terrain, width range in tiles, how much they wander (0 straight, 1 a lot), which
## regions they join, and how many extra random joins are added.
var link_terrain: String = ""
var link_width: Vector2i = Vector2i(1, 2)
var link_wander: float = 0.5
var link_pairs: Array[PackedStringArray] = []
var link_extra: int = 0
## Wider patches along the passages: terrain, how many, radius range in tiles.
var patch_terrain: String = ""
var patch_count: int = 0
var patch_size: Vector2i = Vector2i(2, 3)


static func from_dict(data: Dictionary, world_id: String, errors: PackedStringArray) -> RegionLayoutDef:
	var def: RegionLayoutDef = RegionLayoutDef.new()
	def.fill = DictRead.get_string(data, "fill")
	var border: Dictionary = DictRead.get_dict(data, "border")
	def.border_terrain = DictRead.get_string(border, "terrain")
	def.border_width = maxi(DictRead.get_int(border, "width", 1), 0)
	def.border_ragged = maxi(DictRead.get_int(border, "ragged", 1), 0)
	def.jitter = maxf(DictRead.get_float(data, "jitter", 0.03), 0.0)
	def.ragged = maxf(DictRead.get_float(data, "ragged", 0.35), 0.0)
	for entry: Dictionary in DictRead.get_dict_array(data, "regions"):
		var area: Region = Region.new()
		area.id = DictRead.get_string(entry, "id")
		area.terrain = DictRead.get_string(entry, "terrain")
		area.at = _pair(entry, "at", Vector2(0.5, 0.5))
		area.size = _pair(entry, "size", Vector2(0.1, 0.1))
		var passages: Dictionary = DictRead.get_dict(entry, "passages")
		area.passage_terrain = DictRead.get_string(passages, "terrain")
		area.passage_count = maxi(DictRead.get_int(passages, "count"), 0)
		if area.id.is_empty() or area.id == PASSAGES:
			errors.append("world '%s': a region needs an id other than '%s'" % [world_id, PASSAGES])
		def.regions.append(area)
	var links: Dictionary = DictRead.get_dict(data, "links")
	def.link_terrain = DictRead.get_string(links, "terrain")
	var width: Vector2 = _pair(links, "width", Vector2(1, 2))
	def.link_width = Vector2i(maxi(roundi(width.x), 1), maxi(roundi(width.y), roundi(width.x)))
	def.link_wander = clampf(DictRead.get_float(links, "wander", 0.5), 0.0, 1.0)
	def.link_extra = maxi(DictRead.get_int(links, "extra"), 0)
	for pair: Variant in DictRead.get_array(links, "pairs"):
		var ends: PackedStringArray = PackedStringArray()
		if pair is Array:
			for end: Variant in pair:
				ends.append(str(end))
		if ends.size() != 2 or def.region(ends[0]) == null or def.region(ends[1]) == null:
			errors.append("world '%s': link %s must join two of its regions" % [world_id, str(pair)])
			continue
		def.link_pairs.append(ends)
	var patches: Dictionary = DictRead.get_dict(data, "patches")
	def.patch_terrain = DictRead.get_string(patches, "terrain")
	def.patch_count = maxi(DictRead.get_int(patches, "count"), 0)
	var radius: Vector2 = _pair(patches, "size", Vector2(2, 3))
	def.patch_size = Vector2i(maxi(roundi(radius.x), 1), maxi(roundi(radius.y), roundi(radius.x)))
	if def.fill.is_empty():
		errors.append("world '%s': a regions generator needs a fill terrain" % world_id)
	return def


func region(region_id: String) -> Region:
	for candidate: Region in regions:
		if candidate.id == region_id:
			return candidate
	return null


## Every region id, plus [constant PASSAGES].
func region_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray([PASSAGES])
	for candidate: Region in regions:
		ids.append(candidate.id)
	return ids


## Every terrain id the layout names, for reference checks.
func referenced_terrain() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for terrain_id: String in [fill, border_terrain, link_terrain, patch_terrain]:
		if not terrain_id.is_empty():
			ids.append(terrain_id)
	for candidate: Region in regions:
		ids.append(candidate.terrain)
		if not candidate.passage_terrain.is_empty():
			ids.append(candidate.passage_terrain)
	return ids


static func _pair(data: Dictionary, key: String, default: Vector2) -> Vector2:
	var values: Array = DictRead.get_array(data, key)
	if values.size() < 2:
		return default
	return Vector2(DictRead.to_float(values[0], default.x), DictRead.to_float(values[1], default.y))
