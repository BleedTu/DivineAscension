class_name UnitDef
extends RefCounted
## One unit or commander type from data/units.json.

var id: String = ""
var name: String = ""
## Commanders lead armies; only they move on the map.
var commander: bool = false
## Letter shown on the placeholder token until assets/units/<id>.png exists.
var symbol: String = "?"
var hp: int = 1
var strength: int = 0
var morale: int = 0
var magic_resistance: int = 0
var armor: int = 0
## Action points per month.
var move: int = 3
var tags: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> UnitDef:
	var def: UnitDef = UnitDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.commander = DictRead.get_bool(data, "commander", false)
	def.symbol = DictRead.get_string(data, "symbol", "?")
	def.hp = DictRead.get_int(data, "hp", 1)
	def.strength = DictRead.get_int(data, "strength")
	def.morale = DictRead.get_int(data, "morale")
	def.magic_resistance = DictRead.get_int(data, "magic_resistance")
	def.armor = DictRead.get_int(data, "armor")
	def.move = DictRead.get_int(data, "move", 3)
	def.tags = DictRead.get_string_array(data, "tags")
	if def.id.is_empty():
		errors.append("unit entry without an id")
	if def.hp < 1:
		errors.append("unit '%s': hp must be at least 1" % def.id)
	if def.move < 1:
		errors.append("unit '%s': move must be at least 1" % def.id)
	return def
