class_name Sortie
extends RefCounted
## The melee troops of defenders behind a wall charging out of the gate ([constant ArmyState.ORDER_SORTIE]), for one side
## of one [Battle]. Round by round ([method begin_round]):
##
## - [constant WAITING]: they hold behind the wall with the others until an enemy is near the gate
##   ([member ContentDB.sortie_range]), or until the attackers are weak or it gets late (when holders sally);
## - [constant OUT]: the gate is open, for everybody, and they charge. It closes when the last of them is through or it was
##   open long enough ([member ContentDB.sortie_open]);
## - [constant FIGHTING]: the gate is closed behind them;
## - [constant BACK]: when too many of them ([member ContentDB.sortie_losses] percent) fell or fled, the gate opens again and
##   the others run for it. It closes [member ContentDB.sortie_wait] rounds after the first of them is through, or when
##   nobody makes it. Those still outside are abandoned: they fight on, but each round some lose their nerve, and flee or
##   give themselves up when an enemy stands beside them;
## - [constant OVER]: once a battle only, or when the gate is broken.
##
## Nobody can close a gate with an enemy in it. A friend in it is pulled inside when it closes on the others.

const WAITING: int = 0
const OUT: int = 1
const FIGHTING: int = 2
const BACK: int = 3
const OVER: int = 4

var stage: int = WAITING
## Those who charge: melee units of the armies with that order who fit through the gate, not their commanders.
var runners: Array[Battle.Fighter] = []
## How many of them the charge began with, the round this stage began, and the round the first one came home.
var _went: int = 0
var _since: int = 0
var _first_home: int = 0
## Those who were outside when they were called back, and those left there for good.
var _called: Array[Battle.Fighter] = []
var _abandoned: Array[Battle.Fighter] = []


## The sortie of [param fighters] on [param field]; null when nobody will make one: no gate, or nobody to charge. [param ordered]: the
## armies (ids) with that order.
static func of(field: Battlefield, fighters: Array[Battle.Fighter], ordered: Dictionary[int, bool]) -> Sortie:
	if field.gate.is_empty() or ordered.is_empty():
		return null
	var made: Sortie = Sortie.new()
	for fighter: Battle.Fighter in fighters:
		if fighter.side == Battle.DEFENDER and ordered.has(fighter.army_id) and fighter.usable_ranged() == null \
				and fighter.def.command_rank == 0 and fighter.def.battle_move > 0 and fighter.size <= field.gate.size() \
				and field.inside(fighter.cell):
			made.runners.append(fighter)
	return made if not made.runners.is_empty() else null


## What happens before anybody moves in this round. [param late]: the holding defenders sally now.
func begin_round(strike: Battle.Strike, late: bool) -> void:
	var field: Battlefield = strike.field
	var rules: ContentDB = strike.content
	var now: int = strike.round_number
	if stage != OVER and field.gate_broken():
		_stop(field)
	match stage:
		WAITING:
			if late or _enemy_near(strike):
				open(strike)
				stage = OUT
				_since = now
				for runner: Battle.Fighter in runners:
					if runner.active():
						runner.holding = false
						_went += 1
		OUT:
			if _failed(rules):
				_call_back(field, now)
			elif (_inside(field).is_empty() or now >= _since + rules.sortie_open) and _close(strike):
				for late_one: Battle.Fighter in _inside(field):
					late_one.holding = true
					runners.erase(late_one)
				stage = FIGHTING
		FIGHTING:
			if _outside(field).is_empty():
				stage = OVER
			elif _failed(rules):
				open(strike)
				_call_back(field, now)
		BACK:
			_come_home(strike)
	_lose_nerve(strike)


## The squares they run for: behind the gate, out of the way of those who follow.
func home(field: Battlefield) -> Array[Vector2i]:
	var squares: Array[Vector2i] = []
	var rows: Vector2i = Vector2i(field.height, 0)
	for piece: Battlefield.Obstacle in field.gate:
		rows = Vector2i(mini(rows.x, piece.cell.y), maxi(rows.y, piece.cell.y))
	var first: int = field.gate[0].cell.x
	for x: int in range(first + 2, mini(first + 7, field.width)):
		for y: int in range(maxi(rows.x - 4, 0), mini(rows.y + 5, field.height)):
			if field.inside(Vector2i(x, y)):
				squares.append(Vector2i(x, y))
	return squares


func _enemy_near(strike: Battle.Strike) -> bool:
	for enemy: Battle.Fighter in strike.crowd.side_fighting[Battle.ATTACKER]:
		for piece: Battlefield.Obstacle in strike.field.gate:
			var away: Vector2i = (enemy.cell - piece.cell).abs()
			if maxi(away.x, away.y) <= strike.content.sortie_range:
				return true
	return false


func _failed(rules: ContentDB) -> bool:
	var left: int = 0
	for runner: Battle.Fighter in runners:
		left += 1 if runner.active() else 0
	return (_went - left) * 100 >= rules.sortie_losses * _went


func _inside(field: Battlefield) -> Array[Battle.Fighter]:
	return runners.filter(func(runner: Battle.Fighter) -> bool: return runner.active() and field.inside(runner.cell))


func _outside(field: Battlefield) -> Array[Battle.Fighter]:
	return runners.filter(func(runner: Battle.Fighter) -> bool: return runner.active() and not field.inside(runner.cell))


func _call_back(field: Battlefield, now: int) -> void:
	stage = BACK
	_called = _outside(field)
	_since = now
	_first_home = 0
	for runner: Battle.Fighter in runners:
		if runner.active():
			runner.returning = true


func _come_home(strike: Battle.Strike) -> void:
	var field: Battlefield = strike.field
	var now: int = strike.round_number
	var outside: Array[Battle.Fighter] = _outside(field)
	if _first_home == 0 and _called.any(func(runner: Battle.Fighter) -> bool: return runner.active() and field.inside(runner.cell)):
		_first_home = now
	var waited: bool = (_first_home > 0 and now >= _first_home + strike.content.sortie_wait) or now >= _since + strike.content.sortie_open
	if not (outside.is_empty() or waited) or not _close(strike):
		return
	for runner: Battle.Fighter in outside:
		runner.returning = false
		_abandoned.append(runner)
	if not outside.is_empty():
		strike.report.actions.append({"round": now, "kind": "abandon", "units": outside.map(func(runner: Battle.Fighter) -> int: return runner.unit.id)})
	_stop(field)


## It is over: whoever is inside holds the wall with the others.
func _stop(field: Battlefield) -> void:
	stage = OVER
	for runner: Battle.Fighter in runners:
		runner.returning = false
	for runner: Battle.Fighter in _inside(field):
		runner.holding = true


## Those left outside lose their nerve one by one: they flee, or give themselves up to an enemy beside them.
func _lose_nerve(strike: Battle.Strike) -> void:
	for lost: Battle.Fighter in _abandoned:
		if not lost.active() or lost.def.morale >= UnitDef.FEARLESS or strike.rng.range_int(1, 20) <= lost.def.morale + strike.content.sortie_nerve:
			continue
		var caught: bool = strike.crowd.touched(lost)
		strike.crowd.rout(lost)
		if caught:
			strike.crowd.vacate(lost)
			lost.fled = true
		strike.report.actions.append({"round": strike.round_number, "kind": "surrender" if caught else "rout", "unit": lost.unit.id})


static func open(strike: Battle.Strike) -> void:
	if not strike.field.gate_open:
		strike.field.open_gate()
		_tell(strike)


## Closes the gate; false when an enemy stands in it, or a friend for whom there is no room inside.
func _close(strike: Battle.Strike) -> bool:
	for piece: Battlefield.Obstacle in strike.field.gate:
		var there: Battle.Fighter = strike.crowd.unit_on(piece.cell)
		if there != null and (there.side != Battle.DEFENDER or not _pull_in(strike, there)):
			return false
	strike.field.close_gate()
	_tell(strike)
	return true


## Takes [param friend] out of the gateway, to the nearest free squares behind it.
func _pull_in(strike: Battle.Strike, friend: Battle.Fighter) -> bool:
	var field: Battlefield = strike.field
	var first: int = field.gate[0].cell.x
	for x: int in range(first + 1, mini(first + 6, field.width)):
		for aside: int in [0, -1, 1, -2, 2, -3, 3]:
			var cell: Vector2i = Vector2i(x, friend.cell.y + aside)
			if field.inside(cell) and Battle._fits(friend, cell, field, strike.crowd):
				strike.crowd.place(friend, cell)
				strike.report.actions.append({"round": strike.round_number, "kind": "move", "unit": friend.unit.id, "x": cell.x, "y": cell.y})
				return true
	return false


static func _tell(strike: Battle.Strike) -> void:
	strike.report.actions.append({"round": strike.round_number, "kind": "gate", "open": strike.field.gate_open,
		"objects": strike.field.gate.map(func(piece: Battlefield.Obstacle) -> int: return piece.id)})
