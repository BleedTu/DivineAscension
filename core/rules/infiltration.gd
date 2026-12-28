class_name Infiltration
extends RefCounted
## The secret side of a cult ([Cult], [member CultDef.secrets]). Nobody but the cult sees any of it until something is discovered.
##
## - Every region has a corruption for each cult ([member RegionMap.Region.corruption]): hidden Chapels and cultists raise it each month; without
##   them it slowly fades.
## - A Chapel and a Smugglers' Cove are hidden sites ([member SiteState.hidden]): they stand in regions of others without control, give none, and
##   no rule but the cult's own knows of them. Each month they may be discovered, likelier with troops of others near; then they are sites like
##   any other.
## - Where a region is corrupted enough a cultist of the second level can go into a town of others ([method enter]) and win its people for the
##   cult, faster in a more corrupted region. Each month he may be discovered, likelier with troops of its ruler in the town. Then he dies, or
##   flees, likelier the more of the town is his; and garrison or commoners hunt him ([method _hunt]).
## - Once a large part of a town is his, it can be called to arms: when the month ends, before all battles, that part of its people attacks
##   its garrison from within, where no wall helps ([method rise]).

## Tenths of a percent.
const ALL: int = 1000


static func rules_of(content: ContentDB, state: GameState, player: int) -> CultDef.Secrets:
	var cult: CultDef = Cult.of(content, state.players[player]) if player >= 0 else null
	return cult.secrets if cult != null else null


## The corruption of the region of [param pos] by [param player], in tenths of a percent.
static func corruption_at(state: GameState, player: int, pos: WorldPos) -> int:
	var region: RegionMap.Region = Population.region_at(state, pos)
	return region.corruption[player] if region != null and region.corruption.has(player) else 0


## The cultist of [param player] in [param site], or null.
static func agent_in(site: SiteState, player: int) -> AgentState:
	for agent: AgentState in site.agents if site != null else [] as Array[AgentState]:
		if agent.player == player:
			return agent
	return null


# --- Going in and out ---

## The town of others beside [param army] or where it stands, that its cultist could go into, whatever speaks against it; null for none.
static func town_for(content: ContentDB, state: GameState, army: ArmyState) -> SiteState:
	var rules: CultDef.Secrets = rules_of(content, state, army.owner)
	if rules == null or army.leaderless() or not rules.spies.has(army.commander().def_id):
		return null
	for step: Vector2i in [Vector2i.ZERO] + Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var site: SiteState = state.site_at(WorldPos.at(army.pos.world, army.pos.cell + step))
		if site != null and site.owner != army.owner and not site.hidden and site.building == 0 and content.get_site(site.def_id).people > 0 \
				and Population.region_at(state, site.pos) != null:
			return site
	return null


## Why [param army] cannot go into [param site]; "" when it can.
static func refusal(content: ContentDB, state: GameState, army: ArmyState, site: SiteState) -> String:
	var rules: CultDef.Secrets = rules_of(content, state, army.owner)
	if rules == null or site == null:
		return Lang.t("There is no town of others beside him.")
	if army.size() > 1 or not army.captives.is_empty():
		return Lang.t("He has to go alone.")
	if agent_in(site, army.owner) != null:
		return Lang.t("One of yours is in there already.")
	var now: int = corruption_at(state, army.owner, site.pos)
	if now < rules.town_from * 10:
		return Lang.t("The region is not ready: %d%% of it is corrupted, it takes %d%%.") % [floori(now / 10.0), rules.town_from]
	return "" if army.ap > 0 and army.attack_target == null else Lang.t("No movement left this month.")


static func enter(state: GameState, army: ArmyState, site: SiteState) -> Array[GameEvent]:
	army.goal = null
	army.pos = site.pos.duplicate_pos()
	army.spend_all()
	state.armies.erase(army.id)
	ArmyState.moves += 1
	site.agents.append(AgentState.create(army.owner, army))
	return [GameEvent.make(GameEvent.AGENT_HID, {"player": army.owner, "site": site.id, "pos": site.pos.to_dict()})]


## The cultist of [param player] leaves [param site]. Returns his army beside it, or null when there is no room.
static func leave(content: ContentDB, state: GameState, site: SiteState, agent: AgentState) -> ArmyState:
	var at: WorldPos = site.pos.duplicate_pos() if site.owner == agent.player else beside(content, state, site.pos, agent.army)
	if at == null:
		return null
	site.agents.erase(agent)
	agent.army.pos = at
	agent.army.rest(content)
	state.armies[agent.army.id] = agent.army
	ArmyState.moves += 1
	return agent.army


## A tile beside [param pos] where [param army] can stand and no enemy of it does, without a site if there is one; null for none.
static func beside(content: ContentDB, state: GameState, pos: WorldPos, army: ArmyState) -> WorldPos:
	var costs: Dictionary[String, int] = Traits.walk_costs(content, army)
	var map: WorldMap = state.worlds[pos.world]
	var second: WorldPos = null
	for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var at: WorldPos = WorldPos.at(pos.world, pos.cell + step)
		if not map.in_bounds(at.cell) or not costs.has(map.terrain_at(at.cell)) or costs[map.terrain_at(at.cell)] <= 0 \
				or not ConquestRules.hostile_armies_at(content, state, at, army.owner).is_empty():
			continue
		if state.site_at(at) == null:
			return at
		second = at if second == null else second
	return second


# --- Month by month ---

static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	_send_home(content, state)
	for player: PlayerState in state.players:
		var rules: CultDef.Secrets = rules_of(content, state, player.id)
		if rules == null:
			continue
		_spread(content, state, player.id, rules)
	for site_id: int in state.site_ids_sorted().duplicate():
		var site: SiteState = state.get_site(site_id)
		if site == null:
			continue
		if site.hidden:
			_look_for_site(content, state, site, events)
		for agent: AgentState in site.agents.duplicate():
			_look_for_agent(content, state, site, agent, events)
	return events


## Chapels and cultists corrupt their regions and towns; where there are none any more it fades.
static func _spread(content: ContentDB, state: GameState, player: int, rules: CultDef.Secrets) -> void:
	var gains: Dictionary[Vector2i, int] = {}
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		var gain: int = 0
		var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls if site.owner == player and site.building == 0 else null
		if thralls != null:
			gain += thralls.corrupts
		var agent: AgentState = agent_in(site, player)
		if agent != null:
			gain += rules.agent_region
			agent.hold = mini(agent.hold + rules.agent_town + floori(corruption_at(state, player, site.pos) * rules.region_helps / 100.0), ALL)
		if gain > 0 and Population.region_at(state, site.pos) != null:
			var place: Vector2i = Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell))
			gains[place] = (gains[place] if gains.has(place) else 0) + gain
	for army: ArmyState in state.armies_of(player):
		if Veil.whispers(content, state, army) > 0 and Population.region_at(state, army.pos) != null:
			var place: Vector2i = Vector2i(army.pos.world, state.worlds[army.pos.world].regions.region_at(army.pos.cell))
			gains[place] = (gains[place] if gains.has(place) else 0) + rules.veil_corrupts
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for index: int in map.list.size() if map != null else 0:
			var region: RegionMap.Region = map.list[index]
			var place: Vector2i = Vector2i(world, index)
			if not gains.has(place) and not region.corruption.has(player):
				continue
			var now: int = region.corruption[player] if region.corruption.has(player) else 0
			now = clampi(now + gains[place], 0, ALL) if gains.has(place) else now - rules.fades
			if now > 0:
				region.corruption[player] = now
			else:
				region.corruption.erase(player)


## How likely hidden [param site] is discovered in a month, in percent.
static func site_risk(content: ContentDB, state: GameState, site: SiteState) -> int:
	var rules: CultDef.Secrets = rules_of(content, state, site.owner)
	if rules == null:
		return 100
	var near: Rect2i = Rect2i(site.pos.cell - Vector2i.ONE * rules.near, Vector2i.ONE * (rules.near * 2 + 1))
	var watched: bool = state.armies_within(site.pos.world, near).any(func(army: ArmyState) -> bool: return army.owner >= 0 and army.owner != site.owner)
	return rules.risk + (rules.risk_near if watched else 0)


static func _look_for_site(content: ContentDB, state: GameState, site: SiteState, events: Array[GameEvent]) -> void:
	if site.building > 0 or state.rng.range_int(1, 100) > site_risk(content, state, site):
		return
	site.hidden = false
	events.append(GameEvent.make(GameEvent.SECRET_SITE_FOUND, {"player": site.owner, "by": _lord_of(content, state, site.pos), "site": site.id, "pos": site.pos.to_dict()}))


## Whom the people around [param pos] obey; [constant GameState.NOBODY] for nobody.
static func _lord_of(content: ContentDB, state: GameState, pos: WorldPos) -> int:
	var map: RegionMap = Population.on(state, pos.world)
	return Population.commander_of(content, state, pos.world, map.region_at(pos.cell)) if map != null else GameState.NOBODY


## The soldiers of its holder in [param site].
static func _guards(state: GameState, site: SiteState) -> Array[ArmyState]:
	return state.armies_at(site.pos).filter(func(army: ArmyState) -> bool: return army.owner == site.owner)


## How likely the cultist of [param player] in [param site] is discovered in a month, in percent.
static func agent_risk(content: ContentDB, state: GameState, site: SiteState, player: int) -> int:
	var rules: CultDef.Secrets = rules_of(content, state, player)
	var soldiers: int = 0
	for army: ArmyState in _guards(state, site):
		soldiers += army.size()
	return rules.risk + mini(floori(soldiers / float(rules.risk_each)), rules.risk_troops)


static func _look_for_agent(content: ContentDB, state: GameState, site: SiteState, agent: AgentState, events: Array[GameEvent]) -> void:
	if state.players[agent.player].eliminated:
		site.agents.erase(agent)
		return
	if site.owner == agent.player:
		# The town is theirs now: he comes out.
		leave(content, state, site, agent)
		return
	if state.rng.range_int(1, 100) > agent_risk(content, state, site, agent.player):
		return
	var told: Dictionary = {"player": agent.player, "by": site.owner, "site": site.id, "pos": site.pos.to_dict(), "fled": false, "hunters": 0}
	var hold: int = agent.hold
	var free: ArmyState = leave(content, state, site, agent) if state.rng.range_int(1, 100) <= floori(hold / 10.0) else null
	if free == null:
		site.agents.erase(agent)
	else:
		told["fled"] = true
		told["hunters"] = _hunt(content, state, site, free)
	if site.owner >= 0:
		var turned: GameEvent = Relations.hostile_act(content, state, agent.player, site.owner, content.relation_site_taken)
		if turned != null:
			events.append(turned)
	events.append(GameEvent.make(GameEvent.AGENT_FOUND, told))


## A small army goes after [param prey]: soldiers of the garrison of [param site] if it can spare them, else commoners who take up arms. Their captain
## orders the attack at once; whoever they belong to may order otherwise. After some months they go home. Returns how many they are.
static func _hunt(content: ContentDB, state: GameState, site: SiteState, prey: ArmyState) -> int:
	var rules: CultDef.Secrets = rules_of(content, state, prey.owner)
	if site.owner < 0:
		return 0
	var posse: ArmyState = Builders.raise(content, state, site.pos, site.owner, content.get_unit(rules.captain))
	var from: ArmyState = null
	for army: ArmyState in _guards(state, site):
		if army != posse and army.size() > rules.hunters * 2 and (from == null or army.size() > from.size()):
			from = army
	if from != null:
		var going: Array[UnitState] = from.units.filter(func(unit: UnitState) -> bool: return unit.id != from.leader_id).slice(0, rules.hunters)
		from.units = from.units.filter(func(unit: UnitState) -> bool: return not going.has(unit))
		posse.units.append_array(going)
	else:
		_arm(content, state, site, posse, rules.hunters, rules.commoner)
	posse.posse = state.turn + rules.hunt_months
	posse.rest(content)
	posse.attack_target = prey.pos.duplicate_pos()
	posse.attack_order = state.new_id()
	return posse.size()


## Up to [param some] free people of the region of [param site] take up arms in [param army]. Returns how many.
static func _arm(content: ContentDB, state: GameState, site: SiteState, army: ArmyState, some: int, unit_id: String) -> int:
	var unit: UnitDef = content.get_unit(unit_id)
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	var race: String = Population.race_of(content, unit)
	var count: int = mini(some, region.free[race] if region != null and region.free.has(race) else 0)
	for _i: int in count:
		army.units.append(UnitState.create(state.new_id(), unit))
	if count > 0:
		region.free[race] -= count
	return count


## Those who hunted somebody long enough go home: commoners to their region, soldiers to the garrison.
static func _send_home(content: ContentDB, state: GameState) -> void:
	for army: ArmyState in state.owned_armies().duplicate():
		if army.posse == 0 or army.posse > state.turn or army.attack_target != null:
			continue
		var stay: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return unit.id != army.leader_id)
		var armed: Array[UnitState] = stay.filter(func(unit: UnitState) -> bool: return Cult.is_commoner(content, unit.def_id))
		Population.settle(content, state, army.pos, armed)
		stay = stay.filter(func(unit: UnitState) -> bool: return not armed.has(unit))
		var pos: WorldPos = army.pos.duplicate_pos()
		var owner: int = army.owner
		state.remove_army(army.id)
		if not stay.is_empty():
			Leadership.guard_on(state, pos, owner).units.append_array(stay)
			ArmyState.moves += 1


# --- The rising ---

## Why [param player] cannot call [param site] to arms; "" when they can.
static func call_refusal(content: ContentDB, state: GameState, site: SiteState, player: int) -> String:
	var agent: AgentState = agent_in(site, player)
	var rules: CultDef.Secrets = rules_of(content, state, player)
	if agent == null:
		return Lang.t("Nobody of yours is in there.")
	if agent.rises:
		return Lang.t("The knives are being sharpened already.")
	if agent.hold < rules.rises_from * 10:
		return Lang.t("Only %d%% of the town is yours; it takes %d%%.") % [floori(agent.hold / 10.0), rules.rises_from]
	return "" if site.owner < 0 or Relations.can_attack(content, state, player, site.owner) else Lang.t("You are at peace with its ruler.")


## How many would take up arms in [param site] for [param agent]: half of his share of the townspeople, as far as so many are free.
static func fighters(content: ContentDB, state: GameState, site: SiteState, agent: AgentState) -> int:
	var rules: CultDef.Secrets = rules_of(content, state, agent.player)
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	var race: String = Population.race_of(content, content.get_unit(rules.commoner))
	var most: int = floori(content.get_site(site.def_id).people * agent.hold * rules.fights / 100.0 / ALL)
	return mini(most, region.free[race] if region != null and region.free.has(race) else 0)


## The towns that were called rise: before the battles of the month, so nobody can prepare for it.
static func rise(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for site_id: int in state.site_ids_sorted().duplicate():
		var site: SiteState = state.get_site(site_id)
		for agent: AgentState in site.agents.duplicate() if site != null else [] as Array[AgentState]:
			if not agent.rises:
				continue
			agent.rises = false
			var rules: CultDef.Secrets = rules_of(content, state, agent.player)
			var some: int = fighters(content, state, site, agent)
			if site.owner == agent.player or rules == null or (site.owner >= 0 and not Relations.can_attack(content, state, agent.player, site.owner)):
				continue
			var army: ArmyState = leave(content, state, site, agent)
			if army == null:
				continue
			_arm(content, state, site, army, some, rules.commoner)
			while Leadership.used(content, army) > Leadership.of(content, army) and army.size() < 1000:
				army.units.append(UnitState.create(state.new_id(), content.get_unit(rules.helper)))
			army.rest(content)
			army.within = true
			army.attack_target = site.pos.duplicate_pos()
			army.attack_order = 0
			events.append(GameEvent.make(GameEvent.TOWN_RISES, {"player": agent.player, "by": site.owner, "site": site.id, "count": army.size(), "pos": site.pos.to_dict()}))
	return events


## After the battles: nobody attacks from within any more.
static func risen(state: GameState) -> void:
	for army: ArmyState in state.owned_armies():
		army.within = false
