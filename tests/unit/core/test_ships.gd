extends GutTest
## Ships: going aboard, sailing, landing, stealing, battles at sea, wrecks and drowning ([Ships]), and the docks that build them.

const HERE: Dictionary[String, int] = {"dawn_herald": 1, "dawn_swordsman": 9}

var core: GameCore
var state: GameState
var content: ContentDB


func before_each() -> void:
	# Land, four tiles of sea, land.
	core = TestFixtures.arena(PackedStringArray(["pp~~~~pp", "pp~~~~pp", "pp~~~~pp"]))
	state = core.state
	content = core.content


func _ship(owner_id: int, cell: Vector2i, count: int = 1) -> ArmyState:
	var ships: ArmyState = TestFixtures.add_army(core, owner_id, cell, {"ship": count})
	ships.leader_id = 0
	return ships


func _go(army: ArmyState, cell: Vector2i) -> CommandResult:
	return core.submit(MoveCommand.create(army.owner, army.id, WorldPos.at(0, cell)))


func _rest() -> void:
	for army: ArmyState in state.all_armies():
		army.rest(content)


func _ships_at(cell: Vector2i, owner_id: int) -> int:
	var count: int = 0
	for army: ArmyState in state.armies_at(WorldPos.at(0, cell)):
		count += army.count_of("ship") if army.owner == owner_id else 0
	return count


func _aboard(owner_id: int, cell: Vector2i, units: Dictionary[String, int]) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, owner_id, cell, units)
	army.units.append(UnitState.create(state.new_id(), content.get_unit("ship")))
	army.rest(content)
	return army


# --- Aboard, over the sea and ashore ---

func test_an_army_goes_aboard_sails_and_lands_and_its_ship_waits() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), HERE)
	assert_false(core.reach_of(army.id).can_reach(Vector3i(2, 1, 0)), "no ship")
	_ship(0, Vector2i(2, 1))
	var reach: Pathfinder.Reach = core.reach_of(army.id)
	assert_true(reach.can_reach(Vector3i(2, 1, 0)))
	assert_false(reach.costs.has(Vector3i(2, 1, 0)), "computer players do not know how to sail")
	assert_true(_go(army, Vector2i(2, 1)).ok)
	assert_eq(army.count_of("ship"), 1)
	assert_eq(army.ap, 0, "going aboard ends its month")
	_rest()
	assert_eq(army.ap, content.get_unit("ship").move, "at the pace of the ship")
	reach = core.reach_of(army.id)
	assert_true(reach.can_reach(Vector3i(5, 0, 0)))
	assert_true(reach.can_reach(Vector3i(6, 1, 0)), "to the other shore")
	assert_false(reach.can_reach(Vector3i(7, 1, 0)), "but no farther than the coast")
	assert_true(_go(army, Vector2i(6, 1)).ok)
	assert_eq(army.count_of("ship"), 0)
	assert_eq(army.size(), 10)
	assert_eq(army.ap, 0)
	assert_eq(_ships_at(Vector2i(5, 1), 0) + _ships_at(Vector2i(5, 0), 0) + _ships_at(Vector2i(5, 2), 0), 1, "the ship waits at the coast")


func test_everyone_needs_a_place() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_swordsman": 40})
	_ship(0, Vector2i(2, 1))
	assert_eq(Ships.needs(content, army), 41)
	assert_false(core.reach_of(army.id).can_reach(Vector3i(2, 1, 0)))
	assert_string_contains(_go(army, Vector2i(2, 1)).reason, "ship")
	_ship(0, Vector2i(2, 1), 2)
	assert_true(_go(army, Vector2i(2, 1)).ok)
	assert_eq(army.count_of("ship"), 2, "no more than it needs")
	assert_eq(_ships_at(Vector2i(2, 1), 0), 3)


func test_large_beings_take_more_places_and_swimmers_none() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "throne_warden": 1, "naga_guard": 5})
	assert_eq(Ships.needs(content, army), 10)


func test_two_armies_can_share_a_ship_but_nobody_is_left_in_the_water() -> void:
	_ship(0, Vector2i(2, 1))
	var first: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), HERE)
	var second: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), HERE)
	assert_true(_go(first, Vector2i(2, 1)).ok)
	assert_true(_go(second, Vector2i(2, 1)).ok)
	assert_eq(second.count_of("ship"), 0)
	_rest()
	assert_false(core.reach_of(first.id).can_reach(Vector3i(4, 1, 0)), "the others need the ship")
	assert_true(core.reach_of(second.id).can_reach(Vector3i(1, 1, 0)), "but both can go ashore")
	assert_true(_go(second, Vector2i(1, 1)).ok)
	assert_true(core.reach_of(first.id).can_reach(Vector3i(4, 1, 0)))
	var ship: UnitState = first.units.filter(func(unit: UnitState) -> bool: return unit.def_id == "ship")[0]
	assert_false(core.submit(DismissUnitsCommand.create(0, first.id, [ship.id] as Array[int])).ok)


func test_a_route_leads_aboard_and_ashore() -> void:
	var army: ArmyState = _aboard(0, Vector2i(2, 1), HERE)
	army.ap = 1
	var route: Route = Route.find(content, state, army, WorldPos.at(0, Vector2i(6, 1)))
	assert_not_null(route)
	assert_eq(route.length(), 2)


func test_a_far_voyage_looks_only_for_the_landing_it_wants() -> void:
	var army: ArmyState = _aboard(0, Vector2i(2, 1), HERE)
	army.ap = 0
	var goal: Vector3i = Vector3i(6, 1, 0)
	var reach: Pathfinder.Reach = Route._far_reach(content, state, army, goal)
	assert_eq(reach.last_from.size(), 1, "not for every other shore on the way: on an ocean there are thousands")
	assert_eq(reach.cost_to(goal), 4)
	assert_eq(reach.path_to(goal)[-1], goal)
	TestFixtures.add_army(core, 1, Vector2i(6, 1), {"militia": 2})
	var route: Route = Route.find(content, state, army, WorldPos.at(0, Vector2i(6, 1)))
	assert_true(route.attacking, "a landing against enemies too")
	assert_eq(route.cost, 4)


func test_a_far_way_leads_to_a_waiting_ship() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 1), HERE)
	army.ap = 0
	assert_null(Route.find(content, state, army, WorldPos.at(0, Vector2i(2, 1))))
	_ship(0, Vector2i(2, 1))
	assert_eq(Route.find(content, state, army, WorldPos.at(0, Vector2i(2, 1))).steps.size(), 2)


# --- Whose ship is it? ---

func test_an_unguarded_ship_is_stolen_a_guarded_one_is_not() -> void:
	_ship(1, Vector2i(2, 1))
	var thief: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), HERE)
	var guarded: ArmyState = _ship(1, Vector2i(2, 0))
	guarded.units.append(UnitState.create(state.new_id(), content.get_unit("militia")))
	var reach: Pathfinder.Reach = core.reach_of(thief.id)
	assert_true(reach.can_attack(Vector3i(2, 0, 0)))
	assert_true(reach.can_reach(Vector3i(2, 1, 0)))
	assert_true(_go(thief, Vector2i(2, 1)).ok)
	assert_eq(thief.count_of("ship"), 1)
	assert_eq(_ships_at(Vector2i(2, 1), 1), 0)


func test_beaten_guards_leave_their_ship_to_the_winner_on_the_shore() -> void:
	var guarded: ArmyState = _ship(1, Vector2i(2, 1))
	guarded.units.append(UnitState.create(state.new_id(), content.get_unit("militia")))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_swordsman": 30, "dawn_archer": 20})
	var events: Array[GameEvent] = ConquestRules.attack(content, state, [army] as Array[ArmyState], WorldPos.at(0, Vector2i(2, 1)))
	assert_eq(army.pos.cell, Vector2i(1, 1), "nobody walks on the water")
	assert_null(state.get_army(guarded.id))
	var sunk: int = events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.SHIP_SUNK).size()
	assert_eq(_ships_at(Vector2i(2, 1), 0) + sunk, 1)


# --- Battles ---

func test_ships_wait_offshore_when_their_army_attacks_the_coast() -> void:
	var army: ArmyState = _aboard(0, Vector2i(2, 1), {"dawn_herald": 1, "dawn_swordsman": 30})
	TestFixtures.add_army(core, 1, Vector2i(1, 1), {"militia": 3})
	assert_true(core.reach_of(army.id).can_attack(Vector3i(1, 1, 0)))
	var events: Array[GameEvent] = ConquestRules.attack(content, state, [army] as Array[ArmyState], WorldPos.at(0, Vector2i(1, 1)))
	var units: Array = events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.BATTLE)[0].data["units"]
	assert_false(units.any(func(unit: Dictionary) -> bool: return unit["def"] == "ship"))
	assert_eq(army.pos.cell, Vector2i(1, 1))
	assert_eq(army.count_of("ship"), 0)
	assert_eq(_ships_at(Vector2i(2, 1), 0), 1)


func test_a_battle_at_sea_is_fought_with_the_ships_and_the_loser_gives_them_up() -> void:
	var strong: ArmyState = _aboard(0, Vector2i(3, 1), {"dawn_herald": 1, "dawn_swordsman": 38})
	var weak: ArmyState = _aboard(1, Vector2i(4, 1), {"captain": 1, "militia": 4})
	var events: Array[GameEvent] = ConquestRules.attack(content, state, [strong] as Array[ArmyState], weak.pos.duplicate_pos())
	var battle: Dictionary = events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.BATTLE)[0].data
	assert_eq(DictRead.get_array(DictRead.get_dict(DictRead.get_dict(battle, "field"), "decks"), "ships").size(), 2, "on both ships")
	assert_eq(DictRead.get_int(battle, "winner", -1), Battle.ATTACKER)
	assert_eq(strong.pos.cell, Vector2i(4, 1))
	assert_eq(_ships_at(Vector2i(4, 1), 1), 0)
	var sunk: int = events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.SHIP_SUNK).size()
	assert_eq(_ships_at(Vector2i(4, 1), 0) + sunk, 2)


func test_those_without_a_ship_drown_and_get_only_a_tile_far() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 1), HERE)
	var before: int = army.units[1].hp
	Ships.hold_back(content, state)
	assert_eq(army.ap, 1)
	assert_true(core.reach_of(army.id).can_reach(Vector3i(2, 1, 0)))
	assert_false(core.reach_of(army.id).can_reach(Vector3i(1, 1, 0)))
	var events: Array[GameEvent] = Ships.month_passed(content, state)
	assert_eq(DictRead.get_string(events[0].data, "why"), "water")
	assert_eq(army.units[1].hp, before - ceili(content.get_unit("dawn_swordsman").hp / 2.0))
	_ship(0, Vector2i(3, 1))
	assert_eq(Ships.month_passed(content, state).size(), 0, "a ship on the tile has room for them")


func test_ships_and_docks_are_in_a_saved_game() -> void:
	_ship(0, Vector2i(3, 1), 2)
	var dock: SiteState = TestFixtures.add_site(core, "port", Vector2i(1, 1), 0)
	dock.ship_turn = 4
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var again: GameState = GameCore.from_save_dict(content, parsed).state
	assert_eq(again.get_site(dock.id).ship_turn, 4)
	assert_true(Ships.adrift(content, again.armies_at(WorldPos.at(0, Vector2i(3, 1)))[0]))


# --- Docks ---

func test_a_dock_needs_a_builder_and_a_port_does_not() -> void:
	var dock: SiteState = TestFixtures.add_site(core, "dock", Vector2i(1, 1), 0)
	state.players[0].resources["gold"] = 1000
	state.players[0].resources["wood"] = 1000
	state.players[0].resources["iron"] = 1000
	var order: BuildShipCommand = BuildShipCommand.create(0, dock.id, "ship")
	assert_false(core.submit(order).ok, "nobody there to build it")
	var builder: ArmyState = Builders.raise(content, state, dock.pos, 0, content.get_unit("builder"))
	assert_true(core.submit(order).ok)
	assert_eq(builder.points_left(), 0)
	assert_eq(state.players[0].resources["wood"], 1000 - content.get_unit("ship").cost["wood"])
	assert_eq(_ships_at(Vector2i(2, 1), 0), 1)
	builder.rest(content)
	assert_false(core.submit(order).ok, "one a month")
	state.turn += 1
	state.remove_army(builder.id)
	dock.def_id = "port"
	assert_true(core.submit(order).ok)
	assert_eq(_ships_at(Vector2i(2, 1), 0), 2)


func test_a_builder_can_go_aboard_too() -> void:
	_ship(0, Vector2i(2, 1))
	var builder: ArmyState = Builders.raise(content, state, WorldPos.at(0, Vector2i(1, 1)), 0, content.get_unit("builder"))
	assert_true(_go(builder, Vector2i(2, 1)).ok)
	_rest()
	assert_true(core.reach_of(builder.id).can_reach(Vector3i(6, 1, 0)))


func test_docks_stand_only_beside_the_sea() -> void:
	assert_eq(Ships.wet_sides(content, state, WorldPos.at(0, Vector2i(1, 1))), 1)
	assert_eq(Ships.wet_sides(content, state, WorldPos.at(0, Vector2i(0, 1))), 0)
	for kind: String in ["dock", "harbour", "port"]:
		assert_not_null(content.get_site(kind).ships)
	assert_eq(content.get_site("dock").levy_slots, 0)
	assert_eq(content.get_site("harbour").levy_slots, 1)
	assert_eq(content.get_site("port").levy_slots, 2)
	assert_false(content.get_site("port").ships.builder)


# --- Beneath ---

func test_a_ship_that_sinks_becomes_a_wreck_below() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.map_size = 64
	var whole: GameCore = GameCore.new_game(content, setup)
	var below: int = whole.state.world_index_of("underwater")
	var found: Dictionary[String, String] = {}
	for y: int in whole.state.worlds[0].height:
		for x: int in whole.state.worlds[0].width:
			var at: WorldPos = WorldPos.at(0, Vector2i(x, y))
			var ground: WorldPos = WorldPos.at(below, at.cell)
			var biome: SeaDef.Biome = Depths.biome_at(content, whole.state, ground)
			if biome == null or found.has(biome.id) or whole.state.site_at(ground) != null or not Ships.on_water(content, whole.state, at) \
					or not content.get_terrain(whole.state.worlds[below].terrain_at(ground.cell)).passable:
				continue
			var told: GameEvent = Ships.sink(content, whole.state, 0, at, "ship")
			found[biome.id] = whole.state.get_site(DictRead.get_int(told.data, "wreck")).def_id
	assert_eq(found["coral_gardens"], "shipwreck_reef")
	assert_false(content.get_site("shipwreck_reef").plunder.goods.has("wood") or content.get_site("shipwreck_reef").plunder.goods.has("iron"))
	assert_eq(found["abyss"], "shipwreck")
