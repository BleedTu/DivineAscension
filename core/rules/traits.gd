class_name Traits
extends RefCounted
## Traits ([TraitDef]) at work: what a unit fights as with every trait it has, the traits units and armies hold
## for a time, and how an army's traits change where it can go.
##
## A unit has: the traits of its kind (counted in its [UnitDef] when content loads), those of the items it wears,
## its own ([member UnitState.traits]) and its army's ([member ArmyState.traits]). Own and army traits last a
## number of months, or for good ([constant FOREVER]); they count down when the month ends.

const FOREVER: int = 0


## What [param unit] fights as: its kind, plus the bonuses and traits of what it wears, its own traits and its
## army's, less the wounds what it wears treats ([member ItemDef.treats]). The def itself when nothing is added. Not [param geared]:
## as if it wore nothing (what others see of it, [Onlook]).
static func fighting_def(content: ContentDB, army: ArmyState, unit: UnitState, geared: bool = true) -> UnitDef:
	var base: UnitDef = content.get_unit(unit.def_id)
	if base == null or (unit.xp <= 0 and unit.traits.is_empty() and (army == null or (army.items.is_empty() and army.traits.is_empty()))):
		return base
	var plain: bool = unit.traits.is_empty() and (army == null or army.traits.is_empty())
	if plain and geared and army != null:
		for item: ItemState in army.items:
			if item.bearer == unit.id:
				plain = false
				break
	if plain:
		return Experience.at_level(content, base, Experience.level_at(content, base, unit.xp))
	var bonus: Dictionary[String, int] = {}
	var resist: Dictionary[String, int] = {}
	var added: Array[TraitDef] = []
	var treated: PackedStringArray = PackedStringArray()
	if army != null:
		for item: ItemState in army.items:
			if item.bearer != unit.id or not geared:
				continue
			var item_def: ItemDef = content.get_item(item.def_id)
			if item_def == null:
				continue
			for stat: String in item_def.bonus:
				bonus[stat] = (bonus[stat] if bonus.has(stat) else 0) + item_def.bonus[stat]
			for type_id: String in item_def.resist:
				resist[type_id] = (resist[type_id] if resist.has(type_id) else 0) + item_def.resist[type_id]
			added.append_array(content.traits_of(item_def.traits))
			treated.append_array(item_def.treats)
		for shared: TraitDef in content.traits_of(PackedStringArray(army.traits.keys())):
			if shared.suits(base):
				added.append(shared)
	for trait_id: String in unit.traits:
		var own: TraitDef = content.get_trait(trait_id)
		if own != null and not treated.has(trait_id):
			added.append(own)
	var fights_as: UnitDef = base.boosted(bonus, resist).with_traits(added, content.weapons, content.spells)
	return Experience.at_level(content, fights_as, Experience.level_at(content, base, unit.xp))


## Whether [param unit] has rule [param rule_id] from a trait of its own.
static func unit_has(content: ContentDB, unit: UnitState, rule_id: String) -> bool:
	for trait_id: String in unit.traits:
		var own: TraitDef = content.get_trait(trait_id)
		if own != null and own.rules.has(rule_id):
			return true
	return false


## Gives [param trait_id] to every unit of [param army] for [param months] months ([constant FOREVER]: for good).
## Having it already, the longer time counts. Units gaining hit points gain them at once.
static func grant_army(content: ContentDB, army: ArmyState, trait_id: String, months: int) -> void:
	var before: Dictionary[int, int] = max_hp_of(content, army)
	army.traits[trait_id] = _longer(army.traits, trait_id, months)
	fit_hp(content, army, before)


## Armies that end the month at a site of theirs whose trait gives one to them ([member SiteTraitDef.grants]) get it.
static func grant_at_sites(content: ContentDB, state: GameState) -> void:
	var granting: PackedStringArray = content.sites_that(func(kind: SiteDef) -> bool:
		return content.traits_of_site(kind.id).any(func(site_trait: SiteTraitDef) -> bool: return not site_trait.grants.is_empty()))
	for site: SiteState in state.sites_of_kinds(granting):
		if site.owner < 0:
			continue
		for site_trait: SiteTraitDef in content.traits_of_site(site.def_id):
			if site_trait.grants.is_empty():
				continue
			for army: ArmyState in state.armies_at(site.pos):
				if army.owner == site.owner:
					grant_army(content, army, site_trait.grants, site_trait.grant_months)


## Gives [param trait_id] to [param unit] of [param army], as [method grant_army] does for a whole army.
static func grant_unit(content: ContentDB, army: ArmyState, unit: UnitState, trait_id: String, months: int) -> void:
	var before: Dictionary[int, int] = max_hp_of(content, army)
	unit.traits[trait_id] = _longer(unit.traits, trait_id, months)
	fit_hp(content, army, before)


## Takes [param trait_id] from [param army] (and its units' own); their hit points shrink to fit.
static func remove(content: ContentDB, army: ArmyState, trait_id: String) -> void:
	var before: Dictionary[int, int] = max_hp_of(content, army)
	army.traits.erase(trait_id)
	for unit: UnitState in army.units:
		unit.traits.erase(trait_id)
	fit_hp(content, army, before)


## The end of a month: traits held for a time count down, and those whose time is up are gone (one
## [constant GameEvent.TRAIT_ENDED] each). An army left on ground it can no longer stand on (over the sea when
## its flight ends) comes down on the nearest open ground; the event says where ("to").
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in Crew.sift(state.all_armies(), _find_timed):
		var before: Dictionary[int, int] = max_hp_of(content, army)
		var ended: bool = false
		for trait_id: String in _count_down(army.traits):
			events.append(GameEvent.make(GameEvent.TRAIT_ENDED, {"army": army.id, "owner": army.owner, "trait": trait_id, "unit": -1}))
			ended = true
		for unit: UnitState in army.units:
			for trait_id: String in _count_down(unit.traits):
				events.append(GameEvent.make(GameEvent.TRAIT_ENDED, {"army": army.id, "owner": army.owner, "trait": trait_id,
					"unit": unit.id}))
				ended = true
		if ended:
			fit_hp(content, army, before)
			_come_down(content, state, army, events)
	return events


## Adds to [param found] those of [param armies] that count something down ([method _timed]).
static func _find_timed(armies: Array[ArmyState], found: Array[ArmyState]) -> void:
	for army: ArmyState in armies:
		if not army.traits.is_empty():
			if _timed(army):
				found.append(army)
			continue
		if army.asleep():
			continue
		for unit: UnitState in army.units:
			if not unit.traits.is_empty():
				if _timed(army):
					found.append(army)
				break


## Whether [param army] or one of its units holds a trait for a time (that counts down).
static func _timed(army: ArmyState) -> bool:
	for months: int in army.traits.values():
		if months != FOREVER:
			return true
	if army.asleep():
		return false
	for unit: UnitState in army.units:
		if unit.traits.is_empty():
			continue
		for months: int in unit.traits.values():
			if months != FOREVER:
				return true
	return false


## Puts [param army] on the nearest open ground when it stands where it can no longer go.
static func _come_down(content: ContentDB, state: GameState, army: ArmyState, events: Array[GameEvent]) -> void:
	var terrain: TerrainDef = content.get_terrain(state.worlds[army.pos.world].terrain_at(army.pos.cell))
	var costs: Dictionary[String, int] = move_costs(content, army)
	var allowed: bool = terrain == null or (costs[terrain.id] >= 0 if costs.has(terrain.id) else terrain.passable)
	if allowed:
		return
	var cell: Vector2i = CastRitualCommand.landing(content, state, army, army.pos.world)
	if cell.x < 0:
		return
	army.pos = WorldPos.at(army.pos.world, cell)
	army.attack_target = null
	events[events.size() - 1].data["to"] = army.pos.to_dict()


## Action points a step for [param army] on each terrain (terrain id -> cost, -1: it cannot go there), when its
## traits change any; empty when every terrain costs what it says. A cost is the highest of its units' (the
## slowest decides), and the army crosses impassable terrain only when every unit can.
static func move_costs(content: ContentDB, army: ArmyState) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = {}
	var defs: Array[UnitDef] = []
	var changed: bool = false
	if army.asleep() and army.items.is_empty() and army.traits.is_empty():
		for squad: ArmyState.Squad in army.squads():
			var its: UnitDef = content.get_unit(squad.def_id)
			if its != null and not defs.has(its):
				defs.append(its)
	else:
		var bearers: Dictionary[int, bool] = {}
		for item: ItemState in army.items:
			bearers[item.bearer] = true
		var seen: Dictionary[String, bool] = {}
		for unit: UnitState in army.units:
			# Ordinary units walk as their kind does, however much they have seen ([method UnitDef.raised]).
			var plain: bool = unit.traits.is_empty() and army.traits.is_empty() and not bearers.has(unit.id)
			if plain and seen.has(unit.def_id):
				continue
			var def: UnitDef = content.get_unit(unit.def_id) if plain else fighting_def(content, army, unit)
			if plain:
				seen[unit.def_id] = true
			if def != null and not defs.has(def):
				defs.append(def)
	if defs.any(func(def: UnitDef) -> bool: return def.carries > 0):
		# They sail: only the water, whoever is aboard ([Ships]).
		for terrain_id: String in content.terrain_order:
			costs[terrain_id] = content.terrain[terrain_id].move_cost if Ships.is_water(content.terrain[terrain_id]) else -1
		return costs
	for def: UnitDef in defs:
		changed = changed or not def.terrain_cost.is_empty() or def.has_rule(TraitDef.FLYING) or def.has_rule(TraitDef.SWIMMING)
	if not changed or defs.is_empty():
		return costs
	for terrain_id: String in content.terrain_order:
		var terrain: TerrainDef = content.terrain[terrain_id]
		var worst: int = 0
		for def: UnitDef in defs:
			var step: int = step_cost(def, terrain)
			if step < 0:
				worst = -1
				break
			worst = maxi(worst, step)
		costs[terrain_id] = worst
	return costs


## [method move_costs] for finding a way: ground that costs more than all the points [param army] has in a month counts
## as closed too (-1), for it could never take that step. Terrain that is not listed costs what it says.
static func walk_costs(content: ContentDB, army: ArmyState) -> Dictionary[String, int]:
	var key: String = _kinds_of(army)
	if key.is_empty():
		return _walk_costs(content, army)
	# Ordinary soldiers of the same kinds always walk alike.
	if not content.walks.has(key):
		var walk: Walk = Walk.new()
		walk.costs = _walk_costs(content, army)
		content.walks[key] = walk
	var known: Walk = content.walks[key]
	return known.costs.duplicate()


## What an army of certain kinds of soldiers pays for each step ([member ContentDB.walks]).
class Walk:
	var costs: Dictionary[String, int] = {}
	## The same for every terrain ([method Bands._costs]); empty until asked for.
	var every: Dictionary[String, int] = {}


## The kinds of soldiers in [param army] as one text, when nothing but their kinds decides how it walks; "" when something else does.
static func _kinds_of(army: ArmyState) -> String:
	if army.is_empty() or not army.items.is_empty() or not army.traits.is_empty():
		return ""
	var kinds: PackedStringArray = PackedStringArray()
	if army.asleep():
		for squad: ArmyState.Squad in army.squads():
			if not kinds.has(squad.def_id):
				kinds.append(squad.def_id)
		kinds.sort()
		return ",".join(kinds)
	var seen: String = ""
	for unit: UnitState in army.units:
		if not unit.traits.is_empty():
			return ""
		if unit.def_id != seen:
			seen = unit.def_id
			if not kinds.has(seen):
				kinds.append(seen)
	kinds.sort()
	return ",".join(kinds)


static func _walk_costs(content: ContentDB, army: ArmyState) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = move_costs(content, army)
	var most: int = army.max_ap(content)
	for terrain_id: String in content.terrain_order:
		var terrain: TerrainDef = content.terrain[terrain_id]
		if (costs[terrain_id] if costs.has(terrain_id) else terrain.move_cost) > most:
			costs[terrain_id] = -1
	return costs


## Action points for a unit like [param def] to enter [param terrain]; -1 when it cannot.
static func step_cost(def: UnitDef, terrain: TerrainDef) -> int:
	var crosses: bool = terrain.passable
	for rule_id: String in terrain.crossed_by:
		crosses = crosses or def.has_rule(rule_id)
	if not crosses:
		return -1
	if def.terrain_cost.has(terrain.id):
		return def.terrain_cost[terrain.id]
	return 1 if def.has_rule(TraitDef.FLYING) and not terrain.underwater else terrain.move_cost


## The traits [param army] and [param unit] hold for a time or for good, as trait id -> months left.
static func held(content: ContentDB, army: ArmyState, unit: UnitState) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for trait_id: String in army.traits if army != null else {}:
		if content.get_trait(trait_id) == null or content.get_trait(trait_id).suits(content.get_unit(unit.def_id)):
			found[trait_id] = army.traits[trait_id]
	for trait_id: String in unit.traits:
		found[trait_id] = unit.traits[trait_id]
	return found


static func _longer(held_now: Dictionary[String, int], trait_id: String, months: int) -> int:
	if not held_now.has(trait_id):
		return maxi(months, FOREVER)
	var old: int = held_now[trait_id]
	if old == FOREVER or months <= FOREVER:
		return FOREVER
	return maxi(old, months)


## Counts [param held_now] down a month; returns the traits that ran out (and removes them).
static func _count_down(held_now: Dictionary[String, int]) -> PackedStringArray:
	var ended: PackedStringArray = PackedStringArray()
	var keys: Array[String] = held_now.keys()
	keys.sort()
	for trait_id: String in keys:
		if held_now[trait_id] == FOREVER:
			continue
		held_now[trait_id] -= 1
		if held_now[trait_id] <= 0:
			held_now.erase(trait_id)
			ended.append(trait_id)
	return ended


static func max_hp_of(content: ContentDB, army: ArmyState) -> Dictionary[int, int]:
	var found: Dictionary[int, int] = {}
	for unit: UnitState in army.units:
		var def: UnitDef = fighting_def(content, army, unit)
		if def != null:
			found[unit.id] = def.hp
	return found


## Units whose most hit points grew since [param before] gain the difference; none keeps more than its most.
static func fit_hp(content: ContentDB, army: ArmyState, before: Dictionary[int, int]) -> void:
	for unit: UnitState in army.units:
		var def: UnitDef = fighting_def(content, army, unit)
		if def == null or not before.has(unit.id):
			continue
		if def.hp > before[unit.id]:
			unit.hp += def.hp - before[unit.id]
		unit.hp = mini(unit.hp, def.hp)
