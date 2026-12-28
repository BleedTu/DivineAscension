class_name TraitDef
extends RefCounted
## One trait from data/traits.json: a lasting property, good or bad, that a unit has by nature (its "traits" in
## data/units.json), from an item it wears, or for a time from a ritual or an event, alone or with its whole army.
##
## A trait can change stats (any of [constant STATS]), resistances, add weapons and spells, make terrain cheaper
## to cross on the map, and switch on rules the game knows ([constant RULES]). A new trait made of these is only
## data; a new kind of rule needs code.

## Stats a trait can raise or lower.
const STATS: PackedStringArray = ["hp", "attack", "defense", "strength", "armor", "morale", "magic_resistance", "move",
	"battle_move", "spell_slots"]
## Rules the game knows. flying: crosses terrain marked "crossed_by" flying on the map (seas, open air) at 1 action
## point a step, and in battle flies over walls, trees and rocks. swimming: crosses terrain marked "crossed_by"
## swimming (seas). ethereal: physical blows pass through it 3 times in 4. fearless: never routs. regenerate (a
## number): heals that much at the end of every battle round. unhealable: healing spells and draining do not heal
## it. cold_hardy, heat_hardy: spared by the monthly harm of cold or hot land ([Perils]). devoted: a leader who is always loyal.
## amphibian, water_breathing, diving, marine, glowing: who can go beneath the sea, stay there and see there ([Depths]). pressure_hardy: spared by
## the pressure of the deep. marine: also swims over obstacles in a battle beneath the sea, as flyers fly over them. aquatic_adapted: its
## shots work beneath the sea, and its blows there now and then do more ([Battle]).
## thorns (a number): that chance in percent to give a part of the damage it takes back to whoever dealt it. bulwark (a number): friends
## right behind it are that many percent harder to shoot. lurks: an army of such units alone is seen only from the next tile ([Stealth]).
## unshaken: cannot go mad. commands_corrupted: loses nobody to madness, whose Lost serve on as Deep Ones ([Madness]). half_healing: heals at half
## speed. unhinged (a number): that chance in percent each battle round to strike whoever is nearest, friend or foe.
## burning_blows (a number): so much fire damage more with every blow and shot that lands, armour or not. flares (a number): that chance in
## percent each battle round to flare up and burn whoever stands beside it, friend or foe.
## dries_out (a number): a marine one that can come ashore all the same, but loses that many percent of its hit points each month on dry land and does
## not heal there ([Perils]).
## hideous (a level): while one of them fights, every enemy has as many points of morale less; of several the highest level counts. It does nothing
## to who has mental_fortitude (a level) of its level or higher, nor to the unshaken, who have seen worse ([method Battle._behold]).
## veiled: an army of such units alone is seen by nobody but its player; true_sight: sees them all the same ([Veil]).
## deep_sight (tiles): sees so far beneath the sea, however dark it is. sea_pace (a number): its army has so many action points more there.
## quick_change: the water it changes works a month faster ([Cult]). salt_blood (a number): loses that many percent of its hit points each month away
## from water, and does not heal there. restless: rest does not heal it. sensed (tiles): the Naga feel it from so far away, veiled or not ([Offering]).
## alarm_shell: may sound the alarm when a battle lasts long ([Swarm]).
## treacherous: a leader who joins every rebellion of leaders and makes all people of their ruler rebel faster ([Usurpers]). An army uses a map rule only when every unit in it has it.
const RULES: PackedStringArray = ["flying", "swimming", "ethereal", "fearless", "regenerate", "unhealable",
	"cold_hardy", "heat_hardy", "devoted", "treacherous", "amphibian", "water_breathing", "diving", "marine", "glowing", "pressure_hardy",
	"aquatic_adapted", "thorns", "bulwark", "lurks", "unshaken", "commands_corrupted", "half_healing", "unhinged", "alarm_shell",
	"burning_blows", "flares", "dries_out", "hideous", "mental_fortitude", "veiled", "true_sight",
	"deep_sight", "sea_pace", "quick_change", "salt_blood", "restless", "sensed"]
const FLYING: String = "flying"
const SWIMMING: String = "swimming"
const ETHEREAL: String = "ethereal"
const FEARLESS: String = "fearless"
const REGENERATE: String = "regenerate"
const UNHEALABLE: String = "unhealable"
const COLD_HARDY: String = "cold_hardy"
const HEAT_HARDY: String = "heat_hardy"
const DEVOTED: String = "devoted"
const TREACHEROUS: String = "treacherous"
const AMPHIBIAN: String = "amphibian"
const WATER_BREATHING: String = "water_breathing"
const DIVING: String = "diving"
const MARINE: String = "marine"
const GLOWING: String = "glowing"
const PRESSURE_HARDY: String = "pressure_hardy"
const AQUATIC_ADAPTED: String = "aquatic_adapted"
const THORNS: String = "thorns"
const BULWARK: String = "bulwark"
const LURKS: String = "lurks"
const UNSHAKEN: String = "unshaken"
const COMMANDS_CORRUPTED: String = "commands_corrupted"
const HALF_HEALING: String = "half_healing"
const UNHINGED: String = "unhinged"
const ALARM_SHELL: String = "alarm_shell"
const BURNING_BLOWS: String = "burning_blows"
const FLARES: String = "flares"
const DRIES_OUT: String = "dries_out"
const HIDEOUS: String = "hideous"
const MENTAL_FORTITUDE: String = "mental_fortitude"
const VEILED: String = "veiled"
const TRUE_SIGHT: String = "true_sight"
const DEEP_SIGHT: String = "deep_sight"
const SEA_PACE: String = "sea_pace"
const QUICK_CHANGE: String = "quick_change"
const SALT_BLOOD: String = "salt_blood"
const RESTLESS: String = "restless"
const SENSED: String = "sensed"

var id: String = ""
var name: String = ""
var description: String = ""
## Whether the trait is a boon (false: a flaw, a wound, a curse); the interface colours it.
var good: bool = true
var stats: Dictionary[String, int] = {}
var resist: Dictionary[String, int] = {}
## Rule -> value (1 for rules that are on or off).
var rules: Dictionary[String, int] = {}
## Action points a step on these terrains (terrain id -> cost), for units that have it.
var terrain_cost: Dictionary[String, int] = {}
## Weapon and spell ids from data/weapons.json and data/spells.json.
var weapons: PackedStringArray = PackedStringArray()
var spells: PackedStringArray = PackedStringArray()
## The picture's name in assets/traits/ (without .png); the id unless the data says otherwise.
var icon: String = ""
## A wound: a flaw a unit may suffer from a heavy blow in battle ([Wounds]). How likely it is among the wounds
## that fit ([member weight]), from which damage types only ([member from_types], empty: any), and how many months
## of rest heal it ([member rest]; 0: it lasts until treated).
var wound: bool = false
var weight: int = 1
var from_types: PackedStringArray = PackedStringArray()
var rest: int = 0
## As a trait of an army it works only for units with one of these tags; empty: for all.
var only_for: PackedStringArray = PackedStringArray()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> TraitDef:
	var def: TraitDef = TraitDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.description = DictRead.get_string(data, "description")
	def.good = DictRead.get_bool(data, "good", true)
	def.icon = DictRead.get_string(data, "icon", def.id)
	var where: String = "trait '%s'" % def.id
	if def.id.is_empty():
		errors.append("trait entry without an id")
	def.stats = _numbers(DictRead.get_dict(data, "stats"))
	for stat: String in def.stats:
		if not STATS.has(stat):
			errors.append("%s: unknown stat '%s' (known: %s)" % [where, stat, ", ".join(STATS)])
	def.resist = _numbers(DictRead.get_dict(data, "resist"))
	for type_id: String in def.resist:
		if not DamageTypes.ALL.has(type_id):
			errors.append("%s: resists unknown damage type '%s'" % [where, type_id])
	var given: Variant = data["rules"] if data.has("rules") else []
	if given is Array:
		var listed: Array = given
		for rule: Variant in listed:
			def.rules[str(rule)] = 1
	elif given is Dictionary:
		var valued: Dictionary = given
		def.rules = _numbers(valued)
	for rule: String in def.rules:
		if not RULES.has(rule):
			errors.append("%s: unknown rule '%s' (known: %s)" % [where, rule, ", ".join(RULES)])
	def.terrain_cost = _numbers(DictRead.get_dict(data, "terrain_cost"))
	for terrain_id: String in def.terrain_cost:
		def.terrain_cost[terrain_id] = maxi(def.terrain_cost[terrain_id], 1)
	def.weapons = DictRead.get_string_array(data, "weapons")
	def.spells = DictRead.get_string_array(data, "spells")
	def.wound = DictRead.get_bool(data, "wound")
	def.weight = maxi(DictRead.get_int(data, "weight", 1), 0)
	def.from_types = DictRead.get_string_array(data, "from")
	for type_id: String in def.from_types:
		if not DamageTypes.ALL.has(type_id):
			errors.append("%s: wound from unknown damage type '%s'" % [where, type_id])
	def.rest = maxi(DictRead.get_int(data, "rest"), 0)
	def.only_for = DictRead.get_string_array(data, "for")
	if def.wound:
		def.good = false
	return def


## Whether it works for [param unit] when its whole army has it.
func suits(unit: UnitDef) -> bool:
	return only_for.is_empty() or Array(only_for).any(func(tag: String) -> bool: return unit.tags.has(tag))


## What the trait does, one line each, for the stats window: "+4 hit points", "Resists poison 100%",
## "Flying: ...", "Forest: 1 action point a step", "Gains the weapon Claws".
func effect_lines(content: ContentDB) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for stat: String in stats:
		lines.append("%+d %s" % [stats[stat], Lang.t(stat.replace("_", " "))])
	for type_id: String in resist:
		var value: int = resist[type_id]
		if value >= 0:
			lines.append(Lang.t("Resists %s %d%%") % [DamageTypes.name_of(type_id), value])
		else:
			lines.append(Lang.t("Weak to %s: %d%% more damage") % [DamageTypes.name_of(type_id), -value])
	for rule_id: String in rules:
		match rule_id:
			FLYING:
				lines.append(Lang.t("Flying: crosses seas and open air on the map, one action point a step (when the whole army flies); in battle flies over walls, trees and rocks."))
			SWIMMING:
				lines.append(Lang.t("Swimming: crosses seas on the map (when the whole army swims)."))
			ETHEREAL:
				lines.append(Lang.t("Ethereal: physical blows pass through it three times in four."))
			FEARLESS:
				lines.append(Lang.t("Fearless: never routs."))
			REGENERATE:
				lines.append(Lang.n("Regenerates %d hit point every battle round.", "Regenerates %d hit points every battle round.",
					rules[rule_id]) % rules[rule_id])
			COLD_HARDY:
				lines.append(Lang.t("Used to the cold: icy land does not wear it down."))
			HEAT_HARDY:
				lines.append(Lang.t("Used to the heat: burning land does not wear it down."))
			DEVOTED:
				lines.append(Lang.t("Devoted: as a leader always 100% loyal, and never rebels."))
			TREACHEROUS:
				lines.append(Lang.t("Treacherous: joins the next rebellion of your leaders from the start, and all rebellion among your people grows faster."))
			UNHEALABLE:
				lines.append(Lang.t("Unhealable: healing spells and draining do not heal it."))
	for terrain_id: String in terrain_cost:
		var terrain: TerrainDef = content.get_terrain(terrain_id) if content != null else null
		lines.append(Lang.n("%s: %d action point a step", "%s: %d action points a step", terrain_cost[terrain_id]) % [
			terrain.name if terrain != null else terrain_id, terrain_cost[terrain_id]])
	for weapon_id: String in weapons:
		var weapon: WeaponDef = content.weapons[weapon_id] if content != null and content.weapons.has(weapon_id) else null
		lines.append(Lang.t("Gains the weapon %s") % (weapon.name if weapon != null else weapon_id))
	for spell_id: String in spells:
		var spell: SpellDef = content.spells[spell_id] if content != null and content.spells.has(spell_id) else null
		lines.append(Lang.t("Knows the spell %s") % (spell.name if spell != null else spell_id))
	if wound:
		if rest > 0:
			lines.append(Lang.n("A wound: heals after %d month of rest, or with healing.", "A wound: heals after %d months of rest, or with healing.",
				rest) % rest)
		else:
			lines.append(Lang.t("A lasting wound: only strong rituals or items treat it."))
	return lines


static func _numbers(data: Dictionary) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for key: Variant in data:
		found[str(key)] = DictRead.get_int(data, str(key))
	return found
