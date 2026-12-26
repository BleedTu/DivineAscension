class_name BattleObjectDef
extends RefCounted
## Something that stands on a battlefield square: a tree, a rock, a house, a piece of wall. From the
## "objects" list in data/battlefield.json.

var id: String = ""
var name: String = ""
## Letter on the placeholder square until assets/battle/<id>.png exists.
var symbol: String = "?"
var color: Color = Color.GRAY
var hp: int = 10
var armor: int = 0
## Ranged attacks against a unit next to it, from the far side, hit less often.
var cover: bool = false
## Part of a fortification: the defender stands behind it and never breaks it.
var wall: bool = false
## A wall: shots from below at those standing on it hit this many percent less often.
var height: int = 0
## Only these attacks break it (empty for any): "siege" for a weapon with siege power, or a damage type such as
## "blunt". Other units cannot get through and must find another way (a gate, flight).
var broken_by: PackedStringArray = PackedStringArray()
## It stings ([member BattleLayoutDef.belt]): it stops nobody, but whoever stands in it takes so much harm each round ([least, most]; (0, 0): it does
## not), of this type, and is held back that round with [member holds] percent. Not units with one of the tags in [member spares].
var sting: Vector2i = Vector2i.ZERO
var sting_type: String = "poison"
var holds: int = 0
var spares: PackedStringArray = PackedStringArray()


## Can [param weapon] break this? Any weapon can, unless [member broken_by] names the attacks that can.
func breaks_with(weapon: WeaponDef) -> bool:
	if broken_by.is_empty():
		return true
	if weapon == null:
		return false
	return (weapon.siege > 0 and broken_by.has("siege")) or broken_by.has(weapon.damage_type)


static func from_dict(data: Dictionary, errors: PackedStringArray) -> BattleObjectDef:
	var def: BattleObjectDef = BattleObjectDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.symbol = DictRead.get_string(data, "symbol", "?")
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.GRAY)
	def.hp = DictRead.get_int(data, "hp", 10)
	def.armor = DictRead.get_int(data, "armor")
	def.cover = DictRead.get_bool(data, "cover", false)
	def.wall = DictRead.get_bool(data, "wall", false)
	def.height = clampi(DictRead.get_int(data, "height"), 0, 100)
	def.broken_by = DictRead.get_string_array(data, "broken_by")
	var stings: Dictionary = DictRead.get_dict(data, "sting")
	var harm: Array = DictRead.get_array(stings, "damage")
	if harm.size() == 2:
		var least: int = maxi(roundi(DictRead.to_float(harm[0])), 0)
		def.sting = Vector2i(least, maxi(roundi(DictRead.to_float(harm[1])), least))
	def.sting_type = DictRead.get_string(stings, "type", def.sting_type)
	def.holds = clampi(DictRead.get_int(stings, "holds"), 0, 90)
	def.spares = DictRead.get_string_array(stings, "spares")
	if def.id.is_empty():
		errors.append("battle object without an id")
	if def.hp < 1:
		errors.append("battle object '%s': hp must be at least 1" % def.id)
	return def
