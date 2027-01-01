class_name Gatherers
extends RefCounted
## Bands of an NPC faction that fetch what its home does not have ([member FactionDef.gathering]), as the Naga do in the Kelp Pastures: most of
## them no soldiers. A band walks to one of the sites the faction gathers at, whoever holds it, and stays for some months: all the site makes
## is theirs meanwhile ([method at_work]). Then it brings the goods home into the faction's treasury, rests for some months, gets back whom it
## lost as far as the treasury pays for them, and sets out again. It takes no site and attacks nobody. It turns home early when somebody
## stronger comes near who would attack it. A band that is lost is raised anew.
##
## Its state is a [BandState]: errand [constant BandState.REST], [constant BandState.GATHER] or [constant BandState.HOME], idle the months left
## to rest or to stay, goods what it carries.

## How near those must come whom a band runs from, in tiles.
const DANGER_TILES: int = 3
## How far it looks for its way, in action points.
const FAR: int = 400


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(player.faction_id) if player.npc and not player.eliminated else null
		if faction == null or faction.gathering == null:
			continue
		var home: SiteState = _home(state, player, faction.gathering)
		var bands: Array[ArmyState] = state.armies_of(player.id, true).filter(func(army: ArmyState) -> bool:
			return army.band != null and army.band.def_id == faction.gathering.band)
		if home != null and bands.size() < faction.gathering.count:
			var raised: ArmyState = _raise(content, state, player, faction, home)
			if raised != null:
				bands.append(raised)
		for army: ArmyState in bands:
			events.append_array(_month(content, state, player, faction, army, home))
	return events


## Whether gatherers of somebody else are at work on [param site]: then it makes nothing for its holder.
static func at_work(state: GameState, site: SiteState) -> bool:
	return site.owner >= 0 and band_at(state, site) != null


## The gatherers at work on [param site]; null for none.
static func band_at(state: GameState, site: SiteState) -> ArmyState:
	for army: ArmyState in state.armies_at(site.pos):
		if army.band != null and army.band.errand == BandState.GATHER and army.owner >= 0 and army.owner != site.owner \
				and army.band.goal != null and army.band.goal.equals(army.pos):
			return army
	return null


## The site where [param player]'s gatherers live; null when they lost it.
static func _home(state: GameState, player: PlayerState, gathering: FactionDef.Gathering) -> SiteState:
	for kind: String in gathering.from:
		for site: SiteState in state.sites_of(player.id):
			if site.def_id == kind:
				return site
	return null


## A new band, paid whole, resting at [param home]; null when the treasury does not have enough.
static func _raise(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, home: SiteState) -> ArmyState:
	var total: Dictionary[String, int] = {}
	for unit_id: String in faction.gathering.units:
		var price: Dictionary[String, int] = faction.price_of(content.get_unit(unit_id))
		for good: String in price:
			total[good] = (total[good] if total.has(good) else 0) + price[good] * faction.gathering.units[unit_id]
	var many: int = 0
	for unit_id: String in faction.gathering.units:
		many += faction.gathering.units[unit_id]
	if not Economy.can_afford(player, total) or not NpcFactions.take_people(content, state, player, faction, many):
		return null
	Economy.pay(player, total)
	var army: ArmyState = NpcFactions.raise(content, state, player.id, home.pos, faction.gathering.units)
	army.band = BandState.create(faction.gathering.band, home.id, BandState.REST)
	army.band.idle = state.rng.range_int(1, faction.gathering.rest.x)
	return army


static func _month(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, army: ArmyState, home: SiteState) -> Array[GameEvent]:
	var band: BandState = army.band
	var gathering: FactionDef.Gathering = faction.gathering
	if home == null:
		# Nowhere to go: they stay where they are.
		band.errand = BandState.REST
		return []
	band.home = home.id
	if band.errand != BandState.REST and band.errand != BandState.HOME and _in_danger(content, state, army):
		_go_home(band, home)
	match band.errand:
		BandState.REST:
			if not army.pos.equals(home.pos):
				_go_home(band, home)
				return _walk(content, state, army)
			_refill(content, state, player, faction, army)
			band.idle -= 1
			if band.idle <= 0:
				var site: SiteState = _choose(content, state, army, gathering)
				if site != null:
					band.errand = BandState.GATHER
					band.goal = site.pos.duplicate_pos()
					band.idle = 0
					band.lose_way()
			return []
		BandState.HOME:
			if not army.pos.equals(home.pos):
				band.goal = home.pos.duplicate_pos()
				return _walk(content, state, army)
			Economy.add(player, band.goods)
			band.goods.clear()
			band.errand = BandState.REST
			band.goal = null
			band.idle = state.rng.range_int(gathering.rest.x, gathering.rest.y)
			return []
	if not army.pos.equals(band.goal):
		var events: Array[GameEvent] = _walk(content, state, army)
		if army.pos.equals(band.goal):
			band.idle = state.rng.range_int(gathering.stay.x, gathering.stay.y)
			var here: SiteState = state.site_at(army.pos)
			if here != null and here.owner >= 0:
				events.append(GameEvent.make(GameEvent.SITE_BLOCKED, {"site": here.id, "owner": here.owner, "by": player.id, "band": band.def_id,
					"months": band.idle, "pos": here.pos.to_dict()}))
		elif not state.armies_at(band.goal).is_empty():
			# Somebody else is there now.
			_go_home(band, home)
		return events
	var worked: SiteState = state.site_at(army.pos)
	var made: Dictionary[String, int] = WorldRules.full_income(content, state, worked) if worked != null else ({} as Dictionary[String, int])
	for good: String in made:
		band.goods[good] = (band.goods[good] if band.goods.has(good) else 0) + made[good]
	band.idle -= 1
	if band.idle <= 0:
		_go_home(band, home)
	return []


static func _go_home(band: BandState, home: SiteState) -> void:
	band.errand = BandState.HOME
	band.goal = home.pos.duplicate_pos()
	band.idle = 0
	band.lose_way()


## Those of the band who fell are replaced, one kind after the other, as far as the treasury has enough.
static func _refill(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, army: ArmyState) -> void:
	for unit_id: String in faction.gathering.units:
		var def: UnitDef = content.get_unit(unit_id)
		var missing: int = faction.gathering.units[unit_id] - army.count_of(unit_id)
		for _i: int in missing:
			var price: Dictionary[String, int] = faction.price_of(def)
			if not Economy.can_afford(player, price) or not NpcFactions.take_people(content, state, player, faction, 1):
				return
			Economy.pay(player, price)
			army.units.append(UnitState.create(state.new_id(), def))
			army.rest(content)


## A site to gather at that the band can get to and where nobody stands, at random, the nearer the likelier; null for none.
static func _choose(content: ContentDB, state: GameState, army: ArmyState, gathering: FactionDef.Gathering) -> SiteState:
	var costs: Dictionary[String, int] = _costs(content, army)
	var map: WorldMap = state.worlds[army.pos.world]
	var sites: Array[SiteState] = []
	var weights: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	for site: SiteState in state.sites_on(army.pos.world):
		if not gathering.sites.has(site.def_id) or site.building > 0 or not state.armies_at(site.pos).is_empty() \
				or not Landmass.joined(content, map, costs, army.pos.cell, site.pos.cell):
			continue
		sites.append(site)
		weights.append(ceili(1000.0 / (5 + _gap(site.pos, army.pos))))
		total += weights[weights.size() - 1]
	if sites.is_empty():
		return null
	var roll: int = state.rng.range_int(1, total)
	for index: int in sites.size():
		roll -= weights[index]
		if roll <= 0:
			return sites[index]
	return null


## Whether somebody near who would attack [param army] is stronger than it: a roaming band, or an enemy.
static func _in_danger(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	var own: float = NpcFactions.power_of(content, [army])
	for other: ArmyState in state.armies_within(army.pos.world, Rect2i(army.pos.cell - Vector2i.ONE * DANGER_TILES, Vector2i.ONE * (DANGER_TILES * 2 + 1))):
		if _is_foe(content, state, army, other) and NpcFactions.power_of(content, [other]) > own:
			return true
	return false


static func _is_foe(content: ContentDB, state: GameState, army: ArmyState, other: ArmyState) -> bool:
	if other.owner < 0:
		return other.band != null
	return other.owner != army.owner and Relations.at_war(content, state, army.owner, other.owner) \
		and (not Veil.hides(content, state, other) or Veil.pierces(content, state, army, other))


## A month's walk toward [member BandState.goal]: past other sites and armies, stopping only where nobody is. The way is planned once.
static func _walk(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	var costs: Dictionary[String, int] = _costs(content, army)
	var at: int = band.route.rfind(army.pos.cell)
	if at < 0 or band.route[band.route.size() - 1] != band.goal.cell:
		if not _plan(content, state, army, costs):
			return []
		at = 0
	var map: WorldMap = state.worlds[army.pos.world]
	var spent: int = 0
	var stop: int = at
	var stop_cost: int = 0
	var met: bool = false
	for index: int in range(at + 1, band.route.size()):
		spent += costs[map.terrain_at(band.route[index])]
		if spent > army.ap:
			break
		var pos: WorldPos = WorldPos.at(army.pos.world, band.route[index])
		var others: Array[ArmyState] = state.armies_at(pos)
		if others.any(func(other: ArmyState) -> bool: return _is_foe(content, state, army, other)):
			# Around them next month.
			met = true
			break
		var arrived: bool = index == band.route.size() - 1 and others.all(func(other: ArmyState) -> bool: return other.owner == army.owner)
		var ours: bool = others.all(func(other: ArmyState) -> bool: return other.owner == army.owner)
		if arrived or (ours and state.site_at(pos) == null):
			stop = index
			stop_cost = spent
	var from: WorldPos = army.pos
	var path: Array[Array] = []
	for index: int in range(at + 1, stop + 1):
		path.append([band.route[index].x, band.route[index].y, from.world])
	if not path.is_empty():
		army.pos = WorldPos.at(from.world, band.route[stop])
		army.walk(stop_cost)
	if met or path.is_empty():
		# Somebody stands where it must rest: another way next month.
		band.lose_way()
	if path.is_empty():
		return []
	return [GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": army.pos.to_dict(), "path": path})]


static func _plan(content: ContentDB, state: GameState, army: ArmyState, costs: Dictionary[String, int]) -> bool:
	var band: BandState = army.band
	band.lose_way()
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.costs = costs
	var blocked: Dictionary[Vector3i, bool] = {}
	var full: Dictionary[Vector3i, bool] = {}
	for other: ArmyState in state.armies_within(army.pos.world, Rect2i(army.pos.cell - Vector2i.ONE * DANGER_TILES, Vector2i.ONE * (DANGER_TILES * 2 + 1))):
		if _is_foe(content, state, army, other):
			blocked[Pathfinder.node(other.pos)] = true
		elif other.owner != army.owner and not other.pos.equals(band.goal):
			full[Pathfinder.node(other.pos)] = true
	# Around other sites and whoever stands near if there is such a way: it cannot rest there, and a slow band could not get past one.
	var free: Dictionary[Vector3i, bool] = {}
	for site: SiteState in state.sites_on(army.pos.world):
		free[Pathfinder.node(site.pos)] = true
	free.erase(Pathfinder.node(band.goal))
	free.merge(blocked)
	free.merge(full)
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), FAR, free, Pathfinder.node(band.goal))
	if not reach.can_reach(Pathfinder.node(band.goal)):
		reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), FAR, blocked, Pathfinder.node(band.goal))
	if not reach.can_reach(Pathfinder.node(band.goal)):
		return false
	band.route.append(army.pos.cell)
	for node: Vector3i in reach.path_to(Pathfinder.node(band.goal)):
		band.route.append(Vector2i(node.x, node.y))
	return true


## Action points a step for [param army] by terrain id, all of them; -1 for what it cannot enter.
static func _costs(content: ContentDB, army: ArmyState) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = Traits.walk_costs(content, army)
	for terrain_id: String in content.terrain_order:
		if not costs.has(terrain_id):
			costs[terrain_id] = content.terrain[terrain_id].move_cost if content.terrain[terrain_id].passable else -1
	return costs


static func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y))
