extends GutTest
## The Senator (step 3 of FACTIONS.md): a start at the villa with soldiers, sellswords and slaves, allied with the
## Empire; slaves trained by ritual into legionaries, slingers or gladiators; a slave who becomes a veteran is
## promoted for free ([Training]).


func _senator_game(game_seed: int = 4) -> GameCore:
	var content: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.add_seat("Senator", "senator", false)
	setup.add_seat("Rival", "dusk_conclave", true)
	return GameCore.new_game(content, setup)


func _count(army: ArmyState, unit_id: String) -> int:
	var found: int = 0
	for unit: UnitState in army.units:
		found += 1 if unit.def_id == unit_id else 0
	return found


func test_the_senator_starts_at_the_villa_allied_with_the_empire() -> void:
	var core: GameCore = _senator_game()
	var army: ArmyState = core.state.armies_of(0)[0]
	assert_eq(core.state.site_at(army.pos).def_id, "villa")
	assert_eq(army.commander().def_id, "senator")
	assert_eq(_count(army, "slave"), 50)
	assert_eq(_count(army, "legionary"), 6)
	assert_eq(_count(army, "sellsword"), 4)
	var empire: PlayerState = NpcFactions.seat_of(core.state, "empire")
	assert_eq(Relations.level(core.content, core.state, 0, empire.id), Relations.ALLIED)
	assert_eq(core.state.site_at(core.state.armies_of(1)[0].pos).def_id, "citadel", "others start as before")


func test_training_turns_every_slave_into_the_chosen_class_and_a_few_die() -> void:
	var core: GameCore = _senator_game()
	var army: ArmyState = core.state.armies_of(0)[0]
	core.state.players[0].resources["gold"] = 1000
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, "train_gladiators"))
	assert_true(result.ok, result.reason)
	var died: int = DictRead.get_int(result.events[0].data, "died")
	assert_between(died, 1, 3, "1 to 5 percent of 50")
	assert_eq(_count(army, "slave"), 0)
	assert_eq(_count(army, "gladiator"), 50 - died)
	assert_eq(core.state.players[0].resources["gold"], 1000 - 20 - 4 * 50, "the price is paid for every slave trained")


func test_training_needs_fifty_slaves_and_the_gold() -> void:
	var core: GameCore = _senator_game()
	var army: ArmyState = core.state.armies_of(0)[0]
	core.state.players[0].resources["gold"] = 10
	assert_false(core.submit(CastRitualCommand.create(0, army.id, "train_slingers")).ok, "too poor")
	core.state.players[0].resources["gold"] = 1000
	for _i: int in 5:
		for unit: UnitState in army.units:
			if unit.def_id == "slave":
				army.units.erase(unit)
				break
	assert_false(core.submit(CastRitualCommand.create(0, army.id, "train_slingers")).ok, "45 slaves are not enough")
	var dawn: GameCore = TestFixtures.new_core(4)
	assert_false(core.content.get_ritual("train_slingers").known_by(dawn.state.players[0]), "the Senator's own")


func test_a_slave_who_becomes_a_veteran_is_promoted_and_stays_one() -> void:
	var core: GameCore = _senator_game()
	var army: ArmyState = core.state.armies_of(0)[0]
	var slave: UnitState = null
	for unit: UnitState in army.units:
		if unit.def_id == "slave":
			slave = unit
			break
	var veteran: int = core.content.experience_level_index("veteran")
	var needed: int = Experience.needed(core.content, core.content.get_unit("slave"), veteran)
	Experience.apply(core.content, core.state, [army] as Array[ArmyState], [{"unit": slave.id, "xp": needed}])
	assert_has(["legionary", "slinger", "gladiator"], slave.def_id, "promoted")
	assert_eq(Experience.level_of(core.content, slave), veteran, "and still a veteran")
	assert_lte(slave.hp, Traits.fighting_def(core.content, army, slave).hp)
	var other: UnitState = null
	for unit: UnitState in army.units:
		if unit.def_id == "slave":
			other = unit
			break
	Experience.apply(core.content, core.state, [army] as Array[ArmyState], [{"unit": other.id, "xp": 1}])
	assert_eq(other.def_id, "slave", "not before")
