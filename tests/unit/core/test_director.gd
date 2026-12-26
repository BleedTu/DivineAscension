extends GutTest
## The Game Director ([Director]): the pressure on a human player, breathers, how many bands go for whom, and what it may not do.

var core: GameCore
var me: PlayerState


func before_each() -> void:
	var row: String = "p".repeat(30)
	core = TestFixtures.arena(PackedStringArray([row, row, row, row, row, row, row, row, row, row]))
	core.state.roaming = true
	core.state.armies.clear()
	core.state.wildlife_rest[0] = 100000
	me = core.state.players[0]
	me.is_ai = false
	me.director = DirectorState.new()


func _raiders(cell: Vector2i, count: int = 6) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, cell, {"bandit": count})
	army.band = BandState.create("bandits", -1, BandState.RAID)
	army.rest(core.content)
	return army


func _end_month(events: Array[GameEvent] = []) -> DirectorState:
	Director.month_passed(core.content, core.state, events)
	return Director.memory_of(core.state, 0)


func _raid() -> GameEvent:
	return GameEvent.make(GameEvent.SITE_RAIDED, {"site": 1, "owner": 0, "band": "bandits", "taken": {}, "died": 0, "lost": false})


## A battle of [param attacker] against [param defender] (player ids) that side [param winner] won.
func _battle(attacker: int, defender: int, winner: int, mine: int, theirs: int) -> GameEvent:
	var units: Array[Dictionary] = []
	for side: int in 2:
		for _i: int in mine if side == 0 else theirs:
			units.append({"def": "bandit", "side": side})
	return GameEvent.make(GameEvent.BATTLE, {"owners": [attacker, defender], "winner": winner, "units": units})


func test_it_paces_only_human_players() -> void:
	assert_not_null(Director.memory_of(core.state, 0))
	core.state.players[1].is_ai = true
	assert_null(Director.memory_of(core.state, 1))
	assert_null(Director.memory_of(core.state, GameState.NEUTRAL))
	assert_eq(Director.room_for(core.content, core.state, 1), core.content.director.bands_most, "a rival: only never too many")


func test_trouble_builds_up_eases_off_and_brings_a_breather() -> void:
	var memory: DirectorState = _end_month([_raid()] as Array[GameEvent])
	var after_one: int = memory.pressure
	assert_gt(after_one, 0)
	assert_eq(memory.calm, 0)
	_end_month()
	assert_lt(memory.pressure, after_one, "it eases off")
	assert_eq(memory.calm, 1)
	assert_gt(Director.room_for(core.content, core.state, 0), 0)
	while memory.breather <= 0:
		_end_month([_raid(), _raid()] as Array[GameEvent])
	assert_between(memory.breather, core.content.director.breather.x, core.content.director.breather.y)
	assert_eq(Director.room_for(core.content, core.state, 0), 0, "nobody new is sent now")
	var months: int = 0
	while memory.breather > 0:
		_end_month([_raid(), _raid()] as Array[GameEvent])
		months += 1
	assert_lte(months, core.content.director.breather.y)
	for _month: int in core.content.director.between - 1:
		_end_month([_raid(), _raid()] as Array[GameEvent])
		assert_lte(memory.breather, 0, "breathers do not follow each other")
	assert_gt(Director.room_for(core.content, core.state, 0), 0, "trouble goes on")


func test_looking_at_it_changes_nothing() -> void:
	me.director = null
	var before: String = JSON.stringify(core.state.to_dict())
	assert_eq(Director.memory_of(core.state, 0).pressure, 0)
	Director.room_for(core.content, core.state, 0)
	Director.chance_of(core.content, core.state, WorldPos.at(0, Vector2i(2, 5)), 16, 30)
	assert_eq(JSON.stringify(core.state.to_dict()), before)
	_end_month()
	assert_not_null(me.director, "after the first month it remembers")


func test_it_does_not_look_at_riches() -> void:
	var before: int = Director.room_for(core.content, core.state, 0)
	me.resources["gold"] = 100000
	assert_eq(Director.room_for(core.content, core.state, 0), before)
	assert_eq(_end_month().pressure, 0)


func test_bands_do_not_all_go_for_the_same_player() -> void:
	for x: int in [10, 13, 16]:
		TestFixtures.add_site(core, "village", Vector2i(x, 5), 0)
	for y: int in 9:
		_raiders(Vector2i(1 if y % 2 == 0 else 25, y))
	var most: int = 0
	for _month: int in 12:
		Bands.month_passed(core.content, core.state)
		for army: ArmyState in core.state.armies.values():
			army.rest(core.content)
		var whispered: int = 0
		for army: ArmyState in core.state.armies_of(GameState.NEUTRAL, true):
			whispered += 1 if army.band != null and army.band.whisper != null else 0
		most = maxi(most, whispered)
	assert_between(most, 1, Director.room_for(core.content, core.state, 0) + 1, "nine bands, but only a few are sent")


func test_what_a_band_sees_it_goes_for_breather_or_not() -> void:
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(10, 5), 0)
	Director.memory_of(core.state, 0).breather = 4
	var near: ArmyState = _raiders(Vector2i(8, 5))
	var far: ArmyState = _raiders(Vector2i(20, 5))
	for band: ArmyState in [near, far]:
		Bands._think(core.content, core.state, band, core.content.bands["bandits"], Eyes.of_army(core.content, core.state, band))
	assert_true(near.band.goal != null and near.band.goal.equals(village.pos), "it has eyes of its own")
	assert_null(far.band.aim(), "the others are told nothing")


func test_it_matches_the_party_to_the_place_and_keeps_away_from_strong_armies() -> void:
	var plan: Director.Plan = Director.Plan.new()
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(10, 5), 0)
	var small_easy: float = Director.weight(core.content, core.state, plan, village, 5, 100.0, 0.0)
	var small_hard: float = Director.weight(core.content, core.state, plan, village, 5, 100.0, 95.0)
	var large_easy: float = Director.weight(core.content, core.state, plan, village, 12, 100.0, 0.0)
	var large_hard: float = Director.weight(core.content, core.state, plan, village, 12, 100.0, 95.0)
	assert_gt(small_easy, small_hard)
	assert_gt(large_hard, large_easy)
	plan.add(village)
	assert_lt(Director.weight(core.content, core.state, plan, village, 5, 100.0, 0.0), small_easy, "another one goes there already")
	TestFixtures.add_army(core, 0, Vector2i(11, 5), {"dawn_herald": 1, "dawn_spearman": 40})
	assert_lt(Director.weight(core.content, core.state, Director.Plan.new(), village, 5, 100.0, 0.0), small_easy, "their army is near")


func test_too_much_peace_makes_it_whisper_precisely_and_send_more_but_at_most_twice() -> void:
	TestFixtures.add_site(core, "village", Vector2i(10, 5), 0)
	var camp: WorldPos = WorldPos.at(0, Vector2i(2, 5))
	assert_eq(Director.chance_of(core.content, core.state, camp, 16, 30), 30)
	for _month: int in core.content.director.calm:
		_end_month()
	assert_true(Director.too_calm(core.content, core.state, 0))
	assert_between(Director.chance_of(core.content, core.state, camp, 16, 30), 31, 60)
	assert_eq(Director.chance_of(core.content, core.state, camp, 4, 30), 30, "not for a camp that is far away")
	Director.memory_of(core.state, 0).breather = 3
	assert_between(Director.chance_of(core.content, core.state, camp, 16, 30), 15, 29)
	var truth: WorldPos = WorldPos.at(0, Vector2i(16, 5))
	var costs: Dictionary[String, int] = Bands._costs(core.content, _raiders(Vector2i(2, 5)))
	for _time: int in 50:
		assert_lte(Bands._gap(Director.whisper(core.content, core.state, camp, truth, costs, true), truth), 1)


func test_a_battle_they_began_is_no_trouble_but_not_calm_either() -> void:
	var memory: DirectorState = _end_month()
	assert_eq(memory.calm, 1)
	_end_month([_battle(0, GameState.NEUTRAL, 0, 10, 3)] as Array[GameEvent])
	assert_eq([memory.pressure, memory.calm], [0, 0])
	_end_month([_battle(GameState.NEUTRAL, 0, 1, 3, 10)] as Array[GameEvent])
	assert_gt(memory.pressure, 0, "attacked by others")


func test_luck_is_tiny_and_only_for_the_brave() -> void:
	var memory: DirectorState = _end_month([_battle(0, GameState.NEUTRAL, 0, 10, 3)] as Array[GameEvent])
	assert_eq(Director.luck_of(core.content, core.state, 0), 0, "an easy victory")
	_end_month([_battle(0, GameState.NEUTRAL, 0, 10, 12)] as Array[GameEvent])
	assert_between(Director.luck_of(core.content, core.state, 0), 1, 3, "hardly anything")
	_end_month([_battle(0, GameState.NEUTRAL, 1, 10, 12)] as Array[GameEvent])
	for _month: int in core.content.director.luck_months:
		_end_month()
	assert_eq(memory.luck, 0)
	assert_eq(Director.luck_of(core.content, core.state, 0), 0)


func test_it_sends_nobody_where_they_cannot_get() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppp~~~~pppp", "pppp~~~~pppp", "pppp~~~~pppp"]))
	core.state.players[0].is_ai = false
	core.state.armies.clear()
	TestFixtures.add_site(core, "village", Vector2i(10, 1), 0)
	var band: ArmyState = _raiders(Vector2i(1, 1))
	Bands._listen(core.content, core.state, band, core.content.bands["bandits"])
	assert_null(band.band.aim(), "across the water")


func test_it_remembers_across_saving() -> void:
	_end_month([_raid()] as Array[GameEvent])
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	var loaded: GameState = GameState.from_dict(data)
	assert_eq(loaded.checksum(), core.state.checksum())
	assert_eq(loaded.players[0].director.pressure, me.director.pressure)
