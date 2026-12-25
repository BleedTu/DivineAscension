class_name MindsDef
extends RefCounted
## How groups that no player leads think and walk ([Director], [Bands], [RebelMoves], [NpcFactions]), from data/rules.json "minds".

## What a group knows about where to go, from nothing to a place it sees or was told plainly.
const NOTHING: String = "nothing"
const WHISPER: String = "whisper"
const GOAL: String = "goal"


## How it walks in a month, in percent: it rests, it goes only a little ([member MindsDef.little] tiles), or it goes astray; else it marches
## as far as it can.
class Pace:
	var rest: int = 0
	var little: int = 0
	var astray: int = 0


	static func from_dict(data: Dictionary) -> Pace:
		var pace: Pace = Pace.new()
		pace.rest = clampi(DictRead.get_int(data, "rest"), 0, 100)
		pace.little = clampi(DictRead.get_int(data, "little"), 0, 100 - pace.rest)
		pace.astray = clampi(DictRead.get_int(data, "astray"), 0, 100 - pace.rest - pace.little)
		return pace


## A whisper names a tile this far from the true one (least, most), and in so many percent one that has nothing to do with it.
var blur: Vector2i = Vector2i(1, 3)
var wrong: int = 15
## A guess of a strength nobody saw is up to so many percent off, either way.
var guess: int = 40
## How many months a group looks around where a whisper led it.
var lingers: int = 2
## How many places a camp remembers that were worth it, and in how many percent of the cases its raiders go straight to one of them.
var remembers: int = 3
var returns: int = 35
## A group flees from an army it sees that is so many times stronger.
var flees: float = 1.5
## The tiles of a little walk (least, most).
var little: Vector2i = Vector2i(1, 2)
## What a group knows -> how it walks.
var paces: Dictionary[String, Pace] = {}


static func from_dict(data: Dictionary) -> MindsDef:
	var def: MindsDef = MindsDef.new()
	def.blur = _pair(data, "blur", def.blur, 0)
	def.wrong = clampi(DictRead.get_int(data, "wrong", def.wrong), 0, 100)
	def.guess = clampi(DictRead.get_int(data, "guess", def.guess), 0, 90)
	def.lingers = maxi(DictRead.get_int(data, "lingers", def.lingers), 0)
	def.remembers = maxi(DictRead.get_int(data, "remembers", def.remembers), 0)
	def.returns = clampi(DictRead.get_int(data, "returns", def.returns), 0, 100)
	def.flees = maxf(DictRead.get_float(data, "flees", def.flees), 1.0)
	def.little = _pair(data, "little", def.little, 1)
	def.paces = read_paces(DictRead.get_dict(data, "pace"))
	for known: String in [NOTHING, WHISPER, GOAL]:
		if not def.paces.has(known):
			def.paces[known] = Pace.new()
	return def


static func read_paces(data: Dictionary) -> Dictionary[String, Pace]:
	var found: Dictionary[String, Pace] = {}
	for known: Variant in data:
		found[str(known)] = Pace.from_dict(DictRead.get_dict(data, str(known)))
	return found


static func _pair(data: Dictionary, key: String, otherwise: Vector2i, least: int) -> Vector2i:
	var given: Array = DictRead.get_array(data, key)
	if given.size() != 2:
		return otherwise
	var low: int = maxi(roundi(DictRead.to_float(given[0])), least)
	return Vector2i(low, maxi(roundi(DictRead.to_float(given[1])), low))
