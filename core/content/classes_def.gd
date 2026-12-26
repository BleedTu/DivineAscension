class_name ClassesDef
extends RefCounted
## The classes of a faction's people and the numbers behind them (data/classes.json, which explains every field; rules:
## [Classes]).

const RULER: String = "ruler"
const LEADERS: String = "leaders"
const ELITES: String = "elites"
const SOLDIERS: String = "soldiers"
const COMMONERS: String = "commoners"
const SLAVES: String = "slaves"
## From the top.
const ORDER: PackedStringArray = [RULER, LEADERS, ELITES, SOLDIERS, COMMONERS, SLAVES]
## Those a player can tax.
const TAXED: PackedStringArray = [LEADERS, ELITES, SOLDIERS, COMMONERS]
const FOOD: String = "food"
const PAY: String = "pay"
const ROOM: String = "room"

## One class, as it is for one faction.
class Kind:
	var id: String = ""
	var name: String = ""
	var description: String = ""
	var share: int = 0
	var tax: int = 0
	var fair: int = 0
	var anger: int = 0
	var change: int = 5
	var needs: PackedStringArray = PackedStringArray()
	var ample: int = 100

## How people of another race live under a ruler ([Governance]).
class Standing:
	var id: String = ""
	var name: String = ""
	var description: String = ""
	## Points of happiness it costs them.
	var minds: int = 0
	## Whether they may become soldiers, commanders and elites.
	var soldiers: bool = false
	var leaders: bool = false
	var elites: bool = false
	## They are slaves, and none of the above counts.
	var slaves: bool = false

## Every class as most factions have it, and where a faction's differ: faction id -> class id -> how it is there.
var kinds: Dictionary[String, Kind] = {}
var by_faction: Dictionary[String, Dictionary] = {}
# "standings": from the one with the most rights down; the one strangers have at first, and the one slaves have who won their freedom; for how
# many months a change holds; the blow when rights are taken, and what it costs while a dynasty of their own still stands.
var standings: Array[Standing] = []
var standing_first: String = ""
var standing_freed: String = ""
var standing_months: int = 6
var degraded: int = 15
var dynasty: int = 25
# "happiness"
var start: int = 60
var thanks: int = 20
var hunger: int = 50
var unpaid: int = 60
var plenty: int = 3
var enemies: int = 10
var no_ruler: int = 10
var conquered: int = 20
var defeat: int = 10
var ruler_dead: int = 15
var ruler_dead_leaders: int = 30
var fade: int = 2
var calm: int = 50
## How rebellion moves a month: hundredths of a percent up for every point of happiness missing to [member calm], percent
## down from there on; and the percents at which the player is warned.
var rise: int = 20
var settle: int = 4
var warn: Array[int] = [50, 80]
var work_least: int = 50
# "loyalty"
var loyalty_start: int = 60
var loyalty_hired: int = 40
## Percent of loyalty of commoners and elites ([method Classes.loyalty_reasons]): at first, to a new master, and to one
## they obeyed before; the points it moves a month for each reason.
var loyalty_people: int = 50
var loyalty_conquered: int = 20
var loyalty_back: int = 40
var loyalty_happy: int = 1
var loyalty_rich: int = 1
var loyalty_unhappy: int = 1
var loyalty_starving: int = 2
var loyalty_crowded: int = 1
## Of the soldiers, when their wages are not paid in full.
var loyalty_unpaid: int = 2
## How full the land must be, in percent, before they mind.
var loyalty_crowded_from: int = 120
## Who is more loyal than this flees when their region gets a new master: least percent of them just above it, most at 100.
var flee_from: int = 60
var flee_least: int = 25
var flee_most: int = 75
# "migration"
var move_share: int = 2
var move_better: int = 20
var move_keep: int = 20
# "wages"
var wage_soldier: int = 10
var wage_mercenary: int = 20
var wage_none: PackedStringArray = PackedStringArray()
# "wealth"
var spend: int = 10
var elite_from: int = 60
var elite_rise: int = 1
var elite_most: int = 25
var elite_sites: PackedStringArray = PackedStringArray()
## How many elites live around each player's home when a game starts: (at least, at most).
var elite_start: Vector2i = Vector2i.ZERO
# "housing"
var land_housing: int = 50
var place_elite: int = 300
var place_commoner: int = 100
var place_slave: int = 25
var crowd: int = 5
var crowd_most: int = 40
var crowd_births: int = 50
var slaves_outside: int = 5
# "work"
var elite_work: int = 50
var slave_work: int = 80
## Percent of what a building makes that it makes without supervisors ([Supervisors]).
var unsupervised: int = 30
# "starving"
var starve_below: int = 25
var starve_months: int = 3
var starve_die: int = 10


static func from_dict(data: Dictionary, errors: PackedStringArray) -> ClassesDef:
	var def: ClassesDef = ClassesDef.new()
	var raw: Dictionary[String, Dictionary] = {}
	for entry: Dictionary in DictRead.get_dict_array(data, "classes"):
		var kind: Kind = _kind(entry)
		if not ORDER.has(kind.id):
			errors.append("classes.json: unknown class '%s'" % kind.id)
			continue
		raw[kind.id] = entry
		def.kinds[kind.id] = kind
	for class_id: String in ORDER:
		if not def.kinds.has(class_id):
			if not data.is_empty():
				errors.append("classes.json: class '%s' is missing" % class_id)
			def.kinds[class_id] = _kind({"id": class_id, "name": class_id.capitalize()})
			raw[class_id] = {}
	var factions: Dictionary = DictRead.get_dict(data, "factions")
	for faction_id: Variant in factions:
		var changed: Dictionary[String, Kind] = {}
		var changes: Dictionary = DictRead.get_dict(factions, str(faction_id))
		for class_id: Variant in changes:
			if not def.kinds.has(str(class_id)):
				errors.append("classes.json: unknown class '%s' for faction '%s'" % [class_id, faction_id])
				continue
			var fields: Dictionary = raw[str(class_id)].duplicate()
			fields.merge(DictRead.get_dict(changes, str(class_id)), true)
			fields["id"] = str(class_id)
			changed[str(class_id)] = _kind(fields)
		def.by_faction[str(faction_id)] = changed
	var ruling: Dictionary = DictRead.get_dict(data, "standings")
	for entry: Dictionary in DictRead.get_dict_array(ruling, "list"):
		var standing: Standing = Standing.new()
		standing.id = DictRead.get_string(entry, "id")
		standing.name = DictRead.get_string(entry, "name", standing.id)
		standing.description = DictRead.get_string(entry, "description")
		standing.minds = _percent(entry, "minds", 0)
		standing.slaves = DictRead.get_bool(entry, "slaves", false)
		standing.soldiers = DictRead.get_bool(entry, "soldiers", false) and not standing.slaves
		standing.leaders = DictRead.get_bool(entry, "leaders", false) and not standing.slaves
		standing.elites = DictRead.get_bool(entry, "elites", false) and not standing.slaves
		def.standings.append(standing)
	if def.standings.is_empty():
		def.standings.append(Standing.new())
	def.standing_first = DictRead.get_string(ruling, "first", def.standings[0].id)
	def.standing_freed = DictRead.get_string(ruling, "freed", def.standing_first)
	for named: String in [def.standing_first, def.standing_freed]:
		if not def.has_standing(named):
			errors.append("classes.json: unknown standing '%s'" % named)
	def.standing_months = maxi(DictRead.get_int(ruling, "months", def.standing_months), 0)
	def.degraded = _percent(ruling, "degraded", def.degraded)
	def.dynasty = _percent(ruling, "dynasty", def.dynasty)
	var mood: Dictionary = DictRead.get_dict(data, "happiness")
	def.start = _percent(mood, "start", def.start)
	def.thanks = _percent(mood, "thanks", def.thanks)
	def.hunger = _percent(mood, "hunger", def.hunger)
	def.unpaid = _percent(mood, "unpaid", def.unpaid)
	def.plenty = _percent(mood, "plenty", def.plenty)
	def.enemies = _percent(mood, "enemies", def.enemies)
	def.no_ruler = _percent(mood, "no_ruler", def.no_ruler)
	def.conquered = _percent(mood, "conquered", def.conquered)
	def.defeat = _percent(mood, "defeat", def.defeat)
	def.ruler_dead = _percent(mood, "ruler_dead", def.ruler_dead)
	def.ruler_dead_leaders = _percent(mood, "ruler_dead_leaders", def.ruler_dead_leaders)
	def.fade = maxi(_percent(mood, "fade", def.fade), 1)
	def.calm = maxi(_percent(mood, "calm", def.calm), 1)
	def.rise = maxi(_percent(mood, "rise", def.rise), 1)
	def.settle = maxi(_percent(mood, "settle", def.settle), 1)
	if mood.has("warn"):
		def.warn.clear()
		for step: Variant in DictRead.get_array(mood, "warn"):
			def.warn.append(clampi(roundi(DictRead.to_float(step)), 1, 100))
	def.work_least = _percent(mood, "work_least", def.work_least)
	var loyalty: Dictionary = DictRead.get_dict(data, "loyalty")
	def.loyalty_start = _percent(loyalty, "start", def.loyalty_start)
	def.loyalty_hired = _percent(loyalty, "hired", def.loyalty_hired)
	def.loyalty_people = _percent(loyalty, "people", def.loyalty_people)
	def.loyalty_conquered = _percent(loyalty, "conquered", def.loyalty_conquered)
	def.loyalty_back = _percent(loyalty, "back", def.loyalty_back)
	def.loyalty_happy = _percent(loyalty, "happy", def.loyalty_happy)
	def.loyalty_rich = _percent(loyalty, "rich", def.loyalty_rich)
	def.loyalty_unhappy = _percent(loyalty, "unhappy", def.loyalty_unhappy)
	def.loyalty_starving = _percent(loyalty, "starving", def.loyalty_starving)
	def.loyalty_unpaid = _percent(loyalty, "unpaid", def.loyalty_unpaid)
	def.loyalty_crowded = _percent(loyalty, "crowded", def.loyalty_crowded)
	def.loyalty_crowded_from = maxi(DictRead.get_int(loyalty, "crowded_from", def.loyalty_crowded_from), 100)
	def.flee_from = _percent(loyalty, "flee_from", def.flee_from)
	def.flee_least = _percent(loyalty, "flee_least", def.flee_least)
	def.flee_most = maxi(_percent(loyalty, "flee_most", def.flee_most), def.flee_least)
	var moving: Dictionary = DictRead.get_dict(data, "migration")
	def.move_share = _percent(moving, "share", def.move_share)
	def.move_better = maxi(DictRead.get_int(moving, "better", def.move_better), 1)
	def.move_keep = maxi(DictRead.get_int(moving, "keep", def.move_keep), 0)
	var wages: Dictionary = DictRead.get_dict(data, "wages")
	def.wage_soldier = maxi(DictRead.get_int(wages, "soldier", def.wage_soldier), 0)
	def.wage_mercenary = maxi(DictRead.get_int(wages, "mercenary", def.wage_mercenary), 0)
	def.wage_none = DictRead.get_string_array(wages, "none")
	var wealth: Dictionary = DictRead.get_dict(data, "wealth")
	def.spend = maxi(_percent(wealth, "spend", def.spend), 1)
	def.elite_from = _percent(wealth, "rise_from", def.elite_from)
	def.elite_rise = _percent(wealth, "rise", def.elite_rise)
	def.elite_most = _percent(wealth, "most", def.elite_most)
	def.elite_sites = DictRead.get_string_array(wealth, "rise_sites")
	var first: Array = DictRead.get_array(wealth, "start")
	if first.size() == 2:
		def.elite_start.x = maxi(roundi(DictRead.to_float(first[0])), 0)
		def.elite_start.y = maxi(roundi(DictRead.to_float(first[1])), def.elite_start.x)
	var housing: Dictionary = DictRead.get_dict(data, "housing")
	def.land_housing = maxi(DictRead.get_int(housing, "land", def.land_housing), 0)
	def.place_elite = maxi(DictRead.get_int(housing, "elite", def.place_elite), 0)
	def.place_commoner = maxi(DictRead.get_int(housing, "commoner", def.place_commoner), 0)
	def.place_slave = maxi(DictRead.get_int(housing, "slave", def.place_slave), 0)
	def.crowd = _percent(housing, "crowd", def.crowd)
	def.crowd_most = _percent(housing, "crowd_most", def.crowd_most)
	def.crowd_births = _percent(housing, "births", def.crowd_births)
	def.slaves_outside = maxi(DictRead.get_int(housing, "slaves_outside", def.slaves_outside), 1)
	var work: Dictionary = DictRead.get_dict(data, "work")
	def.elite_work = maxi(DictRead.get_int(work, "elite", def.elite_work), 0)
	def.slave_work = maxi(DictRead.get_int(work, "slave", def.slave_work), 0)
	def.unsupervised = _percent(work, "unsupervised", def.unsupervised)
	var starving: Dictionary = DictRead.get_dict(data, "starving")
	def.starve_below = _percent(starving, "below", def.starve_below)
	def.starve_months = maxi(DictRead.get_int(starving, "months", def.starve_months), 0)
	def.starve_die = _percent(starving, "die", def.starve_die)
	var shares: int = 0
	for class_id: String in TAXED:
		shares += def.kinds[class_id].share
	if shares > 100:
		errors.append("classes.json: the shares of the classes are more than 100 together")
	return def


static func _kind(entry: Dictionary) -> Kind:
	var kind: Kind = Kind.new()
	kind.id = DictRead.get_string(entry, "id")
	kind.name = DictRead.get_string(entry, "name", kind.id)
	kind.description = DictRead.get_string(entry, "description")
	kind.share = _percent(entry, "share", 0)
	kind.tax = _percent(entry, "tax", 0)
	kind.fair = _percent(entry, "fair", 0)
	kind.anger = _percent(entry, "anger", 0)
	kind.change = maxi(_percent(entry, "change", 5), 1)
	kind.needs = DictRead.get_string_array(entry, "needs")
	kind.ample = maxi(DictRead.get_int(entry, "ample", 100), 1)
	return kind


static func _percent(data: Dictionary, key: String, missing: int) -> int:
	return clampi(DictRead.get_int(data, key, missing), 0, 100)


## Reports sites and factions [param content] does not have.
func check(content: ContentDB) -> void:
	for site_id: String in elite_sites:
		if content.get_site(site_id) == null:
			content.errors.append("classes.json names unknown site '%s'" % site_id)
	for faction_id: String in by_faction:
		if content.get_faction(faction_id) == null:
			content.errors.append("classes.json names unknown faction '%s'" % faction_id)


func has_standing(id: String) -> bool:
	return standings.any(func(standing: Standing) -> bool: return standing.id == id)


## The standing [param id]; the one with the most rights when there is none such.
func standing_named(id: String) -> Standing:
	for known: Standing in standings:
		if known.id == id:
			return known
	return standings[0]


## How far down [param standing] is: 0 for the one with the most rights.
func rank_of(standing_held: Standing) -> int:
	return standings.find(standing_held)


## Class [param class_id] as it is for [param faction_id] ("": nobody's people).
func of(faction_id: String, class_id: String) -> Kind:
	if by_faction.has(faction_id) and by_faction[faction_id].has(class_id):
		return by_faction[faction_id][class_id]
	return kinds[class_id]


## All of them, for the names and descriptions to be translated.
func all() -> Array[Kind]:
	var found: Array[Kind] = []
	found.assign(kinds.values())
	for changed: Dictionary in by_faction.values():
		for kind: Kind in changed.values():
			found.append(kind)
	return found
