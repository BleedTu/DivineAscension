extends GutTest
## Items: units wear them as their race's body allows, they change battle stats, movement and income, the baggage holds only so many, they can
## lie on the ground, be passed around, and they come from sites, rituals and beaten armies.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp"]))


func _army(units: Dictionary[String, int] = {"dawn_herald": 1}, cell: Vector2i = Vector2i(0, 0), owner_id: int = 0) -> ArmyState:
	return TestFixtures.add_army(core, owner_id, cell, units)


func test_a_new_item_is_worn_by_the_leader_when_the_slot_is_free() -> void:
	var army: ArmyState = _army()
	var helm: ItemState = Items.give(core.content, core.state, army, "iron_helm")
	assert_eq(helm.bearer, army.leader_id)
	var circlet: ItemState = Items.give(core.content, core.state, army, "circlet_of_focus")
	assert_eq(circlet.bearer, ItemState.BAGGAGE, "the head slot is taken")


func test_worn_items_change_battle_stats_and_baggage_does_not() -> void:
	var army: ArmyState = _army()
	var leader: UnitState = army.commander()
	var base: UnitDef = core.content.get_unit(leader.def_id)
	var blade: ItemState = Items.give(core.content, core.state, army, "sunsteel_blade")
	var bonus: Dictionary[String, int] = core.content.get_item("sunsteel_blade").bonus
	var fighting: UnitDef = Items.fighting_def(core.content, army, leader)
	assert_eq(fighting.attack, base.attack + bonus["attack"])
	assert_eq(fighting.strength, base.strength + bonus["strength"])
	assert_eq(base.attack, core.content.get_unit(leader.def_id).attack, "the content is untouched")
	Items.wear(core.content, army, blade, ItemState.BAGGAGE)
	assert_eq(Items.fighting_def(core.content, army, leader).attack, base.attack)
	assert_gt(ConquestBot.army_power(core.content, army), 0.0)


func test_boots_add_movement_and_an_idol_pays_while_worn() -> void:
	var army: ArmyState = _army()
	var before: int = army.max_ap(core.content)
	Items.give(core.content, core.state, army, "boots_of_striding")
	assert_eq(army.max_ap(core.content), before + core.content.get_item("boots_of_striding").army_move)
	var idol: ItemState = Items.give(core.content, core.state, army, "gilded_idol")
	assert_eq(Economy.income_of(core.content, core.state, 0)["gold"], core.content.get_item("gilded_idol").income["gold"])
	Items.wear(core.content, army, idol, ItemState.BAGGAGE)
	assert_false(Economy.income_of(core.content, core.state, 0).has("gold"), "nothing from the baggage")


func test_equipping_swaps_the_slot_and_any_unit_can_wear() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 2})
	var helm: ItemState = Items.give(core.content, core.state, army, "iron_helm")
	var circlet: ItemState = Items.give(core.content, core.state, army, "circlet_of_focus")
	var result: CommandResult = core.submit(EquipItemCommand.create(0, army.id, circlet.id, army.leader_id))
	assert_true(result.ok, result.reason)
	assert_eq(circlet.bearer, army.leader_id)
	assert_eq(helm.bearer, ItemState.BAGGAGE, "the old helm went to the baggage")
	var spearman: UnitState = army.units[1]
	assert_true(core.submit(EquipItemCommand.create(0, army.id, helm.id, spearman.id)).ok, "a spearman wears it as well")
	assert_eq(helm.bearer, spearman.id)
	assert_eq(Items.fighting_def(core.content, army, spearman).armor, core.content.get_unit("dawn_spearman").armor + core.content.get_item("iron_helm").bonus["armor"])
	assert_eq(Items.fighting_def(core.content, army, army.units[2]).armor, core.content.get_unit("dawn_spearman").armor, "not the others of its kind")
	assert_true(core.submit(EquipItemCommand.create(0, army.id, circlet.id, ItemState.BAGGAGE)).ok)
	assert_eq(circlet.bearer, ItemState.BAGGAGE)
	assert_false(core.submit(EquipItemCommand.create(1, army.id, circlet.id, ItemState.BAGGAGE)).ok, "not your army")


func test_items_pass_between_armies_on_the_same_tile() -> void:
	var giver: ArmyState = _army()
	var taker: ArmyState = _army({"dawn_herald": 1})
	var far: ArmyState = _army({"dawn_herald": 1}, Vector2i(4, 1))
	var blade: ItemState = Items.give(core.content, core.state, giver, "sunsteel_blade")
	assert_false(core.submit(GiveItemCommand.create(0, giver.id, blade.id, far.id)).ok, "too far away")
	var result: CommandResult = core.submit(GiveItemCommand.create(0, giver.id, blade.id, taker.id))
	assert_true(result.ok, result.reason)
	assert_true(giver.items.is_empty())
	assert_eq(taker.get_item(blade.id).bearer, taker.leader_id)


func test_a_dead_wearers_items_fall_into_the_baggage() -> void:
	var army: ArmyState = _army()
	var helm: ItemState = Items.give(core.content, core.state, army, "iron_helm")
	army.units.clear()
	Items.drop_from_dead(army)
	assert_eq(helm.bearer, ItemState.BAGGAGE)


func test_the_winner_takes_what_the_beaten_army_carried() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 20})
	var guard: ArmyState = _army({"militia": 1}, Vector2i(1, 0), GameState.NEUTRAL)
	Items.give(core.content, core.state, guard, "scale_mail")
	var result: CommandResult = TestFixtures.move_and_fight(core, army, WorldPos.at(0, Vector2i(1, 0)))
	assert_true(result.ok, result.reason)
	assert_null(core.state.get_army(guard.id))
	assert_eq(army.items.size(), 1)
	assert_eq(army.items[0].def_id, "scale_mail")
	var sources: PackedStringArray = PackedStringArray()
	for event: GameEvent in result.events:
		if event.type == GameEvent.ITEM_FOUND:
			sources.append(DictRead.get_string(event.data, "source"))
	assert_eq(sources, PackedStringArray(["loot"]))


func test_sites_with_loot_give_an_item_once() -> void:
	var table: LootTableDef = core.content.get_loot_table(core.content.get_site("shrine").loot)
	var found_any: bool = false
	for game_seed: int in range(1, 30):
		core = TestFixtures.arena(PackedStringArray(["pppp"]), game_seed)
		var shrine: SiteState = TestFixtures.add_site(core, "shrine", Vector2i(1, 0), GameState.NOBODY)
		var army: ArmyState = _army()
		assert_true(core.submit(MoveCommand.create(0, army.id, shrine.pos)).ok)
		assert_true(shrine.looted)
		for item: ItemState in army.items:
			assert_has(table.items, item.def_id)
			found_any = true
		if found_any:
			var before: int = army.items.size()
			shrine.owner = GameState.NOBODY
			ConquestRules.enter(core.content, core.state, army)
			assert_eq(army.items.size(), before, "a site is only looted once")
			break
	assert_true(found_any, "at least one of many shrines held an item")


func test_unique_items_appear_once() -> void:
	var army: ArmyState = _army()
	Items.give(core.content, core.state, army, "eye_of_the_creator")
	assert_has(core.state.uniques_found, "eye_of_the_creator")
	for _roll: int in 100:
		assert_ne(Items.roll(core.content, core.state, "ancient_treasure"), "eye_of_the_creator")


func test_item_rituals_forge_an_item() -> void:
	var army: ArmyState = _army()
	var ritual: RitualDef = core.content.get_ritual("forge_of_dawn")
	for resource_id: String in ritual.cost:
		core.state.players[0].resources[resource_id] = ritual.cost[resource_id]
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, ritual.id))
	assert_true(result.ok, result.reason)
	assert_eq(army.items.size(), 1)
	assert_eq(army.items[0].def_id, ritual.item)


func test_items_survive_saving_and_item_commands_replay() -> void:
	var army: ArmyState = _army()
	var other: ArmyState = _army()
	var helm: ItemState = Items.give(core.content, core.state, army, "iron_helm")
	assert_true(core.submit(EquipItemCommand.create(0, army.id, helm.id, ItemState.BAGGAGE)).ok)
	assert_true(core.submit(GiveItemCommand.create(0, army.id, helm.id, other.id)).ok)
	for command: Command in core.command_log:
		var entry: Dictionary = command.to_dict()
		assert_eq(CommandCodec.from_dict(entry).to_dict(), entry)
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	var loaded: GameState = GameState.from_dict(data)
	assert_eq(loaded.checksum(), core.state.checksum())
	assert_eq(loaded.get_army(other.id).items[0].def_id, "iron_helm")


func test_a_human_wears_four_rings_and_two_relics() -> void:
	var army: ArmyState = _army()
	var rings: Array[ItemState] = []
	for _ring: int in 5:
		rings.append(Items.give(core.content, core.state, army, "copper_ring"))
	assert_eq(rings.map(func(ring: ItemState) -> int: return ring.place), [0, 1, 2, 3, 0])
	assert_eq(rings[4].bearer, ItemState.BAGGAGE, "a fifth has no place")
	assert_true(core.submit(EquipItemCommand.create(0, army.id, rings[4].id, army.leader_id, 2)).ok)
	assert_eq(rings[4].place, 2)
	assert_eq(rings[2].bearer, ItemState.BAGGAGE)
	assert_true(core.submit(EquipItemCommand.create(0, army.id, rings[4].id, army.leader_id, 0)).ok, "from one finger to another")
	assert_eq([rings[4].place, rings[0].place], [0, 2], "the two change places")
	assert_false(core.submit(EquipItemCommand.create(0, army.id, rings[4].id, army.leader_id, 4)).ok, "no fifth place")
	assert_eq(Items.places(core.content, core.content.get_unit("dawn_herald"), ItemDef.RELIC), 2)


func test_animals_wear_a_necklace_and_one_relic() -> void:
	var beast: UnitDef = null
	for unit_id: String in core.content.units:
		if core.content.units[unit_id].tags.has("beast"):
			beast = core.content.units[unit_id]
	var worn: Dictionary[String, int] = {}
	for slot: String in ItemDef.SLOTS:
		if Items.places(core.content, beast, slot) > 0:
			worn[slot] = Items.places(core.content, beast, slot)
	assert_eq(worn, {"necklace": 1, "relic": 1} as Dictionary[String, int])
	var army: ArmyState = _army({"dawn_herald": 1, beast.id: 1})
	var helm: ItemState = Items.give(core.content, core.state, army, "iron_helm")
	assert_false(core.submit(EquipItemCommand.create(0, army.id, helm.id, army.units[1].id)).ok)


func test_a_two_handed_weapon_leaves_no_hand_for_a_shield() -> void:
	var army: ArmyState = _army()
	var shield: ItemState = Items.give(core.content, core.state, army, "oak_shield")
	var sword: ItemState = Items.give(core.content, core.state, army, "two_handed_sword")
	assert_eq(sword.bearer, ItemState.BAGGAGE, "the shield is in the way")
	assert_true(core.submit(EquipItemCommand.create(0, army.id, sword.id, army.leader_id)).ok)
	assert_eq([sword.bearer, shield.bearer], [army.leader_id, ItemState.BAGGAGE])
	assert_true(core.submit(EquipItemCommand.create(0, army.id, shield.id, army.leader_id)).ok)
	assert_eq([sword.bearer, shield.bearer], [ItemState.BAGGAGE, army.leader_id])


func test_what_the_baggage_does_not_hold_is_left_when_the_month_ends() -> void:
	var army: ArmyState = _army()
	for _ring: int in 4 + core.content.baggage:
		Items.give(core.content, core.state, army, "copper_ring")
	var banner: ItemState = Items.give(core.content, core.state, army, "sunsteel_blade")
	Items.wear(core.content, army, banner, ItemState.BAGGAGE)
	assert_eq(Items.baggage(army).size(), core.content.baggage + 1, "more than it holds, for now")
	var events: Array[GameEvent] = Items.month_passed(core.content, core.state)
	assert_eq(events.size(), 1)
	assert_eq(DictRead.get_int(events[0].data, "count"), 1)
	assert_eq(Items.baggage(army).size(), core.content.baggage)
	assert_has(army.items, banner, "the least worth is left")
	assert_eq(Items.on_ground(core.state, army.pos)[0].def_id, "copper_ring")
	var bag: ItemState = Items.give(core.content, core.state, army, "travellers_bag")
	assert_eq(Items.room_of(core.content, army), core.content.baggage + core.content.get_item(bag.def_id).room)


func test_items_lie_on_the_ground_until_somebody_takes_them() -> void:
	var army: ArmyState = _army()
	var blade: ItemState = Items.give(core.content, core.state, army, "sunsteel_blade")
	var helm: ItemState = Items.give(core.content, core.state, army, "iron_helm")
	assert_false(core.submit(TakeItemsCommand.create(0, army.id)).ok, "nothing there")
	assert_true(core.submit(TakeItemsCommand.create(0, army.id, [blade.id, helm.id] as Array[int], true)).ok)
	assert_true(army.items.is_empty())
	assert_eq(Items.on_ground(core.state, army.pos).size(), 2)
	assert_false(core.submit(TakeItemsCommand.create(0, army.id, [999] as Array[int])).ok)
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	assert_eq(GameState.from_dict(data).checksum(), core.state.checksum(), "saved with the game")
	assert_true(core.submit(TakeItemsCommand.create(0, army.id, [helm.id] as Array[int])).ok)
	assert_eq(helm.bearer, ItemState.BAGGAGE)
	assert_true(core.submit(TakeItemsCommand.create(0, army.id)).ok, "all the rest")
	assert_eq(army.items.size(), 2)
	assert_true(core.state.ground.is_empty())


func test_an_army_that_is_gone_leaves_its_items_and_others_find_them() -> void:
	var army: ArmyState = _army()
	Items.give(core.content, core.state, army, "sunsteel_blade")
	core.state.remove_army(army.id)
	var lies: WorldPos = WorldPos.at(0, Vector2i(0, 0))
	assert_eq(Items.on_ground(core.state, lies).size(), 1)
	var mine: ArmyState = _army()
	Items.month_passed(core.content, core.state)
	assert_true(mine.items.is_empty(), "the player chooses for themselves")
	core.state.remove_army(mine.id)
	var bandits: ArmyState = _army({"militia": 2}, Vector2i(0, 0), GameState.NEUTRAL)
	Items.month_passed(core.content, core.state)
	assert_eq(bandits.items.size(), 1)
	assert_true(core.state.ground.is_empty())


func test_bound_items_stay_with_their_bearer_and_go_with_it() -> void:
	var army: ArmyState = _army()
	var cube: ItemState = Items.give(core.content, core.state, army, "war_banner")
	cube.bound = true
	assert_eq(cube.bearer, army.leader_id)
	assert_false(core.submit(EquipItemCommand.create(0, army.id, cube.id, ItemState.BAGGAGE)).ok)
	assert_false(core.submit(TakeItemsCommand.create(0, army.id, [cube.id] as Array[int], true)).ok)
	var shield: ItemState = Items.give(core.content, core.state, army, "oak_shield")
	shield.bound = true
	var sword: ItemState = Items.give(core.content, core.state, army, "two_handed_sword")
	assert_false(core.submit(EquipItemCommand.create(0, army.id, sword.id, army.leader_id)).ok, "the shield cannot make way")
	army.items.erase(sword)
	army.units.clear()
	Items.drop_from_dead(army)
	assert_true(army.items.is_empty())


func test_bandits_go_for_what_lies_in_their_sight() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppppppp", "pppppppppp"]))
	var band: ArmyState = _army({"bandit": 6}, Vector2i(1, 0), GameState.NEUTRAL)
	band.band = BandState.new()
	band.band.def_id = "bandits"
	var def: BandDef = core.content.bands["bandits"]
	core.state.drop(WorldPos.at(0, Vector2i(6, 1)), [ItemState.create(core.state.new_id(), "sunsteel_blade")] as Array[ItemState])
	assert_null(Bands._choose(core.content, core.state, band, def, Eyes.of_army(core.content, core.state, band)), "too far away to see")
	band.pos = WorldPos.at(0, Vector2i(4, 0))
	var goal: WorldPos = Bands._choose(core.content, core.state, band, def, Eyes.of_army(core.content, core.state, band))
	assert_not_null(goal)
	if goal != null:
		assert_eq(goal.cell, Vector2i(6, 1))


func test_what_an_army_wears_moves_it_once() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 2})
	var before: int = army.max_ap(core.content)
	for unit: UnitState in army.units:
		Items.wear(core.content, army, Items.give(core.content, core.state, army, "boots_of_striding"), unit.id)
	assert_eq(army.max_ap(core.content), before + core.content.get_item("boots_of_striding").army_move)
