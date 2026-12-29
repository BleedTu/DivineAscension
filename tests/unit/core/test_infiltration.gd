extends GutTest
## The secret side of the cult ([Infiltration]): hidden sites, corruption, cultists in towns, discovery, and towns that rise.

var core: GameCore
var state: GameState
var content: ContentDB
var rules: CultDef.Secrets
var town: SiteState
var spy: ArmyState


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.fog = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	rules = Infiltration.rules_of(content, state, 0)
	for site: SiteState in state.sites_on(0):
		if town == null and site.def_id == "village" and Infiltration.beside(content, state, site.pos, state.armies_of(0)[0]) != null:
			town = site
	town.owner = 1
	for army: ArmyState in state.armies_at(town.pos).duplicate():
		state.remove_army(army.id)
	spy = Builders.raise(content, state, town.pos, 0, content.get_unit("tentacle_cultist"))
	spy.pos = Infiltration.beside(content, state, town.pos, spy)
	for resource: String in ["gold", "wood", "stone", "iron", "blue_gems"]:
		state.players[0].resources[resource] = 500


func after_each() -> void:
	town = null


func _region() -> RegionMap.Region:
	return Population.region_at(state, town.pos)


func _hide() -> AgentState:
	_region().corruption[0] = 300
	assert_true(core.submit(InfiltrateCommand.create(0, InfiltrateCommand.ENTER, town.id, spy.id)).ok)
	return Infiltration.agent_in(town, 0)


## A finished hidden site of the cult in the town's region.
func _secret(kind: String) -> SiteState:
	var map: RegionMap = state.worlds[0].regions
	state.fog = false
	for cell: Vector2i in BuildCommand.places(content, state, 0, 0, content.get_site(kind)):
		if map.region_at(cell) == map.region_at(town.pos.cell) and maxi(absi(cell.x - town.pos.cell.x), absi(cell.y - town.pos.cell.y)) > 1:
			var site: SiteState = SiteState.create(state.new_id(), content.get_site(kind), WorldPos.at(0, cell))
			site.owner = 0
			site.hidden = true
			state.sites[site.id] = site
			return site
	return null


# --- Hidden sites ---

func test_they_stand_in_regions_of_others_and_nobody_sees_them() -> void:
	state.fog = false
	assert_false(Population.obey(content, state, 0, town.pos))
	var chapel: SiteState = _secret("fishermens_chapel")
	assert_not_null(chapel)
	assert_eq(BuildCommand.refusal_at(content, state, 0, chapel.pos, content.get_site("drowned_pens")), "There is a site on this tile already.")
	for fog: bool in [false, true]:
		state.fog = fog
		assert_eq(Sight.known_owner(content, state, 1, chapel), Sight.UNKNOWN)
		assert_eq(Sight.known_owner(content, state, 0, chapel), 0)
	assert_false(state.sites_on(0).has(chapel), "no rule knows of it")
	assert_true(state.sites_on(0, true).has(chapel))
	assert_false(RegionControl.sites_in(content, state, 0, state.worlds[0].regions.region_at(chapel.pos.cell)).has(chapel))
	assert_eq(RegionControl.parts_at(content, state, 0, 0, chapel.pos.cell, null, false).held, 0, "it gives no control away")
	var foe: ArmyState = TestFixtures.add_army(core, 1, chapel.pos.cell, {"captain": 1, "militia": 5})
	ConquestRules.enter(content, state, foe)
	assert_eq(chapel.owner, 0, "whoever walks over it notices nothing")
	Sight.explore(content, state, 1)
	assert_false(state.players[1].known_sites.has(chapel.id))
	chapel.hidden = false
	ConquestRules.enter(content, state, foe)
	assert_eq(chapel.owner, 1)


func test_what_is_built_in_secret_is_hidden_from_the_start() -> void:
	state.fog = false
	var builder: ArmyState = state.armies_of(0).filter(func(army: ArmyState) -> bool: return Builders.leads(content, army))[0]
	var cells: Array[Vector2i] = BuildCommand.places(content, state, 0, 0, content.get_site("smugglers_cove"))
	assert_gt(cells.size(), 5)
	builder.pos = WorldPos.at(0, cells[0])
	builder.rest(content)
	assert_gt(Ships.wet_sides(content, state, builder.pos), 0)
	assert_true(core.submit(BuildCommand.create(0, builder.id, "smugglers_cove")).ok)
	var cove: SiteState = state.site_at(builder.pos)
	assert_true(cove.hidden)
	cove.building = 0
	builder.rest(content)
	assert_true(core.submit(BuildShipCommand.create(0, cove.id, "ship")).ok, "a dock")
	assert_eq(Cult.home_at(content, state, cove.pos, 0), cove, "captives are held there")


func test_a_chapel_corrupts_and_without_it_the_region_recovers() -> void:
	_secret("fishermens_chapel")
	for _month: int in 10:
		Infiltration._spread(content, state, 0, rules)
	assert_eq(Infiltration.corruption_at(state, 0, town.pos), 300, "3 percent a month")
	for site: SiteState in state.sites_of(0):
		if site.hidden:
			state.remove_site(site.id)
	for _month: int in 10:
		Infiltration._spread(content, state, 0, rules)
	assert_eq(Infiltration.corruption_at(state, 0, town.pos), 200)
	var again: GameState = GameState.from_dict(state.to_dict())
	assert_eq(Infiltration.corruption_at(again, 0, town.pos), 200)


func test_troops_near_make_discovery_likelier() -> void:
	var chapel: SiteState = _secret("fishermens_chapel")
	for army: ArmyState in state.armies.values():
		if army.pos.world == 0 and army.owner > 0:
			state.remove_army(army.id)
	assert_eq(Infiltration.site_risk(content, state, chapel), 5)
	TestFixtures.add_army(core, 1, chapel.pos.cell + Vector2i(1, 1), {"captain": 1})
	assert_eq(Infiltration.site_risk(content, state, chapel), 10)
	var events: Array[GameEvent] = []
	while chapel.hidden:
		Infiltration._look_for_site(content, state, chapel, events)
	assert_eq(events.size(), 1)


# --- In a town ---

func test_he_needs_a_corrupted_region_and_goes_alone() -> void:
	assert_eq(Infiltration.town_for(content, state, spy), town)
	_region().corruption[0] = 299
	assert_eq(Infiltration.refusal(content, state, spy, town), "The region is not ready: 29% of it is corrupted, it takes 30%.")
	_region().corruption[0] = 300
	spy.units.append(UnitState.create(state.new_id(), content.get_unit("undead_servant")))
	assert_eq(Infiltration.refusal(content, state, spy, town), "He has to go alone.")
	spy.units.pop_back()
	assert_eq(Infiltration.refusal(content, state, spy, town), "")
	var lesser: ArmyState = Builders.raise(content, state, spy.pos, 0, content.get_unit("lesser_cultist"))
	assert_null(Infiltration.town_for(content, state, lesser), "only those of the second level")


func test_he_vanishes_and_wins_the_town_month_by_month() -> void:
	var agent: AgentState = _hide()
	assert_not_null(agent)
	assert_null(state.get_army(spy.id))
	assert_false(state.armies_at(town.pos).has(spy))
	Infiltration._spread(content, state, 0, rules)
	assert_eq(agent.hold, 40 + 15, "4 percent, and 5 percent of the region's 30")
	assert_eq(Infiltration.corruption_at(state, 0, town.pos), 320)
	var again: SiteState = SiteState.from_dict(town.to_dict())
	assert_eq(again.agents[0].hold, 55)
	assert_eq(again.agents[0].army.commander().def_id, "tentacle_cultist")
	assert_true(core.submit(InfiltrateCommand.create(0, InfiltrateCommand.LEAVE, town.id)).ok)
	assert_eq(state.get_army(spy.id), spy)
	assert_eq(town.agents.size(), 0)


func test_soldiers_in_the_town_find_him_sooner() -> void:
	_hide()
	assert_eq(Infiltration.agent_risk(content, state, town, 0), 5)
	var guard: ArmyState = TestFixtures.add_army(core, 1, town.pos.cell, {"captain": 1, "militia": 24})
	assert_eq(Infiltration.agent_risk(content, state, town, 0), 10)
	for _more: int in 200:
		guard.units.append(UnitState.create(state.new_id(), content.get_unit("militia")))
	assert_eq(Infiltration.agent_risk(content, state, town, 0), 20)


func test_discovered_he_dies_or_flees_and_is_hunted() -> void:
	state.turn = 5
	var fled: int = 0
	var died: int = 0
	for _try: int in 60:
		spy.pos = Infiltration.beside(content, state, town.pos, spy)
		state.armies[spy.id] = spy
		spy.rest(content)
		_region().free["human"] = 100
		var agent: AgentState = _hide()
		agent.hold = 500
		var events: Array[GameEvent] = []
		while events.is_empty():
			Infiltration._look_for_agent(content, state, town, agent, events)
		assert_eq(town.agents.size(), 0)
		var hunters: Array[ArmyState] = state.armies_at(town.pos).filter(func(army: ArmyState) -> bool: return army.posse > 0)
		if state.get_army(spy.id) == null:
			died += 1
			assert_eq(hunters.size(), 0)
			continue
		fled += 1
		assert_eq(hunters.size(), 1)
		assert_eq(hunters[0].size(), 9, "eight and a captain")
		assert_true(hunters[0].attack_target.equals(spy.pos))
		assert_eq(_region().free["human"], 92, "commoners took up arms")
		hunters[0].attack_target = null
		hunters[0].posse = state.turn
		Infiltration._send_home(content, state)
		assert_eq(_region().free["human"], 100, "and went home")
		assert_eq(state.armies_at(town.pos).size(), 0)
	assert_between(fled, 15, 45, "half of the town was his")
	assert_gt(died, 10)


func test_a_garrison_that_can_spare_them_sends_soldiers() -> void:
	var guard: ArmyState = TestFixtures.add_army(core, 1, town.pos.cell, {"captain": 1, "dawn_swordsman": 30})
	spy.rest(content)
	var free: int = _region().free_people()
	assert_eq(Infiltration._hunt(content, state, town, spy), 9)
	assert_eq(guard.size(), 23)
	assert_eq(_region().free_people(), free)
	var posse: ArmyState = state.armies_at(town.pos).filter(func(army: ArmyState) -> bool: return army.posse > 0)[0]
	assert_eq(ArmyState.from_dict(posse.to_dict()).posse, posse.posse)


# --- The rising ---

func test_a_town_that_is_half_his_can_be_called_to_arms() -> void:
	var agent: AgentState = _hide()
	_region().free["human"] = 400
	agent.hold = 490
	assert_false(core.submit(InfiltrateCommand.create(0, InfiltrateCommand.CALL, town.id)).ok)
	agent.hold = 1000
	assert_eq(Infiltration.fighters(content, state, town, agent), 50, "half of the hundred villagers")
	assert_true(core.submit(InfiltrateCommand.create(0, InfiltrateCommand.CALL, town.id)).ok)
	assert_true(agent.rises)
	TestFixtures.add_army(core, 1, town.pos.cell, {"captain": 1, "militia": 6})
	var events: Array[GameEvent] = Infiltration.rise(content, state)
	assert_eq(events[0].type, GameEvent.TOWN_RISES)
	assert_eq(spy.count_of("militia"), 50)
	assert_lte(Leadership.used(content, spy), Leadership.of(content, spy), "with cultists enough to lead them")
	assert_eq(_region().free["human"], 350)
	assert_eq(Battle.Setting.at(content, state, town.pos, [spy]).layout_id, "", "no wall helps")
	ConquestRules.resolve_attacks(content, state)
	Infiltration.risen(state)
	assert_eq(town.owner, 0)
	assert_false(spy.within)


func test_a_whole_month_with_it() -> void:
	var agent: AgentState = _hide()
	agent.hold = 800
	_region().free["human"] = 400
	assert_true(core.submit(InfiltrateCommand.create(0, InfiltrateCommand.CALL, town.id)).ok)
	var event: Command = CommandCodec.from_dict(InfiltrateCommand.create(0, InfiltrateCommand.CALL, town.id).to_dict())
	assert_eq((event as InfiltrateCommand).site_id, town.id)
	for player: int in 2:
		assert_true(core.submit(EndTurnCommand.create(player)).ok)
	assert_eq(town.owner, 0, "nobody defended it")
	assert_not_null(state.get_army(spy.id))


func test_towers_can_be_built_in_the_leviathan_by_its_owner_only() -> void:
	var setup: GameSetup = GameSetup.create(7, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.roaming = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	var game: GameState = GameCore.new_game(content, setup).state
	for resource: String in ["gold", "wood", "stone"]:
		game.players[1].resources[resource] = 500
	var inside: int = game.leviathan.world
	var at: WorldPos = WorldPos.at(inside, Vector2i(3, 3))
	Leviathan._take(game, 0)
	assert_eq(BuildCommand.refusal_at(content, game, 1, at, content.get_site("guard_tower")), "It obeys somebody else.")
	Leviathan._take(game, 1)
	assert_eq(BuildCommand.refusal_at(content, game, 1, at, content.get_site("guard_tower")), "")
	assert_eq(BuildCommand.places(content, game, 1, inside, content.get_site("guard_tower")).size(), 9)
	assert_ne(BuildCommand.refusal_at(content, game, 1, at, content.get_site("farm")), "", "a farm needs its own ground")
