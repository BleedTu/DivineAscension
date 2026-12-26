class_name Relics
extends RefCounted
## The lost treasure of an NPC faction ([member FactionDef.relic]): the Trident of Neptune, which the Naga look for.
##
## - When a game starts it lies hidden at one of the places named, at random, another one in every game ([member SiteState.treasure]). Whoever
##   takes that place finds it.
## - The faction knows only that it is at one of them. A band of its own ([member FactionDef.Warband.searches]) goes from one to the next, takes
##   those it is strong enough for, and carries it to the temple when it finds it.
## - Anyone else can bring it to the temple as a gift: with an army beside it ([OfferRelicCommand]). The faction is their friend then, whatever was
##   before, even an enemy for good.
## - Once offered it is home for good ([member GameState.relics_home]), and nobody looks for it any more.

## An army this near to the temple (tiles) can offer it.
const REACH: int = 1


## Hides every faction's treasure in a new game.
static func hide(content: ContentDB, state: GameState) -> void:
	for player: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(player.faction_id) if player.npc else null
		if faction == null or faction.relic == null:
			continue
		var places: Array[SiteState] = []
		for site_id: int in state.site_ids_sorted():
			if faction.relic.hidden_in.has(state.sites[site_id].def_id):
				places.append(state.sites[site_id])
		if not places.is_empty():
			places[state.rng.derived(["relic", faction.id]).range_int(0, places.size() - 1)].treasure = faction.relic.item


## [param army] took [param site]: what was hidden there is its now. Returns the event, or null when nothing was.
static func found(content: ContentDB, state: GameState, army: ArmyState, site: SiteState) -> GameEvent:
	if site.treasure.is_empty():
		return null
	var item: ItemState = Items.give(content, state, army, site.treasure)
	site.treasure = ""
	return Items.found_event(army, item, "hidden") if item != null else null


## The temple where [param player]'s treasure belongs, while they hold it; null otherwise.
static func temple_of(content: ContentDB, state: GameState, player: PlayerState) -> SiteState:
	var faction: FactionDef = content.get_faction(player.faction_id)
	if faction == null or faction.relic == null:
		return null
	for site: SiteState in state.sites_of(player.id):
		if site.def_id == faction.relic.temple:
			return site
	return null


## The treasure of [param player] that [param army] carries; null for none.
static func carried(content: ContentDB, player: PlayerState, army: ArmyState) -> ItemState:
	var faction: FactionDef = content.get_faction(player.faction_id)
	if faction != null and faction.relic != null:
		for item: ItemState in army.items:
			if item.def_id == faction.relic.item:
				return item
	return null


## The faction [param army] can bring its treasure to where it stands now; null for none.
static func taker(content: ContentDB, state: GameState, army: ArmyState) -> PlayerState:
	if army == null or army.items.is_empty():
		return null
	for player: PlayerState in state.players:
		if not player.npc or player.fallen or player.id == army.owner or carried(content, player, army) == null:
			continue
		var temple: SiteState = temple_of(content, state, player)
		if temple != null and temple.pos.world == army.pos.world \
				and maxi(absi(temple.pos.cell.x - army.pos.cell.x), absi(temple.pos.cell.y - army.pos.cell.y)) <= REACH:
			return player
	return null


## [param army] offers the treasure of [param player] at their temple. Returns the news.
static func offer(content: ContentDB, state: GameState, army: ArmyState, player: PlayerState) -> Array[GameEvent]:
	var item: ItemState = carried(content, player, army)
	army.items.erase(item)
	state.relics_home.append(player.faction_id)
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.RELIC_OFFERED, {"faction": player.id, "by": army.owner, "item": item.def_id,
		"pos": army.pos.to_dict()})]
	if army.owner != player.id:
		var before: String = Relations.level(content, state, army.owner, player.id)
		Relations.set_level(content, state, army.owner, player.id, Relations.FRIENDLY)
		state.relations[Relations.key(army.owner, player.id)] = content.get_faction(player.faction_id).relic.standing
		var now: GameEvent = Relations.changed(content, state, army.owner, player.id, before, "gift")
		if now != null:
			events.append(now)
	return events


## Whether [param player] still looks for theirs.
static func missing(content: ContentDB, state: GameState, player: PlayerState) -> bool:
	var faction: FactionDef = content.get_faction(player.faction_id)
	return faction != null and faction.relic != null and not player.fallen and not state.relics_home.has(faction.id)


## The next place for a searching band at [param from] to look at: at random among those on its world it did not look at yet and
## somebody else holds; when it saw them all it begins again. Null for none.
static func next_place(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> SiteState:
	var relic: FactionDef.Relic = content.get_faction(player.faction_id).relic
	var costs: Dictionary[String, int] = Gatherers._costs(content, army)
	var all: Array[SiteState] = []
	for site: SiteState in state.sites_on(army.pos.world):
		if relic.hidden_in.has(site.def_id) and site.owner != player.id and Landmass.joined(content, state.worlds[army.pos.world], costs, army.pos.cell, site.pos.cell):
			all.append(site)
	var fresh: Array[SiteState] = all.filter(func(site: SiteState) -> bool: return not player.searched.has(site.id))
	if fresh.is_empty():
		player.searched.clear()
		fresh = all
	return fresh[state.rng.range_int(0, fresh.size() - 1)] if not fresh.is_empty() else null
