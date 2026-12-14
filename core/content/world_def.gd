class_name WorldDef
extends RefCounted
## One world (map layer) from data/worlds.json, with the settings its generator uses.

## A band of the noise range (0..1) that becomes one terrain. Bands are checked in order; the first whose
## [member upper] is above the value wins.
class Band:
	var upper: float = 1.0
	## Terrain id, or "@lowland" to look the tile up in the lowland bands by moisture instead.
	var terrain: String = ""

## Marker terrain in elevation bands meaning "pick by moisture from the lowland bands".
const LOWLAND: String = "@lowland"

var id: String = ""
var name: String = ""
var width: int = 40
var height: int = 28
var noise_frequency: float = 0.09
## Forces the map's border into the lowest elevation band, so worlds read as islands.
var edge_sea: bool = true
var elevation_bands: Array[Band] = []
var lowland_bands: Array[Band] = []
## Terrain players prefer to start on.
var start_terrain: String = ""
## The largest connected passable area must cover at least this share of the map, or the map is rerolled.
var min_land_share: float = 0.35


static func from_dict(data: Dictionary, errors: PackedStringArray) -> WorldDef:
	var def: WorldDef = WorldDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.width = DictRead.get_int(data, "width", 40)
	def.height = DictRead.get_int(data, "height", 28)
	var generator: Dictionary = DictRead.get_dict(data, "generator")
	def.noise_frequency = DictRead.get_float(generator, "noise_frequency", 0.09)
	def.edge_sea = DictRead.get_bool(generator, "edge_sea", true)
	def.elevation_bands = _read_bands(generator, "elevation_bands")
	def.lowland_bands = _read_bands(generator, "lowland_bands")
	def.start_terrain = DictRead.get_string(generator, "start_terrain")
	def.min_land_share = DictRead.get_float(generator, "min_land_share", 0.35)
	if def.id.is_empty():
		errors.append("world entry without an id")
	if def.width < 8 or def.height < 8:
		errors.append("world '%s': map must be at least 8x8" % def.id)
	if def.elevation_bands.is_empty():
		errors.append("world '%s': no elevation_bands" % def.id)
	return def


## Every terrain id the bands name (without the lowland marker), for reference checks.
func referenced_terrain() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for band: Band in elevation_bands + lowland_bands:
		if band.terrain != LOWLAND:
			ids.append(band.terrain)
	if not start_terrain.is_empty():
		ids.append(start_terrain)
	return ids


static func _read_bands(data: Dictionary, key: String) -> Array[Band]:
	var bands: Array[Band] = []
	for entry: Dictionary in DictRead.get_dict_array(data, key):
		var band: Band = Band.new()
		band.upper = DictRead.get_float(entry, "max", 1.0)
		band.terrain = DictRead.get_string(entry, "terrain")
		bands.append(band)
	return bands
