extends SceneTree
## Makes the burst of sparks of electric blows (assets/effects/spark_burst.png and .json): jagged rays from the middle that grow and fade.
##
##   "$G" --headless --path . -s res://tools/spark_art.gd

const SIDE: int = 96
const FRAMES: int = 10
const RAYS: int = 9


func _initialize() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var strip: Image = Image.create_empty(SIDE * FRAMES, SIDE, false, Image.FORMAT_RGBA8)
	for frame: int in FRAMES:
		var age: float = frame / float(FRAMES - 1)
		var glow: float = sin(PI * clampf(age * 0.9 + 0.12, 0.0, 1.0))
		var middle: Vector2 = Vector2(SIDE * frame + SIDE * 0.5, SIDE * 0.5)
		for ray: int in RAYS:
			var way: Vector2 = Vector2.from_angle(TAU * (ray + rng.randf() * 0.7) / RAYS)
			var reach: float = SIDE * (0.2 + 0.28 * minf(age * 2.2, 1.0)) * rng.randf_range(0.7, 1.0)
			var at: Vector2 = middle + way * reach * age * 0.6
			var steps: int = 5
			for step: int in steps:
				var next: Vector2 = middle + way * lerpf(reach * age * 0.6, reach, (step + 1) / float(steps)) + way.orthogonal() * rng.randf_range(-5.0, 5.0)
				_line(strip, at, next, frame, glow)
				at = next
	var base: String = ProjectSettings.globalize_path("res://assets/effects/spark_burst")
	strip.save_png(base + ".png")
	var delays: Array[float] = []
	for _frame: int in FRAMES:
		delays.append(0.04)
	var timing: FileAccess = FileAccess.open(base + ".json", FileAccess.WRITE)
	timing.store_string(JSON.stringify({"delays": delays, "squares": 2.4}, "\t") + "\n")
	timing.close()
	print("spark_burst: %d frames of %dx%d" % [FRAMES, SIDE, SIDE])
	quit()


## A bright line with a soft blue edge, kept inside its frame.
func _line(strip: Image, from: Vector2, to: Vector2, frame: int, glow: float) -> void:
	var count: int = maxi(ceili(from.distance_to(to) * 2.0), 1)
	for index: int in count + 1:
		var spot: Vector2 = from.lerp(to, index / float(count))
		for dy: int in range(-3, 4):
			for dx: int in range(-3, 4):
				var pixel: Vector2i = Vector2i(roundi(spot.x) + dx, roundi(spot.y) + dy)
				if pixel.x < SIDE * frame or pixel.x >= SIDE * (frame + 1) or pixel.y < 0 or pixel.y >= SIDE:
					continue
				var away: float = Vector2(dx, dy).length()
				var strength: float = glow * clampf(1.0 - away / 3.6, 0.0, 1.0)
				var color: Color = Color(0.92, 0.98, 1.0) if away < 1.1 else Color(0.35, 0.72, 1.0)
				var old: Color = strip.get_pixelv(pixel)
				if strength > old.a or (away < 1.1 and glow > 0.35):
					strip.set_pixelv(pixel, Color(color, maxf(strength, old.a)))
