class_name FrameBenchmark
extends Node
## Measures how long the world map takes to draw (main.gd --benchmark): several views (the whole map, normal
## zoom, close up), each still, with the mouse moving over tiles (the map redrawn every frame) and with the
## wind and the moving water turned off, to see what each costs. Vertical sync is off while it runs, so the
## numbers are what the machine can do, not the screen's refresh rate. Prints one line per case, then quits.
##
##   "$G" --path . -- --seed=7 --benchmark

## Frames left out at the start of a case (the view settles) and frames measured.
const WARM_UP: int = 20
const FRAMES: int = 150

var map_view: MapView
var camera: MapCamera
## The sky and light, switched off for one case to see their cost.
var world_light: WorldLight


func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var viewport: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	# Every world's art is made in the background after a game starts: measured once it is done.
	var began: int = Time.get_ticks_msec()
	var frames: int = 0
	var slowest: int = 0
	while not map_view.worlds_ready() and Time.get_ticks_msec() - began < 120000:
		var frame_began: int = Time.get_ticks_usec()
		await get_tree().process_frame
		slowest = maxi(slowest, Time.get_ticks_usec() - frame_began)
		frames += 1
	print("Every world drawn %.1f s after the start (%d frames, slowest %.1f ms)" % [(Time.get_ticks_msec() - began) / 1000.0,
		frames, slowest / 1000.0])
	var size: Vector2i = map_view.map_size_tiles()
	var centre: Vector2 = map_view.cell_center(Vector2i(floori(size.x * 0.5), floori(size.y * 0.5)))
	print("Frame benchmark, window %s, map %s tiles (fps; frame time ms: average / slowest; gpu ms; draw calls)" % [get_viewport().get_visible_rect().size, size])
	var fog_on: bool = map_view.fog.visible
	for view: Array in [["whole map", 0.4], ["normal zoom", 1.0], ["close up", 2.0]]:
		var zoom: float = view[1]
		camera.zoom_to(zoom)
		camera.focus(centre)
		for case: String in ["still", "mouse moving", "no wind", "no moving water", "no sky and light", "no fog of war"]:
			map_view.show_effects(case != "no wind", case != "no moving water")
			if world_light != null:
				world_light.set_shown(case != "no sky and light")
			if case == "no fog of war" and not fog_on:
				continue
			map_view.fog.visible = fog_on and case != "no fog of war"
			await _measure("%s, %s" % [view[0], case], case == "mouse moving")
	map_view.show_effects(true, true)
	map_view.fog.visible = fog_on
	if world_light != null:
		world_light.set_shown(true)
	get_tree().quit()


## The battle screen instead (main.gd --arena=... --benchmark): the arena battle playing at three zooms
## (the whole field, 16 px and 36 px a square).
func run_battle(replay: BattleReplay) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	print("Battle benchmark, window %s, %d units (fps; frame time ms: average / slowest; gpu ms; draw calls)" % [
		get_viewport().get_visible_rect().size, replay.unit_count()])
	var views: PackedStringArray = ["whole field", "16 px a square", "36 px a square"]
	var cells: PackedFloat32Array = [0.0, 16.0, 36.0]
	for index: int in views.size():
		replay.look_at_middle(cells[index])
		await _measure(views[index], false)
	get_tree().quit()


func _measure(label: String, hover: bool) -> void:
	var viewport: RID = get_viewport().get_viewport_rid()
	var times: PackedFloat64Array = PackedFloat64Array()
	var gpu: float = 0.0
	var calls: float = 0.0
	var last: int = 0
	for frame: int in WARM_UP + FRAMES:
		if hover and map_view != null:
			map_view.simulate_hover(Vector2i(frame % 7, frame % 5))
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		if frame >= WARM_UP:
			times.append((now - last) / 1000.0)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		last = now
	var total: float = 0.0
	var slowest: float = 0.0
	for time: float in times:
		total += time
		slowest = maxf(slowest, time)
	var average: float = total / times.size()
	print("  %-34s %6.0f fps  %6.2f / %6.2f ms  gpu %5.2f ms  %5.0f calls" % [label, 1000.0 / average, average, slowest, gpu / times.size(), calls / times.size()])
