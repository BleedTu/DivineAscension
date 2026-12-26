class_name Swarm
extends RefCounted
## Independents who hold a territory together ([SwarmDef]): the Carapace Legion in the corals. They have no ruler; what each group does follows from
## what it sees and hears.
##
## - Hundreds stand in their spires, never far from a nest or the next spire, and more come from the nests ([Hive]).
## - Each spire sends out a patrol. It walks from spire to spire in a circle, rests at each for some months, and turns back where the corals end.
## - Whoever enters their land and is seen, by a patrol or from a spire or nest, which then sends some of its own, is attacked, however strong, and
##   followed as long as they are on that land. Those who leave it are let go: the patrol walks on, the others go home. Only the old posts of NPC factions ([NpcFactions]) are left alone.
## - Every group carries a shell to sound the alarm with ([constant TraitDef.ALARM_SHELL]): the longer a battle lasts, the likelier it sounds
##   ([Battle]). Then part of every spire and nest around leaves for that place, and so do all patrols. They wait near the intruders until they are
##   strong enough together, or half the time is over, and strike at once. After some months they go home again.
##
## All that happens only while [member GameState.roaming] is on.

const SHELL: String = "alarm_shell"
## How many months of walking they look ahead for their way.
const WALK_MONTHS: int = 12
## The same for the way home, which slow groups may walk for long.
const HOME_MONTHS: int = 48
## How much longer than twice the straight way a patrol's way to the next spire may be, in action points.
const DETOUR: int = 8
## Those called gather within so many tiles of whom they go for.
const GATHER: int = 5


## The band whose swarm lives here; null when the content has none.
static func band_of(content: ContentDB) -> BandDef:
	return content.swarm_band


## Whether [param army] is one of a swarm's groups, which [Bands] leaves to this class.
static func leads(content: ContentDB, army: ArmyState) -> bool:
	return army.band != null and content.bands.has(army.band.def_id) and content.bands[army.band.def_id].of_swarm


## The one who thinks for them stands in the spire with the most homes around from the start, with a guard of its own.
static func start(content: ContentDB, state: GameState, world: int) -> void:
	var band: BandDef = band_of(content)
	if band == null:
		return
	var homes: Array[SiteState] = homes_of(state, band.swarm, world)
	var chosen: ArmyState = null
	var most: int = -1
	for site: SiteState in homes:
		var guard: ArmyState = Bands.guard_of(state, site)
		if guard == null:
			continue
		var around: int = homes.filter(func(other: SiteState) -> bool: return Bands._gap(other.pos, site.pos) <= band.swarm.calls).size()
		if site.def_id == band.swarm.spire and around > most:
			chosen = guard
			most = around
	if chosen == null or band.swarm.herald.is_empty():
		return
	var units: Dictionary[String, int] = band.swarm.court.duplicate()
	units[band.swarm.herald] = 1
	for unit_id: String in units:
		for _one: int in units[unit_id]:
			chosen.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))


## Its spires and nests on world [param world] that nobody took, in id order.
static func homes_of(state: GameState, swarm: SwarmDef, world: int) -> Array[SiteState]:
	return state.sites_on(world).filter(func(site: SiteState) -> bool:
		return site.owner < 0 and (site.def_id == swarm.spire or swarm.nests.has(site.def_id)))


## Whether those who guard [param site] can sound the alarm from there, without one of them carrying the shell about.
static func keeps_shell(content: ContentDB, site: SiteState) -> bool:
	var band: BandDef = band_of(content) if site != null and site.owner < 0 else null
	return band != null and (site.def_id == band.swarm.spire or band.swarm.nests.has(site.def_id))


## Whether [param pos] is their land.
static func is_theirs(state: GameState, swarm: SwarmDef, homes: Array[SiteState], pos: WorldPos) -> bool:
	if not swarm.ground.has(state.worlds[pos.world].terrain_at(pos.cell)) and state.site_at(pos) == null:
		return false
	return homes.any(func(home: SiteState) -> bool: return home.pos.world == pos.world and Bands._gap(home.pos, pos) <= swarm.territory)


## [param fought]: what happened in this month's battles.
static func month_passed(content: ContentDB, state: GameState, fought: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var band: BandDef = band_of(content)
	if band == null or not state.roaming:
		return events
	state.swarm_alarms = state.swarm_alarms.filter(func(alarm: SwarmAlarm) -> bool: return alarm.until > state.turn)
	for world: int in state.worlds.size():
		if state.worlds[world].above < 0:
			continue
		var homes: Array[SiteState] = homes_of(state, band.swarm, world)
		if homes.is_empty():
			continue
		# Its groups under way, looked for once; those who leave now join the list.
		var groups: Array[ArmyState] = []
		for army: ArmyState in state.armies_of(GameState.NEUTRAL, true):
			if army.band != null and leads(content, army):
				groups.append(army)
		events.append_array(_hear(content, state, band, world, homes, fought, groups))
		_send_patrols(content, state, band.swarm, homes, groups)
		events.append_array(_move(content, state, band, world, homes, groups))
	return events


# --- The alarm ---

## Each battle in which the alarm was sounded calls those around.
static func _hear(content: ContentDB, state: GameState, band: BandDef, world: int, homes: Array[SiteState], fought: Array[GameEvent],
		groups: Array[ArmyState]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for event: GameEvent in fought:
		if event.type != GameEvent.BATTLE or DictRead.get_int(event.data, "alarm") <= 0:
			continue
		var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
		if at.world != world:
			continue
		var known: SwarmAlarm = null
		for alarm: SwarmAlarm in state.swarm_alarms:
			known = alarm if alarm.band == band.id and alarm.pos.world == world and Bands._gap(alarm.pos, at) <= band.swarm.search else known
		if known == null:
			known = SwarmAlarm.create(band.id, at, 0)
			state.swarm_alarms.append(known)
		known.pos = at
		known.until = state.turn + band.swarm.months
		var places: int = 0
		var count: int = 0
		for home: SiteState in homes:
			if Bands._gap(home.pos, at) <= band.swarm.calls:
				var called: int = _call(content, state, band.swarm, home, at, band.swarm.spire_percent if home.def_id == band.swarm.spire else band.swarm.nest_percent, groups)
				places += 1 if called > 0 else 0
				count += called
		var against: int = -1
		for owner: Variant in DictRead.get_array(event.data, "owners"):
			against = maxi(against, roundi(DictRead.to_float(owner)))
		events.append(GameEvent.make(GameEvent.SWARM_CALLED, {"band": band.id, "pos": at.to_dict(), "against": against, "groups": places, "count": count}))
	return events


## [param percent] of those at [param home] leave for [param to]. Returns how many; none while others from here are still on their way.
static func _call(content: ContentDB, state: GameState, swarm: SwarmDef, home: SiteState, to: WorldPos, percent: int, groups: Array[ArmyState]) -> int:
	for army: ArmyState in groups:
		if army.band != null and army.band.def_id == swarm.march and army.band.home == home.id:
			return 0
	var guard: ArmyState = Bands.guard_of(state, home)
	if guard == null:
		return 0
	var free: Array[UnitState] = guard.units.filter(func(unit: UnitState) -> bool: return not swarm.stays.has(unit.def_id))
	# Every second, third... of them, so that all kinds go.
	var going: Array[UnitState] = []
	for index: int in free.size():
		if floori((index + 1) * percent / 100.0) > floori(index * percent / 100.0):
			going.append(free[index])
	if going.size() < maxi(swarm.few, 1) or going.size() >= guard.units.size():
		return 0
	var army: ArmyState = _leave(content, state, swarm.march, home, guard, going)
	groups.append(army)
	army.band.errand = BandState.RAID
	army.band.goal = to.duplicate_pos()
	return going.size()


## [param going] leave [param guard] as a band of their own.
static func _leave(content: ContentDB, state: GameState, band_id: String, home: SiteState, guard: ArmyState, going: Array[UnitState]) -> ArmyState:
	var gone: Dictionary[int, bool] = {}
	for unit: UnitState in going:
		gone[unit.id] = true
	guard.units = guard.units.filter(func(unit: UnitState) -> bool: return not gone.has(unit.id))
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = home.pos.duplicate_pos()
	army.units = going
	army.traits[SHELL] = Traits.FOREVER
	army.band = BandState.create(band_id, home.id, BandState.PATROL)
	state.armies[army.id] = army
	army.rest(content)
	return army


## How many percent of those at [param home] go for the intruders at [param at]: enough of them, within the limits of [member SwarmDef.sally].
static func _enough(content: ContentDB, state: GameState, swarm: SwarmDef, home: SiteState, at: WorldPos) -> int:
	var guard: ArmyState = Bands.guard_of(state, home)
	if guard == null:
		return 0
	var against: float = NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, at, GameState.NEUTRAL))
	return clampi(ceili(against * swarm.odds * 100.0 / maxf(NpcFactions.power_of(content, [guard]), 1.0)), swarm.sally.x, swarm.sally.y)


# --- Patrols ---

## A spire without a patrol of its own sends one when enough are at home.
static func _send_patrols(content: ContentDB, state: GameState, swarm: SwarmDef, homes: Array[SiteState], groups: Array[ArmyState]) -> void:
	var out: Dictionary[int, bool] = {}
	for army: ArmyState in groups:
		if army.band != null and army.band.def_id == swarm.patrol:
			out[army.band.home] = true
	for home: SiteState in homes:
		var guard: ArmyState = Bands.guard_of(state, home)
		if guard == null or home.def_id != swarm.spire or out.has(home.id) or guard.units.size() < swarm.patrol_from or swarm.packs.is_empty() \
				or state.rng.range_int(1, 100) > swarm.patrol_chance:
			continue
		var left: Dictionary = swarm.packs[state.rng.range_int(0, swarm.packs.size() - 1)].duplicate()
		var going: Array[UnitState] = []
		for unit: UnitState in guard.units:
			if left.has(unit.def_id) and DictRead.get_int(left, unit.def_id) > 0:
				left[unit.def_id] = DictRead.get_int(left, unit.def_id) - 1
				going.append(unit)
		if not going.is_empty() and going.size() < guard.units.size():
			var army: ArmyState = _leave(content, state, swarm.patrol, home, guard, going)
			groups.append(army)
			army.band.mark = home.id
			army.band.party = state.rng.range_int(0, 1)


## The spire after [param from] on the round of a patrol, which it walks the other way round where the corals end; null when there is no other.
static func _next(swarm: SwarmDef, homes: Array[SiteState], from: SiteState, band: BandState) -> SiteState:
	var ring: Array[SiteState] = _round_of(swarm, homes, from)
	if ring.size() < 2:
		return null
	var at: int = ring.find(from)
	for _way: int in 2:
		var next: SiteState = ring[posmod(at + (1 if band.party == 0 else -1), ring.size())]
		if Bands._gap(next.pos, from.pos) <= swarm.hop:
			return next
		band.party = 1 - band.party
	return null


## All spires that hang together with [param from], in a circle around their middle.
static func _round_of(swarm: SwarmDef, homes: Array[SiteState], from: SiteState) -> Array[SiteState]:
	var ring: Array[SiteState] = [from]
	var index: int = 0
	while index < ring.size():
		for site: SiteState in homes:
			if site.def_id == swarm.spire and not ring.has(site) and Bands._gap(site.pos, ring[index].pos) <= swarm.hop:
				ring.append(site)
		index += 1
	var middle: Vector2 = Vector2.ZERO
	for site: SiteState in ring:
		middle += Vector2(site.pos.cell) / ring.size()
	ring.sort_custom(func(a: SiteState, b: SiteState) -> bool:
		var first: float = (Vector2(a.pos.cell) - middle).angle()
		var second: float = (Vector2(b.pos.cell) - middle).angle()
		return first < second or (first == second and a.id < b.id))
	return ring


# --- Every month ---

static func _move(content: ContentDB, state: GameState, legion: BandDef, world: int, homes: Array[SiteState], groups: Array[ArmyState]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var swarm: SwarmDef = legion.swarm
	var intruders: Array[ArmyState] = _intruders(content, state, swarm, world, homes)
	for home: SiteState in homes:
		for other: ArmyState in intruders:
			if Bands._gap(home.pos, other.pos) <= swarm.watch:
				_call(content, state, swarm, home, other.pos, _enough(content, state, swarm, home, other.pos), groups)
				break
	var taken: Dictionary[Vector3i, bool] = {}
	for army: ArmyState in groups:
		if army.pos.world != world or not leads(content, army) or army.attack_target != null or army.ap <= 0:
			continue
		if Hive.minds_itself(content, army):
			events.append_array(Hive.walk(content, state, legion, army, homes, taken))
			continue
		if army.units.size() < swarm.few and army.band.home >= 0:
			# Too few to fight on: they join the others.
			events.append_array(_go_home(content, state, army, homes, taken))
			continue
		var prey: ArmyState = _prey(content, state, swarm, army, intruders)
		var band: BandState = army.band
		if prey != null:
			band.errand = BandState.RAID
			if _waits(content, state, swarm, army, prey):
				continue
			var chase: Array[GameEvent] = _go(content, state, army, prey.pos, taken)
			events.append_array(chase)
			# Whom it cannot get at it leaves alone.
			if not chase.is_empty():
				continue
		var alarm: SwarmAlarm = _alarm_near(state, swarm, army)
		if alarm != null:
			band.errand = BandState.RAID
			if Bands._gap(alarm.pos, army.pos) > 2:
				events.append_array(_go(content, state, army, alarm.pos, taken))
			continue
		if band.def_id == swarm.march:
			events.append_array(_go_home(content, state, army, homes, taken))
		elif band.def_id != swarm.patrol:
			events.append_array(Hive.walk(content, state, legion, army, homes, taken))
		else:
			var hunted: Variant = Hive.hunt(content, state, swarm, army, homes, taken) if swarm.hive != null else null
			if hunted is Array:
				var way: Array[GameEvent] = hunted
				events.append_array(way)
				continue
			events.append_array(_walk_round(content, state, swarm, army, homes, taken))
	return events


## The armies of players and NPC factions on their land that are not hidden there.
static func _intruders(content: ContentDB, state: GameState, swarm: SwarmDef, world: int, homes: Array[SiteState]) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for player: PlayerState in state.players:
		for army: ArmyState in state.armies_of(player.id, true):
			if army.pos.world != world or army.units.is_empty() or not is_theirs(state, swarm, homes, army.pos) or Stealth.concealed(content, state, army):
				continue
			if not player.npc or not Alarm.at_home(state, army):
				found.append(army)
	return found


## Whom [param army] goes for: the nearest intruder it sees, or near the place of an alarm it follows.
static func _prey(_content: ContentDB, state: GameState, swarm: SwarmDef, army: ArmyState, intruders: Array[ArmyState]) -> ArmyState:
	var alarm: SwarmAlarm = _alarm_near(state, swarm, army)
	var nearest: ArmyState = null
	for other: ArmyState in intruders:
		var gap: int = Bands._gap(other.pos, army.pos)
		if (gap <= swarm.sight or (alarm != null and Bands._gap(other.pos, alarm.pos) <= swarm.search)) and (nearest == null or gap < Bands._gap(nearest.pos, army.pos)):
			nearest = other
	return nearest


## Whether [param army], called by an alarm, waits for the others: it could strike at [param prey] this month, but those of the swarm near it are not
## strong enough together yet, and there is time.
static func _waits(content: ContentDB, state: GameState, swarm: SwarmDef, army: ArmyState, prey: ArmyState) -> bool:
	var alarm: SwarmAlarm = _alarm_near(state, swarm, army)
	if alarm == null or alarm.until - state.turn <= floori(swarm.months / 2.0) or Bands._gap(army.pos, prey.pos) > army.max_ap(content) + 1:
		return false
	var near: Array[ArmyState] = state.armies_within(prey.pos.world, Bands._square(prey.pos.cell, GATHER)).filter(func(other: ArmyState) -> bool:
		return leads(content, other))
	return NpcFactions.power_of(content, near) < swarm.odds * NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, prey.pos, army.owner))


## The nearest alarm that calls [param army]; null for none.
static func _alarm_near(state: GameState, swarm: SwarmDef, army: ArmyState) -> SwarmAlarm:
	var nearest: SwarmAlarm = null
	for alarm: SwarmAlarm in state.swarm_alarms:
		var gap: int = Bands._gap(alarm.pos, army.pos)
		if alarm.pos.world == army.pos.world and gap <= swarm.calls and (nearest == null or gap < Bands._gap(nearest.pos, army.pos)):
			nearest = alarm
	return nearest


## The alarm is over: back to its spire or nest, or the nearest one left, where they are guards again.
static func _go_home(content: ContentDB, state: GameState, army: ArmyState, homes: Array[SiteState], taken: Dictionary[Vector3i, bool]) -> Array[GameEvent]:
	var home: SiteState = null
	for site: SiteState in homes:
		if site.id == army.band.home:
			home = site
			break
		if home == null or Bands._gap(site.pos, army.pos) < Bands._gap(home.pos, army.pos):
			home = site
	army.band.errand = BandState.HOME
	army.band.home = home.id
	var events: Array[GameEvent] = []
	if Bands._gap(home.pos, army.pos) > 1:
		events = _go(content, state, army, home.pos, taken, HOME_MONTHS)
	if Bands._gap(home.pos, army.pos) <= 1:
		var guard: ArmyState = Bands.guard_of(state, home)
		if guard != null:
			if army.band.food > 0:
				Hive.bring(band_of(content).swarm, homes, army, home.pos)
			guard.units.append_array(army.units)
			state.remove_army(army.id)
		else:
			army.pos = home.pos.duplicate_pos()
			army.band = null
	return events


static func _walk_round(content: ContentDB, state: GameState, swarm: SwarmDef, army: ArmyState, homes: Array[SiteState], taken: Dictionary[Vector3i, bool]) -> Array[GameEvent]:
	var band: BandState = army.band
	var spires: Array[SiteState] = homes.filter(func(site: SiteState) -> bool: return site.def_id == swarm.spire)
	var goal: SiteState = null
	for site: SiteState in spires:
		if site.id == band.mark:
			goal = site
	if goal == null:
		# That spire is gone: to the nearest one left.
		goal = _nearest_spire(spires, army.pos)
		if goal == null:
			return []
		band.mark = goal.id
		band.errand = BandState.PATROL
	if band.errand == BandState.RAID:
		band.errand = BandState.PATROL
	if band.errand == BandState.REST:
		band.idle -= 1
		if band.idle > 0:
			return []
	if Bands._gap(goal.pos, army.pos) <= 1:
		if band.errand == BandState.PATROL and not army.pos.equals(goal.pos):
			band.errand = BandState.REST
			band.idle = state.rng.range_int(swarm.rest.x, swarm.rest.y)
			if swarm.hive != null:
				Hive.bring(swarm, homes, army, goal.pos)
			return []
		var next: SiteState = _next(swarm, homes, goal, band)
		if next == null:
			# The only spire far and wide: they stay around it.
			band.errand = BandState.REST
			band.idle = swarm.rest.y
			return _step_aside(content, state, army, goal, taken) if army.pos.equals(goal.pos) else [] as Array[GameEvent]
		band.mark = next.id
		band.errand = BandState.PATROL
		goal = next
	# Only where the corals hang together, but for a narrow gap: else they turn round.
	var way: int = ceili((Bands._gap(goal.pos, army.pos) * 2 + DETOUR) / float(maxi(army.max_ap(content), 1)))
	var events: Array[GameEvent] = _go(content, state, army, goal.pos, taken, way)
	if events.is_empty():
		band.party = 1 - band.party
		var back: SiteState = _nearest_spire(spires, army.pos)
		band.mark = back.id
		band.errand = BandState.REST
		band.idle = 1
	return events


static func _nearest_spire(spires: Array[SiteState], pos: WorldPos) -> SiteState:
	var nearest: SiteState = null
	for site: SiteState in spires:
		nearest = site if nearest == null or Bands._gap(site.pos, pos) < Bands._gap(nearest.pos, pos) else nearest
	return nearest


## Whether another group of a swarm may stand on [param pos]: nobody is there but its own on their way.
static func may_stand(content: ContentDB, state: GameState, pos: WorldPos) -> bool:
	return state.site_at(pos) == null and state.armies_at(pos).all(func(other: ArmyState) -> bool: return leads(content, other))


## Off the spire itself, where the others stand.
static func _step_aside(content: ContentDB, state: GameState, army: ArmyState, spire: SiteState, taken: Dictionary[Vector3i, bool]) -> Array[GameEvent]:
	var costs: Dictionary[String, int] = Bands._costs(content, army)
	var map: WorldMap = state.worlds[spire.pos.world]
	for offset: Vector2i in Battlefield.NEIGHBOURS:
		var pos: WorldPos = WorldPos.at(spire.pos.world, spire.pos.cell + offset)
		if map.in_bounds(pos.cell) and costs[map.terrain_at(pos.cell)] > 0 and Bands._open(state, pos, taken):
			return _go(content, state, army, pos, taken)
	return []


## Its move on a long way to [param to], which is worked out once and remembered ([member BandState.route]).
static func _planned(content: ContentDB, state: GameState, army: ArmyState, to: WorldPos, taken: Dictionary[Vector3i, bool], months: int) -> Bands.Move:
	var route: Array[Vector2i] = army.band.route
	var costs: Dictionary[String, int] = Bands._costs(content, army)
	var at: int = route.rfind(army.pos.cell) if not route.is_empty() and route[route.size() - 1] == to.cell else -1
	if at < 0:
		var graph: Pathfinder.Graph = Pathfinder.Graph.new()
		graph.content = content
		graph.worlds = state.worlds
		graph.costs = costs
		var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), army.ap * months, {}, Pathfinder.node(to))
		army.band.lose_way()
		if not reach.can_reach(Pathfinder.node(to)):
			return null
		route = [army.pos.cell]
		for node: Vector3i in reach.path_to(Pathfinder.node(to)):
			route.append(Vector2i(node.x, node.y))
		army.band.route = route
		at = 0
	return Bands._along(content, state, army, route.slice(at + 1), to, taken, costs)


## [param army] goes as far toward [param to] as it gets this month, and attacks when enemies are there and in reach.
static func _go(content: ContentDB, state: GameState, army: ArmyState, to: WorldPos, taken: Dictionary[Vector3i, bool],
		months: int = WALK_MONTHS) -> Array[GameEvent]:
	var move: Bands.Move = _planned(content, state, army, to, taken, months) if months > WALK_MONTHS or army.band.def_id == band_of(content).swarm.patrol \
		else Bands._walk_to(content, state, army, to, taken, months)
	if move == null:
		return []
	if not move.path.is_empty():
		var stop: Vector2i = move.path[move.path.size() - 1]
		taken[Vector3i(stop.x, stop.y, army.pos.world)] = true
	return Bands._carry_out(state, move)
