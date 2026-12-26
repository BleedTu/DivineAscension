extends GutTest
## Battles beneath the sea ([Battle]): weak shots, harpoons and spells, Aquatic Adapted and Marine units; and the Sunken Cities.

const WATER: String = "sand_shelf"

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppp"]))


func _army(units: Dictionary[String, int], side: int, traits: PackedStringArray = PackedStringArray()) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, side, Vector2i(0, 0), units)
	for trait_id: String in traits:
		Traits.grant_army(core.content, army, trait_id, Traits.FOREVER)
	return army


## What the shots of [param army]'s archers did all in all in eight battles on [param terrain].
func _shot(terrain: String, traits: PackedStringArray = PackedStringArray()) -> int:
	var total: int = 0
	for game_seed: int in range(1, 9):
		var archers: ArmyState = _army({"dawn_archer": 8}, 0, traits)
		var foes: ArmyState = _army({"militia": 8}, GameState.NEUTRAL)
		var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(game_seed), [archers] as Array[ArmyState], [foes] as Array[ArmyState],
			Battle.Setting.of(terrain))
		for action: Dictionary in report.actions:
			if DictRead.get_string(action, "kind") == "strike" and DictRead.get_bool(action, "ranged") and archers.has_unit(DictRead.get_int(action, "actor")):
				total += DictRead.get_int(action, "damage")
	return total


func _strike(in_water: bool = true) -> Battle.Strike:
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	strike.rng = GameRng.from_seed(7)
	strike.in_water = in_water
	return strike


func _fighter(def_id: String, traits: PackedStringArray = PackedStringArray()) -> Battle.Fighter:
	var army: ArmyState = _army({def_id: 1}, 0, traits)
	var fighter: Battle.Fighter = Battle.Fighter.new()
	fighter.unit = army.units[0]
	fighter.def = Items.fighting_def(core.content, army, army.units[0])
	return fighter


func test_bows_hardly_do_anything_beneath_the_sea() -> void:
	var above: int = _shot("plains")
	var below: int = _shot(WATER)
	assert_gt(above, 100)
	assert_lt(below, above * 0.2, "%d above, %d below" % [above, below])
	assert_gt(_shot(WATER, PackedStringArray(["aquatic_adapted"])), above * 0.7, "but for those adapted to it")


func test_a_tenth_of_the_damage_is_left_of_a_shot() -> void:
	var archer: Battle.Fighter = _fighter("dawn_archer")
	var bow: WeaponDef = core.content.weapons["short_bow"]
	var strike: Battle.Strike = _strike()
	var total: int = 0
	for _shot_number: int in 2000:
		total += Battle._in_water(strike, archer, bow, 5)
	assert_between(total, 850, 1150, "half a point on average")
	var harpoon: WeaponDef = WeaponDef.from_dict({"id": "harpoon", "name": "Harpoon", "ranged": true, "damage": [5, 5], "works_in_water": true}, "test", PackedStringArray())
	assert_eq(Battle._in_water(strike, archer, harpoon, 5), 5, "harpoons work")
	assert_eq(Battle._in_water(strike, archer, harpoon.copy(), 5), 5)
	assert_eq(Battle._in_water(strike, archer, core.content.weapons["spear"], 5), 5, "and so do spears in hand")
	assert_eq(Battle._in_water(strike, archer, core.content.weapons["ray_of_light"], 5), 5, "and light")


func test_the_adapted_now_and_then_do_a_little_more() -> void:
	var adapted: Battle.Fighter = _fighter("dawn_archer", PackedStringArray(["aquatic_adapted"]))
	var bow: WeaponDef = core.content.weapons["short_bow"]
	var strike: Battle.Strike = _strike()
	var more: int = 0
	for _shot_number: int in 2000:
		var done: int = Battle._in_water(strike, adapted, bow, 12)
		assert_true(done == 12 or done == 15)
		more += 1 if done > 12 else 0
	assert_between(more, 90, 200, "7% of 2000")
	var most: int = 0
	for _shot_number: int in 300:
		most = maxi(most, Battle._in_water(strike, adapted, bow, 100))
	assert_eq(most, 106, "never more than 6")


func test_marine_units_swim_over_obstacles_only_in_the_water() -> void:
	for terrain: String in [WATER, "plains"]:
		var swimmers: ArmyState = _army({"militia": 3}, 0, PackedStringArray(["marine"]))
		var others: ArmyState = _army({"militia": 3}, GameState.NEUTRAL)
		var lineup: Battle.Lineup = Battle._line_up(core.content, GameRng.from_seed(1), [swimmers] as Array[ArmyState], [others] as Array[ArmyState],
			Battle.Setting.of(terrain), Battle.Report.new())
		for fighter: Battle.Fighter in lineup.fighters:
			assert_eq(fighter.flies, terrain == WATER and fighter.side == Battle.ATTACKER)


func test_every_drowned_city_has_a_sunken_city_to_take() -> void:
	for game_seed: int in [77, 5, 12]:
		var game: GameCore = TestFixtures.new_core(game_seed)
		var below: int = game.state.world_index_of("underwater")
		var map: WorldMap = game.state.worlds[below]
		var ruins: Array[Vector2i] = []
		for y: int in map.height:
			for x: int in map.width:
				if map.terrain_at(Vector2i(x, y)) in ["ruin_streets", "collapsed_halls"]:
					ruins.append(Vector2i(x, y))
		var cities: Array[Array] = WorldGenerator._stretches(ruins)
		var taken: int = 0
		for site: SiteState in game.state.sites_on(below):
			if site.def_id == "sunken_city":
				taken += 1
				assert_has(ruins, site.pos.cell)
		assert_gt(cities.size(), 0)
		assert_eq(taken, cities.size(), "one in each of them")


func test_a_sunken_city_is_captured_like_a_town_and_has_no_walls() -> void:
	var rows: PackedStringArray = PackedStringArray(["~~~~", "~~~~"])
	core = TestFixtures.arena_worlds([rows, rows])
	core.state.worlds[1] = WorldMap.create("underwater", 4, 2, "ruin_streets")
	core.state.worlds[1].above = 0
	var city: SiteState = TestFixtures.add_site(core, "sunken_city", Vector2i(2, 0), GameState.NOBODY, 1)
	var setting: Battle.Setting = Battle.Setting.at(core.content, core.state, city.pos)
	assert_true(setting.in_water(core.content))
	assert_eq(setting.layout_id, "", "an open place")
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"captain": 1, "militia": 2}, 1)
	Traits.grant_army(core.content, army, "amphibian", Traits.FOREVER)
	army.rest(core.content)
	var before: int = Economy.income_of(core.content, core.state, 0)["gold"] if Economy.income_of(core.content, core.state, 0).has("gold") else 0
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, city.pos))
	assert_true(result.ok, result.reason)
	assert_eq(city.owner, 0)
	assert_eq(Economy.income_of(core.content, core.state, 0)["gold"], before + core.content.get_site("town").income["gold"], "worth as much as a town")


func _stings_in(attacker: String, layout: String) -> int:
	var content: ContentDB = TestFixtures.content()
	var sides: Array[ArmyState] = []
	for side: int in 2:
		var army: ArmyState = ArmyState.new()
		army.id = side + 1
		army.owner = side
		army.pos = WorldPos.at(0, Vector2i(side, 0))
		for index: int in (12 if side == 0 else 6):
			army.units.append(UnitState.create((side + 1) * 1000 + index, content.get_unit(attacker if side == 0 else "naga_guard")))
		sides.append(army)
	var report: Dictionary = Battle.fight(content, GameRng.from_seed(4), [sides[0]] as Array[ArmyState], [sides[1]] as Array[ArmyState],
		Battle.Setting.of("terrace_steps", layout)).to_dict()
	var stings: int = 0
	for action: Dictionary in report["actions"]:
		if action["kind"] == "tick" and action["actor"] == 0:
			stings += 1
			assert_lt(DictRead.get_int(action, "unit"), 2000, "the Naga behind them are never stung")
	return stings


func test_anemones_sting_strangers_and_spare_the_naga() -> void:
	assert_gt(_stings_in("deep_one_ravager", "anemone_belt"), 0)
	assert_eq(_stings_in("naga_guard", "anemone_belt"), 0)
	assert_eq(_stings_in("deep_one_ravager", ""), 0)


## In which round the first Naga leaves its place when so many guards defend against a few militia.
func _first_step(patience: int, order: String = ArmyState.ORDER_AUTO) -> Vector2i:
	var content: ContentDB = TestFixtures.content()
	var layout: BattleLayoutDef = content.get_battle_layout("anemone_garden")
	var usual: int = layout.belt_patience
	layout.belt_patience = patience
	var sides: Array[ArmyState] = []
	for side: int in 2:
		var army: ArmyState = ArmyState.new()
		army.id = side + 1
		army.owner = side
		army.pos = WorldPos.at(0, Vector2i(side, 0))
		army.battle_order = order if side == 1 else ArmyState.ORDER_AUTO
		for index: int in 10:
			army.units.append(UnitState.create((side + 1) * 1000 + index, content.get_unit("naga_guard" if side == 1 else "militia")))
		sides.append(army)
	var report: Dictionary = Battle.fight(content, GameRng.from_seed(4), [sides[0]] as Array[ArmyState], [sides[1]] as Array[ArmyState],
		Battle.Setting.of("terrace_steps", "anemone_garden")).to_dict()
	layout.belt_patience = usual
	var stepped: int = 100
	var stung: int = 100
	for action: Dictionary in report["actions"]:
		if DictRead.get_string(action, "kind") == "move" and DictRead.get_int(action, "unit") >= 2000:
			stepped = mini(stepped, DictRead.get_int(action, "round"))
		elif DictRead.get_string(action, "kind") == "tick":
			stung = mini(stung, DictRead.get_int(action, "round"))
	return Vector2i(stepped, stung)


func test_defenders_wait_behind_the_anemones_and_then_attack() -> void:
	var usual: Vector2i = _first_step(20)
	assert_gte(usual.x, usual.y, "even a weak enemy must come into the anemones first")
	assert_lt(usual.x, 100, "then they attack")
	assert_eq(_first_step(2).x, 3, "or when they waited long enough")
