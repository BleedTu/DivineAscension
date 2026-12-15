class_name EventDef
extends RefCounted
## One random event from data/events.json: when it can happen (Chaos range, weight), what it happens to
## (target) and what it does (effects).

## What an event happens to.
const PLAYER: String = "player"
const ARMY: String = "army"
const SITE: String = "site"
const WILD: String = "wild"
const TARGETS: PackedStringArray = ["player", "army", "site", "wild"]

## What an event does.
const RESOURCES: String = "resources"
const DAMAGE: String = "damage"
const HEAL: String = "heal"
const UNITS: String = "units"
const ITEM: String = "item"
const CHAOS: String = "chaos"
const REVOLT: String = "revolt"
const SPAWN: String = "spawn"
const EFFECTS: PackedStringArray = ["resources", "damage", "heal", "units", "item", "chaos", "revolt", "spawn"]
## Which effects need which target.
const NEEDS_ARMY: PackedStringArray = ["damage", "heal", "units", "item"]
const NEEDS_SITE: PackedStringArray = ["revolt"]
const NEEDS_WILD: PackedStringArray = ["spawn"]

## One thing an event does.
class Effect:
	var kind: String = ""
	## resources: added (negative = lost, never below 0).
	var amount: Dictionary[String, int] = {}
	## damage: share of each unit's maximum hp lost (units keep at least 1 hp).
	var percent: int = 0
	## units: what joins the army and how many.
	var unit: String = ""
	var count: int = 1
	## item: the loot table rolled.
	var table: String = ""
	## chaos: change of the Chaos level.
	var chaos: int = 0
	## revolt, spawn: the independent group that appears.
	var group: String = ""

var id: String = ""
var name: String = ""
## Shown to the player. {player}, {site}, {army}, {item}, {resources} are filled in.
var text: String = ""
var weight: int = 10
## The event can only happen while the Chaos level is in this range.
var min_chaos: int = 0
var max_chaos: int = 100
var target: String = PLAYER
## For site targets: which sites (ids) it can strike; empty = any the player holds but citadels.
var site_types: PackedStringArray = PackedStringArray()
var effects: Array[Effect] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> EventDef:
	var def: EventDef = EventDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.text = DictRead.get_string(data, "text", def.name)
	def.weight = maxi(DictRead.get_int(data, "weight", 10), 0)
	def.min_chaos = DictRead.get_int(data, "min_chaos", 0)
	def.max_chaos = DictRead.get_int(data, "max_chaos", 100)
	def.target = DictRead.get_string(data, "target", PLAYER)
	for site_id: Variant in DictRead.get_array(data, "site_types"):
		def.site_types.append(str(site_id))
	for entry: Dictionary in DictRead.get_dict_array(data, "effects"):
		var effect: Effect = Effect.new()
		effect.kind = DictRead.get_string(entry, "kind")
		effect.amount = _int_dict(DictRead.get_dict(entry, "amount"))
		effect.percent = clampi(DictRead.get_int(entry, "percent"), 0, 100)
		effect.unit = DictRead.get_string(entry, "unit")
		effect.count = maxi(DictRead.get_int(entry, "count", 1), 1)
		effect.table = DictRead.get_string(entry, "table")
		effect.chaos = DictRead.get_int(entry, "chaos")
		effect.group = DictRead.get_string(entry, "group")
		def.effects.append(effect)
		if not EFFECTS.has(effect.kind):
			errors.append("event '%s': unknown effect kind '%s'" % [def.id, effect.kind])
		elif NEEDS_ARMY.has(effect.kind) and def.target != ARMY:
			errors.append("event '%s': effect '%s' needs target 'army'" % [def.id, effect.kind])
		elif NEEDS_SITE.has(effect.kind) and def.target != SITE:
			errors.append("event '%s': effect '%s' needs target 'site'" % [def.id, effect.kind])
		elif NEEDS_WILD.has(effect.kind) and def.target != WILD:
			errors.append("event '%s': effect '%s' needs target 'wild'" % [def.id, effect.kind])
	if def.id.is_empty():
		errors.append("event entry without an id")
	if not TARGETS.has(def.target):
		errors.append("event '%s': unknown target '%s'" % [def.id, def.target])
	if def.effects.is_empty():
		errors.append("event '%s' has no effects" % def.id)
	return def


## Whether it can happen at Chaos level [param chaos].
func possible_at(chaos: int) -> bool:
	return weight > 0 and chaos >= min_chaos and chaos <= max_chaos


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result
