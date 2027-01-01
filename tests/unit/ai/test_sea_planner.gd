extends GutTest
## Computer players at sea ([SeaPlanner]): they go aboard when a voyage is worth more than a walk, sail, land and take what they came for, come home, and
## have docks and ships built.

const FORCE: Dictionary[String, int] = {"dawn_herald": 1, "dawn_swordsman": 20}

var core: GameCore
var state: GameState


func _on(rows: PackedStringArray) -> void:
	core = TestFixtures.arena(rows)
	state = core.state


func _ship(cell: Vector2i, count: int = 1) -> ArmyState:
	var ships: ArmyState = TestFixtures.add_army(core, 0, cell, {"ship": count})
	ships.leader_id = 0
	return ships


## Player 0 plays by the bot, player 1 does nothing.
func _months(count: int) -> void:
	for _month: int in count:
		ConquestBot.play_turn(core, 0, true)
		core.submit(EndTurnCommand.create(1))


func _mine(site: SiteState) -> bool:
	return site.owner == 0


func test_it_takes_an_island() -> void:
	_on(PackedStringArray(["ppp~~~~~~~ppp", "ppp~~~~~~~ppp", "ppp~~~~~~~ppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 1), FORCE)
	_ship(Vector2i(3, 1))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(12, 1))
	_months(6)
	assert_true(_mine(village), "army at %s" % army.pos.cell)
	assert_false(Ships.on_water(core.content, state, army.pos))
	assert_eq(army.count_of("ship"), 0, "the ship waits at the coast")


func test_without_a_ship_it_stays() -> void:
	_on(PackedStringArray(["ppp~~~~~~~ppp"]))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(12, 0))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), FORCE)
	_months(3)
	assert_false(_mine(village))
	assert_false(Ships.on_water(core.content, state, army.pos))


func test_it_walks_when_that_is_as_good() -> void:
	_on(PackedStringArray(["pppppppp", "~~~~~~~~"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), FORCE)
	_ship(Vector2i(0, 1))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(6, 0))
	ConquestBot.play_turn(core, 0, true)
	assert_false(Ships.on_water(core.content, state, army.pos))
	core.submit(EndTurnCommand.create(1))
	_months(2)
	assert_true(_mine(village))


func test_a_bay_is_shorter_by_sea() -> void:
	# The way on foot leads all around the water.
	var rows: PackedStringArray = PackedStringArray(["ppp" + "~".repeat(9) + "ppp"])
	for _row: int in 16:
		rows.append("pmm" + "~".repeat(9) + "mmp")
	rows.append("p".repeat(15))
	_on(rows)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), FORCE)
	_ship(Vector2i(3, 0))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(13, 0))
	var sailed: bool = false
	for _month: int in 5:
		_months(1)
		sailed = sailed or Ships.on_water(core.content, state, army.pos)
	assert_true(sailed)
	assert_true(_mine(village))


func test_it_sails_against_nobody_too_strong_and_home_again() -> void:
	_on(PackedStringArray(["ppp~~~~~~~ppp", "ppp~~~~~~~ppp"]))
	var home: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 0), 0)
	state.players[0].home_site = home.id
	TestFixtures.add_site(core, "village", Vector2i(11, 0))
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(11, 0), {"brute": 60})
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(6, 0), {"dawn_herald": 1, "dawn_swordsman": 5, "ship": 1})
	_months(3)
	assert_false(Ships.on_water(core.content, state, army.pos))
	assert_lt(army.pos.cell.x, 3, "it came home")


func test_an_army_too_big_for_the_ship_stays_ashore() -> void:
	_on(PackedStringArray(["ppp~~~~~~~ppp"]))
	TestFixtures.add_site(core, "village", Vector2i(12, 0))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 0), {"dawn_herald": 1, "dawn_swordsman": 45})
	_ship(Vector2i(3, 0))
	ConquestBot.play_turn(core, 0, true)
	assert_false(Ships.on_water(core.content, state, army.pos))


func test_beside_its_own_dock_a_part_of_it_stays_as_a_guard() -> void:
	_on(PackedStringArray(["ppp~~~~~~~ppp"]))
	TestFixtures.add_site(core, "dock", Vector2i(1, 0), 0)
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(12, 0))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 0), {"dawn_herald": 1, "dawn_swordsman": 45})
	_ship(Vector2i(3, 0))
	ConquestBot.play_turn(core, 0, true)
	assert_true(Ships.on_water(core.content, state, army.pos))
	assert_eq(Ships.needs(core.content, army), 40, "as many as the ship carries")
	assert_eq(state.armies_at(WorldPos.at(0, Vector2i(2, 0))).map(func(left: ArmyState) -> int: return left.count_of("dawn_swordsman")), [6])
	core.submit(EndTurnCommand.create(1))
	_months(5)
	assert_true(_mine(village))


func test_a_far_enemy_is_no_reason_to_stay() -> void:
	_on(PackedStringArray(["ppp~~~~~~~ppp", "p~~~~~~~~~~~~", "p".repeat(13)]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 0), FORCE)
	var far: Pathfinder.Reach = Pathfinder.reachable(MovementRules.graph_of(core.content, state), Pathfinder.node(army.pos), 100, {})
	assert_eq(SeaPlanner._worth_on_foot(core, 0, army, far, Vector3i(12, 2, 0), 100.0, true), 0.0)
	assert_eq(SeaPlanner._worth_on_foot(core, 0, army, far, Vector3i(0, 1, 0), 100.0, true), INF)


func test_a_rich_one_builds_a_dock_and_ships() -> void:
	var content: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.world_type = "great_ocean"
	setup.add_seat("A", "dawn_covenant", true).add_seat("B", "dusk_conclave", true)
	core = GameCore.new_game(content, setup)
	state = core.state
	var player: PlayerState = state.players[0]
	for good: String in ["gold", "wood", "iron", "stone", "food"]:
		player.resources[good] = 2000
	var spots: Array[LandPlanner.Spot] = []
	var home: SiteState = state.get_site(player.home_site)
	TestFixtures.add_army(core, 0, home.pos.cell, {"captain": 1, "dawn_swordsman": 30}, home.pos.world)
	# A site of its own at the coast of its home region.
	var map: WorldMap = state.worlds[home.pos.world]
	var seas: PackedInt32Array = Landmass.of(content, map, SeaPlanner._ship_costs(content))
	for tile: int in map.regions.tiles_of(map.regions.region_at(home.pos.cell)):
		var at: WorldPos = WorldPos.at(home.pos.world, Vector2i(tile % map.width, floori(tile / float(map.width))))
		if state.site_at(at) == null and SeaPlanner._open_sea(core, seas, at):
			TestFixtures.add_site(core, "hamlet", at.cell, 0, at.world)
			break
	SeaPlanner.add_dock(core, 0, spots)
	assert_eq(spots.size(), 1)
	assert_eq(spots[0].building.id, "dock")
	assert_true(BuildCommand.refusal_at(content, state, 0, spots[0].pos, spots[0].building).is_empty())
	var dock: SiteState = TestFixtures.add_site(core, "dock", spots[0].pos.cell, 0, home.pos.world)
	spots.clear()
	SeaPlanner.add_dock(core, 0, spots)
	assert_eq(spots.size(), 0, "one is enough")
	# Something worth a voyage, across the water.
	var wanted: SiteState = SeaPlanner.ship_wanted(core, 0)
	if wanted != null:
		assert_eq(wanted, dock)
		var builder: ArmyState = TestFixtures.add_army(core, 0, dock.pos.cell, {"builder": 1}, home.pos.world)
		assert_gt(SeaPlanner.build_ship(core, builder, dock).size(), 0)
		assert_true(SeaPlanner.ships_wait(core, 0))


func test_computer_players_build_docks_to_fish() -> void:
	var content: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.world_type = "great_ocean"
	setup.add_seat("A", "dawn_covenant", true).add_seat("B", "dusk_conclave", true)
	core = GameCore.new_game(content, setup)
	state = core.state
	var home: SiteState = state.get_site(state.players[0].home_site)
	var spots: Array[LandPlanner.Spot] = []
	var map: WorldMap = state.worlds[home.pos.world]
	var seas: PackedInt32Array = Landmass.of(content, map, SeaPlanner._ship_costs(content))
	var dock: SiteDef = content.get_site("dock")
	var below: int = Depths.beneath(state, home.pos.world)
	# A shoal beside the coast of its home region, which it knows of.
	for tile: int in map.regions.tiles_of(map.regions.region_at(home.pos.cell)):
		var at: WorldPos = WorldPos.at(home.pos.world, Vector2i(tile % map.width, floori(tile / float(map.width))))
		if not SeaPlanner._open_sea(core, seas, at) or not Population.obey(content, state, 0, at):
			continue
		for step: Vector2i in Pathfinder.STRAIGHT:
			var wet: WorldPos = WorldPos.at(at.world, at.cell + step)
			if Ships.on_water(content, state, wet) and state.site_at(WorldPos.at(below, wet.cell)) == null:
				TestFixtures.add_site(core, "fish_shoals", wet.cell, GameState.NOBODY, below)
				Sight.reveal(state, state.players[0], wet, 2)
				break
		break
	SeaPlanner.add_fishers(core, 0, {} as Dictionary[String, int], spots)
	assert_gt(spots.size(), 0)
	if spots.is_empty():
		return
	assert_eq(spots[0].building, dock)
	assert_gt(spots[0].value, 0.0)
	assert_gt(Fishing.in_reach(content, state, spots[0].pos, dock.fishing, 0).size(), 0)
	TestFixtures.add_site(core, "dock", spots[0].pos.cell, 0, home.pos.world)
	spots.clear()
	SeaPlanner.add_fishers(core, 0, {} as Dictionary[String, int], spots)
	assert_eq(spots.size(), 0, "fished already")
