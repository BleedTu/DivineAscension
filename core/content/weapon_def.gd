class_name WeaponDef
extends RefCounted
## One weapon from data/weapons.json (or written into a unit in data/units.json): its damage and damage type,
## how far it reaches, and what else it does in battle (see [Battle]).
##
## Properties:
## - reach: melee weapons reach 1 square, long ones (pikes) 2, striking past the front rank. Ranged weapons
##   shoot up to "range" squares and cannot be used in melee.
## - ammo: shots per battle for a ranged weapon (0 = no limit); then the unit closes in to fight in melee.
## - attacks: strikes per round.
## - armor: "normal", "piercing" (the target's armour counts half) or "negating" (armour does not count).
## - sweep: damage left over after a kill goes on to another enemy next to the wielder.
## - cleave: strikes every enemy next to the wielder, 1 less damage for each one after the first.
## - charge: extra damage the round the wielder comes into melee.
## - siege: extra damage against walls and other obstacles.
## - throws: whoever it hits is thrown up to this many squares away in any direction, larger beings less far, into the water too.
## - drain: the wielder heals as much as it deals.
## - area: who else is hit around the target: "burst" (every unit within size squares of it), "line" (every
##   unit on a line from the wielder through the target, size squares long), "cone" (every unit in front of
##   the wielder within size squares). Area attacks hit friend and foe alike.
## - shot, splash: pictures that fly to the target and burst on it in the battle replay (assets/effects/<id>.png); only for the eye.
## - effects: what a hit that gets through may also do ([constant BattleEffects.KINDS]), with a chance in
##   percent, a power and a number of rounds.

const NORMAL: String = "normal"
const PIERCING: String = "piercing"
const NEGATING: String = "negating"
const ARMOR_MODES: PackedStringArray = ["normal", "piercing", "negating"]
const SINGLE: String = "single"
const BURST: String = "burst"
const LINE: String = "line"
const CONE: String = "cone"
const AREAS: PackedStringArray = ["single", "burst", "line", "cone"]
## Range of a ranged weapon that names none.
const DEFAULT_RANGE: int = 8

## Something a hit may do besides damage.
class OnHit:
	## One of [constant BattleEffects.KINDS].
	var effect: String = ""
	## Percent chance per hit that gets through.
	var chance: int = 100
	var power: int = 1
	## Rounds it lasts; 0 for the effect's own default.
	var rounds: int = 0

var id: String = ""
var name: String = ""
var damage_min: int = 1
var damage_max: int = 1
## One of [constant DamageTypes.ALL].
var damage_type: String = DamageTypes.SLASHING
var ranged: bool = false
## Squares it reaches: a ranged weapon's range, a melee weapon's length (1, or 2 for long weapons).
var reach: int = 1
var ammo: int = 0
var attacks: int = 1
var armor_mode: String = NORMAL
var sweep: bool = false
var cleave: bool = false
var charge: int = 0
var siege: int = 0
var throws: int = 0
var drain: bool = false
var area: String = SINGLE
var area_size: int = 0
var effects: Array[OnHit] = []
## A shot that works beneath the sea as well as above, such as a harpoon.
var works_in_water: bool = false
## The picture that flies to the target and the one that bursts on it (assets/effects/; "" for none).
var shot: String = ""
var splash: String = ""
## A spell's strike ([SpellDef]): never misses, cover does not help, no less damage at long range.
var magic: bool = false


## Reads a weapon. [param base] (another weapon) gives the values [param data] leaves out, for a unit that
## uses a weapon from the list with a change ({"id": "pitchfork", "damage": [1, 4]}).
static func from_dict(data: Dictionary, where: String, errors: PackedStringArray, base: WeaponDef = null) -> WeaponDef:
	var def: WeaponDef = base.copy() if base != null else WeaponDef.new()
	def.id = DictRead.get_string(data, "id", def.id)
	def.name = DictRead.get_string(data, "name", def.name if not def.name.is_empty() else Lang.t("Weapon"))
	var damage: Array = DictRead.get_array(data, "damage")
	if damage.size() > 0:
		def.damage_min = roundi(DictRead.to_float(damage[0], 1.0))
		def.damage_max = roundi(DictRead.to_float(damage[1], 1.0)) if damage.size() > 1 else def.damage_min
	def.ranged = DictRead.get_bool(data, "ranged", def.ranged)
	var default_type: String = def.damage_type if base != null else (DamageTypes.PIERCING if def.ranged else DamageTypes.SLASHING)
	def.damage_type = DictRead.get_string(data, "type", default_type)
	var default_reach: int = def.reach if base != null else (DEFAULT_RANGE if def.ranged else 1)
	def.reach = maxi(DictRead.get_int(data, "range", DictRead.get_int(data, "reach", default_reach)), 1)
	def.ammo = maxi(DictRead.get_int(data, "ammo", def.ammo), 0)
	def.attacks = maxi(DictRead.get_int(data, "attacks", def.attacks), 1)
	def.armor_mode = DictRead.get_string(data, "armor", def.armor_mode)
	def.sweep = DictRead.get_bool(data, "sweep", def.sweep)
	def.cleave = DictRead.get_bool(data, "cleave", def.cleave)
	def.charge = maxi(DictRead.get_int(data, "charge", def.charge), 0)
	def.siege = maxi(DictRead.get_int(data, "siege", def.siege), 0)
	def.works_in_water = DictRead.get_bool(data, "works_in_water", def.works_in_water)
	def.drain = DictRead.get_bool(data, "drain", def.drain)
	def.throws = clampi(DictRead.get_int(data, "throws", def.throws), 0, 20)
	def.shot = DictRead.get_string(data, "shot", def.shot)
	def.splash = DictRead.get_string(data, "splash", def.splash)
	if data.has("area"):
		var area_data: Dictionary = DictRead.get_dict(data, "area")
		def.area = DictRead.get_string(area_data, "shape", SINGLE)
		def.area_size = maxi(DictRead.get_int(area_data, "size", 1), 0)
	if data.has("effects"):
		def.effects.clear()
		for entry: Dictionary in DictRead.get_dict_array(data, "effects"):
			var on_hit: OnHit = OnHit.new()
			on_hit.effect = DictRead.get_string(entry, "effect")
			on_hit.chance = clampi(DictRead.get_int(entry, "chance", 100), 0, 100)
			on_hit.power = maxi(DictRead.get_int(entry, "power", 1), 0)
			on_hit.rounds = maxi(DictRead.get_int(entry, "rounds", 0), 0)
			if not BattleEffects.KINDS.has(on_hit.effect):
				errors.append("%s: weapon '%s' has unknown effect '%s'" % [where, def.name, on_hit.effect])
			def.effects.append(on_hit)
	if def.damage_max < def.damage_min:
		errors.append("%s: weapon '%s' has damage max below min" % [where, def.name])
	if not DamageTypes.ALL.has(def.damage_type):
		errors.append("%s: weapon '%s' has unknown damage type '%s'" % [where, def.name, def.damage_type])
	if not ARMOR_MODES.has(def.armor_mode):
		errors.append("%s: weapon '%s': armor must be normal, piercing or negating" % [where, def.name])
	if not AREAS.has(def.area):
		errors.append("%s: weapon '%s': area shape must be single, burst, line or cone" % [where, def.name])
	if def.ranged and def.reach < 2:
		errors.append("%s: ranged weapon '%s' needs a range of at least 2" % [where, def.name])
	return def


func copy() -> WeaponDef:
	var twin: WeaponDef = WeaponDef.new()
	twin.id = id
	twin.name = name
	twin.damage_min = damage_min
	twin.damage_max = damage_max
	twin.damage_type = damage_type
	twin.ranged = ranged
	twin.reach = reach
	twin.ammo = ammo
	twin.attacks = attacks
	twin.armor_mode = armor_mode
	twin.sweep = sweep
	twin.cleave = cleave
	twin.charge = charge
	twin.siege = siege
	twin.works_in_water = works_in_water
	twin.drain = drain
	twin.throws = throws
	twin.shot = shot
	twin.splash = splash
	twin.area = area
	twin.area_size = area_size
	twin.effects = effects.duplicate()
	twin.magic = magic
	return twin


## Average damage of one strike before armour.
func average_damage() -> float:
	return (damage_min + damage_max) * 0.5


## Its properties in a few words, for the stats window: "long, + strength, 30% poisoned" (the damage type
## is shown apart).
func describe() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if ranged:
		parts.append(Lang.t("half damage past %d") % floori(reach * 0.5))
	else:
		if reach > 1:
			parts.append("long")
		parts.append(Lang.t("+ strength"))
	if ammo > 0:
		parts.append(Lang.t("%d shots") % ammo)
	if attacks > 1:
		parts.append(Lang.t("%d attacks") % attacks)
	if armor_mode == PIERCING:
		parts.append(Lang.t("armour piercing"))
	elif armor_mode == NEGATING:
		parts.append(Lang.t("ignores armour"))
	if sweep:
		parts.append("sweep")
	if cleave:
		parts.append("cleave")
	if charge > 0:
		parts.append(Lang.t("charge +%d") % charge)
	if siege > 0:
		parts.append(Lang.t("siege +%d") % siege)
	if drain:
		parts.append(Lang.t("drains life"))
	if area != SINGLE:
		parts.append("%s %d" % [area, area_size])
	for on_hit: OnHit in effects:
		parts.append(("%d%% %s" % [on_hit.chance, on_hit.effect]) if on_hit.chance < 100 else on_hit.effect)
	return ", ".join(parts)
