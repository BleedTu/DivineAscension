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
	var cell: Vector2i = Vector2i.ZERO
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
	## Every unit at the start: uid, def, side, army, rank, hp, max_hp, x, y.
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


static func fight(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState],
		setting: Setting = null) -> Report:
	var where: Setting = setting if setting != null else Setting.new()
	var report: Report = Report.new()
	report.owners = [attackers[0].owner, defenders[0].owner]
	var fighters: Array[Fighter] = []
	var ranks: Array[Dictionary] = [{}, {}]
	for side: int in 2:
		for army: ArmyState in (attackers if side == ATTACKER else defenders):
			for unit: UnitState in army.units:
				var fighter: Fighter = Fighter.new()
				fighter.unit = unit
				fighter.def = Items.fighting_def(content, army, unit)
				fighter.army_id = army.id
				fighter.side = side
				fighter.hp = unit.hp
				fighters.append(fighter)
				var side_ranks: Dictionary = ranks[side]
				if not side_ranks.has(fighter.def.rank):
					side_ranks[fighter.def.rank] = PackedInt32Array()
				var ids: PackedInt32Array = side_ranks[fighter.def.rank]
				ids.append(unit.id)
				side_ranks[fighter.def.rank] = ids
	var field: Battlefield = Battlefield.build(content, rng, where.terrain_id, where.layout_id,
		_typed_ranks(ranks[ATTACKER]), _typed_ranks(ranks[DEFENDER]))
	var occupancy: Dictionary[Vector2i, Fighter] = {}
	for fighter: Fighter in fighters:
		fighter.cell = field.deployment[fighter.unit.id]
		occupancy[fighter.cell] = fighter
		report.units.append({"uid": fighter.unit.id, "def": fighter.unit.def_id, "side": fighter.side,
			"army": fighter.army_id, "rank": fighter.def.rank, "hp": fighter.hp, "max_hp": fighter.def.hp,
			"x": fighter.cell.x, "y": fighter.cell.y})
	report.field = field.to_dict()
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
			occupied[fighter.cell] = true
			if fighter.side != side and fighter.active():
				targets.append(fighter.cell)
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


## Steps to the neighbouring square closest to an enemy. Stops (and remembers the obstacle) when the best way
## forward is through an obstacle. Returns whether the unit moved.
static func _step_toward_enemy(fighter: Fighter, field: Battlefield, dist: PackedInt32Array,
		occupancy: Dictionary[Vector2i, Fighter]) -> bool:
	var here: int = dist[fighter.cell.y * field.width + fighter.cell.x]
	var options: Array[Vector2i] = []
	for step: Vector2i in Battlefield.NEIGHBOURS:
		var next: Vector2i = fighter.cell + step
		if field.in_bounds(next) and dist[next.y * field.width + next.x] < Battlefield.BLOCKED:
			options.append(next)
	options.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return dist[a.y * field.width + a.x] < dist[b.y * field.width + b.x])
	for next: Vector2i in options:
		var obstacle: Battlefield.Obstacle = field.obstacle_at(next)
		if obstacle != null:
			if Battlefield.can_break(obstacle, fighter.side):
				fighter.blocked_by = obstacle
				return false
			continue
		if occupancy.has(next) or dist[next.y * field.width + next.x] >= here:
			continue
		_place(fighter, next, occupancy)
		return true
	return false


## A fleeing unit runs toward its own edge and leaves the field when it gets there.
static func _flee(fighter: Fighter, field: Battlefield, occupancy: Dictionary[Vector2i, Fighter], round_number: int,
		report: Report) -> void:
	var direction: int = -1 if fighter.side == ATTACKER else 1
	for _step: int in fighter.def.battle_move:
		if fighter.cell.x + direction < 0 or fighter.cell.x + direction >= field.width:
			occupancy.erase(fighter.cell)
			fighter.fled = true
			report.actions.append({"round": round_number, "kind": "flee", "unit": fighter.unit.id})
			return
		for dy: int in [0, -1, 1]:
			var next: Vector2i = fighter.cell + Vector2i(direction, dy)
			if field.in_bounds(next) and field.obstacle_at(next) == null and not occupancy.has(next):
				_place(fighter, next, occupancy)
				break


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
	if weapon.ranged and field.has_cover(target.cell, fighter.cell):
		chance = maxf(chance - content.cover_penalty, 0.05)
	var hit: bool = rng.unit_float() < chance
	var damage: int = 0
	if hit:
		damage = rng.range_int(weapon.damage_min, weapon.damage_max)
		if weapon.ranged and _distance(fighter.cell, target.cell) * 2 > weapon.reach:
			damage = floori(damage / 2.0)
		if not weapon.ranged:
			damage += fighter.def.strength
		damage = maxi(damage - rng.range_int(0, target.def.armor), 0)
		target.hp -= damage
		target.unit.hp = maxi(target.hp, 0)
		if target.hp <= 0:
			target.dead = true
			occupancy.erase(target.cell)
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


static func _adjacent_enemies(fighter: Fighter, occupancy: Dictionary[Vector2i, Fighter]) -> Array[Fighter]:
	var found: Array[Fighter] = []
	for step: Vector2i in Battlefield.NEIGHBOURS:
		var cell: Vector2i = fighter.cell + step
		if occupancy.has(cell):
			var other: Fighter = occupancy[cell]
			if other.side != fighter.side and other.active():
				found.append(other)
	return found


## The nearest fighting enemies within [param reach] squares (all those at the same nearest distance).
static func _nearest_in_reach(fighter: Fighter, fighters: Array[Fighter], reach: int) -> Array[Fighter]:
	var found: Array[Fighter] = []
	var best: int = reach + 1
	for other: Fighter in fighters:
		if other.side == fighter.side or not other.active():
			continue
		var distance: int = _distance(fighter.cell, other.cell)
		if distance < best:
			best = distance
			found.clear()
		if distance == best:
			found.append(other)
	return found


## Squares between two cells, diagonal steps counting as one.
static func _distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _place(fighter: Fighter, cell: Vector2i, occupancy: Dictionary[Vector2i, Fighter]) -> void:
	occupancy.erase(fighter.cell)
	fighter.cell = cell
	occupancy[cell] = fighter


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
