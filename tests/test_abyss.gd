extends GutTest
## The four treasures of the deep, and what lies and swims in the Abyss ([Treasures], [Abyss]).

var _content: ContentDB
var _core: GameCore
var _state: GameState
var _sea: int = 0


func before_all() -> void:
	_content = ContentDB.load_from_dir()


func before_each() -> void:
	var setup: GameSetup = GameSetup.create(7, _content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.roaming = true
	setup.add_seat("A", "dawn_covenant", false)
	setup.add_seat("B", "dusk_conclave", true)
	_core = GameCore.new_game(_content, setup)
	_state = _core.state
	_sea = _state.world_index_of("underwater")


func _army() -> ArmyState:
	for army: ArmyState in _state.armies_of(0):
		if not army.leaderless():
			return army
	return null


func _soldier(army: ArmyState) -> UnitState:
	for unit: UnitState in army.units:
		if not _content.get_unit(unit.def_id).commander:
			return unit
	return null


func _on(kind: String) -> SiteState:
	return _state.sites_of_kinds([kind])[0]


func test_content_is_sound() -> void:
	assert_eq(_content.errors.size(), 0, str(_content.errors))


# --- The items ---

func test_a_swallowed_pill_makes_a_commander_who_can_lead() -> void:
	var army: ArmyState = _army()
	var unit: UnitState = _soldier(army)
	var was: UnitDef = _content.get_unit(unit.def_id)
	var pill: ItemState = Items.give(_content, _state, army, "pill_of_command")
	assert_eq(pill.bearer, ItemState.BAGGAGE, "nobody wears it")
	assert_false(EquipItemCommand.create(0, army.id, pill.id, unit.id).validate(_content, _state).ok)
	var room: int = Leadership.of(_content, army)
	assert_true(_core.submit(UseItemCommand.create(0, army.id, pill.id, unit.id)).ok)
	var now: UnitDef = _content.get_unit(unit.def_id)
	assert_true(now.commander)
	assert_eq(now.leadership, UnitDef.DEFAULT_LEADERSHIP)
	assert_eq(now.attack, was.attack, "it fights as before")
	assert_eq(_content.slots_of(now), _content.slots_of(was))
	assert_eq(Leadership.of(_content, army), room + UnitDef.DEFAULT_LEADERSHIP)
	assert_null(army.get_item(pill.id), "the pill is gone")
	var again: UnitState = UnitState.from_dict(unit.to_dict())
	assert_true(_content.get_unit(again.def_id).commander, "it stays one in a saved game")


func test_a_commander_cannot_swallow_it() -> void:
	var army: ArmyState = _army()
	var pill: ItemState = Items.give(_content, _state, army, "pill_of_command")
	assert_false(UseItemCommand.create(0, army.id, pill.id, army.leader_id).validate(_content, _state).ok)


func test_troops_without_a_commander_get_one() -> void:
	var guard: ArmyState = Leadership.guard_on(_state, _army().pos, 0)
	guard.units.append(UnitState.create(_state.new_id(), _content.get_unit("militia")))
	var pill: ItemState = Items.give(_content, _state, guard, "pill_of_command")
	assert_true(guard.leaderless())
	assert_true(_core.submit(UseItemCommand.create(0, guard.id, pill.id, guard.units[0].id)).ok)
	assert_false(guard.leaderless())


func test_the_command_can_be_saved() -> void:
	var command: UseItemCommand = UseItemCommand.create(0, 4, 5, 6)
	var read: UseItemCommand = CommandCodec.from_dict(command.to_dict()) as UseItemCommand
	assert_eq([read.army_id, read.item_id, read.unit_id], [4, 5, 6])


func test_the_cloak_makes_ethereal_and_shields_from_blows() -> void:
	var army: ArmyState = _army()
	var unit: UnitState = _soldier(army)
	var cloak: ItemState = Items.give(_content, _state, army, "ethereal_cloak")
	Items.wear(_content, army, cloak, unit.id)
	var def: UnitDef = Items.fighting_def(_content, army, unit)
	assert_true(def.has_rule(TraitDef.ETHEREAL))
	var base: UnitDef = _content.get_unit(unit.def_id)
	for type_id: String in DamageTypes.PHYSICAL:
		assert_eq(def.resist_to(type_id), mini(base.resist_to(type_id) + 70, 100))
	assert_eq(def.resist_to(DamageTypes.FIRE), base.resist_to(DamageTypes.FIRE))


func test_the_living_flame_fuses_for_good() -> void:
	var army: ArmyState = _army()
	var unit: UnitState = _soldier(army)
	var flame: ItemState = Items.give(_content, _state, army, "living_flame")
	assert_eq(flame.bearer, ItemState.BAGGAGE, "the leader does not put it on unasked")
	assert_true(_core.submit(EquipItemCommand.create(0, army.id, flame.id, unit.id)).ok)
	assert_null(army.get_item(flame.id))
	assert_eq(unit.traits["living_flame"], Traits.FOREVER)
	var def: UnitDef = Items.fighting_def(_content, army, unit)
	assert_eq(def.resist_to(DamageTypes.FIRE), 100)
	Traits.month_passed(_content, _state)
	assert_true(unit.traits.has("living_flame"))


func test_flares_burn_friend_and_foe_but_not_the_fireproof() -> void:
	var content: ContentDB = ContentDB.load_from_dir()
	content.traits["living_flame"].rules["flares"] = 100
	var burning: ArmyState = _band(0, ["militia", "militia", "militia", "militia"])
	burning.units[0].traits["living_flame"] = 0
	burning.units[1].traits["fire_proof_for_test"] = 0
	var proof: TraitDef = TraitDef.new()
	proof.id = "fire_proof_for_test"
	proof.resist["fire"] = 100
	content.traits[proof.id] = proof
	var foes: ArmyState = _band(1, ["militia", "militia", "militia", "militia"])
	var friend_hurt: bool = false
	var foe_hurt: bool = false
	var flared: int = 0
	for battle_seed: int in 6:
		for unit: UnitState in burning.units + foes.units:
			unit.hp = content.get_unit(unit.def_id).hp
		var report: Battle.Report = Battle.fight(content, GameRng.from_seed(battle_seed), [burning], [foes])
		for action: Dictionary in report.actions:
			var who: int = DictRead.get_int(action, "unit")
			if action["kind"] == "flare":
				flared += 1
				assert_eq(who, burning.units[0].id)
			if action["kind"] == "tick" and action["effect"] == BattleEffects.BURNING:
				assert_ne(who, burning.units[1].id, "the fireproof one is not burned")
				assert_ne(who, burning.units[0].id, "nor the burning one itself")
				friend_hurt = friend_hurt or burning.has_unit(who)
				foe_hurt = foe_hurt or foes.has_unit(who)
	assert_gt(flared, 0)
	assert_true(friend_hurt)
	assert_true(foe_hurt)


func _band(side: int, kinds: Array[String]) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = 9000 + side
	army.owner = side
	army.pos = WorldPos.at(0, Vector2i.ZERO)
	for index: int in kinds.size():
		army.units.append(UnitState.create(9100 + side * 100 + index, _content.get_unit(kinds[index])))
	return army


func test_the_scroll_waits_for_a_library() -> void:
	var army: ArmyState = _army()
	var scroll: ItemState = Items.give(_content, _state, army, "scroll_of_mass_teleportation")
	assert_eq(scroll.bearer, ItemState.BAGGAGE)
	assert_false(UseItemCommand.create(0, army.id, scroll.id, army.leader_id).validate(_content, _state).ok)


# --- Treasures, wrecks and maps ---

func test_treasures_and_wrecks_lie_in_the_abyss() -> void:
	var places: Array[Vector3i] = Treasures.places_of(_state, "sunken_treasure")
	assert_gt(places.size(), 0)
	var tiles: Array[Vector3i] = places.duplicate()
	for site: SiteState in _state.sites_of_kinds(["ancient_wreck"]):
		tiles.append(Pathfinder.node(site.pos))
	assert_gt(tiles.size(), places.size(), "wrecks too")
	for at: Vector3i in tiles:
		assert_eq(at.z, _sea)
		assert_eq(_state.worlds[_sea].terrain_at(Vector2i(at.x, at.y)), "abyssal_plain")


func test_a_treasure_is_not_there_for_anybody_to_see() -> void:
	assert_eq(_state.sites_of_kinds(["sunken_treasure"]).size(), 0, "no site on the map")
	var army: ArmyState = _army()
	army.pos = Pathfinder.pos_of(Treasures.places_of(_state, "sunken_treasure")[0])
	assert_null(_state.site_at(army.pos))
	assert_eq(ConquestRules.enter(_content, _state, army).size(), 0, "walking over it finds nothing")
	assert_eq(_state.players[0].marks.size(), 0)


func test_a_shovel_digs_it_up_once() -> void:
	var army: ArmyState = _army()
	var shovel: ItemState = Items.give(_content, _state, army, "shovel")
	var node: Vector3i = Treasures.places_of(_state, "sunken_treasure")[0]
	_state.players[0].marks.append(node)
	army.pos = Pathfinder.pos_of(node)
	army.rest(_content)
	var gold: int = _state.players[0].resources["gold"]
	var items: int = army.items.size()
	assert_true(_core.submit(UseItemCommand.create(0, army.id, shovel.id)).ok)
	assert_gt(_state.players[0].resources["gold"], gold)
	assert_eq(army.items.size(), items + 1, "the shovel is kept, and there is something new")
	assert_true(_content.get_loot_table("sunken_treasure").items.has(army.items[items].def_id))
	assert_false(_state.buried.has(node))
	assert_eq(_state.players[0].marks.size(), 0)
	assert_eq(army.ap, 0)
	assert_false(UseItemCommand.create(0, army.id, shovel.id).validate(_content, _state).ok, "no time left this month")


func test_digging_elsewhere_finds_nothing() -> void:
	var army: ArmyState = _army()
	var shovel: ItemState = Items.give(_content, _state, army, "shovel")
	var result: CommandResult = _core.submit(UseItemCommand.create(0, army.id, shovel.id))
	assert_true(result.ok)
	assert_eq(result.events.size(), 1)
	assert_false(DictRead.get_bool(result.events[0].data, "found"))
	assert_not_null(army.get_item(shovel.id))


func test_a_wreck_stays_empty() -> void:
	var site: SiteState = _on("ancient_wreck")
	var army: ArmyState = _army()
	army.pos = site.pos.duplicate_pos()
	ConquestRules.enter(_content, _state, army)
	assert_eq(_state.site_at(army.pos).def_id, "emptied_wreck")
	assert_eq(ConquestRules.enter(_content, _state, army).size(), 0)
	assert_eq(_state.site_at(army.pos).owner, GameState.NOBODY)


func test_a_map_marks_a_treasure() -> void:
	var army: ArmyState = _army()
	var places: int = Treasures.places_of(_state, "sunken_treasure").size()
	for count: int in places:
		var map: ItemState = Items.give(_content, _state, army, "treasure_map")
		assert_true(_core.submit(UseItemCommand.create(0, army.id, map.id)).ok)
		assert_null(army.get_item(map.id))
		assert_eq(_state.players[0].marks.size(), count + 1)
	var late: ItemState = Items.give(_content, _state, army, "treasure_map")
	assert_false(UseItemCommand.create(0, army.id, late.id).validate(_content, _state).ok, "there is none left to show")


func test_what_is_buried_and_marked_is_saved() -> void:
	Treasures.show_one(_state, 0, "sunken_treasure")
	var text: String = JSON.stringify(_state.to_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var read: GameState = GameState.from_dict(parsed)
	assert_eq(read.buried, _state.buried)
	assert_eq(read.players[0].marks, _state.players[0].marks)


func test_no_map_is_found_when_nothing_is_left() -> void:
	_state.buried.clear()
	for _n: int in 300:
		assert_ne(Items.roll(_content, _state, "ancient_treasure"), "treasure_map")


# --- Attacking onward from a site ---

## A free tile, one beside it, and an enemy army on that one; the first has an empty site of [param holder].
func _town_and_foe(holder: int) -> Array[WorldPos]:
	for army: ArmyState in _state.roaming_armies().duplicate():
		_state.remove_army(army.id)
	var from: WorldPos = _army().pos
	var map: WorldMap = _state.worlds[from.world]
	for y: int in range(1, map.height - 1):
		for x: int in range(1, map.width - 3):
			var row: Array[WorldPos] = [WorldPos.at(from.world, Vector2i(x, y)), WorldPos.at(from.world, Vector2i(x + 1, y)), WorldPos.at(from.world, Vector2i(x + 2, y))]
			if row.all(func(pos: WorldPos) -> bool: return map.terrain_at(pos.cell) == "plains" and _state.site_at(pos) == null and _state.armies_at(pos).is_empty()):
				var town: SiteState = SiteState.create(_state.new_id(), _content.get_site("village"), row[1])
				town.owner = holder
				_state.sites[town.id] = town
				var foe: ArmyState = _band(1, ["militia"])
				foe.id = _state.new_id()
				foe.pos = row[2]
				_state.armies[foe.id] = foe
				return row
	return []


func test_attacking_onward_takes_the_town_it_attacks_from() -> void:
	var row: Array[WorldPos] = _town_and_foe(1)
	assert_eq(row.size(), 3)
	var army: ArmyState = _army()
	army.pos = row[1].duplicate_pos()
	army.rest(_content)
	assert_true(_core.submit(MoveCommand.create(0, army.id, row[2])).ok)
	assert_not_null(army.attack_target)
	assert_eq(_state.site_at(row[1]).owner, 0)


func test_the_ai_goes_for_an_enemy_on_its_own_site() -> void:
	var row: Array[WorldPos] = _town_and_foe(0)
	var foe: ArmyState = _state.armies_at(row[2])[0]
	foe.pos = row[1].duplicate_pos()
	var army: ArmyState = _army()
	army.pos = row[0].duplicate_pos()
	army.rest(_content)
	for _n: int in 10:
		army.units.append(UnitState.create(_state.new_id(), _content.get_unit("dawn_spearman")))
	var reach: Pathfinder.Reach = MovementRules.reach_of(_content, _state, army)
	assert_eq(ConquestBot._hunt(_core, 0, reach, ConquestBot.army_power(_content, army), true), Pathfinder.node(row[1]))


# --- Whale falls and the great beast ---

func test_a_dead_giant_sinks_and_is_eaten_up() -> void:
	_state.fog = true
	for player: PlayerState in _state.players:
		for mask: PackedByteArray in player.explored:
			mask.fill(Sight.MARK)
	var fallen: SiteState = Abyss.sink(_content, _state, _sea)
	assert_not_null(fallen)
	assert_between(fallen.lasts, 6, 9)
	assert_eq(SiteState.from_dict(fallen.to_dict()).lasts, fallen.lasts)
	fallen.owner = 0
	var gone: int = 0
	for _month: int in 9:
		for event: GameEvent in Abyss.month_passed(_content, _state):
			gone += 1 if event.type == GameEvent.WHALE_GONE and event.data["player"] == 0 else 0
	assert_eq(gone, 1)
	assert_null(_state.get_site(fallen.id))


func test_it_draws_hunters() -> void:
	var fallen: SiteState = Abyss.sink(_content, _state, _sea)
	for army: ArmyState in _state.roaming_armies().duplicate():
		if army.pos.world == _sea:
			_state.remove_army(army.id)
	var def: BandDef = _content.bands["hungry_anglers"]
	var pack: ArmyState = null
	for cell: Vector2i in _around(fallen.pos.cell):
		if _content.abyss.terrain.has(_state.worlds[_sea].terrain_at(cell)):
			pack = Bands.spawn_animals(_content, _state, def, WorldPos.at(_sea, cell))
			break
	assert_not_null(pack)
	assert_true(Abyss.carrion(_content, _state, pack, def).equals(fallen.pos))
	Bands.month_passed(_content, _state)
	assert_true(pack.pos.equals(fallen.pos), "it swam to the dead giant")
	pack.band.hunger = 5
	Bands.month_passed(_content, _state)
	assert_true(pack.pos.equals(fallen.pos), "and stays there")
	assert_eq(pack.band.hunger, 0)


func _around(cell: Vector2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y: int in [-1, 0, 1]:
		for x: int in [-1, 0, 1]:
			if Vector2i(x, y) != Vector2i.ZERO and _state.worlds[_sea].in_bounds(cell + Vector2i(x, y)):
				found.append(cell + Vector2i(x, y))
	return found


func test_there_is_one_great_beast_and_whoever_kills_it_has_its_treasure() -> void:
	var beasts: Array[ArmyState] = _state.roaming_armies().filter(func(band: ArmyState) -> bool: return band.band.def_id == "great_beast")
	assert_eq(beasts.size(), 1)
	var beast: ArmyState = beasts[0]
	assert_eq(beast.items.size(), 1)
	var treasure: String = beast.items[0].def_id
	assert_true(_content.get_loot_table("sunken_treasure").items.has(treasure))
	var army: ArmyState = _army()
	Items.loot(_content, beast, army)
	assert_true(army.items.any(func(item: ItemState) -> bool: return item.def_id == treasure))


func test_no_second_beast_appears() -> void:
	for _month: int in 60:
		SeaLife.month_passed(_content, _state, _sea)
	assert_eq(Bands.living_of(_state, _sea, "great_beast"), 1)
