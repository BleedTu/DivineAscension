extends GutTest
## The creatures of the sea: the song of the Sirens ([Lures]), the eels in their burrows, and the sea serpents that hunt ([Bands]).

const SEA: int = 1
const ROCKS: Vector2i = Vector2i(10, 4)

var core: GameCore


## Open sand beneath the sea, 24 x 9 tiles; its right half is the Abyss.
var new_life: int = 0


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
	# Nothing new comes by itself.
	new_life = core.content.sea_chance
	core.content.sea_chance = 0


func after_each() -> void:
	core.content.sea_chance = new_life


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


func test_eels_leave_those_alone_who_do_not_disturb_them() -> void:
	TestFixtures.add_site(core, "eel_burrow", ROCKS, GameState.NOBODY, SEA)
	var eels: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, ROCKS, {"lightning_eel": 1}, SEA)
	_army(Vector2i(9, 4), {"militia": 1})
	for _step: int in 12:
		assert_eq(_month().size(), 0, "one alone never leaves its burrow")
		assert_eq(eels.pos.cell, ROCKS)


func test_now_and_then_an_eel_comes_out_hunts_and_goes_home() -> void:
	TestFixtures.add_site(core, "eel_burrow", ROCKS, GameState.NOBODY, SEA)
	var home: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, ROCKS, {"lightning_eel": 3}, SEA)
	var out: int = 0
	var back: int = 0
	var longest: int = 0
	var months: int = 0
	for _step: int in 240:
		var before: int = home.units.size()
		_month()
		out += 1 if home.units.size() < before else 0
		back += 1 if home.units.size() > before else 0
		months = months + 1 if home.units.size() < 3 else 0
		longest = maxi(longest, months)
	assert_between(out, 5, 40, "occasionally")
	assert_between(out - back, 0, 1, "and all come home")
	assert_lt(longest, 25)
	_army(Vector2i(8, 4), {"militia": 3})
	var hunted: bool = false
	for _step: int in 200:
		for event: GameEvent in _month():
			hunted = hunted or event.type == GameEvent.ATTACK_ORDERED
	assert_true(hunted)


func test_eels_flee_from_the_sirens() -> void:
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(6, 4), {"siren": 1}, SEA)
	TestFixtures.add_site(core, "eel_burrow", Vector2i(16, 4), GameState.NOBODY, SEA)
	var eel: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(8, 4), {"lightning_eel": 2}, SEA)
	eel.band = BandState.create("eels", -1, BandState.PROWL)
	eel.band.home = core.state.site_at(WorldPos.at(SEA, Vector2i(16, 4))).id
	eel.band.hunger = 1
	eel.rest(core.content)
	_army(Vector2i(7, 4), {"militia": 1})
	for event: GameEvent in _month():
		assert_ne(event.type, GameEvent.ATTACK_ORDERED, "a meal beside a Siren is no meal")
	assert_gt(eel.pos.cell.x, 8, "away from her")
	assert_eq(eel.band.errand, BandState.HOME, "and home")


func test_the_sirens_are_seen_only_from_the_next_tile() -> void:
	core.state.fog = false
	_rocks()
	var sirens: ArmyState = core.state.armies_at(WorldPos.at(SEA, ROCKS))[0]
	var army: ArmyState = _army(Vector2i(8, 4), {"militia": 5})
	assert_true(Stealth.hidden_from(core.content, core.state, 0, sirens), "two tiles away")
	army.pos = WorldPos.at(SEA, Vector2i(9, 4))
	assert_false(Stealth.hidden_from(core.content, core.state, 0, sirens), "beside them")
	army.pos = WorldPos.at(SEA, Vector2i(8, 4))
	sirens.units.append(TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"lightning_eel": 1}, SEA).units[0])
	assert_false(Stealth.hidden_from(core.content, core.state, 0, sirens), "nobody else can hide so")
	assert_eq(Stealth.ambusher(core.content, core.state, [army] as Array[ArmyState], WorldPos.at(SEA, ROCKS)), -1, "no ambush on their rock")


func test_naga_meat_is_the_best_there_is() -> void:
	for band_id: String in ["eels", "sea_serpents"]:
		assert_eq(core.content.bands[band_id].hunts.tastes, "naga")
	core.content.get_unit("militia").tags.append("naga")
	var serpent: ArmyState = _serpent(Vector2i(18, 4))
	_army(Vector2i(17, 4), {"dawn_spearman": 2})
	var naga: ArmyState = _army(Vector2i(15, 4), {"militia": 2})
	assert_eq(Bands._prey(core.content, core.state, serpent, core.content.bands["sea_serpents"]), naga, "farther away, but so much better")
	core.content.get_unit("militia").tags.remove_at(core.content.get_unit("militia").tags.find("naga"))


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
		if not attacked:
			# Wherever it wandered: near enough to smell them.
			serpent.pos = WorldPos.at(SEA, Vector2i(13, 4))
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
	game.content.sea_chance = new_life
	for _step: int in 120:
		Bands._animals_appear(game.content, game.state)
	assert_between(Bands.living_of(game.state, below, "sea_serpents"), 1, Bands._most(game.content, game.state, below, game.content.bands["sea_serpents"].animals.most))


func _strike(fighters: Array[Battle.Fighter]) -> Battle.Strike:
	var field: Battlefield = Battlefield.new()
	field.width = 16
	field.height = 8
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	strike.field = field
	strike.fighters = fighters
	strike.crowd = BattleCrowd.of(field, fighters)
	strike.rng = GameRng.from_seed(4)
	strike.report = Battle.Report.new()
	strike.round_number = 1
	return strike


func _fighter(def_id: String, side: int, cell: Vector2i) -> Battle.Fighter:
	var def: UnitDef = core.content.get_unit(def_id)
	var fighter: Battle.Fighter = Battle.Fighter.of(UnitState.create(100 + cell.x * 100 + cell.y, def), def, side + 1, side, true)
	fighter.cell = cell
	return fighter


func test_a_wounded_whale_releases_parasites() -> void:
	var whale: Battle.Fighter = _fighter("hollow_whale", 0, Vector2i(2, 2))
	var strike: Battle.Strike = _strike([whale, _fighter("militia", 1, Vector2i(10, 2))])
	assert_false(Battle._cast(strike, whale), "unhurt it keeps them")
	whale.hp = floori(whale.def.hp * 0.6)
	assert_true(Battle._cast(strike, whale))
	var hatched: int = strike.report.actions.filter(func(action: Dictionary) -> bool: return DictRead.get_string(action, "kind") == "hatch").size()
	assert_between(hatched, 2, 4)


func test_an_octopus_takes_the_shape_of_the_strongest_enemy_no_larger_than_itself() -> void:
	var octopus: Battle.Fighter = _fighter("mimic_octopus", 0, Vector2i(2, 2))
	var brute: Battle.Fighter = _fighter("brute", 1, Vector2i(9, 2))
	var strike: Battle.Strike = _strike([octopus, _fighter("militia", 1, Vector2i(7, 2)), brute, _fighter("carapace_juggernaut", 1, Vector2i(11, 3))])
	var most: int = octopus.def.hp
	assert_true(Battle._cast(strike, octopus))
	assert_eq(octopus.def.name, brute.def.name)
	assert_eq(octopus.def.weapons[0].id, "great_club")
	assert_eq([octopus.def.hp, octopus.def.size, octopus.hp], [most, 2, most], "but it lives no longer than before")
	assert_true(octopus.def.has_rule(TraitDef.MARINE))
	assert_eq(core.content.get_unit("mimic_octopus").weapons[0].id, "octopus_arms", "others of its kind stay what they are")
	assert_eq(strike.report.actions[strike.report.actions.size() - 1], {"round": 1, "kind": "mimic", "unit": octopus.unit.id, "def": "brute"})
	assert_eq(octopus.slotted.size(), 1, "only once; the ink is left")


func test_ink_blinds() -> void:
	var archer: Battle.Fighter = _fighter("dawn_archer", 0, Vector2i(2, 2))
	assert_not_null(archer.usable_ranged())
	assert_eq(BattleEffects.apply(archer, BattleEffects.BLINDED, 1, 0, 0, GameRng.from_seed(1)), "applied")
	assert_null(archer.usable_ranged(), "nobody shoots without seeing")
	assert_eq(archer.statuses[BattleEffects.BLINDED].rounds, 3)


func test_a_glass_swarm_is_unseen_until_you_stand_beside_it_and_then_it_stings() -> void:
	core.state.fog = false
	var swarm: ArmyState = Bands.spawn_animals(core.content, core.state, core.content.bands["glass_swarms"], WorldPos.at(SEA, Vector2i(6, 4)))
	var army: ArmyState = _army(Vector2i(8, 4), {"militia": 3})
	for _step: int in 10:
		assert_eq(_month().size(), 0, "it waits")
	assert_true(Stealth.hidden_from(core.content, core.state, 0, swarm))
	army.pos = WorldPos.at(SEA, Vector2i(7, 4))
	assert_false(Stealth.hidden_from(core.content, core.state, 0, swarm))
	assert_eq(_month().filter(func(event: GameEvent) -> bool: return event.type == GameEvent.ATTACK_ORDERED).size(), 1)


func test_a_herd_hunts_only_when_it_is_hungry() -> void:
	for y: int in 9:
		for x: int in 24:
			core.state.worlds[SEA].set_terrain(Vector2i(x, y), "kelp_forest")
	var def: BandDef = core.content.bands["sea_horses"]
	var herd: ArmyState = Bands.spawn_animals(core.content, core.state, def, WorldPos.at(SEA, Vector2i(6, 4)))
	_army(Vector2i(8, 4), {"militia": 2})
	assert_null(Bands._prey(core.content, core.state, herd, def))
	herd.band.hunger = def.hunts.hungry
	assert_not_null(Bands._prey(core.content, core.state, herd, def))


func test_whales_octopuses_and_shrimp_attack_nobody() -> void:
	for band_id: String in ["whales", "octopuses", "thunder_shrimps"]:
		assert_null(core.content.bands[band_id].hunts, band_id)


func test_the_seas_are_full_when_a_game_begins() -> void:
	var setup: GameSetup = TestFixtures.two_humans(77)
	setup.roaming = true
	var game: GameCore = GameCore.new_game(core.content, setup)
	var below: int = game.state.world_index_of("underwater")
	var living: int = 0
	for army: ArmyState in game.state.armies_on(below):
		living += 1 if Bands.is_animals(game.content, army) else 0
	assert_between(living, 3, 40)
	var tower: bool = false
	for site: SiteState in game.state.sites_on(below):
		tower = tower or site.def_id == "sunken_tower"
	assert_true(tower)
