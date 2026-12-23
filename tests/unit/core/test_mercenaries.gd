extends GutTest
## Raising levies on farmland sites, and mercenaries: offers rolled each month for every player, hired once at a
## citadel into the army there (a hired commander leads a new army).

const ROWS: PackedStringArray = ["pppppp", "pppppp", "pppppp"]

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(ROWS)


func _cast(army: ArmyState, ritual: String) -> CommandResult:
	return core.submit(CastRitualCommand.create(army.owner, army.id, ritual))


func _count(army: ArmyState, unit_id: String) -> int:
	var total: int = 0
	for unit: UnitState in army.units:
		if unit.def_id == unit_id:
			total += 1
	return total


func test_levies_are_raised_on_your_village_for_gold_and_a_month_of_movement() -> void:
	TestFixtures.add_site(core, "village", Vector2i(1, 1), 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	var gold: int = core.state.players[0].resources["gold"]
	assert_true(_cast(army, "raise_levies").ok)
	assert_eq(_count(army, "levy"), 6)
	assert_eq(core.state.players[0].resources["gold"], gold - 15)
	assert_eq(army.ap, 0)
	assert_false(_cast(army, "raise_levies").ok, "no movement left")


func test_levies_need_a_farmland_site_you_hold() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	assert_false(_cast(army, "raise_levies").ok, "open ground")
	var mine: SiteState = TestFixtures.add_site(core, "mine", Vector2i(1, 1), 0)
	assert_false(_cast(army, "raise_levies").ok, "a mine has no peasants")
	core.state.sites.erase(mine.id)
	TestFixtures.add_site(core, "farm", Vector2i(1, 1), 1)
	assert_false(_cast(army, "raise_levies").ok, "someone else's farm")
	TestFixtures.add_site(core, "hamlet", Vector2i(2, 1), 0)
	var walker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 1), {"dawn_herald": 1})
	walker.walk(1)
	assert_false(_cast(walker, "raise_levies").ok, "it takes the whole month's movement")
	walker.rest(core.content)
	assert_true(_cast(walker, "raise_levies").ok)
	assert_eq(_count(walker, "levy"), 4, "a hamlet gives fewer")


func test_every_commander_may_raise_levies_but_levies_cannot_be_recruited() -> void:
	var ritual: RitualDef = core.content.get_ritual("raise_levies")
	assert_true(ritual.any_commander)
	for faction_id: String in core.content.faction_order:
		assert_false(core.content.get_faction(faction_id).recruits.has("levy"))
		for hired_only: String in ["silver_knight", "captain", "court_mage", "frost_wizard"]:
			assert_false(core.content.get_faction(faction_id).recruits.has(hired_only), "%s only as a mercenary" % hired_only)
	assert_false(core.content.get_faction("dawn_covenant").recruits.has("dawn_herald"), "the herald is the faction's hero")


func test_silver_knights_come_in_three_offers() -> void:
	var chances: Dictionary[int, int] = {}
	for offer: MercenaryDef in core.content.mercenaries_for("dawn_covenant"):
		if offer.unit == "silver_knight":
			chances[offer.count] = offer.chance
	assert_eq(chances, {1: 20, 2: 10, 5: 4} as Dictionary[int, int])


func test_offers_are_rolled_each_month_for_every_player_and_leave_the_game_dice_alone() -> void:
	core.state.players[1].is_ai = true
	var seen: Dictionary[String, int] = {}
	var ai_offers: int = 0
	for month: int in 60:
		var position: Dictionary = core.state.rng.to_dict()
		var events: Array[GameEvent] = Mercenaries.roll_offers(core.content, core.state)
		assert_eq(core.state.rng.to_dict(), position, "the game's own dice do not move")
		ai_offers += core.state.players[1].offers.size()
		var offers: PackedStringArray = core.state.players[0].offers
		for offer_id: String in offers:
			assert_eq(offers.count(offer_id), 1, "each offer at most once a month")
			seen[offer_id] = (seen[offer_id] if seen.has(offer_id) else 0) + 1
		var with_offers: int = (0 if offers.is_empty() else 1) + (0 if core.state.players[1].offers.is_empty() else 1)
		assert_eq(events.size(), with_offers, "an event for each player with offers")
		core.state.turn += 1
	assert_gt(ai_offers, 0, "the AI gets offers too")
	assert_true(seen.has("captain"), "a captain turns up in 60 months")
	assert_true(seen.has("silver_knight_1"), "the 20%% offer turns up in 60 months")
	var single: int = seen["silver_knight_1"] if seen.has("silver_knight_1") else 0
	var five: int = seen["silver_knight_5"] if seen.has("silver_knight_5") else 0
	assert_gt(single, five, "1 knight turns up more often than 5")
	core.state.turn = 3
	Mercenaries.roll_offers(core.content, core.state)
	var again: PackedStringArray = core.state.players[0].offers.duplicate()
	Mercenaries.roll_offers(core.content, core.state)
	assert_eq(core.state.players[0].offers, again, "the same month always gives the same offers")


func test_mercenaries_are_hired_once_at_a_citadel_into_the_army_there() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(1, 1), 0)
	var player: PlayerState = core.state.players[0]
	player.offers = PackedStringArray(["silver_knight_2"])
	player.resources["gold"] = 500
	assert_true(core.submit(HireMercenaryCommand.create(0, "silver_knight_2", citadel.id)).ok)
	var guards: ArmyState = core.state.armies_at(citadel.pos)[0]
	assert_true(guards.leaderless(), "nobody there to lead them: they stand guard")
	assert_eq(_count(guards, "silver_knight"), 2)
	player.offers = PackedStringArray(["silver_knight_2"])
	player.resources["gold"] = 500
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	var slots: int = citadel.slots_left(3, core.state.turn)
	assert_true(core.submit(HireMercenaryCommand.create(0, "silver_knight_2", citadel.id)).ok)
	assert_eq(_count(army, "silver_knight"), 2)
	assert_eq(player.resources["gold"], 410)
	assert_eq(citadel.slots_left(3, core.state.turn), slots, "no recruitment slot used")
	assert_false(core.submit(HireMercenaryCommand.create(0, "silver_knight_2", citadel.id)).ok, "only once")
	player.offers = PackedStringArray(["silver_knight_5"])
	player.resources["gold"] = 100
	assert_false(core.submit(HireMercenaryCommand.create(0, "silver_knight_5", citadel.id)).ok, "too dear")
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(3, 1), 0)
	TestFixtures.add_army(core, 0, Vector2i(3, 1), {"dawn_herald": 1})
	player.resources["gold"] = 500
	assert_false(core.submit(HireMercenaryCommand.create(0, "silver_knight_5", village.id)).ok, "only at a citadel")


func test_a_hired_commander_leads_a_new_army_and_needs_nobody_on_the_site() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(1, 1), 0)
	var player: PlayerState = core.state.players[0]
	player.offers = PackedStringArray(["captain"])
	player.resources["gold"] = 500
	var before: int = core.state.armies_of(0).size()
	var result: CommandResult = core.submit(HireMercenaryCommand.create(0, "captain", citadel.id))
	assert_true(result.ok, result.reason)
	assert_eq(core.state.armies_of(0).size(), before + 1)
	var army: ArmyState = core.state.get_army(DictRead.get_int(result.events[0].data, "army"))
	assert_eq(army.units.size(), 1)
	assert_eq(army.commander().def_id, "captain")
	assert_eq(army.ap, army.max_ap(core.content), "it can move at once")
	assert_true(army.pos.equals(citadel.pos))


func test_the_ai_hires_a_commander_when_it_has_no_army() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(1, 1), 0)
	var player: PlayerState = core.state.players[0]
	player.is_ai = true
	player.offers = PackedStringArray(["captain"])
	player.resources["gold"] = 500
	ConquestBot.play_turn(core, 0)
	var leaders: PackedStringArray = PackedStringArray()
	for army: ArmyState in core.state.armies_of(0):
		leaders.append(army.commander().def_id)
	assert_true(leaders.has("captain"), "hired the captain: %s" % leaders)
	assert_true(citadel.owner == 0)


func test_offers_are_saved_and_a_new_month_brings_new_ones() -> void:
	core.state.players[0].offers = PackedStringArray(["silver_knight_1", "bow_company"])
	var loaded: GameState = GameState.from_dict(core.state.to_dict())
	assert_eq(loaded.players[0].offers, PackedStringArray(["silver_knight_1", "bow_company"]))
	var events: Array[GameEvent] = TurnResolver.resolve_month(core.content, core.state)
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in events:
		types.append(event.type)
	assert_true(types.find(GameEvent.MONTH_STARTED) >= 0)
	var expected: GameState = GameState.from_dict(core.state.to_dict())
	Mercenaries.roll_offers(core.content, expected)
	assert_eq(core.state.players[0].offers, expected.players[0].offers, "this month's offers replace last month's")
