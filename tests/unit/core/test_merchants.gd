extends GutTest
## Merchants ([Merchants]): the guild and its journeys, who gets paid, who is banned, players' own caravans, and robbers.

var core: GameCore
var state: GameState
var content: ContentDB
var guild: PlayerState


func before_each() -> void:
	content = TestFixtures.content()


## A land of [param rows] with a seat for the guild.
func _on(rows: PackedStringArray) -> void:
	core = TestFixtures.arena(rows)
	state = core.state
	state.roaming = true
	state.worlds[0].def_id = content.guild.worlds[0]
	guild = PlayerState.new()
	guild.id = state.players.size()
	guild.name = "Guild"
	guild.faction_id = content.guild.id
	guild.npc = true
	guild.is_ai = true
	guild.resources = {"gold": 1000}
	state.players.append(guild)


func _caravan(at: Vector2i, home: SiteState, holder: int = -1, band: String = "guild_caravan") -> ArmyState:
	var army: ArmyState = NpcFactions.raise(content, state, guild.id if holder < 0 else holder, WorldPos.at(0, at), {"merchant": 1, "caravan_guard": 6})
	army.band = BandState.create(band, home.id, BandState.REST)
	army.band.idle = 1
	army.rest(content)
	return army


func _months(count: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for _month: int in count:
		events.append_array(Merchants.month_passed(content, state))
		for army: ArmyState in state.all_armies():
			army.rest(content)
		state.turn += 1
	return events


func _of(events: Array[GameEvent], type: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type)


func _gold(player: int) -> int:
	return state.players[player].resources["gold"] if state.players[player].resources.has("gold") else 0


func test_the_guild_is_there_with_its_island_and_only_then() -> void:
	for regions: bool in [true, false]:
		var setup: GameSetup = TestFixtures.two_humans(7)
		setup.map_size = 64
		setup.regions = regions
		var game: GameCore = GameCore.new_game(content, setup)
		var seat: PlayerState = Merchants.seat_of(content, game.state)
		assert_eq(seat != null, regions, "without islands no guild")
		if seat == null:
			continue
		assert_eq(Relations.level(content, game.state, 0, seat.id), Relations.NEUTRAL)
		var ports: Array[SiteState] = game.state.sites_of(seat.id)
		assert_gt(ports.size(), 0)
		for port: SiteState in ports:
			assert_eq(port.def_id, "free_port")
		var travelling: Array[ArmyState] = game.state.armies_of(seat.id, true).filter(func(army: ArmyState) -> bool: return Merchants.are(content, army))
		assert_gt(travelling.size(), 3, "spread all over the land")
		assert_true(travelling.any(func(army: ArmyState) -> bool: return army.count_of("merchant_ship") == 1), "and at sea")
		var again: GameState = GameState.from_dict(game.state.to_dict())
		assert_eq(again.checksum(), game.state.checksum())


func test_both_places_are_paid() -> void:
	_on(PackedStringArray(["pppppppppppp", "pppppppppppp"]))
	var from: SiteState = TestFixtures.add_site(core, "town", Vector2i(1, 0), 0)
	var to: SiteState = TestFixtures.add_site(core, "village", Vector2i(10, 0), 1)
	var army: ArmyState = _caravan(Vector2i(1, 1), from)
	var before: Vector2i = Vector2i(_gold(0), _gold(1))
	_months(1)
	assert_eq(army.band.errand, BandState.TRADE)
	assert_eq(army.band.mark, to.id)
	assert_gt(army.band.goods["gold"], 0, "loaded")
	var events: Array[GameEvent] = _months(3)
	assert_eq(_of(events, GameEvent.MERCHANTS_PAID).size(), 2)
	assert_eq(Vector2i(_gold(0), _gold(1)) - before, Vector2i(content.guild.trade.pays["town"], content.guild.trade.pays["village"]))
	assert_eq(army.band.home, to.id, "from here it goes on")
	assert_gt(guild.resources["gold"], 1000)


func test_they_stay_away_from_enemies() -> void:
	_on(PackedStringArray(["pppppppppppp", "pppppppppppp"]))
	var from: SiteState = TestFixtures.add_site(core, "town", Vector2i(1, 0), 0)
	TestFixtures.add_site(core, "town", Vector2i(10, 0), 1)
	var army: ArmyState = _caravan(Vector2i(1, 1), from)
	Relations.set_level(content, state, guild.id, 1, Relations.HOSTILE)
	_months(3)
	assert_eq(army.band.errand, BandState.REST)
	Relations.set_level(content, state, guild.id, 1, Relations.NEUTRAL)
	_months(1)
	assert_eq(army.band.errand, BandState.TRADE)


func test_whoever_takes_their_island_never_trades_with_them_again() -> void:
	_on(PackedStringArray(["pppppppppppp", "pppppppppppp"]))
	var port: SiteState = TestFixtures.add_site(core, "free_port", Vector2i(5, 0), guild.id)
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(10, 0), 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(4, 0), {"dawn_herald": 1, "dawn_swordsman": 5})
	assert_false(Merchants.banned(content, state, 0))
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, port.pos))
	assert_eq(port.owner, 0)
	assert_eq(_of(result.events, GameEvent.MERCHANTS_BANNED).size(), 1)
	assert_true(Merchants.banned(content, state, 0))
	assert_false(Merchants.banned(content, state, 1))
	Relations.set_level(content, state, guild.id, 0, Relations.NEUTRAL)
	assert_false(Merchants.welcome(content, state, guild.id, town), "peace does not change it")
	assert_eq(PlayerState.from_dict(guild.to_dict()).barred, [0] as Array[int])


func test_ships_go_from_coast_to_coast() -> void:
	_on(PackedStringArray(["~~~~~~~~~~~~~~", "~p~~~~~~~~~~p~", "~~~~~~~~~~~~~~"]))
	var from: SiteState = TestFixtures.add_site(core, "town", Vector2i(1, 1), 0)
	var to: SiteState = TestFixtures.add_site(core, "town", Vector2i(12, 1), 1)
	var ship: ArmyState = NpcFactions.raise(content, state, guild.id, WorldPos.at(0, Vector2i(2, 1)), content.guild.trade.ships.units)
	ship.band = BandState.create("guild_ship", from.id, BandState.REST)
	ship.band.idle = 1
	ship.rest(content)
	var events: Array[GameEvent] = _months(5)
	assert_eq(_of(events, GameEvent.MERCHANTS_PAID).size(), 2)
	assert_eq(ship.band.home, to.id)
	assert_true(Ships.on_water(content, state, ship.pos))


func test_a_market_sends_caravans_that_bring_gold_home() -> void:
	_on(PackedStringArray(["pppppppppppp", "pppppppppppp"]))
	var market: SiteState = TestFixtures.add_site(core, "market", Vector2i(1, 0), 0)
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(10, 0))
	# The guild cannot afford any of its own.
	guild.resources = {"gold": 0}
	state.players[0].resources = {"gold": 100, "wood": 100}
	assert_false(core.submit(RaiseCaravanCommand.create(0, town.id)).ok, "only at a market of one's own")
	assert_false(core.submit(RaiseCaravanCommand.create(0, market.id)).ok, "too poor")
	state.players[0].resources = {"gold": 5000, "wood": 500}
	assert_true(core.submit(RaiseCaravanCommand.create(0, market.id)).ok)
	assert_eq(_gold(0), 5000 - content.guild.trade.cost["gold"])
	var army: ArmyState = state.armies_of(0, true)[0]
	assert_true(army.leaderless(), "nobody orders it about")
	var before: int = _gold(0)
	var events: Array[GameEvent] = _months(6)
	assert_eq(_of(events, GameEvent.CARAVAN_HOME).size(), 1)
	assert_eq(_gold(0) - before, Merchants.earns(content, market.pos, town))
	for _more: int in content.guild.trade.own.most - 1:
		assert_true(core.submit(RaiseCaravanCommand.create(0, market.id)).ok)
	assert_false(core.submit(RaiseCaravanCommand.create(0, market.id)).ok, "a market has only so many")


func test_without_a_market_they_are_gone_and_bring_what_they_have() -> void:
	_on(PackedStringArray(["pppppppppppp", "pppppppppppp"]))
	var market: SiteState = TestFixtures.add_site(core, "market", Vector2i(1, 0), 0)
	var army: ArmyState = _caravan(Vector2i(6, 1), market, 0, "own_caravan")
	army.band.errand = BandState.HOME
	army.band.goods = {"gold": 33}
	market.owner = 1
	var before: int = _gold(0)
	_months(1)
	assert_false(state.armies.has(army.id))
	assert_eq(_gold(0) - before, 33)


func test_whoever_robs_them_takes_the_goods_and_makes_an_enemy() -> void:
	_on(PackedStringArray(["pppppppppppp", "pppppppppppp"]))
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(1, 0))
	var caravan: ArmyState = _caravan(Vector2i(6, 1), town)
	caravan.band.goods = {"gold": 50}
	var robber: ArmyState = TestFixtures.add_army(core, 0, Vector2i(7, 1), {"dawn_herald": 1, "dawn_swordsman": 30})
	var before: int = _gold(0)
	var events: Array[GameEvent] = ConquestRules.attack(content, state, [robber] as Array[ArmyState], caravan.pos.duplicate_pos())
	assert_eq(_of(events, GameEvent.BAND_ROBBED).size(), 1)
	assert_eq(_gold(0) - before, 50)
	assert_true(Relations.at_war(content, state, 0, guild.id))
	assert_false(Merchants.banned(content, state, 0), "that they forgive in time")


func test_bandits_go_for_merchants() -> void:
	_on(PackedStringArray(["pppppppppppp", "pppppppppppp"]))
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(11, 0))
	var caravan: ArmyState = _caravan(Vector2i(6, 1), town)
	var bandits: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(3, 1), {"bandit": 30})
	bandits.band = BandState.create("bandits", -1, BandState.RAID)
	bandits.rest(content)
	var eyes: Eyes = Eyes.of_army(content, state, bandits, 0)
	var prize: WorldPos = Bands._merchants_near(content, state, bandits, content.bands["bandits"], eyes)
	assert_not_null(prize)
	assert_true(prize != null and prize.equals(caravan.pos))
	bandits.units = bandits.units.slice(0, 2)
	assert_null(Bands._merchants_near(content, state, bandits, content.bands["bandits"], eyes), "two do not dare it")
