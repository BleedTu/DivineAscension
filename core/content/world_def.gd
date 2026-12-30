class_name WorldDef
extends RefCounted
## One world (map layer) from data/worlds.json, with the settings its generator uses and the rules that
## differ on it. Every world has its own generator block, of one of two types:
## - "noise" (the default): terrain from elevation and moisture noise read through bands; islands of land.
## - "regions": a fixed composition of regions, passages and a border with random shapes ([RegionLayoutDef]),
##   as in Hell.
## - "clouds": open sky with islands of lasting cloud and small clouds that drift every month ([CloudGenerator]),
##   as in the Cloud Realm.
## - "sea": the ground beneath the sea of the world it is a subworld of ([SeaDef], [SeaGenerator]).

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
	## The sites placed on the 8 tiles around it, so they make one 3 x 3 block (the Capitolum's districts around
	## its palace): one site for all 8, or a list taken in turn, row by row from the top left; empty for none.
	var ring: PackedStringArray = PackedStringArray()
	## Placed within [member within] tiles of a site of kind [member near] placed before it (NPC senators' villas
	## around the Capitolum); farther away only when there is no more room, anywhere when none was placed.
	var near: String = ""
	var within: int = 0
	## It stands amid much of these terrains: at least [member amid_least] tiles of them within [member amid_within] tiles; where no place has as many,
	## among the quarter of all places with the most. Empty for anywhere.
	var amid: PackedStringArray = PackedStringArray()
	var amid_within: int = 9
	var amid_least: int = 1
	## One within [member within] of each of those sites first (rather on the first terrain than on the others), then each of the others as near to one placed already, as a chain; [member apart]
	## tiles from each other. None where there is no room.
	var chain: bool = false
	## [member count] of them near each site of [member near], not near any of them.
	var every: bool = false
	var apart: int = 0
	## Terrains it keeps [member clear] tiles away from, where the map has room.
	var clear_of: PackedStringArray = PackedStringArray()
	var clear: int = 3
	## How many tiles it keeps away from where players start, where the map has room (the Capitolum, for the Empire
	## stands around it).
	var from_starts: int = 0
	## It stands beside one of these terrains (salt works by the sea); empty for anywhere.
	var beside: PackedStringArray = PackedStringArray()
	## How [member count] grows on a bigger map ([method WorldDef.scaled]): [constant AREA], [constant SIDE] or
	## [constant FIXED]; or [constant EACH].
	var scale: String = AREA
	## How many percent of them are placed in a game with regions, where people build ([Population]).
	var regions_percent: int = 100

## The clouds generator's settings: its three terrains, and how many islands and drifting clouds, how big.
class Clouds:
	## Open sky (not walkable), lasting cloud (islands, where sites stand) and drifting cloud.
	var open: String = ""
	var solid: String = ""
	var drifting: String = ""
	var islands: int = 6
	## Tiles per island and per drifting cloud: [min, max].
	var island_size: Vector2i = Vector2i(8, 16)
	var drift_size: Vector2i = Vector2i(3, 6)
	## Minimum tiles between two islands' first tiles.
	var island_spacing: int = 6
	var drifts: int = 8
	## Tiles a drifting cloud moves each month.
	var speed: int = 1

	static func from_dict(data: Dictionary, world_id: String, errors: PackedStringArray) -> Clouds:
		var clouds: Clouds = Clouds.new()
		clouds.open = DictRead.get_string(data, "open")
		clouds.solid = DictRead.get_string(data, "solid")
		clouds.drifting = DictRead.get_string(data, "drifting")
		clouds.islands = maxi(DictRead.get_int(data, "islands", 6), 0)
		clouds.drifts = maxi(DictRead.get_int(data, "drifts", 8), 0)
		clouds.speed = clampi(DictRead.get_int(data, "drift_speed", 1), 0, 4)
		clouds.island_spacing = maxi(DictRead.get_int(data, "island_spacing", 6), 1)
		clouds.island_size = _span(data, "island_size", Vector2i(8, 16))
		clouds.drift_size = _span(data, "drift_size", Vector2i(3, 6))
		if clouds.open.is_empty() or clouds.solid.is_empty() or clouds.drifting.is_empty():
			errors.append("world '%s': the clouds generator needs open, solid and drifting terrain" % world_id)
		return clouds

	static func _span(data: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
		var raw: Array = DictRead.get_array(data, key)
		if raw.size() != 2:
			return fallback
		var low: int = maxi(roundi(DictRead.to_float(raw[0])), 1)
		return Vector2i(low, maxi(roundi(DictRead.to_float(raw[1])), low))

## Marker terrain in elevation bands meaning "pick by moisture from the lowland bands".
const LOWLAND: String = "@lowland"
const NOISE: String = "noise"
const REGIONS: String = "regions"
const CLOUDS: String = "clouds"
const SEA: String = "sea"

## How a count written for a world's base size grows with the map ([method scaled]): with its area (twice as
## wide and tall, four times as many), with its side (twice as many) or not at all.
const AREA: String = "area"
const SIDE: String = "side"
const FIXED: String = "fixed"
## One on every separate stretch of its ground, however many there are ([constant STRETCH] tiles or more).
const EACH: String = "each"
const STRETCH: int = 15
## A subworld's [member layer]: above its parent (the sky, seen from below) or beneath it (caves, the deep).
const ABOVE: String = "above"
const BENEATH: String = "beneath"

var id: String = ""
var name: String = ""
## A few lines on the world, shown when its icon is right-clicked in the world bar.
var description: String = ""
## Where the world bar shows it: left or right of the first world, which stands in the middle ("" picks the side
## with fewer worlds). A subworld stands beside its parent instead: above it on the left, beneath it on the right.
var bar_side: String = ""
## The base size: the world's size in a game without a map size (tests and tools), and the size its counts
## (sites, islands, clouds) are written for. A game with a map size makes it [member size_share] times as wide and
## tall, square ([method ContentDB.world_size]). A subworld has its parent's size.
var width: int = 40
var height: int = 28
var size_share: float = 1.0
## The world this one is a subworld of ("" for a world of its own): made with it in every game, always its size,
## tile over tile, and reached from it directly (stacked gates). Its [member layer] says where it lies.
var subworld_of: String = ""
var layer: String = ""
## Which generator makes the map: [constant NOISE] or [constant REGIONS].
var generator_type: String = NOISE
## The composition for the regions generator; null for noise worlds.
var layout: RegionLayoutDef = null
## The clouds generator's settings; null for other worlds.
var clouds: Clouds = null
## The sea generator's settings and biomes; null for other worlds.
var sea: SeaDef = null
## The world seen far below through this world's open sky and gaps between its clouds (same size, tile under
## tile); "" for none. Drawing only.
var below: String = ""
var noise_frequency: float = 0.09
## Forces the map's border into the lowest elevation band, so worlds read as islands.
var edge_sea: bool = true
var elevation_bands: Array[Band] = []
var lowland_bands: Array[Band] = []
## The islands in the ocean around the land; null for none.
var islands: IslandsDef = null
## Heat from north to south and the biomes it brings; null for none.
var climate: ClimateDef = null
## Terrain players prefer to start on.
var start_terrain: String = ""
## No gate leads here when the game starts: the world is made in every game and reached through a ritual
## that opens the way (data/rituals.json "open_way").
var sealed: bool = false
## Players do not see this world (in the world list) until they learn this secret (data/secrets.json);
## "" for always shown. The rules do not depend on it.
var hidden_until: String = ""
## It is inside something that is on another world ([Leviathan]): no game starts on it and nothing is made with it, and only whoever is in there
## or owns it sees it among their worlds.
var inside: bool = false
## Site placed under each player's starting army (their first citadel); "" for none.
var start_site: String = ""
## Minimum tiles between two sites (and between a site and a start).
var site_spacing: int = 2
var site_rules: Array[SiteRule] = []
## How many percent of the sites its rules name are placed in a game with regions on a map bigger than its base size
## ([method site_count]); those with a [constant FIXED] count stay as they are.
var site_percent: int = 100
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
	def.description = DictRead.get_string(data, "description")
	def.bar_side = DictRead.get_string(data, "bar_side")
	if not ["", "left", "right"].has(def.bar_side):
		errors.append("world '%s': bar_side must be left or right" % def.id)
	def.width = DictRead.get_int(data, "width", 40)
	def.height = DictRead.get_int(data, "height", 28)
	def.size_share = clampf(DictRead.get_float(data, "size", 1.0), 0.1, 4.0)
	var sub: Dictionary = DictRead.get_dict(data, "subworld")
	def.subworld_of = DictRead.get_string(sub, "of")
	def.layer = DictRead.get_string(sub, "layer")
	if not def.subworld_of.is_empty() and not [ABOVE, BENEATH].has(def.layer):
		errors.append("world '%s': a subworld's layer is '%s' or '%s'" % [def.id, ABOVE, BENEATH])
	var generator: Dictionary = DictRead.get_dict(data, "generator")
	def.generator_type = DictRead.get_string(generator, "type", NOISE)
	if def.generator_type == REGIONS:
		def.layout = RegionLayoutDef.from_dict(generator, def.id, errors)
	elif def.generator_type == CLOUDS:
		def.clouds = Clouds.from_dict(generator, def.id, errors)
	elif def.generator_type == SEA:
		def.sea = SeaDef.from_dict(generator, def.id, errors)
		if def.layer != BENEATH:
			errors.append("world '%s': the sea generator needs a parent world to lie beneath" % def.id)
	elif def.generator_type != NOISE:
		errors.append("world '%s': unknown generator type '%s'" % [def.id, def.generator_type])
	def.noise_frequency = DictRead.get_float(generator, "noise_frequency", 0.09)
	def.edge_sea = DictRead.get_bool(generator, "edge_sea", true)
	def.elevation_bands = read_bands(generator, "elevation_bands")
	def.lowland_bands = read_bands(generator, "lowland_bands")
	if generator.has("climate"):
		def.climate = ClimateDef.from_dict(DictRead.get_dict(generator, "climate"), def.id, errors)
	if generator.has("islands"):
		def.islands = IslandsDef.from_dict(DictRead.get_dict(generator, "islands"), def.id, errors)
	def.start_terrain = DictRead.get_string(generator, "start_terrain")
	def.min_land_share = DictRead.get_float(generator, "min_land_share", 0.35)
	def.start_site = DictRead.get_string(generator, "start_site")
	def.sealed = DictRead.get_bool(data, "sealed", false)
	def.hidden_until = DictRead.get_string(data, "hidden_until")
	def.inside = DictRead.get_bool(data, "inside", false)
	def.site_spacing = DictRead.get_int(generator, "site_spacing", 2)
	def.site_percent = clampi(DictRead.get_int(generator, "site_percent", 100), 0, 500)
	for entry: Dictionary in DictRead.get_dict_array(generator, "sites"):
		var rule: SiteRule = SiteRule.new()
		rule.site = DictRead.get_string(entry, "site")
		rule.count = DictRead.get_int(entry, "count")
		rule.terrain = DictRead.get_string_array(entry, "terrain")
		rule.regions = DictRead.get_string_array(entry, "regions")
		if entry.has("ring") and typeof(entry["ring"]) == TYPE_ARRAY:
			rule.ring = DictRead.get_string_array(entry, "ring")
		elif not DictRead.get_string(entry, "ring").is_empty():
			rule.ring = PackedStringArray([DictRead.get_string(entry, "ring")])
		rule.near = DictRead.get_string(entry, "near")
		rule.within = maxi(DictRead.get_int(entry, "within"), 0)
		rule.every = DictRead.get_bool(entry, "every", false)
		rule.chain = DictRead.get_bool(entry, "chain", false)
		var around: Dictionary = DictRead.get_dict(entry, "amid")
		rule.amid = DictRead.get_string_array(around, "terrain")
		rule.amid_within = clampi(DictRead.get_int(around, "within", rule.amid_within), 1, 60)
		rule.amid_least = maxi(DictRead.get_int(around, "least", rule.amid_least), 1)
		rule.apart = maxi(DictRead.get_int(entry, "apart"), 0)
		rule.clear_of = DictRead.get_string_array(entry, "clear_of")
		rule.clear = clampi(DictRead.get_int(entry, "clear", 3), 1, 12)
		rule.from_starts = clampi(DictRead.get_int(entry, "from_starts"), 0, 100)
		rule.beside = DictRead.get_string_array(entry, "beside")
		rule.scale = DictRead.get_string(entry, "scale", AREA)
		rule.regions_percent = clampi(DictRead.get_int(entry, "regions_percent", 100), 0, 100)
		if not [AREA, SIDE, FIXED, EACH].has(rule.scale):
			errors.append("world '%s': site '%s' scales by '%s' (area, side, fixed or each)" % [def.id, rule.site, rule.scale])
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
	# A subworld above its parent shows it far below.
	def.below = def.subworld_of if def.layer == ABOVE else ""
	if def.id.is_empty():
		errors.append("world entry without an id")
	if def.inside:
		return def
	if def.width < 8 or def.height < 8:
		errors.append("world '%s': map must be at least 8x8" % def.id)
	if def.elevation_bands.is_empty() and def.layout == null and def.clouds == null and def.sea == null:
		errors.append("world '%s': no elevation_bands" % def.id)
	return def


## [param amount] of [param resource_id] after this world's income rule.
func scale_income(resource_id: String, amount: int) -> int:
	if not income_percent.has(resource_id):
		return amount
	return floori(amount * income_percent[resource_id] / 100.0)


## [param count] on a map [param ratio] times the base size's area, grown as [param how] says; at least 1 when
## [param count] is.
static func scaled(count: int, how: String, ratio: float) -> int:
	if count <= 0 or how == FIXED or how == EACH:
		return count
	return maxi(roundi(count * (ratio if how == AREA else sqrt(ratio))), 1)


## How many sites [param rule] places on a map [param ratio] times the base size's area, before a divided world makes
## some of them fewer ([member SiteRule.regions_percent]). Only a game with [param regions_on] has room for more.
func site_count(rule: SiteRule, ratio: float, regions_on: bool) -> int:
	var count: int = scaled(rule.count, rule.scale, ratio)
	if rule.scale == FIXED or rule.scale == EACH or ratio <= 1.0 or not regions_on:
		return count
	return roundi(count * site_percent / 100.0)


## Every site id this world places, for reference checks.
func referenced_sites() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for rule: SiteRule in site_rules:
		ids.append(rule.site)
		ids.append_array(rule.ring)
	if not start_site.is_empty():
		ids.append(start_site)
	if islands != null:
		for kind: IslandsDef.Kind in islands.kinds:
			for place: IslandsDef.Place in kind.places:
				ids.append_array(place.sites)
	return ids


## Every terrain id the bands name (without the lowland marker), for reference checks.
func referenced_terrain() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for band: Band in elevation_bands + lowland_bands:
		if band.terrain != LOWLAND:
			ids.append(band.terrain)
	for rule: SiteRule in site_rules:
		ids.append_array(rule.beside)
	if not start_terrain.is_empty():
		ids.append(start_terrain)
	for rule: SiteRule in site_rules:
		ids.append_array(rule.terrain)
		ids.append_array(rule.clear_of)
	if climate != null:
		ids.append_array(climate.referenced_terrain())
	if clouds != null:
		ids.append_array([clouds.open, clouds.solid, clouds.drifting])
	if layout != null:
		ids.append_array(layout.referenced_terrain())
	if sea != null:
		ids.append_array(sea.referenced_terrain())
	return ids


## The bands under [param key] of [param data].
static func read_bands(data: Dictionary, key: String) -> Array[Band]:
	var bands: Array[Band] = []
	for entry: Dictionary in DictRead.get_dict_array(data, key):
		var band: Band = Band.new()
		band.upper = DictRead.get_float(entry, "max", 1.0)
		band.terrain = DictRead.get_string(entry, "terrain")
		bands.append(band)
	return bands
