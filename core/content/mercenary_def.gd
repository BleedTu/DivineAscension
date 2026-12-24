class_name MercenaryDef
extends RefCounted
## One mercenary offer from data/mercenaries.json: a band of units a faction's player may hire for gold, when it turns up at the
## start of a month. How many come, for how much and how experienced they are is rolled each month ([method Mercenaries.terms]).

var id: String = ""
## The faction whose players may get it; "" when only a site brings it ([member SiteTraitDef.offer]).
var faction: String = ""
var unit: String = ""
## The fewest and the most who come.
var count: int = 1
var count_most: int = 1
## Gold for one of them, before the month's ups and downs.
var each: int = 0
## Percent chance it turns up each month.
var chance: int = 0
## Whether they can be experienced ([MercenaryDef.Level]).
var seasoned: bool = true


## A level of experience mercenaries can have: its id among the levels in data/rules.json, how often (percent of all bands) and what
## such a band costs, in percent of what it would without.
class Level:
	var level: String = ""
	var chance: int = 0
	var percent: int = 100

	static func from_dict(data: Dictionary) -> Level:
		var made: Level = Level.new()
		made.level = DictRead.get_string(data, "level")
		made.chance = clampi(DictRead.get_int(data, "chance"), 0, 100)
		made.percent = maxi(DictRead.get_int(data, "percent", 100), 1)
		return made


static func from_dict(data: Dictionary, errors: PackedStringArray) -> MercenaryDef:
	var def: MercenaryDef = MercenaryDef.new()
	def.id = DictRead.get_string(data, "id")
	def.faction = DictRead.get_string(data, "faction")
	def.unit = DictRead.get_string(data, "unit")
	if data.has("count") and data["count"] is Array:
		var ends: Array = DictRead.get_array(data, "count")
		def.count = maxi(roundi(DictRead.to_float(ends[0], 1.0)) if ends.size() > 0 else 1, 1)
		def.count_most = maxi(roundi(DictRead.to_float(ends[1], 1.0)) if ends.size() > 1 else 1, def.count)
	else:
		def.count = maxi(DictRead.get_int(data, "count", 1), 1)
		def.count_most = def.count
	def.chance = clampi(DictRead.get_int(data, "chance"), 0, 100)
	def.each = DictRead.get_int(data, "each")
	def.seasoned = DictRead.get_bool(data, "seasoned", true)
	if def.id.is_empty():
		errors.append("mercenary offer without an id")
	if def.each <= 0:
		errors.append("mercenary offer '%s' needs a price: each = gold for one of them" % def.id)
	return def
