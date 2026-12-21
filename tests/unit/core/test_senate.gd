extends GutTest
## NPC senators, coalitions and the Senate (step 6 of FACTIONS.md): [NpcSenators], [Coalitions], [Senate].


func _game(game_seed: int = 4) -> GameCore:
	var content: ContentDB = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(game_seed, content.world_order[0])
	setup.add_seat("Senator", "senator", false)
	setup.add_seat("Rival", "dusk_conclave", true)
	return GameCore.new_game(content, setup)


func _empire(core: GameCore) -> PlayerState:
	return NpcFactions.seat_of(core.state, "empire")


func _npc_senators(core: GameCore) -> Array[PlayerState]:
	var found: Array[PlayerState] = []
	for seat: PlayerState in core.state.players:
		if seat.faction_id == "npc_senator":
			found.append(seat)
	return found


func _senate(core: GameCore) -> SenateDef:
	return core.content.get_faction("empire").senate


func test_every_villa_near_the_capitolum_seats_an_npc_senator() -> void:
	var core: GameCore = _game()
	var senators: Array[PlayerState] = _npc_senators(core)
	assert_eq(senators.size(), 5)
	for senator: PlayerState in senators:
		var home: SiteState = core.state.sites[senator.home_site]
		assert_eq(home.def_id, "senator_villa")
		assert_eq(home.owner, senator.id)
		assert_true(Imperium.is_subject(core.content, core.state, senator))
		assert_eq(Relations.level(core.content, core.state, senator.id, _empire(core).id), Relations.ALLIED)
	assert_eq(core.state.players[0].home_site, core.state.site_at(core.state.armies_of(0)[0].pos).id, "the player's villa is its home")


func test_two_coalitions_stand_at_the_start_their_members_allied() -> void:
	var core: GameCore = _game()
	assert_eq(core.state.coalitions.size(), 2)
	for coalition: CoalitionState in core.state.coalitions:
		assert_eq(core.state.players[coalition.head].favor, 400, "heads are higher in rank")
		assert_eq(coalition.members.size(), 1)
		assert_eq(Relations.level(core.content, core.state, coalition.head, coalition.members[0]), Relations.ALLIED)
	assert_ne(core.state.coalitions[0].banner, core.state.coalitions[1].banner, "each under its own banner")


func test_a_senator_whose_villa_is_taken_submits_and_keeps_it() -> void:
	var core: GameCore = _game()
	var loser: PlayerState = null
	for senator: PlayerState in _npc_senators(core):
		if Coalitions.of(core.state, senator.id) == null:
			loser = senator
	var villa: SiteState = core.state.sites[loser.home_site]
	villa.owner = 0
	var events: Array[GameEvent] = Coalitions.record(core.content, core.state,
		[GameEvent.make(GameEvent.SITE_CAPTURED, {"site": villa.id, "player": 0, "from": loser.id})])
	assert_eq(villa.owner, loser.id, "it gets its villa back")
	var coalition: CoalitionState = Coalitions.of(core.state, 0)
	assert_not_null(coalition, "the player founded a coalition")
	assert_eq(coalition.head, 0)
	assert_true(coalition.members.has(loser.id))
	assert_eq(Relations.level(core.content, core.state, 0, loser.id), Relations.ALLIED)
	assert_true(events.any(func(event: GameEvent) -> bool: return event.type == GameEvent.SENATOR_SUBMITTED))


func test_a_beaten_head_brings_its_whole_coalition() -> void:
	var core: GameCore = _game()
	var beaten: CoalitionState = core.state.coalitions[0]
	var member: int = beaten.members[0]
	var head: PlayerState = core.state.players[beaten.head]
	Coalitions.submit(core.content, core.state, head, core.state.players[0], core.state.sites[head.home_site])
	var mine: CoalitionState = Coalitions.of(core.state, 0)
	assert_true(mine.has(head.id) and mine.has(member))
	assert_eq(core.state.coalitions.size(), 2, "the beaten coalition is gone, the player's stands")


func test_members_pay_their_head_tribute_and_share_their_favor() -> void:
	var core: GameCore = _game()
	var coalition: CoalitionState = core.state.coalitions[0]
	var head: PlayerState = core.state.players[coalition.head]
	var member: PlayerState = core.state.players[coalition.members[0]]
	member.resources["gold"] = 500
	var before: int = head.resources["gold"]
	Coalitions.collect_tribute(core.content, core.state, [GameEvent.make(GameEvent.INCOME, {"player": member.id, "income": {"gold": 100}})])
	assert_eq(head.resources["gold"], before + 5, "5% of 100")
	assert_eq(member.resources["gold"], 495)
	var favor: int = head.favor
	Imperium.gain_favor(core.content, core.state, member, 60, "decree")
	assert_eq(head.favor, favor + 3, "5% of the decree's 60")


func test_the_senate_rewards_who_came_and_punishes_who_did_not() -> void:
	var core: GameCore = _game()
	var me: PlayerState = core.state.players[0]
	var lord: PlayerState = _empire(core)
	var def: SenateDef = _senate(core)
	Imperium.gain_favor(core.content, core.state, me, 300, "debug")
	Senate.meet(core.content, core.state, lord, def)
	assert_eq(me.favor, 270, "far away: 30 favor lost")
	assert_eq(me.missed_senate, 1)
	Senate.meet(core.content, core.state, lord, def)
	assert_eq(Imperium.rank_of(core.content, core.state, me), 3, "twice in a row: a rank lost on top")
	Senate.meet(core.content, core.state, lord, def)
	assert_true(me.noble, "three times: the title")
	var other: GameCore = _game()
	var palace: WorldPos = Senate.places_of(other.state, _empire(other), def)[0]
	var leader: ArmyState = other.state.armies_of(0)[0]
	leader.pos = WorldPos.at(palace.world, palace.cell + Vector2i(-2, 0))
	assert_true(Senate.leader_at_senate(other.content, other.state, _empire(other), def, other.state.players[0]),
		"next to the Capitolum's block")
	Senate.meet(other.content, other.state, _empire(other), def)
	assert_eq(other.state.players[0].favor, 20)


func test_tax_relief_the_senate_passes_lowers_the_tax() -> void:
	var core: GameCore = _game()
	var lord: PlayerState = _empire(core)
	var def: SenateDef = _senate(core)
	var veto: int = def.veto
	def.veto = 0
	lord.proposal = "tax_relief"
	core.state.players[0].vote = "against"
	var events: Array[GameEvent] = Senate.meet(core.content, core.state, lord, def)
	def.veto = veto
	var met: GameEvent = events[events.size() - 1]
	assert_eq(DictRead.get_string(met.data, "outcome"), "passed", "the NPC senators vote for relief")
	assert_eq(Imperium.tax_percent(core.content, core.state, core.state.players[0]), 20)
	core.state.turn = lord.relief_until
	assert_eq(Imperium.tax_percent(core.content, core.state, core.state.players[0]), 30, "until it runs out")


func test_an_npc_senator_feuds_with_a_weak_fellow_nearby() -> void:
	var core: GameCore = _game()
	var feuder: PlayerState = null
	var victim: PlayerState = null
	for senator: PlayerState in _npc_senators(core):
		if Coalitions.of(core.state, senator.id) == null:
			feuder = senator
	var home: WorldPos = core.state.sites[feuder.home_site].pos
	for senator: PlayerState in _npc_senators(core):
		if senator != feuder and (victim == null or _gap(core.state.sites[senator.home_site].pos, home)
				< _gap(core.state.sites[victim.home_site].pos, home)):
			victim = senator
	var faction: FactionDef = core.content.get_faction("npc_senator")
	var villa: SiteState = core.state.sites[victim.home_site]
	var defenders: Array[ArmyState] = core.state.armies_at(villa.pos)
	if _gap(villa.pos, home) > faction.feud_within:
		# The nearest villa is out of reach on this map: bring it closer.
		villa.pos = WorldPos.at(home.world, home.cell + Vector2i(faction.feud_within, 0))
		for army: ArmyState in defenders:
			army.pos = villa.pos.duplicate_pos()
	for army: ArmyState in defenders:
		army.units.resize(1)
	var target: SiteState = NpcSenators.feud_target(core.content, core.state, feuder, faction)
	assert_not_null(target, "a weakly held villa nearby")
	if target != null:
		assert_ne(target.owner, feuder.id)


func test_striking_back_at_a_feud_is_not_counted_as_damage() -> void:
	var core: GameCore = _game()
	var feuder: PlayerState = _npc_senators(core)[0]
	feuder.feud_against = 0
	feuder.feud_began = core.state.turn
	var units: Array[Dictionary] = [{"uid": 7, "def": "legionary", "side": Battle.DEFENDER}]
	var battle: GameEvent = GameEvent.make(GameEvent.BATTLE, {"owners": [0, feuder.id], "winner": Battle.ATTACKER, "units": units, "dead": [7]})
	Imperium.record_damage(core.content, core.state, [battle])
	assert_eq(Imperium.ledger_total(core.content, core.state, core.state.players[0]), 0)
	feuder.feud_began = core.state.turn - 12
	Imperium.record_damage(core.content, core.state, [battle])
	assert_gt(Imperium.ledger_total(core.content, core.state, core.state.players[0]), 0, "a year after the feud began it counts again")


func test_an_ai_senator_heads_for_the_senate_when_it_meets_soon() -> void:
	var core: GameCore = _game()
	var army: ArmyState = core.state.armies_of(0)[0]
	var lord: PlayerState = _empire(core)
	var graph: Pathfinder.Graph = MovementRules.graph_of(core.content, core.state)
	var far: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), ConquestBot.WHOLE_MAP,
		MovementRules.blocked_for(core.content, core.state, 0))
	assert_eq(ConquestBot._senate_goal(core, 0, army, far), ConquestBot.NOWHERE, "24 months away")
	lord.senate_at = core.state.turn + 1
	var goal: Vector3i = ConquestBot._senate_goal(core, 0, army, far)
	assert_ne(goal, ConquestBot.NOWHERE)


func test_coalitions_and_the_senate_are_saved() -> void:
	var core: GameCore = _game()
	var saved: GameState = GameState.from_dict(core.state.to_dict())
	assert_eq(saved.coalitions.size(), 2)
	assert_eq(saved.coalitions[0].to_dict(), core.state.coalitions[0].to_dict())
	var lord: PlayerState = _empire(core)
	assert_eq([saved.players[lord.id].senate_at, saved.players[lord.id].proposal], [lord.senate_at, lord.proposal])
	assert_eq(saved.players[3].home_site, core.state.players[3].home_site)


func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y))
