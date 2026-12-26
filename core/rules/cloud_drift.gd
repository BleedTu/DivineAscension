class_name CloudDrift
extends RefCounted
## The drifting clouds of cloud worlds ([member WorldMap.drifts]), moved at the end of every month.
##
## Each cloud moves with its wind, one tile at a time, as many tiles a month as its world's drift_speed. A cloud that would leave the map bounces off its edge (the wind turns
## back from it), and now and then ([constant TURN_CHANCE] percent a month) a cloud's wind turns to a random way,
## so the clouds wander all over the sky. Armies standing on a drifting cloud (and not on lasting cloud) ride along. A cloud holds still for
## the month when it would carry an army onto a tile with someone else's army or site. Where clouds overlap
## lasting cloud, the lasting cloud stays: an army set down there stays when the drifting cloud moves on.


## Percent chance a month that a cloud's wind turns to a random way.
const TURN_CHANCE: int = 15


static func drift(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for world_index: int in state.worlds.size():
		var map: WorldMap = state.worlds[world_index]
		var def: WorldDef = content.get_world(map.def_id)
		if map.drifts.is_empty() or def == null or def.clouds == null:
			continue
		var carried: Array[int] = []
		var starts: Dictionary[int, WorldPos] = {}
		for _tile: int in def.clouds.speed:
			var riders: Array[Array] = _riders(state, map, def, world_index)
			var was: Array[Vector2i] = []
			for cloud: WorldMap.Drift in map.drifts:
				was.append_array(cloud.cells)
			for index: int in map.drifts.size():
				var cloud: WorldMap.Drift = map.drifts[index]
				var step: Vector2i = _next_step(map, cloud, state.rng)
				if step == Vector2i.ZERO or _blocked(state, world_index, riders[index], step):
					continue
				for i: int in cloud.cells.size():
					cloud.cells[i] += step
				for army_id: int in riders[index]:
					var army: ArmyState = state.armies[army_id]
					if not starts.has(army_id):
						starts[army_id] = army.pos.duplicate_pos()
						carried.append(army_id)
					army.pos = WorldPos.at(world_index, army.pos.cell + step)
			_repaint_moved(map, def, was)
		for army_id: int in carried:
			var army: ArmyState = state.armies[army_id]
			events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army_id, "from": starts[army_id].to_dict(),
				"to": army.pos.to_dict(), "path": [[army.pos.cell.x, army.pos.cell.y, world_index]]}))
		events.append(GameEvent.make(GameEvent.CLOUDS_DRIFTED, {"world": world_index, "carried": carried}))
	return events


## [method repaint] after the clouds moved off [param was] (every tile they covered before): only those tiles can
## have been drifting cloud, so the rest of the map is left unread.
static func _repaint_moved(map: WorldMap, def: WorldDef, was: Array[Vector2i]) -> void:
	var open: int = map.palette.find(def.clouds.open)
	var drifting: int = map.palette.find(def.clouds.drifting)
	# Which tiles have a cloud now (1).
	var now: PackedByteArray = PackedByteArray()
	now.resize(map.tiles.size())
	for cloud: WorldMap.Drift in map.drifts:
		for cell: Vector2i in cloud.cells:
			if map.in_bounds(cell):
				now[cell.y * map.width + cell.x] = 1
	# Most tiles have a cloud before and after: those stay as they are.
	for cell: Vector2i in was:
		if map.in_bounds(cell) and now[cell.y * map.width + cell.x] == 0 and map.tiles[cell.y * map.width + cell.x] == drifting:
			map.set_terrain(cell, def.clouds.open)
	for cloud: WorldMap.Drift in map.drifts:
		for cell: Vector2i in cloud.cells:
			if map.in_bounds(cell) and map.tiles[cell.y * map.width + cell.x] == open:
				map.set_terrain(cell, def.clouds.drifting)


## Sets every drifting cloud's tiles to drifting cloud and every other tile that was drifting cloud back to
## open sky; lasting cloud is never touched.
static func repaint(map: WorldMap, def: WorldDef) -> void:
	for y: int in map.height:
		for x: int in map.width:
			if map.terrain_at(Vector2i(x, y)) == def.clouds.drifting:
				map.set_terrain(Vector2i(x, y), def.clouds.open)
	for cloud: WorldMap.Drift in map.drifts:
		for cell: Vector2i in cloud.cells:
			if map.in_bounds(cell) and map.terrain_at(cell) == def.clouds.open:
				map.set_terrain(cell, def.clouds.drifting)


## The armies riding each cloud (by index in [member WorldMap.drifts]): on a tile of drifting cloud that the
## cloud covers; an army under two clouds rides the first.
static func _riders(state: GameState, map: WorldMap, def: WorldDef, world_index: int) -> Array[Array]:
	var riders: Array[Array] = []
	for _cloud: WorldMap.Drift in map.drifts:
		riders.append([])
	for army: ArmyState in state.armies_on(world_index):
		if map.terrain_at(army.pos.cell) != def.clouds.drifting:
			continue
		for index: int in map.drifts.size():
			if map.drifts[index].cells.has(army.pos.cell):
				riders[index].append(army.id)
				break
	return riders


## The cloud's move this month: its heading, now and then turned to a random way; bounced off the map's edge
## when it would leave the map (or, if bouncing does not fit either, any way that does). The cloud keeps the
## new heading. Zero when no way fits.
static func _next_step(map: WorldMap, cloud: WorldMap.Drift, rng: GameRng) -> Vector2i:
	if rng.range_int(1, 100) <= TURN_CHANCE:
		cloud.heading = CloudGenerator.headings()[rng.range_int(0, 7)]
	if _fits(map, cloud, cloud.heading):
		return cloud.heading
	var bounced: Vector2i = cloud.heading
	for cell: Vector2i in cloud.cells:
		var next: Vector2i = cell + cloud.heading
		if next.x < 0 or next.x >= map.width:
			bounced.x = -cloud.heading.x
		if next.y < 0 or next.y >= map.height:
			bounced.y = -cloud.heading.y
	if _fits(map, cloud, bounced):
		cloud.heading = bounced
		return bounced
	var ways: Array[Vector2i] = []
	for heading: Vector2i in CloudGenerator.headings():
		if _fits(map, cloud, heading):
			ways.append(heading)
	if ways.is_empty():
		return Vector2i.ZERO
	cloud.heading = ways[rng.range_int(0, ways.size() - 1)]
	return cloud.heading


static func _fits(map: WorldMap, cloud: WorldMap.Drift, step: Vector2i) -> bool:
	for cell: Vector2i in cloud.cells:
		if not map.in_bounds(cell + step):
			return false
	return true


## Whether moving [param riders] by [param step] would set one of them down with another player's army or
## on a site it does not hold.
static func _blocked(state: GameState, world_index: int, riders: Array, step: Vector2i) -> bool:
	for army_id: int in riders:
		var army: ArmyState = state.armies[army_id]
		var to: WorldPos = WorldPos.at(world_index, army.pos.cell + step)
		for other: ArmyState in state.armies_at(to):
			if other.owner != army.owner and not riders.has(other.id):
				return true
		var site: SiteState = state.site_at(to)
		if site != null and site.owner != army.owner:
			return true
	return false
