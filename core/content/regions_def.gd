class_name RegionsDef
extends RefCounted
## Regions and control (data/regions.json, which explains every field): how a world is divided into regions
## ([RegionMaker]), how a faction's control of one grows and what it brings ([RegionControl]), and their names.

## How one world is divided.
class Division:
	var world: String = ""
	## About how many land tiles a region has.
	var size: int = 200
	## Terrain that does not count as land, and up to how many tiles of it surrounded by land are a lake, which belongs
	## whole to one region.
	var water: PackedStringArray = PackedStringArray()
	var lake: int = 150
	## How hard terrain is to cross for a growing region, by terrain id; missing: its move cost.
	var cross: Dictionary[String, int] = {}

## Control from [member from] on brings [member goods] percent of a site's income.
class Band:
	var id: String = ""
	var from: int = 0
	var goods: int = 100

## Names for regions whose main terrain is one of [member terrain]: a word of each list, joined.
class Names:
	var terrain: PackedStringArray = PackedStringArray()
	var first: PackedStringArray = PackedStringArray()
	var last: PackedStringArray = PackedStringArray()

## The most a region's border may cost to cross ([member Division.cross]).
const MOST_CROSS: int = 30

var divisions: Dictionary[String, Division] = {}
var bands: Array[Band] = []
var names: Array[Names] = []
## Points of control: see "control" in data/regions.json.
var change: int = 10
var sites: int = 50
var centre: int = 15
var seat: int = 30
var fort: int = 15
var near: int = 25
var per_step: int = 8
var far: int = -25
var troop: float = 1.0
var troops_most: int = 30
var enemy_troop: float = 1.0
var enemy_troops_most: int = 30
var weights: Dictionary[String, int] = {}
var forts: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RegionsDef:
	var def: RegionsDef = RegionsDef.new()
	for entry: Dictionary in DictRead.get_dict_array(data, "worlds"):
		var division: Division = Division.new()
		division.world = DictRead.get_string(entry, "id")
		division.size = clampi(DictRead.get_int(entry, "size", 200), 20, 10000)
		division.water = DictRead.get_string_array(entry, "water")
		division.lake = maxi(DictRead.get_int(entry, "lake", 150), 0)
		var cross: Dictionary = DictRead.get_dict(entry, "cross")
		for terrain_id: Variant in cross:
			division.cross[str(terrain_id)] = clampi(DictRead.get_int(cross, str(terrain_id), 1), 1, MOST_CROSS)
		def.divisions[division.world] = division
	for entry: Dictionary in DictRead.get_dict_array(data, "names"):
		var names_here: Names = Names.new()
		names_here.terrain = DictRead.get_string_array(entry, "terrain")
		names_here.first = DictRead.get_string_array(entry, "first")
		names_here.last = DictRead.get_string_array(entry, "last")
		if names_here.first.is_empty() or names_here.last.is_empty():
			errors.append("regions.json: names need words in first and last")
			continue
		def.names.append(names_here)
	if def.names.is_empty() and not def.divisions.is_empty():
		errors.append("regions.json: no names")
	var control: Dictionary = DictRead.get_dict(data, "control")
	def.change = clampi(DictRead.get_int(control, "change", def.change), 1, 100)
	def.sites = DictRead.get_int(control, "sites", def.sites)
	def.centre = DictRead.get_int(control, "centre", def.centre)
	def.seat = DictRead.get_int(control, "seat", def.seat)
	def.fort = DictRead.get_int(control, "fort", def.fort)
	def.near = DictRead.get_int(control, "near", def.near)
	def.per_step = maxi(DictRead.get_int(control, "per_step", def.per_step), 0)
	def.far = mini(DictRead.get_int(control, "far", def.far), def.near)
	def.troop = maxf(DictRead.get_float(control, "troop", def.troop), 0.0)
	def.troops_most = maxi(DictRead.get_int(control, "troops_most", def.troops_most), 0)
	def.enemy_troop = maxf(DictRead.get_float(control, "enemy_troop", def.enemy_troop), 0.0)
	def.enemy_troops_most = maxi(DictRead.get_int(control, "enemy_troops_most", def.enemy_troops_most), 0)
	var weights_given: Dictionary = DictRead.get_dict(control, "weights")
	for site_id: Variant in weights_given:
		def.weights[str(site_id)] = maxi(DictRead.get_int(weights_given, str(site_id), 1), 0)
	def.forts = DictRead.get_string_array(control, "forts")
	for entry: Dictionary in DictRead.get_dict_array(control, "bands"):
		var band: Band = Band.new()
		band.id = DictRead.get_string(entry, "id")
		band.from = DictRead.get_int(entry, "from")
		band.goods = clampi(DictRead.get_int(entry, "goods", 100), 0, 100)
		if not def.bands.is_empty() and band.from <= def.bands[-1].from:
			errors.append("regions.json: band '%s' must start above the one before it" % band.id)
		def.bands.append(band)
	if def.bands.is_empty() or def.bands[0].from > 0:
		errors.append("regions.json: the first band must start at 0")
	return def


## Reports terrain, sites and worlds [param content] does not have.
func check(content: ContentDB) -> void:
	for division: Division in divisions.values():
		if content.get_world(division.world) == null:
			content.errors.append("regions.json names unknown world '%s'" % division.world)
		for terrain_id: String in division.water + PackedStringArray(division.cross.keys()):
			if content.get_terrain(terrain_id) == null:
				content.errors.append("regions.json names unknown terrain '%s'" % terrain_id)
	for site_id: String in forts + PackedStringArray(weights.keys()):
		if content.get_site(site_id) == null:
			content.errors.append("regions.json names unknown site '%s'" % site_id)


## The band [param control] falls in.
func band_of(control: int) -> Band:
	var found: Band = bands[0]
	for band: Band in bands:
		if control >= band.from:
			found = band
	return found


## How much holding a site counts toward control of its region.
func weight_of(site: SiteDef) -> int:
	if site == null:
		return 0
	if weights.has(site.id):
		return weights[site.id]
	return 1 if site.is_lair or (site.capturable and not site.income.is_empty()) else 0


## Which of [member names] fits a region of [param terrain_id].
func names_for(terrain_id: String) -> int:
	for index: int in names.size():
		if names[index].terrain.has(terrain_id):
			return index
	return 0


## The name picked by [param words]: which of [member names], then the word of its first and last list.
func name_of(words: Vector3i) -> String:
	if names.is_empty():
		return ""
	var list: Names = names[clampi(words.x, 0, names.size() - 1)]
	return list.first[posmod(words.y, list.first.size())] + list.last[posmod(words.z, list.last.size())]
