extends GutTest
## The veil of the Herald and his cultists ([Veil]): who is hidden and from whom, what he gains where nobody knows him, and hidden docks.

var core: GameCore
var state: GameState
var content: ContentDB
var rules: CultDef.Secrets
## The Herald's army, alone, on open land in a region of player 1.
var herald: ArmyState
var place: Vector2i
var home: SiteState


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	state.fog = false
	state.players[0].resources["blue_gems"] = 100
	rules = Infiltration.rules_of(content, state, 0)
	home = state.get_site(state.players[0].home_site)
	var seat: SiteState = state.get_site(state.players[1].home_site)
	place = Vector2i(seat.pos.world, state.worlds[seat.pos.world].regions.region_at(seat.pos.cell))
	herald = state.armies_of(0).filter(func(one: ArmyState) -> bool: return Cult.cube_of(content, state, one) != null)[0]
	herald.pos = WorldPos.at(place.x, Changing.region_of(state, place).middle)
	herald.rest(content)
	for army: ArmyState in state.all_armies():
		if army.owner != 0 and army.pos.world == 0 and Bands._gap(army.pos, herald.pos) < 8:
			state.remove_army(army.id)


func _hidden(viewer: int = 1) -> bool:
	return Stealth.hidden_from(content, state, viewer, herald)


func _deep_ones(count: int) -> void:
	for _one: int in count:
		herald.units.append(UnitState.create(state.new_id(), content.get_unit("deep_one_ravager")))


## Free land [param gap] tiles east or west of [param from], with every tile between free too.
func _beside(from: WorldPos, gap: int) -> WorldPos:
	for way: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var free: bool = true
		for step: int in range(1, gap + 1):
			var at: WorldPos = WorldPos.at(from.world, from.cell + way * step)
			free = free and state.worlds[at.world].in_bounds(at.cell) and content.get_terrain(state.worlds[at.world].terrain_at(at.cell)).passable and state.site_at(at) == null
		if free:
			return WorldPos.at(from.world, from.cell + way * gap)
	return null


# --- Who is hidden ---

func test_the_herald_and_his_cultists_are_seen_by_nobody() -> void:
	assert_true(_hidden())
	assert_false(_hidden(0), "their player sees them")
	var near: ArmyState = TestFixtures.add_army(core, 1, herald.pos.cell + Vector2i(1, 0), {"captain": 1, "militia": 5})
	assert_true(_hidden(), "not even from the next tile")
	assert_false(MovementRules.blocked_for(content, state, 1).has(Pathfinder.node(herald.pos)), "nobody knows that somebody is in the way")
	assert_false(Eyes.of_army(content, state, near).sees_army(content, state, herald))
	_deep_ones(1)
	assert_false(_hidden(), "one who is not veiled gives them all away")
	herald.units.pop_back()
	herald.captives["human"] = 3
	assert_false(_hidden(), "captives cannot be hidden")


func test_true_sight_sees_them() -> void:
	var near: ArmyState = TestFixtures.add_army(core, 1, herald.pos.cell + Vector2i(2, 0), {"captain": 1})
	assert_true(_hidden())
	var eye: ItemState = Items.give(content, state, near, "eye_of_the_creator")
	eye.bearer = near.leader_id
	assert_false(_hidden())
	assert_true(Eyes.of_army(content, state, near).sees_army(content, state, herald))
	eye.bearer = ItemState.BAGGAGE
	assert_true(_hidden(), "it has to be worn")
	eye.bearer = near.leader_id
	near.pos = WorldPos.at(near.pos.world, herald.pos.cell + Vector2i(content.sight_army + 2, 0))
	assert_true(_hidden(), "too far away")


func test_the_ritual_veils_deep_ones_and_a_battle_ends_it() -> void:
	_deep_ones(20)
	assert_false(_veil_ends_with("militia"))
	assert_true(core.submit(CastRitualCommand.create(0, herald.id, "veil_the_army")).ok)
	assert_true(_hidden())
	var again: ArmyState = ArmyState.from_dict(herald.to_dict())
	assert_true(Veil.hides(content, state, again))
	var foe: ArmyState = TestFixtures.add_army(core, 1, herald.pos.cell + Vector2i(1, 0), {"captain": 1})
	ConquestRules.attack(content, state, [herald] as Array[ArmyState], foe.pos)
	assert_false(herald.traits.has("veiled_host"))
	assert_false(_hidden())
	herald.units = herald.units.filter(func(unit: UnitState) -> bool: return content.get_unit(unit.def_id).has_rule(TraitDef.VEILED))
	assert_false(_hidden(), "the veiled by nature are seen after a battle too")
	assert_eq(ArmyState.from_dict(herald.to_dict()).bared, state.turn + 1)
	state.turn += 2
	assert_true(_hidden(), "but not for long")


## Whether the ritual works with one [param stranger] in the army, who is gone afterwards.
func _veil_ends_with(stranger: String) -> bool:
	herald.units.append(UnitState.create(state.new_id(), content.get_unit(stranger)))
	var ok: bool = CastRitualCommand.create(0, herald.id, "veil_the_army").validate(content, state).ok
	herald.units.pop_back()
	return ok


func test_whoever_walks_into_them_sees_them() -> void:
	Relations.set_level(content, state, 0, 1, Relations.HOSTILE)
	var from: WorldPos = _beside(herald.pos, 2)
	assert_not_null(from)
	var walker: ArmyState = TestFixtures.add_army(core, 1, from.cell, {"captain": 1})
	walker.rest(content)
	walker.ap = 20
	var told: Array[GameEvent] = MoveCommand.create(1, walker.id, herald.pos).apply(content, state)
	assert_true(told.any(func(event: GameEvent) -> bool: return event.type == GameEvent.VEIL_PIERCED))
	assert_false(walker.pos.equals(herald.pos))
	assert_null(walker.attack_target)
	assert_false(_hidden())
	state.turn += 1
	assert_true(_hidden())


func test_bands_do_not_hunt_them() -> void:
	var def: BandDef = null
	for band_id: String in content.bands:
		def = content.bands[band_id] if def == null and content.bands[band_id].hunts != null and content.bands[band_id].animals != null else def
	var wolves: ArmyState = Bands.spawn_animals(content, state, def, _beside(herald.pos, 1))
	wolves.band.food = 0
	assert_null(Bands._prey(content, state, wolves, def))


# --- What he does there ---

func _month() -> Array[GameEvent]:
	Infiltration._spread(content, state, 0, rules)
	RegionControl.month_passed(content, state)
	return Veil.month_passed(content, state)


func test_he_wins_control_without_a_name_and_changes_the_people() -> void:
	assert_eq(Veil.whispers(content, state, herald), 20)
	var region: RegionMap.Region = Changing.region_of(state, place)
	var felt: Array[GameEvent] = []
	for _month_here: int in 3:
		felt.append_array(_month().filter(func(event: GameEvent) -> bool: return event.type == GameEvent.STRANGER_FELT))
	assert_eq(region.corruption[0], 60, "2 percent a month")
	var control: int = RegionControl.control_of(content, state, 0, place.x, place.y)
	assert_between(control, 10, content.regions.people_obey - 1)
	assert_eq(felt.size(), 1, "the ruler feels it once")
	assert_eq(DictRead.get_int(felt[0].data, "by"), 1)
	assert_true(Veil.masked(state, 1, place.x, place.y, 0))
	assert_false(Veil.masked(state, 0, place.x, place.y, 0))
	assert_true(RegionControl.strongest(content, state, 1, place.x, place.y).has(0), "from 10 percent on they see somebody")
	assert_eq(GameState.from_dict(state.to_dict()).worlds[place.x].regions.list[place.y].masked, region.masked)
	_deep_ones(5)
	assert_eq(Veil.whispers(content, state, herald), 0, "not when he is seen")
	_month()
	assert_false(Veil.masked(state, 1, place.x, place.y, 0), "now they know who it is")


func test_little_control_is_not_noticed_at_all() -> void:
	Changing.region_of(state, place).masked[0] = 0
	var map: RegionMap = Population.on(state, place.x)
	for one: int in 2:
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(map.tiles.size())
		levels.fill(95 if one == 1 else 5)
		map.set_strength(one, levels)
	assert_eq(RegionControl.strongest(content, state, 1, place.x, place.y), [1] as Array[int])
	assert_eq(RegionControl.strongest(content, state, 0, place.x, place.y), [1, 0] as Array[int])


func test_at_his_own_dock_everybody_knows_him() -> void:
	herald.pos = home.pos.duplicate_pos()
	assert_eq(Veil.whispers(content, state, herald), 0)
	home.cloaked = true
	assert_eq(Veil.whispers(content, state, herald), 20, "unless it is hidden")


# --- Hidden docks ---

func _hide_dock() -> CommandResult:
	herald.pos = home.pos.duplicate_pos()
	herald.rest(content)
	return core.submit(CastRitualCommand.create(0, herald.id, "hide_the_dock"))


func _clear_around(site: SiteState) -> void:
	for army: ArmyState in state.all_armies():
		if army != herald and army.pos.world == site.pos.world and Bands._gap(army.pos, site.pos) < 6:
			state.remove_army(army.id)


func test_a_dock_vanishes_until_somebody_comes_near() -> void:
	_clear_around(home)
	state.players[1].known_sites[home.id] = 0
	assert_true(_hide_dock().ok)
	assert_true(home.cloaked)
	assert_eq(Sight.known_owner(content, state, 1, home), Sight.UNKNOWN)
	assert_eq(Sight.known_owner(content, state, 0, home), 0)
	assert_false(ConquestRules.garrisoned_against(content, state, home, 1), "nobody goes for it")
	assert_true(GameState.from_dict(state.to_dict()).sites[home.id].cloaked)
	assert_false(CastRitualCommand.create(0, herald.id, "hide_the_dock").validate(content, state).ok, "once is enough")
	assert_eq(RegionControl.goods_of(content, state, 0, home), RegionControl.on(state, 0).share_at(0, RegionControl.on(state, 0).tile_of(home.pos.cell)), "it works on")
	var from: WorldPos = _beside(home.pos, 3)
	assert_not_null(from)
	var walker: ArmyState = TestFixtures.add_army(core, 1, from.cell, {"captain": 1})
	walker.rest(content)
	walker.ap = 20
	assert_true(MovementRules.reach_of(content, state, walker).can_reach(Pathfinder.node(home.pos)), "as if nothing was there")
	Veil.month_passed(content, state)
	assert_true(home.cloaked, "three tiles away")
	var told: Array[GameEvent] = MoveCommand.create(1, walker.id, home.pos).apply(content, state)
	assert_true(told.any(func(event: GameEvent) -> bool: return event.type == GameEvent.DOCK_FOUND))
	assert_false(home.cloaked)
	assert_eq(Bands._gap(walker.pos, home.pos), 1, "they stop beside it")
	assert_eq(home.owner, 0)
	assert_eq(Sight.known_owner(content, state, 1, home), 0)


func test_it_cannot_be_hidden_while_somebody_watches() -> void:
	_clear_around(home)
	var spy: ArmyState = TestFixtures.add_army(core, 1, home.pos.cell + Vector2i(1, 1), {"captain": 1})
	assert_false(_hide_dock().ok)
	spy.pos = WorldPos.at(home.pos.world, home.pos.cell + Vector2i(2, 2))
	assert_true(_hide_dock().ok)
	spy.pos = WorldPos.at(home.pos.world, home.pos.cell + Vector2i(1, 0))
	var told: Array[GameEvent] = Veil.month_passed(content, state)
	assert_eq(told.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.DOCK_FOUND).size(), 1, "carried there by the month's end")
	assert_false(home.cloaked)
