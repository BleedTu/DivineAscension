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
	Game.start_new_game(Game.default_setup(4242))


func test_every_tab_opens() -> void:
	for title: String in ["Cheats", "Map", "Time", "Battle", "Display"]:
		panel.open_tab(title)
		assert_eq(panel._tabs.get_tab_title(panel._tabs.current_tab), title)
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
