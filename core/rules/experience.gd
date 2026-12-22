class_name Experience
extends RefCounted
## Experience and levels. Every unit gains experience in battle ([member Battle.Report.experience]): a little for
## surviving it, for each enemy it killed and for the harm it dealt. Its level comes from its experience
## ([member UnitState.xp]) and the levels in data/rules.json; stronger units need more for each level, by their
## power, and commanders more still ([method factor]), so levels take time for every unit. Each level adds a
## share to hit points, attack, defense and strength, and morale ([method at_level]).


## How many times the levels' experience [param def] (a unit's own kind, not what it wears) needs: its power
## over the reference power, to the exponent, at least 1; times the commander factor for commanders.
static func factor(content: ContentDB, def: UnitDef) -> float:
	if content.xp_factors.has(def.id):
		return content.xp_factors[def.id]
	var strength: float = maxf(pow(def.power() / content.xp_power_reference, content.xp_power_exponent), 1.0)
	var found: float = strength * (content.xp_commander if def.commander else 1.0)
	content.xp_factors[def.id] = found
	return found


## The experience [param def] needs for level [param level] (1: the first level).
static func needed(content: ContentDB, def: UnitDef, level: int) -> int:
	if level < 1 or level > content.xp_levels.size():
		return 0
	return ceili(content.xp_levels[level - 1].xp * factor(content, def))


## The level (0: none yet) of a unit of kind [param def] with [param xp] experience.
static func level_at(content: ContentDB, def: UnitDef, xp: int) -> int:
	var level: int = 0
	if xp <= 0 or def == null:
		return level
	if not content.xp_needed.has(def.id):
		var all: PackedInt32Array = PackedInt32Array()
		for index: int in content.xp_levels.size():
			all.append(needed(content, def, index + 1))
		content.xp_needed[def.id] = all
	var steps: PackedInt32Array = content.xp_needed[def.id]
	for index: int in steps.size():
		if xp >= steps[index]:
			level = index + 1
	return level


## [param unit]'s level (0: none yet).
static func level_of(content: ContentDB, unit: UnitState) -> int:
	if unit.xp <= 0:
		return 0
	return level_at(content, content.get_unit(unit.def_id), unit.xp)


## The level's data, or null for level 0 or one the rules do not have.
static func level_def(content: ContentDB, level: int) -> ContentDB.ExperienceLevel:
	if level < 1 or level > content.xp_levels.size():
		return null
	return content.xp_levels[level - 1]


## [param def] at [param level]: the level's share more hit points, attack, defense and strength (at least 1
## each), and its morale (never to fearless). The def itself at level 0.
static func at_level(content: ContentDB, def: UnitDef, level: int) -> UnitDef:
	var level_data: ContentDB.ExperienceLevel = level_def(content, level)
	if level_data == null:
		return def
	if content.get_unit(def.id) != def:
		return def.raised(level_data.percent, level_data.morale)
	# A kind of unit as it is, without items or traits: worked out once for each level.
	if not content.xp_raised.has(def.id):
		var all: Array[UnitDef] = []
		for each: ContentDB.ExperienceLevel in content.xp_levels:
			all.append(def.raised(each.percent, each.morale))
		content.xp_raised[def.id] = all
	return content.xp_raised[def.id][level - 1]


## The experience a surviving fighter earned in a battle: [param kills] enemies killed and [param harm] hit
## points of harm dealt to enemies.
static func earned(content: ContentDB, kills: int, harm: int) -> int:
	var from_harm: int = floori(harm / float(content.xp_damage)) if content.xp_damage > 0 else 0
	return content.xp_survive + kills * content.xp_kill + from_harm


## Gives the experience of a battle ([member Battle.Report.experience]: {unit, xp}) to the units in the game's
## armies; a unit that rises a level gains the hit points it adds.
static func apply(content: ContentDB, state: GameState, gains: Array[Dictionary]) -> void:
	if gains.is_empty():
		return
	var gained: Dictionary[int, int] = {}
	for entry: Dictionary in gains:
		gained[DictRead.get_int(entry, "unit")] = DictRead.get_int(entry, "xp")
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		var touched: bool = false
		for unit: UnitState in army.units:
			touched = touched or gained.has(unit.id)
		if not touched:
			continue
		var before: Dictionary[int, int] = Traits.max_hp_of(content, army)
		for unit: UnitState in army.units:
			if gained.has(unit.id):
				unit.xp += gained[unit.id]
		Training.promote(content, state, army)
		Traits.fit_hp(content, army, before)
