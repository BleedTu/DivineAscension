extends GutTest
## Sky and light: every world has its look from data/worlds.json, glows land where glowing terrain and lit
## sites are, and night falls and lifts while the default stays day.


func test_every_world_has_a_sky_and_a_light_of_its_own() -> void:
	var content: ContentDB = TestFixtures.content()
	var skies: Dictionary[Color, bool] = {}
	for world_id: String in content.world_order:
		var look: WorldLook = content.get_world(world_id).look
		skies[look.sky_top] = true
		assert_between(look.cloud_amount, 0.0, 1.0, world_id)
		assert_gt(look.light.brightness, 0.0, world_id)
	assert_eq(skies.size(), content.world_order.size(), "each world its own sky")
	assert_gt(content.get_world("underworld").look.light.glow, content.get_world("mortal_realm").look.light.glow,
		"glows count for more where it is dark")


func test_a_look_reads_its_fields_and_falls_back_to_moonlight_at_night() -> void:
	var look: WorldLook = WorldLook.from_dict({"sky": {"top": "#102030", "cloud_amount": 3.0},
		"light": {"tint": "#ff0000", "brightness": 0.5, "glow": 0.4}})
	assert_eq(look.sky_top, Color("#102030"))
	assert_eq(look.cloud_amount, 1.0, "clamped")
	assert_eq(look.light.tint, Color("#ff0000"))
	assert_eq(look.light.brightness, 0.5)
	assert_eq(look.light.saturation, 1.0, "unset fields stay unchanged")
	assert_null(look.night)
	assert_almost_eq(look.night_light().brightness, WorldLook.moonlight().brightness, 0.001)
	var own: WorldLook = WorldLook.from_dict({"night": {"brightness": 0.3}})
	assert_eq(own.night_light().brightness, 0.3)
	assert_eq(own.night_light().tint, WorldLook.moonlight().tint, "a world's night starts from moonlight")


func test_glows_land_on_lit_sites_and_glowing_terrain() -> void:
	var core: GameCore = TestFixtures.arena(["ppppp", "ppppp", "ppppp"])
	var content: ContentDB = core.content
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(1, 1))
	var dark: Image = LightMap.of(content, core.state, 0)
	assert_eq(dark.get_size(), Vector2i(5, 3) * LightMap.DETAIL)
	var at_town: Color = dark.get_pixel(town.pos.cell.x * LightMap.DETAIL + 2, town.pos.cell.y * LightMap.DETAIL + 2)
	assert_gt(at_town.r, 0.3, "a town is lit")
	assert_gt(at_town.r, at_town.b, "in warm light")
	assert_almost_eq(dark.get_pixel(19, 1).r, 0.0, 0.001, "far from it, dark")
	core.state.worlds[0].set_terrain(Vector2i(4, 2), "lava")
	var lava: Image = LightMap.of(content, core.state, 0)
	assert_gt(lava.get_pixel(4 * LightMap.DETAIL + 2, 2 * LightMap.DETAIL + 2).r, 0.3, "lava glows")


func test_night_falls_and_lifts_and_the_default_is_day() -> void:
	var view: MapView = MapView.new()
	add_child_autofree(view)
	var light: WorldLight = WorldLight.new()
	light.map_view = view
	add_child_autofree(light)
	Game.start_new_game(Game.default_setup(4242, "", 128))
	assert_false(light.is_night())
	light.set_night(true, true)
	assert_true(light.is_night())
	light.set_night(false)
	assert_false(light.is_night())
	light.set_shown(false)
	assert_false(light.is_shown())
