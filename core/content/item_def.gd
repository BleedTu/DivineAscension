class_name ItemDef
extends RefCounted
## One item from data/items.json: equipment a commander wears in one of the slots, or a relic.

## The six equipment slots; a commander wears at most one item in each.
const SLOTS: PackedStringArray = ["weapon", "head", "body", "hands", "feet", "misc"]
## Unit stats an item can raise (or lower) for its bearer.
const STATS: PackedStringArray = ["attack", "defense", "strength", "armor", "morale", "magic_resistance"]

var id: String = ""
var name: String = ""
var slot: String = "misc"
## Added to the bearer's stats in battle, by stat name (one of [constant STATS]).
var bonus: Dictionary[String, int] = {}
## Extra action points a month for the whole army carrying it, while worn.
var army_move: int = 0
## Resources paid to the owner each month while worn.
var income: Dictionary[String, int] = {}
## Only one can exist in a game (the Fragments of the Creator).
var unique: bool = false
## Letter shown until assets/items/<id>.png exists.
var symbol: String = "?"
## Traits (data/traits.json) its wearer has while wearing it.
var traits: PackedStringArray = PackedStringArray()
## Wounds the wearer no longer suffers from while it wears this (a wooden leg for a lost leg; [Wounds]).
var treats: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> ItemDef:
	var def: ItemDef = ItemDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.slot = DictRead.get_string(data, "slot", "misc")
	def.bonus = _int_dict(DictRead.get_dict(data, "bonus"))
	def.army_move = DictRead.get_int(data, "army_move")
	def.income = _int_dict(DictRead.get_dict(data, "income"))
	def.unique = DictRead.get_bool(data, "unique", false)
	def.traits = DictRead.get_string_array(data, "traits")
	def.treats = DictRead.get_string_array(data, "treats")
	def.symbol = DictRead.get_string(data, "symbol", def.name.left(1) if not def.name.is_empty() else "?")
	if def.id.is_empty():
		errors.append("item entry without an id")
	if not SLOTS.has(def.slot):
		errors.append("item '%s': unknown slot '%s'" % [def.id, def.slot])
	for stat: String in def.bonus:
		if not STATS.has(stat):
			errors.append("item '%s': unknown bonus stat '%s'" % [def.id, stat])
	return def


## A rough worth, for the AI choosing what to wear and for the content report.
func value() -> float:
	var total: float = 0.0
	for stat: String in bonus:
		match stat:
			"armor":
				total += bonus[stat] * 2.0
			"strength":
				total += bonus[stat] * 1.5
			"morale", "magic_resistance":
				total += bonus[stat] * 0.3
			_:
				total += bonus[stat]
	total += army_move * 5.0
	for resource_id: String in income:
		total += income[resource_id] * (2.5 if resource_id.ends_with("_gems") else 0.5)
	return total


## "attack +3, armor +2, army +1 move, 3 gold/month" for tooltips and panels.
func describe() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for stat: String in bonus:
		parts.append("%s %+d" % [Lang.t(stat.replace("_", " ")), bonus[stat]])
	if army_move != 0:
		parts.append(Lang.t("army %+d move") % army_move)
	if not income.is_empty():
		parts.append(Lang.t("%s/month") % Economy.describe(income))
	if unique:
		parts.append(Lang.t("unique"))
	if not treats.is_empty():
		parts.append(Lang.t("makes up for a wound"))
	return ", ".join(parts) if not parts.is_empty() else Lang.t("no effect")


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result
