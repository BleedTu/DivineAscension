class_name SwarmDef
extends RefCounted
## How independents hold a territory together (the "swarm" of a band in data/bands.json), as the Carapace Legion does in the corals ([Swarm]).

## The kinds of site it lives at: its towers, where most of them stand, and its nests. Its land is everything on [member ground] within
## [member territory] tiles of one of them.
var spire: String = ""
var nests: PackedStringArray = PackedStringArray()
var ground: PackedStringArray = PackedStringArray()
var territory: int = 10
## How far those on patrol see, in tiles.
var sight: int = 3
## How far a spire or a nest sees, and how many percent of those there go for whom they see, at least and at most: enough to be [member odds] times
## as strong, if they can.
var watch: int = 4
var sally: Vector2i = Vector2i(30, 65)
var odds: float = 1.3
## Groups with fewer than this go home.
var few: int = 6
## Patrols: their band, whom one is made of (one of these at random), how many a spire must have to send one, how likely it does in a month, how
## many months they rest at a spire, and how far the next spire on their round may be.
var patrol: String = ""
var packs: Array[Dictionary] = []
var patrol_from: int = 60
var patrol_chance: int = 60
var rest: Vector2i = Vector2i(2, 3)
var hop: int = 14
## The alarm: the band of those it calls, from how far, how many percent of a spire and of a nest come, how near its place they
## look for whom to attack, and for how many months.
var march: String = ""
var calls: int = 22
var spire_percent: int = 50
var nest_percent: int = 40
var search: int = 12
var months: int = 8
## Those who never leave a spire or a nest: those who think, and those too slow to come in time.
var stays: PackedStringArray = PackedStringArray()
## The one spire where this unit stands from the start, and who else is there because of it.
var herald: String = ""
var court: Dictionary[String, int] = {}
## How it lives and grows; null when it only stands there.
var hive: HiveDef = null


static func from_dict(data: Dictionary) -> SwarmDef:
	var def: SwarmDef = SwarmDef.new()
	def.spire = DictRead.get_string(data, "spire")
	def.nests = DictRead.get_string_array(data, "nests")
	def.ground = DictRead.get_string_array(data, "ground")
	def.territory = clampi(DictRead.get_int(data, "territory", def.territory), 1, 40)
	def.sight = clampi(DictRead.get_int(data, "sight", def.sight), 1, 12)
	def.watch = clampi(DictRead.get_int(data, "watch", def.watch), 0, 12)
	var going: Array = DictRead.get_array(data, "sally")
	if going.size() == 2:
		var part: int = clampi(roundi(DictRead.to_float(going[0])), 0, 100)
		def.sally = Vector2i(part, clampi(roundi(DictRead.to_float(going[1])), part, 100))
	def.odds = maxf(DictRead.get_float(data, "odds", def.odds), 0.1)
	def.few = maxi(DictRead.get_int(data, "few", def.few), 0)
	var walks: Dictionary = DictRead.get_dict(data, "patrols")
	def.patrol = DictRead.get_string(walks, "band")
	for entry: Dictionary in DictRead.get_dict_array(walks, "packs"):
		def.packs.append(_counts(entry))
	def.patrol_from = maxi(DictRead.get_int(walks, "from", def.patrol_from), 2)
	def.patrol_chance = clampi(DictRead.get_int(walks, "chance", def.patrol_chance), 0, 100)
	var pause: Array = DictRead.get_array(walks, "rest")
	if pause.size() == 2:
		var least: int = maxi(roundi(DictRead.to_float(pause[0])), 1)
		def.rest = Vector2i(least, maxi(roundi(DictRead.to_float(pause[1])), least))
	def.hop = clampi(DictRead.get_int(walks, "hop", def.hop), 2, 60)
	var alarm: Dictionary = DictRead.get_dict(data, "alarm")
	def.march = DictRead.get_string(alarm, "band")
	def.calls = clampi(DictRead.get_int(alarm, "calls", def.calls), 1, 200)
	def.spire_percent = clampi(DictRead.get_int(alarm, "spire_percent", def.spire_percent), 0, 100)
	def.nest_percent = clampi(DictRead.get_int(alarm, "nest_percent", def.nest_percent), 0, 100)
	def.search = clampi(DictRead.get_int(alarm, "search", def.search), 1, 60)
	def.months = maxi(DictRead.get_int(alarm, "months", def.months), 1)
	def.stays = DictRead.get_string_array(data, "stays")
	var chosen: Dictionary = DictRead.get_dict(data, "herald")
	def.herald = DictRead.get_string(chosen, "unit")
	if data.has("hive"):
		def.hive = HiveDef.from_dict(DictRead.get_dict(data, "hive"))
	def.court = _counts(DictRead.get_dict(chosen, "with"))
	return def


static func _counts(given: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in given:
		found[str(key)] = maxi(DictRead.get_int(given, str(key)), 0)
	return found
