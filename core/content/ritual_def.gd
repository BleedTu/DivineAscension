class_name RitualDef
extends RefCounted
## One ritual from data/rituals.json: who may cast it, what it costs, what else it needs and what it does.

const SUMMON: String = "summon"
const HEAL: String = "heal"
const GAIN: String = "gain"
const ITEM: String = "item"
const OPEN_WAY: String = "open_way"
const RAISE: String = "raise"
const KINDS: PackedStringArray = ["summon", "heal", "gain", "item", "open_way", "raise"]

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
## raise: how many of [member unit] each kind of site gives (site id -> count).
var counts: Dictionary[String, int] = {}
## The casting army must stand on a site of one of these kinds that its player holds; empty for anywhere.
var sites: PackedStringArray = PackedStringArray()
## Every commander may cast it, not only casters.
var any_commander: bool = false
## gain: resources added.
var gain: Dictionary[String, int] = {}
## item: the item given to the casting army.
var item: String = ""
## Raise of the Chaos level each time it is cast.
var chaos: int = 0
## open_way: the world a passage is opened to, and the site placed at both of its ends.
var world: String = ""
var site: String = ""
## Hidden, and not castable, until the player learns this secret (data/secrets.json); "" for always known.
var secret: String = ""
## Conditions the player must meet to cast it, besides paying its cost (see [RequirementDef]).
var requires: Array[RequirementDef] = []
## Each player may cast it only once.
var once: bool = false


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
	def.counts = _int_dict(DictRead.get_dict(effect, "counts"))
	def.sites = DictRead.get_string_array(data, "sites")
	def.any_commander = DictRead.get_bool(data, "any_commander", false)
	def.world = DictRead.get_string(effect, "world")
	def.site = DictRead.get_string(effect, "site")
	def.secret = DictRead.get_string(data, "secret")
	def.requires = RequirementDef.list_from(data, "requires", "ritual '%s'" % def.id, errors)
	def.once = DictRead.get_bool(data, "once", false)
	if def.id.is_empty():
		errors.append("ritual entry without an id")
	if not KINDS.has(def.kind):
		errors.append("ritual '%s': unknown effect kind '%s'" % [def.id, def.kind])
	return def


## Whether a player of [param faction_id] may cast it.
func open_to(faction_id: String) -> bool:
	return faction.is_empty() or faction == faction_id


## Whether [param player] knows this ritual: open to their faction and its secret learned.
func known_by(player: PlayerState) -> bool:
	return open_to(player.faction_id) and (secret.is_empty() or player.secrets.has(secret))


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result
