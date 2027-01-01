class_name CallingDef
extends RefCounted
## What answers when somebody calls into the deep ([Calling]; "effect" of a ritual of type calling in data/rituals.json).

const FISH: String = "fish"

## Those of one kind who may come, together.
class Shoal:
	var unit: String = ""
	var count: Vector2i = Vector2i.ONE
	var weight: int = 1

## What can answer besides fish: its name -> the shoals of which one comes.
var answers: Dictionary[String, Array] = {}
## The food a swarm of fish brings.
var food: Vector2i = Vector2i(10, 20)
## How the stars stand ([constant Stars.PHASES]) -> what answers -> how likely, in shares.
var chances: Dictionary[String, Dictionary] = {}
## Which of the units need this trait to live with an army out of the water, and get it for good.
var lent: String = ""


static func from_dict(data: Dictionary) -> CallingDef:
	var def: CallingDef = CallingDef.new()
	def.food = IslandsDef.span(data, "food", def.food)
	def.lent = DictRead.get_string(data, "lent")
	var told: Dictionary = DictRead.get_dict(data, "answers")
	for name: Variant in told:
		var shoals: Array[Shoal] = []
		for entry: Dictionary in DictRead.get_dict_array(told, str(name)):
			var shoal: Shoal = Shoal.new()
			shoal.unit = DictRead.get_string(entry, "unit")
			shoal.count = IslandsDef.span(entry, "count", shoal.count)
			shoal.weight = maxi(DictRead.get_int(entry, "weight", 1), 1)
			shoals.append(shoal)
		def.answers[str(name)] = shoals
	var given: Dictionary = DictRead.get_dict(data, "chances")
	for phase: Variant in given:
		var shares: Dictionary[String, int] = {}
		var by_name: Dictionary = DictRead.get_dict(given, str(phase))
		for name: Variant in by_name:
			shares[str(name)] = maxi(DictRead.get_int(by_name, str(name)), 0)
		def.chances[str(phase)] = shares
	return def


## The shares of what can answer while the stars stand like [param phase].
func shares_of(phase: String) -> Dictionary[String, int]:
	var shares: Dictionary[String, int] = {}
	if chances.has(phase):
		shares.assign(chances[phase])
	return shares


## Adds what is wrong with it to [param content]'s errors.
func check(content: ContentDB, where: String) -> void:
	for name: String in answers:
		for shoal: Shoal in answers[name]:
			if content.get_unit(shoal.unit) == null or content.get_unit(shoal.unit).commander:
				content.errors.append("%s: '%s' cannot be called: no such unit, or a commander" % [where, shoal.unit])
	if not lent.is_empty() and content.get_trait(lent) == null:
		content.errors.append("%s: unknown trait '%s'" % [where, lent])
	for phase: String in Stars.PHASES:
		var shares: Dictionary[String, int] = shares_of(phase)
		if shares.values().max() == null or shares.values().max() == 0:
			content.errors.append("%s: nothing answers while the stars are '%s'" % [where, phase])
		for name: String in shares:
			if name != FISH and not answers.has(name):
				content.errors.append("%s: unknown answer '%s'" % [where, name])
