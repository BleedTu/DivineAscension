class_name ItemDef
extends RefCounted
## One item from data/items.json: something a unit wears in one of its slots. How many of each kind it can wear its race says ([RaceDef]).

## The kinds of slots.
const WEAPON: String = "weapon"
const SHIELD: String = "shield"
const RELIC: String = "relic"
const RING: String = "ring"
const SLOTS: PackedStringArray = [WEAPON, SHIELD, "head", "necklace", "body", "hands", "feet", RELIC, RING]
## What relics were called before there were necklaces and rings (mods).
const OLD_RELIC: String = "misc"
## How rare an item is, the most common first.
const COMMON: String = "common"
const UNIQUE: String = "unique"
const TIERS: PackedStringArray = [COMMON, "rare", "special", "legendary", UNIQUE]
## Unit stats an item can raise (or lower) for its bearer.
const STATS: PackedStringArray = ["attack", "defense", "strength", "armor", "morale", "magic_resistance"]

var id: String = ""
var name: String = ""
var slot: String = RELIC
var tier: String = COMMON
## A weapon that takes both hands: its bearer cannot wear a shield with it.
var two_handed: bool = false
## How many more items the baggage holds while the army carries it.
var room: int = 0
## It cannot be put away, given away or left behind; it is gone when its bearer dies.
var bound: bool = false
## Added to the bearer's stats in battle, by stat name (one of [constant STATS]).
var bonus: Dictionary[String, int] = {}
## Extra action points a month for the whole army carrying it, while worn.
var army_move: int = 0
## Resources paid to the owner each month while worn.
var income: Dictionary[String, int] = {}
## Only one can exist in a game (the Fragments of the Creator).
var unique: bool = false
## Letter shown until assets/items/<id>.png exists.
var symbol: String = "?"
## Traits (data/traits.json) its wearer has while wearing it.
var traits: PackedStringArray = PackedStringArray()
## Wounds the wearer no longer suffers from while it wears this (a wooden leg for a lost leg; [Wounds]).
var treats: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> ItemDef:
	var def: ItemDef = ItemDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.slot = DictRead.get_string(data, "slot", RELIC)
	if def.slot == OLD_RELIC:
		def.slot = RELIC
	def.two_handed = DictRead.get_bool(data, "two_handed", false)
	def.room = maxi(DictRead.get_int(data, "room"), 0)
	def.bound = DictRead.get_bool(data, "bound", false)
	def.bonus = _int_dict(DictRead.get_dict(data, "bonus"))
	def.army_move = DictRead.get_int(data, "army_move")
	def.income = _int_dict(DictRead.get_dict(data, "income"))
	def.unique = DictRead.get_bool(data, "unique", false)
	def.tier = DictRead.get_string(data, "tier", UNIQUE if def.unique else COMMON)
	if not TIERS.has(def.tier):
		errors.append("item '%s': unknown tier '%s'" % [def.id, def.tier])
		def.tier = COMMON
	def.traits = DictRead.get_string_array(data, "traits")
	def.treats = DictRead.get_string_array(data, "treats")
	def.symbol = DictRead.get_string(data, "symbol", def.name.left(1) if not def.name.is_empty() else "?")
	if def.id.is_empty():
		errors.append("item entry without an id")
	if not SLOTS.has(def.slot):
		errors.append("item '%s': unknown slot '%s'" % [def.id, def.slot])
	for stat: String in def.bonus:
		if not STATS.has(stat):
			errors.append("item '%s': unknown bonus stat '%s'" % [def.id, stat])
	return def


## A rough worth, for the AI choosing what to wear and for the content report.
func value() -> float:
	var total: float = 0.0
	for stat: String in bonus:
		match stat:
			"armor":
				total += bonus[stat] * 2.0
			"strength":
				total += bonus[stat] * 1.5
			"morale", "magic_resistance":
				total += bonus[stat] * 0.3
			_:
				total += bonus[stat]
	total += army_move * 5.0 + room * 0.2 + traits.size() + treats.size() * 0.5
	for resource_id: String in income:
		total += income[resource_id] * (2.5 if resource_id.ends_with("_gems") else 0.5)
	return total


## "attack +3, armor +2, army +1 move, 3 gold/month" for lists and messages.
func describe() -> String:
	var parts: PackedStringArray = effects()
	return ", ".join(parts) if not parts.is_empty() else Lang.t("no effect")


## What it does, one short text for each effect; the traits it gives are not among them.
func effects() -> PackedStringArray:
	var parts: PackedStringArray = PackedStringArray()
	for stat: String in bonus:
		parts.append("%s %+d" % [Lang.t(stat.replace("_", " ")), bonus[stat]])
	if army_move != 0:
		parts.append(Lang.t("army %+d move") % army_move)
	if not income.is_empty():
		parts.append(Lang.t("%s/month") % Economy.describe(income))
	if room > 0:
		parts.append(Lang.t("baggage %+d") % room)
	if two_handed:
		parts.append(Lang.t("two-handed"))
	if not treats.is_empty():
		parts.append(Lang.t("makes up for a wound"))
	return parts


## "Rare weapon", "Unique relic".
func kind_name() -> String:
	return Lang.t("%s %s") % [Lang.t(tier.capitalize()), Lang.t(slot)]


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result
