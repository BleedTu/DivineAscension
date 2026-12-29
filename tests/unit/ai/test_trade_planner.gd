extends GutTest
## Computer players and trade ([TradePlanner]): a market near home, and caravans from it.


func _game() -> GameCore:
	var setup: GameSetup = GameSetup.create(5, TestFixtures.content().world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "dawn_covenant", true).add_seat("B", "dusk_conclave", true)
	return GameCore.new_game(TestFixtures.content(), setup)


func test_a_rich_one_builds_a_market_and_sends_caravans() -> void:
	var core: GameCore = _game()
	var player: PlayerState = core.state.players[0]
	var home: SiteState = core.state.get_site(player.home_site)
	TestFixtures.add_army(core, 0, home.pos.cell, {"dawn_herald": 1, "dawn_swordsman": 40})
	var raised: int = 0
	var market: SiteState = null
	for _month: int in 24:
		for good: String in ["gold", "wood", "stone", "iron", "food"]:
			player.resources[good] = 900
		for event: GameEvent in ConquestBot.play_turn(core, 0, true):
			raised += 1 if event.type == GameEvent.CARAVAN_RAISED else 0
		for site: SiteState in core.state.sites_of(0):
			market = site if core.content.get_site(site.def_id).market else market
		if raised > 0:
			break
		core.submit(EndTurnCommand.create(1))
	assert_not_null(market)
	assert_gt(raised, 0)
	if market != null:
		assert_lte(maxi(absi(market.pos.cell.x - home.pos.cell.x), absi(market.pos.cell.y - home.pos.cell.y)), TradePlanner.NEAR)


func test_it_saves_for_the_first_caravan_only() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppp", "pppp"]))
	assert_true(TradePlanner.saves_for(core, 0).is_empty(), "no market")
	var market: SiteState = TestFixtures.add_site(core, "market", Vector2i(1, 0), 0)
	assert_eq(TradePlanner.saves_for(core, 0), core.content.guild.trade.cost)
	core.state.players[0].resources = {"gold": 310, "wood": 50}
	assert_eq(TradePlanner.outfit(core, 0).size(), 1)
	assert_eq(Merchants.caravans_of(core.content, core.state, market), 1)
	assert_true(TradePlanner.saves_for(core, 0).is_empty())
	core.state.players[0].resources = {"gold": 310, "wood": 50}
	assert_eq(TradePlanner.outfit(core, 0).size(), 0, "more only with gold to spare")
