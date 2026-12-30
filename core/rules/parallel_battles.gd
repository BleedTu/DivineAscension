class_name ParallelBattles
extends RefCounted
## Fights a month's battles that have nothing to do with each other at the same time, on the computer's other
## cores, so a month with many battles ends sooner. It changes no result: [method ConquestRules.resolve_attacks]
## still carries out the attack orders one after another in their order, and only takes the finished battle from
## here when its turn comes, instead of fighting it then.
##
## - A battle is fought ahead when no earlier one this month involves its tile or any army on it or attacking it:
##   its own random stream ([method ConquestRules.battle_rng]) and untouched armies make it the same battle.
##   One with a garrison is fought in its turn (a garrison's troops are made then).
## - Until its turn comes nothing shows it was fought: its units get their hit points back, and the harm is done
##   when the result is taken ([method take]).
## - Should it be another battle by then after all (an earlier one made enemies of friends standing there), the
##   result is thrown away and the battle fought in its turn.

## A battle fought ahead of its turn.
class Ahead:
	var attackers: Array[ArmyState] = []
	var defenders: Array[ArmyState] = []
	var setting: Battle.Setting
	var rng: GameRng
	var report: Battle.Report
	## [member report] as a dictionary, for the event.
	var data: Dictionary = {}
	## Every unit in it, and its hit points before and after.
	var units: Array[UnitState] = []
	var before: PackedInt32Array = PackedInt32Array()
	var after: PackedInt32Array = PackedInt32Array()


## Fights what can be fought ahead of [param waves] (see [method ConquestRules.resolve_attacks]: the ids of the
## armies of one player attacking one tile, in the order they are carried out). Returns the battles by the number
## of their wave; none when fewer than two could be fought at the same time.
static func fight(content: ContentDB, state: GameState, waves: Array[Array]) -> Dictionary[int, Ahead]:
	var found: Dictionary[int, Ahead] = {}
	# Tiles and armies of the waves so far.
	var tiles: Dictionary[Vector3i, bool] = {}
	var armies: Dictionary[int, bool] = {}
	for index: int in waves.size():
		var battle: Ahead = Ahead.new()
		for army_id: int in waves[index]:
			battle.attackers.append(state.armies[army_id])
		var target: WorldPos = battle.attackers[0].attack_target
		var owner: int = battle.attackers[0].owner
		battle.defenders = ConquestRules.hostile_armies_at(content, state, target, owner)
		var apart: bool = not tiles.has(Pathfinder.node(target))
		tiles[Pathfinder.node(target)] = true
		for army: ArmyState in battle.attackers + state.armies_at(target):
			apart = apart and not armies.has(army.id)
			armies[army.id] = true
		if not apart or battle.defenders.is_empty() or ConquestRules.garrisoned_against(content, state, state.site_at(target), owner):
			continue
		battle.setting = Battle.Setting.at(content, state, target, battle.attackers)
		battle.rng = ConquestRules.battle_rng(state, target, battle.attackers[0].id)
		found[index] = battle
	if found.size() < 2:
		return {}
	var battles: Array[Ahead] = found.values()
	for battle: Ahead in battles:
		_prepare(content, battle)
	var task: int = WorkerThreadPool.add_group_task(func(number: int) -> void: _fight_one(content, battles[number]),
		battles.size(), -1, true, "battles")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for battle: Ahead in battles:
		for number: int in battle.units.size():
			battle.after.append(battle.units[number].hp)
			battle.units[number].hp = battle.before[number]
	return found


## Takes the result of [param battle] now that its turn has come: its units have the hit points it left them.
## False when it is not the battle [param attackers] and [param defenders] would fight now.
static func take(battle: Ahead, attackers: Array[ArmyState], defenders: Array[ArmyState]) -> bool:
	if battle.attackers != attackers or battle.defenders != defenders:
		return false
	for number: int in battle.units.size():
		battle.units[number].hp = battle.after[number]
	return true


## Notes the units' hit points and works out everything the content remembers about these units ([method
## Experience.level_at], [method UnitDef.prepare]): while the battles run side by side nothing they share may change.
static func _prepare(content: ContentDB, battle: Ahead) -> void:
	for army: ArmyState in battle.attackers + battle.defenders:
		for unit: UnitState in army.units:
			battle.units.append(unit)
			battle.before.append(unit.hp)
			Experience.level_at(content, content.get_unit(unit.def_id), 1)
			var def: UnitDef = Items.fighting_def(content, army, unit)
			if def != null:
				def.prepare()
				for spell: SpellDef in def.spells:
					var young: UnitDef = content.get_unit(spell.hatch_unit) if not spell.hatch_unit.is_empty() else null
					if young != null:
						young.prepare()
					if spell.madness > 0:
						for kind: String in content.madness_becomes.values():
							content.get_unit(kind).prepare()


static func _fight_one(content: ContentDB, battle: Ahead) -> void:
	battle.report = Battle.fight(content, battle.rng, battle.attackers, battle.defenders, battle.setting)
	battle.data = battle.report.to_dict()
