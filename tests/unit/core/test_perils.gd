extends GutTest
## The dangers of the land ([Perils]): cold and heat, eruptions, sites running dry, freezing fjords.


func _land(core: GameCore, terrain_id: String) -> void:
	var map: WorldMap = core.state.worlds[0]
	for y: int in map.height:
		for x: int in map.width:
			map.set_terrain(Vector2i(x, y), terrain_id)


func _hp(army: ArmyState) -> int:
	var total: int = 0
	for unit: UnitState in army.units:
		total += unit.hp
	return total


func _site(core: GameCore, def_id: String, cell: Vector2i, holder: int) -> SiteState:
	var site: SiteState = SiteState.create(core.state.new_id(), core.content.get_site(def_id), WorldPos.at(0, cell))
	site.owner = holder
	core.state.sites[site.id] = site
	return site


func _year_of_wear(core: GameCore) -> void:
	for _month: int in 12:
		Economy.heal_units(core.content, core.state)
		Perils.wear_down(core.content, core.state)
		core.state.turn += 1


func test_cold_wears_an_army_down_a_few_percent_a_month() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppppp", "ppppp", "ppppp"]))
	_land(core, "tundra")
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_spearman": 20})
	var full: int = _hp(army)
	_year_of_wear(core)
	assert_eq(army.units.size(), 21, "nobody dies within a year")
	assert_between(_hp(army) / float(full), 0.45, 0.6, "a year of 4%, without healing")


func test_a_site_of_its_own_shelters_an_army() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppppp", "ppppp", "ppppp"]))
	_land(core, "tundra")
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_spearman": 5})
	var full: int = _hp(army)
	var site: SiteState = _site(core, "village", Vector2i(2, 2), 0)
	_year_of_wear(core)
	assert_eq(_hp(army), full)
	site.owner = 1
	_year_of_wear(core)
	assert_lt(_hp(army), full, "an enemy's site is no shelter")


func test_those_used_to_the_cold_and_independents_are_spared() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppppp", "ppppp", "ppppp"]))
	_land(core, "glacier")
	var wild: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"militia": 5})
	var mixed: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 2), {"dawn_herald": 1, "wolf": 3, "dusk_shade": 2})
	var wild_hp: int = _hp(wild)
	_year_of_wear(core)
	assert_eq(_hp(wild), wild_hp)
	for unit: UnitState in mixed.units:
		var def: UnitDef = core.content.get_unit(unit.def_id)
		if def.id != "dawn_herald":
			assert_eq(unit.hp, def.hp, "%s: northborn or immune to cold" % def.id)
	_land(core, "badlands")
	Perils.wear_down(core.content, core.state)
	assert_not_null(Perils.exposed_to(core.content, core.state, mixed))
	assert_gt(Perils.share_for(core.content.get_unit("wolf"), "fire", 4), 0.0, "the heat is another matter")


func test_a_vent_rumbles_a_month_before_it_erupts() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppppp", "ppppp", "ppppp"]))
	var vent: SiteState = _site(core, "ruby_vein", Vector2i(1, 1), 0)
	var near: ArmyState = TestFixtures.add_army(core, 1, Vector2i(2, 2), {"dusk_seer": 1, "dawn_spearman": 4})
	var far: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 1), {"dawn_herald": 1})
	var full: int = _hp(near)
	var rumbled: int = 0
	var erupted: int = 0
	for _month: int in 60:
		var before: bool = vent.rumbling
		var hp: int = _hp(near)
		for event: GameEvent in Perils.erupt(core.content, core.state):
			rumbled += 1 if event.type == GameEvent.SITE_RUMBLES else 0
			if event.type == GameEvent.SITE_ERUPTED:
				erupted += 1
				assert_true(before, "it rumbled the month before")
		if erupted == 1 and before:
			assert_between(_hp(near) / float(hp), 0.65, 0.76, "a quarter of its hit points")
			break
		assert_eq(_hp(near), full, "rumbling alone hurts nobody")
		core.state.turn += 1
	assert_eq(rumbled, 1)
	assert_eq(erupted, 1)
	assert_eq(_hp(far), core.content.get_unit("dawn_herald").hp, "two tiles away is safe")


func test_a_gold_wash_pays_less_and_less_until_it_is_dry() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var wash: SiteState = _site(core, "gold_wash", Vector2i(1, 0), GameState.NOBODY)
	assert_eq(Perils.work_sites(core.content, core.state).size(), 0)
	assert_eq(wash.worked, 0, "nobody works it yet")
	wash.owner = 0
	var def: SiteDef = core.content.get_site("gold_wash")
	var first: int = WorldRules.site_income(core.content, core.state, wash)["gold"]
	for _month: int in def.dry_every:
		Perils.work_sites(core.content, core.state)
	assert_lt(WorldRules.site_income(core.content, core.state, wash)["gold"], first)
	var dried: int = 0
	for _month: int in def.dry_every * 10:
		dried += Perils.work_sites(core.content, core.state).size()
	assert_eq(dried, 1, "it runs dry once")
	assert_true(WorldRules.site_income(core.content, core.state, wash).is_empty())
	assert_eq(SiteState.from_dict(wash.to_dict()).worked, wash.worked, "kept in a save")


func test_the_fjords_freeze_and_the_thaw_washes_armies_ashore() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["p~~~p"]))
	var map: WorldMap = core.state.worlds[0]
	for x: int in range(1, 4):
		map.set_terrain(Vector2i(x, 0), "fjord")
	var climate: ClimateDef = core.content.get_world("mortal_realm").climate
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 4})
	army.ap = 20
	assert_false(core.reach_of(army.id).can_reach(Vector3i(4, 0, 0)), "open water")
	assert_eq(Perils.freeze(core.state, 0, climate).size(), 1)
	assert_true(core.reach_of(army.id).can_reach(Vector3i(4, 0, 0)), "over the ice")
	army.pos = WorldPos.at(0, Vector2i(1, 0))
	var full: int = _hp(army)
	Perils.thaw(core.content, core.state, 0, climate)
	assert_eq(map.terrain_at(Vector2i(1, 0)), "fjord")
	assert_eq(army.pos.cell, Vector2i(0, 0), "back on land")
	assert_lt(_hp(army), full)


func test_frost_comes_in_winter_and_goes_in_spring() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["p~p"]))
	var map: WorldMap = core.state.worlds[0]
	map.def_id = "mortal_realm"
	var climate: ClimateDef = core.content.get_world("mortal_realm").climate
	map.set_terrain(Vector2i(1, 0), "fjord")
	var winters: int = 0
	for month: int in 12 * 20:
		core.state.turn = month
		for event: GameEvent in Perils.frost(core.content, core.state):
			if DictRead.get_string(event.data, "why") == "frozen":
				winters += 1
				assert_eq((month + 1) % 12, climate.freeze_month)
			else:
				assert_eq((month + 1) % 12, (climate.freeze_month + climate.freeze_months) % 12)
	assert_between(winters, 5, 19, "some winters, not all")
	assert_eq(map.terrain_at(Vector2i(1, 0)), "fjord")
