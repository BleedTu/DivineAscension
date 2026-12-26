extends GutTest
## Sums over whole maps that world creation leans on: distances, masks, and work shared among cores.


func test_steps_to_are_those_of_the_nearest() -> void:
	var rng: GameRng = GameRng.from_seed(5)
	for size: Vector2i in [Vector2i(17, 11), Vector2i(1, 9), Vector2i(9, 1), Vector2i(24, 24)] as Array[Vector2i]:
		var from: PackedByteArray = PackedByteArray()
		from.resize(size.x * size.y)
		var spots: Array[Vector2i] = []
		for _spot: int in 4:
			var spot: Vector2i = Vector2i(rng.range_int(0, size.x - 1), rng.range_int(0, size.y - 1))
			spots.append(spot)
			from[spot.y * size.x + spot.x] = 1
		var steps: PackedInt32Array = WorldMap.steps_to(from, size.x)
		var wrong: int = 0
		for y: int in size.y:
			for x: int in size.x:
				var least: int = WorldMap.FAR
				for spot: Vector2i in spots:
					least = mini(least, maxi(absi(spot.x - x), absi(spot.y - y)))
				wrong += int(steps[y * size.x + x] != least)
		assert_eq(wrong, 0, "a map of %s" % size)


func test_with_nothing_to_go_to_everything_is_far() -> void:
	var from: PackedByteArray = PackedByteArray()
	from.resize(20)
	for steps: int in WorldMap.steps_to(from, 5):
		assert_eq(steps, WorldMap.FAR)


func test_a_mask_shows_the_tiles_of_some_terrains() -> void:
	var map: WorldMap = WorldMap.create("test", 3, 2, "plains")
	map.set_terrain(Vector2i(1, 0), "forest")
	map.set_terrain(Vector2i(2, 1), "hills")
	assert_eq(map.mask_of(map.flags_of(PackedStringArray(["forest", "hills", "swamp"]))), PackedByteArray([0, 1, 0, 0, 0, 1]))


func test_shared_work_covers_every_piece_once() -> void:
	for count: int in [0, 1, 3, 1000] as Array[int]:
		var parts: Array[PackedInt32Array] = []
		for _part: int in Crew.shares():
			parts.append(PackedInt32Array())
		Crew.share(count, func(part: int, first: int, last: int) -> void:
			var mine: PackedInt32Array = PackedInt32Array()
			for piece: int in range(first, last):
				mine.append(piece)
			parts[part] = mine)
		var all: PackedInt32Array = PackedInt32Array()
		for part: PackedInt32Array in parts:
			all.append_array(part)
		assert_eq(all, PackedInt32Array(range(count)))
