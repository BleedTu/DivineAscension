class_name UnitDef
extends RefCounted
## One unit or commander type from data/units.json. Its weapons come from data/weapons.json by id (or are
## written into the unit), and it may resist damage types ("resist", in percent; negative for a weakness).

const FRONT: String = "front"
const MID: String = "mid"
const BACK: String = "back"
## Deployment order on the battlefield, from the edge of the field toward the enemy.
const RANKS: PackedStringArray = ["back", "mid", "front"]
## Morale at or above this never breaks (mindless beings).
const FEARLESS: int = 99
## Battlefield footprints: 1 = one square, 2 = a large being on 2x2 squares, 3 = a huge being on 3x3, 4 = an
## enormous one on 4x4.
const MAX_SIZE: int = 4
## Leadership of a commander whose data gives none.
const DEFAULT_LEADERSHIP: int = 40
## What the id of a kind ends in when one of it became a commander ([method as_commander]).
const RISEN: String = "+commander"

var id: String = ""
var name: String = ""
## Commanders lead armies; only they move on the map.
var commander: bool = false
## Leadership points a commander has (0 for troops): an army's troops may take up as many command points as its
## commanders' leadership together ([Leadership]). Commanders without a value get [constant DEFAULT_LEADERSHIP].
var leadership: int = 0
## Command points one of these takes up in an army (commanders take none).
var command_points: int = 1
## How much a commander's word counts in battle (0 for troops; 1 for commanders without a value): an army's
## morale rests on its highest-ranked commander still fighting, and the side's highest-ranked other commander
## helps every army ([method Battle.break_point]). A faction's hero always has [constant ContentDB.HERO_COMMAND_RANK].
var command_rank: int = 0
## A builder ([Builders]): leads a crew of workmen, no troops.
var builder: bool = false
## How many people of the region each of them is when recruited or dismissed ([Population]): a builder counts with the crew.
var people: int = 1
## A ship ([Ships]): how many places it has for others, one for each square they cover; 0 for everyone else. And the kind of site it
## leaves on the sea floor when it sinks: biome id -> site id, "other" for all other biomes; empty for none.
var carries: int = 0
var wreck: Dictionary[String, String] = {}
## A ship of a cult: so many captives can be held on it besides those its soldiers drag along ([Cult]).
var holds: int = 0
## This commander can cast rituals.
var caster: bool = false
## Never dies: battle damage, burning and world events leave it at 1 hit point at worst.
var immortal: bool = false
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
## Promotion by experience ([Training]): on reaching level [member promotes_at] (an experience level id) the unit
## becomes one of these kinds at random, free; empty for none.
var promotes_into: PackedStringArray = PackedStringArray()
var promotes_at: String = ""
var hp: int = 1
var attack: int = 10
var defense: int = 10
var strength: int = 0
var armor: int = 0
var morale: int = 0
var magic_resistance: int = 0
## Action points per month.
var move: int = 3
var weapons: Array[WeaponDef] = []
## Resistance to each damage type in percent (missing = 0; 100 = immune; -100 = takes double).
var resist: Dictionary[String, int] = {}
## Battle spells it knows (data/spells.json), in order.
var spells: Array[SpellDef] = []
## How many known spells it can carry into battle; the player chooses which ([member UnitState.spells]).
var spell_slots: int = 0
## Price of one recruited group, by resource id.
var cost: Dictionary[String, int] = {}
## Units in one recruited group.
var recruit_count: int = 1
var tags: PackedStringArray = PackedStringArray()
## Its traits (data/traits.json ids): those it has by nature, and in a def made by [method with_traits] the ones
## added. Their stats, resistances, weapons and spells are already counted in this def.
var traits: PackedStringArray = PackedStringArray()
## The trait rules it has ([constant TraitDef.RULES]), rule -> value.
var rules: Dictionary[String, int] = {}
## Action points a step on these terrains (terrain id -> cost), from its traits.
var terrain_cost: Dictionary[String, int] = {}
## Its race ([RaceDef]); "" when its tags tell it. And how many items of a kind it can wear other than its race (slot -> how many).
var race: String = ""
var slots: Dictionary[String, int] = {}
## Lore shown in the unit's stats window; "" until written.
var description: String = ""


## Reads a unit. Weapons named by id (or by {"id": ..., changes}) are taken from [param weapon_list].
static func from_dict(data: Dictionary, errors: PackedStringArray, weapon_list: Dictionary[String, WeaponDef] = {},
		spell_list: Dictionary[String, SpellDef] = {}) -> UnitDef:
	var def: UnitDef = UnitDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.race = DictRead.get_string(data, "race")
	def.slots = RaceDef.read_slots(DictRead.get_dict(data, "slots"), "unit '%s'" % def.id, errors)
	def.commander = DictRead.get_bool(data, "commander", false)
	def.caster = DictRead.get_bool(data, "caster", false)
	def.builder = DictRead.get_bool(data, "builder", false)
	def.people = maxi(DictRead.get_int(data, "people", 1), 1)
	def.leadership = DictRead.get_int(data, "leadership", DEFAULT_LEADERSHIP if def.commander else 0)
	def.command_points = DictRead.get_int(data, "command_points", 1)
	def.command_rank = DictRead.get_int(data, "command_rank", 1 if def.commander else 0)
	def.immortal = DictRead.get_bool(data, "immortal", false)
	def.carries = maxi(DictRead.get_int(data, "carries"), 0)
	def.holds = maxi(DictRead.get_int(data, "holds"), 0)
	var wrecks: Dictionary = DictRead.get_dict(data, "wreck")
	for biome_id: Variant in wrecks:
		def.wreck[str(biome_id)] = DictRead.get_string(wrecks, str(biome_id))
	if not def.wreck.is_empty() and not def.wreck.has("other"):
		errors.append("unit '%s': wreck needs a site for \"other\" biomes" % def.id)
	def.symbol = DictRead.get_string(data, "symbol", "?")
	# Commanders stand in the middle of their army unless their own data says otherwise.
	def.rank = DictRead.get_string(data, "rank", MID if def.commander else FRONT)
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
	def.traits = DictRead.get_string_array(data, "traits")
	def.description = DictRead.get_string(data, "description")
	var costs: Dictionary = DictRead.get_dict(data, "cost")
	for key: Variant in costs.keys():
		var resource_id: String = str(key)
		def.cost[resource_id] = DictRead.get_int(costs, resource_id)
	var where: String = "unit '%s'" % def.id
	for entry: Variant in DictRead.get_array(data, "weapons"):
		if entry is String:
			var weapon_id: String = entry
			var listed: WeaponDef = weapon_list[weapon_id] if weapon_list.has(weapon_id) else null
			if listed == null:
				errors.append("%s: unknown weapon '%s'" % [where, entry])
			else:
				def.weapons.append(listed)
		elif entry is Dictionary:
			var fields: Dictionary = entry
			var base_id: String = DictRead.get_string(fields, "id")
			var base: WeaponDef = weapon_list[base_id] if weapon_list.has(base_id) else null
			if fields.has("id") and base == null and not fields.has("damage"):
				errors.append("%s: unknown weapon '%s'" % [where, DictRead.get_string(fields, "id")])
				continue
			def.weapons.append(WeaponDef.from_dict(fields, where, errors, base))
	for spell_id: String in DictRead.get_string_array(data, "spells"):
		if spell_list.has(spell_id):
			def.spells.append(spell_list[spell_id])
		else:
			errors.append("%s: unknown spell '%s'" % [where, spell_id])
	def.spell_slots = clampi(DictRead.get_int(data, "spell_slots", def.spells.size()), 0, def.spells.size())
	var resists: Dictionary = DictRead.get_dict(data, "resist")
	for key: Variant in resists.keys():
		var type_id: String = str(key)
		if not DamageTypes.ALL.has(type_id):
			errors.append("%s: resists unknown damage type '%s'" % [where, type_id])
		def.resist[type_id] = clampi(DictRead.get_int(resists, type_id), DamageTypes.MIN_RESIST, DamageTypes.MAX_RESIST)
	var promotes: Dictionary = DictRead.get_dict(data, "promotes")
	def.promotes_into = DictRead.get_string_array(promotes, "into")
	def.promotes_at = DictRead.get_string(promotes, "at", "veteran")
	if def.id.is_empty():
		errors.append("unit entry without an id")
	if def.hp < 1:
		errors.append("unit '%s': hp must be at least 1" % def.id)
	if def.move < 1:
		errors.append("unit '%s': move must be at least 1" % def.id)
	if def.leadership < 0 or def.command_points < 0 or def.command_rank < 0:
		errors.append("unit '%s': leadership, command_points and command_rank cannot be negative" % def.id)
		def.leadership = maxi(def.leadership, 0)
		def.command_rank = maxi(def.command_rank, 0)
		def.command_points = maxi(def.command_points, 0)
	if def.size < 1 or def.size > MAX_SIZE:
		errors.append("unit '%s': size must be 1, 2, 3 or 4" % def.id)
		def.size = clampi(def.size, 1, MAX_SIZE)
	if not RANKS.has(def.rank):
		errors.append("unit '%s': rank must be front, mid or back" % def.id)
	if def.weapons.is_empty():
		errors.append("unit '%s': needs at least one weapon" % def.id)
	if def.builder and (not def.commander or def.leadership != 0):
		errors.append("unit '%s': a builder is a commander with leadership 0" % def.id)
	if def.recruit_count < 1:
		errors.append("unit '%s': recruit_count must be at least 1" % def.id)
	return def


## A copy with [param bonus] (stat name -> change, see [constant ItemDef.STATS]) added: what a commander wearing
## items fights as, [param more_resist] (damage type -> percent) added to what it resists. Returns this def itself when there is no bonus.
func boosted(bonus: Dictionary[String, int], more_resist: Dictionary[String, int] = {}) -> UnitDef:
	if bonus.is_empty() and more_resist.is_empty():
		return self
	var copy: UnitDef = _copy()
	copy.attack = attack + (bonus["attack"] if bonus.has("attack") else 0)
	copy.defense = defense + (bonus["defense"] if bonus.has("defense") else 0)
	copy.strength = strength + (bonus["strength"] if bonus.has("strength") else 0)
	copy.armor = armor + (bonus["armor"] if bonus.has("armor") else 0)
	copy.morale = morale + (bonus["morale"] if bonus.has("morale") else 0)
	copy.magic_resistance = magic_resistance + (bonus["magic_resistance"] if bonus.has("magic_resistance") else 0)
	for type_id: String in more_resist:
		copy.resist[type_id] = clampi(resist_to(type_id) + more_resist[type_id], DamageTypes.MIN_RESIST, DamageTypes.MAX_RESIST)
	return copy


## A copy raised by an experience level ([Experience]): [param percent] percent more hit points, attack, defense
## and strength (at least 1 each, for those above 0), and [param more_morale] morale (never to fearless).
func raised(percent: int, more_morale: int) -> UnitDef:
	var copy: UnitDef = _copy()
	copy.hp = hp + _share(hp, percent)
	copy.attack = attack + _share(attack, percent)
	copy.defense = defense + _share(defense, percent)
	copy.strength = strength + _share(strength, percent)
	if morale < FEARLESS:
		copy.morale = mini(morale + more_morale, FEARLESS - 1)
	return copy


static func _share(value: int, percent: int) -> int:
	if value <= 0 or percent <= 0:
		return 0
	return maxi(roundi(value * percent / 100.0), 1)


## A copy with [param added] traits (those it already has are skipped): what a unit with traits from items,
## rituals or its army fights as. Returns this def itself when nothing is added.
func with_traits(added: Array[TraitDef], weapon_list: Dictionary[String, WeaponDef],
		spell_list: Dictionary[String, SpellDef]) -> UnitDef:
	var fresh: Array[TraitDef] = []
	for trait_def: TraitDef in added:
		if not traits.has(trait_def.id) and not fresh.has(trait_def):
			fresh.append(trait_def)
	if fresh.is_empty():
		return self
	var copy: UnitDef = _copy()
	for trait_def: TraitDef in fresh:
		copy.add_trait(trait_def, weapon_list, spell_list)
	return copy


## Gives this def [param trait_def]: its stats, resistances, rules, terrain costs, weapons and spells. Changes this
## def: use it on a fresh def or a copy ([method with_traits]).
func add_trait(trait_def: TraitDef, weapon_list: Dictionary[String, WeaponDef], spell_list: Dictionary[String, SpellDef]) -> void:
	_power = -1.0
	_armed = false
	if not traits.has(trait_def.id):
		traits.append(trait_def.id)
	for stat: String in trait_def.stats:
		var change: int = trait_def.stats[stat]
		match stat:
			"hp": hp = maxi(hp + change, 1)
			"attack": attack += change
			"defense": defense += change
			"strength": strength += change
			"armor": armor = maxi(armor + change, 0)
			"morale": morale += change
			"magic_resistance": magic_resistance += change
			"move": move = maxi(move + change, 1)
			"battle_move": battle_move = maxi(battle_move + change, 1)
	for type_id: String in trait_def.resist:
		resist[type_id] = clampi(resist_to(type_id) + trait_def.resist[type_id], DamageTypes.MIN_RESIST, DamageTypes.MAX_RESIST)
	for rule_id: String in trait_def.rules:
		rules[rule_id] = maxi(rules[rule_id] if rules.has(rule_id) else 0, trait_def.rules[rule_id])
	if rules.has(TraitDef.FEARLESS):
		morale = FEARLESS
	for terrain_id: String in trait_def.terrain_cost:
		var step: int = trait_def.terrain_cost[terrain_id]
		terrain_cost[terrain_id] = mini(terrain_cost[terrain_id], step) if terrain_cost.has(terrain_id) else step
	for weapon_id: String in trait_def.weapons:
		if weapon_list.has(weapon_id):
			weapons.append(weapon_list[weapon_id])
	var slots_full: bool = spell_slots >= spells.size()
	var extra_slots: int = trait_def.stats["spell_slots"] if trait_def.stats.has("spell_slots") else 0
	for spell_id: String in trait_def.spells:
		if spell_list.has(spell_id) and known_spell(spell_id) == null:
			# A slot that comes with the spell is for that spell.
			if extra_slots > 0:
				spells.push_front(spell_list[spell_id])
			else:
				spells.append(spell_list[spell_id])
	spell_slots = clampi(spell_slots + extra_slots + (spells.size() - spell_slots if slots_full else 0), 0, spells.size())


## Whether it has trait rule [param rule_id] ([constant TraitDef.RULES]).
func has_rule(rule_id: String) -> bool:
	return rules.has(rule_id) and rules[rule_id] > 0


## The value of trait rule [param rule] (0 when it does not have it).
func rule(rule_id: String) -> int:
	return rules[rule_id] if rules.has(rule_id) else 0


## This kind of unit as a being like [param own] looks and fights when it takes its shape ([member SpellDef.mimic]).
func shape_for(own: UnitDef) -> UnitDef:
	var copy: UnitDef = _copy()
	copy.hp = own.hp
	copy.size = own.size
	copy.rank = own.rank
	copy.commander = false
	copy.command_rank = 0
	copy.immortal = false
	for rule_id: String in own.rules:
		copy.rules[rule_id] = own.rules[rule_id]
	copy.prepare()
	return copy


## What a unit of this kind is once it became a commander ([member ItemDef.makes_commander]): it fights as before, but leads as many troops
## as any commander and stands where commanders do.
func as_commander() -> UnitDef:
	var copy: UnitDef = _copy()
	copy.id = id + RISEN
	copy.name = Lang.t("%s, commander") % name
	copy.commander = true
	copy.leadership = DEFAULT_LEADERSHIP
	copy.command_rank = maxi(command_rank, 1)
	copy.rank = MID
	copy.race = race
	copy.slots = slots
	copy.prepare()
	return copy


func _copy() -> UnitDef:
	var copy: UnitDef = UnitDef.new()
	copy.id = id
	copy.name = name
	copy.commander = commander
	copy.builder = builder
	copy.people = people
	copy.leadership = leadership
	copy.command_points = command_points
	copy.command_rank = command_rank
	copy.caster = caster
	copy.immortal = immortal
	copy.carries = carries
	copy.holds = holds
	copy.wreck = wreck
	copy.symbol = symbol
	copy.rank = rank
	copy.battle_move = battle_move
	copy.size = size
	copy.draw_size = draw_size
	copy.secret = secret
	copy.hp = hp
	copy.move = move
	copy.spell_slots = spell_slots
	copy.description = description
	copy.cost = cost
	copy.recruit_count = recruit_count
	copy.tags = tags
	copy.attack = attack
	copy.defense = defense
	copy.strength = strength
	copy.armor = armor
	copy.morale = morale
	copy.magic_resistance = magic_resistance
	copy.weapons = weapons.duplicate()
	copy.resist = resist.duplicate()
	copy.spells = spells.duplicate()
	copy.traits = traits.duplicate()
	copy.rules = rules.duplicate()
	copy.terrain_cost = terrain_cost.duplicate()
	return copy


## The first ranged weapon, or null.
func ranged_weapon() -> WeaponDef:
	for weapon: WeaponDef in weapons:
		if weapon.ranged:
			return weapon
	return null


## Every ranged weapon, in order.
func ranged_weapons() -> Array[WeaponDef]:
	var found: Array[WeaponDef] = []
	for weapon: WeaponDef in weapons:
		if weapon.ranged:
			found.append(weapon)
	return found


## The first melee weapon; a unit with only ranged weapons fights in melee with its first one.
func melee_weapon() -> WeaponDef:
	for weapon: WeaponDef in weapons:
		if not weapon.ranged:
			return weapon
	return weapons[0] if not weapons.is_empty() else null


## Every melee weapon, in order (all of them strike each round in melee); a unit with only ranged weapons
## fights in melee with its first one. Do not change the list: it is worked out once.
func melee_weapons() -> Array[WeaponDef]:
	_arm()
	return _melee


## How far its melee weapons reach (2 with a long weapon).
func melee_reach() -> int:
	_arm()
	return _melee_reach


## How far [method melee_weapons] reach (the ranged weapon of a unit with nothing else included).
func strikes_to() -> int:
	_arm()
	return _strikes_to


## Whether it has a ranged weapon.
func shoots() -> bool:
	_arm()
	return _shoots


# What battles ask for all the time, worked out once ([method add_trait] starts it over).
var _armed: bool = false
var _melee: Array[WeaponDef] = []
var _melee_reach: int = 1
var _strikes_to: int = 1
var _shoots: bool = false


## Works out everything this def remembers, so battles side by side only read it ([ParallelBattles]).
func prepare() -> void:
	_arm()
	power()


func _arm() -> void:
	if _armed:
		return
	_melee = []
	_melee_reach = 1
	_strikes_to = 1
	_shoots = false
	for weapon: WeaponDef in weapons:
		if weapon.ranged:
			_shoots = true
		else:
			_melee.append(weapon)
			_melee_reach = maxi(_melee_reach, weapon.reach)
	if _melee.is_empty() and not weapons.is_empty():
		_melee.append(weapons[0])
	for weapon: WeaponDef in _melee:
		_strikes_to = maxi(_strikes_to, weapon.reach)
	_armed = true


## The known spell [param spell_id], or null.
func known_spell(spell_id: String) -> SpellDef:
	for spell: SpellDef in spells:
		if spell.id == spell_id:
			return spell
	return null


## Its resistance to [param type_id] in percent.
func resist_to(type_id: String) -> int:
	return resist[type_id] if resist.has(type_id) else 0


## A rough fighting value for one unit at full health, used by the AI to compare armies. Worked out once: a def
## does not change after loading ([method add_trait] starts it over).
func power() -> float:
	if _power < 0.0:
		_power = _worked_out_power()
	return _power


var _power: float = -1.0


func _worked_out_power() -> float:
	var damage: float = 0.0
	for weapon: WeaponDef in melee_weapons():
		damage += _weapon_value(weapon) + strength * weapon.attacks
	for weapon: WeaponDef in ranged_weapons():
		damage = maxf(damage, _weapon_value(weapon))
	var skill: float = 1.0 + (attack + defense - 20) * 0.05
	var resisted: float = 0.0
	for type_id: String in resist:
		resisted += resist[type_id]
	var toughness: float = 1.0 + armor * 0.15 + clampf(resisted / DamageTypes.ALL.size() / 100.0, -0.3, 0.5)
	for index: int in mini(spell_slots, spells.size()):
		damage += spells[index].power()
	# What its trait rules are worth: blows that pass through, healing every round, flying over the lines.
	if has_rule(TraitDef.ETHEREAL):
		toughness *= 1.6
	if has_rule(TraitDef.REGENERATE):
		toughness *= 1.0 + minf(rule(TraitDef.REGENERATE) * 4.0 / hp, 1.0)
	if has_rule(TraitDef.FLYING):
		skill *= 1.1
	return maxf(hp * toughness * maxf(damage, 1.0) * skill, 1.0)


static func _weapon_value(weapon: WeaponDef) -> float:
	var value: float = weapon.average_damage() * weapon.attacks
	if weapon.armor_mode != WeaponDef.NORMAL:
		value *= 1.2
	if weapon.area != WeaponDef.SINGLE or weapon.cleave:
		value *= 1.0 + 0.4 * maxi(weapon.area_size, 1)
	value *= 1.0 + 0.1 * weapon.effects.size()
	return value
