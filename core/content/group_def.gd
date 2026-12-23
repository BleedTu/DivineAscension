class_name GroupDef
extends RefCounted
## An independent (neutral) group from data/independents.json: which units, and how many of each.

## One kind of unit in the group, with a count range rolled when the group appears.
class Entry:
	var unit: String = ""
	var count_min: int = 1
	var count_max: int = 1

var id: String = ""
var name: String = ""
var entries: Array[Entry] = []
## The kind of band (data/bands.json) it is when it appears in the open ([Bands]); "": it stays where it is.
var band: String = ""


static func from_dict(data: Dictionary, errors: PackedStringArray) -> GroupDef:
	var def: GroupDef = GroupDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.band = DictRead.get_string(data, "band")
	for entry_data: Dictionary in DictRead.get_dict_array(data, "units"):
		var entry: Entry = Entry.new()
		entry.unit = DictRead.get_string(entry_data, "unit")
		var count: Array = DictRead.get_array(entry_data, "count")
		entry.count_min = roundi(DictRead.to_float(count[0], 1.0)) if count.size() > 0 else 1
		entry.count_max = roundi(DictRead.to_float(count[1], 1.0)) if count.size() > 1 else entry.count_min
		if entry.count_max < entry.count_min:
			errors.append("group '%s': count max below min for '%s'" % [def.id, entry.unit])
		def.entries.append(entry)
	if def.id.is_empty():
		errors.append("independent group without an id")
	if def.entries.is_empty():
		errors.append("group '%s': no units" % def.id)
	return def
