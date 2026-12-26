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


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RaceDef:
	var def: RaceDef = RaceDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.tags = DictRead.get_string_array(data, "tags")
	def.slots = read_slots(DictRead.get_dict(data, "slots"), "race '%s'" % def.id, errors)
	var called: Dictionary = DictRead.get_dict(data, "classes")
	for class_id: Variant in called:
		def.classes[str(class_id)] = DictRead.get_string(called, str(class_id))
	if def.id.is_empty():
		errors.append("race without an id")
	return def


## Slot -> how many from [param data], for [param whose] errors.
static func read_slots(data: Dictionary, whose: String, errors: PackedStringArray) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for slot: Variant in data:
		if not ItemDef.SLOTS.has(str(slot)):
			errors.append("%s: unknown slot '%s'" % [whose, slot])
			continue
		found[str(slot)] = clampi(DictRead.get_int(data, str(slot)), 0, 12)
	return found
