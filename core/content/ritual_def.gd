class_name RitualDef
extends RefCounted
## One ritual from data/rituals.json: who may cast it, what it costs and what it does.

const SUMMON: String = "summon"
const HEAL: String = "heal"
const GAIN: String = "gain"
const ASCENSION: String = "ascension"
const ITEM: String = "item"
const KINDS: PackedStringArray = ["summon", "heal", "gain", "item", "ascension"]

var id: String = ""
var name: String = ""
## Faction that may cast it; "" for every faction.
var faction: String = ""
var cost: Dictionary[String, int] = {}
## Action points the casting army spends.
var ap: int = 1
## One of [constant KINDS].
var kind: String = ""
## summon: what and how many.
var unit: String = ""
var count: int = 1
## gain: resources added.
var gain: Dictionary[String, int] = {}
## item: the item given to the casting army.
var item: String = ""
## Raise of the Chaos level each time it is cast.
var chaos: int = 0
## ascension: months the rite lasts, and shrines that must be held throughout.
var months: int = 6
var shrines: int = 3


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RitualDef:
	var def: RitualDef = RitualDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.faction = DictRead.get_string(data, "faction")
	def.cost = _int_dict(DictRead.get_dict(data, "cost"))
	def.ap = maxi(DictRead.get_int(data, "ap", 1), 0)
	def.chaos = DictRead.get_int(data, "chaos")
	var effect: Dictionary = DictRead.get_dict(data, "effect")
	def.kind = DictRead.get_string(effect, "kind")
	def.unit = DictRead.get_string(effect, "unit")
	def.item = DictRead.get_string(effect, "item")
	def.count = maxi(DictRead.get_int(effect, "count", 1), 1)
	def.gain = _int_dict(DictRead.get_dict(effect, "resources"))
	def.months = maxi(DictRead.get_int(effect, "months", 6), 1)
	def.shrines = maxi(DictRead.get_int(effect, "shrines", 3), 0)
	if def.id.is_empty():
		errors.append("ritual entry without an id")
	if not KINDS.has(def.kind):
		errors.append("ritual '%s': unknown effect kind '%s'" % [def.id, def.kind])
	return def


## Whether a player of [param faction_id] may cast it.
func open_to(faction_id: String) -> bool:
	return faction.is_empty() or faction == faction_id


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result
