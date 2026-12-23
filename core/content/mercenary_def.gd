class_name MercenaryDef
extends RefCounted
## One mercenary offer from data/mercenaries.json: a band of units a faction's player may hire for a price, when
## it turns up at the start of a month.

var id: String = ""
## The faction whose players may get it; "" when only a site brings it ([member SiteTraitDef.offer]).
var faction: String = ""
var unit: String = ""
var count: int = 1
var cost: Dictionary[String, int] = {}
## Percent chance it turns up each month.
var chance: int = 0


static func from_dict(data: Dictionary, errors: PackedStringArray) -> MercenaryDef:
	var def: MercenaryDef = MercenaryDef.new()
	def.id = DictRead.get_string(data, "id")
	def.faction = DictRead.get_string(data, "faction")
	def.unit = DictRead.get_string(data, "unit")
	def.count = maxi(DictRead.get_int(data, "count", 1), 1)
	def.chance = clampi(DictRead.get_int(data, "chance"), 0, 100)
	var price: Dictionary = DictRead.get_dict(data, "cost")
	for key: Variant in price.keys():
		def.cost[str(key)] = DictRead.get_int(price, str(key))
	if def.id.is_empty():
		errors.append("mercenary offer without an id")
	return def
