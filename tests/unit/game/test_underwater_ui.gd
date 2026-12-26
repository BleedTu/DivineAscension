extends GutTest
## The world beneath the sea on the screen: the dive button, the air left, its light ([DepthsLook]) and its currents ([CurrentLayer]).

var view: MapView
var panel: CommanderPanel
var army: ArmyState
var below: int


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	Game.start_new_game(Game.default_setup(4242, "", 128))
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
	for picture: ImageTexture in [look.tint, look.murk, look.life, look.glimmer, look.miasma]:
		assert_eq(Vector2i(picture.get_size()), Vector2i(map.width, map.height), "a pixel a tile")


func test_dark_clouds_hang_over_the_ruins_and_a_little_beyond() -> void:
	var sea: SeaDef = Game.content.get_world("underwater").sea
	var map: WorldMap = WorldMap.create("underwater", 60, 40, "abyssal_plain")
	for y: int in range(15, 25):
		for x: int in range(20, 30):
			map.set_terrain(Vector2i(x, y), "ruin_streets")
	var clouds: Image = DepthsLook.of(sea, map).miasma.get_image()
	assert_gt(clouds.get_pixel(25, 20).r, 0.6, "over the city")
	assert_between(clouds.get_pixel(31, 20).r, 0.05, 0.6, "thinner beside it")
	assert_lt(clouds.get_pixel(50, 5).r, 0.02, "none far away")


func test_steam_and_kelp_move() -> void:
	assert_eq(DecorLayer._moves_of(Game.content.get_terrain("vent_field")), DecorLayer.WITH_STEAM)
	assert_eq(DecorLayer._moves_of(Game.content.get_terrain("kelp_forest")), DecorLayer.IN_SURGE)
	assert_eq(DecorLayer._moves_of(Game.content.get_terrain("forest")), DecorLayer.IN_WIND)
	assert_eq(DecorLayer._moves_of(Game.content.get_terrain("collapsed_halls")), DecorLayer.STILL_ART)
	var mouths: PackedVector4Array = DecorLayer.mouths_of("vent_field")
	var pictures: int = PlaceholderArt.decor("vent_field").size()
	assert_eq(mouths.size(), pictures * DecorLayer.MOUTHS, "for every picture")
	for picture: int in pictures:
		var first: Vector4 = mouths[picture * DecorLayer.MOUTHS]
		assert_true(first.z > 0.0 and first.x > 0.1 and first.x < 0.9 and first.y > 0.1 and first.y < 0.9, "steam rises from picture %d" % picture)
	assert_true(DecorLayer.mouths_of("forest").is_empty())


func test_vents_stand_inside_their_ground_and_steam_each_in_its_own_way() -> void:
	var map: WorldMap = WorldMap.create("underwater", 12, 12, "vent_field")
	map.above = 0
	var rows: DecorLayer.Rows = DecorLayer.prepare(Game.content, map, 1)
	for _row: int in 12:
		DecorLayer.fill_row(rows)
	var ways: Dictionary[float, bool] = {}
	for items: Array in rows.pieces.values():
		for item: DecorLayer.Item in items:
			ways[item.moves] = true
			assert_between(item.moves, 0.2, 0.3, "still steam to the shader")
	assert_gt(ways.size(), 5, "not all alike")
	var lifted: Rect2 = rows.kinds[0].shapes[0]
	var plain: Rect2 = DecorLayer.rect_of(PlaceholderArt.decor("vent_field")[0], Vector2.ZERO, Game.content.get_terrain("vent_field").decor_scale)
	assert_almost_eq(plain.position.y - lifted.position.y, Game.content.get_terrain("vent_field").decor_lift * PlaceholderArt.MAP_TILE, 0.01)
	assert_gt(Game.content.get_terrain("vent_field").blend, Game.content.get_terrain("abyssal_plain").blend, "its ground spreads over the plain")


func test_nothing_stands_over_the_side_of_the_world() -> void:
	var map: WorldMap = WorldMap.create("underwater", 6, 3, "kelp_forest")
	map.above = 0
	var rows: DecorLayer.Rows = DecorLayer.prepare(Game.content, map, 1)
	for _row: int in 3:
		DecorLayer.fill_row(rows)
	var wide: float = 6.0 * PlaceholderArt.MAP_TILE
	for items: Array in rows.pieces.values():
		for item: DecorLayer.Item in items:
			var over: float = item.rect.size.x * DecorLayer.OVER_EDGE + 0.01
			assert_true(item.rect.position.x >= -over and item.rect.end.x <= wide + over, str(item.rect))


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


func test_tiles_that_wear_down_the_mind_say_so_and_the_news_names_the_mad() -> void:
	var map: WorldMap = Game.core.state.worlds[below]
	var warned: Dictionary[String, bool] = {}
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var terrain_id: String = map.terrain_at(cell)
			if terrain_id in ["ruin_streets", "seagrass"] and not warned.has(terrain_id) and Madness.source_at(Game.content, Game.core.state, WorldPos.at(below, cell)) != 15:
				warned[terrain_id] = RegionInfo.notes(WorldPos.at(below, cell), Game.content.get_terrain(terrain_id), null).any(func(note: RegionInfo.Note) -> bool:
					return note.symbol == "madness")
	assert_true(warned["ruin_streets"])
	assert_false(warned["seagrass"])
	var told: String = Hud.minds_text(GameEvent.make(GameEvent.MINDS_SLIPPED, {"pos": WorldPos.at(below, Vector2i(3, 4)).to_dict(), "rose": {"haunted": 2}, "turned": 1, "kept": true, "left": 0}))
	assert_eq(told, "Madness in your army at (3, 4): 2 units are now Haunted. 1 is Lost: it became a Deep One and serves you.")


func test_an_army_with_captives_wears_a_chain() -> void:
	var state: GameState = Game.core.state
	var deep: PlayerState = NpcFactions.seat_of(state, "deep_ones")
	var pack: ArmyState = state.armies_of(deep.id, true).filter(func(one: ArmyState) -> bool: return one.band != null)[0]
	assert_eq(RegionInfo.captives_of(pack), 0)
	assert_false(MapView._any_captives([pack]), "on its way it shows nothing")
	pack.band.captives["naga"] = 6
	assert_eq(RegionInfo.captives_of(pack), 6)
	assert_true(MapView._any_captives([pack]))
