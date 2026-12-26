class_name HordeDef
extends RefCounted
## A people that is never born, needs no food and buys nobody: it only grows by turning others ([member FactionDef.horde], [Horde]). The ancient
## Deep Ones of the Sunken Cities.

## The kinds of its sites that are its homes, how many live around each at the start, and of what kinds they are (unit id -> share).
var homes: PackedStringArray = PackedStringArray()
var people: Vector2i = Vector2i(300, 400)
var kinds: Dictionary[String, int] = {}
## The percent of them that guards the home; from [member guard_most] on some of the guard wander off, and nobody leaves it for a circle when
## it would have fewer than [member guard_least].
var guard_percent: int = 30
var guard_least: int = 60
var guard_most: int = 160
## Those who gather around one who is still sane ([member seer], a unit id): their band (data/bands.json), how many such circles a home has, how many
## are in each, and how far from the home they rest.
var circle: String = ""
var seer: String = ""
var circles: Vector2i = Vector2i(2, 3)
var circle_size: Vector2i = Vector2i(38, 52)
var circle_radius: int = 4
## The others, without a mind or a goal: their band, how many go together, where they wander and how far from home, and the percent of
## their ways that lead out into the deep. They attack whom they are [member odds] times as strong as, and move in so many percent of the months.
var lost: String = ""
var lost_size: Vector2i = Vector2i(10, 18)
var ground: PackedStringArray = PackedStringArray()
var radius: int = 8
var deep_ground: PackedStringArray = PackedStringArray()
var deep_radius: int = 14
var deep_percent: int = 25
var odds: float = 1.0
var moves: int = 40
## Some of the lost go hunting far away: where, the percent a month for each home (one pack at a time), how far, for how many months, and the percent of
## those who fall against them whom they drag off alive.
var hunt_ground: PackedStringArray = PackedStringArray()
var hunt_chance: int = 2
var hunt_reach: int = 40
var hunt_stay: Vector2i = Vector2i(4, 8)
var catches: int = 50
## The circles take people out of the regions of others, one circle of each home at a time: how many months they rest between, how many they stay
## there, how much stronger than those near by they must be, how far they go, and where they fight. In a region with fewer than
## [member take_from] people it is not worth it.
var rest: Vector2i = Vector2i(8, 20)
var stay: Vector2i = Vector2i(3, 6)
var take_odds: float = 1.2
var reach: int = 70
var take_ground: PackedStringArray = PackedStringArray()
var take_from: int = 15
## The percent of the free people there they take each month at full control, and at least how many for 100 warriors; and the percent who flee where
## they have no control at all.
var take_percent: int = 20
var take_least: int = 12
var flee_percent: int = 3
## The percent of the captives in a home who change each month, and into what (unit id -> share).
var change_percent: int = 10
var changed: Dictionary[String, int] = {}


static func from_dict(data: Dictionary) -> HordeDef:
	var def: HordeDef = HordeDef.new()
	def.homes = DictRead.get_string_array(data, "homes")
	def.people = FactionDef._range(data, "people", def.people)
	def.kinds = _shares(data, "kinds")
	var guard: Dictionary = DictRead.get_dict(data, "guard")
	def.guard_percent = clampi(DictRead.get_int(guard, "percent", def.guard_percent), 0, 100)
	def.guard_least = maxi(DictRead.get_int(guard, "least", def.guard_least), 1)
	def.guard_most = maxi(DictRead.get_int(guard, "most", def.guard_most), def.guard_least)
	var around: Dictionary = DictRead.get_dict(data, "circles")
	def.circle = DictRead.get_string(around, "band")
	def.seer = DictRead.get_string(around, "seer")
	def.circles = FactionDef._range(around, "count", def.circles)
	def.circle_size = FactionDef._range(around, "size", def.circle_size)
	def.circle_radius = clampi(DictRead.get_int(around, "radius", def.circle_radius), 1, 20)
	var mad: Dictionary = DictRead.get_dict(data, "lost")
	def.lost = DictRead.get_string(mad, "band")
	def.lost_size = FactionDef._range(mad, "size", def.lost_size)
	def.ground = DictRead.get_string_array(mad, "ground")
	def.radius = clampi(DictRead.get_int(mad, "radius", def.radius), 1, 30)
	def.odds = maxf(DictRead.get_float(mad, "odds", def.odds), 0.05)
	def.moves = clampi(DictRead.get_int(mad, "moves", def.moves), 0, 100)
	var deep: Dictionary = DictRead.get_dict(mad, "deep")
	def.deep_ground = DictRead.get_string_array(deep, "ground")
	def.deep_radius = clampi(DictRead.get_int(deep, "radius", def.deep_radius), 1, 60)
	def.deep_percent = clampi(DictRead.get_int(deep, "percent", def.deep_percent), 0, 100)
	var hunt: Dictionary = DictRead.get_dict(data, "hunts")
	def.hunt_ground = DictRead.get_string_array(hunt, "ground")
	def.hunt_chance = clampi(DictRead.get_int(hunt, "chance", def.hunt_chance), 0, 100)
	def.hunt_reach = clampi(DictRead.get_int(hunt, "reach", def.hunt_reach), 1, 120)
	def.hunt_stay = FactionDef._range(hunt, "stay", def.hunt_stay)
	def.catches = clampi(DictRead.get_int(hunt, "catches", def.catches), 0, 100)
	var taking: Dictionary = DictRead.get_dict(data, "taking")
	def.rest = FactionDef._range(taking, "rest", def.rest)
	def.stay = FactionDef._range(taking, "stay", def.stay)
	def.take_odds = maxf(DictRead.get_float(taking, "odds", def.take_odds), 0.1)
	def.reach = clampi(DictRead.get_int(taking, "reach", def.reach), 1, 200)
	def.take_ground = DictRead.get_string_array(taking, "ground")
	def.take_from = maxi(DictRead.get_int(taking, "from", def.take_from), 1)
	def.take_percent = clampi(DictRead.get_int(taking, "percent", def.take_percent), 0, 100)
	def.take_least = maxi(DictRead.get_int(taking, "least", def.take_least), 0)
	def.flee_percent = clampi(DictRead.get_int(taking, "flee", def.flee_percent), 0, 100)
	var changing: Dictionary = DictRead.get_dict(data, "changing")
	def.change_percent = clampi(DictRead.get_int(changing, "percent", def.change_percent), 1, 100)
	def.changed = _shares(changing, "kinds")
	return def


static func _shares(data: Dictionary, key: String) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	var given: Dictionary = DictRead.get_dict(data, key)
	for unit_id: Variant in given:
		found[str(unit_id)] = maxi(DictRead.get_int(given, str(unit_id)), 0)
	return found


## [param count] of the kinds in [param shares], each drawn by its share (unit id -> how many).
static func draw(shares: Dictionary[String, int], count: int, rng: GameRng) -> Dictionary[String, int]:
	var all: int = 0
	for unit_id: String in shares:
		all += shares[unit_id]
	var drawn: Dictionary[String, int] = {}
	for _one: int in count if all > 0 else 0:
		var roll: int = rng.range_int(1, all)
		for unit_id: String in shares:
			roll -= shares[unit_id]
			if roll <= 0:
				drawn[unit_id] = (drawn[unit_id] if drawn.has(unit_id) else 0) + 1
				break
	return drawn


## Those of the lost who wander the ruins, those in the deep, and those who hunt far away, as [Warbands] looks for prey.
func prey_kinds(hunting: bool) -> Array[FactionDef.Warband]:
	if _hunting.is_empty():
		_hunting = [_kind(hunt_ground, odds, false)]
		_wandering = [_kind(ground, odds, true), _kind(deep_ground, odds, false)]
	return _hunting if hunting else _wandering


## The circles where they take people.
func taking_kinds() -> Array[FactionDef.Warband]:
	if _taking.is_empty():
		_taking = [_kind(take_ground, take_odds, false)]
	return _taking


var _hunting: Array[FactionDef.Warband] = []
var _wandering: Array[FactionDef.Warband] = []
var _taking: Array[FactionDef.Warband] = []


static func _kind(on: PackedStringArray, with_odds: float, takes_sites: bool) -> FactionDef.Warband:
	var kind: FactionDef.Warband = FactionDef.Warband.new()
	kind.ground = on
	kind.odds = with_odds
	kind.takes_sites = takes_sites
	return kind
