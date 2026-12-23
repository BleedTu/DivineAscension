extends GutTest
## What keeps the game light: the quick start ([code]game/quick_start.gd[/code]), the frame limit ([FrameLimit]) and the faded
## forest edges made together ([DecorLayer]).


func test_the_quick_start_answers_before_the_disk_is_asked() -> void:
	assert_eq(ResourceLoader.get_resource_uid("res://game/game.gd") != -1, true, "scripts are still found")
	assert_not_null(load("res://game/ui/hud_layout.gd"))
	var names: Array[String] = []
	for property: Dictionary in ProjectSettings.get_property_list():
		var named: String = property["name"]
		if named.begins_with("autoload/"):
			names.append(named)
	assert_eq(names[0], "autoload/QuickStart", "before anything that uses our classes")
	var kind: ResourceFormatLoader = QuickStart._loader
	assert_eq([kind._get_resource_type("res://a.gd"), kind._get_resource_type("res://a.png")], ["GDScript", ""])


func test_full_speed_only_while_something_moves() -> void:
	assert_eq(FrameLimit.limit_for(false, true), 0)
	assert_eq(FrameLimit.limit_for(false, false), FrameLimit.CALM)
	assert_eq(FrameLimit.limit_for(true, true), FrameLimit.AWAY, "another program is in front")


func test_forest_edges_fade_where_they_should() -> void:
	var strip: Image = Image.create_empty(512, 256, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.2, 0.5, 0.1, 1.0))
	var batch: DecorLayer.Batch = DecorLayer.Batch.new()
	batch.edges = DecorLayer.Edge.LEFT
	batch.keys = PackedStringArray(["a", "b"])
	batch.strips = [strip, strip]
	batch.pieces = PackedInt32Array([0, 1])
	DecorLayer._fade_batch(batch)
	assert_eq(batch.made.size(), 2)
	for picture: Image in batch.made:
		assert_eq(picture.get_size(), Vector2i(256, 256))
		assert_eq(picture.get_pixel(0, 128).a, 0.0, "gone at the edge")
		assert_between(picture.get_pixel(20, 128).a, 0.05, 0.95, "half there")
		assert_eq(picture.get_pixel(128, 128).a, 1.0, "whole inside")
		assert_eq(picture.get_pixel(255, 128).a, 1.0, "only the one side")
	assert_eq(strip.get_pixel(0, 128).a, 1.0, "the strip itself stays")
