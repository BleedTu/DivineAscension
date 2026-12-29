class_name StarsDef
extends RefCounted
## How the stars move for everybody who works Void magic ("stars" in data/rules.json), one phase after the other, again and again ([Stars]).

## How many months each phase lasts, at least and at most.
var bad: Vector2i = Vector2i(3, 4)
var perfect: Vector2i = Vector2i(1, 1)
var unreadable: Vector2i = Vector2i(2, 2)
## How many percent of the attempts to read them tell nothing.
var fails: int = 12


static func from_dict(data: Dictionary) -> StarsDef:
	var def: StarsDef = StarsDef.new()
	def.bad = _months(data, "bad", def.bad)
	def.perfect = _months(data, "perfect", def.perfect)
	def.unreadable = _months(data, "unreadable", def.unreadable)
	def.fails = clampi(DictRead.get_int(data, "fails", def.fails), 0, 100)
	return def


static func _months(data: Dictionary, key: String, usual: Vector2i) -> Vector2i:
	var pair: Array = DictRead.get_array(data, key)
	if pair.size() != 2:
		return usual
	var least: int = maxi(roundi(DictRead.to_float(pair[0])), 1)
	return Vector2i(least, maxi(roundi(DictRead.to_float(pair[1])), least))
