extends GutTest
## Items: commanders wear them, they change battle stats, movement and income, they can be passed around, and
## they come from sites, rituals and beaten armies.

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


func test_equipping_swaps_the_slot_and_only_commanders_wear() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 2})
	var helm: ItemState = Items.give(core.content, core.state, army, "iron_helm")
	var circlet: ItemState = Items.give(core.content, core.state, army, "circlet_of_focus")
	var result: CommandResult = core.submit(EquipItemCommand.create(0, army.id, circlet.id, army.leader_id))
	assert_true(result.ok, result.reason)
	assert_eq(circlet.bearer, army.leader_id)
	assert_eq(helm.bearer, ItemState.BAGGAGE, "the old helm went to the baggage")
	var spearman: UnitState = army.units[1]
	assert_false(core.submit(EquipItemCommand.create(0, army.id, helm.id, spearman.id)).ok, "a spearman cannot wear it")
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
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(1, 0))))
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
