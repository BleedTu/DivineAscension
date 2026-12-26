extends GutTest
## Many armies looked through on several cores ([Crew]): the same answers, in the same order, as one after the other.

var content: ContentDB
var armies: Array[ArmyState] = []


## Three times as many as one core does alone: ordinary guards, and among them some wounded, some seasoned, some with a trait and some of a player's.
func before_each() -> void:
	content = TestFixtures.content()
	armies.clear()
	for index: int in Crew.LEAST * 3:
		var army: ArmyState = ArmyState.new()
		army.id = index + 1
		army.owner = 0 if index % 97 == 0 else GameState.NEUTRAL
		for number: int in 1 + index % 5:
			army.units.append(UnitState.create(index * 10 + number, content.get_unit("militia" if number % 2 == 0 else "carapace_scavenger")))
		if index % 31 == 0:
			army.units[0].hp = 1
		if index % 41 == 0:
			army.units[0].xp = 5
		if index % 53 == 0:
			army.traits["amphibian"] = Traits.FOREVER if index % 2 == 0 else 3
		if index % 59 == 0:
			army.units[0].traits["amphibian"] = 2
		armies.append(army)


func _ids(of: Array[ArmyState]) -> Array[int]:
	var found: Array[int] = []
	for army: ArmyState in of:
		found.append(army.id)
	return found


func test_the_wounded_are_found_in_order() -> void:
	var one_by_one: Array[ArmyState] = []
	Economy._maybe_wounded(armies, one_by_one, content)
	assert_gt(one_by_one.size(), 10)
	assert_eq(_ids(Crew.sift(armies, Economy._maybe_wounded.bind(content))), _ids(one_by_one))
	for army: ArmyState in armies:
		if army.units[0].hp == 1:
			assert_has(one_by_one, army)


func test_all_rest_as_each_would_alone() -> void:
	for army: ArmyState in Crew.sift(armies, ArmyState.rest_ordinary.bind(content)):
		army.rest(content)
	for army: ArmyState in armies:
		var alone: Vector2i = Vector2i(army.ap, army.acts)
		army.rest(content)
		assert_eq(Vector2i(army.ap, army.acts), alone, "army %d" % army.id)


func test_those_with_something_that_ends_are_found() -> void:
	var timed: Array[ArmyState] = armies.filter(func(army: ArmyState) -> bool: return Traits._timed(army))
	assert_gt(timed.size(), 5)
	assert_eq(_ids(Crew.sift(armies, Traits._find_timed)), _ids(timed))


func test_soldiers_of_the_same_kinds_walk_alike() -> void:
	content.walks.clear()
	var plain: ArmyState = armies[2]
	var first: Dictionary[String, int] = Bands._costs(content, plain)
	assert_eq(content.walks.size(), 1)
	first["plains"] = 99
	assert_ne(Bands._costs(content, plain)["plains"], 99, "what is remembered stays as it was")
	assert_eq(Bands._costs(content, plain).size(), content.terrain_order.size())
	plain.traits["amphibian"] = Traits.FOREVER
	assert_eq(Traits._kinds_of(plain), "", "with a trait it is looked at anew")
	assert_eq(content.walks.size(), 1)
