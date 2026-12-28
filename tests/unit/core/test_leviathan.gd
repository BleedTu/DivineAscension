extends GutTest
## The Leviathan ([Leviathan]): one in a game, found, tamed, fed, swimming, swallowing ships, and the small world inside it.

var core: GameCore
var state: GameState
var content: ContentDB
var beast: LeviathanState
var rules: LeviathanDef
var herald: ArmyState


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(7, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.roaming = true
	setup.fog = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	beast = state.leviathan
	rules = content.abyss.leviathan
	herald = state.armies_of(0).filter(func(army: ArmyState) -> bool: return Cult.cube_of(content, state, army) != null)[0]


func _outer() -> SiteState:
	return state.get_site(beast.site)


func _go(army: ArmyState, pos: WorldPos) -> void:
	army.pos = pos.duplicate_pos()
	army.rest(content)


func _own(player: int) -> void:
	Leviathan._take(state, player)


## Lets it lie at the surface at a sea tile beside land where nobody is; the land tile is returned.
func _surface() -> WorldPos:
	var map: WorldMap = state.worlds[0]
	for tile: int in map.tiles.size():
		var pos: WorldPos = WorldPos.at(0, Vector2i(tile % map.width, floori(float(tile) / map.width)))
		if not Leviathan._fits(content, state, pos) or state.site_at(pos) != null:
			continue
		for step: Vector2i in Pathfinder.STRAIGHT:
			var land: WorldPos = WorldPos.at(0, pos.cell + step)
			if map.in_bounds(land.cell) and map.terrain_at(land.cell) == "plains" and state.site_at(land) == null and state.armies_at(land).is_empty():
				Leviathan._swim_to(state, pos, 0)
				return land
	return null


# --- Finding it ---

func test_there_is_one_and_it_lies_in_the_deep_with_nine_tiles_inside() -> void:
	assert_not_null(beast)
	assert_eq(state.sites_of_kinds(["leviathan"]).size(), 1)
	assert_true(content.abyss.terrain.has(state.worlds[_outer().pos.world].terrain_at(_outer().pos.cell)))
	var inside: WorldMap = state.worlds[beast.world]
	var ground: int = 0
	for tile: int in inside.tiles:
		ground += 1 if inside.palette[tile] == rules.ground else 0
	assert_eq(ground, 9 + 1, "3 x 3 and the throat")
	assert_true(_outer().link.equals(state.get_site(beast.throat).pos))
	assert_true(state.get_site(beast.throat).link.equals(_outer().pos))


func test_it_looks_like_ruins_until_somebody_steps_on_it() -> void:
	assert_eq(Leviathan.seen_as(content, state, 0, _outer()), "ruins")
	_go(herald, WorldPos.at(_outer().pos.world, _outer().pos.cell + Vector2i(1, 0)))
	assert_eq(Leviathan.noticed(state).size(), 0)
	_go(herald, _outer().pos)
	assert_eq(Leviathan.noticed(state).size(), 1)
	assert_eq(Leviathan.noticed(state).size(), 0, "told once")
	assert_eq(Leviathan.seen_as(content, state, 0, _outer()), "leviathan")
	assert_eq(Leviathan.seen_as(content, state, 1, _outer()), "ruins", "others know nothing")
	_surface()
	assert_eq(Leviathan.seen_as(content, state, 1, _outer()), "leviathan", "but at the surface everybody sees it")


func test_it_drifts_in_the_deep_while_it_is_wild() -> void:
	var places: Dictionary[Vector2i, bool] = {}
	for _month: int in 30:
		Leviathan._drift(content, state)
		places[_outer().pos.cell] = true
		assert_true(content.abyss.terrain.has(state.worlds[_outer().pos.world].terrain_at(_outer().pos.cell)))
		assert_true(state.get_site(beast.throat).link.equals(_outer().pos), "the way moves with it")
		assert_eq(state.gates()[Pathfinder.node(_outer().pos)], Pathfinder.node(state.get_site(beast.throat).pos))
	assert_gt(places.size(), 2)


# --- Taming ---

func test_five_hundred_captives_tame_it_for_certain() -> void:
	assert_eq([rules.chance(299), rules.chance(300), rules.chance(500)], [0, 3, 100])
	_go(herald, _outer().pos)
	assert_eq(Leviathan.feed_refusal(content, state, herald), "The army has neither captives nor slaves with it.")
	herald.captives = {"human": 299}
	assert_true(core.submit(LeviathanCommand.create(0, LeviathanCommand.FEED, herald.id)).ok)
	assert_eq(beast.given[0], 299)
	assert_eq(beast.owner, GameState.NOBODY)
	assert_eq(herald.captives.size(), 0)
	herald.captives = {"human": 201}
	assert_true(core.submit(LeviathanCommand.create(0, LeviathanCommand.FEED, herald.id)).ok)
	assert_eq(beast.owner, 0)
	assert_eq(_outer().owner, 0)


func test_from_three_hundred_on_it_may_be_tamed_once_a_month() -> void:
	_go(herald, _outer().pos)
	var tamed: int = 0
	for month: int in 200:
		state.turn += 1
		beast.given[0] = 440
		herald.captives = {"human": 10}
		Leviathan.feed(content, state, herald)
		if beast.owner == 0:
			tamed += 1
			_own(GameState.NOBODY)
			continue
		beast.given[0] = 440
		herald.captives = {"human": 10}
		Leviathan.feed(content, state, herald)
		assert_eq(beast.owner, GameState.NOBODY, "only one try a month")
	assert_between(tamed, 35, 85, "about 30 percent")


func test_slaves_do_too_but_the_others_rise() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 1, _outer().pos.cell, {"captain": 1, "slave": 40})
	_go(army, _outer().pos)
	assert_eq(Leviathan.gifts_of(content, army), 40)
	Leviathan.feed(content, state, army)
	assert_eq(beast.given[1], 40)
	assert_eq(army.size(), 1)
	assert_eq(state.players[1].moods[ClassesDef.SLAVES].rebellion, Classes.FULL_REBELLION)


func test_wild_it_may_eat_those_without_captives() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 1, _outer().pos.cell, {"captain": 1, "militia": 60})
	_go(army, _outer().pos)
	army.captives = {"human": 1}
	for _month: int in 30:
		Leviathan._bite(content, state, [])
	assert_eq(army.size(), 61, "captives keep it calm")
	army.captives.clear()
	var events: Array[GameEvent] = []
	while events.is_empty():
		Leviathan._bite(content, state, events)
	assert_eq(army.size(), 51, "15 percent")
	assert_eq(army.commander().def_id, "captain")


# --- Under an owner ---

func test_it_eats_captives_or_food_and_breaks_free_when_it_starves() -> void:
	_own(0)
	beast.belly = 10
	state.players[0].resources["food"] = 130
	Leviathan._eat(content, state, [])
	assert_eq(Vector2i(beast.belly, state.players[0].resources["food"]), Vector2i(2, 130))
	Leviathan._eat(content, state, [])
	assert_eq(state.players[0].resources["food"], 30)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"lesser_cultist": 1, "undead_servant": 19})
	_go(army, WorldPos.at(beast.world, Vector2i(3, 3)))
	var pens: SiteState = SiteState.create(state.new_id(), content.get_site("drowned_pens"), WorldPos.at(beast.world, Vector2i(2, 2)))
	pens.owner = 0
	pens.captives = {"human": 50}
	state.sites[pens.id] = pens
	Leviathan._eat(content, state, [])
	assert_eq(Vector2i(army.size(), Horde.count(pens.captives)), Vector2i(18, 45), "a tenth of who is inside")
	Leviathan._eat(content, state, [])
	assert_eq(beast.owner, 0)
	Leviathan._eat(content, state, [])
	assert_eq(beast.owner, GameState.NOBODY)
	assert_eq(_outer().owner, GameState.NOBODY)
	assert_eq(pens.owner, 0, "what is built inside stays")


func test_it_swims_three_tiles_a_month_and_only_for_its_owner() -> void:
	var tiles: Dictionary[Vector2i, int] = Leviathan.reach(content, state)
	assert_gt(tiles.size(), 5)
	var far: Vector2i = tiles.keys()[-1]
	assert_false(core.submit(LeviathanCommand.create(0, LeviathanCommand.SWIM, -1, far)).ok)
	_own(0)
	assert_true(core.submit(LeviathanCommand.create(0, LeviathanCommand.SWIM, -1, far)).ok)
	assert_eq(_outer().pos.cell, far)
	assert_eq(Leviathan.steps_left(content, state), rules.speed - tiles[far])
	assert_false(core.submit(LeviathanCommand.create(0, LeviathanCommand.TURN)).ok, "that takes the whole month")


func test_it_comes_up_and_people_go_ashore_and_back() -> void:
	_own(0)
	var land: WorldPos = _surface()
	assert_true(Leviathan.is_up(state))
	_go(herald, state.get_site(beast.throat).pos)
	assert_true(core.submit(LeviathanCommand.create(0, LeviathanCommand.CROSS, herald.id)).ok)
	assert_eq(herald.pos.world, 0)
	assert_true(Leviathan.near(herald.pos.cell, _outer().pos.cell))
	assert_eq(herald.ap, 0)
	_go(herald, land)
	assert_true(core.submit(LeviathanCommand.create(0, LeviathanCommand.CROSS, herald.id)).ok)
	assert_true(herald.pos.equals(state.get_site(beast.throat).pos))
	assert_true(core.submit(LeviathanCommand.create(0, LeviathanCommand.TURN)).ok == (Leviathan.other_side(content, state) != null) or not Leviathan.is_up(state))


func test_it_swallows_one_enemy_fleet_a_month() -> void:
	_own(0)
	_surface()
	var water: WorldPos = null
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			var pos: WorldPos = WorldPos.at(0, _outer().pos.cell + Vector2i(x, y))
			if state.worlds[0].in_bounds(pos.cell) and Ships.on_water(content, state, pos):
				water = pos
	var outcomes: Dictionary[bool, int] = {true: 0, false: 0}
	for month: int in 120:
		state.turn += 1
		beast.belly = 0
		var fleet: ArmyState = TestFixtures.add_army(core, 1, water.cell, {"captain": 1, "militia": 19, "ship": 1})
		_go(fleet, water)
		assert_eq(Leviathan.swallow(content, state)[0].type, GameEvent.LEVIATHAN_SWALLOWED)
		var alive: bool = state.get_army(fleet.id) != null
		outcomes[alive] += 1
		if alive:
			assert_eq(fleet.pos.world, beast.world)
			assert_between(fleet.size(), 6, 12)
			assert_eq(fleet.commander().def_id, "captain")
			assert_eq(beast.belly, 20 - fleet.size())
			state.remove_army(fleet.id)
		else:
			assert_eq(beast.belly, 20)
		assert_eq(Leviathan.swallow(content, state).size(), 0, "once a month")
	assert_between(outcomes[true], 20, 55, "about 30 percent")


func test_whoever_is_alone_inside_has_it() -> void:
	_own(0)
	var foe: ArmyState = TestFixtures.add_army(core, 1, Vector2i(1, 1), {"captain": 1, "militia": 5})
	_go(foe, state.get_site(beast.throat).pos)
	_go(herald, WorldPos.at(beast.world, Vector2i(3, 3)))
	assert_eq(Leviathan._who_holds_it(content, state).size(), 0, "its owner still has somebody inside")
	_go(herald, _outer().pos)
	assert_eq(Leviathan._who_holds_it(content, state).size(), 1)
	assert_eq(beast.owner, 1)


# --- Inside ---

func test_the_cult_builds_inside_without_control_but_no_nets() -> void:
	for kind: String in ["drowned_pens", "spawning_pool", "tide_altar"]:
		assert_true(content.get_site(kind).build.terrain.has(rules.ground), kind)
	assert_false(content.get_site("black_nets").build.terrain.has(rules.ground), "food stays a problem")
	state.fog = false
	for resource: String in ["gold", "wood", "stone", "blue_gems"]:
		state.players[0].resources[resource] = 500
	assert_eq(BuildCommand.places(content, state, 0, beast.world, content.get_site("drowned_pens")).size(), 9)
	var builder: ArmyState = state.armies_of(0).filter(func(army: ArmyState) -> bool: return Builders.leads(content, army))[0]
	_go(builder, WorldPos.at(beast.world, Vector2i(3, 3)))
	assert_true(core.submit(BuildCommand.create(0, builder.id, "drowned_pens")).ok)


func test_a_saved_game_and_months_with_it() -> void:
	_own(0)
	beast.belly = 30
	beast.given[1] = 120
	beast.tried[1] = 4
	assert_eq(GameState.from_dict(state.to_dict()).leviathan.to_dict(), beast.to_dict())
	assert_eq((CommandCodec.from_dict(LeviathanCommand.create(0, LeviathanCommand.SWIM, -1, Vector2i(3, 4)).to_dict()) as LeviathanCommand).cell, Vector2i(3, 4))
	for _month: int in 3:
		for player: int in 2:
			assert_true(core.submit(EndTurnCommand.create(player)).ok)
	assert_eq(state.turn, 3)
	assert_eq(beast.belly, 30 - 3 * rules.eats_captives)
