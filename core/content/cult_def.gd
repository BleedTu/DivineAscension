class_name CultDef
extends RefCounted
## A faction that serves a god of the Void through an artifact its hero carries ("cult" in data/factions.json): the Children of the Sunken
## City with their Herald and the Perfect Cube. What it does is in [Cult].

## A level of the artifact: what its bearer is then, and how many sacrifices it takes.
class Level:
	var unit: String = ""
	var sacrifices: int = 0

## How a cultist rises by the captives he sacrifices.
class Path:
	var into: String = ""
	## From so many on each offering makes him it with so many percent, the lowest first; the first is what it takes at least.
	var steps: Array[Vector2i] = []

	## How likely the next offering is the one, in percent, once [param offered] were sacrificed.
	func chance(offered: int) -> int:
		var percent: int = 0
		for step: Vector2i in steps:
			percent = step.y if offered >= step.x else percent
		return percent

## The artifact (an item bound to its bearer), and what it is when it has come back from the sea and waits for a new one.
var cube: String = ""
var risen: String = ""
## The levels, the first one first.
var levels: Array[Level] = []
## Months from its bearer's death until it comes back.
var returns: int = 3
## Where it can come back, where captives are held and the water is changed: these kinds of its sites.
var homes: PackedStringArray = PackedStringArray()
## How many tiles away a pool or an altar still gets captives from those places.
var reach: int = 12
## How many captives are held at its home when a game starts.
var captives: int = 0
## How many percent of the fallen enemies are dragged off alive, and of the people of a place it takes.
var catches: int = 50
var conquest: int = 10
## What captives become who drink the changed water: unit id -> share.
var changed: Dictionary[String, int] = {}
## Who rises by sacrifices of his own: unit id -> how.
var paths: Dictionary[String, Path] = {}


static func from_dict(data: Dictionary, where: String, errors: PackedStringArray) -> CultDef:
	var def: CultDef = CultDef.new()
	def.cube = DictRead.get_string(data, "cube")
	def.risen = DictRead.get_string(data, "risen")
	for told: Dictionary in DictRead.get_dict_array(data, "levels"):
		var level: Level = Level.new()
		level.unit = DictRead.get_string(told, "unit")
		level.sacrifices = maxi(DictRead.get_int(told, "sacrifices"), 0)
		def.levels.append(level)
	def.returns = maxi(DictRead.get_int(data, "returns", 3), 1)
	def.homes = DictRead.get_string_array(data, "homes")
	def.reach = maxi(DictRead.get_int(data, "reach", 12), 0)
	def.captives = maxi(DictRead.get_int(data, "captives"), 0)
	def.catches = clampi(DictRead.get_int(data, "catches", 50), 0, 100)
	def.conquest = clampi(DictRead.get_int(data, "conquest", 10), 0, 100)
	var kinds: Dictionary = DictRead.get_dict(data, "changed")
	for unit_id: Variant in kinds:
		def.changed[str(unit_id)] = maxi(DictRead.get_int(kinds, str(unit_id)), 0)
	var rising: Dictionary = DictRead.get_dict(data, "paths")
	for unit_id: Variant in rising:
		var told: Dictionary = DictRead.get_dict(rising, str(unit_id))
		var path: Path = Path.new()
		path.into = DictRead.get_string(told, "into")
		for step: Variant in DictRead.get_array(told, "steps"):
			var pair: Array = step if step is Array else []
			if pair.size() == 2:
				path.steps.append(Vector2i(roundi(DictRead.to_float(pair[0])), clampi(roundi(DictRead.to_float(pair[1])), 0, 100)))
		if path.steps.is_empty():
			errors.append("%s: '%s' of its cult rises without steps [sacrifices, percent]" % [where, unit_id])
		def.paths[str(unit_id)] = path
	if def.levels.is_empty() or def.cube.is_empty() or def.risen.is_empty() or def.homes.is_empty() or def.changed.is_empty():
		errors.append("%s: a cult needs a cube, what it is when it is risen, levels, homes and changed" % where)
	return def


## Reports what is named here and does not exist.
func check(content: ContentDB, where: String) -> void:
	for item_id: String in [cube, risen]:
		if content.get_item(item_id) == null:
			content.errors.append("%s: unknown item '%s'" % [where, item_id])
	for unit_id: String in changed.keys() + paths.keys() + paths.values().map(func(path: Path) -> String: return path.into) + levels.map(func(level: Level) -> String: return level.unit):
		if content.get_unit(unit_id) == null:
			content.errors.append("%s: unknown unit '%s'" % [where, unit_id])
	for site_id: String in homes:
		if content.get_site(site_id) == null:
			content.errors.append("%s: unknown site '%s'" % [where, site_id])


## Whether [param unit_id] is its hero, at any level.
func is_hero(unit_id: String) -> bool:
	return levels.any(func(level: Level) -> bool: return level.unit == unit_id)
