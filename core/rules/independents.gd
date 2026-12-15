class_name Independents
extends RefCounted
## Neutral forces: spawning the groups that guard sites, and growing lairs each month.
## Neutral armies belong to [constant GameState.NEUTRAL], need no commander and never move.


## Creates a neutral army of [param group_id] at [param pos], with counts rolled from the group's ranges.
static func spawn_group(content: ContentDB, state: GameState, group_id: String, pos: WorldPos) -> ArmyState:
	var group: GroupDef = content.get_group(group_id)
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = pos.duplicate_pos()
	for entry: GroupDef.Entry in group.entries:
		var def: UnitDef = content.get_unit(entry.unit)
		for _i: int in state.rng.range_int(entry.count_min, entry.count_max):
			army.units.append(UnitState.create(state.new_id(), def))
	if army.units.is_empty():
		# A roll of zero for every entry still leaves one defender, so guarded sites are never empty.
		army.units.append(UnitState.create(state.new_id(), content.get_unit(group.entries[0].unit)))
	state.armies[army.id] = army
	return army


## Each lair grows its guard by one unit every [member SiteDef.grow_every] months, up to its maximum.
## Lairs on a world with a faster [member WorldDef.lair_speed] age that many months each month.
## A lair with no guard left raises a new one.
static func grow_lairs(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or not def.is_lair:
			continue
		site.lair_age += WorldRules.lair_speed(content, state, site.pos.world)
		if site.lair_age < def.grow_every:
			continue
		site.lair_age -= def.grow_every
		var guard: ArmyState = null
		for army: ArmyState in state.armies_at(site.pos):
			if army.owner == GameState.NEUTRAL:
				guard = army
		if guard == null:
			guard = ArmyState.new()
			guard.id = state.new_id()
			guard.owner = GameState.NEUTRAL
			guard.pos = site.pos.duplicate_pos()
			state.armies[guard.id] = guard
		if guard.units.size() < def.max_units:
			guard.units.append(UnitState.create(state.new_id(), content.get_unit(def.grow_unit)))
			events.append(GameEvent.make(GameEvent.LAIR_GREW, {"site": site.id, "units": guard.units.size()}))
	return events
