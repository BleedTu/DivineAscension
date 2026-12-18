class_name Wounds
extends RefCounted
## Wounds: flaws ([TraitDef] with wound true) a unit may keep from a battle. A heavy blow (one taking at least
## [member ContentDB.wound_threshold] percent of the unit's most hit points, or an exploding roll) wounds a unit
## that survives the battle with [member ContentDB.wound_chance] percent, at most one new wound a battle. Which
## wound is drawn by weight among those that fit the blow's damage type and the unit does not have yet. A wound
## with rest months heals by itself as they pass; the others last until a ritual (healing with cures "all") or
## an item treats them. Ethereal and immortal beings are never wounded.


## The wound [param def] keeps from heavy blows of damage types [param blows] (in order), or "" for none.
static func roll(content: ContentDB, rng: GameRng, def: UnitDef, blows: PackedStringArray) -> String:
	if blows.is_empty() or def.immortal or def.has_rule(TraitDef.ETHEREAL) or content.wound_ids.is_empty():
		return ""
	for type_id: String in blows:
		if rng.range_int(1, 100) > content.wound_chance:
			continue
		var picked: String = _pick(content, rng, def, type_id)
		if not picked.is_empty():
			return picked
	return ""


## A wound by weight among those that come from [param type_id] and [param def] does not have.
static func _pick(content: ContentDB, rng: GameRng, def: UnitDef, type_id: String) -> String:
	var fitting: Array[TraitDef] = []
	var total: int = 0
	for wound_id: String in content.wound_ids:
		var wound: TraitDef = content.get_trait(wound_id)
		if wound.weight <= 0 or def.traits.has(wound_id):
			continue
		if not wound.from_types.is_empty() and not wound.from_types.has(type_id):
			continue
		fitting.append(wound)
		total += wound.weight
	if total == 0:
		return ""
	var roll_at: int = rng.range_int(1, total)
	for wound: TraitDef in fitting:
		roll_at -= wound.weight
		if roll_at <= 0:
			return wound.id
	return ""


## Gives the wounds of a battle ([member Battle.Report.wounds]: {unit, trait}) to the units in the game's armies.
static func apply(content: ContentDB, state: GameState, wounds: Array[Dictionary]) -> void:
	if wounds.is_empty():
		return
	var wanted: Dictionary[int, String] = {}
	for entry: Dictionary in wounds:
		wanted[DictRead.get_int(entry, "unit")] = DictRead.get_string(entry, "trait")
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		for unit: UnitState in army.units:
			if wanted.has(unit.id):
				var wound: TraitDef = content.get_trait(wanted[unit.id])
				if wound != null:
					Traits.grant_unit(content, army, unit, wound.id, wound.rest if wound.rest > 0 else Traits.FOREVER)


## Takes from every unit of [param army] its wounds that [param cures] treats ("rest": those that heal with rest,
## "all": every wound). Returns how many were treated.
static func treat(content: ContentDB, army: ArmyState, cures: String) -> int:
	if cures.is_empty():
		return 0
	var treated: int = 0
	var before: Dictionary[int, int] = Traits.max_hp_of(content, army)
	for unit: UnitState in army.units:
		for trait_id: String in unit.traits.keys():
			var wound: TraitDef = content.get_trait(trait_id)
			if wound != null and wound.wound and (cures == "all" or wound.rest > 0):
				unit.traits.erase(trait_id)
				treated += 1
	if treated > 0:
		Traits.fit_hp(content, army, before)
	return treated


## How many units of [param army] have wounds, and how many have each wound (trait id -> units), for summaries.
static func count(army: ArmyState, content: ContentDB) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for unit: UnitState in army.units:
		for trait_id: String in unit.traits:
			var wound: TraitDef = content.get_trait(trait_id)
			if wound != null and wound.wound:
				counts[trait_id] = (counts[trait_id] if counts.has(trait_id) else 0) + 1
	return counts


## How many units of [param army] have at least one wound; [param lasting]: only wounds that do not heal by rest.
static func wounded_units(army: ArmyState, content: ContentDB, lasting: bool = false) -> Array[UnitState]:
	var found: Array[UnitState] = []
	for unit: UnitState in army.units:
		for trait_id: String in unit.traits:
			var wound: TraitDef = content.get_trait(trait_id)
			if wound != null and wound.wound and (not lasting or wound.rest == 0):
				found.append(unit)
				break
	return found
