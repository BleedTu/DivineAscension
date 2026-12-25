extends GutTest
## The world beneath the sea on the screen: the dive button, the air left, its light ([DepthsLook]) and its currents ([CurrentLayer]).

var view: MapView
var panel: CommanderPanel
var army: ArmyState
var below: int


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	Game.start_new_game(Game.default_setup(4242))
	panel = CommanderPanel.new()
	add_child_autofree(panel)
	army = Game.core.state.armies_of(Game.core.state.current().id)[0]
	below = Game.core.state.world_index_of("underwater")
	var lane: WorldMap.Current = Game.core.state.worlds[below].currents[0]
	army.pos = WorldPos.at(0, lane.cells[0])
	army.rest(Game.content)


func test_the_button_says_why_or_dives() -> void:
	panel.show_for(army.id)
	assert_true(panel._portal.visible)
	assert_true(panel._portal.disabled)
	assert_string_contains(panel._portal.tooltip_text, "cannot dive")
	assert_false(panel._air.visible)
	Traits.grant_army(Game.content, army, "diving", Traits.FOREVER)
	Traits.grant_army(Game.content, army, "water_breathing", Traits.FOREVER)
	panel.show_for(army.id)
	assert_true(panel.has_portal_now())
	view.select_army(army.id)
	view.go_through(army.id)
	assert_eq(army.pos.world, below)
	assert_eq(view.world_index, below, "the map follows")
	panel.show_for(army.id)
	assert_true(panel._air.visible)
	assert_string_contains(panel._air.text, "6")
	assert_string_contains(panel._portal.text, "Come up")


func test_every_biome_has_a_look_of_its_own() -> void:
	var sea: SeaDef = Game.content.get_world("underwater").sea
	var looks: Dictionary[String, bool] = {}
	for biome: SeaDef.Biome in sea.biomes:
		looks["%s %s %s %s" % [biome.water.tint, biome.water.murk, biome.water.ripples, biome.water.glimmer]] = true
	assert_eq(looks.size(), 5)
	var map: WorldMap = Game.core.state.worlds[below]
	var look: DepthsLook = DepthsLook.of(sea, map)
	for picture: ImageTexture in [look.tint, look.murk, look.life, look.glimmer]:
		assert_eq(Vector2i(picture.get_size()), Vector2i(map.width, map.height), "a pixel a tile")


func test_currents_are_drawn_along_their_way() -> void:
	view.show_world(below)
	var lanes: Array[WorldMap.Current] = Game.core.state.worlds[below].currents
	for _frame: int in lanes.size() + 1:
		await get_tree().process_frame
	assert_eq(view._currents.get_child_count(), lanes.size(), "one a frame")
	var way: CurrentLayer.Way = CurrentLayer.smooth(lanes[0])
	assert_eq(way.points[0] * PlaceholderArt.MAP_TILE, view.cell_center(lanes[0].cells[0]))
	assert_eq(way.points[-1] * PlaceholderArt.MAP_TILE, view.cell_center(lanes[0].cells[-1]))
	view.show_world(0)
	assert_eq(view._currents.get_child_count(), 0)


func test_a_current_is_drawn_as_broad_as_it_is() -> void:
	var lane: WorldMap.Current = WorldMap.Current.new()
	for x: int in 20:
		lane.cells.append(Vector2i(x + 2, 5))
	for x: int in range(6, 16):
		lane.beside[Vector2i(x + 2, 4)] = x
		lane.beside[Vector2i(x + 2, 6)] = x
	var picture: Image = CurrentLayer._picture(lane, Rect2i(0, 0, 24, 10))
	assert_true(_flows(picture, 12.5, 4.5) and _flows(picture, 12.5, 5.5) and _flows(picture, 12.5, 6.5), "three tiles broad in the middle")
	assert_false(_flows(picture, 12.5, 2.5) or _flows(picture, 12.5, 8.5))
	assert_true(_flows(picture, 3.5, 5.5))
	assert_false(_flows(picture, 3.5, 4.5) or _flows(picture, 3.5, 6.5), "one tile at its end")
	assert_gt(picture.get_pixel(16 * CurrentLayer.PIXELS, 22).r, picture.get_pixel(8 * CurrentLayer.PIXELS, 22).r, "farther along to the right")


## Whether the current of [param picture] flows at ([param x], [param y]), in tiles.
func _flows(picture: Image, x: float, y: float) -> bool:
	return absf(picture.get_pixelv(Vector2i(Vector2(x, y) * CurrentLayer.PIXELS)).g) <= 1.0


func test_the_bar_tells_of_light_and_currents() -> void:
	var cell: Vector2i = Game.core.state.worlds[below].currents[0].cells[2]
	var pos: WorldPos = WorldPos.at(below, cell)
	var signs: PackedStringArray = PackedStringArray()
	for note: RegionInfo.Note in RegionInfo.notes(pos, Game.content.get_terrain(Game.core.state.worlds[below].terrain_at(cell)), null):
		signs.append(note.symbol)
	assert_true(signs.has("lantern") and signs.has("current"), str(signs))
	var bar: TileBar = TileBar.new()
	add_child_autofree(bar)
	bar.show_tile(pos, true)
	assert_true(bar.visible)
