class_name HiveDef
extends RefCounted
## How a swarm lives and grows (the "hive" of its [SwarmDef] in data/bands.json): its queens, their eggs, its food, and how it takes more land ([Hive]).

## Queens: the unit, how many eggs one lays in a month and a nest holds at most, how many it has at the start, and how many queens there may be on a map
## of the world's base size.
var queen: String = ""
var laid: int = 6
var eggs_most: int = 60
var eggs_start: int = 24
var queens_most: int = 6
## A royal egg is fed so much food a month for so many months; then the new queen leaves with these units.
var royal_months: int = 24
var royal_food: int = 5
var escort: Dictionary[String, int] = {}
var queen_band: String = ""
## New nests stand on this terrain, so far from every other, and at most so far from the old one; an abandoned nest is taken first.
var nest_ground: PackedStringArray = PackedStringArray()
var nest_apart: int = 9
var nest_reach: int = 26
var abandoned: String = ""
## Food at the start, how many eggs hatch in a month at most, and below how much food they go and raid the coasts ([Bands]).
var food_start: int = 60
var hatch_most: int = 10
var hungry: int = 20
## So many soldiers stay in a nest; the others leave for the spires in groups of at least [member group], where at most [member spire_most] stand.
var keep: int = 26
var group: int = 8
var spire_most: int = 220
var warband: String = ""
## Farms: the site, on which terrain, how near to the nest ([least, most]), how many each nest has, what one costs, what it brings each month, and who
## guards it.
var farm: String = ""
var farm_ground: PackedStringArray = PackedStringArray()
var farm_near: Vector2i = Vector2i(2, 6)
var farms_each: int = 2
var farm_cost: int = 40
var farm_food: int = 11
var farm_guard: Dictionary[String, int] = {}
## Hunting: a patrol goes for animals it sees when it is so many times as strong. One part of their hit points in so many is food, up to a most,
## and so many percent of its own share of the strength it loses.
var hunt_odds: float = 1.5
var meat_part: int = 3
var meat_most: int = 60
var hunt_losses: int = 30
## Lone squads without a queen: their band, how many for each nest, what one is made of, and how far they see a nest to join.
var squad: String = ""
var squads_each: int = 1
var squad_units: Array[Dictionary] = []
var squad_sight: int = 6
## The ritual of a herald: how likely in a month where a nest has no spire within [member spire_gap] tiles, what food it takes, how many of his
## soldiers go to the new spire, how far apart spires stand, and how many there may be on a map of the world's base size.
var ritual_chance: int = 15
var ritual_food: int = 60
var ritual_units: int = 30
var spire_gap: int = 9
var spire_apart: int = 5
var spires_most: int = 10


static func from_dict(data: Dictionary) -> HiveDef:
	var def: HiveDef = HiveDef.new()
	var queens: Dictionary = DictRead.get_dict(data, "queens")
	def.queen = DictRead.get_string(queens, "unit")
	def.laid = maxi(DictRead.get_int(queens, "lays", def.laid), 0)
	def.eggs_most = maxi(DictRead.get_int(queens, "eggs", def.eggs_most), 1)
	def.eggs_start = clampi(DictRead.get_int(queens, "eggs_start", def.eggs_start), 0, def.eggs_most)
	def.queens_most = maxi(DictRead.get_int(queens, "most", def.queens_most), 0)
	def.royal_months = maxi(DictRead.get_int(queens, "months", def.royal_months), 1)
	def.royal_food = maxi(DictRead.get_int(queens, "food", def.royal_food), 0)
	def.escort = _counts(DictRead.get_dict(queens, "escort"))
	def.queen_band = DictRead.get_string(queens, "band")
	var nests: Dictionary = DictRead.get_dict(data, "nests")
	def.nest_ground = DictRead.get_string_array(nests, "ground")
	def.nest_apart = maxi(DictRead.get_int(nests, "apart", def.nest_apart), 1)
	def.nest_reach = maxi(DictRead.get_int(nests, "reach", def.nest_reach), def.nest_apart)
	def.abandoned = DictRead.get_string(nests, "abandoned")
	def.food_start = maxi(DictRead.get_int(nests, "food", def.food_start), 0)
	def.hatch_most = maxi(DictRead.get_int(nests, "hatch", def.hatch_most), 0)
	def.hungry = maxi(DictRead.get_int(nests, "hungry", def.hungry), 0)
	def.keep = maxi(DictRead.get_int(nests, "keep", def.keep), 1)
	def.group = maxi(DictRead.get_int(nests, "group", def.group), 1)
	def.spire_most = maxi(DictRead.get_int(nests, "spire_most", def.spire_most), 1)
	def.warband = DictRead.get_string(nests, "band")
	var farms: Dictionary = DictRead.get_dict(data, "farms")
	def.farm = DictRead.get_string(farms, "site")
	def.farm_ground = DictRead.get_string_array(farms, "ground")
	def.farm_near = _range(farms, "near", def.farm_near)
	def.farms_each = maxi(DictRead.get_int(farms, "each", def.farms_each), 0)
	def.farm_cost = maxi(DictRead.get_int(farms, "cost", def.farm_cost), 0)
	def.farm_food = maxi(DictRead.get_int(farms, "food", def.farm_food), 0)
	def.farm_guard = _counts(DictRead.get_dict(farms, "guard"))
	var hunts: Dictionary = DictRead.get_dict(data, "hunts")
	def.hunt_odds = maxf(DictRead.get_float(hunts, "odds", def.hunt_odds), 0.1)
	def.meat_part = maxi(DictRead.get_int(hunts, "part", def.meat_part), 1)
	def.meat_most = maxi(DictRead.get_int(hunts, "most", def.meat_most), 0)
	def.hunt_losses = clampi(DictRead.get_int(hunts, "losses", def.hunt_losses), 0, 100)
	var squads: Dictionary = DictRead.get_dict(data, "squads")
	def.squad = DictRead.get_string(squads, "band")
	def.squads_each = maxi(DictRead.get_int(squads, "each", def.squads_each), 0)
	def.squad_sight = maxi(DictRead.get_int(squads, "sight", def.squad_sight), 1)
	for entry: Dictionary in DictRead.get_dict_array(squads, "units"):
		def.squad_units.append(_counts(entry))
	var ritual: Dictionary = DictRead.get_dict(data, "ritual")
	def.ritual_chance = clampi(DictRead.get_int(ritual, "chance", def.ritual_chance), 0, 100)
	def.ritual_food = maxi(DictRead.get_int(ritual, "food", def.ritual_food), 0)
	def.ritual_units = maxi(DictRead.get_int(ritual, "units", def.ritual_units), 1)
	def.spire_gap = maxi(DictRead.get_int(ritual, "gap", def.spire_gap), 1)
	def.spire_apart = maxi(DictRead.get_int(ritual, "apart", def.spire_apart), 1)
	def.spires_most = maxi(DictRead.get_int(ritual, "most", def.spires_most), 0)
	return def


static func _counts(given: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in given:
		found[str(key)] = maxi(DictRead.get_int(given, str(key)), 0)
	return found


static func _range(data: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var given: Array = DictRead.get_array(data, key)
	if given.size() != 2:
		return fallback
	var least: int = maxi(roundi(DictRead.to_float(given[0])), 1)
	return Vector2i(least, maxi(roundi(DictRead.to_float(given[1])), least))
