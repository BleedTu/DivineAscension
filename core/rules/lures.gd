class_name Lures
extends RefCounted
## Places whose song draws armies near them off their path ([member SiteTraitDef.lure_range], data/site_traits.json): the rocks of the Sirens.
## When the month ends every army that hears it there resists as one, with the magic resistance of its commander (without one, of the unit
## that resists best), or is drawn some tiles toward it, up to beside it. Of those who come so near some soldiers listen and drown, unless
## they resist on their own; commanders never do. Nobody sings where the guard was beaten, and armies waiting to attack hear nothing.


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	# The songs of the kinds of sites looked at, null for the silent ones: nearly all.
	var songs: Dictionary[String, SiteTraitDef] = {}
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if not songs.has(site.def_id):
			songs[site.def_id] = song_of(content, site)
		var song: SiteTraitDef = songs[site.def_id]
		if song == null or site.owner >= 0 or Bands.guard_of(state, site) == null:
			continue
		var near: Rect2i = Rect2i(site.pos.cell - Vector2i.ONE * song.lure_range, Vector2i.ONE * (song.lure_range * 2 + 1))
		for army: ArmyState in state.armies_within(site.pos.world, near).duplicate():
			if army.owner >= 0 and army.attack_target == null and not _resists(content, state, army):
				_draw_near(content, state, army, site, song, events)
	return events


## The song of [param site], or null when it has none.
static func song_of(content: ContentDB, site: SiteState) -> SiteTraitDef:
	var def: SiteDef = content.get_site(site.def_id)
	if def != null:
		for trait_id: String in def.traits:
			if content.site_traits.has(trait_id) and content.site_traits[trait_id].lure_range > 0:
				return content.site_traits[trait_id]
	return null


## Whether [param army] keeps to its way: a 20-sided die at or under the magic resistance of who holds it together.
static func _resists(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	var best: int = 0
	var led: bool = not army.leaderless()
	for unit: UnitState in army.units:
		var def: UnitDef = Traits.fighting_def(content, army, unit)
		if def != null and (def.commander or not led):
			best = maxi(best, def.magic_resistance)
	return state.rng.range_int(1, 20) <= best


static func _draw_near(content: ContentDB, state: GameState, army: ArmyState, site: SiteState, song: SiteTraitDef, events: Array[GameEvent]) -> void:
	var costs: Dictionary[String, int] = Traits.walk_costs(content, army)
	var map: WorldMap = state.worlds[army.pos.world]
	var from: WorldPos = army.pos.duplicate_pos()
	var path: Array[Array] = []
	while path.size() < song.lure_tiles and _gap(army.pos.cell, site.pos.cell) > 1:
		var best: Vector2i = army.pos.cell
		for direction: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
			var next: Vector2i = army.pos.cell + direction
			if not map.in_bounds(next) or _gap(next, site.pos.cell) >= _gap(best, site.pos.cell):
				continue
			var terrain_id: String = map.terrain_at(next)
			var cost: int = costs[terrain_id] if costs.has(terrain_id) else (content.terrain[terrain_id].move_cost if content.terrain[terrain_id].passable else -1)
			var at: WorldPos = WorldPos.at(army.pos.world, next)
			if cost > 0 and state.site_at(at) == null and ConquestRules.hostile_armies_at(content, state, at, army.owner).is_empty():
				best = next
		if best == army.pos.cell:
			break
		army.pos = WorldPos.at(army.pos.world, best)
		path.append([best.x, best.y, army.pos.world])
	if not path.is_empty():
		events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": army.pos.to_dict(), "path": path}))
	var drowned: Dictionary[int, int] = {}
	if _gap(army.pos.cell, site.pos.cell) <= 1:
		for unit: UnitState in army.units:
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			if def != null and not def.commander and state.rng.range_int(1, 20) > def.magic_resistance and state.rng.range_int(1, 100) <= song.lure_drowns:
				drowned[unit.id] = unit.hp
	if not path.is_empty() or not drowned.is_empty():
		Perils.hurt(content, state, army, drowned, {"why": "siren", "site": site.id}, events)


static func _gap(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
