class_name WorldDef
extends RefCounted
## One world (map layer) from data/worlds.json, with the settings its generator uses and the rules that
## differ on it. Every world has its own generator block, of one of two types:
## - "noise" (the default): terrain from elevation and moisture noise read through bands; islands of land.
## - "regions": a fixed composition of regions, passages and a border with random shapes ([RegionLayoutDef]),
##   as in Hell.

## A band of the noise range (0..1) that becomes one terrain. Bands are checked in order; the first whose
## [member upper] is above the value wins.
class Band:
	var upper: float = 1.0
	## Terrain id, or "@lowland" to look the tile up in the lowland bands by moisture instead.
	var terrain: String = ""

## How many of one site to place, and on which terrain.
class SiteRule:
	var site: String = ""
	var count: int = 0
	var terrain: PackedStringArray = PackedStringArray()
	## Regions generator only: the regions it may go in (empty for anywhere).
	var regions: PackedStringArray = PackedStringArray()

## Marker terrain in elevation bands meaning "pick by moisture from the lowland bands".
const LOWLAND: String = "@lowland"
const NOISE: String = "noise"
const REGIONS: String = "regions"

var id: String = ""
var name: String = ""
var width: int = 40
var height: int = 28
## Which generator makes the map: [constant NOISE] or [constant REGIONS].
var generator_type: String = NOISE
## The composition for the regions generator; null for noise worlds.
var layout: RegionLayoutDef = null
var noise_frequency: float = 0.09
## Forces the map's border into the lowest elevation band, so worlds read as islands.
var edge_sea: bool = true
var elevation_bands: Array[Band] = []
var lowland_bands: Array[Band] = []
## Terrain players prefer to start on.
var start_terrain: String = ""
## No gate leads here when the game starts: the world is made in every game and reached through a ritual
## that opens the way (data/rituals.json "open_way").
var sealed: bool = false
## Players do not see this world (in the world list) until they learn this secret (data/secrets.json);
## "" for always shown. The rules do not depend on it.
var hidden_until: String = ""
## Site placed under each player's starting army (their first citadel); "" for none.
var start_site: String = ""
## Minimum tiles between two sites (and between a site and a start).
var site_spacing: int = 2
var site_rules: Array[SiteRule] = []
## The largest connected passable area must cover at least this share of the map, or the map is rerolled.
var min_land_share: float = 0.35
## What sites on this world pay, in percent of their normal income, by resource (missing = 100).
var income_percent: Dictionary[String, int] = {}
## Monthly healing on this world in percent of maximum hit points; -1 uses the general rule.
var heal_percent: int = -1
## Months of growth lairs on this world gain each month.
var lair_speed: int = 1
## The sky behind the map and the light on it ([WorldLook]); drawing only.
var look: WorldLook = WorldLook.new()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> WorldDef:
	var def: WorldDef = WorldDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.width = DictRead.get_int(data, "width", 40)
	def.height = DictRead.get_int(data, "height", 28)
	var generator: Dictionary = DictRead.get_dict(data, "generator")
	def.generator_type = DictRead.get_string(generator, "type", NOISE)
	if def.generator_type == REGIONS:
		def.layout = RegionLayoutDef.from_dict(generator, def.id, errors)
	elif def.generator_type != NOISE:
		errors.append("world '%s': unknown generator type '%s'" % [def.id, def.generator_type])
	def.noise_frequency = DictRead.get_float(generator, "noise_frequency", 0.09)
	def.edge_sea = DictRead.get_bool(generator, "edge_sea", true)
	def.elevation_bands = _read_bands(generator, "elevation_bands")
	def.lowland_bands = _read_bands(generator, "lowland_bands")
	def.start_terrain = DictRead.get_string(generator, "start_terrain")
	def.min_land_share = DictRead.get_float(generator, "min_land_share", 0.35)
	def.start_site = DictRead.get_string(generator, "start_site")
	def.sealed = DictRead.get_bool(data, "sealed", false)
	def.hidden_until = DictRead.get_string(data, "hidden_until")
	def.site_spacing = DictRead.get_int(generator, "site_spacing", 2)
	for entry: Dictionary in DictRead.get_dict_array(generator, "sites"):
		var rule: SiteRule = SiteRule.new()
		rule.site = DictRead.get_string(entry, "site")
		rule.count = DictRead.get_int(entry, "count")
		rule.terrain = DictRead.get_string_array(entry, "terrain")
		rule.regions = DictRead.get_string_array(entry, "regions")
		if not rule.regions.is_empty() and def.layout == null:
			errors.append("world '%s': site '%s' names regions, but the world has no regions generator" % [def.id, rule.site])
		elif def.layout != null:
			for region_id: String in rule.regions:
				if not def.layout.region_ids().has(region_id):
					errors.append("world '%s': site '%s' names unknown region '%s'" % [def.id, rule.site, region_id])
		def.site_rules.append(rule)
	var rules: Dictionary = DictRead.get_dict(data, "rules")
	var income: Dictionary = DictRead.get_dict(rules, "income_percent")
	for key: Variant in income.keys():
		def.income_percent[str(key)] = maxi(DictRead.get_int(income, str(key), 100), 0)
	def.heal_percent = clampi(DictRead.get_int(rules, "heal_percent", -1), -1, 100)
	def.lair_speed = maxi(DictRead.get_int(rules, "lair_speed", 1), 0)
	def.look = WorldLook.from_dict(DictRead.get_dict(data, "look"))
	if def.id.is_empty():
		errors.append("world entry without an id")
	if def.width < 8 or def.height < 8:
		errors.append("world '%s': map must be at least 8x8" % def.id)
	if def.elevation_bands.is_empty() and def.layout == null:
		errors.append("world '%s': no elevation_bands" % def.id)
	return def


## [param amount] of [param resource_id] after this world's income rule.
func scale_income(resource_id: String, amount: int) -> int:
	if not income_percent.has(resource_id):
		return amount
	return floori(amount * income_percent[resource_id] / 100.0)


## Every site id this world places, for reference checks.
func referenced_sites() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for rule: SiteRule in site_rules:
		ids.append(rule.site)
	if not start_site.is_empty():
		ids.append(start_site)
	return ids


## Every terrain id the bands name (without the lowland marker), for reference checks.
func referenced_terrain() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for band: Band in elevation_bands + lowland_bands:
		if band.terrain != LOWLAND:
			ids.append(band.terrain)
	if not start_terrain.is_empty():
		ids.append(start_terrain)
	for rule: SiteRule in site_rules:
		ids.append_array(rule.terrain)
	if layout != null:
		ids.append_array(layout.referenced_terrain())
	return ids


static func _read_bands(data: Dictionary, key: String) -> Array[Band]:
	var bands: Array[Band] = []
	for entry: Dictionary in DictRead.get_dict_array(data, key):
		var band: Band = Band.new()
		band.upper = DictRead.get_float(entry, "max", 1.0)
		band.terrain = DictRead.get_string(entry, "terrain")
		bands.append(band)
	return bands
