class_name Guide
extends RefCounted
## The mind behind all groups that no player leads. It knows everything, but does not tell them: they have their own eyes ([Eyes]) and their
## memory. To a group that does not know where to go it whispers a rough area, now and then a wrong one ([method whisper]); of a strength
## nobody saw it gives a guess ([method guess]). Only what they should know it tells them plainly: their home, places they have raided, a
## large city, an order of their lord, and who took their camp.
##
## It also gives them their pace ([method tiles_of]): who knows little rests or strolls, who knows where to go marches. The numbers are in
## data/rules.json "minds" ([MindsDef]).

## Tiles a month for a group that marches: no limit but its movement.
const ALL: int = 1000
## It loses its way this month and goes somewhere.
const ASTRAY: int = -1
## Tiles looked at for one a whisper can name.
const TRIES: int = 12


## A tile near [param truth] ([member MindsDef.blur]) for a group at [param from]; now and then ([member MindsDef.wrong]) one as far away
## somewhere else. Only tiles whose terrain has a price in [param costs] count; [param truth] itself when there is no other.
static func whisper(content: ContentDB, state: GameState, from: WorldPos, truth: WorldPos, costs: Dictionary[String, int]) -> WorldPos:
	var map: WorldMap = state.worlds[truth.world]
	var blur: Vector2i = content.minds.blur
	var away: int = maxi(absi(truth.cell.x - from.cell.x), absi(truth.cell.y - from.cell.y))
	var wrong: bool = _chance(state, content.minds.wrong)
	for _try: int in TRIES:
		var cell: Vector2i = truth.cell
		if wrong:
			cell = from.cell + Vector2i(state.rng.range_int(-away, away), state.rng.range_int(-away, away))
		else:
			var off: int = state.rng.range_int(blur.x, blur.y)
			cell += Vector2i(state.rng.range_int(-off, off), state.rng.range_int(-off, off))
		if map.in_bounds(cell) and cell != from.cell and costs.has(map.terrain_at(cell)) and costs[map.terrain_at(cell)] > 0:
			return WorldPos.at(truth.world, cell)
	return truth.duplicate_pos()


## About how strong something is that nobody of theirs sees: [param truth], up to [member MindsDef.guess] percent off. The same all month for
## the same [param salt].
static func guess(content: ContentDB, state: GameState, truth: float, salt: Array) -> float:
	var off: int = content.minds.guess
	return truth * (100 + state.rng.derived(["guess", state.turn] + salt).range_int(-off, off)) / 100.0


## How many tiles a group that knows [param known] ([constant MindsDef.NOTHING] and so on) walks this month at most: 0 when it rests,
## [constant ALL] when it marches, [constant ASTRAY] when it loses its way. [param own]: paces of its kind, before the common ones.
static func tiles_of(content: ContentDB, state: GameState, known: String, own: Dictionary[String, MindsDef.Pace] = {}) -> int:
	var pace: MindsDef.Pace = own[known] if own.has(known) else content.minds.paces[known]
	var roll: int = state.rng.range_int(1, 100)
	if roll <= pace.rest:
		return 0
	if roll <= pace.rest + pace.little:
		return little(content, state)
	return ASTRAY if roll <= pace.rest + pace.little + pace.astray else ALL


## The tiles of a little walk.
static func little(content: ContentDB, state: GameState) -> int:
	return state.rng.range_int(content.minds.little.x, content.minds.little.y)


static func _chance(state: GameState, percent: int) -> bool:
	return percent > 0 and state.rng.range_int(1, 100) <= percent
