class_name RealmDef
extends RefCounted
## How the people of an NPC faction live and defend themselves (the "realm" of a faction in data/factions.json), as the Naga do. Each part is
## off while its lists are empty.

## Warnings ([Heartland]): the land within [member around] tiles of these kinds of site is its heart. Armies there are told to leave. Nobody may come within
## [member close] tiles of the kinds in [member sacred].
var core: PackedStringArray = PackedStringArray()
var sacred: PackedStringArray = PackedStringArray()
var close: int = 2
var around: int = 8
## The alarm ([Alarm]): an enemy within [member near] tiles of a site of theirs calls everybody within [member within] tiles. They attack once
## they are together [member odds] times as strong, and wait for that at most [member patience] months.
var near: int = 3
var within: int = 0
var odds: float = 1.3
var patience: int = 6
## Caravans ([Caravans]): the kinds of site that live on what they bring, the band, whom it is made of, the kinds of site that are kelp farms, on which terrain it grows wild, for how kelp and for how
## many months, how many months a load feeds a place, how many it has at the start and at most, and the goods whoever robs one gets.
var fed: PackedStringArray = PackedStringArray()
var caravan: String = ""
var caravan_units: Dictionary[String, int] = {}
var caravan_farms: PackedStringArray = PackedStringArray()
var caravan_ground: PackedStringArray = PackedStringArray()
var cutting: Vector2i = Vector2i(2, 3)
var load_months: int = 14
var wild_months: int = 6
var larder_start: int = 12
var larder_most: int = 24
var load_goods: Dictionary[String, int] = {}
## How a caravan grows with every one that is lost: whom each step adds (the first is a caravan as usual), how many months after it should be back it
## counts as lost, and after how many months without a loss they go back a step.
var caravan_steps: Array[Dictionary] = []
var caravan_late: int = 2
var caravan_calm: int = 24
## How it pays back who harasses it ([Vengeance]).
var vengeance: VengeanceDef = null
## Refugees and settlers ([Settlers]): the bands, where refugees go (the kinds of site, the best first), how many percent of a fallen place's people
## flee, whom the settlers have with them, and what rebuilding costs for each settler, in hundredths of each good.
var refugees: String = ""
var folk_unit: String = ""
var refuge: PackedStringArray = PackedStringArray()
var flee_percent: int = 75
var settlers: String = ""
var settler_escort: Dictionary[String, int] = {}
var settler_cost: Dictionary[String, int] = {}
var settlers_most: int = 60
## The journey of its queen ([RoyalJourney]): the band, the kind of site she visits, every how many months, how long she stays, how many
## percent of the guard of her palace go with her, and what it costs.
var journey: String = ""
var journey_to: String = ""
var journey_every: int = 24
var journey_stay: int = 2
var journey_share: int = 65
var journey_cost: Dictionary[String, int] = {}


static func from_dict(data: Dictionary) -> RealmDef:
	var def: RealmDef = RealmDef.new()
	var heart: Dictionary = DictRead.get_dict(data, "heartland")
	def.core = DictRead.get_string_array(heart, "core")
	def.sacred = DictRead.get_string_array(heart, "sacred")
	def.close = maxi(DictRead.get_int(heart, "close", def.close), 0)
	def.around = maxi(DictRead.get_int(heart, "around", def.around), 0)
	var alarm: Dictionary = DictRead.get_dict(data, "alarm")
	def.near = maxi(DictRead.get_int(alarm, "near", def.near), 1)
	def.within = maxi(DictRead.get_int(alarm, "within"), 0)
	def.odds = maxf(DictRead.get_float(alarm, "odds", def.odds), 0.1)
	def.patience = maxi(DictRead.get_int(alarm, "patience", def.patience), 1)
	var trade: Dictionary = DictRead.get_dict(data, "caravans")
	def.fed = DictRead.get_string_array(trade, "to")
	def.caravan = DictRead.get_string(trade, "band")
	def.caravan_units = _counts(trade, "units")
	def.caravan_farms = DictRead.get_string_array(trade, "farms")
	def.caravan_ground = DictRead.get_string_array(trade, "ground")
	def.cutting = _range(trade, "cutting", def.cutting)
	def.load_months = maxi(DictRead.get_int(trade, "feeds", def.load_months), 1)
	def.wild_months = maxi(DictRead.get_int(trade, "wild", def.wild_months), 1)
	def.larder_start = maxi(DictRead.get_int(trade, "start", def.larder_start), 0)
	def.larder_most = maxi(DictRead.get_int(trade, "most", def.larder_most), def.larder_start)
	def.load_goods = _counts(trade, "goods")
	for step: Dictionary in DictRead.get_dict_array(trade, "steps"):
		var more: Dictionary[String, int] = {}
		for unit_id: Variant in step:
			more[str(unit_id)] = maxi(DictRead.get_int(step, str(unit_id)), 0)
		def.caravan_steps.append(more)
	def.caravan_late = maxi(DictRead.get_int(trade, "late", def.caravan_late), 0)
	def.caravan_calm = maxi(DictRead.get_int(trade, "calm", def.caravan_calm), 1)
	if data.has("vengeance"):
		def.vengeance = VengeanceDef.from_dict(DictRead.get_dict(data, "vengeance"))
	var flight: Dictionary = DictRead.get_dict(data, "refugees")
	def.refugees = DictRead.get_string(flight, "band")
	def.folk_unit = DictRead.get_string(flight, "unit")
	def.refuge = DictRead.get_string_array(flight, "to")
	def.flee_percent = clampi(DictRead.get_int(flight, "percent", def.flee_percent), 0, 100)
	var again: Dictionary = DictRead.get_dict(data, "settlers")
	def.settlers = DictRead.get_string(again, "band")
	def.settler_escort = _counts(again, "escort")
	def.settler_cost = _counts(again, "cost_each")
	def.settlers_most = maxi(DictRead.get_int(again, "most", def.settlers_most), 1)
	var travel: Dictionary = DictRead.get_dict(data, "journey")
	def.journey = DictRead.get_string(travel, "band")
	def.journey_to = DictRead.get_string(travel, "to")
	def.journey_every = maxi(DictRead.get_int(travel, "every", def.journey_every), 1)
	def.journey_stay = maxi(DictRead.get_int(travel, "stay", def.journey_stay), 1)
	def.journey_share = clampi(DictRead.get_int(travel, "share", def.journey_share), 0, 100)
	def.journey_cost = _counts(travel, "cost")
	return def


## Whom a caravan is made of after [param lost] losses ([member caravan_steps]).
func caravan_of(lost: int) -> Dictionary[String, int]:
	var units: Dictionary[String, int] = caravan_units.duplicate()
	if caravan_steps.is_empty():
		return units
	var more: Dictionary = caravan_steps[clampi(lost, 0, caravan_steps.size() - 1)]
	for unit_id: String in more:
		var many: int = more[unit_id]
		units[unit_id] = (units[unit_id] if units.has(unit_id) else 0) + many
	return units


static func _counts(data: Dictionary, key: String) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	var given: Dictionary = DictRead.get_dict(data, key)
	for name: Variant in given:
		found[str(name)] = maxi(DictRead.get_int(given, str(name)), 0)
	return found


static func _range(data: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var given: Array = DictRead.get_array(data, key)
	if given.size() != 2:
		return fallback
	var least: int = maxi(roundi(DictRead.to_float(given[0])), 1)
	return Vector2i(least, maxi(roundi(DictRead.to_float(given[1])), least))
