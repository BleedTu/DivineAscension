class_name Treasures
extends RefCounted
## Places that are emptied once ([member SiteDef.plunder]): sunken treasures and old wrecks. Whoever comes first takes everything, and
## nobody ever holds them.
##
## - Some lie hidden ([member SiteDef.glimmer]): in the fog of war a player sees one only from that many tiles away, however far its army sees
##   ([Sight]). Once seen it stays on their map until it is gone.
## - A map ([member ItemDef.shows]) shows its reader one they do not know of ([UseItemCommand]).


## [param army] takes what lies at [param site]. The place is gone then, or left empty as another kind ([member SiteDef.Plunder.leaves]).
static func take(content: ContentDB, state: GameState, army: ArmyState, site: SiteState, def: SiteDef) -> Array[GameEvent]:
	var goods: Dictionary[String, int] = {}
	for resource_id: String in def.plunder.goods:
		var some: Vector2i = def.plunder.goods[resource_id]
		var amount: int = state.rng.range_int(some.x, some.y)
		if amount > 0:
			goods[resource_id] = amount
	Economy.add(state.players[army.owner], goods)
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.SITE_PLUNDERED, {"player": army.owner, "army": army.id, "def": def.id, "goods": goods,
		"pos": site.pos.to_dict()})]
	if not def.loot.is_empty() and state.rng.range_int(1, 100) <= def.loot_chance:
		var found: GameEvent = Items.find(content, state, army, def.loot, "site")
		if found != null:
			events.append(found)
	var at: WorldPos = site.pos
	state.remove_site(site.id)
	if not def.plunder.leaves.is_empty():
		var empty: SiteState = SiteState.create(state.new_id(), content.get_site(def.plunder.leaves), at.duplicate_pos())
		state.sites[empty.id] = empty
	return events


## The sites of kind [param kind] that player [param viewer] does not know of.
static func unknown_to(state: GameState, viewer: int, kind: String) -> Array[SiteState]:
	if not Sight.fogged(state, viewer):
		return []
	var known: Dictionary[int, int] = state.players[viewer].known_sites
	return state.sites_of_kinds([kind]).filter(func(site: SiteState) -> bool: return not known.has(site.id))


## Shows player [param viewer] one site of kind [param kind] they do not know of, at random. There has to be one.
static func show_one(state: GameState, viewer: int, kind: String) -> SiteState:
	var places: Array[SiteState] = unknown_to(state, viewer, kind)
	var place: SiteState = places[state.rng.range_int(0, places.size() - 1)]
	state.players[viewer].known_sites[place.id] = place.owner
	return place
