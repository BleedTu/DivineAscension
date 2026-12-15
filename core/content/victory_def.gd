class_name VictoryDef
extends RefCounted
## One way to win, from data/victory.json. A player who meets every requirement at the end of [member months]
## months in a row wins (0 months: at the end of the first month they are met). Losing any requirement starts
## the count again. Global ways to win are open to every faction; a faction's own ways only to that faction.
## Conquest (being the last player left) is always a way to win and is not listed here (see [VictoryRules]).

var id: String = ""
var name: String = ""
## Faction this way to win belongs to; "" for every faction.
var faction: String = ""
## Shown to the player; built from the requirements when the data gives none.
var description: String = ""
var months: int = 0
var requires: Array[RequirementDef] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> VictoryDef:
	var def: VictoryDef = VictoryDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.faction = DictRead.get_string(data, "faction")
	def.description = DictRead.get_string(data, "description")
	def.months = maxi(DictRead.get_int(data, "months"), 0)
	def.requires = RequirementDef.list_from(data, "requires", "victory '%s'" % def.id, errors)
	if def.id.is_empty():
		errors.append("victory entry without an id")
	elif def.id == "conquest":
		errors.append("victory id 'conquest' is taken by the built-in conquest victory")
	if def.requires.is_empty():
		errors.append("victory '%s' has no requirements" % def.id)
	return def


## Whether a player of [param faction_id] can win this way.
func open_to(faction_id: String) -> bool:
	return faction.is_empty() or faction == faction_id
