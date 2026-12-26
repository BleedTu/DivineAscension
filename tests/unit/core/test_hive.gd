extends GutTest
## How the Carapace Legion lives and grows ([Hive]): queens and eggs, food, farms and hunts, new nests and spires, abandoned nests and lone squads.

var core: GameCore
var state: GameState
var swarm: SwarmDef
var hive: HiveDef
var below: int


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	state.roaming = true
	swarm = Swarm.band_of(core.content).swarm
	hive = swarm.hive
	below = state.world_index_of("underwater")
	# Nobody disturbs them.
	for army: ArmyState in state.armies_on(below).duplicate():
		if army.owner >= 0 or (army.band != null and not Swarm.leads(core.content, army)):
			state.remove_army(army.id)


func _homes() -> Array[SiteState]:
	return Swarm.homes_of(state, swarm, below)


func _nests() -> Array[SiteState]:
	return Hive._nests(swarm, _homes())


func _sites(kind: String) -> Array[SiteState]:
	return state.sites_on(below).filter(func(site: SiteState) -> bool: return site.def_id == kind)


func _bands(kind: String) -> Array[ArmyState]:
	return state.armies_of(GameState.NEUTRAL, true).filter(func(army: ArmyState) -> bool: return army.band != null and army.band.def_id == kind)


func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = Swarm.month_passed(core.content, state, [] as Array[GameEvent])
	events.append_array(Hive.month_passed(core.content, state))
	for army: ArmyState in state.armies.values():
		army.rest(core.content)
	state.turn += 1
	return events


func _soldiers(army: ArmyState) -> int:
	return army.units.filter(func(unit: UnitState) -> bool: return unit.def_id != hive.queen).size()


func test_every_nest_has_a_queen_eggs_and_food_and_lone_squads_look_for_one() -> void:
	assert_gt(_nests().size(), 1)
	for nest: SiteState in _nests():
		assert_true(Hive.has_queen(hive, Bands.guard_of(state, nest)))
		assert_eq([nest.eggs, nest.store], [hive.eggs_start, hive.food_start])
	assert_eq(_bands(hive.squad).size(), _nests().size() * hive.squads_each)
	assert_gt(_sites(hive.abandoned).size(), 0)


func test_eggs_hatch_only_for_food_and_only_a_queen_lays_them() -> void:
	var nest: SiteState = _nests()[0]
	var guard: ArmyState = Bands.guard_of(state, nest)
	nest.store = 0
	var before: int = guard.units.size()
	Hive.month_passed(core.content, state)
	assert_eq(guard.units.size(), before, "without food nothing hatches")
	assert_eq(nest.eggs, hive.eggs_start + hive.laid)
	nest.store = 500
	nest.eggs = 3
	guard.units = guard.units.filter(func(unit: UnitState) -> bool: return unit.def_id != hive.queen)
	before = guard.units.size()
	Hive.month_passed(core.content, state)
	assert_eq(guard.units.size(), before + 3)
	assert_eq(nest.eggs, 0)
	assert_eq(nest.def_id, hive.abandoned, "no queen and no eggs: nobody stays")
	assert_eq(guard.band.def_id, hive.squad)


func test_farms_feed_the_nest_and_whoever_takes_one_starves_it() -> void:
	for _step: int in 14:
		_month()
	assert_gt(_sites(hive.farm).size(), 1)
	var farm: SiteState = _sites(hive.farm)[0]
	var nest: SiteState = Hive._nearest(_nests(), farm.pos)
	var before: int = nest.eaten
	Hive._harvest(state, hive, below, _nests())
	var full: int = nest.eaten - before
	assert_gt(full, 0)
	farm.owner = 0
	before = nest.eaten
	Hive._harvest(state, hive, below, _nests())
	assert_eq(nest.eaten - before, full - hive.farm_food)


func test_a_hungry_nest_raids_the_coasts_and_a_fed_one_does_not() -> void:
	var nest: SiteState = _nests()[0]
	nest.eggs = hive.eggs_most
	nest.store = 0
	assert_true(Hive.raids(core.content, nest))
	nest.store = hive.hungry
	assert_false(Hive.raids(core.content, nest))


func test_what_a_nest_does_not_need_walks_to_a_spire() -> void:
	var nest: SiteState = _nests()[0]
	nest.store = 0
	var guard: ArmyState = Bands.guard_of(state, nest)
	for _one: int in hive.keep + hive.group:
		guard.units.append(UnitState.create(state.new_id(), core.content.get_unit("carapace_skitterer")))
	Hive.month_passed(core.content, state)
	assert_eq(_bands(hive.warband).size(), 1)
	assert_eq(_soldiers(guard), hive.keep)
	var spire: ArmyState = Bands.guard_of(state, state.get_site(_bands(hive.warband)[0].band.home))
	var arrived: bool = false
	for _step: int in 30:
		_month()
		arrived = arrived or _bands(hive.warband).is_empty()
	assert_not_null(spire)
	assert_true(arrived)


func test_after_two_years_a_new_queen_founds_a_nest() -> void:
	var before: int = _nests().size()
	var old: int = _sites(hive.abandoned).size()
	var founded: int = 0
	var saved: bool = false
	for _step: int in 70:
		for nest: SiteState in _nests():
			nest.store = maxi(nest.store, 40)
		for event: GameEvent in _month():
			if event.type == GameEvent.CAMP_FOUNDED and state.get_site(DictRead.get_int(event.data, "site")).def_id == swarm.nests[0]:
				founded += 1
				assert_gte(state.turn, hive.royal_months)
		if not saved and not _bands(hive.queen_band).is_empty():
			saved = true
			var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
			assert_eq(GameCore.from_save_dict(core.content, parsed).state.checksum(), state.checksum())
	assert_true(saved)
	assert_gt(founded, 0)
	assert_eq(_nests().size(), before + founded)
	assert_lt(_sites(hive.abandoned).size(), old, "an abandoned nest first")
	assert_lte(Hive.queens_on(state, hive, below), Bands._most(core.content, state, below, hive.queens_most))


func test_a_herald_raises_a_spire_for_a_nest_without_one() -> void:
	var nest: SiteState = _nests()[0]
	var herald: SiteState = null
	for site: SiteState in _homes():
		var guard: ArmyState = Bands.guard_of(state, site)
		if guard != null and guard.units.any(func(unit: UnitState) -> bool: return unit.def_id == swarm.herald):
			herald = site
	for site: SiteState in _homes():
		if site.def_id == swarm.spire and site != herald and Bands._gap(site.pos, nest.pos) <= hive.spire_gap:
			site.owner = 0
	if Bands._gap(herald.pos, nest.pos) <= hive.spire_gap:
		nest = _nests()[1]
		for site: SiteState in _homes():
			if site.def_id == swarm.spire and site != herald and Bands._gap(site.pos, nest.pos) <= hive.spire_gap:
				site.owner = 0
	var spires: int = _homes().filter(func(site: SiteState) -> bool: return site.def_id == swarm.spire).size()
	nest.store = 1000
	for _step: int in 40:
		Hive._ritual(core.content, state, Swarm.band_of(core.content), below, _homes())
	assert_eq(_homes().filter(func(site: SiteState) -> bool: return site.def_id == swarm.spire).size(), spires + 1)
	assert_eq(nest.store, 1000 - hive.ritual_food)


func test_patrols_hunt_animals_and_bring_the_meat() -> void:
	var spire: SiteState = _homes().filter(func(site: SiteState) -> bool: return site.def_id == swarm.spire)[0]
	var patrol: ArmyState = Swarm._leave(core.content, state, swarm.patrol, spire, Bands.guard_of(state, spire), Bands.guard_of(state, spire).units.slice(0, 20))
	patrol.band.mark = spire.id
	var at: WorldPos = null
	for cell: Vector2i in Hive._around(spire.pos.cell, 1, 1):
		if Hive._is_free(state, WorldPos.at(below, cell), swarm.ground):
			at = WorldPos.at(below, cell)
	var prey: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, at.cell, {"glass_swarm": 2}, below)
	prey.band = BandState.create("glass_swarms", -1, BandState.WANDER)
	var eaten: int = 0
	for nest: SiteState in _nests():
		eaten += nest.eaten
	Hive.hunt(core.content, state, swarm, patrol, _homes(), {})
	assert_null(state.get_army(prey.id))
	assert_gt(patrol.band.food, 0)
	Hive.bring(swarm, _homes(), patrol, spire.pos)
	var now: int = 0
	for nest: SiteState in _nests():
		now += nest.eaten
	assert_gt(now, eaten)


func test_whoever_takes_a_nest_eats_its_eggs() -> void:
	var nest: SiteState = _nests()[0]
	state.remove_army(Bands.guard_of(state, nest).id)
	var army: ArmyState = TestFixtures.add_army(core, 0, nest.pos.cell, {"naga_guard": 5}, below)
	var food: int = state.players[0].resources["food"]
	var events: Array[GameEvent] = ConquestRules.enter(core.content, state, army)
	assert_eq(events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.EGGS_TAKEN).size(), 1)
	assert_eq(state.players[0].resources["food"], food + hive.eggs_start)
	assert_eq([nest.eggs, nest.store, nest.royal], [0, 0, 0])
