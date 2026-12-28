class_name LeviathanDef
extends RefCounted
## The one Leviathan of a game (data/bands.json "wildlife" "abyss" "leviathan"; the rules are in [Leviathan]).

## The world inside it, the site it is on the map, the site at its throat inside, and the kind of site it looks like from afar.
var world: String = ""
var site: String = ""
var throat: String = ""
var looks: String = ""
## The ground inside, how many tiles wide and high it is, and what surrounds it.
var ground: String = ""
var side: int = 3
var wall: String = ""
## It drifts one tile with so many percent each month while nobody owns it.
var drifts: int = 50
## How likely it is tamed at an offering once it was given so many captives, the lowest first; the last one is certain.
var steps: Array[Vector2i] = []
## Whoever is at it without captives while it is wild loses a part of the army (percent) with this chance a month.
var bites: int = 30
var bitten: int = 15
## What it eats each month under an owner: captives out of its belly, or this much food.
var eats_captives: int = 8
var eats_food: int = 100
## Starving it eats so many percent of the people inside each month, and breaks free after so many months.
var gnaws: int = 10
var patience: int = 3
## Tiles it swims a month.
var speed: int = 3
## With how many percent some of a swallowed crew live, and how many of them (least, most percent).
var survive: int = 30
var survivors: Vector2i = Vector2i(30, 60)
## By how much of a full rebellion (hundredths of a percent) each slave given to it angers the other slaves.
var slave_anger: int = 300


static func from_dict(data: Dictionary) -> LeviathanDef:
	var def: LeviathanDef = LeviathanDef.new()
	def.world = DictRead.get_string(data, "world")
	def.site = DictRead.get_string(data, "site")
	def.throat = DictRead.get_string(data, "throat")
	def.looks = DictRead.get_string(data, "looks")
	def.ground = DictRead.get_string(data, "floor")
	def.side = clampi(DictRead.get_int(data, "side", 3), 1, 20)
	def.wall = DictRead.get_string(data, "wall")
	def.drifts = clampi(DictRead.get_int(data, "drifts", def.drifts), 0, 100)
	for step: Variant in DictRead.get_array(data, "tamed"):
		var pair: Array = step if step is Array else []
		if pair.size() == 2:
			def.steps.append(Vector2i(roundi(DictRead.to_float(pair[0])), clampi(roundi(DictRead.to_float(pair[1])), 0, 100)))
	def.bites = clampi(DictRead.get_int(data, "bites", def.bites), 0, 100)
	def.bitten = clampi(DictRead.get_int(data, "bitten", def.bitten), 0, 100)
	def.eats_captives = maxi(DictRead.get_int(data, "eats_captives", def.eats_captives), 0)
	def.eats_food = maxi(DictRead.get_int(data, "eats_food", def.eats_food), 0)
	def.gnaws = clampi(DictRead.get_int(data, "gnaws", def.gnaws), 0, 100)
	def.patience = maxi(DictRead.get_int(data, "patience", def.patience), 1)
	def.speed = maxi(DictRead.get_int(data, "speed", def.speed), 1)
	def.survive = clampi(DictRead.get_int(data, "survive", def.survive), 0, 100)
	def.survivors = MindsDef._pair(data, "survivors", def.survivors, 1)
	def.slave_anger = maxi(DictRead.get_int(data, "slave_anger", def.slave_anger), 0)
	return def


## How likely it is tamed, in percent, once it was given [param given] captives.
func chance(given: int) -> int:
	var percent: int = 0
	for step: Vector2i in steps:
		percent = step.y if given >= step.x else percent
	return percent


## Says what in it names something that does not exist.
func check(content: ContentDB) -> void:
	if site.is_empty():
		return
	if content.get_world(world) == null or not content.get_world(world).inside:
		content.errors.append("the Leviathan names '%s', which is no world with \"inside\"" % world)
	for site_id: String in [site, throat, looks]:
		if not content.sites.has(site_id):
			content.errors.append("the Leviathan names unknown site '%s'" % site_id)
	for terrain_id: String in [ground, wall]:
		if not content.terrain.has(terrain_id):
			content.errors.append("the Leviathan names unknown terrain '%s'" % terrain_id)
	if steps.is_empty():
		content.errors.append("the Leviathan needs \"tamed\": [captives, percent] steps")
