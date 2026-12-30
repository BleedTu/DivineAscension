class_name BandDef
extends RefCounted
## One kind of independents that move over the map, from data/bands.json: what they look for, what they take, when a
## camp sends some out, and for wild animals where they live. The rules are in [Bands].

## What a camp of this kind sends out.
class Sends:
	## None before so many months of the game are over.
	var after: int = 0
	## The camp needs this many at home; [member percent] of them leave, with [member chance] percent a month.
	var from: int = 8
	var percent: int = 60
	var chance: int = 25

## The small groups walking between the camps of one kind.
class Patrols:
	var size: int = 2
	## The camp needs this many at home to spare them.
	var from: int = 6
	var chance: int = 25
	## How far apart the camps may be, in tiles.
	var reach: int = 10

## The queen who leaves with a large guard to make a new camp of the same kind.
class Queen:
	var unit: String = ""
	var from: int = 10
	var percent: int = 70
	var chance: int = 5
	## How far away the new camp may be, and on what land.
	var near: int = 3
	var far: int = 5
	var terrain: PackedStringArray = PackedStringArray()
	## Camps of the kind a world can have before no more queens leave, on a map of the world's base size (more on
	## bigger ones, with the map's side).
	var most: int = 5

## A camp that grows by what its raiders bring home: food, and the people they carried off.
class Brood:
	## How much food each of those people is.
	var meat: int = 1
	## The camp grows no more from so many units on.
	var most: int = 40
	var kinds: Array[Kind] = []

## One kind of unit a [Brood] raises.
class Kind:
	var unit: String = ""
	## The food it takes, and how much the camp must have eaten in all before it can raise one.
	var food: int = 10
	var from: int = 0
	## How likely it is among those it can raise, and how many of them the camp has at most (0: any number).
	var weight: int = 1
	var most: int = 0

## Wild animals: a group of one kind may appear on this land.
class Animals:
	var unit: String = ""
	var count: Vector2i = Vector2i.ONE
	var weight: int = 1
	var terrain: PackedStringArray = PackedStringArray()
	## How many such groups a world of the base size has at most (0: only the limit for all animals counts).
	var most: int = 0

## Animals that hunt armies instead of leaving everybody alone; with a camp, some come out of it to hunt.
class Hunts:
	## From how far they smell their prey, whether they see it or not, in tiles.
	var scent: int = 3
	## How much stronger than their prey they must be; hungry they are bolder.
	var odds: float = 1.2
	var bold: float = 0.6
	## After so many months without a meal they are hungry: they leave the land they live on and hunt anywhere.
	var hungry: int = 8
	## They hunt only when they are hungry, and leave everybody alone else.
	var only_hungry: bool = false
	## Those who live in a camp are out for so many months at most.
	var months: int = 5
	## They go for armies with units of this tag first.
	var tastes: String = ""
	## They keep so many tiles away from the camps of these kinds.
	var shuns: PackedStringArray = PackedStringArray()
	var shun: int = 4

## In [member seeks]: any place people live, and the large ones ([constant LARGE_HOUSING] places or more).
const SETTLEMENT: String = "settlement"
const LARGE: String = "large"
## In [member seeks]: items lying on the ground ([member GameState.ground]).
const ITEMS: String = "items"
const LARGE_HOUSING: int = 300

var id: String = ""
var name: String = ""
## How much it wants a site: by resource, for each one the site makes a month; [constant SETTLEMENT] and
## [constant LARGE] on top. Empty: it does not go looking for sites.
var seeks: Dictionary[String, int] = {}
## How far it sees, in tiles; 0: as far as any army ([member ContentDB.sight_army]).
var sight: int = 0
## How far away what it wants may be for the [Director] to whisper of it, in tiles.
var hears: int = 14
## How often, in percent, it makes a detour on its way; for animals: how many months of a hundred they wander about.
var stray: int = 0
## Whether it runs from armies much stronger than it ([member MindsDef.flees]).
var flees: bool = true
## How it walks, where that differs from the others: what it knows ([constant MindsDef.GOAL] and so on) -> how.
var paces: Dictionary[String, MindsDef.Pace] = {}
## How much stronger than the defenders it must be to attack.
var odds: float = 1.3
## What each of them carries off from a raided site's holder, and how many people each kills.
var takes: Dictionary[String, int] = {}
var kills: int = 0
## It attacks whoever comes this near to one of its camps, armies too (0: nobody).
var ground: int = 0
## A raided site that is no fortress is lost to its holder.
var drives_out: bool = false
## Its raiders go for merchants they see within so many tiles ([Merchants]); 0: not.
var robs: int = 0
## Its camps lie beneath the sea and its raiders climb out of it: to sites at most so many tiles from the sea (0: they stay on their world).
var climbs: int = 0
## Units that never leave the camp.
var stays: PackedStringArray = PackedStringArray()
var brood: Brood = null
var sends: Sends = null
var patrols: Patrols = null
var queen: Queen = null
var animals: Animals = null
var hunts: Hunts = null
## The territory these hold together; null for those who do not. And whether this is one of the groups of such a swarm ([Swarm]).
var swarm: SwarmDef = null
var of_swarm: bool = false
## It runs from armies with units of these tags, however weak ([member UnitDef.tags]).
var fears: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> BandDef:
	var def: BandDef = BandDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	if def.id.is_empty():
		errors.append("band entry without an id")
	def.seeks = _numbers(DictRead.get_dict(data, "seeks"))
	def.sight = clampi(DictRead.get_int(data, "sight"), 0, 20)
	def.hears = clampi(DictRead.get_int(data, "hears", 14), 1, 40)
	def.flees = DictRead.get_bool(data, "flees", true)
	def.paces = MindsDef.read_paces(DictRead.get_dict(data, "pace"))
	def.stray = clampi(DictRead.get_int(data, "stray"), 0, 90)
	def.odds = maxf(DictRead.get_float(data, "odds", 1.3), 0.1)
	def.takes = _numbers(DictRead.get_dict(data, "takes"))
	def.kills = maxi(DictRead.get_int(data, "kills"), 0)
	def.ground = clampi(DictRead.get_int(data, "ground"), 0, 12)
	def.robs = clampi(DictRead.get_int(data, "robs"), 0, 12)
	def.drives_out = DictRead.get_bool(data, "drives_out", false)
	def.climbs = clampi(DictRead.get_int(data, "climbs"), 0, 20)
	def.stays = DictRead.get_string_array(data, "stays")
	if data.has("brood"):
		var given: Dictionary = DictRead.get_dict(data, "brood")
		def.brood = Brood.new()
		def.brood.meat = maxi(DictRead.get_int(given, "meat", 1), 0)
		def.brood.most = maxi(DictRead.get_int(given, "most", 40), 1)
		for entry: Dictionary in DictRead.get_dict_array(given, "kinds"):
			var kind: Kind = Kind.new()
			kind.unit = DictRead.get_string(entry, "unit")
			kind.food = maxi(DictRead.get_int(entry, "food", 10), 1)
			kind.from = maxi(DictRead.get_int(entry, "from"), 0)
			kind.weight = maxi(DictRead.get_int(entry, "weight", 1), 1)
			kind.most = maxi(DictRead.get_int(entry, "most"), 0)
			def.brood.kinds.append(kind)
	if data.has("sends"):
		var given: Dictionary = DictRead.get_dict(data, "sends")
		def.sends = Sends.new()
		def.sends.after = maxi(DictRead.get_int(given, "after"), 0)
		def.sends.from = maxi(DictRead.get_int(given, "from", 8), 2)
		def.sends.percent = clampi(DictRead.get_int(given, "percent", 60), 1, 90)
		def.sends.chance = clampi(DictRead.get_int(given, "chance", 25), 0, 100)
	if data.has("patrols"):
		var given: Dictionary = DictRead.get_dict(data, "patrols")
		def.patrols = Patrols.new()
		def.patrols.size = maxi(DictRead.get_int(given, "size", 2), 1)
		def.patrols.from = maxi(DictRead.get_int(given, "from", 6), def.patrols.size + 1)
		def.patrols.reach = clampi(DictRead.get_int(given, "reach", 10), 1, 30)
		def.patrols.chance = clampi(DictRead.get_int(given, "chance", 25), 0, 100)
	if data.has("queen"):
		var given: Dictionary = DictRead.get_dict(data, "queen")
		def.queen = Queen.new()
		def.queen.unit = DictRead.get_string(given, "unit")
		def.queen.from = maxi(DictRead.get_int(given, "from", 10), 2)
		def.queen.percent = clampi(DictRead.get_int(given, "percent", 70), 1, 90)
		def.queen.chance = clampi(DictRead.get_int(given, "chance", 5), 0, 100)
		def.queen.near = maxi(DictRead.get_int(given, "near", 3), 1)
		def.queen.far = clampi(DictRead.get_int(given, "far", 5), def.queen.near, 20)
		def.queen.terrain = DictRead.get_string_array(given, "terrain")
		def.queen.most = maxi(DictRead.get_int(given, "most", 5), 1)
	if data.has("animals"):
		var given: Dictionary = DictRead.get_dict(data, "animals")
		def.animals = Animals.new()
		def.animals.unit = DictRead.get_string(given, "unit")
		var count: Array = DictRead.get_array(given, "count")
		if count.size() == 2:
			var least: int = maxi(roundi(DictRead.to_float(count[0])), 1)
			def.animals.count = Vector2i(least, maxi(roundi(DictRead.to_float(count[1])), least))
		def.animals.weight = maxi(DictRead.get_int(given, "weight", 1), 0)
		def.animals.terrain = DictRead.get_string_array(given, "terrain")
		def.animals.most = maxi(DictRead.get_int(given, "most"), 0)
		if def.animals.terrain.is_empty():
			errors.append("band '%s': animals need terrain to live on" % def.id)
	if data.has("hunts"):
		var given: Dictionary = DictRead.get_dict(data, "hunts")
		def.hunts = Hunts.new()
		def.hunts.scent = clampi(DictRead.get_int(given, "scent", 3), 1, 12)
		def.hunts.odds = maxf(DictRead.get_float(given, "odds", 1.2), 0.1)
		def.hunts.bold = maxf(DictRead.get_float(given, "bold", 0.6), 0.1)
		def.hunts.hungry = maxi(DictRead.get_int(given, "hungry", 8), 1)
		def.hunts.only_hungry = DictRead.get_bool(given, "only_hungry", false)
		def.hunts.tastes = DictRead.get_string(given, "tastes")
		def.hunts.shuns = DictRead.get_string_array(given, "shuns")
		def.hunts.shun = clampi(DictRead.get_int(given, "shun", 4), 1, 12)
		def.hunts.months = maxi(DictRead.get_int(given, "months", 5), 1)
		if def.animals == null and def.sends == null:
			errors.append("band '%s': only animals and those a camp sends out hunt" % def.id)
	if data.has("swarm"):
		def.swarm = SwarmDef.from_dict(DictRead.get_dict(data, "swarm"))
	def.of_swarm = DictRead.get_bool(data, "of_swarm", false)
	def.fears = DictRead.get_string_array(data, "fears")
	return def


static func _numbers(source: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in source:
		found[str(key)] = DictRead.get_int(source, str(key))
	return found
