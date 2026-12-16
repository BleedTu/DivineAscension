class_name Battle
extends RefCounted
## Resolves a whole battle in one step on its own [Battlefield] and records everything that happened as a log.
##
## Responsible for: the combat rules. Side 0 attacks from the left, side 1 defends on the right. The field is
## built from the overworld tile (its terrain and its site's layout, see [Battle.Setting]).
## Each round:
## 1. Movement. The attacker's units move first, then the defender's. A unit with an enemy next to it, or a
##    ranged unit with an enemy within range, stays put; the others step toward the nearest enemy
##    ([member UnitDef.battle_move] squares). A unit whose best way forward is an obstacle stops to break it.
##    Fleeing units run for their own edge and leave the battle there.
## 2. Attacks, in a shuffled order. A unit strikes an adjacent enemy in melee; otherwise a ranged unit shoots
##    the nearest enemy in range (half damage beyond half range, harder to hit in cover); otherwise a blocked
##    unit hits the obstacle in its way. Obstacles are always hit.
## 3. Morale. A side that has lost [member ContentDB.rout_losses] of its units starts to flee.
## The battle ends when one side has nobody left fighting, or after [member ContentDB.max_rounds] rounds (the
## defender holds).
## Changes only the hit points of the units that fought. Removing the dead, scattering beaten armies and
## moving the winner is done by [ConquestRules] from the report.

const ATTACKER: int = 0
const DEFENDER: int = 1

## One unit in the battle.
class Fighter:
	var unit: UnitState
	var def: UnitDef
	var army_id: int = 0
	var side: int = 0
	var hp: int = 0
	## Its top-left square; a large being covers [member size] x [member size] squares from here.
	var cell: Vector2i = Vector2i.ZERO
	var size: int = 1
	var dead: bool = false
	var routed: bool = false
	## Ran off the field while fleeing.
	var fled: bool = false
	## The obstacle this unit stopped at this round, to break in the attack phase.
	var blocked_by: Battlefield.Obstacle = null

	func active() -> bool:
		return not dead and not routed

	func on_field() -> bool:
		return not dead and not fled

	## Every square it covers, standing with its top-left square on [param anchor].
	func cells_at(anchor: Vector2i) -> Array[Vector2i]:
		var found: Array[Vector2i] = []
		for dy: int in size:
			for dx: int in size:
				found.append(anchor + Vector2i(dx, dy))
		return found

	func cells() -> Array[Vector2i]:
		return cells_at(cell)

## Where a battle is fought: the overworld tile's terrain and its site's battle layout.
class Setting:
	var terrain_id: String = "plains"
	var layout_id: String = ""

	static func of(terrain: String, layout: String = "") -> Setting:
		var setting: Setting = Setting.new()
		setting.terrain_id = terrain
		setting.layout_id = layout
		return setting

	## The setting of a battle at [param pos]: the tile's terrain and the layout of the site there, if any.
	static func at(content: ContentDB, state: GameState, pos: WorldPos) -> Setting:
		var setting: Setting = Setting.new()
		setting.terrain_id = state.worlds[pos.world].terrain_at(pos.cell)
		var site: SiteState = state.site_at(pos)
		var site_def: SiteDef = content.get_site(site.def_id) if site != null else null
		setting.layout_id = site_def.battle_layout if site_def != null else ""
		return setting

## The outcome and the full log, for the rules and for the replay.
class Report:
	## [constant ATTACKER] or [constant DEFENDER].
	var winner: int = DEFENDER
	var rounds: int = 0
	## Owner id of each side.
	var owners: Array[int] = [0, 0]
	## The field at the start: width, height, terrain, layout, wall_x, objects [{oid, def, x, y, hp}].
	var field: Dictionary = {}
	## Every unit at the start: uid, def, side, army, rank, hp, max_hp, x, y (top-left square), size.
	var units: Array[Dictionary] = []
	## In order, each with its round and kind:
	## move {unit, x, y} · strike {actor, target, weapon, ranged, hit, damage, killed} ·
	## break {actor, object, damage, destroyed} · rout {unit} · flee {unit} (left the field).
	var actions: Array[Dictionary] = []
	var dead: Array[int] = []
	## Survivors who fled (on or off the field).
	var routed: Array[int] = []

	func to_dict() -> Dictionary:
		return {"winner": winner, "rounds": rounds, "owners": owners.duplicate(), "field": field.duplicate(true),
			"units": units.duplicate(true), "actions": actions.duplicate(true), "dead": dead.duplicate(),
			"routed": routed.duplicate()}


## How [param attackers] and [param defenders] (either may be empty) stand on the battlefield of [param setting]
## before a fight: a [Report] with the field and the units only (no actions), for showing an army's troops.
## Use its own [param rng] (not the game's), so looking changes nothing.
static func muster(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState],
		setting: Setting = null) -> Report:
	var report: Report = Report.new()
	report.owners = [attackers[0].owner if not attackers.is_empty() else GameState.NOBODY,
		defenders[0].owner if not defenders.is_empty() else GameState.NOBODY]
	report.winner = ATTACKER
	_line_up(content, rng, attackers, defenders, setting if setting != null else Setting.new(), report)
	return report


static func fight(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState],
		setting: Setting = null) -> Report:
	var where: Setting = setting if setting != null else Setting.new()
	var report: Report = Report.new()
	report.owners = [attackers[0].owner, defenders[0].owner]
	var lineup: Lineup = _line_up(content, rng, attackers, defenders, where, report)
	var field: Battlefield = lineup.field
	var fighters: Array[Fighter] = lineup.fighters
	var occupancy: Dictionary[Vector2i, Fighter] = lineup.occupancy
	var start_counts: Array[int] = [_count(fighters, ATTACKER), _count(fighters, DEFENDER)]
	for round_number: int in range(1, content.max_rounds + 1):
		if _count(fighters, ATTACKER) == 0 or _count(fighters, DEFENDER) == 0:
			break
		report.rounds = round_number
		for side: int in 2:
			_move_side(side, field, fighters, occupancy, rng, round_number, report)
		_attack_phase(content, field, fighters, occupancy, rng, round_number, report)
		_check_morale(content, fighters, start_counts, rng, round_number, report)
	var attackers_left: int = _count(fighters, ATTACKER)
	report.winner = ATTACKER if attackers_left > 0 and _count(fighters, DEFENDER) == 0 else DEFENDER
	for fighter: Fighter in fighters:
		if fighter.dead:
			report.dead.append(fighter.unit.id)
		elif fighter.routed:
			report.routed.append(fighter.unit.id)
	return report


## Chance that an attack lands: 50% at equal skill, 5 points per point of difference, between 10% and 95%.
static func hit_chance(attack: int, defense: int) -> float:
	return clampf(0.5 + 0.05 * (attack - defense), 0.1, 0.95)


static func _move_side(side: int, field: Battlefield, fighters: Array[Fighter], occupancy: Dictionary[Vector2i, Fighter],
		rng: GameRng, round_number: int, report: Report) -> void:
	var targets: Array[Vector2i] = []
	var occupied: Dictionary[Vector2i, bool] = {}
	for fighter: Fighter in fighters:
		if fighter.on_field():
			for cell: Vector2i in fighter.cells():
				occupied[cell] = true
				if fighter.side != side and fighter.active():
					targets.append(cell)
	var dist: PackedInt32Array = field.distances(targets, side, occupied)
	for fighter: Fighter in _shuffled(fighters, rng, side):
		fighter.blocked_by = null
		var from: Vector2i = fighter.cell
		if fighter.routed:
			_flee(fighter, field, occupancy, round_number, report)
		elif _holds_position(fighter, fighters, occupancy):
			continue
		else:
			for _step: int in fighter.def.battle_move:
				if not _step_toward_enemy(fighter, field, dist, occupancy) or _adjacent_enemies(fighter, occupancy).size() > 0:
					break
		if fighter.on_field() and fighter.cell != from:
			report.actions.append({"round": round_number, "kind": "move", "unit": fighter.unit.id, "x": fighter.cell.x, "y": fighter.cell.y})


## A unit stays where it is when it can already fight: an enemy next to it, or one within its ranged reach.
static func _holds_position(fighter: Fighter, fighters: Array[Fighter], occupancy: Dictionary[Vector2i, Fighter]) -> bool:
	if not _adjacent_enemies(fighter, occupancy).is_empty():
		return true
	var ranged: UnitDef.Weapon = fighter.def.ranged_weapon()
	return ranged != null and not _nearest_in_reach(fighter, fighters, ranged.reach).is_empty()


## Steps to the neighbouring position closest to an enemy (for a large being, the one that brings its nearest
## square closest). Stops (and remembers the obstacle) when the best way forward is through an obstacle.
## Returns whether the unit moved.
static func _step_toward_enemy(fighter: Fighter, field: Battlefield, dist: PackedInt32Array,
		occupancy: Dictionary[Vector2i, Fighter]) -> bool:
	var here: int = _footprint_distance(fighter, fighter.cell, field, dist)
	var options: Array[Vector2i] = []
	var scores: Dictionary[Vector2i, int] = {}
	for step: Vector2i in Battlefield.NEIGHBOURS:
		var next: Vector2i = fighter.cell + step
		var score: int = _footprint_distance(fighter, next, field, dist)
		if score < Battlefield.BLOCKED:
			options.append(next)
			scores[next] = score
	options.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return scores[a] < scores[b])
	for next: Vector2i in options:
		var blocked: bool = false
		var breakable: Battlefield.Obstacle = null
		for cell: Vector2i in fighter.cells_at(next):
			var obstacle: Battlefield.Obstacle = field.obstacle_at(cell)
			if obstacle == null:
				continue
			if Battlefield.can_break(obstacle, fighter.side):
				breakable = obstacle if breakable == null else breakable
			else:
				blocked = true
		if blocked:
			continue
		if breakable != null:
			fighter.blocked_by = breakable
			return false
		if not _free_for(fighter, next, occupancy) or scores[next] >= here:
			continue
		_place(fighter, next, occupancy)
		return true
	return false


## The distance to the nearest enemy from the closest square [param fighter] would cover with its top-left
## square on [param anchor]; [constant Battlefield.BLOCKED] when it would not fit on the field.
static func _footprint_distance(fighter: Fighter, anchor: Vector2i, field: Battlefield, dist: PackedInt32Array) -> int:
	var best: int = Battlefield.BLOCKED
	for cell: Vector2i in fighter.cells_at(anchor):
		if not field.in_bounds(cell):
			return Battlefield.BLOCKED
		best = mini(best, dist[cell.y * field.width + cell.x])
	return best


## Whether no other unit stands on any square [param fighter] would cover at [param anchor].
static func _free_for(fighter: Fighter, anchor: Vector2i, occupancy: Dictionary[Vector2i, Fighter]) -> bool:
	for cell: Vector2i in fighter.cells_at(anchor):
		if occupancy.has(cell) and occupancy[cell] != fighter:
			return false
	return true


## A fleeing unit runs toward its own edge and leaves the field when it gets there.
static func _flee(fighter: Fighter, field: Battlefield, occupancy: Dictionary[Vector2i, Fighter], round_number: int,
		report: Report) -> void:
	var direction: int = -1 if fighter.side == ATTACKER else 1
	for _step: int in fighter.def.battle_move:
		var edge: int = fighter.cell.x + (direction if direction < 0 else fighter.size - 1 + direction)
		if field.escaped(edge, fighter.side):
			_vacate(fighter, occupancy)
			fighter.fled = true
			report.actions.append({"round": round_number, "kind": "flee", "unit": fighter.unit.id})
			return
		for dy: int in [0, -1, 1]:
			var next: Vector2i = fighter.cell + Vector2i(direction, dy)
			if _fits(fighter, next, field, occupancy):
				_place(fighter, next, occupancy)
				break


## Whether [param fighter] could stand at [param anchor]: on the field, clear of obstacles and other units.
static func _fits(fighter: Fighter, anchor: Vector2i, field: Battlefield, occupancy: Dictionary[Vector2i, Fighter]) -> bool:
	for cell: Vector2i in fighter.cells_at(anchor):
		if not field.in_bounds(cell) or field.obstacle_at(cell) != null:
			return false
	return _free_for(fighter, anchor, occupancy)


static func _attack_phase(content: ContentDB, field: Battlefield, fighters: Array[Fighter],
		occupancy: Dictionary[Vector2i, Fighter], rng: GameRng, round_number: int, report: Report) -> void:
	for fighter: Fighter in _shuffled(fighters, rng, -1):
		if not fighter.active():
			continue
		if _count(fighters, 1 - fighter.side) == 0:
			return
		var adjacent: Array[Fighter] = _adjacent_enemies(fighter, occupancy)
		var ranged: UnitDef.Weapon = fighter.def.ranged_weapon()
		if not adjacent.is_empty():
			var target: Fighter = adjacent[rng.range_int(0, adjacent.size() - 1)]
			_strike(content, field, fighter, target, fighter.def.melee_weapon(), occupancy, rng, round_number, report)
		elif ranged != null:
			var in_reach: Array[Fighter] = _nearest_in_reach(fighter, fighters, ranged.reach)
			if not in_reach.is_empty():
				var target: Fighter = in_reach[rng.range_int(0, in_reach.size() - 1)]
				_strike(content, field, fighter, target, ranged, occupancy, rng, round_number, report)
			elif fighter.blocked_by != null:
				_break(field, fighter, rng, round_number, report)
		elif fighter.blocked_by != null:
			_break(field, fighter, rng, round_number, report)


static func _strike(content: ContentDB, field: Battlefield, fighter: Fighter, target: Fighter, weapon: UnitDef.Weapon,
		occupancy: Dictionary[Vector2i, Fighter], rng: GameRng, round_number: int, report: Report) -> void:
	if weapon == null:
		return
	var chance: float = hit_chance(fighter.def.attack, target.def.defense)
	# Large beings are too big to hide behind cover.
	if weapon.ranged and target.size == 1 and field.has_cover(target.cell, fighter.cell):
		chance = maxf(chance - content.cover_penalty, 0.05)
	var hit: bool = rng.unit_float() < chance
	var damage: int = 0
	if hit:
		damage = rng.range_int(weapon.damage_min, weapon.damage_max)
		if weapon.ranged and _gap(fighter, target) * 2 > weapon.reach:
			damage = floori(damage / 2.0)
		if not weapon.ranged:
			damage += fighter.def.strength
		damage = maxi(damage - rng.range_int(0, target.def.armor), 0)
		target.hp -= damage
		if target.def.immortal:
			target.hp = maxi(target.hp, 1)
		target.unit.hp = maxi(target.hp, 0)
		if target.hp <= 0:
			target.dead = true
			_vacate(target, occupancy)
	report.actions.append({"round": round_number, "kind": "strike", "actor": fighter.unit.id, "target": target.unit.id,
		"weapon": weapon.name, "ranged": weapon.ranged, "hit": hit, "damage": damage, "killed": target.dead})


## Hits the obstacle in the unit's way. Obstacles never dodge; armour still softens the blow.
static func _break(field: Battlefield, fighter: Fighter, rng: GameRng, round_number: int, report: Report) -> void:
	var obstacle: Battlefield.Obstacle = fighter.blocked_by
	if field.obstacle_at(obstacle.cell) != obstacle:
		return
	var weapon: UnitDef.Weapon = fighter.def.melee_weapon()
	var damage: int = rng.range_int(weapon.damage_min, weapon.damage_max) + fighter.def.strength
	damage = maxi(damage - rng.range_int(0, obstacle.def.armor), 0)
	obstacle.hp -= damage
	var destroyed: bool = obstacle.hp <= 0
	if destroyed:
		field.obstacles.erase(obstacle.cell)
	report.actions.append({"round": round_number, "kind": "break", "actor": fighter.unit.id, "object": obstacle.id,
		"damage": damage, "destroyed": destroyed})


static func _check_morale(content: ContentDB, fighters: Array[Fighter], start_counts: Array[int], rng: GameRng,
		round_number: int, report: Report) -> void:
	for side: int in 2:
		var lost: float = 1.0 - float(_count(fighters, side)) / float(maxi(start_counts[side], 1))
		if lost < content.rout_losses:
			continue
		for fighter: Fighter in fighters:
			if fighter.side != side or not fighter.active() or fighter.def.morale >= UnitDef.FEARLESS:
				continue
			if rng.range_int(1, 20) > fighter.def.morale + 6:
				fighter.routed = true
				report.actions.append({"round": round_number, "kind": "rout", "unit": fighter.unit.id})


## Fighting enemies touching any square [param fighter] covers (each once, in the order found).
static func _adjacent_enemies(fighter: Fighter, occupancy: Dictionary[Vector2i, Fighter]) -> Array[Fighter]:
	var found: Array[Fighter] = []
	for own: Vector2i in fighter.cells():
		for step: Vector2i in Battlefield.NEIGHBOURS:
			var cell: Vector2i = own + step
			if not occupancy.has(cell):
				continue
			var other: Fighter = occupancy[cell]
			if other != fighter and other.side != fighter.side and other.active() and not found.has(other):
				found.append(other)
	return found


## The nearest fighting enemies within [param reach] squares (all those at the same nearest distance).
static func _nearest_in_reach(fighter: Fighter, fighters: Array[Fighter], reach: int) -> Array[Fighter]:
	var found: Array[Fighter] = []
	var best: int = reach + 1
	for other: Fighter in fighters:
		if other.side == fighter.side or not other.active():
			continue
		var distance: int = _gap(fighter, other)
		if distance < best:
			best = distance
			found.clear()
		if distance == best:
			found.append(other)
	return found


## Steps between the nearest squares of two units, diagonal steps counting as one (1 = touching).
static func _gap(a: Fighter, b: Fighter) -> int:
	var gap_x: int = maxi(maxi(b.cell.x - (a.cell.x + a.size - 1), a.cell.x - (b.cell.x + b.size - 1)), 0)
	var gap_y: int = maxi(maxi(b.cell.y - (a.cell.y + a.size - 1), a.cell.y - (b.cell.y + b.size - 1)), 0)
	return maxi(gap_x, gap_y)


static func _place(fighter: Fighter, anchor: Vector2i, occupancy: Dictionary[Vector2i, Fighter]) -> void:
	_vacate(fighter, occupancy)
	fighter.cell = anchor
	for cell: Vector2i in fighter.cells():
		occupancy[cell] = fighter


## Takes [param fighter] off every square it covered.
static func _vacate(fighter: Fighter, occupancy: Dictionary[Vector2i, Fighter]) -> void:
	for cell: Vector2i in fighter.cells():
		if occupancy.has(cell) and occupancy[cell] == fighter:
			occupancy.erase(cell)


## Fighters still fighting on [param side].
static func _count(fighters: Array[Fighter], side: int) -> int:
	var total: int = 0
	for fighter: Fighter in fighters:
		if fighter.side == side and fighter.active():
			total += 1
	return total


## Fighters on the field (of [param side], or both sides for -1) in a random order (Fisher-Yates with the
## game's generator, so it is repeatable).
static func _shuffled(fighters: Array[Fighter], rng: GameRng, side: int) -> Array[Fighter]:
	var order: Array[Fighter] = []
	for fighter: Fighter in fighters:
		if fighter.on_field() and (side < 0 or fighter.side == side):
			order.append(fighter)
	for i: int in range(order.size() - 1, 0, -1):
		var j: int = rng.range_int(0, i)
		var swap: Fighter = order[i]
		order[i] = order[j]
		order[j] = swap
	return order


static func _typed_ranks(source: Dictionary) -> Dictionary[String, PackedInt32Array]:
	var typed: Dictionary[String, PackedInt32Array] = {}
	for key: Variant in source.keys():
		var ids: PackedInt32Array = source[key]
		typed[str(key)] = ids
	return typed


## The field and the fighters standing on it, before the first round.
class Lineup:
	var field: Battlefield
	var fighters: Array[Fighter] = []
	var occupancy: Dictionary[Vector2i, Fighter] = {}


## Builds the field, deploys both sides and records the field and the units in [param report].
static func _line_up(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState],
		where: Setting, report: Report) -> Lineup:
	var fighters: Array[Fighter] = []
	var ranks: Array[Dictionary] = [{}, {}]
	var sizes: Dictionary[int, int] = {}
	for side: int in 2:
		for army: ArmyState in (attackers if side == ATTACKER else defenders):
			for unit: UnitState in army.units:
				var fighter: Fighter = Fighter.new()
				fighter.unit = unit
				fighter.def = Items.fighting_def(content, army, unit)
				fighter.army_id = army.id
				fighter.side = side
				fighter.hp = unit.hp
				fighter.size = clampi(fighter.def.size, 1, UnitDef.MAX_SIZE)
				if fighter.size > 1:
					sizes[unit.id] = fighter.size
				fighters.append(fighter)
				var side_ranks: Dictionary = ranks[side]
				if not side_ranks.has(fighter.def.rank):
					side_ranks[fighter.def.rank] = PackedInt32Array()
				var ids: PackedInt32Array = side_ranks[fighter.def.rank]
				ids.append(unit.id)
				side_ranks[fighter.def.rank] = ids
	var field: Battlefield = Battlefield.build(content, rng, where.terrain_id, where.layout_id,
		_typed_ranks(ranks[ATTACKER]), _typed_ranks(ranks[DEFENDER]), sizes)
	var occupancy: Dictionary[Vector2i, Fighter] = {}
	for fighter: Fighter in fighters:
		fighter.cell = field.deployment[fighter.unit.id]
		for cell: Vector2i in fighter.cells():
			occupancy[cell] = fighter
		report.units.append({"uid": fighter.unit.id, "def": fighter.unit.def_id, "side": fighter.side,
			"army": fighter.army_id, "rank": fighter.def.rank, "hp": fighter.hp, "max_hp": fighter.def.hp,
			"x": fighter.cell.x, "y": fighter.cell.y, "size": fighter.size})
	report.field = field.to_dict()
	var lineup: Lineup = Lineup.new()
	lineup.field = field
	lineup.fighters = fighters
	lineup.occupancy = occupancy
	return lineup
