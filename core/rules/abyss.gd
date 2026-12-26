class_name Abyss
extends RefCounted
## What else goes on in the deep ([AbyssDef], data/bands.json "wildlife" "abyss"): dead giants that sink to the bottom, and one great
## beast. Only while [member GameState.roaming] is on.
##
## - A whale fall is a site with a lot of food that is there for some months only ([member SiteState.lasts]). Anybody may hold it.
## - Who explored the place knows of it at once.
## - It draws the hunters of the deep: those near smell it, and more come. They go there unless somebody too strong for them is on it, and
##   eat there; nobody who holds it is safe.
## - The great beast is one alone in a game. It roams its land, hunts what comes near and has one treasure of the deep with it: whoever
##   kills it takes that ([method Items.loot]).

## Tiles looked at for a place in the deep.
const TRIES: int = 200


## Lets the great beast loose in the sea of world [param world], with its treasure.
static func start(content: ContentDB, state: GameState, world: int) -> void:
	var rules: AbyssDef = content.abyss
	if rules.beast.is_empty() or not content.bands.has(rules.beast):
		return
	var den: WorldPos = _place(content, state, world)
	if den == null:
		return
	var beast: ArmyState = Bands.spawn_animals(content, state, content.bands[rules.beast], den)
	var treasure: String = Items.roll(content, state, rules.beast_treasure)
	if not treasure.is_empty():
		Items.give(content, state, beast, treasure)


## Whales sink and are eaten up, and what they draw appears. Returns the events.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var rules: AbyssDef = content.abyss
	if not state.roaming or rules.whale.is_empty():
		return events
	var lying: Array[SiteState] = state.sites_of_kinds([rules.whale])
	for site: SiteState in lying:
		site.lasts -= 1
		if site.lasts <= 0:
			state.remove_site(site.id)
			events.append(GameEvent.make(GameEvent.WHALE_GONE, {"player": site.owner, "pos": site.pos.to_dict()}))
		elif state.rng.range_int(1, 100) <= rules.draw_chance:
			SeaLife.drawn_to(content, state, site.pos, rules.draws)
	for world: int in state.worlds.size():
		if state.worlds[world].above < 0 or state.rng.range_int(1, 100) > rules.whale_chance:
			continue
		if lying.filter(func(site: SiteState) -> bool: return site.pos.world == world).size() < rules.whales:
			var fallen: SiteState = sink(content, state, world)
			if fallen != null:
				var told: Array[int] = []
				for player: PlayerState in state.players:
					if not player.is_ai and not player.npc and not player.eliminated and Sight.explored(state, player.id, fallen.pos):
						told.append(player.id)
						player.known_sites[fallen.id] = fallen.owner
				events.append(GameEvent.make(GameEvent.WHALE_FELL, {"site": fallen.id, "pos": fallen.pos.to_dict(), "told": told}))
	return events


## A dead giant sinks somewhere into the deep of world [param world]; null when there is no place for it.
static func sink(content: ContentDB, state: GameState, world: int) -> SiteState:
	var at: WorldPos = _place(content, state, world)
	if at == null:
		return null
	var site: SiteState = SiteState.create(state.new_id(), content.get_site(content.abyss.whale), at)
	site.lasts = state.rng.range_int(content.abyss.whale_months.x, content.abyss.whale_months.y)
	state.sites[site.id] = site
	return site


## The dead giant that draws the hunters in [param army]: the nearest one they smell, unless somebody too strong for them is on it. Null
## for none.
static func carrion(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> WorldPos:
	var rules: AbyssDef = content.abyss
	if not rules.draws.has(def.id):
		return null
	var nearest: WorldPos = null
	var gap: int = rules.smelled + 1
	for site: SiteState in state.sites_of_kinds([rules.whale]):
		if site.pos.world != army.pos.world or SeaLife.gap(site.pos.cell, army.pos.cell) >= gap:
			continue
		var there: float = NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, site.pos, GameState.NEUTRAL))
		if NpcFactions.power_of(content, [army]) >= there * def.hunts.bold:
			nearest = site.pos
			gap = SeaLife.gap(site.pos.cell, army.pos.cell)
	return nearest


## A free tile in the deep of world [param world], at random; null when none was found.
static func _place(content: ContentDB, state: GameState, world: int) -> WorldPos:
	var map: WorldMap = state.worlds[world]
	for _try: int in TRIES:
		var pos: WorldPos = WorldPos.at(world, Vector2i(state.rng.range_int(0, map.width - 1), state.rng.range_int(0, map.height - 1)))
		if content.abyss.terrain.has(map.terrain_at(pos.cell)) and state.site_at(pos) == null and state.armies_at(pos).is_empty():
			return pos
	return null
