class_name Independents
extends RefCounted
## Neutral forces: spawning the groups that guard sites, and growing lairs each month.
## Neutral armies belong to [constant GameState.NEUTRAL], need no commander and stay where they are, except [Bands].


## Creates a neutral army of [param group_id] at [param pos], with counts rolled from the group's ranges.
static func spawn_group(content: ContentDB, state: GameState, group_id: String, pos: WorldPos) -> ArmyState:
	var group: GroupDef = content.get_group(group_id)
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = pos.duplicate_pos()
	for entry: GroupDef.Entry in group.entries:
		var def: UnitDef = content.get_unit(entry.unit)
		var count: int = maxi(state.rng.range_int(entry.count_min, entry.count_max), 0)
		army.join(def, state.new_ids(count), count)
	if army.is_empty():
		# A roll of zero for every entry still leaves one defender, so guarded sites are never empty.
		army.join(content.get_unit(group.entries[0].unit), state.new_id())
	state.armies[army.id] = army
	return army


## [param group_id] appears in the open at [param pos]: like [method spawn_group], and it moves over the map when its kind
## does ([member GroupDef.band]).
static func spawn_band(content: ContentDB, state: GameState, group_id: String, pos: WorldPos) -> ArmyState:
	var army: ArmyState = spawn_group(content, state, group_id, pos)
	var kind: String = content.get_group(group_id).band
	if state.roaming and not kind.is_empty():
		army.band = BandState.create(kind, -1, BandState.RAID)
		army.rest(content)
	return army


## Months a camp someone holds must stand without troops before its independents are back.
const RETURN_MONTHS: int = 4


## A camp that [param site]'s holder has cleared: as long as any troops stand there nobody comes; left empty for
## [constant RETURN_MONTHS] months, its independents take it back.
static func _held_camp(content: ContentDB, state: GameState, site: SiteState, def: SiteDef) -> Array[GameEvent]:
	if not state.armies_at(site.pos).is_empty():
		site.lair_age = 0
		return []
	site.lair_age += 1
	if site.lair_age < RETURN_MONTHS:
		return []
	if not def.guard.is_empty():
		spawn_group(content, state, def.guard, site.pos)
	return [Bands.come_back(site, def.band)]


## Each lair grows its guard by one unit every [member SiteDef.grow_every] months, up to its maximum.
## Lairs on a world with a faster [member WorldDef.lair_speed] age that many months each month.
## A lair with no guard left raises a new one. Nothing grows at a camp someone holds ([method _held_camp]).
static func grow_lairs(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var speeds: PackedInt32Array = PackedInt32Array()
	for world: int in state.worlds.size():
		speeds.append(WorldRules.lair_speed(content, state, world))
	var of_hive: PackedStringArray = content.sites_that(func(kind: SiteDef) -> bool: return Hive.rules(content, kind.id))
	for site: SiteState in state.sites_of_kinds(content.sites_that(func(kind: SiteDef) -> bool: return kind.is_lair)):
		var def: SiteDef = content.get_site(site.def_id)
		if site.owner >= 0:
			if def.is_camp():
				events.append_array(_held_camp(content, state, site, def))
			continue
		if of_hive.has(site.def_id):
			continue
		if site.store > 0:
			events.append_array(Broods.month_passed(content, state, site, def))
		if def.max_units <= 0:
			continue
		site.lair_age += speeds[site.pos.world]
		if site.lair_age < def.grow_every:
			continue
		site.lair_age -= def.grow_every
		var guard: ArmyState = null
		for army: ArmyState in state.armies_at(site.pos):
			if army.owner == GameState.NEUTRAL and army.band == null:
				guard = army
		if guard == null:
			guard = ArmyState.new()
			guard.id = state.new_id()
			guard.owner = GameState.NEUTRAL
			guard.pos = site.pos.duplicate_pos()
			state.armies[guard.id] = guard
		var before: int = guard.size()
		for _more: int in clampi(def.max_units - before, 0, def.grow_count):
			var newcomer: String = def.grow_unit
			if not def.rare_unit.is_empty() and state.rng.range_int(1, 100) <= def.rare_percent:
				newcomer = def.rare_unit
			guard.join(content.get_unit(newcomer), state.new_id())
		if guard.size() > before:
			events.append(GameEvent.make(GameEvent.LAIR_GREW, {"site": site.id, "units": guard.size()}))
	return events
