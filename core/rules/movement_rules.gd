class_name MovementRules
extends RefCounted
## Where armies may move: wraps the [Pathfinder] with the game's rules about who blocks whom and where the
## gates lead. Hostile armies block their tile (moving onto one is an attack); friendly armies may share a tile.


## The movement graph of the game: every world, joined by its gates.
static func graph_of(content: ContentDB, state: GameState) -> Pathfinder.Graph:
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.gate_cost = content.gate_cost
	graph.gates = state.gates()
	return graph


## Tiles holding armies [param owner] may attack, or a garrisoned site it may attack, on every world: friends' and
## allies' armies and sites do not stand in its way ([Relations]), nor do armies it cannot see ([Stealth]). With [param near] ([method around]) only the
## tiles in it are looked at: a short search needs no more, and big maps hold thousands of armies.
static func blocked_for(content: ContentDB, state: GameState, owner: int, near: Array[Area] = []) -> Dictionary[Vector3i, bool]:
	var blocked: Dictionary[Vector3i, bool] = {}
	# Whether [param owner] may attack each other owner, worked out once each.
	var may_attack: Dictionary[int, bool] = {}
	for site: SiteState in _sites_in(state, near):
		if site.owner >= 0 and ConquestRules.garrisoned_against(content, state, site, owner):
			blocked[Pathfinder.node(site.pos)] = true
	for other: ArmyState in armies_in(state, near):
		if not may_attack.has(other.owner):
			may_attack[other.owner] = Relations.can_attack(content, state, owner, other.owner)
		if not may_attack[other.owner] or Ships.adrift(content, other):
			continue
		var node: Vector3i = Pathfinder.node(other.pos)
		if not blocked.has(node) and not Stealth.hidden_from(content, state, owner, other):
			blocked[node] = true
	return blocked


## Sites [param army] may not enter: those of a player it may not attack (a friend or an ally) that are
## forbidden ([member SiteDef.forbidden]) or allow a smaller escort than the army ([member SiteDef.escort]).
## Sites it may attack are no closed doors: it fights its way in. With [param near] only the tiles in it.
static func closed_for(content: ContentDB, state: GameState, army: ArmyState, near: Array[Area] = []) -> Dictionary[Vector3i, bool]:
	var closed: Dictionary[Vector3i, bool] = {}
	for site: SiteState in _sites_in(state, near):
		if site.owner < 0 or site.unseen_by(army.owner) or site.owner == army.owner or Relations.can_attack(content, state, army.owner, site.owner):
			continue
		var def: SiteDef = content.get_site(site.def_id)
		var forbidden: bool = def != null and def.forbidden and not Imperium.may_enter(content, state, army.owner, def)
		if def != null and (forbidden or (def.escort > 0 and army.size() > def.escort)):
			closed[Pathfinder.node(site.pos)] = true
	return closed


## A square of tiles on one world.
class Area:
	var world: int = 0
	var tiles: Rect2i = Rect2i()


## Every tile a search of [param budget] action points from [param start] on [param graph] can touch: those
## within [param budget] + 1 tiles of it, and the same around the far end of every gate among them (less the
## gate's cost), and so on.
static func around(graph: Pathfinder.Graph, start: Vector3i, budget: int) -> Array[Area]:
	var found: Array[Area] = []
	var queue: Array[Vector4i] = [Vector4i(start.x, start.y, start.z, budget)]
	var seen: Dictionary[Vector3i, int] = {}
	while not queue.is_empty():
		var at: Vector4i = queue.pop_back()
		var centre: Vector3i = Vector3i(at.x, at.y, at.z)
		if seen.has(centre) and seen[centre] >= at.w:
			continue
		seen[centre] = at.w
		var square: Area = Area.new()
		square.world = centre.z
		square.tiles = Rect2i(at.x - at.w - 1, at.y - at.w - 1, at.w * 2 + 3, at.w * 2 + 3)
		found.append(square)
		for gate: Vector3i in graph.gates:
			var left: int = at.w - graph.gate_cost - maxi(absi(gate.x - at.x), absi(gate.y - at.y))
			if gate.z == centre.z and left >= 0 and square.tiles.has_point(Vector2i(gate.x, gate.y)):
				var far_end: Vector3i = graph.gates[gate]
				queue.append(Vector4i(far_end.x, far_end.y, far_end.z, left))
	return found


## The sites on the tiles of [param near] (one in two squares is listed twice); every one when it is empty.
static func _sites_in(state: GameState, near: Array[Area]) -> Array[SiteState]:
	var found: Array[SiteState] = []
	if near.is_empty():
		for site_id: int in state.site_ids_sorted():
			found.append(state.sites[site_id])
	for square: Area in near:
		found.append_array(state.sites_within(square.world, square.tiles))
	return found


## The armies on the tiles of [param near] (one in two squares is listed twice); every one when it is empty.
static func armies_in(state: GameState, near: Array[Area]) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	if near.is_empty():
		for army_id: int in state.army_ids_sorted():
			found.append(state.armies[army_id])
	for square: Area in near:
		found.append_array(state.armies_within(square.world, square.tiles))
	return found


## [method Traits.walk_costs]; none when it has ships that cannot sail ([method Ships.may_sail]).
static func walk_costs(content: ContentDB, state: GameState, army: ArmyState) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = Traits.walk_costs(content, army)
	if army.owner >= 0 and Ships.places(content, army) > 0 and not Ships.may_sail(content, state, army):
		for terrain_id: String in content.terrain_order:
			costs[terrain_id] = -1
	return costs


## Where [param army] can go this month, and what it can attack.
static func reach_of(content: ContentDB, state: GameState, army: ArmyState) -> Pathfinder.Reach:
	var graph: Pathfinder.Graph = graph_of(content, state)
	graph.costs = walk_costs(content, state, army)
	var start: Vector3i = Pathfinder.node(army.pos)
	var near: Array[Area] = around(graph, start, army.ap)
	graph.closed = closed_for(content, state, army, near)
	var blocked: Dictionary[Vector3i, bool] = blocked_for(content, state, army.owner, near)
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, start, army.ap, blocked)
	Ships.add_steps(content, state, army, reach, graph, blocked, army.ap, near)
	if Builders.leads(content, army):
		# They attack nobody.
		reach.attack_from.clear()
		reach.attack_costs.clear()
	return reach
