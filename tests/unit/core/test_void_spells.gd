extends GutTest
## The spells of the Void in battle, and the two rituals beside them: Gift of Gills and the Sleeper's Dream ([method Sight.dream_of]).

var core: GameCore
var state: GameState
var content: ContentDB


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppp"]), 5)
	state = core.state
	content = core.content


## A battle of a Herald who carries only [param spell] and [param friends] against [param foes].
func _battle(spell: String, friends: Dictionary[String, int], foes: Dictionary[String, int], number: int = 1) -> Battle.Report:
	var units: Dictionary[String, int] = {"dream_herald": 1}
	units.merge(friends)
	var mine: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), units)
	var theirs: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), foes)
	var herald: UnitState = mine.units.filter(func(unit: UnitState) -> bool: return unit.def_id == "dream_herald")[0]
	herald.spells = PackedStringArray([spell] if not spell.is_empty() else [])
	herald.chose_spells = true
	var report: Battle.Report = Battle.fight(content, GameRng.from_seed(number), [mine], [theirs])
	state.remove_army(mine.id)
	state.remove_army(theirs.id)
	return report


func _count(report: Battle.Report, kind: String, effect: String = "") -> int:
	return report.actions.filter(func(action: Dictionary) -> bool:
		return DictRead.get_string(action, "kind") == kind and (effect.is_empty() or DictRead.get_string(action, "effect") == effect)).size()


func _fighter(def_id: String) -> Battle.Fighter:
	return Battle.Fighter.of(UnitState.create(1, content.get_unit(def_id)), content.get_unit(def_id), 1, 0, false)


func test_who_works_which() -> void:
	var herald: UnitDef = content.get_unit("dream_herald")
	assert_eq(herald.spells.size(), 6)
	assert_true(herald.spells.all(func(spell: SpellDef) -> bool: return spell.school == "void" and spell.level <= 2))
	assert_true(content.get_unit("lesser_cultist").spells.all(func(spell: SpellDef) -> bool: return spell.level == 1), "Void Magic 1")
	# The Voice comes with a slot of its own.
	var blessed: UnitDef = herald.with_traits(content.traits_of(PackedStringArray(["voice_of_the_sleeper"])), content.weapons, content.spells)
	assert_eq(blessed.spell_slots, herald.spell_slots + 1)
	assert_true(UnitState.create(1, herald).slotted(blessed).any(func(spell: SpellDef) -> bool: return spell.id == "voice_of_the_sleeper"))


func test_whispers_take_heart_and_sanity() -> void:
	var report: Battle.Report = _battle("whispers_from_below", {"deep_one_ravager": 12}, {"militia": 20})
	assert_gt(_count(report, "effect", "disheartened"), 0)
	assert_gt(report.madness.size(), 0)
	assert_true(report.madness.values().all(func(points: int) -> bool: return points % 10 == 0))
	var calm: Battle.Fighter = _fighter("militia")
	var before: int = calm.morale()
	assert_eq(BattleEffects.apply(calm, BattleEffects.DISHEARTENED, 3, 8, 0, GameRng.from_seed(1)), "applied")
	assert_eq(calm.morale(), before - 3)
	for steady: String in ["naga_elder", "deep_one_ravager", "undead_servant"]:
		assert_eq(BattleEffects.apply(_fighter(steady), BattleEffects.DISHEARTENED, 3, 8, 0, GameRng.from_seed(1)), "immune", steady)
	assert_eq(_battle("whispers_from_below", {"deep_one_ravager": 3}, {"undead_servant": 8}).madness.size(), 0, "nobody whispers to the dead")


func test_the_madness_counts_when_the_month_ends() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 1, Vector2i(0, 0), {"militia": 2})
	var fought: GameEvent = GameEvent.make(GameEvent.BATTLE, {"units": [], "madness": {army.units[0].id: 30}})
	Madness.month_passed(content, state, [fought])
	assert_eq(army.units[0].madness, 30)
	assert_true(army.units[0].traits.has("uneasy"))
	assert_eq(army.units[1].madness, 0)


func test_an_enemy_who_loses_his_mind_in_battle_fights_for_the_cult() -> void:
	for holder: int in [1, GameState.NEUTRAL]:
		core.state.armies.clear()
		var cult: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"tentacle_cultist": 2, "deep_one_reefguard": 14})
		for unit: UnitState in cult.units:
			unit.spells = PackedStringArray(["whispers_from_below"]) if unit.def_id == "tentacle_cultist" else PackedStringArray()
			unit.chose_spells = true
		var foes: ArmyState = TestFixtures.add_army(core, holder, Vector2i(1, 0), {"captain": 1, "militia": 20})
		for unit: UnitState in foes.units:
			unit.madness = 120
		var known: Dictionary[int, bool] = {}
		for unit: UnitState in foes.units:
			known[unit.id] = true
		cult.attack_target = foes.pos.duplicate_pos()
		cult.attack_order = 1
		var events: Array[GameEvent] = ConquestRules.resolve_attacks(content, state)
		var battle: GameEvent = events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.BATTLE)[0]
		var turned: Array[Dictionary] = DictRead.get_dict_array(battle.data, "actions").filter(func(action: Dictionary) -> bool: return DictRead.get_string(action, "kind") == "turn")
		assert_gt(turned.size(), 0)
		var dead: Array = battle.data["dead"]
		for action: Dictionary in turned:
			var id: int = DictRead.get_int(action, "unit")
			assert_true(known.has(id))
			var now: Array[UnitState] = cult.units.filter(func(unit: UnitState) -> bool: return unit.id == id)
			assert_eq(now.size(), 0 if dead.has(id) else 1, "he is in the cult's army")
			if not now.is_empty():
				assert_eq(now[0].def_id, DictRead.get_string(action, "def"))
				assert_true(content.get_unit(now[0].def_id).tags.has("deep_one"))
				assert_eq(now[0].madness, 0)
				assert_between(now[0].hp, 1, content.get_unit(now[0].def_id).hp)
		assert_eq(events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.LOST_JOINED).size(), 1)


func test_a_glimpse_makes_them_strike_each_other() -> void:
	var blows: int = 0
	for number: int in 3:
		var report: Battle.Report = _battle("glimpse_of_the_depths", {"deep_one_reefguard": 10}, {"militia": 40}, number)
		var side: Dictionary[int, int] = {}
		for unit: Dictionary in report.units:
			side[DictRead.get_int(unit, "uid")] = DictRead.get_int(unit, "side")
		assert_gt(_count(report, "effect", "maddened"), 0)
		for action: Dictionary in report.actions:
			if DictRead.get_string(action, "kind") == "strike" and side[DictRead.get_int(action, "actor")] == 1 and side[DictRead.get_int(action, "target")] == 1:
				blows += 1
	assert_gt(blows, 0, "friends struck friends")
	var ruled: Battle.Fighter = _fighter("militia")
	ruled.commanded = true
	assert_true(BattleEffects.immune(ruled, BattleEffects.MADDENED), "whoever commands the corrupted holds them")


func test_drowning_ignores_armour() -> void:
	var report: Battle.Report = _battle("drown_on_land", {"deep_one_reefguard": 6}, {"dawn_swordsman": 12})
	var ticks: Array[Dictionary] = report.actions.filter(func(action: Dictionary) -> bool:
		return DictRead.get_string(action, "kind") == "tick" and DictRead.get_string(action, "effect") == "drowning")
	assert_gt(ticks.size(), 0)
	assert_true(ticks.all(func(action: Dictionary) -> bool: return DictRead.get_int(action, "damage") == 3))
	for swimmer: String in ["deep_one_ravager", "naga_guard"]:
		assert_true(BattleEffects.immune(_fighter(swimmer), BattleEffects.DROWNING), swimmer)


func test_the_deep_sends_help_for_a_battle() -> void:
	var report: Battle.Report = _battle("call_of_the_deep", {"undead_servant": 6}, {"militia": 20})
	assert_between(_count(report, "hatch"), 2, 15)
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "hatch":
			assert_eq(DictRead.get_string(DictRead.get_dict(action, "unit"), "def"), "deep_one_ravager")


## How many percent of the missiles hit.
func _hits(spell: String) -> float:
	var shots: int = 0
	var hits: int = 0
	for number: int in 4:
		for action: Dictionary in _battle(spell, {"deep_one_reefguard": 14}, {"dawn_archer": 16}, number).actions:
			if DictRead.get_string(action, "kind") == "strike" and DictRead.get_bool(action, "ranged") and DictRead.get_string(action, "weapon").contains("ow") \
					and DictRead.get_int(action, "round") <= 8:
				shots += 1
				hits += 1 if DictRead.get_bool(action, "hit") else 0
	assert_gt(shots, 50)
	return hits * 100.0 / maxi(shots, 1)


func test_murk_hides_friends_from_missiles() -> void:
	assert_eq(_count(_battle("veil_of_murk", {"deep_one_reefguard": 14}, {"wolf": 10}), "murk"), 0, "nobody shoots at them")
	var open: float = _hits("")
	var hidden: float = _hits("veil_of_murk")
	assert_lt(hidden, open * 0.85, "%.0f%% hit without it, %.0f%% with it" % [open, hidden])
	var murk: Battle.Murk = Battle.Murk.new()
	murk.at = Vector2(5, 5)
	murk.size = 2
	assert_true(murk.between(Vector2(0, 5), Vector2(10, 5)), "through it")
	assert_true(murk.between(Vector2(0, 0), Vector2(5, 4)), "into it")
	assert_false(murk.between(Vector2(0, 9), Vector2(10, 9)), "past it")


# --- On the map ---

func _cult_game() -> ArmyState:
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	state.players[0].resources["blue_gems"] = 100
	return state.armies_of(0).filter(func(one: ArmyState) -> bool: return Cult.cube_of(content, state, one) != null)[0]


func test_gills_open() -> void:
	var herald: ArmyState = _cult_game()
	herald.units.append(UnitState.create(state.new_id(), content.get_unit("militia")))
	assert_false(Depths.can_dive(Traits.fighting_def(content, herald, herald.units[-1])))
	assert_true(core.submit(CastRitualCommand.create(0, herald.id, "gift_of_gills")).ok)
	assert_true(Depths.can_dive(Traits.fighting_def(content, herald, herald.units[-1])))
	assert_eq(herald.traits["gift_of_gills"], 4)


func test_a_dream_shows_a_region() -> void:
	var herald: ArmyState = _cult_game()
	state.fog = true
	var seat: SiteState = state.get_site(state.players[1].home_site)
	assert_false(Sight.explored(state, 0, seat.pos))
	var command: CastRitualCommand = CastRitualCommand.create(0, herald.id, "sleepers_dream")
	assert_false(command.validate(content, state).ok, "a region has to be chosen")
	command.asking = true
	assert_true(command.validate(content, state).ok)
	command.asking = false
	command.place = seat.pos.duplicate_pos()
	assert_true(CastRitualCommand.from_fields(command.to_dict()).place.equals(seat.pos), "it is sent along")
	var result: CommandResult = core.submit(command)
	assert_true(result.ok, result.reason)
	var map: RegionMap = state.worlds[seat.pos.world].regions
	var number: int = map.region_at(seat.pos.cell)
	for y: int in map.width:
		for x: int in map.width:
			if map.region_at(Vector2i(x, y)) == number:
				assert_true(Sight.sees(content, state, 0, WorldPos.at(seat.pos.world, Vector2i(x, y))))
	assert_eq(Sight.known_owner(content, state, 0, seat), 1)
	assert_false(command.validate(content, state).ok, "seen already")
	assert_eq(PlayerState.from_dict(state.players[0].to_dict()).dreams, state.players[0].dreams)
	state.turn += 1
	Sight.wake(state)
	assert_true(Sight.sees(content, state, 0, seat.pos), "until the next month ends")
	state.turn += 1
	Sight.wake(state)
	assert_false(Sight.sees(content, state, 0, seat.pos))
	assert_true(Sight.explored(state, 0, seat.pos), "he remembers the land")
