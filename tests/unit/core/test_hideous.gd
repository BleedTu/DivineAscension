extends GutTest
## The sight of the Hideous takes morale from their enemies ([method Battle._behold]), and the cult's own builder.

var content: ContentDB
var _next: int = 1


func before_each() -> void:
	content = TestFixtures.content()
	_next = 1


func _fighter(side: int, unit_id: String, traits: PackedStringArray = PackedStringArray()) -> Battle.Fighter:
	var def: UnitDef = content.get_unit(unit_id).with_traits(content.traits_of(traits), content.weapons, content.spells)
	_next += 1
	return Battle.Fighter.of(UnitState.create(_next, def), def, side + 1, side, false)


## The morale the enemies of [param horrors] lose, one by one.
func _dread(horrors: Array[Battle.Fighter], enemies: Array[Battle.Fighter]) -> Array[int]:
	Battle._behold(horrors, horrors + enemies, [0, 0])
	var lost: Array[int] = []
	for enemy: Battle.Fighter in enemies:
		lost.append(enemy.def.morale - enemy.morale())
	return lost


func test_every_deep_one_is_hideous_the_large_ones_more() -> void:
	for def: UnitDef in content.units.values():
		if ["whispered_villager", "maddened_militiaman", "hollow_crossbowman", "tide_skulker", "brine_swollen"].has(def.id):
			assert_eq(def.rule(TraitDef.HIDEOUS), 0, "they have only just turned")
		elif def.tags.has("deep_one"):
			assert_eq(def.rule(TraitDef.HIDEOUS), 2 if def.size > 1 else 1, def.id)


func test_the_sight_takes_one_point_or_two_and_never_adds_up() -> void:
	var enemy: Array[Battle.Fighter] = [_fighter(1, "militia")]
	assert_eq(_dread([_fighter(0, "deep_one_ravager")], enemy), [1])
	assert_eq(_dread([_fighter(0, "deep_one_ravager"), _fighter(0, "deep_one_ravager")], enemy), [1])
	assert_eq(_dread([_fighter(0, "deep_one_ravager"), _fighter(0, "abyssal_behemoth")], enemy), [2])


func test_mental_fortitude_blocks_the_first_level_only() -> void:
	var firm: Array[Battle.Fighter] = [_fighter(1, "militia", ["mental_fortitude"])]
	assert_eq(_dread([_fighter(0, "deep_one_ravager")], firm), [0])
	assert_eq(_dread([_fighter(0, "deep_one_devourer")], firm), [2])


func test_those_marked_by_madness_have_seen_worse_and_friends_do_not_mind() -> void:
	assert_eq(_dread([_fighter(0, "abyssal_behemoth")], [_fighter(1, "deep_one_ravager"), _fighter(1, "lesser_cultist")] as Array[Battle.Fighter]), [0, 0])
	var friend: Battle.Fighter = _fighter(0, "undead_servant", [])
	friend.def = content.get_unit("militia")
	var horror: Battle.Fighter = _fighter(0, "abyssal_behemoth")
	Battle._behold([horror], [horror, friend], [0, 0])
	assert_eq(friend.dread, 0)


func test_it_ends_with_the_last_of_them() -> void:
	var horror: Battle.Fighter = _fighter(0, "abyssal_behemoth")
	var small: Battle.Fighter = _fighter(0, "deep_one_ravager")
	var enemy: Battle.Fighter = _fighter(1, "militia")
	var all: Array[Battle.Fighter] = [horror, small, enemy]
	var seen: Array[int] = Battle._behold([horror, small], all, [0, 0])
	assert_eq(seen, [0, 2])
	horror.dead = true
	seen = Battle._behold([horror, small], all, seen)
	assert_eq(enemy.dread, 1)
	small.routed = true
	Battle._behold([horror, small], all, seen)
	assert_eq(enemy.dread, 0)


func test_the_cult_has_a_builder_of_its_own() -> void:
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	var core: GameCore = GameCore.new_game(content, setup)
	var builders: Array[ArmyState] = core.state.armies_of(0).filter(func(army: ArmyState) -> bool: return Builders.leads(content, army))
	assert_eq(builders.size(), 1)
	assert_eq(builders[0].commander().def_id, "tidewright")
	assert_true(content.get_unit("tidewright").has_rule(TraitDef.AMPHIBIAN) and content.get_unit("tidewright").has_rule(TraitDef.PRESSURE_HARDY))
	var home: SiteState = core.state.get_site(core.state.players[0].home_site)
	var region: RegionMap.Region = Population.region_at(core.state, home.pos)
	for resource: String in ["gold", "wood", "food"]:
		core.state.players[0].resources[resource] = 200
	var free: int = region.free_people()
	assert_true(core.submit(RecruitCommand.create(0, home.id, "tidewright")).ok)
	assert_eq(region.free_people(), free, "nobody of the region has to go with them")
	assert_false(core.submit(RecruitCommand.create(0, home.id, "builder")).ok)
