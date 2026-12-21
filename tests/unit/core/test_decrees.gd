extends GutTest
## The Kaiser's decrees ([Decrees]) and the damage ledger ([Imperium]), step 5 of FACTIONS.md.


func _game(faction: String = "senator") -> GameCore:
	var content: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(4, content.world_order[0])
	setup.add_seat("Senator", faction, false)
	setup.add_seat("Rival", "dusk_conclave", true)
	return GameCore.new_game(content, setup)


func _empire(core: GameCore) -> PlayerState:
	return NpcFactions.seat_of(core.state, "empire")


func _decree(core: GameCore, kind: String, target: int) -> DecreeState:
	var decree: DecreeState = DecreeState.new()
	decree.id = core.state.new_id()
	decree.kind = kind
	decree.until = core.state.turn + 12
	match kind:
		DecreesDef.CONQUER:
			decree.site = target
		DecreesDef.DESTROY:
			decree.army = target
		DecreesDef.PEACE:
			decree.target = target
	_empire(core).decrees.append(decree)
	return decree


func _battle(attacker: int, defender: int, winner: int, units: Array[Dictionary] = [], dead: Array[int] = []) -> GameEvent:
	return GameEvent.make(GameEvent.BATTLE, {"owners": [attacker, defender], "winner": winner, "units": units, "dead": dead})


func test_the_kaiser_decrees_only_while_he_has_senators() -> void:
	var core: GameCore = _game()
	var events: Array[GameEvent] = Decrees.month_passed(core.content, core.state)
	assert_eq(_empire(core).decrees.size(), 1)
	assert_eq(events[0].type, GameEvent.DECREE_ISSUED)
	var without: GameCore = _game("dawn_covenant")
	for seat: PlayerState in without.state.players:
		seat.eliminated = seat.eliminated or seat.faction_id == "npc_senator"
	Decrees.month_passed(without.content, without.state)
	assert_true(_empire(without).decrees.is_empty(), "no senator, no decrees")


func test_a_conquest_the_kaiser_decreed_brings_favor() -> void:
	var core: GameCore = _game()
	var site: SiteState = core.state.sites_of(1)[0]
	_decree(core, DecreesDef.CONQUER, site.id)
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.SITE_CAPTURED, {"site": site.id, "player": 0, "from": 1})]
	Decrees.record(core.content, core.state, events)
	assert_eq(core.state.players[0].favor, 60)
	assert_true(_empire(core).decrees.is_empty())


func test_an_army_destroyed_by_decree_brings_favor_and_one_destroyed_by_others_is_void() -> void:
	var core: GameCore = _game()
	var army: ArmyState = core.state.armies_of(1)[0]
	_decree(core, DecreesDef.DESTROY, army.id)
	var events: Array[GameEvent] = [_battle(1, 0, Battle.DEFENDER),
		GameEvent.make(GameEvent.ARMY_DESTROYED, {"army": army.id, "owner": 1, "reason": "defeated"})]
	Decrees.record(core.content, core.state, events)
	assert_eq(core.state.players[0].favor, 40, "it attacked us and lost")
	var other: GameCore = _game()
	var gone: ArmyState = other.state.armies_of(1)[0]
	_decree(other, DecreesDef.DESTROY, gone.id)
	other.state.armies.erase(gone.id)
	Decrees.month_passed(other.content, other.state)
	assert_eq(other.state.players[0].favor, 0, "void: nobody gains or loses")


func test_a_decree_left_undone_costs_favor() -> void:
	var core: GameCore = _game()
	_decree(core, DecreesDef.CONQUER, core.state.sites_of(1)[0].id).until = core.state.turn
	_empire(core).next_decree = 99
	Decrees.month_passed(core.content, core.state)
	assert_eq(core.state.players[0].favor, -15)


func test_peace_is_rewarded_unless_broken() -> void:
	var core: GameCore = _game()
	var decree: DecreeState = _decree(core, DecreesDef.PEACE, 1)
	var me: PlayerState = core.state.players[0]
	assert_true(Decrees.at_peace_with(core.content, core.state, me, 1))
	assert_false(ConquestBot._willing(core, 0, 1), "the AI keeps the peace")
	Decrees.record(core.content, core.state, [_battle(0, 1, Battle.ATTACKER)])
	assert_eq(me.favor, -40, "broken")
	decree.until = core.state.turn
	_empire(core).next_decree = 99
	Decrees.month_passed(core.content, core.state)
	assert_eq(me.favor, -40, "no reward for a broken peace")
	var kept: GameCore = _game()
	_decree(kept, DecreesDef.PEACE, 1).until = kept.state.turn
	_empire(kept).next_decree = 99
	Decrees.month_passed(kept.content, kept.state)
	assert_eq(kept.state.players[0].favor, 25)


func test_damage_to_the_empire_brings_a_demand_and_payment_clears_it() -> void:
	var core: GameCore = _game()
	var me: PlayerState = core.state.players[0]
	var empire: PlayerState = _empire(core)
	var units: Array[Dictionary] = [{"uid": 7, "def": "imperial_legionarius", "side": Battle.DEFENDER}]
	Imperium.record_damage(core.content, core.state, [_battle(0, empire.id, Battle.ATTACKER, units, [7] as Array[int])])
	assert_gt(Imperium.ledger_total(core.content, core.state, me), 0)
	Imperium.record_damage(core.content, core.state, [_battle(0, 1, Battle.ATTACKER, units, [7] as Array[int])])
	var fellow_only: int = Imperium.ledger_total(core.content, core.state, me)
	me.damage[core.state.turn] += 500
	var events: Array[GameEvent] = Imperium.reckon(core.content, core.state, me, empire)
	assert_eq(events[0].type, GameEvent.COMPENSATION_DEMANDED)
	assert_eq(me.owed, fellow_only + 500, "Dusk is no fellow senator: only the Empire's losses count")
	me.resources["gold"] = me.owed + 10
	var treasury: int = empire.resources["gold"]
	var result: CommandResult = core.submit(ImperialCommand.create(0, Imperium.PAY))
	assert_true(result.ok, result.reason)
	assert_eq(me.resources["gold"], 10)
	assert_eq(empire.resources["gold"], treasury + fellow_only + 500)
	assert_eq(me.owed, 0)
	assert_eq(Imperium.ledger_total(core.content, core.state, me), 0)


func test_a_demand_left_unpaid_makes_a_hunted_rebel() -> void:
	var core: GameCore = _game()
	var me: PlayerState = core.state.players[0]
	var empire: PlayerState = _empire(core)
	Imperium.gain_favor(core.content, core.state, me, 180, "debug")
	core.submit(ImperialCommand.create(0, Imperium.ASK_ARMY))
	var lent: int = me.loans.keys()[0]
	me.owed = 900
	me.owed_by = core.state.turn
	var events: Array[GameEvent] = Imperium.reckon(core.content, core.state, me, empire)
	assert_true(me.rebel)
	assert_true(events.any(func(event: GameEvent) -> bool: return event.type == GameEvent.REBEL_DECLARED))
	assert_eq(core.state.armies[lent].owner, empire.id, "the Empire's soldiers go back")
	assert_eq(Relations.level(core.content, core.state, 0, empire.id), Relations.IRREDEEMABLE)
	assert_null(Imperium.overlord(core.content, core.state, me), "a rebel serves nobody")
	assert_eq(Imperium.tax_percent(core.content, core.state, me), 0)
	assert_eq(Imperium.rank_name(core.content, core.state, me), Lang.t("Rebel"))
	var patrol: ArmyState = core.state.armies[empire.patrols.keys()[0]]
	assert_not_null(Imperium.hunted(core.content, core.state, empire, patrol), "its patrols hunt him")
	_empire(core).decrees.clear()
	_empire(core).next_decree = 0
	Decrees.month_passed(core.content, core.state)
	var decree: DecreeState = _empire(core).decrees[0]
	var named: int = core.state.sites[decree.site].owner if decree.kind == DecreesDef.CONQUER else core.state.armies[decree.army].owner
	assert_eq(named, 0, "the Kaiser's decrees name the rebel")


func test_decrees_and_the_ledger_are_saved() -> void:
	var core: GameCore = _game()
	var decree: DecreeState = _decree(core, DecreesDef.PEACE, 1)
	decree.broken.append(0)
	var me: PlayerState = core.state.players[0]
	me.damage[3] = 120
	me.owed = 300
	me.owed_by = 9
	me.rebel = true
	var saved: PlayerState = PlayerState.from_dict(me.to_dict())
	assert_eq(saved.damage, me.damage)
	assert_eq([saved.owed, saved.owed_by, saved.rebel], [300, 9, true])
	var lord: PlayerState = PlayerState.from_dict(_empire(core).to_dict())
	assert_eq(lord.decrees[0].to_dict(), decree.to_dict())
