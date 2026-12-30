extends GutTest
## The debug panel (F12) in a running game: every tab builds, a picked tile reaches its cheat, and a test
## battle is handed to the arena without touching the game.

var view: MapView
var hud: Hud
var replay: BattleReplay
var panel: DebugPanel
var fights: Array[PackedStringArray] = []


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	hud = Hud.new()
	hud.map_view = view
	add_child_autofree(hud)
	replay = BattleReplay.new()
	add_child_autofree(replay)
	fights.clear()
	panel = DebugPanel.new()
	panel.map_view = view
	panel.hud = hud
	panel.replay = replay
	panel.arena = func(attack: String, defend: String, terrain: String, _layout: String, _seed: int) -> Array[ArmyState]:
		fights.append(PackedStringArray([attack, defend, terrain]))
		return []
	panel.autoplay = func(_months: int) -> void: pass
	add_child_autofree(panel)
	Game.start_new_game(Game.default_setup(4242, "", 128))


func test_every_page_opens_alone() -> void:
	for title: String in DebugPanel.PAGES:
		panel.open_tab(title.to_lower())
		assert_eq(panel.page, title)
		assert_eq(panel._pages.values().filter(func(sheet: Control) -> bool: return sheet.visible), [panel._pages[title]])
	panel.open_tab("Cheats")
	assert_eq(panel.page, "Realm", "the names of before still work")
	assert_true(panel.visible)
	assert_eq(panel._worlds.get_child_count(), Game.core.state.worlds.size(), "a button for every world")


func test_a_picked_tile_teleports_the_selected_army() -> void:
	Game.content.debug_tools = true
	var army: ArmyState = Game.core.state.get_army(view.selected_army)
	var command: DebugCommand = panel._army_cheat("teleport")
	panel._pick_tile("test", func(pos: WorldPos) -> void:
		command.pos = pos
		Game.submit(command))
	assert_true(view.picking.is_valid(), "the next click picks a tile")
	view.picking.call(WorldPos.at(0, Vector2i(2, 3)))
	assert_eq(army.pos.cell, Vector2i(2, 3))
	assert_gt(Game.core.state.cheats, 0)


func test_a_unit_from_the_list_goes_onto_the_map() -> void:
	Game.content.debug_tools = true
	panel.open_tab("Units")
	assert_eq(panel._unit_rows.size(), Game.content.units.size(), "every unit")
	panel._spawn_on_map()
	assert_false(view.picking.is_valid(), "none chosen yet")
	panel._search.text = "starm"
	panel._show_page()
	var shown: Array[DebugPanel.UnitRow] = panel._unit_rows.filter(func(row: DebugPanel.UnitRow) -> bool: return row.visible)
	assert_eq(shown.size(), 1)
	shown[0].pressed.emit()
	panel._spawn_count.value = 3
	panel._spawn_on_map()
	var before: int = Game.core.state.armies_of(0).size()
	var home: WorldPos = Game.core.state.get_army(view.selected_army).pos
	view.picking.call(home)
	assert_eq(Game.core.state.armies_of(0).size(), before + 1)
	assert_eq(Game.core.state.armies_at(home)[-1].units.filter(func(unit: UnitState) -> bool: return unit.def_id == "starmaw").size(), 3)


func _found(words: String) -> PackedStringArray:
	panel._search.text = words
	panel._show_page()
	var names: PackedStringArray = PackedStringArray()
	for section: DebugPanel.Section in panel._sections:
		for thing: Control in section.words:
			if thing is Button and section.visible and thing.visible:
				names.append((thing as Button).text)
	return names


func test_the_search_looks_through_every_page() -> void:
	panel.open_tab("Units")
	assert_has(Array(_found("teleport")), "Teleport")
	assert_has(Array(_found("rebellion")), "Slaves", "by what it does, not only by its name")
	assert_has(Array(_found("the naga")), "Marry the Queen", "a heading brings all that is under it")
	assert_eq(_found("no such cheat").size(), 0)
	assert_true(panel._nothing.visible)
	_found("")
	assert_true(panel._pages["Units"].visible, "back where one was")
	assert_false(panel._pages["Army"].visible)


func test_the_menu_folds_up_while_a_tile_is_picked() -> void:
	panel.open_tab("World")
	panel._pick_tile("Click a site", func(_pos: WorldPos) -> void: pass)
	assert_false(panel._body.visible)
	assert_true(panel._waiting.visible)
	view.picking = Callable()
	panel._process(0.0)
	assert_true(panel._body.visible)


func test_cheats_for_an_army_need_one() -> void:
	panel.open_tab("Army")
	assert_false(panel._for_army.any(func(button: Button) -> bool: return button.disabled))
	view.selected_army = -1
	panel._refresh()
	assert_true(panel._for_army.all(func(button: Button) -> bool: return button.disabled))


func test_the_player_chosen_stays_chosen() -> void:
	panel.open_tab("World")
	panel._owner_pick.select(1)
	panel._refresh()
	assert_eq(panel._owner_pick.selected, 1)


func test_a_test_battle_goes_to_the_arena() -> void:
	panel.open_tab("Battle")
	panel._attackers.text = ""
	panel._add_to(panel._attackers)
	panel._add_to(panel._attackers)
	assert_eq(panel._attackers.text.split(",").size(), 2, "units are added to the line")
	panel.arena.call(panel._attackers.text, panel._defenders.text, panel._picked(panel._terrain_pick), "", 1)
	assert_eq(fights.size(), 1)
	assert_eq(fights[0][2], "plains", "plains is chosen at first")


func test_the_fog_of_war_goes_off_and_on() -> void:
	Game.content.debug_tools = true
	panel.open_tab("Cheats")
	assert_true(panel._fog.button_pressed, "on in a new game")
	assert_true(view.fog.visible)
	panel._fog.button_pressed = false
	assert_false(Game.core.state.fog)
	assert_false(view.fog.visible)
	panel._fog.button_pressed = true
	assert_true(Game.core.state.fog)
	assert_true(view.fog.visible)
