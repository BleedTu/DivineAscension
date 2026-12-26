extends GutTest
## Looking at troops that are not yours: a right click on them on the map shows them on the battlefield, and what they wear stays secret.

const HERE: Vector2i = Vector2i(2, 1)

var core: GameCore
var bandits: ArmyState


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppppp", "ppppp", "ppppp"]))
	bandits = TestFixtures.add_army(core, GameState.NOBODY, HERE, {"dawn_herald": 1, "militia": 5})


func after_all() -> void:
	Game.start_new_game(Game.default_setup(4242, "", 128))


func _seen(at: Vector2i = HERE) -> Array[int]:
	var ids: Array[int] = []
	for army: ArmyState in Onlook.at(core.content, core.state, 0, WorldPos.at(0, at)):
		ids.append(army.id)
	return ids


## [param count] of the bandits' items, worn by their herald.
func _dress(def_id: String) -> ItemState:
	var item: ItemState = Items.give(core.content, core.state, bandits, def_id)
	item.bearer = bandits.units[0].id
	return item


func test_everyone_in_sight_but_your_own_can_be_looked_at() -> void:
	var mine: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 1), {"dawn_herald": 1})
	var enemy: ArmyState = TestFixtures.add_army(core, 1, Vector2i(4, 1), {"dawn_herald": 1})
	assert_eq(_seen(), [bandits.id] as Array[int])
	assert_eq(_seen(Vector2i(4, 1)), [enemy.id] as Array[int])
	assert_eq(_seen(mine.pos.cell), [] as Array[int])
	enemy.attack_target = WorldPos.at(0, HERE)
	assert_eq(_seen(), [bandits.id, enemy.id] as Array[int], "an army waiting to attack is shown where the battle will be")
	assert_eq(_seen(Vector2i(4, 1)), [] as Array[int])


func test_nobody_in_the_fog_can_be_looked_at() -> void:
	core.state.fog = true
	for army: ArmyState in core.state.armies_of(0):
		core.state.armies.erase(army.id)
	assert_eq(_seen(), [] as Array[int])


func test_the_guards_of_a_town_are_seen_too_but_have_no_card_on_the_map() -> void:
	var town: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(4, 2), 1)
	var before: int = core.state.new_id()
	assert_eq(_seen(town.pos.cell), [-town.id] as Array[int])
	assert_eq(Onlook.armies_at(core.content, core.state, 0, town.pos).size(), 0)
	assert_eq(core.state.new_id(), before + 1, "looking changes nothing in the game")
	town.owner = 0
	assert_eq(_seen(town.pos.cell), [] as Array[int])


func test_what_a_unit_wears_is_not_in_its_plain_numbers() -> void:
	var herald: UnitState = bandits.units[0]
	var bare: UnitDef = Traits.fighting_def(core.content, bandits, herald)
	assert_false(Onlook.wears(bandits, herald))
	_dress("iron_helm")
	assert_true(Onlook.wears(bandits, herald))
	assert_false(Onlook.wears(bandits, bandits.units[1]))
	assert_gt(Traits.fighting_def(core.content, bandits, herald).armor, bare.armor)
	assert_eq(Traits.fighting_def(core.content, bandits, herald, false).armor, bare.armor)


func test_wounds_madness_and_blessings_are_seen() -> void:
	var herald: UnitState = bandits.units[0]
	_dress("iron_helm")
	Traits.grant_unit(core.content, bandits, herald, "haunted", Traits.FOREVER)
	Traits.grant_army(core.content, bandits, "amphibian", 3)
	var seen: PackedStringArray = Traits.fighting_def(core.content, bandits, herald, false).traits
	assert_true(seen.has("haunted"))
	assert_true(seen.has("amphibian"))


func test_a_battle_report_marks_who_wears_something() -> void:
	_dress("iron_helm")
	var units: Array[Dictionary] = DictRead.get_dict_array(Battle.muster(core.content, GameRng.from_seed(1), [], [bandits]).to_dict(), "units")
	var marked: int = 0
	for unit: Dictionary in units:
		marked += 1 if unit.has("lent") else 0
	assert_eq(units.size(), 6)
	assert_eq(marked, 1)


func _icons(node: Node, symbol: String) -> int:
	var found: int = 0
	for child: Node in node.get_children():
		var picture: TextureRect = child as TextureRect
		if picture != null and picture.texture == PlaceholderArt.smooth_texture("ui", symbol):
			found += 1
		found += _icons(child, symbol)
	return found


func _cells(node: Node) -> int:
	var found: int = 0
	for child: Node in node.get_children():
		found += (1 if child is ItemCell else 0) + _cells(child)
	return found


func test_the_unit_window_shows_a_bag_instead_of_their_items() -> void:
	var window: UnitStats = UnitStats.new()
	add_child_autofree(window)
	Game.start_new_game(Game.default_setup(4242, "", 128))
	var state: GameState = Game.core.state
	var mine: ArmyState = state.armies_of(state.current().id)[0]
	Items.give(Game.content, state, mine, "iron_helm").bearer = mine.leader_id
	window.open(mine.id)
	assert_gt(_cells(window.body), 0, "your own items are shown")
	assert_eq(_icons(window.body, "bag"), 0)
	mine.owner = 1
	window.open(mine.id)
	assert_eq(_cells(window.body), 0)
	assert_eq(_icons(window.body, "bag"), 1)
	mine.items.clear()
	window.open(mine.id)
	assert_eq(_icons(window.body, "bag"), 0, "nothing worn, no bag")


func test_a_right_click_shows_them_on_the_battlefield_until_they_are_gone() -> void:
	var screen: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	add_child_autofree(screen)
	await Game.loading_ended
	Game.start_new_game(Game.default_setup(4242, "", 128))
	var view: MapView = screen.get("_map_view")
	var replay: BattleReplay = screen.get("_replay")
	var state: GameState = Game.core.state
	var mine: ArmyState = state.get_army(view.selected_army)
	var beside: Vector2i = Vector2i(-1, -1)
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN] as Array[Vector2i]:
		if state.armies_at(WorldPos.at(0, mine.pos.cell + step)).is_empty() and state.site_at(WorldPos.at(0, mine.pos.cell + step)) == null:
			beside = mine.pos.cell + step
	var wild: ArmyState = TestFixtures.add_army(Game.core, GameState.NOBODY, beside, {"militia": 7})
	view._right_click(beside)
	assert_true(replay.is_showing_troops())
	assert_eq(replay.shown_units().size(), 7)
	assert_eq(view.selected_army, mine.id, "your army stays selected")
	var bar: ArmyBar = screen.get("_army_bar")
	assert_false(bar.visible, "nothing to change there")
	wild.units.resize(3)
	Game.events_happened.emit([] as Array[GameEvent])
	assert_eq(replay.shown_units().size(), 3, "it keeps up with the game")
	state.armies.erase(wild.id)
	Game.events_happened.emit([] as Array[GameEvent])
	assert_false(replay.is_showing_troops())
	view.select_army(mine.id)
	view._right_click(mine.pos.cell)
	assert_true(replay.is_showing_troops(), "your own troops as before")
	assert_true(bar.visible)
