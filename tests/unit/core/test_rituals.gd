extends GutTest
## Rituals: casters spend resources and action points to summon, heal or gain resources; each faction gathers
## its own resource from the sites it holds.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppppp", "ppppp"]))


func _caster(player_id: int = 0) -> ArmyState:
	var leader: String = "dawn_herald" if player_id == 0 else "dusk_seer"
	return TestFixtures.add_army(core, player_id, Vector2i(0, 0), {leader: 1})


func _cast(army: ArmyState, ritual_id: String) -> CommandResult:
	return core.submit(CastRitualCommand.create(army.owner, army.id, ritual_id))


func test_summons_join_the_casting_army() -> void:
	var army: ArmyState = _caster()
	var player: PlayerState = core.state.players[0]
	player.resources["white_gems"] = 100
	var ritual: RitualDef = core.content.get_ritual("call_sunguard")
	var result: CommandResult = _cast(army, ritual.id)
	assert_true(result.ok, result.reason)
	assert_eq(army.units.size(), 1 + ritual.count)
	assert_eq(army.units[1].def_id, ritual.unit)
	assert_eq(player.resources["white_gems"], 100 - ritual.cost["white_gems"])
	assert_eq(army.ap, army.max_ap(core.content) - ritual.ap)
	assert_eq(result.events[0].type, GameEvent.RITUAL_CAST)


func test_healing_restores_the_army() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 3})
	core.state.players[0].resources["white_gems"] = 50
	for unit: UnitState in army.units:
		unit.hp = 1
	assert_true(_cast(army, "hymn_of_mending").ok)
	for unit: UnitState in army.units:
		assert_eq(unit.hp, core.content.get_unit(unit.def_id).hp)


func test_a_prayer_turns_gems_into_food() -> void:
	var army: ArmyState = _caster()
	var player: PlayerState = core.state.players[0]
	player.resources["white_gems"] = 30
	var before: int = player.resources["food"]
	assert_true(_cast(army, "dawn_prayer").ok)
	assert_eq(player.resources["food"], before + core.content.get_ritual("dawn_prayer").gain["food"])


func test_rituals_need_the_right_faction_a_caster_resources_and_movement() -> void:
	var army: ArmyState = _caster()
	core.state.players[0].resources["white_gems"] = 100
	core.state.players[0].resources["blue_gems"] = 100
	assert_false(_cast(army, "weave_shades").ok, "another faction's ritual")
	core.state.players[0].resources["white_gems"] = 0
	assert_false(_cast(army, "call_sunguard").ok, "too poor")
	core.state.players[0].resources["white_gems"] = 100
	army.spend_all()
	assert_false(_cast(army, "call_sunguard").ok, "no movement left")
	var troops: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_spearman": 2})
	troops.leader_id = troops.units[0].id
	assert_false(_cast(troops, "call_sunguard").ok, "a spearman cannot cast")


func test_each_faction_gathers_what_is_its_own() -> void:
	TestFixtures.add_site(core, "citadel", Vector2i(2, 0), 0)
	TestFixtures.add_site(core, "citadel", Vector2i(4, 0), 1)
	var dawn: Dictionary[String, int] = Economy.income_of(core.content, core.state, 0)
	var dusk: Dictionary[String, int] = Economy.income_of(core.content, core.state, 1)
	assert_eq(dawn["white_gems"], core.content.get_faction("dawn_covenant").gathered_at("citadel")["white_gems"])
	assert_eq(dusk["blue_gems"], core.content.get_faction("dusk_conclave").gathered_at("citadel")["blue_gems"])
	assert_false(dusk.has("white_gems"))
	assert_eq(dawn["gold"], dusk["gold"], "both get the citadel's normal income")


func test_every_faction_has_rituals_and_the_mage_factions_casters() -> void:
	var db: ContentDB = TestFixtures.content()
	for faction_id: String in db.faction_order:
		assert_false(db.rituals_for(faction_id).is_empty(), "%s has rituals" % faction_id)
	# Dawn and Dusk (placeholders) have a ritual of every kind but training (the Senator's) and those of the cult, and casters to lead.
	for faction_id: String in ["dawn_covenant", "dusk_conclave"]:
		var faction: FactionDef = db.get_faction(faction_id)
		var kinds: PackedStringArray = PackedStringArray()
		for ritual: RitualDef in db.rituals_for(faction_id):
			kinds.append(ritual.kind)
		for kind: String in RitualDef.TYPES:
			if not kind in [RitualDef.TRAIN, RitualDef.SACRIFICE, RitualDef.CHANGE, RitualDef.CLOAK, RitualDef.READ, RitualDef.DREAM, RitualDef.WAKE, RitualDef.CALL]:
				assert_has(kinds, kind, "%s has a %s ritual" % [faction_id, kind])
		assert_true(db.get_unit(faction.commander).caster, "%s's commander casts" % faction_id)


func test_casting_is_saved_and_replayed() -> void:
	var army: ArmyState = _caster()
	core.state.players[0].resources["white_gems"] = 100
	assert_true(_cast(army, "call_sunguard").ok)
	var entry: Dictionary = core.command_log[0].to_dict()
	var decoded: Command = CommandCodec.from_dict(entry)
	assert_true(decoded is CastRitualCommand)
	assert_eq(decoded.to_dict(), entry)
