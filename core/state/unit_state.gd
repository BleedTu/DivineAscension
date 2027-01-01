class_name UnitState
extends RefCounted
## One living unit (a commander or a soldier) and what has happened to it.

var id: int = 0
## Which entry of data/units.json this unit is.
var def_id: String = ""
var hp: int = 1
## The spells it carries into battle, once its player has chosen ([member chose_spells]); until then the
## first of its known spells fill its slots ([method slotted]).
var spells: PackedStringArray = PackedStringArray()
var chose_spells: bool = false
## Where its player placed it for battle ([PlaceUnitsCommand]), or [constant NO_SPOT]: x columns back from the
## edge of its side's zone that faces the enemy (0: the front-most column), y rows below the middle of the field
## (negative: above). Kept when it changes armies, so a split army stands as before ([Battlefield]).
var spot: Vector2i = NO_SPOT
## Traits it holds itself, beyond those of its kind (data/traits.json id -> months left, 0: for good; [Traits]).
var traits: Dictionary[String, int] = {}
## Hidden points of madness ([Madness]).
var madness: int = 0
## Experience from battles; its level follows from it ([Experience]).
var xp: int = 0
## How well fed it is, in percent ([Provision]): hungry it does not heal and deals less damage.
var fed: int = 100
## How many months in a row it had next to nothing to eat ([method Classes.starve]).
var hungry: int = 0
## How many months in a row it has been beneath the sea on held breath ([method Depths.breathe]).
var under: int = 0
## How many captives a cultist sacrificed since he last rose ([Cult]).
var offered: int = 0
## How loyal it is as a leader, out of 100; -1 for one that never changed ([method Classes.loyalty_of]).
var loyalty: int = -1

## No place set: the battle places it (by its rank, beside its army).
const NO_SPOT: Vector2i = Vector2i(-1, 0)
## Spots in a battle among ships are counted from here ([method Decks.spot_of]): they mean nothing on land, and those on land nothing there.
const AT_SEA: int = 1000


static func create(unit_id: int, def: UnitDef) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.id = unit_id
	unit.def_id = def.id
	unit.hp = def.hp
	return unit


## Whether there is nothing to tell of it but its kind and its health.
func is_fresh() -> bool:
	return traits.is_empty() and xp <= 0 and madness <= 0 and fed == 100 and hungry <= 0 and under <= 0 and offered <= 0 and loyalty < 0 and not chose_spells and not has_spot()


## The spells it casts in battle: the chosen ones it still knows, or its first known ones, up to its slots.
func slotted(def: UnitDef) -> Array[SpellDef]:
	var found: Array[SpellDef] = []
	if chose_spells:
		for spell_id: String in spells:
			var spell: SpellDef = def.known_spell(spell_id)
			if spell != null and found.size() < def.spell_slots:
				found.append(spell)
		return found
	for index: int in mini(def.spell_slots, def.spells.size()):
		found.append(def.spells[index])
	return found


func to_dict() -> Dictionary:
	var data: Dictionary = {"id": id, "def": def_id, "hp": hp}
	if chose_spells:
		data["spells"] = Array(spells)
	if has_spot():
		data["spot"] = [spot.x, spot.y]
	if madness > 0:
		data["madness"] = madness
	if not traits.is_empty():
		data["traits"] = traits.duplicate()
	if xp > 0:
		data["xp"] = xp
	if fed != 100:
		data["fed"] = fed
	if hungry > 0:
		data["hungry"] = hungry
	if under > 0:
		data["under"] = under
	if offered > 0:
		data["offered"] = offered
	if loyalty >= 0:
		data["loyalty"] = loyalty
	return data


## Whether its spot is one in a battle among ships ([constant AT_SEA]).
func spot_at_sea() -> bool:
	return spot.x * 2 > AT_SEA


func has_spot() -> bool:
	return spot.x >= 0


static func from_dict(data: Dictionary) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.id = DictRead.get_int(data, "id")
	unit.def_id = DictRead.get_string(data, "def")
	unit.hp = DictRead.get_int(data, "hp", 1)
	if data.has("spells"):
		unit.chose_spells = true
		unit.spells = PackedStringArray(DictRead.get_string_array(data, "spells"))
	var place: Array = DictRead.get_array(data, "spot")
	if place.size() == 2:
		unit.spot = Vector2i(roundi(DictRead.to_float(place[0], -1.0)), roundi(DictRead.to_float(place[1])))
	unit.madness = DictRead.get_int(data, "madness")
	unit.traits = traits_from(DictRead.get_dict(data, "traits"))
	unit.xp = maxi(DictRead.get_int(data, "xp"), 0)
	unit.fed = maxi(DictRead.get_int(data, "fed", 100), 0)
	unit.hungry = maxi(DictRead.get_int(data, "hungry"), 0)
	unit.under = maxi(DictRead.get_int(data, "under"), 0)
	unit.offered = maxi(DictRead.get_int(data, "offered"), 0)
	unit.loyalty = clampi(DictRead.get_int(data, "loyalty", -1), -1, 100)
	return unit


## Trait id -> months left, read from a save.
static func traits_from(data: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in data:
		found[str(key)] = maxi(DictRead.get_int(data, str(key)), 0)
	return found
