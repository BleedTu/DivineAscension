extends GutTest
## What the traits of sites do (data/site_traits.json, [SiteTraitDef]).

const HERE: Vector2i = Vector2i(2, 2)

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppppppppp", "pppppppppppp", "pppppppppppp", "pppppppppppp", "pppppppppppp"]))
	core.state.armies.clear()


func test_a_watchtower_sees_farther() -> void:
	var tower: SiteState = TestFixtures.add_site(core, "watchtower", HERE, 0)
	core.state.fog = true
	assert_true(Sight.sees(core.content, core.state, 0, WorldPos.at(0, Vector2i(9, 2))))
	tower.def_id = "village"
	assert_false(Sight.sees(core.content, core.state, 0, WorldPos.at(0, Vector2i(9, 2))))


func test_hot_springs_heal_their_holders_armies() -> void:
	var springs: SiteState = TestFixtures.add_site(core, "hot_springs", HERE, 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, HERE, {"brute": 1})
	var full: int = core.content.get_unit("brute").hp
	army.units[0].hp = 1
	Economy.heal_units(core.content, core.state)
	assert_eq(army.units[0].hp, 1 + ceili(full * core.content.site_traits["healing_waters"].heal / 100.0))
	springs.owner = 1
	army.units[0].hp = 1
	Economy.heal_units(core.content, core.state)
	assert_lt(army.units[0].hp, 1 + ceili(full * core.content.site_traits["healing_waters"].heal / 100.0), "not in someone else's")


func test_a_pasture_makes_armies_swift_for_two_months() -> void:
	TestFixtures.add_site(core, "horse_pasture", HERE, 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, HERE, {"dawn_herald": 1, "dawn_spearman": 3})
	var pace: int = army.max_ap(core.content)
	for _seat: int in 2:
		core.submit(EndTurnCommand.create(core.state.current().id))
	assert_eq(army.ap, pace + 1)
	army.pos = WorldPos.at(0, Vector2i(8, 2))
	for _seat: int in 2:
		core.submit(EndTurnCommand.create(core.state.current().id))
	assert_eq(army.ap, pace + 1, "still, a month later")
	for _seat: int in 2:
		core.submit(EndTurnCommand.create(core.state.current().id))
	assert_eq(army.ap, pace, "then the horses are tired")


func test_inns_bring_more_mercenaries() -> void:
	var before: int = 0
	var after: int = 0
	for month: int in 200:
		core.state.turn = month
		Mercenaries.roll_offers(core.content, core.state)
		before += core.state.players[0].offers.size()
	TestFixtures.add_site(core, "roadside_inn", HERE, 0)
	for month: int in 200:
		core.state.turn = month
		Mercenaries.roll_offers(core.content, core.state)
		after += core.state.players[0].offers.size()
	assert_between(after / float(before), 1.2, 1.8)


func test_a_hermit_can_be_hired_once() -> void:
	var tower: SiteState = TestFixtures.add_site(core, "hermits_tower", HERE)
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(6, 2), 0)
	core.state.players[0].resources["gold"] = 1000
	Mercenaries.roll_offers(core.content, core.state)
	assert_false(core.state.players[0].offers.has("hermit"), "only for who holds the tower")
	tower.owner = 0
	Mercenaries.roll_offers(core.content, core.state)
	assert_true(core.state.players[0].offers.has("hermit"))
	core.state.players[0].resources["blue_gems"] = 1
	var result: CommandResult = core.submit(HireMercenaryCommand.create(0, "hermit", citadel.id))
	assert_true(result.ok, result.reason)
	assert_eq(core.state.armies_at(citadel.pos).size(), 1)
	Mercenaries.roll_offers(core.content, core.state)
	assert_false(core.state.players[0].offers.has("hermit"), "the tower is empty now")
	assert_true(SiteState.from_dict(tower.to_dict()).offer_taken)


func test_an_old_battlefield_has_something_for_the_first_to_take_it() -> void:
	var field: SiteState = TestFixtures.add_site(core, "old_battlefield", HERE)
	var army: ArmyState = TestFixtures.add_army(core, 0, HERE, {"dawn_herald": 1})
	ConquestRules.enter(core.content, core.state, army)
	assert_eq(field.owner, 0)
	assert_eq(army.items.size(), 1)


func test_salt_works_lie_by_the_sea() -> void:
	var game: GameCore = TestFixtures.new_core(11)
	var found: int = 0
	for site: SiteState in game.state.sites.values():
		if site.def_id != "salt_works":
			continue
		found += 1
		var water: bool = false
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var cell: Vector2i = site.pos.cell + Vector2i(dx, dy)
				water = water or (game.state.worlds[0].in_bounds(cell) and ["sea", "deep_sea", "fjord"].has(game.state.worlds[0].terrain_at(cell)))
		assert_true(water)
	assert_gt(found, 0)
