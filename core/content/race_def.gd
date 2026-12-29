class_name RaceDef
extends RefCounted
## A race from data/races.json: its body, that is how many items of each kind its units can wear, and what its classes are called ([Classes]). How
## fast its people grow is in data/regions.json.

var id: String = ""
var name: String = ""
## Units with one of these tags are of it, unless their own entry names another.
var tags: PackedStringArray = PackedStringArray()
## Item slot ([constant ItemDef.SLOTS]) -> how many; none for those not named.
var slots: Dictionary[String, int] = {}
## Class id ([ClassesDef]) -> what this race calls it; the usual name for those not named.
var classes: Dictionary[String, String] = {}
## What people of this race think of a ruler of another race, in points of happiness, by faction id, race id or [constant
## Governance.STRANGERS] (every other one); the first of those named counts.
var opinions: Dictionary[String, int] = {}
## The soldiers a ruler of another race can recruit in this one's towns (unit ids); their commanders are mercenaries ([MercenaryDef]).
var levies: PackedStringArray = PackedStringArray()
## How much its people and its soldiers eat, in percent of what humans do ([Provision]).
var eats_people: int = 100
var eats_soldiers: int = 100
## How many of the people a region started with its own land feeds under such a ruler, in percent: the rest lives on what is brought.
var land_feeds: int = 100
## What they rebel as ([Rebellions]): who leads each band, and the others in parts (unit id -> parts). "": like everybody.
var rebel_leader: String = ""
var rebel_troops: Dictionary[String, int] = {}


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RaceDef:
	var def: RaceDef = RaceDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.tags = DictRead.get_string_array(data, "tags")
	def.slots = read_slots(DictRead.get_dict(data, "slots"), "race '%s'" % def.id, errors)
	var called: Dictionary = DictRead.get_dict(data, "classes")
	for class_id: Variant in called:
		def.classes[str(class_id)] = DictRead.get_string(called, str(class_id))
	var minds: Dictionary = DictRead.get_dict(data, "opinions")
	for whom: Variant in minds:
		def.opinions[str(whom)] = clampi(DictRead.get_int(minds, str(whom)), -100, 100)
	def.levies = DictRead.get_string_array(data, "levies")
	var eats: Dictionary = DictRead.get_dict(data, "eats")
	def.eats_people = maxi(DictRead.get_int(eats, "people", 100), 0)
	def.land_feeds = clampi(DictRead.get_int(eats, "land", 100), 0, 100)
	def.eats_soldiers = maxi(DictRead.get_int(eats, "soldiers", 100), 0)
	var rebels: Dictionary = DictRead.get_dict(data, "rebels")
	def.rebel_leader = DictRead.get_string(rebels, "leader")
	var troops: Dictionary = DictRead.get_dict(rebels, "troops")
	for unit_id: Variant in troops:
		def.rebel_troops[str(unit_id)] = maxi(DictRead.get_int(troops, str(unit_id)), 1)
	if def.rebel_leader.is_empty() != def.rebel_troops.is_empty():
		errors.append("race '%s': its rebels need a leader and troops" % def.id)
	if def.id.is_empty():
		errors.append("race without an id")
	return def


## Reports units, races and factions [param content] does not have.
func check(content: ContentDB) -> void:
	var units: PackedStringArray = levies + PackedStringArray(rebel_troops.keys())
	if not rebel_leader.is_empty():
		units.append(rebel_leader)
	for unit_id: String in units:
		if content.get_unit(unit_id) == null:
			content.errors.append("race '%s' names unknown unit '%s'" % [id, unit_id])
	if content.get_unit(rebel_leader) != null and not content.get_unit(rebel_leader).commander:
		content.errors.append("race '%s': '%s' leads nobody" % [id, rebel_leader])
	for whom: String in opinions:
		if whom != Governance.STRANGERS and not content.races.has(whom) and not content.factions.has(whom):
			content.errors.append("race '%s' has an opinion of unknown '%s'" % [id, whom])


## Slot -> how many from [param data], for [param whose] errors.
static func read_slots(data: Dictionary, whose: String, errors: PackedStringArray) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for slot: Variant in data:
		if not ItemDef.SLOTS.has(str(slot)):
			errors.append("%s: unknown slot '%s'" % [whose, slot])
			continue
		found[str(slot)] = clampi(DictRead.get_int(data, str(slot)), 0, 12)
	return found
