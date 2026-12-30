class_name PiracyDef
extends RefCounted
## How pirates live (data/factions.json "piracy"; [Pirates]).

## The sites their fleets sail from: one fleet each.
var coves: PackedStringArray = PackedStringArray()
## The entry of data/bands.json that names a fleet, and says what it wants of the sites it raids ([member BandDef.seeks]). And what those become who
## lost their ships ashore.
var band: String = ""
var stranded: String = ""
## The ship they sail, how many a fleet has at most, and who is aboard each: unit id -> count.
var ship: String = ""
var ships: int = 1
var crew: Dictionary[String, int] = {}
## No fleet sails before so many months of the game are over, and each rests so many at home between two voyages.
var after: int = 0
var rest: Vector2i = Vector2i(3, 6)
## After so many months at sea they go home with empty hands.
var out: int = 12
## How far from where they are they look for prey, how far they see others on the way, and how far inland they go, in tiles.
var reach: int = 60
var sight: int = 8
var ashore: int = 3
## How often, in percent, they go for merchants rather than for a place on the coast.
var robs: int = 65
## How much stronger than those they attack they must be.
var odds: float = 1.2
## What each of them carries off from a place, and how many percent of the free people around it they drag along.
var takes: Dictionary[String, int] = {}
var people: int = 10
## What they get for each captive, and how many percent of those at home they sell a month.
var price: int = 12
var sold: int = 10
## What it costs to be left alone: gold, more for each site one holds, and for how many months.
var tribute: int = 200
var per_site: int = 15
var peace: int = 24
## What it costs to send them against somebody: gold, hundredths of a gold more for each point of strength that enemy has, and for how many months.
var hire: int = 150
var per_power: int = 50
var job: int = 12
## When they have lost every cove, they have a new one after so many months (least, most), and so much gold to begin with again.
var returns: Vector2i = Vector2i(36, 60)
var fresh_gold: int = 300


static func from_dict(data: Dictionary) -> PiracyDef:
	var def: PiracyDef = PiracyDef.new()
	def.coves = DictRead.get_string_array(data, "coves")
	def.band = DictRead.get_string(data, "band")
	def.stranded = DictRead.get_string(data, "stranded")
	def.ship = DictRead.get_string(data, "ship")
	def.ships = clampi(DictRead.get_int(data, "ships", def.ships), 1, 10)
	def.crew = _numbers(DictRead.get_dict(data, "crew"))
	def.after = maxi(DictRead.get_int(data, "after"), 0)
	def.rest = IslandsDef.span(data, "rest", def.rest)
	def.out = maxi(DictRead.get_int(data, "out", def.out), 1)
	def.reach = clampi(DictRead.get_int(data, "reach", def.reach), 3, 300)
	def.sight = clampi(DictRead.get_int(data, "sight", def.sight), 1, 20)
	def.ashore = clampi(DictRead.get_int(data, "ashore", def.ashore), 1, 10)
	def.robs = clampi(DictRead.get_int(data, "robs", def.robs), 0, 100)
	def.odds = maxf(DictRead.get_float(data, "odds", def.odds), 0.1)
	def.takes = _numbers(DictRead.get_dict(data, "takes"))
	def.people = clampi(DictRead.get_int(data, "people", def.people), 0, 100)
	var slaves: Dictionary = DictRead.get_dict(data, "slaves")
	def.price = maxi(DictRead.get_int(slaves, "price", def.price), 0)
	def.sold = clampi(DictRead.get_int(slaves, "sold", def.sold), 0, 100)
	var paid: Dictionary = DictRead.get_dict(data, "tribute")
	def.tribute = maxi(DictRead.get_int(paid, "gold", def.tribute), 0)
	def.per_site = maxi(DictRead.get_int(paid, "per_site", def.per_site), 0)
	def.peace = maxi(DictRead.get_int(paid, "months", def.peace), 1)
	var hired: Dictionary = DictRead.get_dict(data, "hire")
	def.hire = maxi(DictRead.get_int(hired, "gold", def.hire), 0)
	def.per_power = maxi(DictRead.get_int(hired, "per_power", def.per_power), 0)
	def.job = maxi(DictRead.get_int(hired, "months", def.job), 1)
	def.returns = IslandsDef.span(data, "returns", def.returns)
	def.fresh_gold = maxi(DictRead.get_int(data, "fresh_gold", def.fresh_gold), 0)
	return def


static func _numbers(data: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in data:
		found[str(key)] = maxi(DictRead.get_int(data, str(key)), 0)
	return found
