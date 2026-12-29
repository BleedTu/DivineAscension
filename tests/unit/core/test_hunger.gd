extends GutTest
## Deep Ones eat the people of a region and the dead, and a cult's take people captive where they stand ([Hunger]).

var core: GameCore
var state: GameState
var content: ContentDB
var player: PlayerState
var army: ArmyState
var region: RegionMap.Region


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	state.fog = false
	player = state.players[0]
	army = state.armies_of(0).filter(func(one: ArmyState) -> bool: return Cult.cube_of(content, state, one) != null)[0]
	_join("deep_one_ravager", 25)
	region = Population.region_at(state, army.pos)
	region.free = {"human": 200}


func _join(unit_id: String, count: int, to: ArmyState = army) -> void:
	for _i: int in count:
		to.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))


func _of(events: Array[GameEvent], type: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type)


## Everybody's control of the region of the army, all tiles alike.
func _control(percent: int) -> void:
	var map: RegionMap = Population.on(state, army.pos.world)
	for one: int in state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(map.tiles.size())
		levels.fill(percent if one == 0 else 0)
		map.set_strength(one, levels)


## What weighs on the commoners of region [param place] under player [param by].
func _minds(by: int, place: Vector2i) -> Array:
	return Classes.reasons(content, state, state.players[by], ClassesDef.COMMONERS, place, {}).map(func(reason: Classes.Reason) -> String: return reason.cause)


func test_they_leave_everybody_alone_until_they_are_told() -> void:
	Hunger.month_passed(content, state)
	assert_eq(region.free["human"], 200)
	assert_true(army.captives.is_empty())
	assert_true(army.traits.is_empty())


func test_ten_of_them_eat_one_person_for_two_food() -> void:
	player.resources["food"] = 0
	assert_true(core.submit(SetHungerCommand.create(0, army.id, true, false)).ok)
	var events: Array[GameEvent] = _of(Hunger.month_passed(content, state), GameEvent.PEOPLE_EATEN)
	assert_eq(events.size(), 1)
	assert_eq(DictRead.get_int(events[0].data, "count"), 3, "25 Deep Ones")
	assert_eq(player.resources["food"], 6)
	assert_eq(region.free["human"], 200 - 3 - DictRead.get_int(events[0].data, "fled"))
	assert_gt(DictRead.get_int(events[0].data, "fled"), 0, "some run away")
	assert_true(army.captives.is_empty())


func test_who_eats_heals_and_fights_gorged_but_only_the_deep_ones() -> void:
	army.eats = true
	var hurt: UnitState = army.units[-1]
	var full: int = hurt.hp
	hurt.hp = 1
	army.commander().hp = 1
	Hunger.month_passed(content, state)
	assert_eq(hurt.hp, 1 + ceili(full / 10.0))
	assert_eq(army.commander().hp, 1, "the Herald is no Deep One")
	assert_eq(Traits.fighting_def(content, army, hurt).rule(TraitDef.REGENERATE), 1)
	assert_false(Traits.fighting_def(content, army, army.commander()).has_rule(TraitDef.REGENERATE))
	assert_true(Traits.held(content, army, hurt).has("gorged"))
	assert_false(Traits.held(content, army, army.commander()).has("gorged"))
	Traits.month_passed(content, state)
	assert_true(army.traits.has("gorged"), "until the end of the next month")
	army.eats = false
	Hunger.month_passed(content, state)
	Traits.month_passed(content, state)
	assert_false(army.traits.has("gorged"))


func test_a_region_can_be_eaten_empty() -> void:
	army.eats = true
	region.free = {"human": 5}
	for _month: int in 3:
		Hunger.month_passed(content, state)
	assert_eq(region.free_people(), 0)
	assert_eq(Hunger.refusal(content, state, army), "Nobody lives here.")


func test_those_who_were_eaten_from_hate_whoever_did_it() -> void:
	army.eats = true
	Hunger.month_passed(content, state)
	assert_eq(region.eaten_by, {0: 40} as Dictionary[int, int])
	var place: Vector2i = Vector2i(army.pos.world, Population.on(state, army.pos.world).region_at(army.pos.cell))
	assert_true(_minds(0, place).has(Classes.EATEN))
	assert_false(_minds(1, place).has(Classes.EATEN))
	army.eats = false
	Hunger.month_passed(content, state)
	assert_eq(region.eaten_by[0], 38, "it fades")


func test_they_take_more_people_with_more_control() -> void:
	army.takes = true
	_control(0)
	Hunger.month_passed(content, state)
	assert_true(army.captives.is_empty(), "without any control nobody")
	_control(50)
	var hauled: Vector2i = Hunger.haul(content, state, army)
	assert_eq(hauled.x, 20, "20 percent at full control, half of that")
	assert_eq(hauled.y, 3)
	Hunger.month_passed(content, state)
	assert_eq(army.captives["human"], 20)
	assert_eq(region.free["human"], 200 - 20 - 3)
	Hunger.month_passed(content, state)
	assert_eq(Horde.count(army.captives), army.size(), "one for each soldier")
	Hunger.month_passed(content, state)
	assert_eq(Horde.count(army.captives), army.size())


func test_not_on_the_land_of_a_friend() -> void:
	army.eats = true
	army.takes = true
	var map: RegionMap = Population.on(state, army.pos.world)
	var levels: PackedByteArray = PackedByteArray()
	levels.resize(map.tiles.size())
	levels.fill(100)
	map.set_strength(1, levels)
	assert_eq(Population.commander_of(content, state, army.pos.world, map.region_at(army.pos.cell)), 1)
	assert_eq(Hunger.refusal(content, state, army), "" if Relations.can_attack(content, state, 0, 1) else "The people here obey B, who is your friend.")
	Relations.set_level(content, state, 0, 1, Relations.FRIENDLY)
	assert_eq(Hunger.refusal(content, state, army), "The people here obey B, who is your friend.")
	Hunger.month_passed(content, state)
	assert_eq(region.free["human"], 200)


func test_only_armies_with_deep_ones_can_be_told_to() -> void:
	army.units = army.units.slice(0, 1)
	assert_false(SetHungerCommand.create(0, army.id, true, false).validate(content, state).ok)
	assert_false(SetHungerCommand.create(0, army.id, false, true).validate(content, state).ok)
	var builder: ArmyState = state.armies_of(0).filter(func(one: ArmyState) -> bool: return Builders.leads(content, one))[0]
	assert_false(SetHungerCommand.create(0, builder.id, true, false).validate(content, state).ok, "a builder has other work")
	var others: ArmyState = state.armies_of(1)[0]
	assert_false(SetHungerCommand.create(0, others.id, true, false).validate(content, state).ok)


func test_the_dead_are_food_but_not_those_dragged_off_nor_the_undead() -> void:
	var foe: ArmyState = state.armies_of(1)[0]
	foe.units.clear()
	_join("militia", 10, foe)
	_join("undead_servant", 5, foe)
	var dead: Array[int] = []
	for unit: UnitState in foe.units:
		dead.append(unit.id)
	player.resources["food"] = 0
	var events: Array[GameEvent] = Cult.after_battle(content, state, [army] as Array[ArmyState], [foe] as Array[ArmyState], dead)
	assert_eq(army.captives["human"], 5)
	assert_eq(_of(events, GameEvent.DEAD_EATEN).size(), 1)
	assert_eq(player.resources["food"], 5, "the other five")


func test_great_ones_are_more_food() -> void:
	var foe: ArmyState = state.armies_of(1)[0]
	foe.units.clear()
	_join("deep_one_devourer", 1, foe)
	var fell: Dictionary[int, bool] = {foe.units[0].id: true}
	assert_eq(DictRead.get_int(Hunger.eat_dead(content, state, [army] as Array[ArmyState], [foe] as Array[ArmyState], fell, 0).data, "food"), 4)
	army.units = army.units.slice(0, 1)
	assert_null(Hunger.eat_dead(content, state, [army] as Array[ArmyState], [foe] as Array[ArmyState], fell, 0), "nobody there who eats them")


func test_it_is_saved() -> void:
	army.eats = true
	army.takes = true
	Hunger.month_passed(content, state)
	var again: GameState = GameState.from_dict(state.to_dict())
	assert_true(again.get_army(army.id).eats)
	assert_true(again.get_army(army.id).takes)
	assert_eq(Population.region_at(again, army.pos).eaten_by, region.eaten_by)
	var command: SetHungerCommand = CommandCodec.from_dict(SetHungerCommand.create(0, army.id, true, false).to_dict()) as SetHungerCommand
	assert_true(command.eats)
	assert_false(command.takes)
