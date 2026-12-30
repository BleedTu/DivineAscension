extends GutTest
## The Children of the Sunken City ([Cult]): their start at a dock, captives, the changed water, the Perfect Cube, and the Herald's return.

var core: GameCore
var state: GameState
var content: ContentDB
var cult: CultDef
var player: PlayerState
var home: SiteState
var herald: ArmyState


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	player = state.players[0]
	cult = Cult.of(content, player)
	home = state.get_site(player.home_site)
	herald = state.armies_of(0).filter(func(army: ArmyState) -> bool: return cult.is_hero(army.commander().def_id))[0]


func _cast(ritual: String) -> CommandResult:
	herald.rest(content)
	return core.submit(CastRitualCommand.create(0, herald.id, ritual))


func _months(count: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for _month: int in count:
		events.append_array(Cult.month_passed(content, state))
		state.turn += 1
	return events


func _of_kind(events: Array[GameEvent], type: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type)


# --- The start ---

func test_the_cult_starts_at_a_dock_by_the_open_sea_without_its_region() -> void:
	assert_eq(home.def_id, "old_dock")
	assert_gt(Ships.wet_sides(content, state, home.pos), 0)
	assert_not_null(Ships.slipway(content, state, home))
	assert_eq(Horde.count(home.captives), cult.captives)
	assert_not_null(Cult.cube_of(content, state, herald))
	assert_eq(RegionControl.force_at(content, state, home), Vector2i(20, 2), "hardly any control, though it is their home")
	assert_true(BuildShipCommand.builds_at(content, home))
	assert_eq(Relations.level(content, state, 0, NpcFactions.seat_of(state, "naga").id), Relations.IRREDEEMABLE)


func test_newly_turned_guard_the_dock_and_the_herald_stays_veiled() -> void:
	var guards: Array[ArmyState] = state.armies_at(home.pos).filter(func(army: ArmyState) -> bool: return army.owner == 0 and army.leaderless())
	assert_eq(guards.size(), 1)
	assert_eq([guards[0].count_of("whispered_villager"), guards[0].count_of("maddened_militiaman"), guards[0].count_of("hollow_crossbowman")], [5, 3, 2])
	assert_true(Veil.hides(core.content, state, herald), "nobody sees the Herald")


func test_its_port_lies_at_the_open_sea_and_at_no_lake() -> void:
	for game_seed: int in [2, 12]:
		var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
		setup.map_size = 64
		setup.regions = true
		setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
		var other: GameState = GameCore.new_game(content, setup).state
		var port: SiteState = other.get_site(other.players[0].home_site)
		var map: WorldMap = other.worlds[port.pos.world]
		var waters: PackedInt32Array = Landmass.of(content, map, Merchants._open(content, true))
		assert_gt(waters[0], 0)
		assert_true(Pathfinder.STRAIGHT.any(func(step: Vector2i) -> bool:
			var beside: Vector2i = port.pos.cell + step
			return map.in_bounds(beside) and waters[beside.y * map.width + beside.x] == waters[0]), "seed %d" % game_seed)


func test_two_pens_beneath_the_sea_belong_to_it_from_the_start() -> void:
	var pens: Array[SiteState] = state.sites_of(0).filter(func(site: SiteState) -> bool: return site.def_id == "drowned_pens")
	assert_eq(pens.size(), 2)
	for site: SiteState in pens:
		assert_eq(site.pos.world, Depths.beneath(state, home.pos.world))
		assert_eq([site.building, Horde.count(site.captives)], [0, 10])
		var map: RegionMap = state.worlds[site.pos.world].regions
		assert_gt(map.share_at(0, map.tile_of(site.pos.cell)), 50, "the ground is theirs")
	assert_lt(Bands._gap(pens[0].pos, pens[1].pos), 12, "near each other")


func test_nobody_gets_the_cult_as_an_opponent_unasked() -> void:
	for faction_id: String in content.faction_order:
		assert_ne(Game.default_setup(1, faction_id, 64).seats[1].faction_id, "sunken_cult")


# --- The water ---

func test_the_changed_water_turns_every_captive_within_its_months() -> void:
	assert_true(_cast("change_the_water").ok)
	assert_eq(home.water, 3)
	assert_false(_cast("change_the_water").ok, "it is changed already")
	var before: int = 0
	var turned: int = 0
	for month: int in 3:
		var events: Array[GameEvent] = _months(1)
		turned += DictRead.get_int(_of_kind(events, GameEvent.WATER_TURNED)[0].data, "count")
		assert_gt(turned, before, "some every month")
		before = turned
	assert_eq(turned, cult.captives)
	assert_eq(Horde.count(home.captives), 0)
	assert_eq(home.water, 0)
	var made: int = 0
	for army: ArmyState in state.armies_at(home.pos):
		for unit_id: String in cult.changed:
			made += army.count_of(unit_id)
	assert_eq(made, cult.captives + 10, "and the guard from the start")


func test_the_water_needs_captives_and_a_dock() -> void:
	home.captives.clear()
	assert_false(_cast("change_the_water").ok)
	herald.captives["human"] = 5
	assert_true(_cast("change_the_water").ok, "those the army brought")
	assert_eq(Horde.count(home.captives), 5)
	home.water = 0
	herald.pos = WorldPos.at(0, home.pos.cell + Vector2i(1, 1))
	herald.captives["human"] = 5
	assert_false(_cast("change_the_water").ok)


# --- Captives ---

func test_a_battle_won_brings_captives_and_one_lost_frees_them() -> void:
	herald.units.append_array(range(20).map(func(_i: int) -> UnitState: return UnitState.create(state.new_id(), content.get_unit("deep_one_ravager"))))
	var beside: WorldPos = WorldPos.at(0, home.pos.cell)
	var prey: ArmyState = TestFixtures.add_army(core, 1, beside.cell, {"militia": 10})
	var fallen: Array[int] = []
	for unit: UnitState in prey.units:
		fallen.append(unit.id)
	var events: Array[GameEvent] = Cult.after_battle(content, state, [herald] as Array[ArmyState], [prey] as Array[ArmyState], fallen)
	assert_eq(Horde.count(herald.captives), 5, "half of the fallen")
	assert_eq(_of_kind(events, GameEvent.CAPTIVES_TAKEN).size(), 1)
	assert_eq(ArmyState.from_dict(herald.to_dict()).captives, herald.captives)
	events = Cult.after_battle(content, state, [prey] as Array[ArmyState], [herald] as Array[ArmyState], [] as Array[int])
	assert_eq(_of_kind(events, GameEvent.CAPTIVES_FREED).size(), 1)
	assert_eq(Horde.count(herald.captives), 0)


func test_a_place_taken_gives_a_tenth_of_its_people() -> void:
	herald.units.append_array(range(30).map(func(_i: int) -> UnitState: return UnitState.create(state.new_id(), content.get_unit("deep_one_ravager"))))
	var citadel: SiteState = state.get_site(state.players[1].home_site)
	var region: RegionMap.Region = Population.region_at(state, citadel.pos)
	region.free["human"] = 200
	Cult.after_conquest(content, state, herald, citadel)
	assert_eq(Horde.count(herald.captives), ceili(content.get_site("citadel").people * cult.conquest / 100.0))
	assert_eq(region.free["human"], 200 - Horde.count(herald.captives))


func test_captives_are_held_at_the_dock_and_free_when_it_falls() -> void:
	home.captives.clear()
	herald.captives["human"] = 2
	_months(1)
	assert_eq(Horde.count(home.captives), 2)
	assert_eq(Horde.count(herald.captives), 0)


# --- The Cube ---

func test_the_first_offering_is_made_once() -> void:
	var gems: int = player.resources["blue_gems"]
	assert_true(_cast("first_offering").ok)
	assert_eq(Cult.cube_of(content, state, herald).count, 4)
	assert_eq(player.resources["blue_gems"], gems + 6)
	assert_eq(Horde.count(home.captives), cult.captives, "none of the captives")
	assert_false(_cast("first_offering").ok)


func test_the_cube_counts_and_changes_the_herald() -> void:
	assert_true(_cast("feed_the_cube").ok)
	var cube: ItemState = Cult.cube_of(content, state, herald)
	assert_eq(cube.count, cult.captives)
	assert_eq(Cult.next_level(cult, cube.count), 2000)
	assert_false(_cast("feed_the_cube").ok, "nobody is left")
	assert_false(_cast("mantle_of_the_deep").ok, "not at his first level")
	cube.count = 1990
	herald.captives["human"] = 10
	var result: CommandResult = _cast("feed_the_cube")
	assert_eq(_of_kind(result.events, GameEvent.HERALD_CHANGED).size(), 1)
	assert_eq(herald.commander().def_id, "dream_herald_2")
	assert_eq(Cult.next_level(cult, cube.count), 0)
	player.resources["blue_gems"] = 10
	assert_true(_cast("mantle_of_the_deep").ok)
	for unit: UnitState in herald.units:
		assert_true(Traits.fighting_def(content, herald, unit).has_rule(TraitDef.PRESSURE_HARDY))


func test_the_pressure_harms_him_only_at_first() -> void:
	assert_false(content.get_unit("dream_herald").has_rule(TraitDef.PRESSURE_HARDY))
	assert_false(content.get_unit("lesser_cultist").has_rule(TraitDef.PRESSURE_HARDY))
	assert_true(content.get_unit("dream_herald_2").has_rule(TraitDef.PRESSURE_HARDY))
	assert_true(content.get_unit("tentacle_cultist").has_rule(TraitDef.PRESSURE_HARDY))


func test_the_cube_cannot_be_put_away() -> void:
	var cube: ItemState = Cult.cube_of(content, state, herald)
	assert_false(core.submit(EquipItemCommand.create(0, herald.id, cube.id, ItemState.BAGGAGE)).ok)


# --- His return ---

func test_when_the_herald_dies_a_commander_at_a_dock_becomes_him() -> void:
	herald.commander().xp = 55
	Cult.cube_of(content, state, herald).count = 700
	_months(1)
	assert_eq(player.herald_xp, 55)
	state.remove_army(herald.id)
	var events: Array[GameEvent] = _months(1)
	assert_eq(_of_kind(events, GameEvent.CUBE_LOST).size(), 1)
	assert_eq(_months(cult.returns + 1).size(), 0, "nobody is there to find it")
	var finder: ArmyState = TestFixtures.add_army(core, 0, home.pos.cell, {"lesser_cultist": 1})
	assert_eq(_of_kind(_months(1), GameEvent.CUBE_RISEN).size(), 1)
	assert_eq(_months(2).size(), 0, "it waits with them")
	var risen: ItemState = finder.items[0]
	assert_eq(risen.def_id, "risen_cube")
	assert_true(core.submit(UseItemCommand.create(0, finder.id, risen.id, finder.commander().id)).ok)
	assert_eq(finder.commander().def_id, "dream_herald")
	assert_eq(finder.commander().xp, 55, "as experienced as he was")
	var cube: ItemState = Cult.cube_of(content, state, finder)
	assert_eq(cube.bearer, finder.commander().id)
	assert_eq(cube.count, 0, "but the Cube begins anew")
	assert_eq(_months(1).size(), 0)


func test_all_of_it_is_in_a_saved_game() -> void:
	Cult.cube_of(content, state, herald).count = 321
	home.water = 2
	player.cube_back = 9
	player.herald_xp = 44
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var again: GameState = GameCore.from_save_dict(content, parsed).state
	assert_eq(Cult.cube_of(content, again, again.get_army(herald.id)).count, 321)
	assert_eq([again.get_site(home.id).water, again.players[0].cube_back, again.players[0].herald_xp], [2, 9, 44])


# --- Cultists ---

func test_captives_turn_at_random_the_strong_seldom_commanders_least() -> void:
	var drawn: Dictionary[String, int] = HordeDef.draw(cult.changed, 20000, GameRng.from_seed(3))
	assert_gt(drawn["whispered_villager"], drawn["deep_one_ravager"])
	assert_gt(drawn["deep_one_reefguard"], drawn["deep_one_devourer"])
	assert_gt(drawn["deep_one_devourer"], drawn["deep_one_tidecaller"])
	assert_gt(drawn["deep_one_tidecaller"], 0)


func test_the_herald_makes_a_cultist_of_fifty() -> void:
	player.resources["blue_gems"] = 50
	home.captives = {"human": 49}
	assert_false(_cast("call_a_cultist").ok)
	home.captives = {"human": 60}
	var armies: int = state.armies_of(0).size()
	var count: int = Cult.cube_of(content, state, herald).count
	assert_true(_cast("call_a_cultist").ok)
	assert_eq(Horde.count(home.captives), 10)
	assert_eq(state.armies_of(0).size(), armies + 1)
	assert_eq(state.armies_of(0)[-1].commander().def_id, "lesser_cultist")
	assert_eq(Cult.cube_of(content, state, herald).count, count, "the Cube does not count them")


func test_a_cultist_rises_by_his_own_offerings() -> void:
	var path: CultDef.Path = cult.paths["lesser_cultist"]
	assert_eq([path.chance(29), path.chance(30), path.chance(60), path.chance(500)], [0, 10, 25, 50])
	var army: ArmyState = Builders.raise(content, state, home.pos, 0, content.get_unit("lesser_cultist"))
	var needed: Array[int] = []
	player.resources["blue_gems"] = 5000
	for _try: int in 30:
		var unit: UnitState = UnitState.create(state.new_id(), content.get_unit("lesser_cultist"))
		army.units = [unit]
		army.leader_id = unit.id
		var given: int = 0
		while unit.def_id == "lesser_cultist" and given < 1000:
			home.captives = {"human": 10}
			army.rest(content)
			assert_true(core.submit(CastRitualCommand.create(0, army.id, "own_offering")).ok)
			given += 10
			assert_eq(UnitState.from_dict(unit.to_dict()).offered, given if unit.def_id == "lesser_cultist" else 0)
		assert_eq(unit.def_id, "tentacle_cultist")
		needed.append(given)
	needed.sort()
	assert_gte(needed[0], 30, "never before the baseline")
	assert_lt(needed[0], needed[-1], "it varies")
	home.captives = {"human": 9}
	army.rest(content)
	assert_false(core.submit(CastRitualCommand.create(0, army.id, "own_offering")).ok, "it takes ten")
	assert_false(_cast("own_offering").ok, "the Herald has the Cube for that")
