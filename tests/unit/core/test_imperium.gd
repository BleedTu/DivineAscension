extends GutTest
## The Senator's standing in the Empire ([Imperium], step 4 of FACTIONS.md): taxes into the Empire's treasury,
## favor and rank from services with cooldowns, the noble, and Imperial armies asked for, given and bought.


func _game(game_seed: int = 4) -> GameCore:
	var content: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.add_seat("Senator", "senator", false)
	setup.add_seat("Rival", "dusk_conclave", true)
	return GameCore.new_game(content, setup)


func _empire(core: GameCore) -> PlayerState:
	return NpcFactions.seat_of(core.state, "empire")


func _senator(core: GameCore) -> PlayerState:
	return core.state.players[0]


func test_the_senator_starts_at_rank_one_and_pays_its_tax_into_the_empire() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	assert_eq(Imperium.rank_of(core.content, core.state, me), 1)
	assert_eq(Imperium.tax_percent(core.content, core.state, me), 30)
	assert_eq(Imperium.rank_of(core.content, core.state, core.state.players[1]), 0, "Dusk serves nobody")
	var treasury: int = _empire(core).resources["gold"]
	var income: Array[GameEvent] = [GameEvent.make(GameEvent.INCOME, {"player": 0, "income": {"gold": 100}})]
	me.resources["gold"] = 500
	var events: Array[GameEvent] = Imperium.collect_taxes(core.content, core.state, income)
	assert_eq(events.size(), 1)
	assert_eq(me.resources["gold"], 470, "30 percent of 100")
	assert_eq(_empire(core).resources["gold"], treasury + 30, "really into the Empire's treasury")
	assert_eq(me.taxed, 30)


func test_gold_given_brings_favor_and_rank_but_not_twice_in_a_row() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	me.resources["gold"] = 5000
	assert_false(core.submit(ImperialCommand.create(0, Imperium.GIVE_GOLD, 50)).ok, "too little")
	var result: CommandResult = core.submit(ImperialCommand.create(0, Imperium.GIVE_GOLD, 1000))
	assert_true(result.ok, result.reason)
	assert_eq(me.favor, 100)
	assert_eq(Imperium.rank_of(core.content, core.state, me), 3)
	assert_eq(Imperium.tax_percent(core.content, core.state, me), 29, "a higher rank pays less")
	assert_false(core.submit(ImperialCommand.create(0, Imperium.GIVE_GOLD, 1000)).ok, "cooldown")
	core.state.turn += 3
	assert_true(core.submit(ImperialCommand.create(0, Imperium.GIVE_GOLD, 100)).ok, "ready again")


func test_an_army_given_joins_the_empire_but_never_the_senator_himself() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	var empire: PlayerState = _empire(core)
	var home: ArmyState = core.state.armies_of(0)[0]
	var castle: SiteState = null
	for site: SiteState in core.state.sites_of(empire.id):
		if site.def_id == "imperial_castle":
			castle = site
	var near: WorldPos = WorldPos.at(castle.pos.world, castle.pos.cell + Vector2i(1, 0))
	home.pos = near.duplicate_pos()
	assert_false(core.submit(ImperialCommand.create(0, Imperium.GIVE_ARMY, 0, home.id)).ok, "the senator stays his own")
	var gift: ArmyState = TestFixtures.add_army(core, 0, near.cell, {"captain": 1, "legionary": 10} as Dictionary[String, int])
	var far_away: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1, "legionary": 2} as Dictionary[String, int])
	assert_false(core.submit(ImperialCommand.create(0, Imperium.GIVE_ARMY, 0, far_away.id)).ok, "only next to an Imperial site")
	var result: CommandResult = core.submit(ImperialCommand.create(0, Imperium.GIVE_ARMY, 0, gift.id))
	assert_true(result.ok, result.reason)
	assert_eq(gift.owner, empire.id)
	assert_true(empire.patrols.has(gift.id), "it patrols for the Empire now")
	assert_gt(me.favor, 0)


func test_favor_too_low_makes_a_noble_who_may_keep_only_a_few_troops() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	var events: Array[GameEvent] = Imperium.gain_favor(core.content, core.state, me, -150, "debug")
	assert_true(me.noble)
	assert_eq(events[events.size() - 1].type, GameEvent.TITLE_LOST)
	assert_eq(Imperium.tax_percent(core.content, core.state, me), 50)
	assert_eq(Imperium.rank_of(core.content, core.state, me), 0)
	Imperium.gain_favor(core.content, core.state, me, 2000, "debug")
	assert_true(me.noble, "the title does not come back")
	me.resources["gold"] = 1000
	var villa: SiteState = core.state.site_at(core.state.armies_of(0)[0].pos)
	var refused: CommandResult = core.submit(RecruitCommand.create(0, villa.id, "slave"))
	assert_false(refused.ok, "61 troops already, more than a noble may have")


func test_an_imperial_army_is_lent_when_asked_and_goes_back() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	var empire: PlayerState = _empire(core)
	assert_false(core.submit(ImperialCommand.create(0, Imperium.ASK_ARMY)).ok, "rank 1 may not ask")
	Imperium.gain_favor(core.content, core.state, me, 180, "debug")
	var result: CommandResult = core.submit(ImperialCommand.create(0, Imperium.ASK_ARMY))
	assert_true(result.ok, result.reason)
	var lent: int = me.loans.keys()[0]
	assert_eq(me.favor, 130, "asking cost 50 favor, and the rank with it")
	assert_eq(Imperium.rank_of(core.content, core.state, me), 3)
	assert_eq(core.state.armies[lent].owner, 0, "it is the senator's to command")
	assert_false(empire.patrols.has(lent))
	NpcFactions.month_passed(core.content, core.state)
	assert_eq(empire.patrols.size(), 3, "a lent patrol still counts: none raised in its place")
	core.state.turn = me.loans[lent]
	Imperium.month_passed(core.content, core.state)
	assert_eq(core.state.armies[lent].owner, empire.id, "its months are over")
	assert_true(empire.patrols.has(lent))
	assert_true(me.loans.is_empty())


func test_from_rank_seven_an_imperial_army_can_be_bought_dearly() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	me.resources["gold"] = 3000
	assert_false(core.submit(ImperialCommand.create(0, Imperium.BUY_ARMY)).ok, "rank 1")
	Imperium.gain_favor(core.content, core.state, me, 550, "debug")
	var treasury: int = _empire(core).resources["gold"]
	var result: CommandResult = core.submit(ImperialCommand.create(0, Imperium.BUY_ARMY))
	assert_true(result.ok, result.reason)
	assert_eq(me.resources["gold"], 1000)
	assert_eq(me.favor, 400, "and 150 favor")
	assert_eq(_empire(core).resources["gold"], treasury + 2000)
	var bought: ArmyState = core.state.armies[me.loans.keys()[0]]
	assert_eq(bought.commander().def_id, "captain")
	assert_eq(me.loans[bought.id], core.state.turn + 20)


func test_the_fortress_opens_to_a_senator_of_rank_six() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	var fortress: SiteState = null
	for site: SiteState in core.state.sites_of(_empire(core).id):
		if site.def_id == "imperial_fortress":
			fortress = site
	var escort: ArmyState = TestFixtures.add_army(core, 0, fortress.pos.cell + Vector2i(1, 0), {"captain": 1, "legionary": 4} as Dictionary[String, int],
		fortress.pos.world)
	assert_true(MovementRules.closed_for(core.content, core.state, escort).has(Pathfinder.node(fortress.pos)))
	Imperium.gain_favor(core.content, core.state, me, 400, "debug")
	assert_false(MovementRules.closed_for(core.content, core.state, escort).has(Pathfinder.node(fortress.pos)), "rank 6")


func test_standing_is_saved() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	me.favor = 77
	me.noble = true
	me.ready_at[Imperium.GIVE_GOLD] = 9
	me.loans[42] = 30
	var saved: PlayerState = PlayerState.from_dict(me.to_dict())
	assert_eq(saved.favor, 77)
	assert_true(saved.noble)
	assert_eq(saved.ready_at, me.ready_at)
	assert_eq(saved.loans, me.loans)


func test_favor_fades_slowly_as_months_pass_but_never_below_nothing() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	me.favor = 500
	Imperium.month_passed(core.content, core.state)
	assert_eq(me.favor, 495, "1 percent of 500")
	me.favor = 30
	Imperium.month_passed(core.content, core.state)
	assert_eq(me.favor, 29, "at least 1 while above nothing")
	me.favor = 0
	Imperium.month_passed(core.content, core.state)
	assert_eq(me.favor, 0)
	me.favor = -50
	Imperium.month_passed(core.content, core.state)
	assert_eq(me.favor, -50, "a bad name does not fade away")


func test_an_army_cannot_be_asked_for_without_the_favor_to_spend() -> void:
	var core: GameCore = _game()
	var me: PlayerState = _senator(core)
	me.favor = 180
	var def: SubjectDef = Imperium.subject_def(core.content, me)
	assert_true(ImperialCommand.create(0, Imperium.ASK_ARMY).validate(core.content, core.state).ok)
	def.ask_favor = 200
	var refused: CommandResult = ImperialCommand.create(0, Imperium.ASK_ARMY).validate(core.content, core.state)
	def.ask_favor = 50
	assert_false(refused.ok, "rank 4, but only 180 favor")
