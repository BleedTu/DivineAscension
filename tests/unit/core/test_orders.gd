extends GutTest
## What armies do by themselves at the end of the turn ([Orders]): planned ways, stopping for enemies, and builders with plans.

const WIDE: int = 30

var core: GameCore


## A strip of plains, all one region that obeys player 0, whose citadel stands at its left end.
func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["p".repeat(WIDE), "p".repeat(WIDE), "p".repeat(WIDE)]))
	var map: RegionMap = RegionMap.new()
	map.width = WIDE
	map.tiles.resize(WIDE * 3)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(0, 1)
	region.middle = region.centre
	region.land = WIDE * 3
	region.obeys = 0
	map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	core.state.armies.clear()
	Population.start(core.content, core.state)
	region.free = {"human": 400}
	region.start = 400
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(WIDE * 3)
		levels.fill(100 if id == 0 else 0)
		map.set_strength(id, levels)
	for resource_id: String in core.content.resource_order:
		core.state.players[0].resources[resource_id] = 1000
	core.state.players[0].home_site = TestFixtures.add_site(core, "citadel", Vector2i(0, 1), 0).id
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)


func _army(cell: Vector2i, units: Dictionary[String, int], player: int = 0) -> ArmyState:
	return TestFixtures.add_army(core, player, cell, units)


func _at(x: int, y: int = 1) -> WorldPos:
	return WorldPos.at(0, Vector2i(x, y))


func _submit(command: Command) -> Array[GameEvent]:
	var copy: Command = CommandCodec.from_dict(command.to_dict())
	var done: CommandResult = core.submit(copy)
	assert_true(done.ok, done.reason)
	return done.events


## Player 0 ends the turn; everybody can walk again afterwards.
func _end() -> Array[GameEvent]:
	core.state.current_player = 0
	var events: Array[GameEvent] = Orders.carry_out(core.content, core.state, 0)
	for army: ArmyState in core.state.armies_of(0, true):
		army.rest(core.content)
	return events


func _find(events: Array[GameEvent], type: String) -> GameEvent:
	for event: GameEvent in events:
		if event.type == type:
			return event
	return null


func test_an_army_walks_on_every_month_until_it_is_there() -> void:
	var army: ArmyState = _army(Vector2i(1, 1), {"captain": 1, "militia": 3})
	_submit(PlanWayCommand.create(0, army.id, _at(9)))
	assert_eq(army.pos.cell.x, 1, "planning costs nothing")
	var months: int = 0
	while army.goal != null and months < 10:
		var before: int = army.pos.cell.x
		_end()
		assert_gt(army.pos.cell.x, before)
		months += 1
	assert_eq(army.pos.cell, Vector2i(9, 1))
	assert_eq(months, 3, "three tiles a month")
	_end()
	assert_eq(army.pos.cell, Vector2i(9, 1), "there it stays")


func test_ending_the_turn_carries_it_out_and_is_saved() -> void:
	var army: ArmyState = _army(Vector2i(1, 1), {"captain": 1, "militia": 3})
	_army(Vector2i(29, 0), {"captain": 1}, 1)
	_submit(PlanWayCommand.create(0, army.id, _at(9)))
	var data: Dictionary = JSON.parse_string(JSON.stringify(core.state.to_dict()))
	var saved: GameState = GameState.from_dict(data)
	assert_true(saved.get_army(army.id).goal.equals(_at(9)))
	assert_eq(saved.checksum(), core.state.checksum())
	core.state.current_player = 0
	_submit(EndTurnCommand.create(0))
	assert_eq(core.state.get_army(army.id).pos.cell.x, 4)
	core.state.current_player = 0
	_submit(PlanWayCommand.create(0, army.id, null))
	_end()
	assert_eq(core.state.get_army(army.id).pos.cell.x, 4, "dropped")


func test_a_group_keeps_together() -> void:
	var slow: ArmyState = _army(Vector2i(1, 1), {"captain": 1, "militia": 3})
	var fast: ArmyState = _army(Vector2i(1, 1), {"captain": 1})
	slow.ap = 1
	for army: ArmyState in [slow, fast]:
		_submit(PlanWayCommand.create(0, army.id, _at(9)))
	_end()
	assert_eq([slow.pos.cell.x, fast.pos.cell.x], [2, 2])


func test_it_never_attacks_by_itself() -> void:
	var army: ArmyState = _army(Vector2i(1, 1), {"captain": 1, "militia": 30})
	var foe: ArmyState = _army(Vector2i(5, 1), {"captain": 1}, 1)
	_submit(PlanWayCommand.create(0, army.id, foe.pos))
	var told: GameEvent = null
	for _month: int in 4:
		var events: Array[GameEvent] = _end()
		told = _find(events, GameEvent.WAY_STOPPED) if told == null else told
	assert_null(army.attack_target)
	assert_eq(army.pos.cell.x, 4, "right in front of them")
	assert_eq(DictRead.get_string(told.data, "why"), Orders.FOE_AT_GOAL)
	assert_null(army.goal)


func test_a_new_enemy_near_the_way_stops_it_for_a_month() -> void:
	var army: ArmyState = _army(Vector2i(1, 1), {"captain": 1, "militia": 3})
	_army(Vector2i(3, 0), {"captain": 1}, 1)
	_submit(PlanWayCommand.create(0, army.id, _at(20, 2)))
	assert_null(_find(_end(), GameEvent.WAY_STOPPED), "this one was known when the way was planned")
	var here: Vector2i = army.pos.cell
	_army(here + Vector2i(3, -1 if here.y > 0 else 1), {"captain": 1}, 1)
	var told: GameEvent = _find(_end(), GameEvent.WAY_STOPPED)
	assert_eq(DictRead.get_string(told.data, "why"), Orders.ENEMY)
	assert_eq(army.pos.cell, here)
	assert_not_null(army.goal, "the way stays planned")
	assert_null(_find(_end(), GameEvent.WAY_STOPPED), "told once")
	assert_ne(army.pos.cell, here)


func test_an_enemy_met_on_the_way_stops_it_there() -> void:
	core.state.fog = true
	core.state.players[0].is_ai = false
	Sight.explore_all(core.content, core.state)
	for tile: int in WIDE * 3:
		core.state.players[0].explored[0][tile] = Sight.MARK
	var army: ArmyState = _army(Vector2i(8, 1), {"captain": 1, "militia": 3})
	var foe: ArmyState = _army(Vector2i(13, 1), {"captain": 1}, 1)
	assert_true(Stealth.hidden_from(core.content, core.state, 0, foe), "out of sight at first")
	_submit(PlanWayCommand.create(0, army.id, _at(11, 0)))
	assert_not_null(_find(_end(), GameEvent.WAY_STOPPED))
	assert_eq(army.pos.cell.x, 10, "as soon as they come into sight")


func test_a_builder_walks_there_builds_and_goes_on_to_the_next() -> void:
	var builder: ArmyState = _army(Vector2i(1, 1), {"builder": 1})
	_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(5)))
	_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(7), PlanBuildingCommand.ADD))
	assert_eq(core.state.players[0].resources["gold"], 1000, "not paid yet")
	var months: int = 0
	while core.state.site_at(_at(5)) == null and months < 6:
		_end()
		months += 1
	var farm: SiteState = core.state.site_at(_at(5))
	assert_eq(farm.building, 3)
	assert_eq(core.state.players[0].resources["gold"], 960)
	for _month: int in 3:
		_end()
		assert_eq(builder.pos.cell.x, 5, "they stay until it is finished")
		Population.month_passed(core.content, core.state)
	assert_eq(farm.building, 0)
	for _month: int in 2:
		_end()
	assert_not_null(core.state.site_at(_at(7)), "then the next")
	assert_eq(builder.works.size(), 1)


func test_standing_there_they_begin_at_once_and_only_one_plan_a_tile() -> void:
	var builder: ArmyState = _army(Vector2i(4, 1), {"builder": 1})
	var other: ArmyState = _army(Vector2i(2, 1), {"builder": 1})
	_submit(PlanBuildingCommand.create(0, other.id, "farm", _at(8)))
	assert_string_contains(PlanBuildingCommand.create(0, builder.id, "farm", _at(8)).validate(core.content, core.state).reason, "planned there already")
	assert_not_null(_find(_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(4))), GameEvent.BUILDING_STARTED))
	_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(6)))
	assert_eq(builder.works.size(), 2, "after the one they are at")
	_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(7)))
	assert_true(builder.works[1].pos.equals(_at(7)), "a new plan takes the place of the others")
	_submit(PlanBuildingCommand.create(0, builder.id, "", _at(7), PlanBuildingCommand.REMOVE))
	assert_eq(builder.works.size(), 1)


func test_too_poor_on_arrival_they_drop_it_with_the_reason() -> void:
	var builder: ArmyState = _army(Vector2i(4, 1), {"builder": 1})
	_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(6)))
	_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(8), PlanBuildingCommand.ADD))
	core.state.players[0].resources["gold"] = 5
	assert_string_contains(PlanBuildingCommand.create(0, builder.id, "farm", _at(9)).validate(core.content, core.state).reason, "Not enough resources")
	var told: GameEvent = _find(_end(), GameEvent.BUILD_PLAN_DROPPED)
	assert_string_contains(DictRead.get_string(told.data, "why"), "Not enough resources")
	assert_null(core.state.site_at(_at(6)))
	assert_eq(builder.works.size(), 1, "the next plan is still there")


func test_sent_away_by_hand_they_wait_until_told_to_go_on() -> void:
	var builder: ArmyState = _army(Vector2i(4, 1), {"builder": 1})
	_submit(PlanBuildingCommand.create(0, builder.id, "farm", _at(4)))
	builder.rest(core.content)
	_submit(MoveCommand.create(0, builder.id, _at(3)))
	assert_true(builder.waits)
	builder.rest(core.content)
	_end()
	assert_eq(builder.pos.cell.x, 3, "they do not walk back by themselves")
	assert_eq(builder.works.size(), 1, "the plan stays")
	var data: Dictionary = JSON.parse_string(JSON.stringify(builder.to_dict()))
	var saved: ArmyState = ArmyState.from_dict(data)
	assert_true(saved.waits and saved.works[0].pos.equals(_at(4)))
	_submit(PlanBuildingCommand.create(0, builder.id, "", WorldPos.new(), PlanBuildingCommand.RESUME))
	_end()
	assert_eq(builder.pos.cell.x, 4)


func test_the_places_for_a_building() -> void:
	var farm: SiteDef = core.content.get_site("farm")
	assert_eq(BuildCommand.places(core.content, core.state, 0, 0, farm).size(), WIDE * 3 - 1, "all but the citadel's tile")
	assert_true(BuildCommand.places(core.content, core.state, 1, 0, farm).is_empty(), "nobody obeys them")
	core.state.worlds[0].regions.list[0].free["human"] = 3
	assert_true(BuildCommand.places(core.content, core.state, 0, 0, farm).is_empty(), "too few people")
	assert_true(BuildCommand.places(core.content, core.state, 0, 0, core.content.get_site("mine")).is_empty(), "no mountains")


func test_nothing_is_planned_in_unexplored_land() -> void:
	core.state.fog = true
	core.state.players[0].is_ai = false
	var builder: ArmyState = _army(Vector2i(2, 1), {"builder": 1})
	Sight.explore_all(core.content, core.state)
	var tiles: Array[Vector2i] = BuildCommand.places(core.content, core.state, 0, 0, core.content.get_site("farm"))
	assert_between(tiles.size(), 5, 25, "only what they have seen")
	assert_true(tiles.has(Vector2i(4, 1)))
	assert_string_contains(PlanBuildingCommand.create(0, builder.id, "farm", _at(20)).validate(core.content, core.state).reason, "unexplored")
