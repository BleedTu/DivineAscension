extends GutTest
## The nests of the Carapace Legion: raiders climb out of the sea, raid the coast for food and go home ([Bands]), and the nest grows by what
## they bring ([Broods]).

const SEA: int = 1
const NEST: Vector2i = Vector2i(12, 3)

var core: GameCore
var nest: SiteState


## Land at the left, eleven tiles of it, then sea with open sand beneath it, and a nest on the sea floor.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _y: int in 7:
		rows.append("ppppppppppp~~~~~~~")
	core = TestFixtures.arena_worlds([rows, rows])
	var floor_map: WorldMap = WorldMap.create("underwater", 18, 7, "sand_shelf")
	for y: int in 7:
		for x: int in 11:
			floor_map.set_terrain(Vector2i(x, y), "sea_rock")
	floor_map.above = 0
	core.state.worlds[SEA] = floor_map
	core.state.roaming = true
	core.state.armies.clear()
	core.state.turn = 12
	# No wild animals but those a test puts there.
	for world: int in 2:
		core.state.wildlife_rest[world] = 100000
	for player: PlayerState in core.state.players:
		player.resources["food"] = 1000
	nest = TestFixtures.add_site(core, "carapace_nest", NEST, GameState.NOBODY, SEA)


func _guard(units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, GameState.NEUTRAL, NEST, units, SEA)


func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
	events.append_array(Bands.month_passed(core.content, core.state))
	for army: ArmyState in core.state.armies.values():
		army.rest(core.content)
	core.state.turn += 1
	return events


func _raiders() -> ArmyState:
	for army: ArmyState in core.state.armies.values():
		if army.band != null:
			return army
	return null


func test_raiders_climb_out_of_the_sea_raid_and_bring_the_food_home() -> void:
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(8, 3), 0)
	_guard({"carapace_skitterer": 4, "carapace_scavenger": 4})
	Bands.send_raid(core.content, core.state, nest)
	var raiders: ArmyState = _raiders()
	assert_eq([raiders.units.size(), raiders.pos.world], [4, SEA])
	var worlds: Array[int] = [SEA]
	var raided: bool = false
	for _step: int in 60:
		for event: GameEvent in _month():
			if event.type == GameEvent.SITE_RAIDED:
				raided = true
				assert_eq(DictRead.get_int(event.data, "site"), village.id)
				assert_eq(DictRead.get_dict(event.data, "taken"), {"food": 20})
				assert_eq(raiders.band.food, 20, "they carry it")
		raiders = _raiders()
		if raiders == null:
			break
		if worlds[worlds.size() - 1] != raiders.pos.world:
			worlds.append(raiders.pos.world)
			assert_eq(raiders.pos.cell.x, 11, "through the water at the coast")
	assert_true(raided)
	assert_null(raiders, "home again")
	assert_eq(worlds, [SEA, 0, SEA] as Array[int], "up and down again")
	assert_eq([nest.store, nest.eaten], [20, 20])
	assert_eq(core.state.players[0].resources["food"], 980)
	assert_eq(Bands.guard_of(core.state, nest).units.size(), 8, "all are back")


func test_they_raid_only_near_the_sea() -> void:
	var far: SiteState = TestFixtures.add_site(core, "village", Vector2i(2, 3), 0)
	assert_false(Bands._by_the_sea(core.content, core.state, far.pos, 8), "nine tiles inland")
	assert_true(Bands._by_the_sea(core.content, core.state, WorldPos.at(0, Vector2i(3, 3)), 8))
	_guard({"carapace_skitterer": 4, "carapace_scavenger": 4})
	Bands.send_raid(core.content, core.state, nest)
	for _step: int in 12:
		for event: GameEvent in _month():
			assert_ne(event.type, GameEvent.SITE_RAIDED)
			assert_ne(event.type, GameEvent.ATTACK_ORDERED)


func test_no_raid_in_the_first_year_and_the_broodmother_stays_at_home() -> void:
	TestFixtures.add_site(core, "village", Vector2i(8, 3), 0)
	_guard({"carapace_skitterer": 6, "carapace_scavenger": 4, "carapace_broodmother": 1})
	core.state.turn = 0
	for _step: int in 12:
		_month()
		assert_null(_raiders(), "month %d" % core.state.turn)
	var left: int = 0
	for _step: int in 80:
		_month()
		var raiders: ArmyState = _raiders()
		if raiders != null:
			left += 1
			for unit: UnitState in raiders.units:
				assert_ne(unit.def_id, "carapace_broodmother")
	assert_gt(left, 0, "from the second year on they come")


func test_a_nest_raises_greater_creatures_the_more_it_ate() -> void:
	var guard: ArmyState = _guard({"carapace_skitterer": 2})
	var kinds: BandDef.Brood = core.content.bands["carapace_legion"].brood
	var from: Dictionary[String, int] = {}
	for kind: BandDef.Kind in kinds.kinds:
		from[kind.unit] = kind.from
	var def: SiteDef = core.content.get_site("carapace_nest")
	assert_eq(Broods.month_passed(core.content, core.state, nest, def).size(), 0, "nothing comes from nothing")
	var seen: Dictionary[String, bool] = {}
	for _step: int in 400:
		nest.store += 12
		nest.eaten += 12
		var before: int = guard.units.size()
		var food: int = nest.store
		var events: Array[GameEvent] = Broods.month_passed(core.content, core.state, nest, def)
		assert_lte(guard.units.size(), kinds.most)
		if events.is_empty():
			assert_eq([guard.units.size(), nest.store], [before, food])
			continue
		var born: String = guard.units[guard.units.size() - 1].def_id
		seen[born] = true
		assert_gte(nest.eaten, from[born], born)
		assert_lt(nest.store, food)
		if guard.units.size() == kinds.most:
			guard.units = guard.units.filter(func(unit: UnitState) -> bool: return unit.def_id == "carapace_broodmother")
	assert_eq(seen.size(), 8, "all kinds but the Broodmother, who comes from a royal egg ([Hive])")


func test_whoever_takes_the_nest_ends_its_growth() -> void:
	nest.store = 30
	nest.eaten = 300
	nest.raising = "carapace_herald"
	var copy: SiteState = SiteState.from_dict(nest.to_dict())
	assert_eq([copy.store, copy.eaten, copy.raising], [30, 300, "carapace_herald"], "it is saved with the game")
	var army: ArmyState = TestFixtures.add_army(core, 0, NEST, {"captain": 1}, SEA)
	ConquestRules.enter(core.content, core.state, army)
	assert_eq(nest.owner, 0)
	assert_eq([nest.store, nest.eaten, nest.raising], [0, 0, ""])


func test_raiders_and_their_way_are_saved() -> void:
	var band: BandState = BandState.create("carapace_legion", nest.id, BandState.HOME)
	band.food = 24
	band.door = WorldPos.at(0, Vector2i(11, 3))
	var copy: BandState = BandState.from_dict(band.to_dict())
	assert_eq(copy.food, 24)
	assert_true(copy.door.equals(band.door))


func test_a_new_world_has_nests_in_its_coral_gardens() -> void:
	var game: GameCore = TestFixtures.new_core(77)
	var found: int = 0
	for site: SiteState in game.state.sites.values():
		if site.def_id == "carapace_nest":
			found += 1
			assert_eq(game.state.worlds[site.pos.world].terrain_at(site.pos.cell), "coral_reef")
			assert_not_null(Bands.guard_of(game.state, site))
	assert_gt(found, 0)


func test_the_debug_panel_feeds_and_sends_them() -> void:
	_guard({"carapace_skitterer": 6})
	var feed: DebugCommand = DebugCommand.create(0, "feed_nests")
	feed.amount = 100
	assert_true(core.submit(feed).ok)
	assert_eq([nest.store, nest.eaten], [100, 100])
	assert_true(core.submit(DebugCommand.create(0, "send_nests")).ok)
	assert_not_null(_raiders())
