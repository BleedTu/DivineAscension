class_name Perils
extends RefCounted
## The dangers of the land itself, resolved for every world each month:
## - Cold and heat ([member TerrainDef.harm_type]): an army there at the month's end does not heal and loses a
##   few percent of its hit points, unless a site of its own (or of a friend it may not attack) is on its tile or
##   next to it. Resisting cold or fire lowers the loss, a weakness raises it, and units used to it lose nothing.
## - Pressure in the depths of the sea: the same, but no site shelters from it.
## - Eruptions ([member SiteDef.erupt_chance]): a site rumbles for a month, then erupts and burns every army on
##   it and around it.
## - Sites that run dry ([member SiteDef.dry_every]): every so many months of being worked they pay a little less.
## - Frost ([member ClimateDef.freeze_into]): in some winters a world's fjords freeze and can be crossed, until
##   spring; whoever still stands on the ice then is washed ashore, hurt.
## Independents live there: neither the cold, the heat nor an eruption touches them.

## A site this near (tiles) shelters its owner's armies from cold and heat.
const SHELTER_RANGE: int = 1
## The rule that spares a unit, by the kind of harm.
const SPARED_BY: Dictionary[String, String] = {"cold": TraitDef.COLD_HARDY, "fire": TraitDef.HEAT_HARDY, "pressure": TraitDef.PRESSURE_HARDY}
const PRESSURE: String = "pressure"


## The terrain that harms [param army] where it stands at the month's end; null when nothing does (mild land, a
## shelter, or an independent army).
static func exposed_to(content: ContentDB, state: GameState, army: ArmyState) -> TerrainDef:
	if army.owner < 0 or army.pos.world < 0 or army.pos.world >= state.worlds.size():
		return null
	var terrain: TerrainDef = content.get_terrain(state.worlds[army.pos.world].terrain_at(army.pos.cell))
	if terrain == null or terrain.harm_percent <= 0 or (terrain.harm_type != PRESSURE and sheltered(content, state, army)):
		return null
	if terrain.harm_type == PRESSURE and Cult.gated(content, state, army.owner, army.pos):
		return null
	return terrain


static func sheltered(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	for dy: int in range(-SHELTER_RANGE, SHELTER_RANGE + 1):
		for dx: int in range(-SHELTER_RANGE, SHELTER_RANGE + 1):
			var site: SiteState = state.site_at(WorldPos.at(army.pos.world, army.pos.cell + Vector2i(dx, dy)))
			if site != null and site.owner >= 0 and (site.owner == army.owner
					or not Relations.can_attack(content, state, army.owner, site.owner)):
				return true
	return false


## Whether [param army] stands on dry land, where those who live in the sea dry out ([constant TraitDef.DRIES_OUT]).
static func dries(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	if army.owner < 0 or Depths.sea_of(content, state, army.pos.world) != null or (state.leviathan != null and army.pos.world == state.leviathan.world):
		return false
	var below: int = Depths.beneath(state, army.pos.world)
	var sea: SeaDef = Depths.sea_of(content, state, below) if below >= 0 else null
	return sea == null or not sea.is_sea(state.worlds[army.pos.world].terrain_at(army.pos.cell))


static func _dry_out(content: ContentDB, state: GameState, army: ArmyState, events: Array[GameEvent]) -> void:
	if (army.asleep() and army.squads().all(func(squad: ArmyState.Squad) -> bool: return not content.get_unit(squad.def_id).has_rule(TraitDef.DRIES_OUT))) \
			or not dries(content, state, army):
		return
	var losses: Dictionary[int, int] = {}
	for unit: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit.def_id)
		if def == null or not def.has_rule(TraitDef.DRIES_OUT):
			continue
		losses[unit.id] = month_share(state, unit, def.hp * def.rule(TraitDef.DRIES_OUT) / 100.0)
	if not losses.is_empty():
		hurt(content, state, army, losses, {"why": "dry"}, events)


## What [param unit] loses this month when it loses [param monthly] hit points every month: parts of one add up, and not for every unit in the same month.
static func month_share(state: GameState, unit: UnitState, monthly: float) -> int:
	var offset: float = fmod(unit.id * 0.618034, 1.0)
	return floori(monthly * (state.turn + 1) + offset) - floori(monthly * state.turn + offset)


## The share of its most hit points (percent) a unit like [param def] loses to [param percent] of [param type] harm.
static func share_for(def: UnitDef, type: String, percent: int) -> float:
	if def == null or (SPARED_BY.has(type) and def.has_rule(SPARED_BY[type])):
		return 0.0
	return percent * maxf(100.0 - (def.resist[type] if def.resist.has(type) else 0), 0.0) / 100.0


## The month's cold and heat. Small shares add up over the months: a unit with 10 hit points losing 4% loses 1
## every two or three months, not every unit in the same one.
static func wear_down(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in state.owned_armies():
		var terrain: TerrainDef = exposed_to(content, state, army)
		if terrain == null:
			_dry_out(content, state, army, events)
			continue
		var losses: Dictionary[int, int] = {}
		for unit: UnitState in army.units:
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			var share: float = share_for(def, terrain.harm_type, terrain.harm_percent)
			if share <= 0.0:
				continue
			losses[unit.id] = month_share(state, unit, def.hp * share / 100.0)
		if losses.is_empty():
			continue
		hurt(content, state, army, losses, {"why": terrain.harm_type, "terrain": terrain.id}, events)
	return events


## Sites that rumbled last month erupt; others may begin to rumble. The chance comes from the game's seed, the
## month and the site, so no other roll of the game shifts.
static func erupt(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for site: SiteState in state.sites_of_kinds(content.sites_that(func(kind: SiteDef) -> bool: return kind.erupt_chance > 0)):
		var def: SiteDef = content.get_site(site.def_id)
		if not site.rumbling:
			if state.rng.derived(["erupt", state.turn, site.id]).range_int(1, 100) <= def.erupt_chance:
				site.rumbling = true
				events.append(GameEvent.make(GameEvent.SITE_RUMBLES, {"site": site.id, "owner": site.owner, "pos": site.pos.to_dict()}))
			continue
		site.rumbling = false
		events.append(GameEvent.make(GameEvent.SITE_ERUPTED, {"site": site.id, "owner": site.owner, "pos": site.pos.to_dict()}))
		for dy: int in range(-def.erupt_range, def.erupt_range + 1):
			for dx: int in range(-def.erupt_range, def.erupt_range + 1):
				for army: ArmyState in state.armies_at(WorldPos.at(site.pos.world, site.pos.cell + Vector2i(dx, dy))):
					if army.owner >= 0:
						hurt_all(content, state, army, "fire", def.erupt_percent, {"why": "eruption", "site": site.id}, events)
	return events


## Another month of work at every held site that runs dry. Run after the month's income.
static func work_sites(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for site: SiteState in state.sites_of_kinds(content.sites_that(func(kind: SiteDef) -> bool: return kind.dry_every > 0)):
		var def: SiteDef = content.get_site(site.def_id)
		if site.owner < 0 or def.dry_after(site.worked):
			continue
		site.worked += 1
		if def.dry_after(site.worked):
			events.append(GameEvent.make(GameEvent.SITE_DRY, {"site": site.id, "owner": site.owner, "pos": site.pos.to_dict()}))
	return events


## Freezes and thaws the fjords of worlds whose climate has frost. [member GameState.turn] is still the month that
## ends; the change holds from the month that begins.
static func frost(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for world: int in state.worlds.size():
		var def: WorldDef = content.get_world(state.worlds[world].def_id)
		var climate: ClimateDef = def.climate if def != null else null
		if climate == null or climate.freeze_into.is_empty() or content.calendar.is_empty():
			continue
		var month: int = (state.turn + 1) % content.calendar.size()
		if month == climate.freeze_month:
			if state.rng.derived(["frost", state.turn, world]).range_int(1, 100) <= climate.freeze_chance:
				events.append_array(freeze(state, world, climate))
		elif month == (climate.freeze_month + climate.freeze_months) % content.calendar.size():
			events.append_array(thaw(content, state, world, climate))
	return events


## Turns every fjord of [param world] to ice. Returns the event, or nothing when there was none to freeze.
static func freeze(state: GameState, world: int, climate: ClimateDef) -> Array[GameEvent]:
	return _turn_terrain(state, world, climate.freeze_from, climate.freeze_into, "frozen")


## The ice of [param world] breaks. Armies on it that can neither fly nor swim come ashore on the nearest open
## ground, hurt; with no such ground they stay where they are.
static func thaw(content: ContentDB, state: GameState, world: int, climate: ClimateDef) -> Array[GameEvent]:
	var map: WorldMap = state.worlds[world]
	var on_ice: Array[ArmyState] = []
	for army: ArmyState in state.armies_on(world):
		if map.terrain_at(army.pos.cell) == climate.freeze_into:
			on_ice.append(army)
	var events: Array[GameEvent] = _turn_terrain(state, world, climate.freeze_into, climate.freeze_from, "thawed")
	for army: ArmyState in on_ice:
		var costs: Dictionary[String, int] = Traits.move_costs(content, army)
		if costs.has(climate.freeze_from) and costs[climate.freeze_from] >= 0:
			continue
		var shore: Vector2i = CastRitualCommand.landing(content, state, army, world)
		if shore.x < 0:
			continue
		var from: WorldPos = army.pos.duplicate_pos()
		army.pos = WorldPos.at(world, shore)
		army.attack_target = null
		events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": army.pos.to_dict(),
			"path": [[shore.x, shore.y, world]]}))
		hurt_all(content, state, army, "cold", climate.thaw_harm, {"why": "thaw"}, events)
	return events


static func _turn_terrain(state: GameState, world: int, from: String, into: String, why: String) -> Array[GameEvent]:
	var map: WorldMap = state.worlds[world]
	if not map.palette.has(from):
		return []
	var old: int = map.palette.find(from)
	var changed: int = 0
	for index: int in map.tiles.size():
		if map.tiles[index] == old:
			map.set_terrain(Vector2i(index % map.width, floori(index / float(map.width))), into)
			changed += 1
	if changed == 0:
		return []
	return [GameEvent.make(GameEvent.TERRAIN_CHANGED, {"world": world, "why": why, "tiles": changed})]


## Every unit of [param army] loses [param percent] of its most hit points to [param type] harm.
static func hurt_all(content: ContentDB, state: GameState, army: ArmyState, type: String, percent: int,
		data: Dictionary, events: Array[GameEvent]) -> void:
	var losses: Dictionary[int, int] = {}
	for unit: UnitState in army.units:
		var def: UnitDef = Traits.fighting_def(content, army, unit)
		var share: float = share_for(def, type, percent)
		if share > 0.0:
			losses[unit.id] = ceili(def.hp * share / 100.0)
	hurt(content, state, army, losses, data, events)


## Takes [param losses] (unit id -> hit points) from [param army] and tells of it ([constant
## GameEvent.ARMY_WORN], with [param data]). Those it kills are gone; immortal units keep 1 hit point. An army
## whose commander dies is led by another commander in it, else left leaderless; an empty one is gone.
static func hurt(content: ContentDB, state: GameState, army: ArmyState, losses: Dictionary[int, int],
		data: Dictionary, events: Array[GameEvent]) -> void:
	var led: bool = not army.leaderless()
	var before: int = army.size()
	var survivors: Array[UnitState] = []
	for unit: UnitState in army.units:
		if losses.has(unit.id):
			unit.hp -= losses[unit.id]
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			if def != null and def.immortal:
				unit.hp = maxi(unit.hp, 1)
		if unit.hp > 0:
			survivors.append(unit)
	army.units = survivors
	Items.drop_from_dead(army)
	var told: Dictionary = {"army": army.id, "owner": army.owner, "pos": army.pos.to_dict(), "lost": before - survivors.size()}
	told.merge(data)
	events.append(GameEvent.make(GameEvent.ARMY_WORN, told))
	if survivors.is_empty() or (led and army.leaderless() and not Leadership.take_lead(content, army)):
		events.append(ConquestRules.leave_behind(state, army))
