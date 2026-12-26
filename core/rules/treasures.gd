class_name Treasures
extends RefCounted
## Places that are emptied once ([member SiteDef.plunder]). Whoever comes first takes everything, and nobody ever holds them.
##
## - Wrecks lie open: walking onto one is enough.
## - Treasures are buried ([member SiteDef.buried], [member GameState.buried]): their tile looks like any other to everybody, and nothing
##   tells of them but a map ([member ItemDef.shows]), which puts a cross on its reader's map ([member PlayerState.marks]). An army that
##   stands there needs a shovel ([member ItemDef.digs]) to get at one; digging takes its month ([UseItemCommand]).


## [param army] takes what lies at [param site]. The place is gone then, or left empty as another kind ([member SiteDef.Plunder.leaves]).
static func take(content: ContentDB, state: GameState, army: ArmyState, site: SiteState, def: SiteDef) -> Array[GameEvent]:
	var at: WorldPos = site.pos
	state.remove_site(site.id)
	if not def.plunder.leaves.is_empty():
		var empty: SiteState = SiteState.create(state.new_id(), content.get_site(def.plunder.leaves), at.duplicate_pos())
		state.sites[empty.id] = empty
	return _empty(content, state, army, def, at)


## [param army] digs where it stands. Returns the events: none when nothing is buried there.
static func dig(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var node: Vector3i = Pathfinder.node(army.pos)
	if not state.buried.has(node):
		return []
	var def: SiteDef = content.get_site(state.buried[node])
	state.buried.erase(node)
	for player: PlayerState in state.players:
		player.marks.erase(node)
	return _empty(content, state, army, def, army.pos)


## Gives [param army] what is in a place of kind [param def] at [param at].
static func _empty(content: ContentDB, state: GameState, army: ArmyState, def: SiteDef, at: WorldPos) -> Array[GameEvent]:
	var goods: Dictionary[String, int] = {}
	for resource_id: String in def.plunder.goods:
		var some: Vector2i = def.plunder.goods[resource_id]
		var amount: int = state.rng.range_int(some.x, some.y)
		if amount > 0:
			goods[resource_id] = amount
	Economy.add(state.players[army.owner], goods)
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.SITE_PLUNDERED, {"player": army.owner, "army": army.id, "def": def.id, "goods": goods,
		"pos": at.to_dict()})]
	if not def.loot.is_empty() and state.rng.range_int(1, 100) <= def.loot_chance:
		var found: GameEvent = Items.find(content, state, army, def.loot, "site")
		if found != null:
			events.append(found)
	return events


## Where something of kind [param kind] is buried.
static func places_of(state: GameState, kind: String) -> Array[Vector3i]:
	return state.buried.keys().filter(func(node: Vector3i) -> bool: return state.buried[node] == kind)


## Where something of kind [param kind] is buried that has no cross on the map of player [param viewer].
static func unknown_to(state: GameState, viewer: int, kind: String) -> Array[Vector3i]:
	return places_of(state, kind).filter(func(node: Vector3i) -> bool: return not state.players[viewer].marks.has(node))


## Puts a cross on the map of player [param viewer] where something of kind [param kind] is buried, at random. There has to be one they do
## not know of.
static func show_one(state: GameState, viewer: int, kind: String) -> WorldPos:
	var places: Array[Vector3i] = unknown_to(state, viewer, kind)
	var place: Vector3i = places[state.rng.range_int(0, places.size() - 1)]
	state.players[viewer].marks.append(place)
	return Pathfinder.pos_of(place)
