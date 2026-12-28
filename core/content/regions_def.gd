class_name RegionsDef
extends RefCounted
## Regions and control (data/regions.json, which explains every field): how a world is divided into regions
## ([RegionMaker]), how factions control its tiles and what that brings ([RegionControl]), the people living there
## ([Population]), and their names.

## How one world is divided.
class Division:
	var world: String = ""
	## About how many land tiles a region has.
	var size: int = 200
	## Terrain that does not count as land, and up to how many tiles of it surrounded by land are a lake, which belongs
	## whole to one region.
	var water: PackedStringArray = PackedStringArray()
	var lake: int = 150
	## Water of the open ocean and about how many tiles its regions have; patches smaller than [member pocket] stay
	## with the land. Land the ocean cuts off is a region of its own from [member isle] land tiles on.
	var deep: PackedStringArray = PackedStringArray()
	var ocean: int = 500
	var pocket: int = 60
	var isle: int = 12
	## How hard terrain is to cross for a growing region, by terrain id; missing: its move cost.
	var cross: Dictionary[String, int] = {}
	## Beneath the sea: about how many tiles the regions of each biome have, by biome id; missing: [member size] ([SeabedRegions]).
	var biomes: Dictionary[String, int] = {}

## Control from [member from] on is called this.
class Band:
	var id: String = ""
	var from: int = 0

## Names for regions whose main terrain is one of [member terrain]: a word of each list, joined.
class Names:
	var terrain: PackedStringArray = PackedStringArray()
	var first: PackedStringArray = PackedStringArray()
	var last: PackedStringArray = PackedStringArray()

## The most a region's border may cost to cross ([member Division.cross]).
const MOST_CROSS: int = 30
## The farthest a seat, a fort or an army may reach, in tiles.
const MOST_REACH: int = 40

var divisions: Dictionary[String, Division] = {}
var bands: Array[Band] = []
var names: Array[Names] = []
## Points of strength: see "control" in data/regions.json.
var change: int = 10
var centre: int = 40
var held: int = 30
var seat: int = 100
var seat_reach: int = 8
var fort: int = 70
var fort_reach: int = 6
var troop: int = 2
var troops_most: int = 40
var troop_reach: int = 3
## How many percent of a strength on the sea carries through to the ground beneath it, and the other way.
var through_water: int = 50
var weights: Dictionary[String, int] = {}
var forts: PackedStringArray = PackedStringArray()
## Sites that reach out with a strength of their own: site id -> (strength, tiles).
var towers: Dictionary[String, Vector2i] = {}
## The people: see "population" in data/regions.json.
var people_start: int = 40
var people_race: String = "human"
## By race: how many percent of the free people are born each month. Units with such a tag are of that race.
var people_growth: Dictionary[String, int] = {"human": 2}
## Units with one of these tags do not come from a region's people.
var people_outside: PackedStringArray = PackedStringArray()
var people_obey: int = 25
## Food ([Provision]): see "food" in data/regions.json.
var food_people: int = 20
var food_soldiers: int = 10
var food_people_most: int = 130
var food_people_extra: int = 100
var food_army_most: int = 105
var food_army_extra: int = 50
var food_change: int = 35
var food_fasting: PackedStringArray = PackedStringArray()
## What the Deep Ones do to people ([Hunger]).
var feast: Feast = Feast.new()

## Eating people and the dead: "feasting" in data/regions.json.
class Feast:
	## Units with one of these tags eat, one person for so many of them a month, for so much food each.
	var tags: PackedStringArray = PackedStringArray()
	var each: int = 10
	var food: int = 2
	## How many percent of their health they get back then, and the trait their army has for the next month.
	var heals: int = 10
	var gorged: String = ""
	## The percent of the others who flee, the points of happiness it costs to have eaten them, and how many of those fade each month.
	var flee: int = 3
	var hate: int = 40
	var forgets: int = 2
	## Food for each square a fallen enemy takes up, and the tags of those who have no flesh.
	var corpse: int = 1
	var no_flesh: PackedStringArray = PackedStringArray()

	func is_eater(unit: UnitDef) -> bool:
		for tag: String in tags:
			if unit.tags.has(tag):
				return true
		return false

	static func from_dict(data: Dictionary) -> Feast:
		var made: Feast = Feast.new()
		made.tags = DictRead.get_string_array(data, "tags")
		made.each = maxi(DictRead.get_int(data, "each", made.each), 1)
		made.food = maxi(DictRead.get_int(data, "food", made.food), 0)
		made.heals = clampi(DictRead.get_int(data, "heals", made.heals), 0, 100)
		made.gorged = DictRead.get_string(data, "gorged")
		made.flee = clampi(DictRead.get_int(data, "flee", made.flee), 0, 100)
		made.hate = clampi(DictRead.get_int(data, "hate", made.hate), 0, 100)
		made.forgets = clampi(DictRead.get_int(data, "forgets", made.forgets), 1, 100)
		made.corpse = maxi(DictRead.get_int(data, "corpse", made.corpse), 0)
		made.no_flesh = DictRead.get_string_array(data, "no_flesh")
		return made


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RegionsDef:
	var def: RegionsDef = RegionsDef.new()
	for entry: Dictionary in DictRead.get_dict_array(data, "worlds"):
		var division: Division = Division.new()
		division.world = DictRead.get_string(entry, "id")
		division.size = clampi(DictRead.get_int(entry, "size", 200), 20, 10000)
		division.water = DictRead.get_string_array(entry, "water")
		division.lake = maxi(DictRead.get_int(entry, "lake", 150), 0)
		division.deep = DictRead.get_string_array(entry, "deep")
		division.ocean = clampi(DictRead.get_int(entry, "ocean", 500), 20, 100000)
		division.pocket = maxi(DictRead.get_int(entry, "pocket", 60), 1)
		division.isle = maxi(DictRead.get_int(entry, "isle", 12), 1)
		for terrain_id: String in division.deep:
			if not division.water.has(terrain_id):
				errors.append("regions.json: deep terrain '%s' must be water too" % terrain_id)
		var cross: Dictionary = DictRead.get_dict(entry, "cross")
		for terrain_id: Variant in cross:
			division.cross[str(terrain_id)] = clampi(DictRead.get_int(cross, str(terrain_id), 1), 1, MOST_CROSS)
		var biomes_given: Dictionary = DictRead.get_dict(entry, "biomes")
		for biome_id: Variant in biomes_given:
			division.biomes[str(biome_id)] = clampi(DictRead.get_int(biomes_given, str(biome_id), division.size), 20, 100000)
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
	def.centre = clampi(DictRead.get_int(control, "centre", def.centre), 0, 100)
	def.held = clampi(DictRead.get_int(control, "held", def.held), 0, 100)
	var seat_given: Dictionary = DictRead.get_dict(control, "seat")
	def.seat = clampi(DictRead.get_int(seat_given, "strength", def.seat), 0, 100)
	def.seat_reach = clampi(DictRead.get_int(seat_given, "reach", def.seat_reach), 0, MOST_REACH)
	var fort_given: Dictionary = DictRead.get_dict(control, "fort")
	def.fort = clampi(DictRead.get_int(fort_given, "strength", def.fort), 0, 100)
	def.fort_reach = clampi(DictRead.get_int(fort_given, "reach", def.fort_reach), 0, MOST_REACH)
	def.troop = maxi(DictRead.get_int(control, "troop", def.troop), 0)
	def.troops_most = clampi(DictRead.get_int(control, "troops_most", def.troops_most), 0, 100)
	def.troop_reach = clampi(DictRead.get_int(control, "troop_reach", def.troop_reach), 0, MOST_REACH)
	def.through_water = clampi(DictRead.get_int(control, "through_water", def.through_water), 0, 100)
	var weights_given: Dictionary = DictRead.get_dict(control, "weights")
	for site_id: Variant in weights_given:
		def.weights[str(site_id)] = maxi(DictRead.get_int(weights_given, str(site_id), 1), 0)
	def.forts = DictRead.get_string_array(control, "forts")
	var towers_given: Dictionary = DictRead.get_dict(control, "towers")
	for site_id: Variant in towers_given:
		var tower: Dictionary = DictRead.get_dict(towers_given, str(site_id))
		def.towers[str(site_id)] = Vector2i(clampi(DictRead.get_int(tower, "strength"), 0, 100), clampi(DictRead.get_int(tower, "reach"), 0, MOST_REACH))
	for entry: Dictionary in DictRead.get_dict_array(control, "bands"):
		var band: Band = Band.new()
		band.id = DictRead.get_string(entry, "id")
		band.from = DictRead.get_int(entry, "from")
		if not def.bands.is_empty() and band.from <= def.bands[-1].from:
			errors.append("regions.json: band '%s' must start above the one before it" % band.id)
		def.bands.append(band)
	var people: Dictionary = DictRead.get_dict(data, "population")
	def.people_start = maxi(DictRead.get_int(people, "start", def.people_start), 0)
	def.people_race = DictRead.get_string(people, "race", def.people_race)
	def.people_outside = DictRead.get_string_array(people, "outside")
	def.people_obey = clampi(DictRead.get_int(people, "obey", def.people_obey), 1, 100)
	var food: Dictionary = DictRead.get_dict(data, "food")
	def.food_people = maxi(DictRead.get_int(food, "people", def.food_people), 1)
	def.food_soldiers = maxi(DictRead.get_int(food, "soldiers", def.food_soldiers), 1)
	def.food_people_most = maxi(DictRead.get_int(food, "people_most", def.food_people_most), 100)
	def.food_people_extra = maxi(DictRead.get_int(food, "people_extra", def.food_people_extra), 1)
	def.food_army_most = maxi(DictRead.get_int(food, "army_most", def.food_army_most), 100)
	def.food_army_extra = maxi(DictRead.get_int(food, "army_extra", def.food_army_extra), 0)
	def.food_change = clampi(DictRead.get_int(food, "change", def.food_change), 1, 100)
	def.food_fasting = DictRead.get_string_array(food, "fasting")
	def.feast = Feast.from_dict(DictRead.get_dict(data, "feasting"))
	var races: Dictionary = DictRead.get_dict(people, "races")
	if not races.is_empty():
		def.people_growth.clear()
	for race: Variant in races:
		def.people_growth[str(race)] = clampi(DictRead.get_int(DictRead.get_dict(races, str(race)), "growth"), 0, 100)
	if not def.people_growth.has(def.people_race):
		errors.append("regions.json: population race '%s' is not one of its races" % def.people_race)
	if def.bands.is_empty() or def.bands[0].from > 0:
		errors.append("regions.json: the first band must start at 0")
	return def


## Reports terrain, sites and worlds [param content] does not have.
func check(content: ContentDB) -> void:
	if not feast.tags.is_empty() and content.get_trait(feast.gorged) == null:
		content.errors.append("regions.json: feasting names unknown trait '%s'" % feast.gorged)
	for division: Division in divisions.values():
		if content.get_world(division.world) == null:
			content.errors.append("regions.json names unknown world '%s'" % division.world)
		for terrain_id: String in division.water + PackedStringArray(division.cross.keys()):
			if content.get_terrain(terrain_id) == null:
				content.errors.append("regions.json names unknown terrain '%s'" % terrain_id)
	for site_id: String in forts + PackedStringArray(weights.keys()) + PackedStringArray(towers.keys()):
		if content.get_site(site_id) == null:
			content.errors.append("regions.json names unknown site '%s'" % site_id)


## The strength a site of [param site_id] gives its holder on its tile, and how many tiles it reaches; nothing for most.
func force_of(site_id: String) -> Vector2i:
	if forts.has(site_id):
		return Vector2i(fort, fort_reach)
	return towers[site_id] if towers.has(site_id) else Vector2i.ZERO


## The band [param control] falls in.
func band_of(control: int) -> Band:
	var found: Band = bands[0]
	for band: Band in bands:
		if control >= band.from:
			found = band
	return found


## How much a site counts when main tiles are chosen; a site that counts nothing is no main tile.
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
