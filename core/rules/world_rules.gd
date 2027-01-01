class_name WorldRules
extends RefCounted
## The rules that differ from world to world (data/worlds.json "rules"): income, healing and lair growth; and
## burning ground (terrain with burn_percent, such as lava).
## Every monthly step asks here for the world it is resolving, so each world keeps its own rules.


## The def a world of the game was made from; null for hand-made maps in tests and tools.
static func def_of(content: ContentDB, state: GameState, world: int) -> WorldDef:
	if world < 0 or world >= state.worlds.size():
		return null
	return content.get_world(state.worlds[world].def_id)


## What [param site] pays its owner each month, by resource: nothing while it is being built or has no workers
## ([method Population.works]), else [method full_income], less when its workers are hungry or its upkeep is not paid
## ([method Provision.output_percent]).
static func site_income(content: ContentDB, state: GameState, site: SiteState, faction: FactionDef = null) -> Dictionary[String, int]:
	if not Population.works(content, state, site) or Gatherers.at_work(state, site):
		return {}
	var paid: Dictionary[String, int] = full_income(content, state, site, faction)
	var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls if not paid.is_empty() else null
	if thralls != null:
		var loads: int = Cult.loads(thralls, site)
		if loads == 0:
			return {}
		for resource_id: String in paid:
			paid[resource_id] *= loads
	var percent: int = Provision.output_percent(content, state, site)
	if percent < 100:
		for resource_id: String in paid:
			paid[resource_id] = floori(paid[resource_id] * percent / 100.0)
	return paid


## What [param site] pays each month when it works, by resource, after its world's income rule and by the ground around it
## ([Yields]). With [param faction], what that faction gathers there is added.
static func full_income(content: ContentDB, state: GameState, site: SiteState, faction: FactionDef = null) -> Dictionary[String, int]:
	return income_on(content, state, content.get_site(site.def_id), site.pos, site.worked, faction)


## The same for a site of kind [param def] that stands, or would stand, at [param pos]; [param viewer]: as far as that player
## knows the ground there.
static func income_on(content: ContentDB, state: GameState, def: SiteDef, pos: WorldPos, worked: int = 0, faction: FactionDef = null,
		viewer: int = GameState.NOBODY) -> Dictionary[String, int]:
	var paid: Dictionary[String, int] = {}
	if def == null:
		return paid
	var world: WorldDef = def_of(content, state, pos.world)
	var amounts: Dictionary[String, int] = def.income_after(worked)
	if faction != null:
		var gathered: Dictionary[String, int] = faction.gathered_at(def.id)
		for resource_id: String in gathered:
			amounts[resource_id] = (amounts[resource_id] if amounts.has(resource_id) else 0) + gathered[resource_id]
	if def.fishing > 0:
		var caught: Dictionary[String, int] = Fishing.catch_of(content, state, pos, def, viewer)
		for resource_id: String in caught:
			amounts[resource_id] = (amounts[resource_id] if amounts.has(resource_id) else 0) + caught[resource_id]
	var ground: int = Yields.percent(content, state, pos, def, viewer)
	for resource_id: String in amounts:
		paid[resource_id] = world.scale_income(resource_id, amounts[resource_id]) if world != null else amounts[resource_id]
		if ground != 100:
			paid[resource_id] = roundi(paid[resource_id] * ground / 100.0)
	return paid


## Units standing on burning ground (data/terrain.json burn_percent) lose that share of their maximum hit
## points; those it kills are gone (an army whose commander burns is left leaderless, an empty one is gone).
## Immortal units keep 1 hit point. Resolved once a month, after healing.
static func burn(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	# Most worlds have no ground that burns.
	var burning: Array[bool] = []
	for map: WorldMap in state.worlds:
		burning.append(Array(map.palette).any(func(terrain_id: String) -> bool:
			return content.get_terrain(terrain_id) != null and content.get_terrain(terrain_id).burn_percent > 0))
	for army: ArmyState in state.all_armies():
		if army.pos.world < 0 or army.pos.world >= state.worlds.size() or not burning[army.pos.world]:
			continue
		var terrain: TerrainDef = content.get_terrain(state.worlds[army.pos.world].terrain_at(army.pos.cell))
		if terrain == null or terrain.burn_percent <= 0:
			continue
		var led: bool = not army.leaderless() and army.commander() != null
		var lost: int = 0
		var survivors: Array[UnitState] = []
		for unit: UnitState in army.units:
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			var max_hp: int = def.hp if def != null else maxi(unit.hp, 1)
			unit.hp -= maxi(ceili(max_hp * terrain.burn_percent / 100.0), 1)
			if def != null and def.immortal:
				unit.hp = maxi(unit.hp, 1)
			if unit.hp > 0:
				survivors.append(unit)
			else:
				lost += 1
		var fallen_leader: bool = led and not survivors.has(army.commander())
		army.units = survivors
		Items.drop_from_dead(army)
		events.append(GameEvent.make(GameEvent.ARMY_BURNED, {"army": army.id, "owner": army.owner, "pos": army.pos.to_dict(),
			"terrain": terrain.id, "lost": lost, "hurt": survivors.size()}))
		if army.is_empty() or (fallen_leader and not Leadership.take_lead(content, army)):
			events.append(ConquestRules.leave_behind(state, army))
	return events


## Percent of maximum hit points units on [param world] regain each month.
static func heal_percent(content: ContentDB, state: GameState, world: int) -> int:
	var def: WorldDef = def_of(content, state, world)
	return def.heal_percent if def != null and def.heal_percent >= 0 else content.heal_percent


## Months of growth lairs on [param world] gain each month.
static func lair_speed(content: ContentDB, state: GameState, world: int) -> int:
	var def: WorldDef = def_of(content, state, world)
	return def.lair_speed if def != null else 1
