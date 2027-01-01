extends GutTest
## What the Children of the Sunken City build ([member SiteDef.thralls]): where it stands, its captives, and what each building does.

const NETS: String = "black_nets"
const PENS: String = "drowned_pens"
const POOL: String = "spawning_pool"
const ALTAR: String = "tide_altar"

var core: GameCore
var state: GameState
var content: ContentDB
var player: PlayerState
var home: SiteState
var builder: ArmyState
var sea: int


func test_his_builders_know_no_buildings_of_ordinary_people() -> void:
	var known: Array[String] = []
	for building: SiteDef in content.sites.values():
		if building.build != null and building.thralls == null and BuildCommand.known_to(content, state, 0, building):
			known.append(building.id)
		if building.build != null and building.thralls == null:
			assert_true(BuildCommand.known_to(content, state, 1, building), "%s: others know it" % building.id)
	assert_eq(known, ["dock"] as Array[String])
	assert_false(BuildCommand.refusal_at(content, state, 0, home.pos, content.get_site("farm")).is_empty())
	var cult: CultDef = Cult.of(content, state.players[0])
	for site_id: String in ["harbour", "port"]:
		assert_true(cult.builds.has(site_id), "docks can be enlarged")
	assert_false(Cult.can_build(content, state.players[0], content.get_site("farm_2")), "farms cannot")


func test_captives_in_the_pens_bring_wood() -> void:
	var pens: SiteState = TestFixtures.add_site(core, "drowned_pens", home.pos.cell + Vector2i(0, 1), 0)
	pens.captives = {"human": 45}
	assert_eq(Cult.loads(content.get_site("drowned_pens").thralls, pens), 4)
	assert_eq(content.get_site("drowned_pens").income["wood"], 1)
	var before: int = Economy.income_of(content, state, 0)["wood"]
	pens.captives = {"human": 65}
	assert_eq(Economy.income_of(content, state, 0)["wood"], before + 2)


func test_it_can_begin_with_what_it_has_on_the_first_day() -> void:
	player.resources = content.get_faction("sunken_cult").start_resources.duplicate()
	builder.pos = _ground("drowned_pens")
	builder.rest(content)
	var order: BuildCommand = BuildCommand.create(0, builder.id, "drowned_pens")
	assert_true(core.submit(order).ok, order.validate(content, state).reason)


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	state.fog = false
	player = state.players[0]
	home = state.get_site(player.home_site)
	# These tests count what they put up themselves.
	for pens: SiteState in state.sites_of(0):
		if pens.def_id == "drowned_pens":
			state.remove_site(pens.id)
	builder = state.armies_of(0).filter(func(army: ArmyState) -> bool: return Builders.leads(content, army))[0]
	sea = Depths.beneath(state, home.pos.world)
	for resource: String in ["gold", "wood", "stone", "blue_gems"]:
		player.resources[resource] = 500


## The free tile beneath the sea nearest to the dock where [param kind] can stand.
func _ground(kind: String) -> WorldPos:
	var cells: Array[Vector2i] = BuildCommand.places(content, state, 0, sea, content.get_site(kind))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - home.pos.cell).length_squared() < (b - home.pos.cell).length_squared())
	return WorldPos.at(sea, cells[0]) if not cells.is_empty() else null


## [param kind] beneath the sea, built and finished.
func _built(kind: String) -> SiteState:
	builder.pos = _ground(kind)
	builder.rest(content)
	assert_true(core.submit(BuildCommand.create(0, builder.id, kind)).ok, kind)
	var site: SiteState = state.site_at(builder.pos)
	site.building = 0
	return site


func _held(site: SiteState) -> int:
	return Horde.count(site.captives)


func test_beneath_the_sea_they_need_no_control_but_captives() -> void:
	var tile: WorldPos = _ground(NETS)
	assert_false(Population.obey(content, state, 0, tile))
	assert_eq(BuildCommand.refusal_at(content, state, 0, tile, content.get_site(NETS)), "")
	home.captives = {"human": 9}
	assert_eq(BuildCommand.refusal_at(content, state, 0, tile, content.get_site(NETS)), "It takes 10 captives; your docks and pens hold 9.")
	assert_eq(BuildCommand.places(content, state, 0, sea, content.get_site(NETS)).size(), 0)


func test_on_land_the_people_must_obey() -> void:
	var map: RegionMap = state.worlds[home.pos.world].regions
	var asked: int = 0
	for tile: int in map.tiles.size():
		var pos: WorldPos = WorldPos.at(home.pos.world, Vector2i(tile % map.width, floori(float(tile) / map.width)))
		if not content.get_site(PENS).build.terrain.has(state.worlds[pos.world].terrain_at(pos.cell)) or Population.region_at(state, pos) == null or state.site_at(pos) != null:
			continue
		asked += 1
		assert_eq(BuildCommand.refusal_at(content, state, 0, pos, content.get_site(PENS)).is_empty(), Population.obey(content, state, 0, pos))
		if asked > 40:
			break
	assert_gt(asked, 40)


func test_nobody_else_builds_them() -> void:
	var tile: WorldPos = _ground(PENS)
	assert_eq(BuildCommand.refusal_at(content, state, 1, tile, content.get_site(PENS)), "Your builders do not know how to build that.")
	assert_false(BuildCommand.known_to(content, state, 1, content.get_site(PENS)))
	assert_true(BuildCommand.known_to(content, state, 1, content.get_site("farm")))


func test_nets_catch_by_the_ten_and_all_of_it_is_the_holders() -> void:
	var had: int = _held(home)
	var nets: SiteState = _built(NETS)
	assert_eq(_held(nets), 10)
	assert_eq(_held(home), had - 10)
	assert_eq(WorldRules.site_income(content, state, nets), {"food": 8} as Dictionary[String, int])
	assert_eq(RegionControl.goods_of(content, state, 0, nets), 100)
	assert_eq(RegionControl.goods_of(content, state, 1, nets), 0)
	nets.captives = {"human": 9}
	assert_eq(WorldRules.site_income(content, state, nets), {} as Dictionary[String, int])
	nets.captives = {"human": 300}
	assert_eq(WorldRules.site_income(content, state, nets), {"food": 24} as Dictionary[String, int], "only 30 find work")


func test_more_hands_can_be_brought_from_near() -> void:
	var nets: SiteState = _built(NETS)
	nets.pos = WorldPos.at(sea, home.pos.cell + Vector2i(3, 0))
	home.captives = {"human": 25}
	assert_true(core.submit(CultOrderCommand.create(0, nets.id, CultOrderCommand.BRING)).ok)
	assert_true(core.submit(CultOrderCommand.create(0, nets.id, CultOrderCommand.BRING)).ok)
	assert_eq(Vector2i(_held(nets), _held(home)), Vector2i(30, 5))
	assert_false(core.submit(CultOrderCommand.create(0, nets.id, CultOrderCommand.BRING)).ok, "no work for more")
	nets.captives = {"human": 10}
	nets.pos = WorldPos.at(sea, home.pos.cell + Vector2i(40 if home.pos.cell.x < 20 else -20, 0))
	assert_false(core.submit(CultOrderCommand.create(0, nets.id, CultOrderCommand.BRING)).ok, "too far away")


func test_the_pool_takes_what_the_stars_ask_once_a_month() -> void:
	var pool: SiteState = _built(POOL)
	var thralls: SiteDef.Thralls = content.get_site(POOL).thralls
	var asked: int = Cult.asked(state, thralls)
	assert_between(asked, thralls.asks.x, thralls.asks.y)
	home.captives.clear()
	pool.captives = {"human": asked - 1}
	assert_eq(Cult.pool_refusal(content, state, pool), "The stars ask for %d captives; %d are here and near." % [asked, asked - 1])
	assert_eq(Cult.stars_moved(content, state).size(), 0)
	pool.captives = {"human": asked + 2}
	assert_eq(Cult.stars_moved(content, state).size(), 1)
	var gems: int = player.resources["blue_gems"]
	assert_true(core.submit(CultOrderCommand.create(0, pool.id, CultOrderCommand.OFFER)).ok)
	assert_eq(_held(pool), 2)
	assert_eq(player.resources["blue_gems"], gems - 2)
	pool.captives = {"human": 100}
	assert_false(core.submit(CultOrderCommand.create(0, pool.id, CultOrderCommand.OFFER)).ok, "once a month")
	assert_false(core.submit(CultOrderCommand.create(0, pool.id, CultOrderCommand.REST)).ok, "it does nothing by itself")


func test_what_comes_out_of_the_pool_is_luck_but_never_more_than_went_in() -> void:
	var pool: SiteState = _built(POOL)
	var thralls: SiteDef.Thralls = content.get_site(POOL).thralls
	var asks: Dictionary[int, bool] = {}
	var made: Dictionary[String, int] = {}
	for month: int in 300:
		state.turn += 1
		pool.captives = {"human": 100}
		player.resources["blue_gems"] = 10
		asks[Cult.asked(state, thralls)] = true
		var event: GameEvent = Cult.offer_to_pool(content, state, pool)[0]
		var units: Dictionary = DictRead.get_dict(event.data, "units")
		var count: int = 0
		for unit_id: String in units:
			count += DictRead.get_int(units, unit_id)
			made[unit_id] = (made[unit_id] if made.has(unit_id) else 0) + DictRead.get_int(units, unit_id)
		assert_between(count, 1, DictRead.get_int(event.data, "count"))
	assert_gt(asks.size(), 15, "the stars ask for something else each month")
	for unit_id: String in ["undead_servant", "deep_one_ravager", "deep_one_reefguard", "deep_one_devourer", "abyssal_behemoth", "deep_one_tidecaller"]:
		assert_true(made.has(unit_id), unit_id)
	assert_gt(made["deep_one_ravager"], made["deep_one_devourer"] * 3)
	for army: ArmyState in state.armies_at(pool.pos):
		if army.leaderless():
			assert_false(army.units.any(func(unit: UnitState) -> bool: return content.get_unit(unit.def_id).commander), "commanders lead themselves")


func test_the_altar_feeds_the_cube_from_afar_but_not_while_it_is_gone() -> void:
	var altar: SiteState = _built(ALTAR)
	altar.pos = WorldPos.at(sea, home.pos.cell + Vector2i(2, 0))
	home.captives = {"human": 4}
	var carrier: ArmyState = Cult.bearer_army(content, state, player)
	var cube: ItemState = Cult.cube_of(content, state, carrier)
	var gems: int = player.resources["blue_gems"]
	Cult.month_passed(content, state)
	assert_eq(cube.count, 10)
	assert_eq(player.resources["blue_gems"], gems + 3)
	Cult.month_passed(content, state)
	assert_eq(cube.count, 14, "the last four from the dock")
	assert_eq(_held(home), 0)
	altar.captives = {"human": 10}
	carrier.items.clear()
	Cult.month_passed(content, state)
	assert_eq(_held(altar), 10)


func test_all_captives_are_counted_by_where_they_are() -> void:
	var at_home: int = _held(home)
	assert_eq(Cult.whereabouts(content, state, 0), {"held": at_home, "working": 0, "dragged": 0} as Dictionary[String, int])
	var nets: SiteState = TestFixtures.add_site(core, NETS, home.pos.cell + Vector2i(0, 1), 0)
	nets.captives = {"human": 7, "naga": 2}
	var pens: SiteState = TestFixtures.add_site(core, PENS, home.pos.cell + Vector2i(0, 2), 0)
	pens.captives = {"human": 20}
	var rising: SiteState = TestFixtures.add_site(core, PENS, home.pos.cell + Vector2i(0, 3), 0)
	rising.captives = {"human": 10}
	rising.building = 2
	builder.captives = {"human": 3}
	assert_eq(Cult.whereabouts(content, state, 0), {"held": at_home + 20, "working": 19, "dragged": 3} as Dictionary[String, int])
	assert_eq(Cult.whereabouts(content, state, 1), {"held": 0, "working": 0, "dragged": 0} as Dictionary[String, int], "others have none")


func test_armies_leave_their_captives_there_and_whoever_takes_it_frees_them() -> void:
	var pens: SiteState = _built(PENS)
	var army: ArmyState = TestFixtures.add_army(core, 0, pens.pos.cell, {"lesser_cultist": 1, "tentacle_cultist": 5})
	army.pos = pens.pos.duplicate_pos()
	army.captives = {"human": 5}
	Cult.month_passed(content, state)
	assert_eq(_held(pens), 15)
	assert_eq(Cult.held_by(content, state, 0), _held(home) + 15, "pens hold them like a dock")
	pens.order = CultOrderCommand.REST
	var again: SiteState = SiteState.from_dict(pens.to_dict())
	assert_eq(again.order, CultOrderCommand.REST)
	assert_eq(again.captives, pens.captives)
	var command: Command = CommandCodec.from_dict(CultOrderCommand.create(0, pens.id, CultOrderCommand.BRING).to_dict())
	assert_eq((command as CultOrderCommand).order, CultOrderCommand.BRING)


func test_only_elders_and_the_queen_have_mental_fortitude() -> void:
	var firm: Array[String] = []
	for def: UnitDef in content.units.values():
		if def.has_rule(TraitDef.MENTAL_FORTITUDE):
			firm.append(def.id)
	assert_eq(firm, ["naga_queen", "naga_elder"] as Array[String])


# --- For every way to play ---

func test_the_loom_makes_one_large_of_the_weakest_small_ones() -> void:
	var loom: SiteState = _built("flesh_loom")
	assert_false(core.submit(CultOrderCommand.create(0, loom.id, "weave:deep_one_devourer")).ok, "nobody stands there")
	var guard: ArmyState = Leadership.guard_on(state, loom.pos, 0)
	for unit_id: String in ["deep_one_reefguard", "deep_one_ravager", "deep_one_ravager", "deep_one_ravager", "deep_one_ravager", "deep_one_ravager", "undead_servant"]:
		guard.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))
	assert_eq(Cult.strands(content, state, loom).size(), 6, "no undead")
	assert_false(core.submit(CultOrderCommand.create(0, loom.id, "weave:abyssal_behemoth")).ok, "it takes 8")
	assert_false(core.submit(CultOrderCommand.create(0, loom.id, "weave:militia")).ok)
	assert_true(core.submit(CultOrderCommand.create(0, loom.id, "weave:deep_one_devourer")).ok)
	var left: Dictionary[String, int] = {}
	for army: ArmyState in state.armies_at(loom.pos):
		for unit: UnitState in army.units:
			left[unit.def_id] = (left[unit.def_id] if left.has(unit.def_id) else 0) + 1
	assert_eq(left["deep_one_devourer"], 1)
	assert_eq(left["deep_one_reefguard"], 1, "the strongest stays")
	assert_false(left.has("deep_one_ravager"))
	for _more: int in 8:
		guard.units.append(UnitState.create(state.new_id(), content.get_unit("deep_one_ravager")))
	assert_false(core.submit(CultOrderCommand.create(0, loom.id, "weave:abyssal_behemoth")).ok, "one a month")


func test_a_reef_guards_what_is_near_against_others() -> void:
	var nets: SiteState = _built(NETS)
	var reef: SiteState = _built("bone_reef")
	assert_eq(_held(reef), 0, "the captives are the reef")
	reef.pos = WorldPos.at(sea, nets.pos.cell + Vector2i(2, 0))
	var foe: ArmyState = TestFixtures.add_army(core, 1, home.pos.cell, {"captain": 1})
	var foes: Array[ArmyState] = [foe]
	assert_eq(Battle.Setting.at(content, state, nets.pos, foes).layout_id, "bone_reef")
	reef.pos = WorldPos.at(sea, nets.pos.cell + Vector2i(3, 0))
	assert_eq(Battle.Setting.at(content, state, nets.pos, foes).layout_id, "", "too far away")
	reef.pos = WorldPos.at(sea, nets.pos.cell + Vector2i(1, 0))
	nets.owner = 1
	assert_eq(Battle.Setting.at(content, state, nets.pos, state.armies_of(0).slice(0, 1)).layout_id, "", "it does not guard others")
	assert_eq(Array(content.battle_objects["bone_stinger"].spares), ["deep_one", "cultist", "undead"])


func test_a_gate_keeps_the_pressure_off_its_holders_armies() -> void:
	home.captives = {"human": 60}
	var gate: SiteState = _built("deep_gate")
	var deep: WorldPos = null
	var map: WorldMap = state.worlds[sea]
	for tile: int in map.tiles.size():
		if content.get_terrain(map.palette[map.tiles[tile]]).harm_type == Perils.PRESSURE:
			deep = WorldPos.at(sea, Vector2i(tile % map.width, floori(float(tile) / map.width)))
			break
	if deep == null:
		map.palette[map.tiles[gate.pos.cell.y * map.width + gate.pos.cell.x]] = "abyssal_plain"
		deep = gate.pos.duplicate_pos()
	var army: ArmyState = TestFixtures.add_army(core, 0, deep.cell, {"captain": 1})
	army.pos = deep
	gate.pos = WorldPos.at(sea, (deep.cell + Vector2i(30, 30)) % 64)
	assert_not_null(Perils.exposed_to(content, state, army))
	gate.pos = WorldPos.at(sea, deep.cell + (Vector2i(8, 0) if deep.cell.x < 32 else Vector2i(-8, 0)))
	assert_null(Perils.exposed_to(content, state, army))
	army.owner = 1
	assert_not_null(Perils.exposed_to(content, state, army), "others feel it")


func test_sleepers_dream_of_far_places_and_the_stars() -> void:
	var cradle: SiteState = _built("dream_cradle")
	state.fog = true
	cradle.captives = {"human": 20}
	var known: int = player.known_sites.size()
	var dreams: Array[GameEvent] = Cult.month_passed(content, state).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.DREAMT)
	assert_eq(dreams.size(), 2, "one for every ten")
	assert_gt(player.known_sites.size(), known)
	for dream: GameEvent in dreams:
		assert_true(Sight.explored(state, 0, WorldPos.from_dict(DictRead.get_dict(dream.data, "pos"))))
	var thralls: SiteDef.Thralls = content.get_site(POOL).thralls
	assert_true(Cult.reads_stars(content, state, 0))
	var next: int = Cult.asked(state, thralls, 1)
	state.turn += 1
	assert_eq(Cult.asked(state, thralls), next)
	cradle.captives.clear()
	assert_false(Cult.reads_stars(content, state, 0), "nobody sleeps there")


func test_a_hulk_holds_a_hundred_and_only_the_cult_builds_it() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, home.pos.cell, {"lesser_cultist": 1, "undead_servant": 4, "slave_hulk": 1})
	assert_eq(Cult.room_of(content, army), 106)
	assert_eq(Cult._drag_off(content, army, "human", 300), 106)
	assert_true(BuildShipCommand.known_to(content, state, 0, content.get_unit("slave_hulk")))
	assert_false(BuildShipCommand.known_to(content, state, 1, content.get_unit("slave_hulk")))
	assert_true(BuildShipCommand.known_to(content, state, 1, content.get_unit("ship")))
	builder.pos = home.pos.duplicate_pos()
	builder.rest(content)
	player.resources["iron"] = 50
	assert_true(core.submit(BuildShipCommand.create(0, home.id, "slave_hulk")).ok)


func test_a_false_light_holds_fleets_and_wrecks_them() -> void:
	var site: SiteState = SiteState.create(state.new_id(), content.get_site("false_light"), home.pos.duplicate_pos())
	home.pos = WorldPos.at(home.pos.world, home.pos.cell + Vector2i(1, 0)) if state.site_at(WorldPos.at(home.pos.world, home.pos.cell + Vector2i(1, 0))) == null else home.pos
	site.owner = 0
	state.sites[site.id] = site
	var water: WorldPos = null
	for y: int in range(-3, 4):
		for x: int in range(-3, 4):
			var pos: WorldPos = WorldPos.at(site.pos.world, site.pos.cell + Vector2i(x, y))
			if water == null and state.worlds[pos.world].in_bounds(pos.cell) and Ships.on_water(content, state, pos):
				water = pos
	var woke: int = 0
	var wrecked: int = 0
	for _try: int in 80:
		site.lured.clear()
		home.captives.clear()
		var fleet: ArmyState = TestFixtures.add_army(core, 1, water.cell, {"captain": 1, "militia": 9, "ship": 1})
		fleet.pos = water.duplicate_pos()
		fleet.rest(content)
		assert_true(fleet.ap > 0 and not Cult.follows_light(content, state, fleet))
		var months: int = 0
		while state.get_army(fleet.id) != null and (site.lured.is_empty() or site.lured[fleet.id] > 0):
			Cult.month_passed(content, state)
			months += 1
			if state.get_army(fleet.id) != null and site.lured[fleet.id] > 0:
				fleet.rest(content)
				Cult.hold_ships(content, state)
				assert_eq(fleet.ap, 0, "it cannot sail on")
		if state.get_army(fleet.id) == null:
			wrecked += 1
			assert_eq(months, 4, "three months after it came")
			assert_eq(Horde.count(home.captives) + Horde.count(site.captives), 10, "the whole crew")
		else:
			woke += 1
			fleet.rest(content)
			Cult.hold_ships(content, state)
			assert_gt(fleet.ap, 0)
			Cult.month_passed(content, state)
			assert_eq(site.lured[fleet.id], -1, "it does not look again")
			state.remove_army(fleet.id)
	assert_between(woke, 10, 35, "about 27 of 100")
	assert_gt(wrecked, 40)
	site.lured = {5: 2, 6: -1}
	assert_eq(SiteState.from_dict(site.to_dict()).lured, site.lured)
	assert_false(content.get_site("false_light").build.terrain.has("sand_shelf"), "only on land, where the people must obey")
