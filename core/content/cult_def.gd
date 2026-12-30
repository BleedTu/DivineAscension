class_name CultDef
extends RefCounted
## A faction that serves a god of the Void through an artifact its hero carries ("cult" in data/factions.json): the Children of the Sunken
## City with their Herald and the Perfect Cube. What it does is in [Cult].

## A level of the artifact: what its bearer is then, and how many sacrifices it takes.
class Level:
	var unit: String = ""
	var sacrifices: int = 0
	## Instead of sacrifices: an item its bearer uses. He finds it himself, with so many percent for each whole month in one of these kinds of sites.
	var item: String = ""
	var chance: int = 1
	var seek: PackedStringArray = PackedStringArray()

## What it does in secret ([Infiltration]). Corruption and hold count in tenths of a percent, everything else in percent.
class Secrets:
	## Who can hide in a town, and from how much corruption of the region on.
	var spies: PackedStringArray = PackedStringArray()
	var town_from: int = 30
	## What one adds each month: to the region, and to his hold on the town, there also so many percent of the region's corruption.
	var agent_region: int = 20
	var agent_town: int = 40
	var region_helps: int = 5
	## What a region loses each month without chapels and cultists.
	var fades: int = 10
	## The monthly risk of being discovered; more for a site with troops of others at most so many tiles away; more for a cultist by 1 for
	## every so many soldiers in the town, up to so much.
	var risk: int = 5
	var near: int = 2
	var risk_near: int = 5
	var risk_each: int = 5
	var risk_troops: int = 15
	## Who hunts him when he flees: how many, under whom, and for how many months.
	var hunters: int = 8
	var captain: String = ""
	var hunt_months: int = 2
	## From how much of a town on it can be called to arms, how many percent of those people fight, as what, and who helps to lead them.
	var rises_from: int = 50
	var fights: int = 50
	var commoner: String = ""
	var helper: String = ""
	## Those who are changing in a region ([Changing]): how many percent of them come to the cult each month when told to, and from how much
	## corruption on they can rise ([member fights] percent of them do).
	var comes: int = 10
	var rises_region: int = 20
	## What they can wreck (site ids), how many of them it costs, and for how many months it cannot be used.
	var wrecks: PackedStringArray = PackedStringArray()
	var wreck_costs: int = 10
	var wreck_months: int = 3
	## The monthly risk that the ruler discovers them, were the whole region corrupted; more while they come to the cult, and after they wrecked something.
	var seen: int = 10
	var seen_coming: int = 5
	var seen_wreck: int = 25
	## What it costs a ruler in points of happiness, which come back, to have them killed.
	var purge_blow: int = 15
	## What the veiled Herald gains each month where nobody knows his cult ([Veil]): his strength in the whole region moves toward so much, and so many
	## tenths of a percent of it are corrupted; and from how much control on its ruler feels that somebody is there.
	var veil_control: int = 20
	var veil_corrupts: int = 20
	var unknown_from: int = 10

	static func from_dict(data: Dictionary) -> Secrets:
		var made: Secrets = Secrets.new()
		made.spies = DictRead.get_string_array(data, "spies")
		made.town_from = clampi(DictRead.get_int(data, "town_from", made.town_from), 0, 100)
		made.agent_region = maxi(DictRead.get_int(data, "agent_region", made.agent_region), 0)
		made.agent_town = maxi(DictRead.get_int(data, "agent_town", made.agent_town), 0)
		made.region_helps = maxi(DictRead.get_int(data, "region_helps", made.region_helps), 0)
		made.fades = maxi(DictRead.get_int(data, "fades", made.fades), 0)
		made.risk = clampi(DictRead.get_int(data, "risk", made.risk), 0, 100)
		made.near = maxi(DictRead.get_int(data, "near", made.near), 0)
		made.risk_near = clampi(DictRead.get_int(data, "risk_near", made.risk_near), 0, 100)
		made.risk_each = maxi(DictRead.get_int(data, "risk_each", made.risk_each), 1)
		made.risk_troops = clampi(DictRead.get_int(data, "risk_troops", made.risk_troops), 0, 100)
		made.hunters = maxi(DictRead.get_int(data, "hunters", made.hunters), 1)
		made.captain = DictRead.get_string(data, "captain")
		made.hunt_months = maxi(DictRead.get_int(data, "hunt_months", made.hunt_months), 1)
		made.rises_from = clampi(DictRead.get_int(data, "rises_from", made.rises_from), 1, 100)
		made.fights = clampi(DictRead.get_int(data, "fights", made.fights), 1, 100)
		made.commoner = DictRead.get_string(data, "commoner")
		made.helper = DictRead.get_string(data, "helper")
		made.comes = clampi(DictRead.get_int(data, "comes", made.comes), 0, 100)
		made.rises_region = clampi(DictRead.get_int(data, "rises_region", made.rises_region), 1, 100)
		made.wrecks = DictRead.get_string_array(data, "wrecks")
		made.wreck_costs = maxi(DictRead.get_int(data, "wreck_costs", made.wreck_costs), 1)
		made.wreck_months = maxi(DictRead.get_int(data, "wreck_months", made.wreck_months), 1)
		made.seen = clampi(DictRead.get_int(data, "seen", made.seen), 0, 100)
		made.seen_coming = clampi(DictRead.get_int(data, "seen_coming", made.seen_coming), 0, 100)
		made.seen_wreck = clampi(DictRead.get_int(data, "seen_wreck", made.seen_wreck), 0, 100)
		made.purge_blow = clampi(DictRead.get_int(data, "purge_blow", made.purge_blow), 0, 100)
		made.veil_control = clampi(DictRead.get_int(data, "veil_control", made.veil_control), 0, 100)
		made.veil_corrupts = maxi(DictRead.get_int(data, "veil_corrupts", made.veil_corrupts), 0)
		made.unknown_from = clampi(DictRead.get_int(data, "unknown_from", made.unknown_from), 0, 100)
		return made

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

## What the god answers to an offering ([Offering]).
class Gifts:
	## Trait ids: what its hero may get.
	var blessings: PackedStringArray = PackedStringArray()
	var curses: PackedStringArray = PackedStringArray()
	## The curse that ends with another offering, or after so many months with the loss of a blessing.
	var hunger: String = ""
	var patience: int = 6
	## Where it can be held besides the homes of the cult: these biomes of the sea.
	var biomes: PackedStringArray = PackedStringArray()

## The artifact (an item bound to its bearer), and what it is when it has come back from the sea and waits for a new one.
var cube: String = ""
var risen: String = ""
## The levels, the first one first.
var levels: Array[Level] = []
## Months from its bearer's death until it comes back.
var returns: int = 3
## What it has beneath the sea near its home when a game begins: site id -> how many, and the captives in each.
var below: Dictionary[String, int] = {}
var below_captives: int = 0
## The buildings of ordinary people its builders know, and into what they enlarge them (site ids); besides these they put up only what is made for captives.
var builds: PackedStringArray = PackedStringArray()
## Where it can come back, where captives are held and the water is changed: these kinds of its sites.
var homes: PackedStringArray = PackedStringArray()
## How many tiles away a pool or an altar still gets captives from those places.
var reach: int = 12
## How many captives are held at its home when a game starts.
var captives: int = 0
## How many percent of the fallen enemies are dragged off alive, and of the people of a place it takes.
var catches: int = 50
var conquest: int = 10
## What an army told to take people off gets each month ([Hunger]): so many percent of a region's free people at full control, but at least so many for
## 100 of its soldiers.
var takes_percent: int = 20
var takes_least: int = 12
## What captives become who drink the changed water: unit id -> share.
var changed: Dictionary[String, int] = {}
## Of those sacrificed in its rituals so many percent stand up again as this unit ([method Rites.by_chance]); "" for nobody.
var remains: String = ""
var remains_percent: int = 0
## Who rises by sacrifices of his own: unit id -> how.
var paths: Dictionary[String, Path] = {}
## Null for a cult without secrets.
var secrets: Secrets = null
## Null for a cult whose god answers no offerings.
var offering: Gifts = null


static func from_dict(data: Dictionary, where: String, errors: PackedStringArray) -> CultDef:
	var def: CultDef = CultDef.new()
	def.cube = DictRead.get_string(data, "cube")
	def.risen = DictRead.get_string(data, "risen")
	for told: Dictionary in DictRead.get_dict_array(data, "levels"):
		var level: Level = Level.new()
		level.unit = DictRead.get_string(told, "unit")
		level.sacrifices = maxi(DictRead.get_int(told, "sacrifices"), 0)
		level.item = DictRead.get_string(told, "item")
		level.chance = clampi(DictRead.get_int(told, "chance", level.chance), 0, 100)
		level.seek = DictRead.get_string_array(told, "seek")
		def.levels.append(level)
	def.returns = maxi(DictRead.get_int(data, "returns", 3), 1)
	def.homes = DictRead.get_string_array(data, "homes")
	def.reach = maxi(DictRead.get_int(data, "reach", 12), 0)
	def.captives = maxi(DictRead.get_int(data, "captives"), 0)
	def.catches = clampi(DictRead.get_int(data, "catches", 50), 0, 100)
	def.conquest = clampi(DictRead.get_int(data, "conquest", 10), 0, 100)
	var hauls: Dictionary = DictRead.get_dict(data, "taking")
	def.takes_percent = clampi(DictRead.get_int(hauls, "percent", def.takes_percent), 0, 100)
	def.takes_least = clampi(DictRead.get_int(hauls, "least", def.takes_least), 0, 100)
	var remaining: Dictionary = DictRead.get_dict(data, "remains")
	def.remains = DictRead.get_string(remaining, "unit")
	def.remains_percent = clampi(DictRead.get_int(remaining, "percent"), 0, 100)
	var sunken: Dictionary = DictRead.get_dict(data, "below")
	def.below_captives = maxi(DictRead.get_int(sunken, "captives"), 0)
	var there: Dictionary = DictRead.get_dict(sunken, "sites")
	for site_id: Variant in there:
		def.below[str(site_id)] = maxi(DictRead.get_int(there, str(site_id)), 0)
	def.builds = DictRead.get_string_array(data, "builds")
	var kinds: Dictionary = DictRead.get_dict(data, "changed")
	for unit_id: Variant in kinds:
		def.changed[str(unit_id)] = maxi(DictRead.get_int(kinds, str(unit_id)), 0)
	if data.has("secrets"):
		def.secrets = Secrets.from_dict(DictRead.get_dict(data, "secrets"))
	if data.has("offering"):
		var gifts: Dictionary = DictRead.get_dict(data, "offering")
		def.offering = Gifts.new()
		def.offering.blessings = DictRead.get_string_array(gifts, "blessings")
		def.offering.curses = DictRead.get_string_array(gifts, "curses")
		def.offering.hunger = DictRead.get_string(gifts, "hunger")
		def.offering.patience = maxi(DictRead.get_int(gifts, "patience", def.offering.patience), 1)
		def.offering.biomes = DictRead.get_string_array(gifts, "biomes")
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
	for item_id: String in [cube, risen] + levels.map(func(level: Level) -> String: return level.item if not level.item.is_empty() else cube):
		if content.get_item(item_id) == null:
			content.errors.append("%s: unknown item '%s'" % [where, item_id])
	for unit_id: String in changed.keys() + ([remains] if not remains.is_empty() else []) + paths.keys() + paths.values().map(func(path: Path) -> String: return path.into) + levels.map(func(level: Level) -> String: return level.unit):
		if content.get_unit(unit_id) == null:
			content.errors.append("%s: unknown unit '%s'" % [where, unit_id])
	for unit_id: String in Array(secrets.spies) + [secrets.captain, secrets.commoner, secrets.helper] if secrets != null else []:
		if content.get_unit(unit_id) == null:
			content.errors.append("%s: unknown unit '%s' in the secrets of its cult" % [where, unit_id])
	for trait_id: String in offering.blessings + offering.curses if offering != null else PackedStringArray():
		if content.get_trait(trait_id) == null:
			content.errors.append("%s: unknown trait '%s' in the offering of its cult" % [where, trait_id])
	for level: Level in levels:
		for site_id: String in level.seek:
			if content.get_site(site_id) == null:
				content.errors.append("%s: unknown site '%s' to search" % [where, site_id])
	for site_id: String in homes + builds + PackedStringArray(below.keys()) + (secrets.wrecks if secrets != null else PackedStringArray()):
		if content.get_site(site_id) == null:
			content.errors.append("%s: unknown site '%s'" % [where, site_id])


## The level after that of its hero [param unit_id]; null for the last one and for others.
func after(unit_id: String) -> Level:
	for index: int in levels.size() - 1:
		if levels[index].unit == unit_id:
			return levels[index + 1]
	return null


## Whether [param unit_id] is its hero, at any level.
func is_hero(unit_id: String) -> bool:
	return levels.any(func(level: Level) -> bool: return level.unit == unit_id)
