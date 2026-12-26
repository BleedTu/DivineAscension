extends GutTest
## Ruling over people of another race ([Governance]), with the Naga as the example.

var core: GameCore
var state: GameState
var content: ContentDB
var me: PlayerState
var naga: PlayerState
var below: int
var city: SiteState
var place: Vector2i


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	content = core.content
	me = state.players[0]
	naga = NpcFactions.seat_of(state, "naga")
	below = state.world_index_of("underwater")
	city = state.sites_on(below).filter(func(site: SiteState) -> bool: return site.def_id == "naga_city")[0]
	place = Vector2i(below, state.worlds[below].regions.region_at(city.pos.cell))


func _region() -> RegionMap.Region:
	return state.worlds[place.x].regions.list[place.y]


func _take(owner_id: int = 0) -> void:
	var command: DebugCommand = DebugCommand.create(0, "take_region")
	command.pos = city.pos
	command.owner = owner_id
	command.apply(content, state)
	Classes.month_passed(content, state, [])


func _set_standing(standing: String) -> void:
	me.standings_set.clear()
	assert_true(core.submit(SetStandingCommand.create(0, "naga", standing)).ok, standing)


func _points(cause: String) -> int:
	for reason: Classes.Reason in Classes.reasons(content, state, me, ClassesDef.COMMONERS, place, {}):
		if reason.cause == cause:
			return reason.points
	return 0


func test_the_queens_people_are_no_strangers_to_her() -> void:
	assert_eq(Population.commander_of(content, state, place.x, place.y), naga.id)
	assert_false(Governance.foreign(content, naga, "naga"))
	assert_true(Governance.foreign(content, me, "naga"))
	assert_false(Governance.foreign(content, me, "human"))
	assert_eq(Governance.opinion(content, "naga", naga), 0)
	assert_eq(Governance.opinion(content, "naga", me), -30)
	assert_eq(Governance.opinion(content, "naga", NpcFactions.seat_of(state, "deep_ones")), Governance.HATE)


func test_who_takes_their_region_rules_them_as_subjects_and_is_told() -> void:
	var command: DebugCommand = DebugCommand.create(0, "take_region")
	command.pos = city.pos
	command.owner = 0
	command.apply(content, state)
	var told: Array[GameEvent] = Classes.month_passed(content, state, []).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.STRANGERS_RULED)
	assert_eq(told.size(), 1)
	assert_eq(me.standings["naga"], "subjects")
	assert_gt(Governance.strangers_of(content, state, me)["naga"], 100)
	assert_eq(Classes.month_passed(content, state, []).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.STRANGERS_RULED).size(), 0, "only once")


func test_they_hate_strangers_and_wait_for_their_queen() -> void:
	_take()
	assert_eq(_points(Classes.STRANGER), -30)
	assert_eq(_points(Classes.STANDING), -8)
	assert_eq(_points(Classes.DYNASTY), -25)
	naga.fallen = true
	assert_eq(_points(Classes.DYNASTY), 0, "there is nobody left to wait for")
	_set_standing("equal")
	assert_eq(_points(Classes.STANDING), 0)
	assert_eq(_points(Classes.STRANGER), -30, "that never changes")


func test_a_change_holds_for_some_months() -> void:
	_take()
	assert_true(core.submit(SetStandingCommand.create(0, "naga", "equal")).ok)
	assert_false(SetStandingCommand.create(0, "naga", "slaves").validate(content, state).ok)
	state.turn += content.classes.standing_months
	assert_true(SetStandingCommand.create(0, "naga", "slaves").validate(content, state).ok)
	assert_false(SetStandingCommand.create(0, "human", "slaves").validate(content, state).ok, "nothing to decide about their own race")
	var command: SetStandingCommand = CommandCodec.from_dict(SetStandingCommand.create(0, "naga", "slaves").to_dict()) as SetStandingCommand
	assert_eq([command.race, command.standing], ["naga", "slaves"])


func test_workers_only_have_no_elders_and_resent_it() -> void:
	_take()
	assert_gt(_region().elite_people(), 0)
	var free: int = _region().free["naga"]
	var elders: int = _region().elites["naga"]
	_set_standing("workers")
	assert_eq(_region().elite_people(), 0)
	assert_eq(_region().free["naga"], free + elders)
	assert_true(_region().moods[ClassesDef.COMMONERS].blows.has(Classes.DEGRADED))


func test_slaves_count_as_slaves_but_stay_naga() -> void:
	_take()
	var people: int = Classes.commoners_in(content, state, place) + _region().elite_people()
	_region().moods[ClassesDef.COMMONERS].rebellion = 4000
	_set_standing("slaves")
	assert_eq(Classes.commoners_in(content, state, place), 0)
	assert_eq(Classes.slaves_in(content, state, place), people)
	assert_eq(me.moods[ClassesDef.SLAVES].rebellion, 4000, "their anger is not forgotten")
	assert_eq(Population.births(content, _region())["naga"], 0)
	Classes.month_passed(content, state, [])
	assert_false(_region().moods.has(ClassesDef.COMMONERS), "nobody asks how they feel")
	assert_gt(me.moods[ClassesDef.SLAVES].rebellion, 4000)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	assert_eq(GameCore.from_save_dict(content, parsed).state.checksum(), state.checksum())
	_set_standing("equal")
	assert_eq(Classes.slaves_in(content, state, place), 0)
	assert_eq(Population.main_race(_region()), "naga")


func test_their_towns_give_soldiers_and_commanders_as_far_as_they_may_serve() -> void:
	_take()
	var offered: PackedStringArray = Governance.recruits_at(content, state, me, city)
	assert_true(offered.has("naga_guard"))
	assert_false(offered.has("naga_elder"), "subjects command nobody")
	assert_false(offered.has("dawn_spearman"), "no humans live here")
	me.resources["gold"] = 1000
	me.resources["food"] = 100
	me.resources["iron"] = 100
	me.resources["blue_gems"] = 10
	var free: int = _region().free["naga"]
	assert_true(core.submit(RecruitCommand.create(0, city.id, "naga_guard")).ok)
	assert_eq(_region().free["naga"], free - 4)
	_set_standing("equal")
	assert_true(core.submit(RecruitCommand.create(0, city.id, "naga_elder")).ok)
	assert_true(state.armies_at(city.pos).any(func(army: ArmyState) -> bool: return army.owner == 0 and not army.leaderless()))
	_set_standing("workers")
	assert_eq(Governance.recruits_at(content, state, me, city).size(), 0)
	var home: SiteState = state.get_site(me.home_site)
	assert_eq(Governance.recruits_at(content, state, me, home), content.get_faction(me.faction_id).recruits, "at home everything is as before")


func test_they_rise_up_as_naga_and_go_home_as_naga() -> void:
	_take()
	var before: int = Classes.commoners_in(content, state, place)
	var news: Array[GameEvent] = Rebellions.break_out(content, state, 0, ClassesDef.COMMONERS, place)
	assert_eq(news[0].type, GameEvent.REBELLION_STARTED)
	var rebels: PlayerState = Rebellions.against(state, 0)
	assert_eq(rebels.rebellion.race, "naga")
	var fighters: int = 0
	for army: ArmyState in state.armies_of(rebels.id, true):
		assert_eq(army.pos.world, below)
		fighters += army.size()
		for unit: UnitState in army.units:
			assert_true(content.get_unit(unit.def_id).tags.has("naga"), unit.def_id)
	assert_eq(Classes.commoners_in(content, state, place), before - fighters)
	for _month: int in 3:
		RebelMoves.month_passed(content, state)
	assert_eq(RebellionState.from_dict(rebels.rebellion.to_dict()).race, "naga")
	Rebellions._end(content, state, rebels, Rebellions.BEATEN)
	assert_eq(Classes.commoners_in(content, state, place), before)
	assert_eq(_region().free.keys(), ["naga"], "no humans came of it")


func test_enslaved_naga_win_their_freedom() -> void:
	_take()
	_set_standing("slaves")
	var people: int = Classes.slaves_in(content, state, place)
	Rebellions.break_out(content, state, 0, ClassesDef.SLAVES, place)
	var rebels: PlayerState = Rebellions.against(state, 0)
	assert_eq(rebels.rebellion.race, "naga")
	assert_lt(Classes.slaves_in(content, state, place), people)
	for good: String in ["gold", "food", "wood", "iron", "stone"]:
		me.resources[good] = 100000
	var told: GameEvent = Rebellions.appease(content, state, rebels)
	assert_eq(me.standings["naga"], content.classes.standing_freed)
	assert_eq(Classes.slaves_in(content, state, place), 0)
	assert_gt(DictRead.get_int(told.data, "freed"), 0)


func test_those_they_hate_most_face_a_rising_at_once_unless_they_enslave() -> void:
	_take()
	content.races["naga"].opinions["human"] = Governance.HATE
	Classes.month_passed(content, state, [])
	assert_eq(_region().moods[ClassesDef.COMMONERS].rebellion, Classes.FULL_REBELLION)
	_set_standing("slaves")
	Classes.month_passed(content, state, [])
	assert_false(_region().moods.has(ClassesDef.COMMONERS))
	content.races["naga"].opinions.erase("human")


func test_when_the_naga_take_it_back_everything_is_as_before() -> void:
	_take()
	_set_standing("slaves")
	_take(naga.id)
	assert_eq(_region().bound.size(), 0)
	assert_eq(_region().moods[ClassesDef.COMMONERS].rebellion, 0)
