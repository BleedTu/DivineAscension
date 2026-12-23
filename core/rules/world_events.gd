class_name WorldEvents
extends RefCounted
## The Chaos level and random events (data/events.json).
##
## - Chaos rises every month (data/rules.json "chaos"), and when rituals are cast or events say so. It never
##   goes below 0 or above its maximum.
## - Each month every player still in the game rolls for an event: the chance grows with Chaos. The event is
##   picked by weight among those possible at the current Chaos level that have a target for that player.
## - Both can be switched off for every game ([member ContentDB.chaos_enabled]).
## - Every roll uses the game's [GameRng], so events replay exactly.


## Raises (or lowers) the Chaos level by [param amount], within its limits. Does nothing while Chaos is switched off.
static func add_chaos(content: ContentDB, state: GameState, amount: int) -> void:
	if not content.chaos_enabled:
		return
	state.chaos = clampi(state.chaos + amount, 0, content.chaos_max)


## Percent chance a player gets an event this month.
static func event_chance(content: ContentDB, state: GameState) -> float:
	return clampf(content.event_chance + content.event_chance_per_chaos * state.chaos, 0.0, 100.0)


## The month's Chaos rise, then one event roll per player still in the game. Run once a month.
static func resolve_month(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	add_chaos(content, state, content.chaos_per_month)
	if not content.chaos_enabled or not state.random_events:
		return events
	var chance: float = event_chance(content, state)
	for player: PlayerState in state.players:
		if player.eliminated or player.npc or state.is_over():
			continue
		if state.rng.unit_float() * 100.0 >= chance:
			continue
		var picked: EventDef = _pick(content, state, player.id)
		if picked != null:
			events.append_array(happen(content, state, picked, player.id))
	return events


## Makes [param event_def] happen to [param player_id] on a random fitting target. Returns what happened,
## starting with the WORLD_EVENT; empty when it has no target.
static func happen(content: ContentDB, state: GameState, event_def: EventDef, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	var army: ArmyState = null
	var site: SiteState = null
	var wild: WorldPos = null
	match event_def.target:
		EventDef.ARMY:
			var armies: Array[ArmyState] = _target_armies(content, state, event_def, player_id)
			if armies.is_empty():
				return events
			army = armies[state.rng.range_int(0, armies.size() - 1)]
		EventDef.SITE:
			var sites: Array[SiteState] = _target_sites(content, state, event_def, player_id)
			if sites.is_empty():
				return events
			site = sites[state.rng.range_int(0, sites.size() - 1)]
		EventDef.WILD:
			wild = _wild_tile(content, state, player_id)
			if wild == null:
				return events
	var gained: Dictionary[String, int] = {}
	var item_name: String = ""
	var after: Array[GameEvent] = []
	for effect: EventDef.Effect in event_def.effects:
		match effect.kind:
			EventDef.RESOURCES:
				for resource_id: String in effect.amount:
					var have: int = player.resources[resource_id] if player.resources.has(resource_id) else 0
					var change: int = maxi(effect.amount[resource_id], -have)
					player.resources[resource_id] = have + change
					gained[resource_id] = (gained[resource_id] if gained.has(resource_id) else 0) + change
			EventDef.DAMAGE:
				for unit: UnitState in army.units:
					var def: UnitDef = Traits.fighting_def(content, army, unit)
					if def != null:
						unit.hp = maxi(unit.hp - ceili(def.hp * effect.percent / 100.0), 1)
			EventDef.HEAL:
				for unit: UnitState in army.units:
					var def: UnitDef = Traits.fighting_def(content, army, unit)
					if def != null:
						unit.hp = def.hp
			EventDef.UNITS:
				for _i: int in effect.count:
					army.units.append(UnitState.create(state.new_id(), content.get_unit(effect.unit)))
			EventDef.ITEM:
				var found: GameEvent = Items.find(content, state, army, effect.table, "event")
				if found != null:
					after.append(found)
					var item_def: ItemDef = content.get_item(DictRead.get_string(found.data, "def"))
					item_name = item_def.name if item_def != null else ""
			EventDef.CHAOS:
				add_chaos(content, state, effect.chaos)
			EventDef.REVOLT:
				if not _held_by_army(state, site):
					after.append(GameEvent.make(GameEvent.SITE_CAPTURED, {"site": site.id, "player": GameState.NOBODY, "from": site.owner}))
					site.owner = GameState.NOBODY
					Independents.spawn_group(content, state, effect.group, site.pos)
			EventDef.SPAWN:
				Independents.spawn_band(content, state, effect.group, wild)
	var data: Dictionary = {"event": event_def.id, "player": player_id, "text": _text(content, event_def, player, army, site, item_name, gained)}
	if army != null:
		data["army"] = army.id
	var where: WorldPos = army.pos if army != null else (site.pos if site != null else wild)
	if where != null:
		data["pos"] = where.to_dict()
	events.append(GameEvent.make(GameEvent.WORLD_EVENT, data))
	events.append_array(after)
	return events


static func _pick(content: ContentDB, state: GameState, player_id: int) -> EventDef:
	var choices: Array[EventDef] = []
	var total: int = 0
	for event_id: String in content.event_order:
		var event_def: EventDef = content.events[event_id]
		if not event_def.possible_at(state.chaos) or not _has_target(content, state, event_def, player_id):
			continue
		choices.append(event_def)
		total += event_def.weight
	if total <= 0:
		return null
	var pick: int = state.rng.range_int(1, total)
	for event_def: EventDef in choices:
		pick -= event_def.weight
		if pick <= 0:
			return event_def
	return choices[choices.size() - 1]


static func _has_target(content: ContentDB, state: GameState, event_def: EventDef, player_id: int) -> bool:
	match event_def.target:
		EventDef.ARMY:
			return not _target_armies(content, state, event_def, player_id).is_empty()
		EventDef.SITE:
			return not _target_sites(content, state, event_def, player_id).is_empty()
		EventDef.WILD:
			return not state.sites_of(player_id).is_empty()
	return true


## The player's armies an event can happen to: units join only one whose commander can lead all of them (never a builder's),
## so that nobody is left standing on the tile.
static func _target_armies(content: ContentDB, state: GameState, event_def: EventDef, player_id: int) -> Array[ArmyState]:
	var points: int = 0
	for effect: EventDef.Effect in event_def.effects:
		if effect.kind == EventDef.UNITS:
			points += Leadership.points_of(content.get_unit(effect.unit)) * effect.count
	var found: Array[ArmyState] = []
	for army: ArmyState in state.armies_of(player_id):
		if points == 0 or Leadership.room(content, army) >= points:
			found.append(army)
	return found


## The player's sites an event can strike: of its site_types (any when empty), never a recruit site, and for
## revolts only ones without the owner's army on them.
static func _target_sites(content: ContentDB, state: GameState, event_def: EventDef, player_id: int) -> Array[SiteState]:
	var revolts: bool = false
	for effect: EventDef.Effect in event_def.effects:
		revolts = revolts or effect.kind == EventDef.REVOLT
	var found: Array[SiteState] = []
	for site: SiteState in state.sites_of(player_id):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or def.recruit:
			continue
		if not event_def.site_types.is_empty() and not event_def.site_types.has(site.def_id):
			continue
		if revolts and _held_by_army(state, site):
			continue
		found.append(site)
	return found


static func _held_by_army(state: GameState, site: SiteState) -> bool:
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == site.owner:
			return true
	return false


## An empty, passable tile without a site, 1 to 3 tiles from a random site of the player; null when none.
static func _wild_tile(content: ContentDB, state: GameState, player_id: int) -> WorldPos:
	var sites: Array[SiteState] = state.sites_of(player_id)
	if sites.is_empty():
		return null
	var near: SiteState = sites[state.rng.range_int(0, sites.size() - 1)]
	var world: WorldMap = state.worlds[near.pos.world]
	var free: Array[WorldPos] = []
	for dy: int in range(-3, 4):
		for dx: int in range(-3, 4):
			var cell: Vector2i = near.pos.cell + Vector2i(dx, dy)
			if (dx == 0 and dy == 0) or not world.in_bounds(cell):
				continue
			var terrain: TerrainDef = content.get_terrain(world.terrain_at(cell))
			var pos: WorldPos = WorldPos.at(near.pos.world, cell)
			if terrain == null or not terrain.passable or state.site_at(pos) != null or not state.armies_at(pos).is_empty():
				continue
			free.append(pos)
	if free.is_empty():
		return null
	return free[state.rng.range_int(0, free.size() - 1)]


static func _text(content: ContentDB, event_def: EventDef, player: PlayerState, army: ArmyState,
		site: SiteState, item_name: String, gained: Dictionary[String, int]) -> String:
	var site_def: SiteDef = content.get_site(site.def_id) if site != null else null
	var leader: UnitState = army.commander() if army != null else null
	var leader_def: UnitDef = content.get_unit(leader.def_id) if leader != null else null
	var lost: Dictionary[String, int] = {}
	for resource_id: String in gained:
		lost[resource_id] = absi(gained[resource_id])
	var text: String = event_def.text
	text = text.replace("{player}", player.name)
	text = text.replace("{site}", site_def.name if site_def != null else "land")
	text = text.replace("{army}", leader_def.name if leader_def != null else "army")
	text = text.replace("{item}", item_name if not item_name.is_empty() else Lang.t("nothing of worth"))
	text = text.replace("{resources}", Economy.describe(lost if _all_losses(gained) else gained))
	return text


static func _all_losses(gained: Dictionary[String, int]) -> bool:
	for resource_id: String in gained:
		if gained[resource_id] > 0:
			return false
	return not gained.is_empty()
