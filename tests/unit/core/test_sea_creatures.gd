extends GutTest
## The creatures of the sea: the song of the Sirens ([Lures]), the eels in their burrows, and the sea serpents that hunt ([Bands]).

const SEA: int = 1
const ROCKS: Vector2i = Vector2i(10, 4)

var core: GameCore


## Open sand beneath the sea, 24 x 9 tiles; its right half is the Abyss.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _y: int in 9:
		rows.append("~".repeat(24))
	core = TestFixtures.arena_worlds([rows, rows])
	var floor_map: WorldMap = WorldMap.create("underwater", 24, 9, "sand_shelf")
	for y: int in 9:
		for x: int in range(12, 24):
			floor_map.set_terrain(Vector2i(x, y), "abyssal_plain")
	floor_map.above = 0
	core.state.worlds[SEA] = floor_map
	core.state.roaming = true
	core.state.armies.clear()
	core.state.wildlife_rest[0] = 100000
	core.state.wildlife_rest[SEA] = 100000


func _army(cell: Vector2i, units: Dictionary[String, int]) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, 0, cell, units, SEA)
	Traits.grant_army(core.content, army, "amphibian", Traits.FOREVER)
	army.rest(core.content)
	return army


func _serpent(cell: Vector2i, hunger: int = 0) -> ArmyState:
	var army: ArmyState = Bands.spawn_animals(core.content, core.state, core.content.bands["sea_serpents"], WorldPos.at(SEA, cell))
	army.band.hunger = hunger
	return army


func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
	events.append_array(Bands.month_passed(core.content, core.state))
	for army: ArmyState in core.state.armies.values():
		army.rest(core.content)
	return events


func _rocks(sirens: int = 2) -> SiteState:
	var site: SiteState = TestFixtures.add_site(core, "siren_rocks", ROCKS, GameState.NOBODY, SEA)
	if sirens > 0:
		TestFixtures.add_army(core, GameState.NEUTRAL, ROCKS, {"siren": sirens}, SEA)
	return site


func test_the_creatures_never_leave_the_sea() -> void:
	for unit_id: String in ["siren", "lightning_eel", "sea_serpent"]:
		assert_true(core.content.get_unit(unit_id).has_rule(TraitDef.MARINE), unit_id)
	assert_eq(core.content.get_unit("lightning_eel").resist_to("shock"), 100, "no eel hurts another")


func test_the_song_draws_armies_near_and_drowns_some_soldiers() -> void:
	_rocks()
	var lured: int = 0
	var drowned: int = 0
	for _try: int in 40:
		var army: ArmyState = _army(Vector2i(7, 4), {"captain": 1, "militia": 10})
		var events: Array[GameEvent] = Lures.month_passed(core.content, core.state)
		if army.pos.cell == Vector2i(7, 4):
			assert_eq(events.size(), 0, "its commander kept it together")
			assert_eq(army.units.size(), 11)
		else:
			lured += 1
			assert_eq(army.pos.cell, Vector2i(9, 4), "two tiles, to beside the rocks")
			assert_eq([events[0].type, events[1].type], [GameEvent.ARMY_MOVED, GameEvent.ARMY_WORN])
			assert_eq(DictRead.get_string(events[1].data, "why"), "siren")
			assert_eq(DictRead.get_int(events[1].data, "lost"), 11 - army.units.size())
			assert_false(army.leaderless(), "commanders do not drown")
			drowned += 11 - army.units.size()
		core.state.remove_army(army.id)
	assert_between(lured, 10, 39)
	assert_between(drowned / float(maxi(lured, 1)), 0.8, 3.5, "about one in five of ten")


func test_a_strong_mind_hears_nothing() -> void:
	_rocks()
	var army: ArmyState = _army(Vector2i(8, 4), {"dawn_herald": 1, "militia": 5})
	var stayed: int = 0
	for _try: int in 40:
		army.pos = WorldPos.at(SEA, Vector2i(8, 4))
		Lures.month_passed(core.content, core.state)
		stayed += 1 if army.pos.cell == Vector2i(8, 4) else 0
	var chance: float = core.content.get_unit("dawn_herald").magic_resistance / 20.0
	assert_between(stayed / 40.0, chance - 0.3, chance + 0.3)


func test_nobody_sings_far_away_or_where_the_sirens_are_gone() -> void:
	var site: SiteState = _rocks()
	var army: ArmyState = _army(Vector2i(6, 4), {"militia": 5})
	for _try: int in 10:
		assert_eq(Lures.month_passed(core.content, core.state).size(), 0, "four tiles away")
	army.pos = WorldPos.at(SEA, Vector2i(8, 4))
	core.state.remove_army(Bands.guard_of(core.state, site).id)
	for _try: int in 10:
		assert_eq(Lures.month_passed(core.content, core.state).size(), 0, "nobody is left to sing")


func test_eels_leave_everybody_alone() -> void:
	TestFixtures.add_site(core, "eel_burrow", ROCKS, GameState.NOBODY, SEA)
	var eels: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, ROCKS, {"lightning_eel": 2}, SEA)
	_army(Vector2i(9, 4), {"militia": 1})
	for _step: int in 12:
		assert_eq(_month().size(), 0)
		assert_eq(eels.pos.cell, ROCKS)


func test_a_serpent_hunts_what_it_smells_in_the_abyss_and_eats() -> void:
	var serpent: ArmyState = _serpent(Vector2i(18, 4), 5)
	var prey: ArmyState = _army(Vector2i(15, 4), {"militia": 4})
	var attacked: bool = false
	for _step: int in 6:
		for event: GameEvent in _month():
			attacked = attacked or event.type == GameEvent.BATTLE
		if attacked:
			break
	assert_true(attacked)
	assert_null(core.state.get_army(prey.id), "four men are a meal")
	assert_lte(serpent.band.hunger, 1, "it has eaten")


func test_a_serpent_that_is_not_hungry_stays_in_the_abyss() -> void:
	var serpent: ArmyState = _serpent(Vector2i(13, 4))
	var prey: ArmyState = _army(Vector2i(10, 4), {"militia": 4})
	for _step: int in 7:
		assert_eq(_month().filter(func(event: GameEvent) -> bool: return event.type == GameEvent.ATTACK_ORDERED).size(), 0)
		assert_gte(serpent.pos.cell.x, 12)
	assert_not_null(core.state.get_army(prey.id))
	var attacked: bool = false
	for _step: int in 12:
		for event: GameEvent in _month():
			attacked = attacked or event.type == GameEvent.ATTACK_ORDERED
	assert_true(attacked, "hungry it comes for them")


func test_a_full_serpent_goes_back_to_the_abyss() -> void:
	var serpent: ArmyState = _serpent(Vector2i(6, 4))
	for _step: int in 12:
		_month()
		serpent.band.hunger = 0
		if serpent.pos.cell.x >= 12:
			break
	assert_gte(serpent.pos.cell.x, 12)


func test_a_serpent_leaves_those_alone_who_are_too_strong_unless_it_is_hungry() -> void:
	var def: BandDef = core.content.bands["sea_serpents"]
	var serpent: ArmyState = _serpent(Vector2i(18, 4))
	var own: float = NpcFactions.power_of(core.content, [serpent])
	var men: int = ceili(own * 0.9 / core.content.get_unit("militia").power())
	_army(Vector2i(16, 4), {"militia": men})
	assert_null(Bands._prey(core.content, core.state, serpent, def), "about as strong as it")
	serpent.band.hunger = def.hunts.hungry
	assert_not_null(Bands._prey(core.content, core.state, serpent, def), "hungry it dares")


func test_a_hungry_serpent_keeps_away_from_the_nests_of_the_legion() -> void:
	TestFixtures.add_site(core, "carapace_nest", Vector2i(6, 4), GameState.NOBODY, SEA)
	var serpent: ArmyState = _serpent(Vector2i(14, 4), 50)
	for _step: int in 120:
		_month()
		assert_gt(Lures._gap(serpent.pos.cell, Vector2i(6, 4)), 4)


func test_hunger_is_saved() -> void:
	var band: BandState = BandState.create("sea_serpents", -1, BandState.WANDER)
	band.hunger = 7
	assert_eq(BandState.from_dict(band.to_dict()).hunger, 7)


func test_the_sea_is_alive_in_a_new_world() -> void:
	var game: GameCore = TestFixtures.new_core(77)
	var found: Dictionary[String, int] = {}
	for site: SiteState in game.state.sites.values():
		found[site.def_id] = (found[site.def_id] if found.has(site.def_id) else 0) + 1
	assert_true(found.has("siren_rocks") and found.has("eel_burrow"))
	var below: int = game.state.world_index_of("underwater")
	game.state.roaming = true
	for _step: int in 120:
		Bands._animals_appear(game.content, game.state)
	assert_between(Bands.living_of(game.state, below, "sea_serpents"), 1, Bands._most(game.content, game.state, below, 2))
