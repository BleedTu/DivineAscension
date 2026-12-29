extends GutTest
## The world beneath the sea: how it is made ([SeaGenerator]), who can go there and stay ([Depths], [DiveCommand]), its light, its
## currents, and the regions it shares with the sea above ([RegionControl]).

const SEA: int = 1

var core: GameCore


## A sea of 12 x 6 tiles with land at its left end, and open sand beneath it.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _y: int in 6:
		rows.append("pp~~~~~~~~~~")
	core = TestFixtures.arena_worlds([rows, rows])
	var floor_map: WorldMap = WorldMap.create("underwater", 12, 6, "sand_shelf")
	for y: int in 6:
		floor_map.set_terrain(Vector2i(0, y), "sea_rock")
		floor_map.set_terrain(Vector2i(1, y), "sea_rock")
	floor_map.above = 0
	core.state.worlds[SEA] = floor_map


func _army(cell: Vector2i, traits: PackedStringArray, world: int = 0, units: Dictionary[String, int] = {"captain": 1, "militia": 2}) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, 0, cell, units, world)
	for trait_id: String in traits:
		Traits.grant_army(core.content, army, trait_id, Traits.FOREVER)
	army.rest(core.content)
	return army


func _dive(army: ArmyState) -> CommandResult:
	return core.submit(DiveCommand.create(0, army.id))


## Whether a drowned city lies as near to [param cell] as the Abyss reaches around them.
func _beside_a_ruin(sea: SeaDef, map: WorldMap, cell: Vector2i) -> bool:
	for dy: int in range(-sea.patch_rim, sea.patch_rim + 1):
		for dx: int in range(-sea.patch_rim, sea.patch_rim + 1):
			var near: Vector2i = cell + Vector2i(dx, dy)
			var biome: SeaDef.Biome = sea.biome_of(map.terrain_at(near)) if map.in_bounds(near) else null
			if biome != null and biome.place == SeaDef.PATCHES:
				return true
	return false


func test_the_world_beneath_the_sea_follows_the_sea_above() -> void:
	var game: GameCore = TestFixtures.new_core(77)
	var below: int = game.state.world_index_of("underwater")
	assert_gt(below, 0)
	var floor_map: WorldMap = game.state.worlds[below]
	var above: WorldMap = game.state.worlds[floor_map.above]
	assert_eq(above.def_id, "mortal_realm")
	assert_eq([floor_map.width, floor_map.height], [above.width, above.height], "tile under tile")
	var sea: SeaDef = game.content.get_world("underwater").sea
	var under_land: int = 0
	var places: Dictionary[String, bool] = {}
	for y: int in above.height:
		for x: int in above.width:
			var cell: Vector2i = Vector2i(x, y)
			var biome: SeaDef.Biome = sea.biome_of(floor_map.terrain_at(cell))
			if not sea.is_sea(above.terrain_at(cell)):
				under_land += 0 if biome == null else 1
			elif biome != null:
				places[biome.place] = true
				if biome.place == SeaDef.DEEP and not sea.deep.has(above.terrain_at(cell)):
					assert_true(_beside_a_ruin(sea, floor_map, cell), "the Abyss only under the deep, and around the drowned cities")
	assert_eq(under_land, 0, "rock under land")
	assert_eq(places.size(), 5, "all five biomes: %s" % [places.keys()])
	assert_gt(floor_map.currents.size(), 0)
	for lane: WorldMap.Current in floor_map.currents:
		assert_gte(lane.cells.size(), sea.current_length.x)
		for index: int in lane.cells.size():
			assert_true(game.content.get_terrain(floor_map.terrain_at(lane.cells[index])).passable)
			assert_null(game.state.site_at(WorldPos.at(below, lane.cells[index])))
			if index > 0:
				assert_eq(Vector2(lane.cells[index]).distance_to(Vector2(lane.cells[index - 1])), 1.0)
	assert_gt(game.state.sites_on(below).size(), 5)
	assert_eq(TestFixtures.new_core(77).state.checksum(), game.state.checksum(), "the same seed, the same sea")
	assert_eq(GameState.from_dict(game.state.to_dict()).checksum(), game.state.checksum(), "and it is saved")


func test_small_waters_have_nothing_beneath_them() -> void:
	var def: WorldDef = core.content.get_world("underwater")
	var above: WorldMap = WorldMap.create("mortal_realm", 30, 30, "plains")
	for y: int in range(2, 14):
		for x: int in range(2, 28):
			above.set_terrain(Vector2i(x, y), "sea")
	above.set_terrain(Vector2i(20, 25), "sea")
	var made: WorldMap = SeaGenerator.make(def, above, GameRng.from_seed(3))
	assert_eq(made.terrain_at(Vector2i(20, 25)), "sea_rock")
	assert_ne(made.terrain_at(Vector2i(10, 8)), "sea_rock")


func test_who_can_dive() -> void:
	var breather: ArmyState = _army(Vector2i(4, 1), ["water_breathing"])
	assert_string_contains(_dive(breather).reason, "cannot dive")
	var diver: ArmyState = _army(Vector2i(4, 2), ["diving"])
	assert_string_contains(_dive(diver).reason, "cannot dive")
	var both: ArmyState = _army(Vector2i(4, 3), ["diving", "water_breathing"])
	var amphibian: ArmyState = _army(Vector2i(4, 4), ["amphibian"])
	assert_true(_dive(both).ok)
	assert_true(_dive(amphibian).ok)
	assert_eq([both.pos.world, both.pos.cell, both.ap], [SEA, Vector2i(4, 3), 0], "the tile below, for the whole month")
	assert_string_contains(_dive(both).reason, "whole month")
	both.rest(core.content)
	assert_true(_dive(both).ok)
	assert_eq(both.pos.world, 0, "and up again")
	amphibian.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("militia")))
	assert_eq(Depths.air_left(Traits.fighting_def(core.content, amphibian, amphibian.units[-1]), amphibian.units[-1]), -1, "the whole army has the trait")


func test_where_one_cannot_dive() -> void:
	var ashore: ArmyState = _army(Vector2i(1, 1), ["amphibian"])
	assert_string_contains(_dive(ashore).reason, "no sea here")
	core.state.worlds[SEA].set_terrain(Vector2i(5, 1), "trench")
	var over_trench: ArmyState = _army(Vector2i(5, 1), ["amphibian"])
	assert_string_contains(_dive(over_trench).reason, "no ground")
	core.state.worlds[0].set_terrain(Vector2i(6, 1), "fjord_ice")
	var on_ice: ArmyState = _army(Vector2i(6, 1), ["amphibian"])
	assert_string_contains(_dive(on_ice).reason, "Ice")
	var beneath_ice: ArmyState = _army(Vector2i(6, 1), ["amphibian"], SEA)
	assert_string_contains(_dive(beneath_ice).reason, "Ice")
	TestFixtures.add_army(core, 1, Vector2i(7, 1), {"captain": 1}, SEA)
	var over_foes: ArmyState = _army(Vector2i(7, 1), ["amphibian"])
	assert_string_contains(_dive(over_foes).reason, "Enemies")
	var fish: ArmyState = _army(Vector2i(8, 1), ["marine"], SEA)
	assert_string_contains(_dive(fish).reason, "out of the water")


func test_divers_have_air_for_six_months_and_then_drown() -> void:
	var divers: ArmyState = _army(Vector2i(4, 3), ["diving", "water_breathing"], SEA)
	var at_home: ArmyState = _army(Vector2i(5, 3), ["amphibian"], SEA)
	var full: int = divers.units[0].hp
	for month: int in Depths.AIR_MONTHS:
		assert_eq(Depths.air_left(Traits.fighting_def(core.content, divers, divers.units[0]), divers.units[0]), Depths.AIR_MONTHS - month)
		assert_eq(Depths.breathe(core.content, core.state).size(), 0)
	assert_eq(divers.units[0].hp, full)
	assert_eq(GameState.from_dict(core.state.to_dict()).get_army(divers.id).units[0].under, 6, "saved")
	var events: Array[GameEvent] = Depths.breathe(core.content, core.state)
	assert_eq([events.size(), events[0].data["why"]], [1, "drowning"])
	assert_eq(divers.units[0].hp, full - ceili(full / 2.0), "half of all it has")
	Depths.breathe(core.content, core.state)
	assert_null(core.state.get_army(divers.id), "after two months they are dead")
	assert_eq(at_home.units.size(), 3)


func test_all_air_is_back_above_and_none_is_left_without_the_trait() -> void:
	var divers: ArmyState = _army(Vector2i(4, 3), ["diving", "water_breathing"], SEA)
	for _month: int in 4:
		Depths.breathe(core.content, core.state)
	divers.pos = WorldPos.at(0, Vector2i(4, 3))
	Depths.breathe(core.content, core.state)
	assert_eq(divers.units[0].under, 0)
	divers.pos = WorldPos.at(SEA, Vector2i(4, 3))
	Traits.remove(core.content, divers, "water_breathing")
	assert_eq(Depths.breathe(core.content, core.state).size(), 1, "the pill wears off: they drown at once")


func test_the_deep_wears_down_who_is_not_born_to_it() -> void:
	core.state.worlds[SEA].set_terrain(Vector2i(4, 3), "abyssal_plain")
	TestFixtures.add_site(core, "vent_forge", Vector2i(4, 4), 0, SEA)
	var army: ArmyState = _army(Vector2i(4, 3), ["amphibian"], SEA)
	assert_eq(Perils.exposed_to(core.content, core.state, army).harm_type, "pressure", "no site shelters from it")
	var share: float = Perils.share_for(Traits.fighting_def(core.content, army, army.units[0]), "pressure", 8)
	assert_eq(share, 8.0)
	Traits.grant_army(core.content, army, "deep_dweller", Traits.FOREVER)
	assert_eq(Perils.share_for(Traits.fighting_def(core.content, army, army.units[0]), "pressure", 8), 0.0)
	Traits.remove(core.content, army, "deep_dweller")
	Traits.grant_army(core.content, army, "marine", Traits.FOREVER)
	assert_eq(Perils.share_for(Traits.fighting_def(core.content, army, army.units[0]), "pressure", 8), 0.0)


func test_how_far_one_sees_depends_on_the_biome() -> void:
	var army: ArmyState = _army(Vector2i(6, 3), ["amphibian"], SEA)
	assert_eq(Depths.sight_of(core.content, core.state, army), 4, "far among the corals")
	core.state.worlds[SEA].set_terrain(Vector2i(6, 3), "abyssal_plain")
	assert_eq(Depths.sight_of(core.content, core.state, army), 1, "almost nothing in the Abyss")
	Traits.grant_unit(core.content, army, army.units[1], "glowing", Traits.FOREVER)
	assert_eq(Depths.sight_of(core.content, core.state, army), core.content.sight_army, "but for who glows")
	army.pos = WorldPos.at(0, Vector2i(6, 3))
	assert_eq(Depths.sight_of(core.content, core.state, army), core.content.sight_army)


func test_currents_carry_armies() -> void:
	var lane: WorldMap.Current = WorldMap.Current.new()
	for x: int in range(3, 9):
		lane.cells.append(Vector2i(x, 2))
	core.state.worlds[SEA].currents.append(lane)
	var army: ArmyState = _army(Vector2i(3, 2), ["amphibian"], SEA)
	var beside: ArmyState = _army(Vector2i(3, 3), ["amphibian"], SEA)
	assert_eq(Depths.flow(core.content, core.state).size(), 1)
	assert_eq([army.pos.cell, beside.pos.cell], [Vector2i(6, 2), Vector2i(3, 3)])
	Depths.flow(core.content, core.state)
	assert_eq(army.pos.cell, Vector2i(8, 2), "no farther than its end")
	assert_eq(Depths.flow(core.content, core.state).size(), 0)
	army.pos = WorldPos.at(SEA, Vector2i(3, 2))
	TestFixtures.add_army(core, 1, Vector2i(5, 2), {"captain": 1}, SEA)
	core.state.armies.values()[-1].attack_target = WorldPos.at(SEA, Vector2i(5, 3))
	Depths.flow(core.content, core.state)
	assert_eq(army.pos.cell, Vector2i(4, 2), "not onto a tile where enemies stand")
	army.pos = WorldPos.at(SEA, Vector2i(6, 2))
	army.attack_target = WorldPos.at(SEA, Vector2i(6, 3))
	Depths.flow(core.content, core.state)
	assert_eq(army.pos.cell, Vector2i(6, 2), "nor who holds on to attack")


func test_a_broad_current_carries_who_is_beside_its_middle() -> void:
	var lane: WorldMap.Current = WorldMap.Current.new()
	lane.cells = [Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2), Vector2i(7, 2), Vector2i(8, 2)]
	lane.beside = {Vector2i(4, 3): 1, Vector2i(5, 3): 2, Vector2i(6, 3): 3}
	core.state.worlds[SEA].currents.append(lane)
	assert_eq(Depths.current_at(core.state, WorldPos.at(SEA, Vector2i(5, 3))), Vector2i(0, 2))
	assert_eq(Depths.current_at(core.state, WorldPos.at(SEA, Vector2i(5, 4))), Vector2i(-1, -1))
	var army: ArmyState = _army(Vector2i(4, 3), ["amphibian"], SEA)
	var events: Array[GameEvent] = Depths.flow(core.content, core.state)
	assert_eq(str(events[0].data["path"]), str([[5, 3, SEA], [6, 3, SEA], [7, 2, SEA]]), "beside the middle as long as it is that broad")
	assert_eq(army.pos.cell, Vector2i(7, 2))


func test_currents_are_broad_on_stretches() -> void:
	var game: GameCore = TestFixtures.new_core(77)
	var below: int = game.state.world_index_of("underwater")
	var floor_map: WorldMap = game.state.worlds[below]
	var broad: int = 0
	var taken: Dictionary[Vector2i, bool] = {}
	for lane: WorldMap.Current in floor_map.currents:
		broad += lane.beside.size()
		for cell: Vector2i in lane.cells + lane.beside.keys():
			assert_false(taken.has(cell), "no tile in two currents, or twice in one")
			taken[cell] = true
		for cell: Vector2i in lane.beside:
			assert_true(game.content.get_terrain(floor_map.terrain_at(cell)).passable)
			assert_null(game.state.site_at(WorldPos.at(below, cell)))
			assert_eq((cell - lane.cells[lane.beside[cell]]).length_squared(), 1, "right beside its middle")
	assert_gt(broad, 2)
	var again: WorldMap = WorldMap.from_dict(floor_map.to_dict())
	assert_eq(again.currents[0].beside, floor_map.currents[0].beside, "and it is saved")


func test_kelp_grows_in_the_south_too() -> void:
	var def: WorldDef = core.content.get_world("underwater")
	var above: WorldMap = WorldMap.create("mortal_realm", 60, 60, "sea")
	var made: WorldMap = SeaGenerator.make(def, above, GameRng.from_seed(3))
	var kelp: int = 0
	var coral: int = 0
	for y: int in range(36, 60):
		for x: int in 60:
			var id: String = def.sea.biome_of(made.terrain_at(Vector2i(x, y))).id
			kelp += 1 if id == "kelp_pastures" else 0
			coral += 1 if id == "coral_gardens" else 0
	assert_between(kelp / float(kelp + coral), 0.3, 0.55, "groves of kelp among the coral")


func test_drowned_cities_lie_in_the_abyss_and_nowhere_else() -> void:
	var content: ContentDB = core.content
	var sea: SeaDef = content.get_world("underwater").sea
	for type_id: String in content.world_types:
		for side: int in [64, 128]:
			var land: WorldGenerator.Result = WorldGenerator.generate(content, content.get_world("mortal_realm"), GameRng.from_seed(side), 2, side, true, null, content.get_world_type(type_id))
			var made: WorldMap = SeaGenerator.make(content.get_world("underwater"), land.map, GameRng.from_seed(side), sqrt(content.area_ratio("mortal_realm", side)))
			var ruins: int = 0
			var elsewhere: int = 0
			for y: int in side:
				for x: int in side:
					var biome: SeaDef.Biome = sea.biome_of(made.terrain_at(Vector2i(x, y)))
					if biome == null or biome.place != SeaDef.PATCHES:
						continue
					ruins += 1
					for step: Vector2i in Pathfinder.STRAIGHT:
						var beside: SeaDef.Biome = sea.biome_of(made.terrain_at(Vector2i(x, y) + step)) if made.in_bounds(Vector2i(x, y) + step) else biome
						# Rock beneath the land may stand beside it in a narrow sea.
						elsewhere += 0 if beside == null or [SeaDef.PATCHES, SeaDef.DEEP].has(beside.place) else 1
			assert_gte(ruins, 20, "%s %d has one" % [type_id, side])
			assert_eq(elsewhere, 0, "only the Abyss around it, %s %d" % [type_id, side])


func test_drowned_cities_are_few_and_follow_the_water() -> void:
	var content: ContentDB = core.content
	var sea: SeaDef = content.get_world("underwater").sea
	var side: float = sqrt(content.area_ratio("mortal_realm", 128))
	var water: Dictionary[String, int] = {}
	for type_id: String in ["continent", "great_ocean", "highlands"]:
		var land: WorldGenerator.Result = WorldGenerator.generate(content, content.get_world("mortal_realm"), GameRng.from_seed(4), 2, 128, true, null, content.get_world_type(type_id))
		var made: WorldMap = SeaGenerator.make(content.get_world("underwater"), land.map, GameRng.from_seed(4), side)
		var wet: int = 0
		for index: int in made.tiles:
			wet += 1 if sea.biome_of(made.palette[index]) != null else 0
		water[type_id] = SeaGenerator.patch_count(sea, wet, side)
	assert_between(water["continent"], 3, 4, "three or four in the usual world")
	assert_gt(water["great_ocean"], water["continent"], "more where there is more sea")
	assert_lt(water["highlands"], water["continent"], "fewer where there is less")
	assert_eq(SeaGenerator.patch_count(sea, 10, 1.0), 1, "never none")


## The world beneath the usual one, 128 x 128 tiles.
func _floor(game_seed: int, above: WorldMap) -> WorldMap:
	return SeaGenerator.make(core.content.get_world("underwater"), above, GameRng.from_seed(game_seed), sqrt(core.content.area_ratio("mortal_realm", 128)))


func test_towns_cities_and_stray_corals_lie_where_they_should() -> void:
	var sea: SeaDef = core.content.get_world("underwater").sea
	for game_seed: int in [1, 2, 3]:
		var above: WorldMap = WorldGenerator.generate(core.content, core.content.get_world("mortal_realm"), GameRng.from_seed(game_seed), 2, 128).map
		var made: WorldMap = _floor(game_seed, above)
		var halls: int = 0
		var alone: int = 0
		var coral: int = 0
		var kelp: int = 0
		for y: int in 128:
			for x: int in 128:
				var cell: Vector2i = Vector2i(x, y)
				var biome: SeaDef.Biome = sea.biome_of(made.terrain_at(cell))
				if biome == null:
					continue
				if made.terrain_at(cell) == "serpent_halls":
					halls += 1
					alone += 0 if Pathfinder.STRAIGHT.any(func(step: Vector2i) -> bool:
						return made.in_bounds(cell + step) and made.terrain_at(cell + step) == "serpent_halls") else 1
				if y < 32:
					coral += 1 if biome.place == SeaDef.WARM else 0
					kelp += 1 if biome.place == SeaDef.COLD else 0
		var what: String = "seed %d" % game_seed
		assert_between(halls, 20, 70, "few serpent halls, " + what)
		assert_between(alone, 1, 6, "hardly any alone, " + what)
		assert_between(coral / float(kelp + coral), 0.02, 0.12, "a little coral in the north, " + what)
		assert_eq(_floor(game_seed, above).tiles, made.tiles, "the same seed, the same sea floor, " + what)


func test_a_ford_is_sea_with_water_beneath_it() -> void:
	var ford: TerrainDef = core.content.get_terrain("ford")
	assert_true(ford.passable, "armies wade through")
	var sea: SeaDef = core.content.get_world("underwater").sea
	assert_true(sea.is_sea("ford"), "and divers go down there")


func test_nobody_flies_beneath_the_sea() -> void:
	var dragon: UnitDef = core.content.get_unit("red_dragon")
	assert_eq(Traits.step_cost(dragon, core.content.get_terrain("kelp_forest")), 3)
	assert_eq(Traits.step_cost(dragon, core.content.get_terrain("glacier")), 1)


func test_the_sea_floor_has_regions_of_its_own() -> void:
	var game: GameCore = GameCore.new_game(TestFixtures.content(), _with_regions(5))
	var state: GameState = game.state
	var below: int = state.world_index_of("underwater")
	var world: WorldMap = state.worlds[below]
	var map: RegionMap = world.regions
	assert_true(map.seabed)
	assert_gt(map.list.size(), 8)
	var sea: SeaDef = game.content.get_world("underwater").sea
	var in_biome: Dictionary[int, Dictionary] = {}
	for tile: int in map.tiles.size():
		var biome: SeaDef.Biome = sea.biome_of(world.palette[world.tiles[tile]])
		assert_eq(biome == null, map.tiles[tile] == map.rock, "rock lies apart")
		if biome != null:
			if not in_biome.has(map.tiles[tile]):
				in_biome[map.tiles[tile]] = {}
			in_biome[map.tiles[tile]][biome.id] = DictRead.get_int(in_biome[map.tiles[tile]], biome.id) + 1
	var names: Dictionary[String, bool] = {}
	for region: int in in_biome:
		var most: int = in_biome[region].values().max()
		assert_gt(most * 5, map.list[region].land * 2, "%s lies mostly in one biome" % game.content.regions.name_of(map.list[region].words))
		assert_ne(map.region_at(map.list[region].centre), map.rock)
		assert_eq(map.region_at(map.list[region].centre), region)
		names[game.content.regions.name_of(map.list[region].words)] = true
	assert_eq(names.size(), in_biome.size(), "no name twice")
	var palace: SiteState = state.sites_on(below).filter(func(site: SiteState) -> bool: return site.def_id == "naga_palace")[0]
	assert_eq(map.list[map.region_at(palace.pos.cell)].centre, palace.pos.cell, "the palace is the heart of its region")
	assert_gt(RegionControl.control_of(game.content, state, palace.owner, below, map.region_at(palace.pos.cell)), 50)
	var loaded: RegionMap = RegionMap.from_dict(DictRead.get_dict({"map": JSON.parse_string(JSON.stringify(map.to_dict()))}, "map"), map.tiles.size())
	assert_true(loaded.seabed)
	assert_eq(loaded.rock, map.rock)
	assert_eq(loaded.tiles, map.tiles)


func test_half_a_strength_carries_through_the_water() -> void:
	var game: GameCore = GameCore.new_game(TestFixtures.content(), _with_regions(5))
	var state: GameState = game.state
	var below: int = state.world_index_of("underwater")
	var site: SiteState = null
	for other: SiteState in state.sites_on(below):
		if other.owner < 0 and game.content.get_site(other.def_id).income.size() > 0 and RegionControl.parts_at(game.content, state, 0, below, other.pos.cell).total() == 0:
			site = other
	assert_not_null(site)
	var tile: int = state.worlds[0].regions.tile_of(site.pos.cell)
	site.owner = 0
	var held: int = game.content.regions.held
	assert_eq(RegionControl.parts_at(game.content, state, 0, below, site.pos.cell).held, held)
	assert_eq(RegionControl.parts_at(game.content, state, 0, 0, site.pos.cell).water, roundi(RegionControl.parts_at(game.content, state, 0, below, site.pos.cell).total() / 2.0))
	for _month: int in 12:
		RegionControl.month_passed(game.content, state)
	assert_gte(RegionControl.goods_of(game.content, state, 0, site), held, "holding it brings its goods")
	for world: int in [0, below] as Array[int]:
		assert_eq(state.worlds[world].regions.strength_at(0, tile), RegionControl.parts_at(game.content, state, 0, world, site.pos.cell).total(),
			"tile by tile and all at once come to the same")
	assert_gt(state.worlds[0].regions.strength_at(0, tile), 0, "strong on the sea above too")
	assert_eq(RegionControl.parts_at(game.content, state, 0, below, site.pos.cell).water, 0, "and never back again")

func _with_regions(game_seed: int) -> GameSetup:
	var setup: GameSetup = TestFixtures.two_humans(game_seed)
	setup.regions = true
	setup.map_size = 64
	return setup


func test_dive_orders_replay() -> void:
	var again: Command = CommandCodec.from_dict(DiveCommand.create(0, 12).to_dict())
	assert_true(again is DiveCommand)
	assert_eq((again as DiveCommand).army_id, 12)
