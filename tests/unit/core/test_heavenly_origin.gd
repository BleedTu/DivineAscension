extends GutTest
## The road to the Heavenly Throne: Hell and the First Sinner, the secret he tells, the hidden ritual that opens
## a rift to the Heavenly Origin, the Ascended Realm and its four Heavenly Gates.

const SEEDS: Array[int] = [1, 2, 3, 4, 5]


func _new_game(game_seed: int) -> GameCore:
	return TestFixtures.new_core(game_seed)


func _sites_of_kind(core: GameCore, def_id: String) -> Array[SiteState]:
	var found: Array[SiteState] = []
	for site_id: int in core.state.site_ids_sorted():
		if core.state.sites[site_id].def_id == def_id:
			found.append(core.state.sites[site_id])
	return found


func test_every_game_has_hell_the_heavenly_origin_and_the_ascended_realm() -> void:
	for game_seed: int in SEEDS:
		var core: GameCore = _new_game(game_seed)
		var ids: PackedStringArray = PackedStringArray()
		for map: WorldMap in core.state.worlds:
			ids.append(map.def_id)
		assert_eq(ids, PackedStringArray(["mortal_realm", "cloud_realm", "underworld", "hell", "heavenly_origin", "ascended_realm", "underwater"]))
		var origin: int = core.state.world_index_of("heavenly_origin")
		var realm: int = core.state.world_index_of("ascended_realm")
		var throne: Array[SiteState] = _sites_of_kind(core, "heavenly_throne")
		assert_eq(throne.size(), 1, "seed %d: one Heavenly Throne" % game_seed)
		assert_eq(throne[0].pos.world, origin)
		var gates: Array[SiteState] = _sites_of_kind(core, "heavenly_gate")
		assert_eq(gates.size(), 4, "seed %d: four Heavenly Gates" % game_seed)
		for gate: SiteState in gates:
			assert_eq(gate.pos.world, realm)
			assert_gt(ConquestRules.hostile_armies_at(core.content, core.state, gate.pos, 0).size(), 0, "angels guard every gate")
		var pits: Array[SiteState] = _sites_of_kind(core, "sinners_pit")
		assert_eq(pits.size(), 1, "seed %d: one Pit of the First Sinner" % game_seed)
		assert_eq(pits[0].pos.world, core.state.world_index_of("hell"))


func test_no_gate_leads_to_the_heavenly_origin_at_the_start() -> void:
	var core: GameCore = _new_game(2)
	var origin: int = core.state.world_index_of("heavenly_origin")
	var realm: int = core.state.world_index_of("ascended_realm")
	var start: Vector3i = Pathfinder.node(core.state.armies_of(0)[0].pos)
	var far: Pathfinder.Reach = Pathfinder.reachable(MovementRules.graph_of(core.content, core.state), start, 100000, {})
	for site_id: int in core.state.site_ids_sorted():
		var site: SiteState = core.state.sites[site_id]
		if site.pos.world == origin or site.pos.world == realm:
			assert_lt(far.cost_to(Pathfinder.node(site.pos)), 0, "%s cannot be reached yet" % site.def_id)


func test_beating_the_first_sinner_teaches_the_way() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp"]))
	Independents.spawn_group(core.content, core.state, "first_sinner", WorldPos.at(0, Vector2i(2, 0)))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "dawn_spearman": 40, "lightbearer": 6})
	var result: CommandResult = TestFixtures.move_and_fight(core, army, WorldPos.at(0, Vector2i(2, 0)))
	assert_true(result.ok, result.reason)
	var learned: bool = false
	for event: GameEvent in result.events:
		learned = learned or event.type == GameEvent.SECRET_LEARNED
	assert_true(learned)
	assert_has(core.state.players[0].secrets, "heavenly_origin")
	assert_does_not_have(core.state.players[1].secrets, "heavenly_origin", "only the victor learns it")


func test_the_seeking_ritual_is_hidden_until_the_secret_is_learned() -> void:
	var core: GameCore = _new_game(3)
	var army: ArmyState = core.state.armies_of(0)[0]
	core.state.players[0].resources["gold"] = 1000
	var seek: RitualDef = core.content.get_ritual("seek_heavenly_origin")
	assert_false(seek.known_by(core.state.players[0]))
	assert_false(core.submit(CastRitualCommand.create(0, army.id, seek.id)).ok)
	core.state.players[0].secrets.append("heavenly_origin")
	assert_true(seek.known_by(core.state.players[0]))
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, seek.id))
	assert_true(result.ok, result.reason)


func test_opening_the_way_puts_a_rift_from_the_caster_to_the_heavenly_origin() -> void:
	var core: GameCore = _new_game(4)
	var army: ArmyState = core.state.armies_of(0)[0]
	core.state.players[0].resources["gold"] = 1000
	core.state.players[0].secrets.append("heavenly_origin")
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, "seek_heavenly_origin"))
	assert_true(result.ok, result.reason)
	var rifts: Array[SiteState] = _sites_of_kind(core, "heavenly_rift")
	assert_eq(rifts.size(), 2)
	var near: SiteState = rifts[0] if rifts[0].pos.world == army.pos.world else rifts[1]
	var far_end: SiteState = rifts[1] if near == rifts[0] else rifts[0]
	assert_eq(far_end.pos.world, core.state.world_index_of("heavenly_origin"))
	var gap: Vector2i = (near.pos.cell - army.pos.cell).abs()
	assert_lte(maxi(gap.x, gap.y), Passages.NEAR_RANGE, "the rift opens where the caster stands")
	assert_true(near.link.equals(far_end.pos) and far_end.link.equals(near.pos), "the two ends lead to each other")
	var far: Pathfinder.Reach = Pathfinder.reachable(MovementRules.graph_of(core.content, core.state), Pathfinder.node(army.pos), 100000, {})
	assert_gte(far.cost_to(Pathfinder.node(far_end.pos)), 0, "armies can walk through")
	core.state.players[0].resources["gold"] = 1000
	army.rest(core.content)
	assert_false(core.submit(CastRitualCommand.create(0, army.id, "seek_heavenly_origin")).ok, "it can be cast only once")


func test_the_first_sinner_rises_again_and_his_pit_is_never_taken() -> void:
	var core: GameCore = _new_game(1)
	var pit: SiteState = _sites_of_kind(core, "sinners_pit")[0]
	for guard: ArmyState in core.state.armies_at(pit.pos):
		core.state.remove_army(guard.id)
	var def: SiteDef = core.content.get_site("sinners_pit")
	for _month: int in def.grow_every:
		Independents.grow_lairs(core.content, core.state)
	var back: Array[ArmyState] = core.state.armies_at(pit.pos)
	assert_eq(back.size(), 1)
	assert_eq(back[0].units[0].def_id, "first_sinner")
	var army: ArmyState = TestFixtures.add_army(core, 0, pit.pos.cell, {"dawn_herald": 1}, pit.pos.world)
	ConquestRules.enter(core.content, core.state, army)
	assert_eq(pit.owner, GameState.NOBODY, "nobody holds the pit")
	assert_eq(pit.def_id, "sinners_pit", "and it is never cleared")
