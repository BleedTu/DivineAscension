class_name Pathfinder
extends RefCounted
## Finds where an army can go within its action points on one world, and the cheapest path there.
##
## Responsible for: movement costs and routes. Entering a tile costs its terrain's move_cost; impassable
## terrain and blocked tiles (enemy armies) cannot be entered.
## Gates between worlds will join in as extra edges in Phase 2.

## The result of a search: every tile reachable within the budget, with its cost and the step before it.
class Reach:
	var world: int = 0
	var start: Vector2i = Vector2i.ZERO
	## Action points needed to reach each tile.
	var costs: Dictionary[Vector2i, int] = {}
	## For each reached tile, the tile it was entered from.
	var came_from: Dictionary[Vector2i, Vector2i] = {}

	func can_reach(cell: Vector2i) -> bool:
		return costs.has(cell) and cell != start

	func cost_to(cell: Vector2i) -> int:
		return costs[cell] if costs.has(cell) else -1

	## Tiles from the first step to [param cell] (the start not included); empty when unreachable.
	func path_to(cell: Vector2i) -> Array[Vector2i]:
		var path: Array[Vector2i] = []
		if not can_reach(cell):
			return path
		var step: Vector2i = cell
		while step != start:
			path.push_front(step)
			step = came_from[step]
		return path

const STRAIGHT: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAGONAL: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


## Every tile of [param world] reachable from [param start] for at most [param budget] action points.
## [param blocked] tiles cannot be entered. Ties are broken the same way every run.
static func reachable(content: ContentDB, map: WorldMap, world_index: int, start: Vector2i, budget: int,
		blocked: Dictionary[Vector2i, bool]) -> Reach:
	budget = maxi(budget, 0)
	var reach: Reach = Reach.new()
	reach.world = world_index
	reach.start = start
	reach.costs[start] = 0
	var directions: Array[Vector2i] = STRAIGHT.duplicate()
	if content.diagonal_movement:
		directions.append_array(DIAGONAL)
	# Costs are small whole numbers, so a list of buckets per cost is a fast, ordered priority queue.
	var buckets: Array[Array] = []
	buckets.resize(budget + 1)
	for i: int in budget + 1:
		buckets[i] = []
	buckets[0].append(start)
	for cost: int in budget + 1:
		var bucket: Array = buckets[cost]
		var index: int = 0
		while index < bucket.size():
			var cell: Vector2i = bucket[index]
			index += 1
			if reach.costs[cell] != cost:
				continue
			for direction: Vector2i in directions:
				var next: Vector2i = cell + direction
				if not map.in_bounds(next) or blocked.has(next):
					continue
				var terrain: TerrainDef = content.get_terrain(map.terrain_at(next))
				if terrain == null or not terrain.passable:
					continue
				var next_cost: int = cost + terrain.move_cost
				if next_cost > budget:
					continue
				if reach.costs.has(next) and reach.costs[next] <= next_cost:
					continue
				reach.costs[next] = next_cost
				reach.came_from[next] = cell
				buckets[next_cost].append(next)
	return reach
