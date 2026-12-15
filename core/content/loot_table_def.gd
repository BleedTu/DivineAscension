class_name LootTableDef
extends RefCounted
## A weighted list of items (data/items.json "loot_tables"), rolled when a site with loot is taken, by events
## and by rituals.

var id: String = ""
var items: PackedStringArray = PackedStringArray()
var weights: PackedInt32Array = PackedInt32Array()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> LootTableDef:
	var def: LootTableDef = LootTableDef.new()
	def.id = DictRead.get_string(data, "id")
	for entry: Dictionary in DictRead.get_dict_array(data, "items"):
		def.items.append(DictRead.get_string(entry, "item"))
		def.weights.append(maxi(DictRead.get_int(entry, "weight", 1), 0))
	if def.id.is_empty():
		errors.append("loot table entry without an id")
	if def.items.is_empty():
		errors.append("loot table '%s' lists no items" % def.id)
	return def
