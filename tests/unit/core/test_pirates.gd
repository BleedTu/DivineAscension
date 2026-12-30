extends GutTest
## Pirates ([Pirates]): voyages, robbery at sea and ashore, captives, and the deals one can make with them ([PirateDealCommand], [AtoneCommand]).

var core: GameCore
var state: GameState
var content: ContentDB
var seat: PlayerState
var rules: PiracyDef


func before_each() -> void:
	content = TestFixtures.content()
	rules = content.pirates.piracy


func _seat(faction: FactionDef) -> PlayerState:
	var made: PlayerState = PlayerState.new()
	made.id = state.players.size()
	made.name = faction.name
	made.faction_id = faction.id
	made.npc = true
	made.is_ai = true
	made.resources = {"gold": 500}
	state.players.append(made)
	return made


## A land of [param rows] ("~" the open sea, also around the rim) with a seat for the pirates and a cove at [param cove].
func _on(rows: PackedStringArray, cove: Vector2i) -> SiteState:
	core = TestFixtures.arena(rows)
	state = core.state
	state.roaming = true
	state.turn = 20
	state.worlds[0].def_id = content.pirates.worlds[0]
	seat = _seat(content.pirates)
	var port: SiteState = TestFixtures.add_site(core, "pirate_port", cove, seat.id)
	Pirates._growl(content, state, seat)
	return port


func _fleet(at: Vector2i, home: SiteState, errand: String = BandState.RAID) -> ArmyState:
	var units: Dictionary[String, int] = rules.crew.duplicate()
	units[rules.ship] = 1
	var army: ArmyState = NpcFactions.raise(content, state, seat.id, WorldPos.at(0, at), units)
	army.band = BandState.create(rules.band, home.id, errand)
	army.rest(content)
	return army


func _months(count: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for _month: int in count:
		events.append_array(ConquestRules.resolve_attacks(content, state))
		events.append_array(Pirates.month_passed(content, state))
		state.turn += 1
		for army: ArmyState in state.all_armies():
			army.rest(content)
	return events


func _of(events: Array[GameEvent], type: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type)


func _gold(player: int) -> int:
	return state.players[player].resources["gold"] if state.players[player].resources.has("gold") else 0


func test_they_are_there_with_their_islands_and_at_war_with_everybody() -> void:
	for regions: bool in [true, false]:
		var setup: GameSetup = TestFixtures.two_humans(7)
		setup.map_size = 64
		setup.regions = regions
		var game: GameCore = GameCore.new_game(content, setup)
		var them: PlayerState = Pirates.seat_of(content, game.state)
		assert_eq(them != null, regions, "without islands no pirates")
		if them == null:
			continue
		var coves: Array[SiteState] = Pirates.coves_of(content, game.state, them)
		assert_gt(coves.size(), 0)
		assert_eq(Pirates.fleets_of(content, game.state, them).size(), coves.size(), "a fleet for each cove")
		assert_true(Relations.at_war(content, game.state, 0, them.id))
		assert_true(Relations.at_war(content, game.state, Merchants.seat_of(content, game.state).id, them.id))
		var again: GameState = GameState.from_dict(game.state.to_dict())
		assert_eq(again.checksum(), game.state.checksum())


func test_merchants_at_sea_are_robbed_and_the_loot_comes_home() -> void:
	var port: SiteState = _on(PackedStringArray(["~~~~~~~~~~~~", "~pp~~~~~~~~~", "~~~~~~~~~~~~", "~~~~~~~~~~~~"]), Vector2i(1, 1))
	var guild: PlayerState = _seat(content.guild)
	Pirates._growl(content, state, seat)
	var fleet: ArmyState = _fleet(Vector2i(0, 1), port, BandState.REST)
	fleet.band.idle = 1
	var prey: ArmyState = NpcFactions.raise(content, state, guild.id, WorldPos.at(0, Vector2i(9, 2)), {"merchant": 1, "merchant_ship": 1})
	prey.band = BandState.create("guild_ship", port.id, BandState.REST)
	prey.band.goods = {"gold": 77}
	var gold: int = _gold(seat.id)
	var events: Array[GameEvent] = []
	for _month: int in 6:
		if fleet.band.goods.is_empty():
			events.append_array(_months(1))
	assert_null(state.get_army(prey.id), "beaten")
	assert_eq(_of(events, GameEvent.SHIP_SUNK).size(), 1, "they keep no merchant ships")
	assert_eq(_of(events, GameEvent.BAND_ROBBED).size(), 1)
	assert_eq(fleet.band.goods, {"gold": 77} as Dictionary[String, int])
	fleet.units = fleet.units.slice(0, 5) + fleet.units.filter(func(unit: UnitState) -> bool: return unit.def_id == rules.ship)
	gold = _gold(seat.id)
	while fleet.band.errand != BandState.REST and state.turn < 40:
		_months(1)
	assert_eq(fleet.band.errand, BandState.REST)
	assert_true(fleet.band.goods.is_empty())
	assert_eq(_gold(seat.id), gold + 77)
	_months(1)
	assert_gte(fleet.count_of("pirate"), rules.crew["pirate"], "it pays for the fallen")
	assert_lt(_gold(seat.id), gold + 77)


func test_they_go_ashore_plunder_and_leave_again() -> void:
	var port: SiteState = _on(PackedStringArray(["~~~~~~~~~~~~", "~p~~~~ppppp~", "~~~~~~ppppp~", "~~~~~~~~~~~~"]), Vector2i(1, 1))
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(8, 1), 0)
	var fleet: ArmyState = _fleet(Vector2i(2, 1), port)
	fleet.band.mark = town.id
	var gold: int = _gold(0)
	var landed: bool = false
	var events: Array[GameEvent] = []
	for _month: int in 12:
		events.append_array(_months(1))
		landed = landed or fleet.band.ships != null
		if fleet.band.errand == BandState.REST:
			break
	assert_true(landed)
	var raids: Array[GameEvent] = _of(events, GameEvent.SITE_RAIDED)
	assert_eq(raids.size(), 1)
	assert_eq(gold - _gold(0), mini(rules.takes["gold"] * 25, gold))
	assert_eq(town.owner, 0, "they do not stay")
	assert_eq(fleet.band.errand, BandState.REST, "home again")
	assert_eq(fleet.count_of(rules.ship), 1, "with their ship")
	assert_eq(state.armies_of(seat.id, true).size(), 1, "nothing left behind")


func test_without_ships_they_become_bandits() -> void:
	var port: SiteState = _on(PackedStringArray(["~~~~~~~~~~", "~p~~pppp~~", "~~~~~~~~~~"]), Vector2i(1, 1))
	var fleet: ArmyState = _fleet(Vector2i(5, 1), port)
	fleet.units = fleet.units.filter(func(unit: UnitState) -> bool: return unit.def_id != rules.ship)
	fleet.band.ships = WorldPos.at(0, Vector2i(5, 0))
	_months(1)
	assert_true(state.armies_of(seat.id, true).is_empty())
	var bandits: Array[ArmyState] = []
	bandits.assign(state.roaming_armies())
	assert_eq(bandits.size(), 1)
	assert_eq(bandits[0].band.def_id, "bandits")


func test_tribute_buys_two_years() -> void:
	var port: SiteState = _on(PackedStringArray(["~~~~~~~~", "~p~~ppp~", "~~~~~~~~"]), Vector2i(1, 1))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(5, 1), 0)
	var fleet: ArmyState = _fleet(Vector2i(2, 1), port, BandState.REST)
	assert_gt(Pirates._worth(content, state, seat, village), 0)
	state.players[0].resources["gold"] = 1000
	var price: int = rules.tribute + rules.per_site * state.sites_of(0).size()
	var deal: PirateDealCommand = PirateDealCommand.create(0, PirateDealCommand.TRIBUTE)
	assert_true(core.submit(deal).ok)
	assert_eq(_gold(0), 1000 - price)
	assert_false(deal.validate(content, state).ok, "not twice")
	assert_eq(Pirates._worth(content, state, seat, village), 0, "left alone")
	assert_false(Relations.at_war(content, state, 0, seat.id))
	state.turn += 24
	assert_eq(_of(Pirates.month_passed(content, state), GameEvent.PIRATES_BACK).size(), 0, "24 months")
	state.turn += 1
	fleet.band.idle = 5
	var back: Array[GameEvent] = _of(Pirates.month_passed(content, state), GameEvent.PIRATES_BACK)
	assert_eq(back.size(), 1)
	assert_true(Relations.at_war(content, state, 0, seat.id), "and they are back")
	assert_gt(Pirates._worth(content, state, seat, village), 0)


func test_who_breaks_the_peace_loses_it() -> void:
	_on(PackedStringArray(["~~~~~~~~", "~p~~ppp~", "~~~~~~~~"]), Vector2i(1, 1))
	state.players[0].resources["gold"] = 1000
	assert_true(core.submit(PirateDealCommand.create(0, PirateDealCommand.TRIBUTE)).ok)
	Relations.hostile_act(content, state, 0, seat.id, 10)
	var back: Array[GameEvent] = _of(Pirates.month_passed(content, state), GameEvent.PIRATES_BACK)
	assert_eq(back.size(), 1)
	assert_true(DictRead.get_bool(back[0].data, "broken"))
	assert_true(seat.tributes.is_empty())


func test_hired_against_an_enemy_no_stronger_than_they_are() -> void:
	var port: SiteState = _on(PackedStringArray(["~~~~~~~~~~", "~p~~pppp~~", "~~~~~~~~~~"]), Vector2i(1, 1))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(5, 1), 1)
	state.players[0].resources["gold"] = 5000
	var deal: PirateDealCommand = PirateDealCommand.create(0, PirateDealCommand.HIRE, 1)
	var fleet: ArmyState = _fleet(Vector2i(2, 1), port, BandState.REST)
	var cheap: int = Pirates.hire_price(content, state, 1)
	var guards: ArmyState = TestFixtures.add_army(core, 1, Vector2i(7, 1), {"dawn_herald": 1, "dawn_swordsman": 3})
	assert_gt(Pirates.hire_price(content, state, 1), cheap, "the stronger the dearer")
	assert_true(deal.validate(content, state).ok, deal.validate(content, state).reason)
	guards.join(content.get_unit("dawn_swordsman"), state.new_ids(200), 200)
	assert_false(deal.validate(content, state).ok, "too strong")
	state.remove_army(guards.id)
	assert_true(core.submit(deal).ok)
	assert_true(Pirates.spares(state, seat, 0), "not their employer")
	assert_false(PirateDealCommand.create(0, PirateDealCommand.HIRE, 1).validate(content, state).ok, "one job at a time")
	fleet.band.idle = 1
	assert_gt(_of(_months(8), GameEvent.SITE_RAIDED).filter(func(event: GameEvent) -> bool: return event.data["site"] == village.id).size(), 0)
	state.turn += 12
	_months(1)
	assert_false(Pirates.at_work(state, seat))


func test_captives_are_dragged_off_sold_and_freed() -> void:
	var setup: GameSetup = GameSetup.create(7, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("Senator", "senator", false)
	setup.add_seat("Dawn", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	seat = Pirates.seat_of(content, state)
	var cove: SiteState = Pirates.coves_of(content, state, seat)[0]
	var home: SiteState = state.get_site(state.players[1].home_site)
	var region: RegionMap.Region = Population.region_at(state, home.pos)
	var before: int = region.free_people()
	var fleet: ArmyState = Pirates.fleets_of(content, state, seat)[0]
	var raid: GameEvent = Pirates.plunder(content, state, fleet, home)[0]
	var dragged: int = raid.data["people"]
	assert_gt(dragged, 0)
	assert_eq(region.free_people(), before - dragged)
	assert_eq(Horde.count(fleet.band.captives), dragged)
	Horde._deliver(fleet, cove)
	assert_eq(Pirates.for_sale(content, state, seat), dragged)
	state.players[1].resources["gold"] = 1000
	assert_false(PirateDealCommand.create(1, PirateDealCommand.SLAVES).validate(content, state).ok, "they keep none")
	state.players[0].resources["gold"] = rules.price * 3
	var mine: RegionMap.Region = Population.region_at(state, state.get_site(state.players[0].home_site).pos)
	var slaves: int = mine.free["slave"] if mine.free.has("slave") else 0
	assert_true(core.submit(PirateDealCommand.create(0, PirateDealCommand.SLAVES)).ok)
	assert_eq(mine.free["slave"], slaves + 3)
	assert_eq(_gold(0), 0)
	var left: int = Pirates.for_sale(content, state, seat)
	assert_eq(left, dragged - 3)
	Pirates._sell(content, state, seat, [cove])
	assert_lt(Pirates.for_sale(content, state, seat), left, "some go far away")
	left = Pirates.for_sale(content, state, seat)
	var taker: ArmyState = NpcFactions.raise(content, state, 1, cove.pos, {"dawn_herald": 1})
	assert_eq(_of(ConquestRules.enter(content, state, taker), GameEvent.CAPTIVES_FREED).size(), 1 if left > 0 else 0)


func test_a_cult_gets_captives_and_no_slaves() -> void:
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("Cult", "sunken_cult", false)
	setup.add_seat("Dawn", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	seat = Pirates.seat_of(content, state)
	Pirates.coves_of(content, state, seat)[0].captives = {"human": 20}
	var home: SiteState = state.get_site(state.players[0].home_site)
	var held: int = Horde.count(home.captives)
	state.players[0].resources["gold"] = rules.price * 8
	assert_true(core.submit(PirateDealCommand.create(0, PirateDealCommand.SLAVES)).ok)
	assert_eq(Horde.count(home.captives), held + 8)
	assert_eq(_gold(0), 0)
	assert_eq(Pirates.for_sale(content, state, seat), 12)


func test_when_all_their_ports_are_gone_they_come_back_after_years() -> void:
	var setup: GameSetup = GameSetup.create(7, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "senator", false)
	setup.add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	seat = Pirates.seat_of(content, state)
	for cove: SiteState in Pirates.coves_of(content, state, seat):
		cove.owner = 0
	for army: ArmyState in state.armies_of(seat.id, true).duplicate():
		state.remove_army(army.id)
	seat.resources["gold"] = 0
	assert_true(_of(Pirates.month_passed(content, state), GameEvent.PIRATES_RETURNED).is_empty())
	assert_between(seat.cove_at - state.turn, rules.returns.x, rules.returns.y)
	assert_false(PirateDealCommand.create(0, PirateDealCommand.TRIBUTE).validate(content, state).ok, "nobody to pay")
	state.turn = seat.cove_at - 1
	assert_true(_of(Pirates.month_passed(content, state), GameEvent.PIRATES_RETURNED).is_empty())
	state.turn += 1
	assert_eq(_of(Pirates.month_passed(content, state), GameEvent.PIRATES_RETURNED).size(), 1)
	var coves: Array[SiteState] = Pirates.coves_of(content, state, seat)
	assert_eq(coves.size(), 1)
	assert_gt(Ships.wet_sides(content, state, coves[0].pos), 0, "by the sea")
	assert_gt(state.armies_at(coves[0].pos).size(), 0, "guarded")
	Pirates.month_passed(content, state)
	assert_eq(Pirates.fleets_of(content, state, seat).size(), 1, "and they sail again")


func test_the_merchants_forgive_for_gold_and_their_port() -> void:
	_on(PackedStringArray(["~~~~~~~~", "~p~~ppp~", "~~~~~~~~"]), Vector2i(1, 1))
	var guild: PlayerState = _seat(content.guild)
	var port: SiteState = TestFixtures.add_site(core, "free_port", Vector2i(5, 1), 0)
	assert_false(AtoneCommand.create(0).validate(content, state).ok, "nothing to forgive")
	guild.barred.append(0)
	state.players[0].resources["gold"] = 3100
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(5, 1), {"dawn_herald": 1})
	assert_false(AtoneCommand.create(0).validate(content, state).ok, "the army must leave")
	state.remove_army(army.id)
	assert_true(core.submit(AtoneCommand.create(0)).ok)
	assert_eq(port.owner, guild.id)
	assert_false(Merchants.banned(content, state, 0))
	assert_eq(_gold(0), 100)


func test_deals_and_fleets_survive_a_save() -> void:
	var port: SiteState = _on(PackedStringArray(["~~~~~~", "~p~~~~", "~~~~~~"]), Vector2i(1, 1))
	var fleet: ArmyState = _fleet(Vector2i(2, 1), port)
	fleet.band.ships = WorldPos.at(0, Vector2i(3, 1))
	seat.tributes[0] = 44
	seat.hired_by = 0
	seat.hired_against = 1
	seat.hired_until = 30
	var again: GameState = GameState.from_dict(state.to_dict())
	assert_eq(again.checksum(), state.checksum())
	assert_eq(again.players[seat.id].tributes[0], 44)
	assert_eq(again.players[seat.id].hired_against, 1)
	assert_true(again.get_army(fleet.id).band.ships.equals(fleet.band.ships))
	for command: Command in [PirateDealCommand.create(0, PirateDealCommand.HIRE, 1), AtoneCommand.create(1)] as Array[Command]:
		assert_eq(CommandCodec.from_dict(command.to_dict()).to_dict(), command.to_dict())
