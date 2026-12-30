extends GutTest
## A rebellion on the screen: its bar ([RebellionBar]), its window ([RebellionWindow]), the Population page and the news.

var _seat: PlayerState


func before_each() -> void:
	var setup: GameSetup = Game.default_setup(7, "", 64)
	setup.fog = false
	Game.start_new_game(setup)
	var state: GameState = Game.core.state
	var home: SiteState = state.get_site(state.players[0].home_site)
	var place: Vector2i = Vector2i(0, state.worlds[0].regions.region_at(home.pos.cell))
	state.worlds[0].regions.list[place.y].moods[ClassesDef.COMMONERS] = Classes.fresh(Game.content, "", ClassesDef.COMMONERS)
	# Firmly held: where the ruler is weak, a third of the region makes the rebels its masters.
	var map: RegionMap = state.worlds[0].regions
	var levels: PackedByteArray = map.strength[0].duplicate()
	for tile: int in map.tiles_of(place.y):
		levels[tile] = 100
	map.set_strength(0, levels)
	Rebellions.break_out(Game.content, state, 0, ClassesDef.COMMONERS, place)
	_seat = Rebellions.against(state, 0)


func after_all() -> void:
	Game.start_new_game(Game.default_setup(1, "", 64))


## All the words shown under [param node].
func _texts(node: Node) -> String:
	var said: String = (node as Label).text + "\n" if node is Label else ""
	for child: Node in node.get_children():
		said += _texts(child)
	return said


func _button(under: Node, text: String) -> Button:
	for child: Node in under.get_children():
		if child is Button and (child as Button).text == text:
			return child as Button
		var deeper: Button = _button(child, text)
		if deeper != null:
			return deeper
	return null


func test_the_bar_shows_the_rebels_and_leads_to_their_camp() -> void:
	var bar: RebellionBar = RebellionBar.new()
	add_child_autofree(bar)
	bar.refresh()
	assert_true(bar.visible)
	assert_string_contains(bar.tooltip_text, "Commoners")
	assert_eq(bar._bar.strength, 100)
	watch_signals(bar)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	bar.gui_input.emit(click)
	assert_signal_emitted(bar, "goto_requested")
	var at: WorldPos = get_signal_parameters(bar, "goto_requested")[0]
	assert_true(at.equals(Game.core.state.get_site(_seat.rebellion.camp).pos))
	_button(bar, "Demands").pressed.emit()
	assert_signal_emitted(bar, "window_requested")
	_seat.eliminated = true
	bar.refresh()
	assert_false(bar.visible)


func test_the_window_tells_the_price_and_gives_in() -> void:
	var window: RebellionWindow = RebellionWindow.new()
	add_child_autofree(window)
	var mine: Dictionary[String, int] = Game.core.state.players[0].resources
	mine["gold"] = 0
	window.open()
	assert_true(window.visible)
	assert_true(_button(window, "Give in").disabled, "too expensive")
	mine["gold"] = 1000
	mine["food"] = 1000
	window.refresh()
	var price: Dictionary[String, int] = Rebellions.price_of(Game.content, Game.core.state, _seat)
	assert_string_contains(_texts(window), "%d fighters" % Rebellions.fighters_of(Game.core.state, _seat.id))
	assert_string_contains(_texts(window), "\n%d\n" % price["gold"])
	_button(window, "Give in").pressed.emit()
	assert_true(_seat.eliminated)
	assert_eq(mine["gold"], 1000 - price["gold"])
	window.refresh()
	assert_false(window.visible, "it is over")


func test_the_population_page_tells_what_happens_next() -> void:
	var state: GameState = Game.core.state
	var place: Vector2i = _seat.rebellion.place
	var mood: ClassMood = state.worlds[0].regions.list[place.y].moods[ClassesDef.COMMONERS]
	mood.rebellion = Classes.FULL_REBELLION
	# However much the rebels took: the people still obey the ruler.
	var map: RegionMap = state.worlds[0].regions
	var levels: PackedByteArray = map.strength[0].duplicate()
	for tile: int in map.tiles_of(place.y):
		levels[tile] = 100
	map.set_strength(0, levels)
	assert_string_contains(_page(place), "They are in open rebellion")
	Economy.add(state.players[0], {"gold": 1000, "food": 1000} as Dictionary[String, int])
	Rebellions.appease(Game.content, state, _seat)
	assert_string_contains(_page(place), "You promised to enlarge a building or settlement here: 24 months left")
	mood.rebellion = Classes.FULL_REBELLION
	assert_string_contains(_page(place), "They rise up when this month ends")
	state.players[0].calm_until = state.turn + 3
	assert_string_contains(_page(place), "in 3 months")


func _page(place: Vector2i) -> String:
	var page: PopulationPage = PopulationPage.make(ClassesDef.COMMONERS, place)
	add_child_autofree(page)
	return _texts(page)


func test_the_news_of_a_rebellion() -> void:
	var hud: Hud = Hud.new()
	autofree(hud)
	var place: Vector2i = _seat.rebellion.place
	var data: Dictionary = {"player": 0, "by": _seat.id, "class": "commoners", "world": 0, "region": place.y, "count": 5, "bands": 2,
		"sites": 0, "camp": _seat.rebellion.camp, "pos": {"x": 3, "y": 4, "w": 0}, "returned": 7}
	var told: String = hud.rebellion_text(GameEvent.make(GameEvent.REBELLION_STARTED, data))
	assert_string_contains(told, RegionInfo.name_of(0, place.y))
	assert_false(told.contains("seize"), "they took no site")
	var texts: Dictionary[String, bool] = {told: true}
	for outcome: String in [Rebellions.BEATEN, Rebellions.APPEASED, Rebellions.WON, Rebellions.LOST]:
		data["outcome"] = outcome
		texts[hud.rebellion_text(GameEvent.make(GameEvent.REBELLION_ENDED, data))] = true
	for type: String in [GameEvent.REBELS_FLED, GameEvent.REBELS_GAVE_UP, GameEvent.REBEL_CAMP_DESTROYED, GameEvent.PROMISE_KEPT, GameEvent.PROMISE_BROKEN]:
		texts[hud.rebellion_text(GameEvent.make(type, data))] = true
	assert_eq(texts.size(), 10, "each its own")


func test_several_rebellions_have_a_bar_and_a_window_each() -> void:
	var state: GameState = Game.core.state
	_seat.rebellion.began = state.turn - 20
	var other: PlayerState = Rebellions._new_seat(Game.content, state, 0, _seat.rebellion.place)
	Rebellions._begin(Game.content, state, other, 0, ClassesDef.SOLDIERS, _seat.rebellion.place)
	var bars: RebellionBars = RebellionBars.new()
	add_child_autofree(bars)
	bars.refresh()
	assert_eq([bars._bars[0].seat, bars._bars[1].seat], [_seat.id, other.id], "the oldest first")
	watch_signals(bars)
	_button(bars._bars[1], "Demands").pressed.emit()
	assert_signal_emitted_with_parameters(bars, "window_requested", [other.id])
	var window: RebellionWindow = RebellionWindow.new()
	add_child_autofree(window)
	window.open(other.id)
	assert_string_contains(_texts(window), "They do not negotiate")
	assert_string_contains(_texts(window), "rebel 50% faster")
	assert_string_contains(_texts(window), "when your last rebellion is over")
	assert_null(_button(window, "Give in"))
	window.open()
	assert_not_null(_button(window, "Give in"), "the oldest: commoners")
	other.eliminated = true
	bars.refresh()
	assert_false(bars._bars[1].visible)
	window.open(other.id)
	assert_false(window.visible)


func test_rebels_with_captives_wear_a_chain_until_all_are_sold() -> void:
	var state: GameState = Game.core.state
	var band: ArmyState = TestFixtures.add_army(Game.core, _seat.id, Vector2i(1, 1), {"captain": 1, "militia": 3})
	var haul: HaulState = HaulState.new()
	_seat.rebellion.hauls[band.id] = haul
	assert_eq(RegionInfo.captives_of(band), 0)
	var some: HaulState.Captives = HaulState.Captives.new()
	some.race = "human"
	some.taken = 12
	haul.captives.append(some)
	assert_eq(RegionInfo.captives_of(band), 12)
	assert_true(MapView._any_captives([band]))
	state.fog = false
	var told: bool = false
	for note: RegionInfo.Note in RegionInfo.notes(band.pos, Game.content.get_terrain(state.worlds[0].terrain_at(band.pos.cell)), null):
		told = told or (note.symbol == "slave" and note.text.contains("12") and note.text.contains(_seat.name))
	assert_true(told, "the bar tells how many and whose")
	some.months = Game.content.rebellions.kinds[ClassesDef.ELITES].sale_months
	assert_eq(RegionInfo.captives_of(band), 0)
