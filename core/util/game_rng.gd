class_name GameRng
extends RefCounted
## The game's only source of randomness: a seeded generator whose position is part of the saved state.
##
## Responsible for: making every random roll repeatable. The same seed and the same commands always give the
## same game, which is what saves, replays and multiplayer rely on.
## Must never: be replaced by randi()/randf() anywhere in core/. Those use a global generator nobody saves.

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func from_seed(game_seed: int) -> GameRng:
	var rng: GameRng = GameRng.new()
	rng._rng.seed = game_seed
	return rng


## A separate generator seeded from this game's seed and [param salt], for rolls that must not move the game's
## own position (the same salt always gives the same numbers).
func derived(salt: Array) -> GameRng:
	return GameRng.from_seed(hash([_rng.seed] + salt))


## A whole number from [param from] to [param to], both included.
func range_int(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


## Puts [param list] in a random order (Fisher-Yates, one [method range_int] for every place but the first).
func shuffle(list: Array) -> void:
	for index: int in range(list.size() - 1, 0, -1):
		var other: int = _rng.randi_range(0, index)
		var swap: Variant = list[index]
		list[index] = list[other]
		list[other] = swap


## A number from 0.0 up to (not including) 1.0.
func unit_float() -> float:
	return _rng.randf()


## A fresh 32-bit value, for seeding sub-generators such as map noise.
func next_seed() -> int:
	return _rng.randi()


## The generator's position. Stored as text: JSON numbers are doubles and would lose 64-bit precision.
func to_dict() -> Dictionary:
	return {"seed": str(_rng.seed), "state": str(_rng.state)}


static func from_dict(data: Dictionary) -> GameRng:
	var rng: GameRng = GameRng.new()
	rng._rng.seed = DictRead.get_string(data, "seed", "0").to_int()
	rng._rng.state = DictRead.get_string(data, "state", "0").to_int()
	return rng
