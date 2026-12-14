class_name Pathfinder
extends RefCounted
## Finds where an army can go within its action points on one world, and the cheapest path there.
##
## Responsible for: movement costs and routes. Entering a tile costs its terrain's move_cost; impassable
## terrain cannot be entered. Blocked tiles (hostile armies) cannot be passed through, but one can be attacked
## as the last step from a neighbouring tile.
## Gates between worlds will join in as extra edges in Phase 2.

## The result of a search: every tile reachable within the budget, with its cost and the step before it.
class Reach:
	var world: int = 0
	var start: Vector2i = Vector2i.ZERO
	## Action points needed to reach each tile.
	var costs: Dictionary[Vector2i, int] = {}
	## For each reached tile, the tile it was entered from.
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	## Blocked tiles that can be attacked: the tile the attack is made from...
	var attack_from: Dictionary[Vector2i, Vector2i] = {}
	## ...and the total action points to get there and attack.
	var attack_costs: Dictionary[Vector2i, int] = {}

	func can_reach(cell: Vector2i) -> bool:
		return costs.has(cell) and cell != start

	func can_attack(cell: Vector2i) -> bool:
		return attack_from.has(cell)

	## Action points to reach (or attack) [param cell]; -1 when neither is possible.
	func cost_to(cell: Vector2i) -> int:
		if attack_costs.has(cell):
			return attack_costs[cell]
		return costs[cell] if costs.has(cell) else -1

	## Tiles from the first step to [param cell] (the start not included); empty when unreachable.
	## For an attack, the path ends with the attacked tile.
	func path_to(cell: Vector2i) -> Array[Vector2i]:
		var path: Array[Vector2i] = []
		if can_attack(cell):
			path = path_to(attack_from[cell])
			path.append(cell)
			return path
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
## [param blocked] tiles cannot be passed; those next to a reached tile become attack options.
## Ties are broken the same way every run.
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
	# Buckets are added only as costs are reached, so a huge budget (a whole-map search) stays cheap.
	var buckets: Array[Array] = [[start]]
	var cost: int = 0
	while cost < buckets.size():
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
				while buckets.size() <= next_cost:
					buckets.append([])
				buckets[next_cost].append(next)
		cost += 1
	_find_attacks(content, map, reach, directions, budget, blocked)
	return reach


static func _find_attacks(content: ContentDB, map: WorldMap, reach: Reach, directions: Array[Vector2i], budget: int,
		blocked: Dictionary[Vector2i, bool]) -> void:
	var targets: Array[Vector2i] = []
	targets.assign(blocked.keys())
	targets.sort()
	for target: Vector2i in targets:
		if not map.in_bounds(target):
			continue
		var terrain: TerrainDef = content.get_terrain(map.terrain_at(target))
		if terrain == null or not terrain.passable:
			continue
		for direction: Vector2i in directions:
			var from: Vector2i = target + direction
			if not reach.costs.has(from):
				continue
			var total: int = reach.costs[from] + terrain.move_cost
			if total <= budget and (not reach.attack_costs.has(target) or total < reach.attack_costs[target]):
				reach.attack_costs[target] = total
				reach.attack_from[target] = from
