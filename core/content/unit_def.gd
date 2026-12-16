class_name UnitDef
extends RefCounted
## One unit or commander type from data/units.json.

## One weapon. Ranged weapons shoot up to [member range] squares; melee weapons strike an adjacent enemy and
## add the user's strength.
class Weapon:
	var name: String = ""
	var damage_min: int = 1
	var damage_max: int = 1
	var ranged: bool = false
	## Squares a ranged weapon reaches ("range" in the data); 1 for melee.
	var reach: int = 1

const FRONT: String = "front"
const MID: String = "mid"
const BACK: String = "back"
## Deployment order on the battlefield, from the edge of the field toward the enemy.
const RANKS: PackedStringArray = ["back", "mid", "front"]
const DEFAULT_RANGE: int = 8
## Morale at or above this never breaks (mindless beings).
const FEARLESS: int = 99
## Battlefield footprints: 1 = one square, 2 = a large being on 2x2 squares, 3 = a huge being on 3x3.
const MAX_SIZE: int = 3

var id: String = ""
var name: String = ""
## Commanders lead armies; only they move on the map.
var commander: bool = false
## This commander can cast rituals.
var caster: bool = false
## Never dies: battle damage, burning and world events leave it at 1 hit point at worst.
var immortal: bool = false
## A tool for testing the game (the Debug Hero): recruitable by human players at any citadel while
## data/rules.json "debug_units" is on, never by the AI.
var debug: bool = false
## Letter shown on the placeholder token until assets/units/<id>.png exists.
var symbol: String = "?"
## Where the unit deploys on the battlefield: front, mid or back.
var rank: String = FRONT
## Squares moved per battle round.
var battle_move: int = 1
## Squares a side it covers on the battlefield (1, 2 or 3): large beings fill more squares and are drawn bigger
## there. On the world map every unit is drawn at the normal size.
var size: int = 1
## The world map token is drawn this many percent of the normal size (100 = normal), to fine-tune art.
var draw_size: int = 100
## A secret (data/secrets.json) the player whose army beats this unit in battle learns; "" for none.
var secret: String = ""
var hp: int = 1
var attack: int = 10
var defense: int = 10
var strength: int = 0
var armor: int = 0
var morale: int = 0
var magic_resistance: int = 0
## Action points per month.
var move: int = 3
var weapons: Array[Weapon] = []
## Price of one recruited group, by resource id.
var cost: Dictionary[String, int] = {}
## Units in one recruited group.
var recruit_count: int = 1
var tags: PackedStringArray = PackedStringArray()
## Lore shown in the unit's stats window; "" until written.
var description: String = ""


static func from_dict(data: Dictionary, errors: PackedStringArray) -> UnitDef:
	var def: UnitDef = UnitDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.commander = DictRead.get_bool(data, "commander", false)
	def.caster = DictRead.get_bool(data, "caster", false)
	def.immortal = DictRead.get_bool(data, "immortal", false)
	def.debug = DictRead.get_bool(data, "debug", false)
	def.symbol = DictRead.get_string(data, "symbol", "?")
	def.rank = DictRead.get_string(data, "rank", FRONT)
	def.hp = DictRead.get_int(data, "hp", 1)
	def.attack = DictRead.get_int(data, "attack", 10)
	def.defense = DictRead.get_int(data, "defense", 10)
	def.strength = DictRead.get_int(data, "strength")
	def.armor = DictRead.get_int(data, "armor")
	def.morale = DictRead.get_int(data, "morale")
	def.magic_resistance = DictRead.get_int(data, "magic_resistance")
	def.move = DictRead.get_int(data, "move", 3)
	def.battle_move = maxi(DictRead.get_int(data, "battle_move", 1), 1)
	def.size = DictRead.get_int(data, "size", 1)
	def.draw_size = clampi(DictRead.get_int(data, "draw_size", 100), 25, 200)
	def.secret = DictRead.get_string(data, "secret")
	def.recruit_count = DictRead.get_int(data, "recruit_count", 1)
	def.tags = DictRead.get_string_array(data, "tags")
	def.description = DictRead.get_string(data, "description")
	var costs: Dictionary = DictRead.get_dict(data, "cost")
	for key: Variant in costs.keys():
		var resource_id: String = str(key)
		def.cost[resource_id] = DictRead.get_int(costs, resource_id)
	for entry: Dictionary in DictRead.get_dict_array(data, "weapons"):
		var weapon: Weapon = Weapon.new()
		weapon.name = DictRead.get_string(entry, "name", "Weapon")
		var damage: Array = DictRead.get_array(entry, "damage")
		weapon.damage_min = roundi(DictRead.to_float(damage[0], 1.0)) if damage.size() > 0 else 1
		weapon.damage_max = roundi(DictRead.to_float(damage[1], 1.0)) if damage.size() > 1 else weapon.damage_min
		weapon.ranged = DictRead.get_bool(entry, "ranged", false)
		weapon.reach = maxi(DictRead.get_int(entry, "range", DEFAULT_RANGE if weapon.ranged else 1), 1)
		if weapon.damage_max < weapon.damage_min:
			errors.append("unit '%s': weapon '%s' has damage max below min" % [def.id, weapon.name])
		def.weapons.append(weapon)
	if def.id.is_empty():
		errors.append("unit entry without an id")
	if def.hp < 1:
		errors.append("unit '%s': hp must be at least 1" % def.id)
	if def.move < 1:
		errors.append("unit '%s': move must be at least 1" % def.id)
	if def.size < 1 or def.size > MAX_SIZE:
		errors.append("unit '%s': size must be 1, 2 or 3" % def.id)
		def.size = clampi(def.size, 1, MAX_SIZE)
	if not RANKS.has(def.rank):
		errors.append("unit '%s': rank must be front, mid or back" % def.id)
	if def.weapons.is_empty():
		errors.append("unit '%s': needs at least one weapon" % def.id)
	if def.recruit_count < 1:
		errors.append("unit '%s': recruit_count must be at least 1" % def.id)
	return def


## A copy with [param bonus] (stat name -> change, see [constant ItemDef.STATS]) added: what a commander wearing
## items fights as. Returns this def itself when there is no bonus.
func boosted(bonus: Dictionary[String, int]) -> UnitDef:
	if bonus.is_empty():
		return self
	var copy: UnitDef = UnitDef.new()
	copy.id = id
	copy.name = name
	copy.commander = commander
	copy.caster = caster
	copy.immortal = immortal
	copy.debug = debug
	copy.symbol = symbol
	copy.rank = rank
	copy.battle_move = battle_move
	copy.size = size
	copy.draw_size = draw_size
	copy.secret = secret
	copy.hp = hp
	copy.move = move
	copy.weapons = weapons
	copy.description = description
	copy.cost = cost
	copy.recruit_count = recruit_count
	copy.tags = tags
	copy.attack = attack + (bonus["attack"] if bonus.has("attack") else 0)
	copy.defense = defense + (bonus["defense"] if bonus.has("defense") else 0)
	copy.strength = strength + (bonus["strength"] if bonus.has("strength") else 0)
	copy.armor = armor + (bonus["armor"] if bonus.has("armor") else 0)
	copy.morale = morale + (bonus["morale"] if bonus.has("morale") else 0)
	copy.magic_resistance = magic_resistance + (bonus["magic_resistance"] if bonus.has("magic_resistance") else 0)
	return copy


## The first ranged weapon, or null.
func ranged_weapon() -> Weapon:
	for weapon: Weapon in weapons:
		if weapon.ranged:
			return weapon
	return null


## The first melee weapon; a unit with only ranged weapons fights in melee with its first one.
func melee_weapon() -> Weapon:
	for weapon: Weapon in weapons:
		if not weapon.ranged:
			return weapon
	return weapons[0] if not weapons.is_empty() else null


## A rough fighting value for one unit at full health, used by the AI to compare armies.
func power() -> float:
	var best: Weapon = ranged_weapon() if ranged_weapon() != null else melee_weapon()
	var damage: float = (best.damage_min + best.damage_max) * 0.5 if best != null else 1.0
	if best != null and not best.ranged:
		damage += strength
	var skill: float = 1.0 + (attack + defense - 20) * 0.05
	return maxf(hp * (1.0 + armor * 0.15) * damage * skill, 1.0)
