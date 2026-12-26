extends GutTest
## GameState's indexes (armies by owner, by world and with attack orders; sites by world) follow every change:
## they are rebuilt whenever a position, owner or attack order is set.


func test_armies_by_owner_follow_a_change_of_owner() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp", "ppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	var other: ArmyState = TestFixtures.add_army(core, 1, Vector2i(2, 1), {"captain": 1})
	assert_eq(core.state.armies_of(0), [army])
	army.owner = 1
	assert_eq(core.state.armies_of(0), [] as Array[ArmyState], "lent away")
	assert_eq(core.state.armies_of(1), [army, other], "in id order")


func test_armies_by_world_and_attack_orders_follow_their_changes() -> void:
	var core: GameCore = TestFixtures.arena_worlds([PackedStringArray(["ppp"]), PackedStringArray(["ppp"])])
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	assert_eq(core.state.armies_on(0), [army])
	assert_true(core.state.armies_on(1).is_empty())
	army.pos = WorldPos.at(1, Vector2i(2, 0))
	assert_true(core.state.armies_on(0).is_empty())
	assert_eq(core.state.armies_on(1), [army])
	assert_true(core.state.attacking_armies().is_empty())
	army.attack_target = WorldPos.at(1, Vector2i(1, 0))
	assert_eq(core.state.attacking_armies(), [army])
	army.attack_target = null
	assert_true(core.state.attacking_armies().is_empty())


func test_sites_by_world_and_the_wilds_left() -> void:
	var core: GameCore = TestFixtures.arena_worlds([PackedStringArray(["ppp"]), PackedStringArray(["ppp"])])
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(0, 0))
	var other: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 0), GameState.NOBODY, 1)
	assert_eq(core.state.sites_on(0), [village])
	assert_eq(core.state.sites_on(1), [other])
	assert_eq(ConquestRules.wild_left(core.content, core.state, 1), 0)
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2}, 1)
	assert_eq(ConquestRules.wild_left(core.content, core.state, 1), 1, "a wild army on world 1")
	assert_eq(ConquestRules.wild_left(core.content, core.state, 0), 0)


func _site_ids(sites: Array[SiteState]) -> Array[int]:
	var ids: Array[int] = []
	for site: SiteState in sites:
		ids.append(site.id)
	return ids


## What a full count finds: those of the sites in id order that [param fits].
func _counted(state: GameState, fits: Callable) -> Array[int]:
	var ids: Array[int] = []
	for site_id: int in state.sites:
		if fits.call(state.sites[site_id]):
			ids.append(site_id)
	ids.sort()
	return ids


func _wrong(state: GameState) -> String:
	if state.site_ids_sorted() != _counted(state, func(_site: SiteState) -> bool: return true):
		return "ids"
	for owner_id: int in [GameState.NOBODY, 0, 1] as Array[int]:
		if _site_ids(state.sites_of(owner_id)) != _counted(state, func(site: SiteState) -> bool: return site.owner == owner_id):
			return "owner %d" % owner_id
	for world: int in 2:
		if _site_ids(state.sites_on(world)) != _counted(state, func(site: SiteState) -> bool: return site.pos.world == world):
			return "world %d" % world
		for y: int in 5:
			for x: int in 5:
				var there: Array[int] = _counted(state, func(one: SiteState) -> bool: return one.pos.equals(WorldPos.at(world, Vector2i(x, y))))
				var site: SiteState = state.site_at(WorldPos.at(world, Vector2i(x, y)))
				if (site.id if site != null else -1) != (there[0] if not there.is_empty() else -1):
					return "tile %d, %d" % [x, y]
	for kinds: PackedStringArray in [PackedStringArray(["village"]), PackedStringArray(["mine", "village"]), PackedStringArray(["lair"])] as Array[PackedStringArray]:
		if _site_ids(state.sites_of_kinds(kinds)) != _counted(state, func(site: SiteState) -> bool: return kinds.has(site.def_id)):
			return ",".join(kinds)
	return ""


## Only sites that changed are filed anew, and the lists stay the same as if all were counted again.
func test_the_lists_of_sites_stay_right_whatever_happens() -> void:
	var land: PackedStringArray = PackedStringArray(["ppppp", "ppppp", "ppppp", "ppppp", "ppppp"])
	var state: GameState = TestFixtures.arena_worlds([land, land]).state
	state.sites.clear()
	var rng: GameRng = GameRng.from_seed(9)
	for step: int in 1500:
		for _change: int in rng.range_int(1, 3):
			var ids: Array[int] = []
			ids.assign(state.sites.keys())
			var site: SiteState = state.sites[ids[rng.range_int(0, ids.size() - 1)]] if not ids.is_empty() else null
			var at: WorldPos = WorldPos.at(rng.range_int(0, 1), Vector2i(rng.range_int(0, 4), rng.range_int(0, 4)))
			var what: int = rng.range_int(0, 9)
			if site == null or (what <= 1 and ids.size() < 14):
				# Now and then two share a tile.
				var fresh: SiteState = SiteState.new()
				fresh.id = state.new_id()
				fresh.def_id = "village"
				fresh.pos = at
				if rng.range_int(1, 4) == 1:
					state.site_at(at)
				state.sites[fresh.id] = fresh
			elif what == 2:
				state.remove_site(site.id)
			elif what <= 5:
				site.owner = rng.range_int(-1, 1) if rng.range_int(0, 3) > 0 else GameState.NOBODY
			elif what <= 7:
				site.def_id = ["village", "mine", "lair"][rng.range_int(0, 2)]
			else:
				site.pos = at
		var wrong: String = _wrong(state)
		if not wrong.is_empty():
			fail_test("step %d: %s" % [step, wrong])
			return
	pass_test("1500 steps")
