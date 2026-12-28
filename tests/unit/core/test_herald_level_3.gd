extends GutTest
## The Herald's third level: he searches the Sunken Cities month by month for what the Cube lacks, and changes once he uses it ([Cult]).

var core: GameCore
var state: GameState
var content: ContentDB
var level: CultDef.Level
var herald: ArmyState
var city: SiteState


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	herald = state.armies_of(0).filter(func(one: ArmyState) -> bool: return Cult.cube_of(content, state, one) != null)[0]
	level = Cult.of(content, state.players[0]).levels[2]
	for site: SiteState in state.sites_of_kinds(level.seek):
		city = site
	herald.pos = WorldPos.at(city.pos.world, city.pos.cell + Vector2i(1, 0))


func after_each() -> void:
	level.chance = 1


func _him() -> UnitState:
	return herald.commander()


func _unhooded() -> void:
	Cult._feed(content, state, herald, 2000)
	herald.rest(content)


func _search() -> Array[GameEvent]:
	return Cult._search(content, state, state.players[0])


func _use() -> CommandResult:
	var item: ItemState = Items.give(content, state, herald, level.item)
	return core.submit(UseItemCommand.create(0, herald.id, item.id, _him().id))


func test_sacrifices_alone_never_reach_it() -> void:
	assert_null(Cult.sought(content, state, state.players[0]), "the hooded one looks for nothing")
	Cult._feed(content, state, herald, 50000)
	assert_eq(_him().def_id, "dream_herald_2")
	assert_eq(Cult.sought(content, state, state.players[0]), level)
	assert_eq(Cult.next_level(Cult.of(content, state.players[0]), 50000), 0)


func test_he_searches_for_whole_months() -> void:
	assert_eq(level.chance, 1, "as the creative lead decided")
	level.chance = 0
	assert_eq(_search().size(), 0, "hooded")
	_unhooded()
	var told: Array[GameEvent] = _search()
	assert_eq(told.size(), 1)
	assert_eq(DictRead.get_string(told[0].data, "item"), "", "nothing this month")
	herald.act(1)
	assert_eq(_search().size(), 0, "he did something else")
	herald.rest(content)
	herald.pos = WorldPos.at(city.pos.world, city.pos.cell + Vector2i(2, 0))
	assert_eq(_search().size(), 0, "too far away")
	herald.pos = city.pos.duplicate_pos()
	assert_eq(_search().size(), 1, "in the ruins themselves")


func test_the_chance_holds_every_month() -> void:
	_unhooded()
	level.chance = 20
	var months: int = 0
	var finds: int = 0
	for _month: int in 200:
		state.turn += 1
		months += 1
		if not DictRead.get_string(_search()[0].data, "item").is_empty():
			finds += 1
			herald.items = herald.items.filter(func(item: ItemState) -> bool: return item.def_id != level.item)
	assert_between(finds, 24, 58, "about 20%% of %d months" % months)


func test_he_finds_it_and_changes() -> void:
	_unhooded()
	level.chance = 100
	assert_eq(DictRead.get_string(_search()[0].data, "item"), level.item)
	assert_eq(_search().size(), 0, "he has it now")
	Traits.grant_unit(content, herald, _him(), "eyes_of_the_deep", Traits.FOREVER)
	var item: ItemState = herald.items.filter(func(one: ItemState) -> bool: return one.def_id == level.item)[0]
	var result: CommandResult = core.submit(UseItemCommand.create(0, herald.id, item.id, _him().id))
	assert_true(result.ok, result.reason)
	assert_eq(_him().def_id, "dream_herald_3")
	assert_eq(_him().hp, content.get_unit("dream_herald_3").hp)
	assert_true(_him().traits.has("eyes_of_the_deep"), "the blessings stay")
	assert_not_null(Cult.cube_of(content, state, herald), "and the Cube")
	assert_true(result.events.any(func(event: GameEvent) -> bool: return event.type == GameEvent.HERALD_CHANGED and DictRead.get_int(event.data, "level") == 3))
	assert_null(Cult.sought(content, state, state.players[0]))
	Cult._feed(content, state, herald, 100)
	assert_eq(_him().def_id, "dream_herald_3", "more sacrifices do not change him back")


func test_only_he_can_use_it_and_not_too_early() -> void:
	assert_false(_use().ok, "hooded")
	_unhooded()
	herald.units.append(UnitState.create(state.new_id(), content.get_unit("lesser_cultist")))
	var item: ItemState = herald.items.filter(func(one: ItemState) -> bool: return one.def_id == level.item)[0]
	assert_false(core.submit(UseItemCommand.create(0, herald.id, item.id, herald.units[-1].id)).ok)


func test_what_he_is_then() -> void:
	var def: UnitDef = content.get_unit("dream_herald_3")
	assert_eq(def.size, 2)
	assert_true(def.tags.has("deep_one"))
	for rule: String in [TraitDef.AMPHIBIAN, TraitDef.PRESSURE_HARDY, TraitDef.VEILED, TraitDef.COMMANDS_CORRUPTED]:
		assert_true(def.has_rule(rule), rule)
	for ritual: RitualDef in content.rituals.values():
		assert_eq(ritual.commanders.has("dream_herald_3"), ritual.commanders.has("dream_herald_2"), ritual.id)
