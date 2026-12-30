class_name SpellDef
extends RefCounted
## One battle spell from data/spells.json. Casters know spells (data/units.json "spells") and carry some of
## them in their spell slots ("spell_slots"); the player picks which before a battle in the caster's stats
## window. In battle a caster casts a slotted spell on its own whenever one is ready and has a target,
## instead of attacking (see [Battle]).
##
## Timing, in battle rounds:
## - cooldown: rounds to wait after a cast before casting it again (0 = every round).
## - fatigue: once first cast, the spell can be used for this many rounds (each cast still waits out the
##   cooldown). 0 = no limit.
## - rest: when fatigue runs out the spell cannot be cast for this many rounds; then it can be used again, for
##   another fatigue window.
##
## Targets:
## - enemy: strikes an enemy within range, with damage and effects like a weapon that never misses. Area
##   spells (burst, line, cone) strike everyone in the area, friend or foe; casters aim them where they hit
##   more enemies than friends. With "madness": points of madness everyone it strikes gathers ([Madness]), besides what it does in the battle.
## - ally: heals and/or puts effects (blessed, shielded, hasted, ...) on another friend within range (never
##   aimed at the caster itself), and on the friends around it for a burst. Or "murk": {"size": squares, "rounds": n}: a dark cloud around friends
##   whom enemies could shoot, through which missiles mostly miss, whoever shoots.
## - self: effects on the caster, or young it hatches ("hatch": {"unit": id, "count": [least, most]}): they appear beside it and fight
##   for its army until the battle is over. They are no part of the army, so none of them comes along afterwards. With "below": percent it
##   casts only once it has fewer hit points than that. Or "mimic": true, once: it takes the shape of the strongest enemy within range no
##   larger than itself, with all it can do, but keeps its own hit points and spells. Or "calls": {"percent": [least, most], "from": round, "spared":
##   rounds}: from that round on so many percent of the ancient Deep Ones who fight against it change sides ([Offering]); so long nobody they left
##   strikes at them.

const ENEMY: String = "enemy"
const ALLY: String = "ally"
const SELF: String = "self"
const TARGETS: PackedStringArray = ["enemy", "ally", "self"]

var id: String = ""
var name: String = ""
## Placeholder until the schools of magic are written (step 3).
var school: String = ""
var level: int = 1
var description: String = ""
var target: String = ENEMY
## Squares it reaches (0 for self spells; "range" in the data).
var reach: int = 0
var cooldown: int = 0
var fatigue: int = 0
var rest: int = 0
## Hit points restored to each friend it touches (ally spells); 0 for none.
var heal_min: int = 0
var heal_max: int = 0
## The kind of unit each cast hatches beside the caster (self spells; "" for none), and how many.
var hatch_unit: String = ""
var hatch_min: int = 0
var hatch_max: int = 0
## Hatches only below this many percent of its hit points.
var hatch_below: int = 100
## Points of madness for everyone an enemy spell strikes.
var madness: int = 0
## The cloud of an ally spell: how far it reaches from its middle (0: none), and for how many rounds.
var murk_size: int = 0
var murk_rounds: int = 0
## Takes the shape of an enemy.
var mimic: bool = false
## How many percent of the ancient Deep Ones against it know the caster (0: no such spell), and from which round on.
var calls_min: int = 0
var calls_max: int = 0
var calls_from: int = 1
## For how many rounds those they left do not strike at them.
var calls_spared: int = 0
## Damage, damage type, area and effects, as a weapon (always a ranged one that never misses). Ally and self
## spells use only its area and effects.
var strike: WeaponDef = WeaponDef.new()


static func from_dict(data: Dictionary, errors: PackedStringArray) -> SpellDef:
	var def: SpellDef = SpellDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.school = DictRead.get_string(data, "school")
	def.level = maxi(DictRead.get_int(data, "level", 1), 1)
	def.description = DictRead.get_string(data, "description")
	def.target = DictRead.get_string(data, "target", ENEMY)
	def.reach = maxi(DictRead.get_int(data, "range", 0 if def.target == SELF else 6), 0)
	def.cooldown = maxi(DictRead.get_int(data, "cooldown", 0), 0)
	def.fatigue = maxi(DictRead.get_int(data, "fatigue", 0), 0)
	def.rest = maxi(DictRead.get_int(data, "rest", 0), 0)
	var heal: Array = DictRead.get_array(data, "heal")
	if heal.size() > 0:
		def.heal_min = maxi(roundi(DictRead.to_float(heal[0], 0.0)), 0)
		def.heal_max = maxi(roundi(DictRead.to_float(heal[1], 0.0)), def.heal_min) if heal.size() > 1 else def.heal_min
	var hatch: Dictionary = DictRead.get_dict(data, "hatch")
	def.hatch_unit = DictRead.get_string(hatch, "unit")
	var count: Array = DictRead.get_array(hatch, "count")
	if not def.hatch_unit.is_empty():
		def.hatch_min = maxi(roundi(DictRead.to_float(count[0], 1.0)), 0) if count.size() > 0 else 1
		def.hatch_below = clampi(DictRead.get_int(hatch, "below", 100), 1, 100)
		def.hatch_max = maxi(roundi(DictRead.to_float(count[1], 1.0)), def.hatch_min) if count.size() > 1 else def.hatch_min
	def.mimic = DictRead.get_bool(data, "mimic", false)
	if def.mimic:
		def.reach = maxi(DictRead.get_int(data, "range", 8), 1)
	def.madness = maxi(DictRead.get_int(data, "madness"), 0)
	var cloud: Dictionary = DictRead.get_dict(data, "murk")
	def.murk_size = maxi(DictRead.get_int(cloud, "size"), 0)
	def.murk_rounds = maxi(DictRead.get_int(cloud, "rounds", 5), 1)
	var called: Dictionary = DictRead.get_dict(data, "calls")
	var share: Array = DictRead.get_array(called, "percent")
	if share.size() == 2:
		def.calls_min = clampi(roundi(DictRead.to_float(share[0])), 0, 100)
		def.calls_max = clampi(roundi(DictRead.to_float(share[1])), def.calls_min, 100)
		def.calls_from = maxi(DictRead.get_int(called, "from", 1), 1)
		def.calls_spared = maxi(DictRead.get_int(called, "spared"), 0)
	var where: String = "spell '%s'" % def.id
	if def.id.is_empty():
		errors.append("a spell has no id")
	if not TARGETS.has(def.target):
		errors.append("%s: target must be enemy, ally or self" % where)
	if def.target != SELF and def.reach < 1:
		errors.append("%s: needs a range of at least 1" % where)
	# The weapon part: a ranged strike that never misses. Its range is only for the weapon's checks.
	var fields: Dictionary = data.duplicate()
	fields["name"] = def.name
	fields["ranged"] = true
	fields["range"] = maxi(def.reach, 2)
	fields.erase("id")
	if not fields.has("damage"):
		fields["damage"] = [0, 0]
	if not fields.has("type"):
		fields["type"] = DamageTypes.SHADOW if def.school == "shadow" else DamageTypes.RADIANT
	def.strike = WeaponDef.from_dict(fields, where, errors)
	def.strike.id = def.id
	def.strike.magic = true
	if def.target == ENEMY and def.strike.damage_max <= 0 and def.strike.effects.is_empty():
		errors.append("%s: an enemy spell needs damage or effects" % where)
	if def.target != ENEMY and def.heal_max <= 0 and def.strike.effects.is_empty() and def.hatch_unit.is_empty() and not def.mimic and def.calls_max <= 0 and def.murk_size <= 0:
		errors.append("%s: a %s spell needs heal, effects or hatch" % [where, def.target])
	if def.target != SELF and (def.mimic or def.calls_max > 0 or not def.hatch_unit.is_empty()):
		errors.append("%s: only a self spell can hatch, mimic or call" % where)
	if def.target != ENEMY and def.strike.area != WeaponDef.SINGLE and def.strike.area != WeaponDef.BURST:
		errors.append("%s: ally and self spells can only be single or burst" % where)
	return def


func deals_damage() -> bool:
	return target == ENEMY and strike.damage_max > 0


## A few words for the stats window: "radiant, burst 1, 30% burning · every 2nd round, 6 rounds, rest 4".
func describe() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if deals_damage():
		parts.append(DamageTypes.name_of(strike.damage_type))
	if heal_max > 0:
		parts.append(Lang.t("heals %d-%d") % [heal_min, heal_max])
	if murk_size > 0:
		parts.append(Lang.t("a dark cloud of %d squares around friends, for %d rounds: missiles through it mostly miss") % [murk_size * 2 + 1, murk_rounds])
	elif target == ALLY:
		parts.append(Lang.t("on a friend"))
	elif calls_max > 0:
		parts.append(Lang.t("%d-%d%% of the ancient Deep Ones against him change sides, from round %d on") % [calls_min, calls_max, calls_from])
	elif target == SELF:
		parts.append(Lang.t("takes the shape of an enemy") if mimic else Lang.t("on itself") if hatch_unit.is_empty() else Lang.t("hatches %d-%d") % [hatch_min, hatch_max])
	if strike.area != WeaponDef.SINGLE:
		parts.append("%s %d" % [strike.area, strike.area_size])
	if strike.armor_mode == WeaponDef.PIERCING:
		parts.append(Lang.t("armour piercing"))
	elif strike.armor_mode == WeaponDef.NEGATING:
		parts.append(Lang.t("ignores armour"))
	if strike.throws > 0:
		parts.append(Lang.t("throws people up to %d squares away") % strike.throws)
	for on_hit: WeaponDef.OnHit in strike.effects:
		parts.append(("%d%% %s" % [on_hit.chance, on_hit.effect]) if on_hit.chance < 100 else on_hit.effect)
	if madness > 0:
		parts.append(Lang.t("%d points of madness") % madness)
	return ", ".join(parts) + "  ·  " + timing()


## "cooldown 2, 6 rounds then rest 4".
func timing() -> String:
	var text: String = Lang.t("every round") if cooldown == 0 else Lang.t("cooldown %d") % cooldown
	if fatigue > 0:
		text += Lang.t(", %d rounds then rest %d") % [fatigue, rest]
	return text


## A rough value for the AI's army strength (per battle round it can be cast).
func power() -> float:
	var value: float = strike.average_damage() + (heal_min + heal_max) * 0.5 + strike.effects.size() * 2.0 + strike.throws * 0.5 + (hatch_min + hatch_max) * 2.0 + (12.0 if mimic else 0.0)
	if strike.area != WeaponDef.SINGLE:
		value *= 1.0 + 0.8 * maxi(strike.area_size, 1)
	value /= cooldown + 1.0
	if fatigue > 0:
		value *= float(fatigue) / float(fatigue + rest)
	return value
