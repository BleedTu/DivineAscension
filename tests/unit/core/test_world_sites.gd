extends GutTest
## New games place citadels at the starts and guarded sites around the map, following the world's rules.


func test_each_player_starts_on_their_own_citadel() -> void:
	var core: GameCore = TestFixtures.new_core(31)
	for player: PlayerState in core.state.players:
		if player.npc:
			continue
		var army: ArmyState = core.state.armies_of(player.id)[0]
		var site: SiteState = core.state.site_at(army.pos)
		assert_not_null(site)
		assert_eq(site.def_id, core.content.get_world(core.setup.world_id).start_site)
		assert_eq(site.owner, player.id)
		assert_eq(army.commander().id, army.leader_id)


func test_sites_follow_each_worlds_rules() -> void:
	for game_seed: int in [1, 2, 3, 4, 5]:
		var core: GameCore = TestFixtures.new_core(game_seed)
		for world_index: int in core.state.worlds.size():
			var map: WorldMap = core.state.worlds[world_index]
			var world: WorldDef = core.content.get_world(map.def_id)
			var counts: Dictionary[String, int] = {}
			var cells: Array[Vector2i] = []
			var gates: Dictionary[Vector2i, bool] = {}
			var blocks: Array[Vector2i] = []
			for site_id: int in core.state.site_ids_sorted():
				var site: SiteState = core.state.sites[site_id]
				if site.pos.world != world_index:
					continue
				if site.link != null:
					gates[site.pos.cell] = true
				cells.append(site.pos.cell)
				for rule: WorldDef.SiteRule in world.site_rules:
					if rule.site == site.def_id and not rule.ring.is_empty():
						blocks.append(site.pos.cell)
				if site.link != null or (site.owner >= 0 and not core.state.players[site.owner].npc):
					continue
				counts[site.def_id] = (counts[site.def_id] if counts.has(site.def_id) else 0) + 1
				for rule: WorldDef.SiteRule in world.site_rules:
					if rule.site == site.def_id and not rule.terrain.is_empty():
						assert_has(rule.terrain, map.terrain_at(site.pos.cell), "seed %d: %s on wrong terrain" % [game_seed, site.def_id])
			for rule: WorldDef.SiteRule in world.site_rules:
				if rule.every:
					# Some beside each of others: counted where those are tested ([test_governance.gd]).
					continue
				var placed: int = counts[rule.site] if counts.has(rule.site) else 0
				if _biome_only(world, rule) or world.sea != null or world_index == 0:
					# On this tiny map the land or a biome can be too small for its sites (test_climate.gd looks at a full map).
					assert_true(placed <= rule.count, "seed %d %s: %s" % [game_seed, world.id, rule.site])
				else:
					assert_eq(placed, rule.count, "seed %d %s: %s" % [game_seed, world.id, rule.site])
			for i: int in cells.size():
				for j: int in range(i + 1, cells.size()):
					var gap: Vector2i = (cells[i] - cells[j]).abs()
					if _same_block(cells[i], cells[j], blocks):
						continue
					# A gate may stand closer when a small map is crowded: better than none.
					var room: int = 0 if gates.has(cells[i]) or gates.has(cells[j]) else world.site_spacing
					assert_gt(maxi(gap.x, gap.y), room, "seed %d %s: sites %s and %s too close" % [game_seed, world.id, cells[i], cells[j]])


## Both tiles in one 3 x 3 block of a ring rule (the Capitolum), whose sites stand side by side.
func _same_block(a: Vector2i, b: Vector2i, blocks: Array[Vector2i]) -> bool:
	for center: Vector2i in blocks:
		var gap_a: Vector2i = (a - center).abs()
		var gap_b: Vector2i = (b - center).abs()
		if maxi(gap_a.x, gap_a.y) <= 1 and maxi(gap_b.x, gap_b.y) <= 1:
			return true
	return false


func test_guarded_sites_start_with_their_guards() -> void:
	var core: GameCore = TestFixtures.new_core(12)
	for site_id: int in core.state.site_ids_sorted():
		var site: SiteState = core.state.sites[site_id]
		if site.owner >= 0:
			continue
		var def: SiteDef = core.content.get_site(site.def_id)
		var guard: String = def.guard
		if site.link != null:
			guard = _gate_guard(core, site)
		var guards: Array[ArmyState] = ConquestRules.hostile_armies_at(core.content, core.state, site.pos, 0)
		if guard.is_empty():
			assert_eq(guards.size(), 0, "%s at %s" % [def.id, site.pos])
		elif def.guard_chance < 100 and guards.is_empty():
			# Only sometimes something lives there (wrecks).
			continue
		else:
			assert_eq(guards.size(), 1, "%s at %s" % [def.id, site.pos])
			if guards.size() == 1:
				assert_eq(guards[0].owner, GameState.NEUTRAL)
				assert_gt(guards[0].units.size(), 0)


## The guard group the gate link joining [param site]'s two worlds puts on its end.
func _gate_guard(core: GameCore, site: SiteState) -> String:
	var here: String = core.state.worlds[site.pos.world].def_id
	var there: String = core.state.worlds[site.link.world].def_id
	for link: GateLinkDef in core.content.gate_links:
		if link.site == site.def_id and link.worlds.has(here) and link.worlds.has(there):
			return link.guard_on(here)
	return ""


func test_content_links_sites_groups_and_recruits() -> void:
	var db: ContentDB = TestFixtures.content()
	for faction_id: String in db.faction_order:
		var faction: FactionDef = db.get_faction(faction_id)
		assert_gt(faction.recruits.size(), 0, faction_id)
		for unit_id: String in faction.recruits:
			assert_not_null(db.get_unit(unit_id), unit_id)
	for site_id: String in db.sites:
		var site: SiteDef = db.get_site(site_id)
		if not site.guard.is_empty():
			assert_not_null(db.get_group(site.guard), site.guard)
		if site.is_lair:
			assert_not_null(db.get_unit(site.grow_unit))
			if not site.cleared_into.is_empty():
				assert_not_null(db.get_site(site.cleared_into))


## Whether [param rule]'s site stands only on land its world's climate makes.
func _biome_only(world: WorldDef, rule: WorldDef.SiteRule) -> bool:
	if world.climate == null or rule.terrain.is_empty():
		return false
	var made: PackedStringArray = PackedStringArray()
	for biome: ClimateDef.Biome in world.climate.biomes:
		made.append_array(PackedStringArray(biome.turns.values()))
	for terrain_id: String in rule.terrain:
		if not made.has(terrain_id):
			return false
	return true
