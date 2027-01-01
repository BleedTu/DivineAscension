extends GutTest
## The Call of the Depths ([Calling]): only on water, by the stars, in groups, and nobody who joins keeps the army from landing.

var core: GameCore
var state: GameState
var content: ContentDB
var herald: ArmyState
var def: CallingDef


func before_each() -> void:
	content = TestFixtures.content()
	def = content.get_ritual("call_of_the_depths").calling
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	state.players[0].resources["blue_gems"] = 1000
	herald = state.armies_of(0).filter(func(army: ArmyState) -> bool: return Cult.cube_of(content, state, army) != null)[0]


func _to_sea() -> void:
	var home: WorldPos = state.get_site(state.players[0].home_site).pos
	for step: Vector2i in Pathfinder.STRAIGHT:
		if Ships.on_water(content, state, WorldPos.at(home.world, home.cell + step)):
			herald.pos = WorldPos.at(home.world, home.cell + step)


func _cast() -> CommandResult:
	herald.rest(content)
	return core.submit(CastRitualCommand.create(0, herald.id, "call_of_the_depths"))


func test_only_on_or_beneath_the_water() -> void:
	assert_false(_cast().ok, "on land")
	_to_sea()
	assert_true(_cast().ok, "at sea")
	var pens: Array[SiteState] = state.sites_of(0).filter(func(site: SiteState) -> bool: return site.def_id == "drowned_pens")
	herald.pos = pens[0].pos.duplicate_pos()
	assert_true(_cast().ok, "beneath the sea")


func test_the_better_the_stars_the_better_the_guests() -> void:
	var rng: GameRng = GameRng.from_seed(4)
	var good: Dictionary[String, int] = {}
	for phase: String in Stars.PHASES:
		var came: int = 0
		for _time: int in 1000:
			came += 1 if ["turned", "ancient"].has(Calling._draw(def.shares_of(phase), rng)) else 0
		good[phase] = came
	assert_between(good[Stars.BAD], 60, 140)
	assert_between(good[Stars.PERFECT], 640, 760)
	assert_gt(good[Stars.UNREADABLE], good[Stars.BAD])
	assert_eq(def.shares_of(Stars.BAD)["ancient"], 0, "no ancient one comes under bad stars")


func test_they_come_in_groups_and_join() -> void:
	_to_sea()
	var seen: Dictionary[String, bool] = {}
	for _time: int in 60:
		var before: int = state.armies_of(0, true).reduce(func(sum: int, army: ArmyState) -> int: return sum + army.size(), 0)
		var food: int = state.players[0].resources["food"]
		var told: Dictionary = _cast().events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.DEEP_ANSWERED)[0].data
		var after: int = state.armies_of(0, true).reduce(func(sum: int, army: ArmyState) -> int: return sum + army.size(), 0)
		seen[DictRead.get_string(told, "answer")] = true
		if told["answer"] == CallingDef.FISH:
			assert_between(state.players[0].resources["food"] - food, 15, 30)
			assert_eq(after, before)
			continue
		var count: int = DictRead.get_int(told, "count")
		assert_gt(count, 1, "never alone")
		assert_eq(after - before, count)
		assert_lt(content.get_unit(DictRead.get_string(told, "unit")).size, 3, "none of the great ones")
	assert_true(seen.has(CallingDef.FISH))
	assert_gt(seen.size(), 1)
	assert_lte(Leadership.used(content, herald), Leadership.of(content, herald), "the others stand guard")


func test_creatures_of_the_sea_can_come_ashore_with_the_army() -> void:
	for answer: String in def.answers:
		for shoal: CallingDef.Shoal in def.answers[answer]:
			var unit: UnitState = UnitState.create(1, content.get_unit(shoal.unit))
			if content.get_unit(shoal.unit).has_rule(TraitDef.MARINE):
				unit.traits[def.lent] = Traits.FOREVER
			var army: ArmyState = ArmyState.new()
			army.units.append(unit)
			var lives: UnitDef = Traits.fighting_def(content, army, unit)
			assert_true(lives.has_rule(TraitDef.SWIMMING), "%s needs no ship" % shoal.unit)
			assert_true(not lives.has_rule(TraitDef.MARINE) or lives.has_rule(TraitDef.DRIES_OUT), "%s can land" % shoal.unit)
