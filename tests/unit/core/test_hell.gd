extends GutTest
## Hell's world generation (a regions world, data/worlds.json), burning lava, and the Debug Hero.

const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6]


func _hell(game_seed: int) -> WorldGenerator.Result:
	var content: ContentDB = TestFixtures.content()
	return WorldGenerator.generate(content, content.get_world("hell"), GameRng.from_seed(game_seed), 0)


func test_every_world_has_its_own_generator_settings() -> void:
	var content: ContentDB = TestFixtures.content()
	for world_id: String in content.world_order:
		var def: WorldDef = content.get_world(world_id)
		assert_true([WorldDef.NOISE, WorldDef.REGIONS, WorldDef.CLOUDS].has(def.generator_type), world_id)
	assert_eq(content.get_world("hell").generator_type, WorldDef.REGIONS)
	assert_eq(content.get_world("mortal_realm").generator_type, WorldDef.NOISE)
	assert_eq(content.get_world("cloud_realm").generator_type, WorldDef.CLOUDS)


func test_hell_has_its_regions_joined_by_passages_inside_an_obsidian_border() -> void:
	var content: ContentDB = TestFixtures.content()
	for game_seed: int in SEEDS:
		var result: WorldGenerator.Result = _hell(game_seed)
		var map: WorldMap = result.map
		var land: Dictionary[Vector2i, bool] = {}
		for cell: Vector2i in result.land:
			land[cell] = true
		for x: int in map.width:
			for y: int in [0, map.height - 1]:
				assert_eq(map.terrain_at(Vector2i(x, y)), "obsidian", "seed %d: border at %d,%d" % [game_seed, x, y])
		for y: int in map.height:
			for x: int in [0, map.width - 1]:
				assert_eq(map.terrain_at(Vector2i(x, y)), "obsidian", "seed %d: border at %d,%d" % [game_seed, x, y])
		# Every passable region is reachable from every other: they all lie in the one connected area.
		for region_id: String in ["core", "shining", "magic", "ice"]:
			var reached: bool = false
			for cell: Vector2i in result.regions:
				if result.regions[cell] == region_id and land.has(cell):
					reached = true
			assert_true(reached, "seed %d: the %s region is joined to the rest" % [game_seed, region_id])
		var lava: int = 0
		var walls: int = 0
		var open: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				var terrain: TerrainDef = content.get_terrain(map.terrain_at(cell))
				if terrain.id == "lava":
					lava += 1
				if terrain.passable and not land.has(cell):
					open += 1
				if result.regions.has(cell) and result.regions[cell] == "mountain":
					if terrain.passable:
						assert_eq(terrain.id, "red_stone", "only narrow passages cross the mountains")
					else:
						walls += 1
		assert_gt(lava, floori(map.width * map.height * 0.2), "seed %d: lava fills much of Hell" % game_seed)
		assert_gt(walls, 20, "seed %d: the mountains stand" % game_seed)
		assert_eq(open, 0, "seed %d: no passable ground is cut off" % game_seed)


func test_hell_sites_go_in_their_regions() -> void:
	for game_seed: int in SEEDS:
		var result: WorldGenerator.Result = _hell(game_seed)
		var kinds: Dictionary[String, int] = {}
		for placement: WorldGenerator.Placement in result.placements:
			kinds[placement.site] = (kinds[placement.site] if kinds.has(placement.site) else 0) + 1
			var region: String = result.regions[placement.cell] if result.regions.has(placement.cell) else ""
			match placement.site:
				"sinners_pit":
					assert_eq(region, "core")
				"brimstone_mine":
					assert_eq(region, "mountain")
				"soul_pit":
					assert_eq(region, RegionLayoutDef.PASSAGES)
		var pits: int = kinds["sinners_pit"] if kinds.has("sinners_pit") else 0
		assert_eq(pits, 1, "seed %d" % game_seed)


func test_no_gate_leads_into_hell() -> void:
	var core: GameCore = TestFixtures.new_core(3)
	var hell: int = core.state.world_index_of("hell")
	assert_gt(hell, 0, "Hell is still made")
	for site_id: int in core.state.site_ids_sorted():
		var site: SiteState = core.state.sites[site_id]
		if site.link != null:
			assert_ne(site.pos.world, hell, "no gate in Hell")
			assert_ne(site.link.world, hell, "no gate to Hell")


func test_lava_burns_whoever_stands_on_it_but_not_the_immortal() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pl", "pp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "dawn_spearman": 2, "debug_hero": 1})
	var events: Array[GameEvent] = WorldRules.burn(core.content, core.state)
	assert_eq(events.size(), 1)
	assert_eq(events[0].type, GameEvent.ARMY_BURNED)
	var spearman: UnitDef = core.content.get_unit("dawn_spearman")
	for unit: UnitState in army.units:
		if unit.def_id == "dawn_spearman":
			assert_eq(unit.hp, spearman.hp - ceili(spearman.hp * 0.25), "a quarter of its hit points")
	for _month: int in 4:
		WorldRules.burn(core.content, core.state)
	var left: Array[String] = []
	for unit: UnitState in army.units:
		left.append(unit.def_id)
	assert_eq(left, ["debug_hero"] as Array[String], "after five months only the immortal is left")
	assert_eq([army.leaderless(), army.commander().def_id], [false, "debug_hero"], "its commander burned: the Debug Hero leads now")


func test_the_debug_hero_is_for_humans_while_debug_units_are_on() -> void:
	var core: GameCore = TestFixtures.new_core(1)
	var citadel: SiteState = null
	for site_id: int in core.state.site_ids_sorted():
		var site: SiteState = core.state.sites[site_id]
		if site.owner == 0 and site.def_id == "citadel":
			citadel = site
	assert_not_null(citadel)
	assert_true(core.content.debug_units)
	core.state.players[0].is_ai = true
	assert_false(RecruitCommand.create(0, citadel.id, "debug_hero").validate(core.content, core.state).ok, "never for the AI")
	core.state.players[0].is_ai = false
	var result: CommandResult = core.submit(RecruitCommand.create(0, citadel.id, "debug_hero"))
	assert_true(result.ok, result.reason)


func test_planar_step_takes_the_debug_hero_to_any_world() -> void:
	var core: GameCore = TestFixtures.new_core(2)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"debug_hero": 1})
	var others: ArmyState = core.state.armies_of(0)[0]
	assert_false(CastRitualCommand.create(0, others.id, "planar_step", "hell").validate(core.content, core.state).ok,
		"only the Debug Hero knows the way")
	var hell: int = core.state.world_index_of("hell")
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, "planar_step", "hell"))
	assert_true(result.ok, result.reason)
	assert_eq(army.pos.world, hell)
	var terrain: TerrainDef = core.content.get_terrain(core.state.worlds[hell].terrain_at(army.pos.cell))
	assert_true(terrain.passable, "it lands on open ground, not in the lava")
	assert_false(core.submit(CastRitualCommand.create(0, army.id, "planar_step", "hell")).ok, "it is already there")
	assert_true(core.submit(CastRitualCommand.create(0, army.id, "planar_step", "heavenly_origin")).ok, "hidden worlds too")


func test_the_debug_hero_cannot_die_and_cuts_through_anything() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp"]))
	Independents.spawn_group(core.content, core.state, "first_sinner", WorldPos.at(0, Vector2i(2, 0)))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"debug_hero": 1})
	var result: CommandResult = TestFixtures.move_and_fight(core, army, WorldPos.at(0, Vector2i(2, 0)))
	assert_true(result.ok, result.reason)
	assert_not_null(core.state.get_army(army.id), "the Debug Hero lives")
	assert_true(ConquestRules.hostile_armies_at(core.content, core.state, WorldPos.at(0, Vector2i(2, 0)), 0).is_empty(), "and wins")
