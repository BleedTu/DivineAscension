extends GutTest
## The battle statistics table: units per kind and side, kills, the fallen, commanders first.


func test_tally_counts_units_kills_and_the_fallen_per_side() -> void:
	var battle: Dictionary = {
		"leaders": [1],
		"dead": [3, 4, 2],
		"units": [
			{"uid": 2, "def": "dawn_spearman", "side": Battle.ATTACKER},
			{"uid": 1, "def": "dawn_herald", "side": Battle.ATTACKER},
			{"uid": 5, "def": "dawn_spearman", "side": Battle.ATTACKER},
			{"uid": 3, "def": "militia", "side": Battle.DEFENDER},
			{"uid": 4, "def": "militia", "side": Battle.DEFENDER},
		],
		"actions": [
			{"kind": "strike", "actor": 2, "target": 3, "killed": true},
			{"kind": "strike", "actor": 1, "target": 4, "killed": false},
			{"kind": "strike", "actor": 5, "target": 4, "killed": true},
			{"kind": "strike", "actor": 3, "target": 2, "killed": true},
			{"kind": "move", "unit": 1, "x": 3, "y": 4},
		],
	}
	var attackers: Array[BattleStats.Row] = BattleStats.tally(battle, Battle.ATTACKER)
	assert_eq(attackers.size(), 2)
	assert_eq(attackers[0].def_id, "dawn_herald", "the commander comes first")
	assert_true(attackers[0].commander)
	assert_eq([attackers[0].count, attackers[0].kills, attackers[0].fallen], [1, 0, 0])
	assert_eq([attackers[1].count, attackers[1].kills, attackers[1].fallen], [2, 2, 1])
	var defenders: Array[BattleStats.Row] = BattleStats.tally(battle, Battle.DEFENDER)
	assert_eq(defenders.size(), 1)
	assert_eq([defenders[0].count, defenders[0].kills, defenders[0].fallen], [2, 1, 2])
