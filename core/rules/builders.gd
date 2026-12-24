class_name Builders
extends RefCounted
## Builders (units with "builder" in data/units.json): commanders who lead a crew of workmen instead of troops. Only they
## put up buildings ([BuildCommand]) and enlarge those with workers ([GrowCommand]), and the work goes on only in months
## that end with a builder of its holder on the spot; settlements grow by themselves.
##
## A builder leads no troops ([Leadership]: none, and nobody can be handed over), attacks nobody ([MovementRules]), takes no
## sites ([ConquestRules]), casts no rituals and is none of the leaders ([Classes]). The crew are free people of the region
## where the builder is recruited ([member UnitDef.people]); they are free again where the builder is dismissed
## ([DismissUnitsCommand]) and lost with a builder who is killed.


## Whether [param army] is a builder with their crew.
static func leads(content: ContentDB, army: ArmyState) -> bool:
	if army == null or army.owner < 0 or army.leaderless():
		return false
	var leader: UnitState = army.commander()
	var def: UnitDef = content.get_unit(leader.def_id) if leader != null else null
	return def != null and def.builder


## Whether there is work for a builder at [param site]: it is being put up, or a building with workers enlarged.
static func work_at(content: ContentDB, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	return site.building > 0 or (site.growing > 0 and def != null and def.workers > 0)


## How many months of work are left at [param site]; 0 when nothing is built or enlarged there.
static func months_left(content: ContentDB, site: SiteState) -> int:
	return maxi(site.building, site.growing) if work_at(content, site) else 0


## The builder of its holder who stands at [param site], or null.
static func at(content: ContentDB, state: GameState, site: SiteState) -> ArmyState:
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == site.owner and leads(content, army):
			return army
	return null


## Whether the work at [param site] stands still because no builder is there.
static func missing_at(content: ContentDB, state: GameState, site: SiteState) -> bool:
	return work_at(content, site) and at(content, state, site) == null


## Every player starts with the builders of their faction at home ([member FactionDef.start_builders]), whose crews come
## from elsewhere.
static func start(content: ContentDB, state: GameState) -> void:
	for player: PlayerState in state.players:
		var home: SiteState = state.get_site(player.home_site)
		var faction: FactionDef = content.get_faction(player.faction_id)
		if home == null or faction == null or player.npc:
			continue
		for unit_id: String in faction.start_builders:
			raise(content, state, home.pos, player.id, content.get_unit(unit_id))


## A new army of [param player] at [param pos] led by commander [param unit], alone.
static func raise(content: ContentDB, state: GameState, pos: WorldPos, player: int, unit: UnitDef) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = player
	army.pos = pos.duplicate_pos()
	var leader: UnitState = UnitState.create(state.new_id(), unit)
	army.units.append(leader)
	army.leader_id = leader.id
	army.rest(content)
	state.armies[army.id] = army
	return army
