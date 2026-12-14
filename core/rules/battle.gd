class_name Battle
extends RefCounted
## Resolves a whole battle in one step and records everything that happened as a log.
##
## Responsible for: the combat rules. Side 0 attacks, side 1 defends. Each round every fighter acts once in a
## shuffled order: back-rank units with a ranged weapon shoot anyone; everyone else strikes the enemy front
## line (the back line once the front has fallen). Back-rank units without a ranged weapon wait until their
## own front line is gone. After each round, a side that has lost [member ContentDB.rout_losses] of its units
## starts to flee. The battle ends when one side has nobody left fighting, or after
## [member ContentDB.max_rounds] rounds (the defender holds).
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
	var dead: bool = false
	var routed: bool = false

	func active() -> bool:
		return not dead and not routed

## The outcome and the full log, for the rules and for the replay.
class Report:
	## [constant ATTACKER] or [constant DEFENDER].
	var winner: int = DEFENDER
	var rounds: int = 0
	## Owner id of each side.
	var owners: Array[int] = [0, 0]
	## Every unit at the start: uid, def, side, army, rank, hp, max_hp.
	var units: Array[Dictionary] = []
	## In order. Strike: {round, actor, target, weapon, hit, damage, killed}. Flight: {round, routed}.
	var actions: Array[Dictionary] = []
	var dead: Array[int] = []
	var routed: Array[int] = []

	func to_dict() -> Dictionary:
		return {"winner": winner, "rounds": rounds, "owners": owners.duplicate(), "units": units.duplicate(true),
			"actions": actions.duplicate(true), "dead": dead.duplicate(), "routed": routed.duplicate()}


static func fight(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState]) -> Report:
	var report: Report = Report.new()
	report.owners = [attackers[0].owner, defenders[0].owner]
	var fighters: Array[Fighter] = []
	for side: int in 2:
		for army: ArmyState in (attackers if side == ATTACKER else defenders):
			for unit: UnitState in army.units:
				var fighter: Fighter = Fighter.new()
				fighter.unit = unit
				fighter.def = content.get_unit(unit.def_id)
				fighter.army_id = army.id
				fighter.side = side
				fighter.hp = unit.hp
				fighters.append(fighter)
				report.units.append({"uid": unit.id, "def": unit.def_id, "side": side, "army": army.id,
					"rank": fighter.def.rank, "hp": unit.hp, "max_hp": fighter.def.hp})
	var start_counts: Array[int] = [_count(fighters, ATTACKER, false), _count(fighters, DEFENDER, false)]
	for round_number: int in range(1, content.max_rounds + 1):
		if _count(fighters, ATTACKER, true) == 0 or _count(fighters, DEFENDER, true) == 0:
			break
		report.rounds = round_number
		for fighter: Fighter in _shuffled_active(fighters, rng):
			if not fighter.active():
				continue
			if _count(fighters, 1 - fighter.side, true) == 0:
				break
			_act(fighter, fighters, rng, round_number, report)
		_check_morale(content, fighters, start_counts, rng, round_number, report)
	var attackers_left: int = _count(fighters, ATTACKER, true)
	report.winner = ATTACKER if attackers_left > 0 and _count(fighters, DEFENDER, true) == 0 else DEFENDER
	for fighter: Fighter in fighters:
		if fighter.dead:
			report.dead.append(fighter.unit.id)
		elif fighter.routed:
			report.routed.append(fighter.unit.id)
	return report


## Chance that an attack lands: 50% at equal skill, 5 points per point of difference, between 10% and 95%.
static func hit_chance(attack: int, defense: int) -> float:
	return clampf(0.5 + 0.05 * (attack - defense), 0.1, 0.95)


static func _act(fighter: Fighter, fighters: Array[Fighter], rng: GameRng, round_number: int, report: Report) -> void:
	var enemy_side: int = 1 - fighter.side
	var ranged: UnitDef.Weapon = fighter.def.ranged_weapon()
	var weapon: UnitDef.Weapon
	var targets: Array[Fighter] = []
	if fighter.def.rank == UnitDef.BACK and ranged != null:
		weapon = ranged
		targets = _active_of(fighters, enemy_side, "")
	else:
		if fighter.def.rank == UnitDef.BACK and not _active_of(fighters, fighter.side, UnitDef.FRONT).is_empty():
			return
		weapon = fighter.def.melee_weapon()
		targets = _active_of(fighters, enemy_side, UnitDef.FRONT)
		if targets.is_empty():
			targets = _active_of(fighters, enemy_side, "")
	if targets.is_empty() or weapon == null:
		return
	var target: Fighter = targets[rng.range_int(0, targets.size() - 1)]
	var hit: bool = rng.unit_float() < hit_chance(fighter.def.attack, target.def.defense)
	var damage: int = 0
	if hit:
		damage = rng.range_int(weapon.damage_min, weapon.damage_max)
		if not weapon.ranged:
			damage += fighter.def.strength
		damage = maxi(damage - rng.range_int(0, target.def.armor), 0)
		target.hp -= damage
		target.unit.hp = maxi(target.hp, 0)
		if target.hp <= 0:
			target.dead = true
	report.actions.append({"round": round_number, "actor": fighter.unit.id, "target": target.unit.id,
		"weapon": weapon.name, "hit": hit, "damage": damage, "killed": target.dead})


static func _check_morale(content: ContentDB, fighters: Array[Fighter], start_counts: Array[int], rng: GameRng,
		round_number: int, report: Report) -> void:
	for side: int in 2:
		var lost: float = 1.0 - float(_count(fighters, side, true)) / float(maxi(start_counts[side], 1))
		if lost < content.rout_losses:
			continue
		for fighter: Fighter in fighters:
			if fighter.side != side or not fighter.active() or fighter.def.morale >= UnitDef.FEARLESS:
				continue
			if rng.range_int(1, 20) > fighter.def.morale + 6:
				fighter.routed = true
				report.actions.append({"round": round_number, "routed": fighter.unit.id})


static func _count(fighters: Array[Fighter], side: int, active_only: bool) -> int:
	var total: int = 0
	for fighter: Fighter in fighters:
		if fighter.side == side and (not active_only or fighter.active()):
			total += 1
	return total


## Active fighters of [param side]; [param rank] "" means any rank.
static func _active_of(fighters: Array[Fighter], side: int, rank: String) -> Array[Fighter]:
	var found: Array[Fighter] = []
	for fighter: Fighter in fighters:
		if fighter.side == side and fighter.active() and (rank.is_empty() or fighter.def.rank == rank):
			found.append(fighter)
	return found


## The active fighters in a random order (Fisher-Yates with the game's generator, so it is repeatable).
static func _shuffled_active(fighters: Array[Fighter], rng: GameRng) -> Array[Fighter]:
	var order: Array[Fighter] = []
	for fighter: Fighter in fighters:
		if fighter.active():
			order.append(fighter)
	for i: int in range(order.size() - 1, 0, -1):
		var j: int = rng.range_int(0, i)
		var swap: Fighter = order[i]
		order[i] = order[j]
		order[j] = swap
	return order
