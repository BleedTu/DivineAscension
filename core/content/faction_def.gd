class_name FactionDef
extends RefCounted
## One playable faction from data/factions.json.

var id: String = ""
var name: String = ""
## Placeholder colour for tokens and borders.
var color: Color = Color.WHITE
## Unit id of the starting commander.
var commander: String = ""
## Starting troops as unit id -> count, in file order.
var start_units: Dictionary[String, int] = {}
var start_resources: Dictionary[String, int] = {}
## Units this faction can recruit at its sites (commanders included).
var recruits: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> FactionDef:
	var def: FactionDef = FactionDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.color = Color.from_string(DictRead.get_string(data, "color"), Color.WHITE)
	def.commander = DictRead.get_string(data, "commander")
	for entry: Dictionary in DictRead.get_dict_array(data, "start_units"):
		def.start_units[DictRead.get_string(entry, "unit")] = DictRead.get_int(entry, "count", 1)
	var resources: Dictionary = DictRead.get_dict(data, "start_resources")
	for key: Variant in resources.keys():
		var resource_id: String = str(key)
		def.start_resources[resource_id] = DictRead.get_int(resources, resource_id)
	def.recruits = DictRead.get_string_array(data, "recruits")
	if def.id.is_empty():
		errors.append("faction entry without an id")
	if def.commander.is_empty():
		errors.append("faction '%s': no commander" % def.id)
	return def
