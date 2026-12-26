extends GutTest
## The Naga as a people: who lives on the terraces, who follows the Queen, and the Trident they lost.

var core: GameCore
var state: GameState
var naga: PlayerState
var below: int


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	naga = NpcFactions.seat_of(state, "naga")
	below = state.world_index_of("underwater")


func _sites(kind: String) -> Array[SiteState]:
	return state.sites_on(below).filter(func(site: SiteState) -> bool: return site.def_id == kind)


func _count(unit_id: String) -> int:
	var count: int = 0
	for army: ArmyState in state.armies_of(naga.id, true):
		for unit: UnitState in army.units:
			count += 1 if unit.def_id == unit_id else 0
	return count


func _kill(unit_id: String) -> void:
	for army: ArmyState in state.armies_of(naga.id, true):
		army.units = army.units.filter(func(unit: UnitState) -> bool: return unit.def_id != unit_id)
		if army.units.is_empty():
			state.remove_army(army.id)


func _free_naga() -> int:
	var free: int = 0
	for region: RegionMap.Region in state.worlds[below].regions.list:
		free += region.free["naga"] if region.free.has("naga") else 0
	return free


func test_naga_live_where_their_sites_are_and_nobody_else_beneath_the_sea() -> void:
	var map: RegionMap = state.worlds[below].regions
	var palace: RegionMap.Region = Population.region_at(state, _sites("naga_palace")[0].pos)
	assert_not_null(palace)
	assert_gte(palace.free["naga"], 100)
	assert_gt(palace.elites["naga"], 0, "elders")
	assert_eq(Population.main_race(palace), "naga")
	for region: RegionMap.Region in map.list:
		assert_eq(region.free.keys().filter(func(race: String) -> bool: return race != "naga"), [], "nobody else")
		assert_eq(region.ocean, region.free.is_empty())
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var loaded: GameCore = GameCore.from_save_dict(core.content, parsed)
	assert_eq(loaded.state.checksum(), state.checksum())
	assert_not_null(Population.region_at(loaded.state, _sites("naga_palace")[0].pos))


func test_there_are_three_princesses_a_temple_near_the_palace_and_one_hidden_trident() -> void:
	assert_eq(_count("naga_queen"), 1)
	assert_eq(_count("naga_princess"), 3)
	assert_eq(_sites("temple_of_neptune").size(), 1)
	var hidden: PackedStringArray = PackedStringArray()
	for site: SiteState in state.sites.values():
		if not site.treasure.is_empty():
			hidden.append(site.def_id)
	assert_eq(hidden, PackedStringArray(["sunken_city"]))


func test_their_soldiers_come_from_their_people() -> void:
	var faction: FactionDef = core.content.get_faction("naga")
	var before: int = _free_naga()
	assert_true(NpcFactions.take_people(core.content, state, naga, faction, 30))
	assert_eq(_free_naga(), before - 30)
	assert_false(NpcFactions.take_people(core.content, state, naga, faction, before), "not so many are left")
	assert_eq(_free_naga(), before - 30, "and then nobody goes")


func test_a_princess_follows_the_queen_and_without_any_the_dynasty_falls() -> void:
	_kill("naga_queen")
	var events: Array[GameEvent] = Dynasty.month_passed(core.content, state)
	assert_eq(events[0].type, GameEvent.QUEEN_FELL)
	assert_true(Dynasty.empty(naga))
	var crowned: bool = false
	for _month: int in 5:
		state.turn += 1
		for event: GameEvent in Dynasty.month_passed(core.content, state):
			crowned = crowned or event.type == GameEvent.QUEEN_CROWNED
	assert_true(crowned)
	assert_eq(_count("naga_queen"), 1)
	assert_eq(_count("naga_princess"), 2)
	var court: ArmyState = Dynasty.holders(state, naga.id, "naga_queen")[0]
	assert_eq(court.pos.cell, _sites("naga_palace")[0].pos.cell, "crowned at the palace")
	assert_eq(court.commander().def_id, "naga_queen", "and she leads there")
	_kill("naga_queen")
	_kill("naga_princess")
	events = Dynasty.month_passed(core.content, state)
	assert_eq(events[0].type, GameEvent.DYNASTY_FELL)
	assert_true(naga.fallen)
	assert_eq(Dynasty.month_passed(core.content, state).size(), 0, "for good")
	assert_true(PlayerState.from_dict(naga.to_dict()).fallen)


func _with_trident(cell: Vector2i) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, 0, cell, {"dawn_herald": 1}, below)
	Items.give(core.content, state, army, "neptunes_trident")
	return army


func test_whoever_takes_the_city_finds_it_and_the_gift_makes_even_an_enemy_a_friend() -> void:
	var city: SiteState = _sites("sunken_city").filter(func(site: SiteState) -> bool: return not site.treasure.is_empty())[0]
	for army: ArmyState in state.armies_at(city.pos):
		state.remove_army(army.id)
	var mine: ArmyState = TestFixtures.add_army(core, 0, city.pos.cell, {"dawn_herald": 1}, below)
	var found: Array[GameEvent] = ConquestRules.enter(core.content, state, mine)
	assert_true(found.any(func(event: GameEvent) -> bool: return event.type == GameEvent.ITEM_FOUND))
	assert_not_null(Relics.carried(core.content, naga, mine))
	assert_eq(city.treasure, "")
	Relations.hostile_act(core.content, state, 0, naga.id, 10)
	assert_eq(Relations.level(core.content, state, 0, naga.id), Relations.IRREDEEMABLE)
	assert_false(core.submit(OfferRelicCommand.create(0, mine.id)).ok, "not here")
	mine.pos = WorldPos.at(below, _sites("temple_of_neptune")[0].pos.cell + Vector2i(1, 0))
	assert_true(Relics.missing(core.content, state, naga))
	assert_true(core.submit(OfferRelicCommand.create(0, mine.id)).ok)
	assert_eq(Relations.level(core.content, state, 0, naga.id), Relations.FRIENDLY)
	assert_null(Relics.carried(core.content, naga, mine))
	assert_false(Relics.missing(core.content, state, naga))
	assert_false(core.submit(OfferRelicCommand.create(0, mine.id)).ok, "only once")


func test_naga_who_find_it_carry_it_home() -> void:
	var searchers: ArmyState = null
	for _month: int in 3:
		Warbands.month_passed(core.content, state)
		naga.resources["gold"] = 5000
		naga.resources["food"] = 5000
	for army: ArmyState in state.armies_of(naga.id, true):
		if army.band != null and army.band.def_id == "naga_searchers":
			searchers = army
	assert_not_null(searchers, "somebody looks for it")
	Items.give(core.content, state, searchers, "neptunes_trident")
	var home: bool = false
	for _month: int in 20:
		for event: GameEvent in Warbands.month_passed(core.content, state):
			home = home or event.type == GameEvent.RELIC_OFFERED
		for army: ArmyState in state.armies_of(naga.id, true):
			army.rest(core.content)
	assert_true(home)
	assert_true(state.relics_home.has("naga"))


func test_the_last_city_stands_by_the_palace_with_bastions_and_outposts_far_out() -> void:
	assert_eq(_sites("naga_city").size(), 1)
	var city: SiteState = _sites("naga_city")[0]
	assert_lte(Gatherers._gap(city.pos, _sites("naga_palace")[0].pos), 7)
	assert_gt(_sites("naga_bastion").size(), 0)
	assert_gt(_sites("naga_outpost").size(), 0)
	for site: SiteState in [city] + _sites("naga_bastion") + _sites("naga_outpost"):
		assert_eq(site.owner, naga.id)
		assert_false(state.armies_at(site.pos).is_empty(), "%s is guarded" % site.def_id)
		assert_false(core.content.get_battle_layout(core.content.get_site(site.def_id).battle_layout).belt.is_empty())


func test_the_watch_leaves_the_city_and_comes_home() -> void:
	var city: WorldPos = _sites("naga_city")[0].pos
	var away: Dictionary[int, bool] = {}
	var back: Dictionary[int, bool] = {}
	for month: int in 14:
		for seat: int in 2:
			core.submit(EndTurnCommand.create(state.current().id))
		for army: ArmyState in state.armies_of(naga.id, true):
			if army.band != null and army.band.def_id in ["naga_city_watch", "naga_gate_watch"]:
				if not army.pos.equals(city):
					away[army.id] = true
				elif away.has(army.id):
					back[army.id] = true
	assert_gt(away.size(), 0, "it goes out")
	assert_gt(back.size(), 0, "and comes home")
