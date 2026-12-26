extends GutTest
## New life in the seas ([SeaLife]): how much, where, and what the Game Director sends.

const SEA: int = 1

var core: GameCore


## Kelp beneath the sea, 40 x 40 tiles.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _y: int in 40:
		rows.append("~".repeat(40))
	core = TestFixtures.arena_worlds([rows, rows])
	var floor_map: WorldMap = WorldMap.create("underwater", 40, 40, "kelp_forest")
	floor_map.above = 0
	core.state.worlds[SEA] = floor_map
	core.state.roaming = true
	core.state.armies.clear()
	for player: PlayerState in core.state.players:
		player.director = DirectorState.new()


func _far_from(army: ArmyState, from: Vector2i) -> int:
	return SeaLife.gap(army.pos.cell, from)


func test_the_fuller_the_sea_the_rarer_new_life() -> void:
	assert_eq(SeaLife.chance_of(core.content, 0, 30), 600, "60 percent in an empty one")
	assert_eq(SeaLife.chance_of(core.content, 15, 30), 300)
	assert_eq(SeaLife.chance_of(core.content, 30, 30), 0)
	assert_eq(SeaLife.chance_of(core.content, 35, 30), 0)


func test_never_more_than_the_limit() -> void:
	var most: int = Bands._most(core.content, core.state, SEA, core.content.wildlife_sea)
	for _month: int in 1500:
		SeaLife.month_passed(core.content, core.state, SEA)
		assert_lte(SeaLife.living_in(core.content, core.state, SEA), most)
	assert_gt(SeaLife.living_in(core.content, core.state, SEA), 0)


func test_a_normal_map_holds_90_groups_and_a_small_one_45() -> void:
	for size: int in [64, 128]:
		var setup: GameSetup = TestFixtures.two_humans(7)
		setup.map_size = size
		var game: GameCore = GameCore.new_game(core.content, setup)
		var below: int = game.state.world_index_of("underwater")
		assert_almost_eq(Bands._most(game.content, game.state, below, game.content.wildlife_sea), 46 if size == 64 else 92, 2)


func test_it_comes_unseen_and_not_near_what_players_have() -> void:
	core.state.fog = false
	TestFixtures.add_army(core, 0, Vector2i(20, 20), {"militia": 1}, SEA)
	TestFixtures.add_site(core, "kelp_beds", Vector2i(5, 5), 1, SEA)
	for _group: int in 200:
		var army: ArmyState = SeaLife.appear(core.content, core.state, SEA)
		if army == null:
			continue
		assert_gte(_far_from(army, Vector2i(20, 20)), 6)
		assert_gte(_far_from(army, Vector2i(5, 5)), 6)
		core.state.remove_army(army.id)


func test_where_players_killed_something_it_stays_quiet_for_a_year() -> void:
	var prey: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(20, 20), {"thunder_shrimp": 1}, SEA)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(19, 20), {"captain": 1, "dawn_spearman": 30}, SEA)
	var events: Array[GameEvent] = ConquestRules.attack(core.content, core.state, [army] as Array[ArmyState], prey.pos)
	SeaLife.remember(core.content, core.state, events)
	assert_true(SeaLife.is_quiet(core.content, core.state, WorldPos.at(SEA, Vector2i(26, 14))))
	assert_false(SeaLife.is_quiet(core.content, core.state, WorldPos.at(SEA, Vector2i(27, 20))), "seven tiles away")
	core.state.remove_army(army.id)
	for _group: int in 100:
		var born: ArmyState = SeaLife.appear(core.content, core.state, SEA)
		if born != null:
			assert_gt(_far_from(born, Vector2i(20, 20)), 6)
			core.state.remove_army(born.id)
	var saved: GameState = GameState.from_dict(core.state.to_dict())
	assert_true(SeaLife.is_quiet(core.content, saved, WorldPos.at(SEA, Vector2i(20, 20))), "it is saved")
	core.state.turn += 12
	assert_false(SeaLife.is_quiet(core.content, core.state, WorldPos.at(SEA, Vector2i(20, 20))), "a year later")
	SeaLife.remember(core.content, core.state, [])
	assert_true(core.state.quiet_grounds.is_empty())


func test_the_director_sends_a_hunter_to_who_is_left_in_peace() -> void:
	TestFixtures.add_army(core, 0, Vector2i(20, 20), {"militia": 1}, SEA)
	core.state.players[0].director.calm = 50
	for _try: int in 30:
		if SeaLife._send_hunter(core.content, core.state, SEA, core.state.players[0]):
			break
	var hunters: Array[ArmyState] = core.state.armies_of(GameState.NEUTRAL)
	assert_eq(hunters.size(), 1)
	assert_not_null(core.content.bands[hunters[0].band.def_id].hunts)
	assert_between(_far_from(hunters[0], Vector2i(20, 20)), 8, 12)
	assert_false(SeaLife._send_hunter(core.content, core.state, SEA, core.state.players[1]), "who has nothing down there gets none")


func test_only_peaceful_animals_come_while_a_player_is_under_pressure() -> void:
	core.state.players[0].director.pressure = 100
	for _month: int in 800:
		SeaLife.month_passed(core.content, core.state, SEA)
	var living: int = 0
	for army: ArmyState in core.state.armies_of(GameState.NEUTRAL):
		living += 1
		assert_null(core.content.bands[army.band.def_id].hunts, army.band.def_id)
	assert_gt(living, 0)
