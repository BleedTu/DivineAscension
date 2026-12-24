extends GutTest
## The classes of the people ([Classes]): gold and taxes, wages, happiness and rebellion, the ruler, elites, slaves and
## starvation. Numbers: data/classes.json.


func before_each() -> void:
	TestFixtures.even_ground(true)


func after_each() -> void:
	TestFixtures.even_ground(false)


## A strip of plains, one region with 200 people who obey player 0, who has a town there (12 gold a month).
func _land() -> GameCore:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp", "pppppp"]))
	var map: RegionMap = RegionMap.new()
	map.width = 6
	map.tiles.resize(18)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(2, 1)
	region.middle = region.centre
	region.land = 18
	map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	Population.start(core.content, core.state)
	region.free["human"] = 200
	region.start = 200
	core.state.armies.clear()
	TestFixtures.add_site(core, "town", Vector2i(2, 1), 0)
	_obey(core, 0)
	for player: PlayerState in core.state.players:
		player.resources.clear()
		player.resources["gold"] = 1000
		player.resources["food"] = 1000
	return core


func _obey(core: GameCore, player: int) -> void:
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(18)
		levels.fill(100 if id == player else 0)
		core.state.worlds[0].regions.set_strength(id, levels)


func _region(core: GameCore) -> RegionMap.Region:
	return core.state.worlds[0].regions.list[0]


## An army of player 0 led by [param leader] ("" for none).
func _army(core: GameCore, leader: String, troops: Dictionary[String, int]) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = core.state.new_id()
	army.owner = 0
	army.pos = WorldPos.at(0, Vector2i(0, 0))
	if not leader.is_empty():
		army.units.append(UnitState.create(core.state.new_id(), core.content.get_unit(leader)))
		army.leader_id = army.units[0].id
	for unit_id: String in troops:
		for _count: int in troops[unit_id]:
			army.units.append(UnitState.create(core.state.new_id(), core.content.get_unit(unit_id)))
	core.state.armies[army.id] = army
	return army


func _gold(core: GameCore) -> int:
	return Economy.income_of(core.content, core.state, 0)["gold"]


func _tax(core: GameCore, class_id: String, percent: int) -> void:
	assert_true(SetTaxCommand.create(0, class_id, percent).validate(core.content, core.state).ok)
	SetTaxCommand.create(0, class_id, percent).apply(core.content, core.state)


func _month(core: GameCore, fought: Array[GameEvent] = []) -> Array[GameEvent]:
	return Classes.month_passed(core.content, core.state, fought)


func _mood(core: GameCore, class_id: String) -> ClassMood:
	var regional: bool = class_id == ClassesDef.COMMONERS or class_id == ClassesDef.ELITES
	return Classes.mood_of(core.content, core.state, core.state.players[0], class_id, Vector2i.ZERO if regional else Classes.ALL)


func test_tax_decides_how_much_gold_the_classes_keep() -> void:
	var core: GameCore = _land()
	_tax(core, "commoners", 100)
	var all: int = _gold(core)
	assert_eq(all, 12, "all of a town's gold")
	_tax(core, "commoners", 0)
	assert_eq(_gold(core), 10, "commoners keep a tenth, 1.2")
	var purse: Classes.Purse = Classes.purse_of(core.content, core.state, core.state.players[0])
	assert_eq(purse.regions[Vector2i.ZERO], Vector2i(120000, 0))
	assert_eq(purse.leaders, 0, "without leaders their share is the player's")
	_army(core, "captain", {})
	_tax(core, "leaders", 0)
	assert_eq(_gold(core), 9, "leaders keep another tenth")
	_region(core).elites["human"] = 5
	_tax(core, "elites", 0)
	assert_eq(_gold(core), 8, "and elites another")
	assert_eq(Economy.income_of(core.content, core.state, 0).has("food"), false)


func test_what_is_taxed_is_checked() -> void:
	var core: GameCore = _land()
	assert_false(SetTaxCommand.create(0, "slaves", 10).validate(core.content, core.state).ok)
	assert_false(SetTaxCommand.create(0, "ruler", 10).validate(core.content, core.state).ok)
	assert_false(SetTaxCommand.create(0, "commoners", 101).validate(core.content, core.state).ok)
	core.state.regions = false
	assert_false(SetTaxCommand.create(0, "commoners", 10).validate(core.content, core.state).ok, "no classes without regions")


func test_soldiers_want_wages_mercenaries_twice_as_much() -> void:
	var core: GameCore = _land()
	_army(core, "captain", {"militia": 20, "sellsword": 10, "slave": 30, "nightmare": 5})
	assert_eq(Classes.wages_of(core.content, core.state, 0), 400, "2 gold for 20 soldiers, 2 for 10 mercenaries")
	core.state.players[0].resources["gold"] = 10
	var plans: Array[Provision.Plan] = Provision.plans(core.content, core.state)
	Provision.apply(core.content, core.state, plans)
	assert_eq(core.state.players[0].resources["gold"], 6)
	assert_eq(core.state.players[0].paid, 100)
	_tax(core, "soldiers", 50)
	Provision.apply(core.content, core.state, Provision.plans(core.content, core.state))
	assert_eq(core.state.players[0].resources["gold"], 4, "taxed, they cost half")
	_tax(core, "soldiers", 0)
	core.state.players[0].resources["gold"] = 1
	var events: Array[GameEvent] = Provision.apply(core.content, core.state, Provision.plans(core.content, core.state))
	assert_eq(core.state.players[0].paid, 25)
	assert_eq(core.state.players[0].resources["gold"], 0)
	assert_true(events.any(func(event: GameEvent) -> bool: return event.type == GameEvent.WAGES_SHORT))


func test_unpaid_and_taxed_soldiers_turn_quickly() -> void:
	var core: GameCore = _land()
	_army(core, "", {"militia": 20})
	_month(core)
	assert_eq(_mood(core, "soldiers").happiness, 60)
	core.state.players[0].paid = 0
	_month(core)
	assert_eq(_mood(core, "soldiers").happiness, 50)
	_month(core)
	assert_eq(_mood(core, "soldiers").happiness, 40)
	assert_eq(_mood(core, "soldiers").loyalty, 46, "one up for the good month, two down for each unpaid one, one more for the unhappy one")
	assert_eq(_mood(core, "soldiers").rebellion, 204, "0.2 percent for each of the 10 points missing, faster below half their loyalty")
	core.state.players[0].paid = 100
	_tax(core, "soldiers", 20)
	for _count: int in 5:
		_month(core)
	assert_eq(_mood(core, "soldiers").happiness, 30, "60 less 15 for each 10 percent")


func test_commoners_bear_more_than_leaders() -> void:
	var core: GameCore = _land()
	_army(core, "captain", {})
	for class_id: String in ["commoners", "leaders"]:
		_tax(core, class_id, 100)
	for _count: int in 20:
		_month(core)
	assert_eq(_mood(core, "commoners").happiness, 48, "they are used to 70 percent")
	assert_eq(_mood(core, "leaders").happiness, 20)
	assert_gt(_mood(core, "leaders").rebellion, _mood(core, "commoners").rebellion)
	for class_id: String in ["commoners", "leaders"]:
		_tax(core, class_id, 0)
	for _count: int in 40:
		_month(core)
	assert_eq(_mood(core, "commoners").happiness, 80)
	assert_eq(_mood(core, "leaders").happiness, 80, "low taxes thank you only so much")
	assert_eq(_mood(core, "leaders").rebellion, 0)


func test_unhappy_people_work_and_multiply_less() -> void:
	var core: GameCore = _land()
	var region: RegionMap.Region = _region(core)
	assert_eq([Classes.will_percent(core.content, region), Classes.growth_percent(core.content, region)], [100, 100])
	region.moods["commoners"] = ClassMood.new()
	region.moods["commoners"].happiness = 25
	assert_eq([Classes.will_percent(core.content, region), Classes.growth_percent(core.content, region)], [75, 50])
	region.moods["commoners"].happiness = 0
	assert_eq([Classes.will_percent(core.content, region), Classes.growth_percent(core.content, region)], [50, 0])
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(4, 1), 0)
	Population.hire(core.content, core.state, farm)
	region.elites["human"] = 1
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 4, "half of 8")


func test_hunger_conquest_and_enemies_weigh_on_a_region() -> void:
	var core: GameCore = _land()
	Classes.start(core.content, core.state)
	for player: PlayerState in core.state.players:
		player.ruler = PlayerState.UNKNOWN_RULER
	_region(core).fed = 0
	_month(core)
	assert_eq(_mood(core, "commoners").happiness, 57, "3 a month at most")
	assert_eq(_reasons(core, "commoners"), {"start": 60, "hunger": -50} as Dictionary[String, int])
	_region(core).fed = 100
	_obey(core, 1)
	_month(core)
	var mood: ClassMood = _region(core).moods["commoners"]
	assert_eq(mood.blows, {"conquered": 18} as Dictionary[String, int])
	assert_between(mood.happiness, 37, 40)
	_obey(core, 0)
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	var army: ArmyState = _army(core, "captain", {})
	army.owner = 1
	assert_eq(_reasons(core, "commoners")["enemies"], -10)


func _reasons(core: GameCore, class_id: String) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for reason: Classes.Reason in Classes.reasons(core.content, core.state, core.state.players[0], class_id, Vector2i.ZERO, Classes.threats(core.state)):
		found[reason.cause] = reason.points
	return found


func test_a_lost_battle_shakes_the_soldiers() -> void:
	var core: GameCore = _land()
	_army(core, "", {"militia": 5})
	_month(core, [GameEvent.make(GameEvent.BATTLE, {"owners": [0, -1], "winner": Battle.DEFENDER})])
	assert_eq(_mood(core, "soldiers").happiness, 50)
	for _count: int in 6:
		_month(core)
	assert_eq(_mood(core, "soldiers").happiness, 60, "it fades")


func test_when_the_ruler_dies_the_player_crowns_a_leader() -> void:
	var core: GameCore = _land()
	var hero: ArmyState = _army(core, "dawn_herald", {"militia": 5})
	var other: ArmyState = _army(core, "captain", {})
	core.state.players[0].ruler = PlayerState.UNKNOWN_RULER
	Classes.start(core.content, core.state)
	assert_eq(core.state.players[0].ruler, hero.leader_id, "the hero of the faction")
	assert_eq(Classes.leaders_of(core.content, core.state, 0).size(), 1)
	assert_false(ChooseRulerCommand.create(0, other.leader_id).validate(core.content, core.state).ok, "the throne is taken")
	var before: Dictionary[String, int] = {}
	_month(core)
	for class_id: String in ["leaders", "soldiers", "commoners"]:
		before[class_id] = _mood(core, class_id).happiness
	core.state.remove_army(hero.id)
	_army(core, "", {"militia": 5})
	var events: Array[GameEvent] = _month(core)
	assert_eq(events.map(func(event: GameEvent) -> String: return event.type), [GameEvent.RULER_DIED])
	for class_id: String in ["leaders", "soldiers", "commoners"]:
		assert_lt(_mood(core, class_id).happiness, before[class_id] - 14, class_id)
	assert_eq(_month(core).size(), 0, "it is told once")
	assert_eq(_reasons(core, "commoners")["no_ruler"], -10)
	assert_false(ChooseRulerCommand.create(0, 987654).validate(core.content, core.state).ok)
	assert_true(ChooseRulerCommand.create(0, other.leader_id).validate(core.content, core.state).ok)
	ChooseRulerCommand.create(0, other.leader_id).apply(core.content, core.state)
	assert_eq(Classes.ruler_of(core.state, 0).def_id, "captain")
	assert_false(_reasons(core, "commoners").has("no_ruler"))


func test_rebellion_grows_to_the_end_and_warns_twice() -> void:
	var core: GameCore = _land()
	_army(core, "", {"militia": 20})
	core.state.players[0].paid = 0
	var warned: Array[int] = []
	var months: int = 0
	while months < 60 and (months == 0 or _mood(core, "soldiers").rebellion < Classes.FULL_REBELLION):
		months += 1
		for event: GameEvent in _month(core):
			if event.type == GameEvent.UNREST:
				assert_eq([event.data["player"], event.data["class"], event.data["region"]], [0, "soldiers", -1])
				warned.append(event.data["percent"])
	assert_eq(warned.size(), 2)
	# The less loyal they get, the faster it grows.
	assert_between(warned[0], 50, 65)
	assert_between(warned[1], 80, 95)
	assert_between(months, 10, 16, "unpaid soldiers rise up within about a year")
	core.state.players[0].paid = 100
	for _count: int in 12:
		_month(core)
	assert_lt(_mood(core, "soldiers").rebellion, Classes.FULL_REBELLION, "it falls once they are content")


func test_when_a_rebellion_is_complete() -> void:
	var core: GameCore = _land()
	assert_eq([Classes.unrest(core.content, 50), Classes.unrest(core.content, 20), Classes.unrest(core.content, 20, 0), Classes.unrest(core.content, 20, 100)], [-400, 600, 1200, 0])
	assert_eq([Classes.months_left(4000, 600), Classes.months_left(4000, -400), Classes.months_left(10000, 600)], [10, -1, 0])


func test_a_new_master_does_not_inherit_the_rebellion() -> void:
	var core: GameCore = _land()
	_month(core)
	_mood(core, "commoners").rebellion = 9000
	_obey(core, 1)
	_month(core)
	assert_lt(_region(core).moods["commoners"].rebellion, 1000)


func test_loyal_leaders_are_less_likely_to_rebel() -> void:
	var core: GameCore = _land()
	var army: ArmyState = _army(core, "captain", {})
	var leader: UnitState = army.units[0]
	assert_eq(Classes.loyalty_of(core.content, leader), 40, "hired")
	var mood: ClassMood = ClassMood.new()
	mood.rebellion = 3000
	leader.loyalty = 50
	assert_eq(Classes.risk_of(core.content, mood, leader), 3000)
	leader.loyalty = 100
	assert_eq(Classes.risk_of(core.content, mood, leader), 0)
	leader.loyalty = 0
	assert_eq(Classes.risk_of(core.content, mood, leader), 6000)
	_month(core)
	assert_eq(leader.loyalty, 1, "it follows how happy leaders are")


func test_prosperous_commoners_of_a_town_become_elites() -> void:
	var core: GameCore = _land()
	_region(core).moods["commoners"] = Classes.fresh(core.content, "", "commoners")
	_region(core).moods["commoners"].wealth = 6000
	_month(core)
	assert_eq(_region(core).elites, {"human": 2} as Dictionary[String, int])
	assert_eq(_region(core).free["human"], 198)
	assert_eq(Classes.elite_bonus(core.content, core.state, 0, _region(core)), 1)
	core.state.sites.clear()
	_region(core).elites.clear()
	TestFixtures.add_site(core, "village", Vector2i(3, 1), 0)
	_region(core).moods["commoners"].wealth = 6000
	_month(core)
	assert_true(_region(core).elites.is_empty(), "not without a town")


func test_slaves_work_worse_and_stir_by_themselves() -> void:
	var core: GameCore = _land()
	_region(core).free.clear()
	Population.settle(core.content, core.state, WorldPos.at(0, Vector2i(1, 1)), _army(core, "", {"slave": 40}).units)
	core.state.armies.clear()
	assert_eq(_region(core).free, {"slave": 40} as Dictionary[String, int], "dismissed slaves stay slaves")
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(4, 1), 0)
	assert_true(Population.hire(core.content, core.state, farm))
	assert_eq(Classes.work_percent(core.content, core.state, farm, _region(core)), 80)
	assert_eq(Population.births(core.content, _region(core))["slave"], 0)
	_month(core)
	assert_eq(core.state.players[0].moods["slaves"].rebellion, Classes.stir(core.content, 100, 0))
	assert_gt(Classes.stir(core.content, 100, 0), Classes.stir(core.content, 10, 0))
	assert_eq(Classes.stir(core.content, 10, 100), Classes.stir(core.content, 10, 0) * 5, "without a place to live")
	assert_eq(Classes.commoners_in(core.content, core.state, Vector2i.ZERO), 0)


func test_after_months_without_food_people_die() -> void:
	var core: GameCore = _land()
	_region(core).free["human"] = 300
	_region(core).fed = 0
	Classes.start(core.content, core.state)
	var army: ArmyState = _army(core, "captain", {"militia": 20})
	for unit: UnitState in army.units:
		unit.fed = 0
	for _count: int in 3:
		assert_eq(Classes.starve(core.content, core.state).size(), 0)
	var events: Array[GameEvent] = Classes.starve(core.content, core.state)
	assert_eq(events.size(), 1)
	assert_eq(events[0].data, {"player": 0, "people": 10, "soldiers": 2})
	assert_eq(_region(core).free["human"], 290, "a tenth of the 100 the land does not feed")
	assert_eq(army.units.size(), 19)
	assert_true(army.has_unit(army.leader_id), "commanders do not starve")
	_region(core).fed = 100
	for unit: UnitState in army.units:
		unit.fed = 100
	assert_eq(Classes.starve(core.content, core.state).size(), 0)
	assert_eq(_region(core).hungry, 0)


func test_the_classes_are_saved() -> void:
	var core: GameCore = _land()
	_army(core, "dawn_herald", {"militia": 5, "slave": 5})
	_army(core, "captain", {})
	core.state.players[0].ruler = PlayerState.UNKNOWN_RULER
	Classes.start(core.content, core.state)
	_tax(core, "leaders", 80)
	_region(core).elites["human"] = 3
	_region(core).hungry = 2
	_obey(core, 1)
	_month(core)
	_month(core)
	var text: String = JSON.stringify(core.state.to_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var again: GameState = GameState.from_dict(parsed)
	assert_eq(JSON.stringify(again.to_dict()), text)
	assert_eq(again.players[0].taxes, {"leaders": 80} as Dictionary[String, int])
	assert_eq(again.worlds[0].regions.list[0].elites, {"human": 3} as Dictionary[String, int])
	assert_eq(again.worlds[0].regions.list[0].obeys, 1)


func test_a_save_from_before_the_classes_finds_its_ruler() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	var core: GameCore = GameCore.new_game(TestFixtures.content(), setup)
	var ruler: int = core.state.players[0].ruler
	assert_eq(Classes.ruler_of(core.state, 0).def_id, core.content.get_faction(core.state.players[0].faction_id).commander)
	var saved: Dictionary = core.to_save_dict()
	var state: Dictionary = saved["state"]
	var players: Array = state["players"]
	for player: Dictionary in players:
		for field: String in ["ruler", "taxes", "moods", "paid", "wages"]:
			player.erase(field)
	var worlds: Array = state["worlds"]
	var first: Dictionary = worlds[0]
	var regions: Dictionary = first["regions"]
	var people: Array = regions["people"]
	for index: int in people.size():
		var told: Array = people[index]
		people[index] = told.slice(0, 6)
	var again: GameCore = GameCore.from_save_dict(TestFixtures.content(), saved)
	assert_not_null(again)
	assert_eq(again.state.players[0].ruler, ruler)
	assert_true(again.submit(EndTurnCommand.create(0)).ok)


func test_the_ai_taxes_what_people_bear_and_crowns_a_leader() -> void:
	var core: GameCore = _land()
	_army(core, "captain", {"militia": 3, "captain": 1})
	core.state.players[0].ruler = 0
	_month(core)
	_region(core).moods["commoners"].happiness = 30
	core.state.players[0].moods["leaders"].happiness = 70
	LandPlanner.rule_people(core, 0)
	assert_eq(core.state.players[0].taxes, {"leaders": 60, "commoners": 60} as Dictionary[String, int])
	assert_eq(Classes.ruler_of(core.state, 0).def_id, "captain")


func test_a_faction_can_have_other_classes() -> void:
	var errors: PackedStringArray = PackedStringArray()
	var def: ClassesDef = ClassesDef.from_dict({"classes": [{"id": "ruler"}, {"id": "leaders"}, {"id": "elites"}, {"id": "soldiers", "needs": ["pay"], "anger": 15},
		{"id": "commoners", "name": "Commoners", "needs": ["food"], "share": 10}, {"id": "slaves"}],
		"factions": {"bones": {"commoners": {"name": "Bones", "needs": []}}}}, errors)
	assert_eq(errors.size(), 0)
	assert_eq(def.of("bones", "commoners").name, "Bones")
	assert_eq(def.of("bones", "commoners").needs.size(), 0)
	assert_eq(def.of("bones", "commoners").share, 10, "what it does not name stays")
	assert_eq(def.of("dawn_covenant", "commoners").name, "Commoners")
	ClassesDef.from_dict({"classes": [{"id": "nobles"}]}, errors)
	assert_gt(errors.size(), 0)
