class_name NpcFactions
extends RefCounted
## NPC factions ([member FactionDef.npc]), such as the Empire: seats of their own ([member PlayerState.npc]) that
## join every game with one of their worlds. They play by the players' rules: they own sites and armies, earn
## income into a real treasury and pay for every unit they raise. They take no turns and do not play to win.
##
## Each site that names it ([member SiteDef.faction]) starts with its post ([member SiteDef.post]) manned for
## free; each month, after income, it refills every post it still holds from its treasury, a commander first if
## the post has one, then troops in the post's order, as far as it can pay ([method FactionDef.price_of]). A post
## without a commander is troops stationed there.
##
## Then its patrols ([member FactionDef.patrol_count]): it raises a missing one, whole or not at all, at the first
## kind of site in [member FactionDef.patrol_from] it holds, and every patrol walks with the movement it has
## toward one of the faction's sites picked at random, then the next. A patrol attacks what it meets within reach
## only when it is clearly stronger: the armies of players it is hostile to, bandits and monsters roaming off
## sites, and its own sites someone took. It never takes other sites, so it walks around them. It knows of foes only what any of its faction's
## armies and sites sees ([Eyes]); its orders, and which of the faction's sites are lost, it is told plainly. How far it walks in a month
## varies ([method Director.tiles_of]).


## Adds a seat for every NPC faction that has one of [param world_ids] among its worlds, after the players' seats.
static func add_seats(content: ContentDB, state: GameState, world_ids: PackedStringArray) -> void:
	for faction_id: String in content.npc_faction_order:
		var faction: FactionDef = content.get_faction(faction_id)
		var present: bool = false
		for world_id: String in faction.worlds:
			present = present or world_ids.has(world_id)
		if not present or (faction.needs_site and not state.sites.values().any(func(site: SiteState) -> bool:
				return content.get_site(site.def_id).faction == faction.id)):
			continue
		var count: int = 1
		if not faction.seat_site.is_empty():
			count = 0
			for site: SiteState in state.sites.values():
				count += 1 if site.def_id == faction.seat_site else 0
		for index: int in count:
			var seat: PlayerState = PlayerState.new()
			seat.id = state.players.size()
			seat.name = faction.name
			if index < faction.seat_names.size():
				seat.name = faction.seat_names[index]
			elif not faction.seat_site.is_empty():
				seat.name = "%s %d" % [faction.name, index + 1]
			seat.faction_id = faction.id
			seat.is_ai = true
			seat.npc = true
			seat.resources = Economy.starting_stock(content, faction)
			state.players.append(seat)


## The seat of NPC faction [param faction_id], or null when it is not in this game.
static func seat_of(state: GameState, faction_id: String) -> PlayerState:
	for player: PlayerState in state.players:
		if player.npc and player.faction_id == faction_id:
			return player
	return null


## The first seat of NPC faction [param faction_id] that has no home site yet.
static func _homeless_seat(state: GameState, faction_id: String) -> PlayerState:
	for player: PlayerState in state.players:
		if player.npc and player.faction_id == faction_id and player.home_site < 0:
			return player
	return null


## Gives every site that names an NPC faction in this game and belongs to nobody to that faction, its post manned for free, and
## raises its patrols for free. Called once for the land and once more when the sites beneath the sea are there.
static func take_posts(content: ContentDB, state: GameState) -> void:
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or def.faction.is_empty() or site.owner >= 0:
			continue
		var seat: PlayerState = seat_of(state, def.faction)
		var faction: FactionDef = content.get_faction(def.faction)
		if faction != null and faction.seat_site == def.id:
			seat = _homeless_seat(state, def.faction)
		if seat == null:
			continue
		site.owner = seat.id
		if faction != null and faction.seat_site == def.id:
			seat.home_site = site.id
		var army: ArmyState = _new_army(state, seat.id, site.pos)
		for unit_id: String in def.post:
			for _i: int in def.post[unit_id]:
				_enlist(content, state, army, content.get_unit(unit_id))
	for player: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(player.faction_id) if player.npc else null
		while faction != null and player.patrols.size() < faction.patrol_count:
			var raised: ArmyState = _raise_patrol(content, state, player, faction, true)
			if raised == null:
				break
			player.patrols[raised.id] = -1


## How much stronger than what it attacks a patrol must be.
const PATROL_ODDS: float = 1.5
## How often a patrol goes for a site of an enemy for good when it looks for a new goal, in percent.
const GRUDGE_CHANCE: int = 40


## The month passes for every NPC faction: it refills the posts it holds, then raises and moves its patrols.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if not player.npc or player.eliminated or player.fallen:
			continue
		var faction: FactionDef = content.get_faction(player.faction_id)
		if faction == null:
			continue
		for site: SiteState in state.sites_of(player.id):
			var def: SiteDef = content.get_site(site.def_id)
			if def != null and not def.post.is_empty() and not Dynasty.empty(player) and not site.emptied and not Caravans.starves(site) \
					and not RoyalJourney.guards_away(content, state, player, site):
				_refill(content, state, player, faction, site, def)
		if faction.from_people and state.turn % 12 == 0:
			_elites_rise(content, state, player, faction)
		events.append_array(_patrol(content, state, player, faction))
	return events


## Forgets fallen patrols (and those left without a commander, which stay where they are), raises missing ones
## and moves them all.
static func _patrol(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var ids: Array[int] = player.patrols.keys()
	for army_id: int in ids:
		if not state.armies.has(army_id) or state.armies[army_id].owner != player.id or state.armies[army_id].leaderless():
			player.patrols.erase(army_id)
	while player.patrols.size() + Imperium.lent_out(content, state, player.id) < faction.patrol_count:
		var raised: ArmyState = _raise_patrol(content, state, player, faction)
		if raised == null:
			break
		player.patrols[raised.id] = -1
	ids = player.patrols.keys()
	ids.sort()
	var eyes: Eyes = Eyes.of_player(content, state, player) if not ids.is_empty() else null
	for army_id: int in ids:
		if player.called.has(army_id):
			continue
		events.append_array(_walk(content, state, player, faction, state.armies[army_id], eyes))
	return events


## A new patrol at the first kind of site in [member FactionDef.patrol_from] it holds, paid whole unless
## [param free]; null when it holds none of them or cannot pay for all of it.
static func _raise_patrol(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef,
		free: bool = false) -> ArmyState:
	var home: SiteState = null
	for kind: String in faction.patrol_from:
		for site: SiteState in state.sites_of(player.id):
			if site.def_id == kind:
				home = site
				break
		if home != null:
			break
	if home == null:
		return null
	var total: Dictionary[String, int] = {}
	var led: bool = false
	for unit_id: String in faction.patrol_units:
		var def: UnitDef = content.get_unit(unit_id)
		if def == null:
			continue
		var price: Dictionary[String, int] = faction.price_of(def)
		if price.is_empty():
			return null
		led = led or def.commander
		for resource: String in price:
			total[resource] = (total[resource] if total.has(resource) else 0) + price[resource] * faction.patrol_units[unit_id]
	var many: int = 0
	for unit_id: String in faction.patrol_units:
		many += faction.patrol_units[unit_id]
	if not led or not (free or (Economy.can_afford(player, total) and take_people(content, state, player, faction, many))):
		return null
	if not free:
		Economy.pay(player, total)
	return raise(content, state, player.id, home.pos, faction.patrol_units)


## A new army of [param owner_id] at [param pos] with [param units] (unit id -> count), commanders first.
static func raise(content: ContentDB, state: GameState, owner_id: int, pos: WorldPos, units: Dictionary[String, int]) -> ArmyState:
	var army: ArmyState = _new_army(state, owner_id, pos)
	for leading: bool in [true, false]:
		for unit_id: String in units:
			var def: UnitDef = content.get_unit(unit_id)
			if def != null and def.commander == leading:
				for _i: int in units[unit_id]:
					_enlist(content, state, army, def)
	return army


## Moves [param army] for the month: an attack it is sure of within reach, else on toward its goal.
static func _walk(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, army: ArmyState, eyes: Eyes) -> Array[GameEvent]:
	if army.attack_target != null or army.ap <= 0:
		return []
	var hunt: WorldPos = Imperium.hunted(content, state, player, army, eyes)
	if hunt == null and state.sites.has(player.feud):
		hunt = state.sites[player.feud].pos
	if hunt == null:
		var felt: ArmyState = Offering.felt_by(content, state, faction, army)
		if felt != null:
			hunt = felt.pos
			if eyes.sees(felt.pos):
				# No veil helps against them.
				felt.bared = maxi(felt.bared, state.turn)
	# Working out where it can go is the costly part: a patrol with nothing to attack within a month's march and
	# nowhere to go (an NPC senator's at its only villa) skips it.
	var quiet: bool = hunt == null and _quiet(content, state, player, faction, army, eyes)
	var goal: SiteState = null
	if quiet:
		goal = _goal(content, state, player, army)
		if goal == null:
			return []
	var tiles: int = Director.tiles_of(content, state, MindsDef.GOAL)
	if quiet and tiles == 0:
		return []
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	var nodes: Array[Vector3i] = reach.costs.keys()
	nodes.sort()
	if not quiet:
		var prey: Vector3i = _prey(content, state, player, faction, army, reach, eyes)
		if prey != NO_NODE:
			return MoveCommand.create(player.id, army.id, Pathfinder.pos_of(prey)).apply(content, state)
		for node: Vector3i in nodes:
			var lost: SiteState = state.site_at(Pathfinder.pos_of(node))
			if not reach.can_reach(node) or lost == null or not (_lost(content, state, player, faction, lost) or _begrudged(content, state, player, faction, lost)):
				continue
			if not eyes.sees(lost.pos):
				# They go and look who is there.
				return approach(content, state, player, army, reach, nodes, lost.pos)
			if state.armies_at(lost.pos).is_empty():
				return MoveCommand.create(player.id, army.id, lost.pos).apply(content, state)
		if hunt != null:
			return approach(content, state, player, army, reach, nodes, hunt, tiles)
		goal = _goal(content, state, player, army)
	if goal == null:
		return []
	return approach(content, state, player, army, reach, nodes, goal.pos, tiles)


## The site [param army] walks to: the one it was going to, or a new one once there or when it was lost.
static func _goal(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> SiteState:
	var goal: SiteState = state.sites[player.patrols[army.id]] if state.sites.has(player.patrols[army.id]) else null
	var faction: FactionDef = content.get_faction(player.faction_id)
	if goal == null or (goal.owner != player.id and not _begrudged(content, state, player, faction, goal)) or goal.pos.equals(army.pos):
		goal = _enemy_site(content, state, player, army)
		if goal == null:
			goal = _next_goal(state, player, army)
		player.patrols[army.id] = goal.id if goal != null else -1
	return goal


## Whether nothing that [param army] knows of and could attack (an army of independents or of a player it is hostile to, off a site
## or on one of its faction's sites someone took) is within a
## month's march of it: its movement points in tiles, each step costing at least one, plus the tile it attacks.
static func _quiet(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, army: ArmyState, eyes: Eyes) -> bool:
	var radius: int = army.ap + 1
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var at: WorldPos = WorldPos.at(army.pos.world, army.pos.cell + Vector2i(dx, dy))
			var held: SiteState = state.site_at(at)
			if held != null and held.owner != player.id and (_lost(content, state, player, faction, held) or _begrudged(content, state, player, faction, held)):
				return false
			if held != null and not _lost(content, state, player, faction, held):
				continue
			for other: ArmyState in state.armies_at(at):
				if other.owner != player.id and eyes.sees_army(content, state, other) and (other.owner < 0 or _hated(content, faction, other) or Relations.LEVELS.find(Relations.level(content, state,
						player.id, other.owner)) <= Relations.LEVELS.find(Relations.HOSTILE)):
					return false
	return true


## Moves [param army] as near to [param goal] as it gets this month, past nobody else's sites or armies, and at most [param tiles] tiles
## away ([method Director.tiles_of]).
static func approach(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState, reach: Pathfinder.Reach,
		nodes: Array[Vector3i], goal: WorldPos, tiles: int = Director.ALL) -> Array[GameEvent]:
	var best: Vector3i = NO_NODE
	var best_gap: int = _gap(army.pos, goal)
	var best_cost: int = 0
	for node: Vector3i in nodes:
		if not reach.can_reach(node) or node.z != goal.world:
			continue
		var pos: WorldPos = Pathfinder.pos_of(node)
		var site: SiteState = state.site_at(pos)
		if site != null and site.owner != player.id or _gap(pos, army.pos) > tiles:
			continue
		var crowded: bool = false
		for other: ArmyState in state.armies_at(pos):
			crowded = crowded or other.owner != player.id
		if crowded:
			continue
		var gap: int = _gap(pos, goal)
		if gap < best_gap or (gap == best_gap and best != NO_NODE and reach.cost_to(node) < best_cost):
			best = node
			best_gap = gap
			best_cost = reach.cost_to(node)
	if best == NO_NODE or best == Pathfinder.node(army.pos):
		return []
	return MoveCommand.create(player.id, army.id, Pathfinder.pos_of(best)).apply(content, state)


const NO_NODE: Vector3i = Vector3i(-1, -1, -1)


## What within reach [param army] sees, is sure to beat and may attack (see the class notes), or [constant NO_NODE].
static func _prey(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, army: ArmyState,
		reach: Pathfinder.Reach, eyes: Eyes) -> Vector3i:
	var own: float = power_of(content, [army])
	var best: Vector3i = NO_NODE
	var best_cost: int = 0
	var nodes: Array[Vector3i] = reach.attack_costs.keys()
	nodes.sort()
	for node: Vector3i in nodes:
		if not reach.can_attack(node):
			continue
		var pos: WorldPos = Pathfinder.pos_of(node)
		var site: SiteState = state.site_at(pos)
		if site != null and not _lost(content, state, player, faction, site) \
				and not (site.owner >= 0 and state.players[site.owner].rebel and Imperium.lord_seat(content, state, state.players[site.owner]) == player) \
				and site.id != player.feud and not _begrudged(content, state, player, faction, site):
			continue
		var foes: Array[ArmyState] = state.armies_at(pos)
		if not eyes.sees(pos) or foes.any(func(foe: ArmyState) -> bool: return not eyes.sees_army(content, state, foe)):
			continue
		var willing: bool = site != null
		for foe: ArmyState in foes:
			if foe.owner >= 0 and not _hated(content, faction, foe) and Relations.LEVELS.find(Relations.level(content, state, player.id, foe.owner)) \
					> Relations.LEVELS.find(Relations.HOSTILE):
				willing = false
				break
			willing = true
		if not willing:
			continue
		var against: float = power_of(content, foes) + ConquestRules.garrison_power(content, state, site, player.id)
		if own < PATROL_ODDS * against:
			continue
		if best == NO_NODE or reach.attack_costs[node] < best_cost:
			best = node
			best_cost = reach.attack_costs[node]
	return best


## Whether [param site] belongs to an enemy for good ([member FactionDef.never_forgives]).
static func _begrudged(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	if site.owner >= 0:
		# Those who are at war with everybody bear no grudge, and nobody bears them one.
		var holder: FactionDef = content.get_faction(state.players[site.owner].faction_id)
		if holder != null and holder.hostile_to_all:
			return false
	return faction.never_forgives and site.owner >= 0 and site.owner != player.id and def != null and def.capturable \
		and Relations.level(content, state, player.id, site.owner) == Relations.IRREDEEMABLE


## Whether [param army] has a unit in it that the faction hates ([member FactionDef.hates]).
static func _hated(content: ContentDB, faction: FactionDef, army: ArmyState) -> bool:
	if faction.hates.is_empty():
		return false
	if faction.hates.has(content.madness_tag) and Offering.gift(content, army, TraitDef.SENSED) > 0:
		return true
	return army.squads().any(func(squad: ArmyState.Squad) -> bool:
		var def: UnitDef = content.get_unit(squad.def_id)
		return def != null and Array(def.tags).any(func(tag: String) -> bool: return faction.hates.has(tag)))


## One of the faction's own sites that someone it may take it back from holds: nobody, the wild, or a player
## it is hostile to.
static func _lost(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null or def.faction != faction.id or site.owner == player.id:
		return false
	return site.owner < 0 or Relations.LEVELS.find(Relations.level(content, state, player.id, site.owner)) \
		<= Relations.LEVELS.find(Relations.HOSTILE)


## Now and then a site of an enemy for good on its world, the nearest: they go after them. Null for none, or for not now.
static func _enemy_site(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> SiteState:
	var faction: FactionDef = content.get_faction(player.faction_id)
	if not faction.never_forgives:
		return null
	var nearest: SiteState = null
	for site: SiteState in state.sites_on(army.pos.world):
		if _begrudged(content, state, player, faction, site) and (nearest == null or _gap(site.pos, army.pos) < _gap(nearest.pos, army.pos)):
			nearest = site
	return nearest if nearest != null and state.rng.range_int(1, 100) <= GRUDGE_CHANCE else null


## One of the faction's sites to walk to, at random: not the one it stands on, nor (while others are left) one
## another patrol is walking to, so they spread over its lands.
static func _next_goal(state: GameState, player: PlayerState, army: ArmyState) -> SiteState:
	var choices: Array[SiteState] = []
	var taken: Array[SiteState] = []
	for site: SiteState in state.sites_of(player.id):
		if site.pos.world != army.pos.world or site.pos.equals(army.pos):
			continue
		if player.patrols.values().has(site.id):
			taken.append(site)
		else:
			choices.append(site)
	if choices.is_empty():
		choices = taken
	if choices.is_empty():
		return null
	return choices[state.rng.range_int(0, choices.size() - 1)]


static func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y))


## The fighting strength of [param armies]: each unit's power by its share of health.
static func power_of(content: ContentDB, armies: Array[ArmyState]) -> float:
	var total: float = 0.0
	for army: ArmyState in armies:
		if army.asleep():
			for squad: ArmyState.Squad in army.squads():
				var kind: UnitDef = content.get_unit(squad.def_id)
				var each: float = kind.power() * float(squad.hp) / float(maxi(kind.hp, 1)) if kind != null else 0.0
				# One by one, as below: many small numbers added up are not quite their product.
				for _unit: int in squad.count if kind != null else 0:
					total += each
			continue
		for unit: UnitState in army.units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def != null:
				total += def.power() * float(unit.hp) / float(maxi(def.hp, 1))
	return total


## Its army at [param site] (or a new one) gets what is missing of the post, as far as [param player] can pay.
static func _refill(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, site: SiteState,
		def: SiteDef) -> void:
	var army: ArmyState = null
	for here: ArmyState in state.armies_at(site.pos):
		if here.owner == player.id and not player.patrols.has(here.id) and here.band == null:
			army = here
			break
	for unit_id: String in def.post:
		var unit_def: UnitDef = content.get_unit(unit_id)
		if unit_def == null:
			continue
		var missing: int = def.post[unit_id] - (army.count_of(unit_id) if army != null else 0)
		# Where the post has a commander, troops follow him: none are bought until he is there.
		if not unit_def.commander and _has_commander(content, def) and (army == null or army.leaderless()):
			continue
		var price: Dictionary[String, int] = faction.price_of(unit_def)
		# A unit with no price (the Kaiser) cannot be bought: once lost, it is gone.
		if price.is_empty():
			continue
		for _i: int in missing:
			if not Economy.can_afford(player, price) or not take_people(content, state, player, faction, 1):
				return
			Economy.pay(player, price)
			if army == null:
				army = _new_army(state, player.id, site.pos)
			_enlist(content, state, army, unit_def)


## [param count] people of [param player]'s race become soldiers, taken from its regions where most are free; false when there are not as many (at
## least [constant KEPT] stay in each region). Always true for those whose soldiers do not come from their people, and in games without them.
static func take_people(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, count: int) -> bool:
	if not faction.from_people:
		return true
	var race: String = Population.race_of(content, content.get_unit(faction.commander))
	var regions: Array[RegionMap.Region] = []
	var free: int = 0
	var counted: bool = false
	for site: SiteState in state.sites_of(player.id):
		counted = counted or Population.on(state, site.pos.world) != null
		var region: RegionMap.Region = Population.region_at(state, site.pos)
		if region != null and not regions.has(region) and region.free.has(race):
			regions.append(region)
			free += maxi(region.free[race] - KEPT, 0)
	if not counted:
		return true
	if free < count:
		return false
	for _one: int in count:
		var most: RegionMap.Region = regions[0]
		for region: RegionMap.Region in regions:
			most = region if region.free[race] > most.free[race] else most
		most.free[race] -= 1
	return true


const KEPT: int = 5
## At most one in so many of its people is one of the elites (the elders of the Naga).
const ELITES_OF: int = 15


## Once a year one of its people rises to the elites in each region with a site of theirs ([member ClassesDef.elite_sites]), while there are few.
static func _elites_rise(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef) -> void:
	var race: String = Population.race_of(content, content.get_unit(faction.commander))
	var done: Array[RegionMap.Region] = []
	for site: SiteState in state.sites_of(player.id):
		var region: RegionMap.Region = Population.region_at(state, site.pos)
		if region == null or done.has(region) or not content.classes.elite_sites.has(site.def_id) or not region.free.has(race):
			continue
		done.append(region)
		var elites: int = region.elites[race] if region.elites.has(race) else 0
		if region.free[race] > maxi(KEPT, elites * ELITES_OF):
			region.free[race] -= 1
			region.elites[race] = elites + 1


static func _has_commander(content: ContentDB, def: SiteDef) -> bool:
	for unit_id: String in def.post:
		var unit_def: UnitDef = content.get_unit(unit_id)
		if unit_def != null and unit_def.commander:
			return true
	return false


static func _new_army(state: GameState, owner_id: int, pos: WorldPos) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = owner_id
	army.pos = pos.duplicate_pos()
	state.armies[army.id] = army
	return army


## Adds a unit of [param def] to [param army]; a commander leads it when it has no leader.
static func _enlist(content: ContentDB, state: GameState, army: ArmyState, def: UnitDef) -> void:
	if def == null:
		return
	var unit_id: int = state.new_id()
	army.join(def, unit_id)
	if def.commander and army.leaderless():
		army.leader_id = unit_id
	army.rest(content)
