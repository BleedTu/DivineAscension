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
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.link != null:
			graph.gates[Pathfinder.node(site.pos)] = Pathfinder.node(site.link)
	return graph


## Tiles holding armies [param owner] may attack, or a garrisoned site it may attack, on every world: friends' and
## allies' armies and sites do not stand in its way ([Relations]).
static func blocked_for(content: ContentDB, state: GameState, owner: int) -> Dictionary[Vector3i, bool]:
	var blocked: Dictionary[Vector3i, bool] = {}
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if ConquestRules.garrisoned_against(content, state, site, owner):
			blocked[Pathfinder.node(site.pos)] = true
	for army_id: int in state.army_ids_sorted():
		var other: ArmyState = state.armies[army_id]
		if Relations.can_attack(content, state, owner, other.owner):
			blocked[Pathfinder.node(other.pos)] = true
	return blocked


## Sites [param army] may not enter: those of a player it may not attack (a friend or an ally) that are
## forbidden ([member SiteDef.forbidden]) or allow a smaller escort than the army ([member SiteDef.escort]).
## Sites it may attack are no closed doors: it fights its way in.
static func closed_for(content: ContentDB, state: GameState, army: ArmyState) -> Dictionary[Vector3i, bool]:
	var closed: Dictionary[Vector3i, bool] = {}
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.owner < 0 or site.owner == army.owner or Relations.can_attack(content, state, army.owner, site.owner):
			continue
		var def: SiteDef = content.get_site(site.def_id)
		var forbidden: bool = def != null and def.forbidden and not Imperium.may_enter(content, state, army.owner, def)
		if def != null and (forbidden or (def.escort > 0 and army.units.size() > def.escort)):
			closed[Pathfinder.node(site.pos)] = true
	return closed


static func reach_of(content: ContentDB, state: GameState, army: ArmyState) -> Pathfinder.Reach:
	var graph: Pathfinder.Graph = graph_of(content, state)
	graph.costs = Traits.move_costs(content, army)
	graph.closed = closed_for(content, state, army)
	return Pathfinder.reachable(graph, Pathfinder.node(army.pos), army.ap, blocked_for(content, state, army.owner))
