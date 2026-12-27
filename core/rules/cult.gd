class_name Cult
extends RefCounted
## How the Children of the Sunken City grow ([CultDef]). Nobody trains soldiers for them: they take people captive and turn them.
##
## - Captives: after a battle an army of theirs drags off half of the fallen, and a tenth of the people of a place it takes, one for each
##   soldier ([member ArmyState.captives]). At a dock of theirs they are held ([member SiteState.captives]). Who beats the army or takes the
##   place sets them free ([method Horde.set_free]).
## - The changed water ([constant RitualDef.CHANGE]): for some months the captives of a dock drink it. Each month a part of them become Deep
##   Ones, some of them undead servants; at the end nobody is left.
## - The Perfect Cube: their hero, the Herald, carries it and cannot lay it down. It counts who is sacrificed to it
##   ([constant RitualDef.SACRIFICE], [member ItemState.count]). With enough of them he becomes something else ([member CultDef.levels]).
## - When the Herald dies the Cube is gone. Some months later it comes back to a commander at one of their docks, or in the depths of the sea.
##   Whoever uses it becomes the Herald ([method awaken]): at his first level and with none of the sacrifices, but with all his experience.


## The cult of [param player]; null for every other faction.
static func of(content: ContentDB, player: PlayerState) -> CultDef:
	var faction: FactionDef = content.get_faction(player.faction_id) if player != null else null
	return faction.cult if faction != null else null


static func of_army(content: ContentDB, state: GameState, army: ArmyState) -> CultDef:
	return of(content, state.players[army.owner]) if army != null and army.owner >= 0 else null


## A new game: the captives at home, and the Cube in the hands of the Herald.
static func start(content: ContentDB, state: GameState) -> void:
	for player: PlayerState in state.players:
		var cult: CultDef = of(content, player)
		var home: SiteState = state.get_site(player.home_site) if cult != null else null
		if home == null:
			continue
		if cult.captives > 0:
			home.captives[content.regions.people_race] = cult.captives
		for army: ArmyState in state.armies_of(player.id):
			var leader: UnitState = army.commander()
			if leader != null and cult.is_hero(leader.def_id):
				_hand_over(content, state, cult, army, leader)
				break


static func _hand_over(content: ContentDB, state: GameState, cult: CultDef, army: ArmyState, unit: UnitState) -> void:
	var cube: ItemState = Items.give(content, state, army, cult.cube)
	if cube != null and cube.bearer != unit.id:
		Items.wear(content, army, cube, unit.id)


## The Cube [param army] carries, borne by a unit of it; null for none.
static func cube_of(content: ContentDB, state: GameState, army: ArmyState) -> ItemState:
	var cult: CultDef = of_army(content, state, army)
	if cult == null:
		return null
	for item: ItemState in army.items:
		if item.def_id == cult.cube and item.bearer != ItemState.BAGGAGE:
			return item
	return null


## How many sacrifices the next level of [param cult] takes when the Cube has counted [param count]; 0: there is none.
static func next_level(cult: CultDef, count: int) -> int:
	for level: CultDef.Level in cult.levels:
		if level.sacrifices > count:
			return level.sacrifices
	return 0


# --- Captives ---

## The captives [param army] can use where it stands: its own, and those held at a dock of its player there.
static func captives_at(content: ContentDB, state: GameState, army: ArmyState) -> int:
	var home: SiteState = home_at(content, state, army.pos, army.owner)
	return Horde.count(army.captives) + (Horde.count(home.captives) if home != null else 0)


## The dock of player [param owner] at [param pos] where captives are held; null for none.
static func home_at(content: ContentDB, state: GameState, pos: WorldPos, owner: int) -> SiteState:
	var site: SiteState = state.site_at(pos)
	var cult: CultDef = of(content, state.players[owner]) if owner >= 0 else null
	return site if cult != null and site != null and site.owner == owner and site.building == 0 and cult.homes.has(site.def_id) else null


## Takes [param some] of the captives in [param held], from the largest people first. Returns how many there were.
static func _take(held: Dictionary[String, int], some: int) -> int:
	var taken: int = 0
	while taken < some and not held.is_empty():
		var most: String = held.keys()[0]
		for race: String in held:
			if held[race] > held[most]:
				most = race
		var part: int = mini(some - taken, held[most])
		held[most] -= part
		taken += part
		if held[most] <= 0:
			held.erase(most)
	return taken


static func _drag_off(army: ArmyState, race: String, some: int) -> int:
	var part: int = clampi(army.size() - Horde.count(army.captives), 0, some)
	if part > 0:
		army.captives[race] = (army.captives[race] if army.captives.has(race) else 0) + part
	return part


## After a battle: captives of the beaten are free, and a cult that won drags off a part of the fallen ([param dead], unit ids).
static func after_battle(content: ContentDB, state: GameState, winners: Array[ArmyState], losers: Array[ArmyState], dead: Array[int]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in losers:
		# An attacker who was only beaten back keeps those it still can hold.
		var left: int = army.units.filter(func(unit: UnitState) -> bool: return not dead.has(unit.id)).size() if not army.captives.is_empty() else 0
		if not army.captives.is_empty() and (left == 0 or losers[0].attack_target == null):
			events.append(Horde.set_free(state, army.captives, army.pos, army.owner, winners[0].owner if not winners.is_empty() else GameState.NEUTRAL))
	var cult: CultDef = of_army(content, state, winners[0]) if not winners.is_empty() else null
	if cult == null or not state.regions:
		return events
	var fell: Dictionary[int, bool] = {}
	for unit_id: int in dead:
		fell[unit_id] = true
	var caught: Dictionary[String, int] = {}
	for loser: ArmyState in losers:
		for unit: UnitState in loser.units:
			var race: String = Population.race_of(content, content.get_unit(unit.def_id)) if fell.has(unit.id) else ""
			if not race.is_empty():
				caught[race] = (caught[race] if caught.has(race) else 0) + 1
	var all: int = 0
	for race: String in caught:
		var some: int = floori(caught[race] * cult.catches / 100.0)
		for army: ArmyState in winners:
			var part: int = _drag_off(army, race, some)
			some -= part
			all += part
	if all > 0:
		events.append(_told_taken(winners[0], all))
	return events


## [param army] took [param site]: a part of the people who lived or worked there go with it.
static func after_conquest(content: ContentDB, state: GameState, army: ArmyState, site: SiteState) -> Array[GameEvent]:
	var cult: CultDef = of_army(content, state, army)
	var region: RegionMap.Region = Population.region_at(state, site.pos) if cult != null else null
	var def: SiteDef = content.get_site(site.def_id)
	if region == null or def == null:
		return []
	var some: int = ceili(maxi(def.people, site.worker_count()) * cult.conquest / 100.0)
	var most: String = ""
	for race: String in region.free:
		if most.is_empty() or region.free[race] > region.free[most]:
			most = race
	if most.is_empty():
		return []
	var part: int = _drag_off(army, most, mini(some, region.free[most]))
	if part <= 0:
		return []
	region.free[most] -= part
	return [_told_taken(army, part)]


static func _told_taken(army: ArmyState, count: int) -> GameEvent:
	return GameEvent.make(GameEvent.CAPTIVES_TAKEN, {"player": army.owner, "army": army.id, "count": count, "pos": army.pos.to_dict()})


# --- Rituals ---

## Why [param army] cannot cast [param ritual] here; "" when it can.
static func refusal(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef) -> String:
	if ritual.kind == RitualDef.SACRIFICE:
		if cube_of(content, state, army) == null:
			return Lang.t("Only whoever carries the Cube can do that.")
		if ritual.count > 0 and captives_at(content, state, army) == 0:
			return Lang.t("There are no captives here.")
		return ""
	var home: SiteState = home_at(content, state, army.pos, army.owner)
	if home == null:
		return Lang.t("The army must stand at a dock of yours.")
	if home.water > 0:
		return Lang.n("The water here is changed already, for %d more month.", "The water here is changed already, for %d more months.", home.water) % home.water
	return "" if captives_at(content, state, army) > 0 else Lang.t("There are no captives here who could drink it.")


## Offers up to [param ritual]'s number of captives to the Cube of [param army], and those who die once and for all with the first offering. Returns
## the events; [param told] gets how many.
static func offer(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef, told: Dictionary) -> Array[GameEvent]:
	var home: SiteState = home_at(content, state, army.pos, army.owner)
	var given: int = _take(army.captives, ritual.count)
	if home != null and given < ritual.count:
		given += _take(home.captives, ritual.count - given)
	told["count"] = given + ritual.others
	Economy.add(state.players[army.owner], ritual.gain)
	return _feed(content, state, army, given + ritual.others)


## The Cube of [param army] counts [param some] more sacrifices; its bearer changes when they are enough.
static func _feed(content: ContentDB, state: GameState, army: ArmyState, some: int) -> Array[GameEvent]:
	var cube: ItemState = cube_of(content, state, army)
	var cult: CultDef = of_army(content, state, army)
	cube.count += some
	var bearer: UnitState = Items.unit_in(army, cube.bearer)
	var reached: CultDef.Level = cult.levels[0]
	for level: CultDef.Level in cult.levels:
		reached = level if cube.count >= level.sacrifices else reached
	if bearer == null or bearer.def_id == reached.unit:
		return []
	Training.become(content, bearer, content.get_unit(reached.unit))
	bearer.hp = Traits.fighting_def(content, army, bearer).hp
	return [GameEvent.make(GameEvent.HERALD_CHANGED, {"player": army.owner, "army": army.id, "level": cult.levels.find(reached) + 1, "unit": reached.unit})]


## The water of the dock where [param army] stands is changed for [param months] months; its captives stay there.
static func change_water(content: ContentDB, state: GameState, army: ArmyState, months: int) -> void:
	var home: SiteState = home_at(content, state, army.pos, army.owner)
	home.water = months
	_unload(army, home)


static func _unload(army: ArmyState, home: SiteState) -> void:
	for race: String in army.captives:
		home.captives[race] = (home.captives[race] if home.captives.has(race) else 0) + army.captives[race]
	army.captives.clear()


# --- Month by month ---

static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var cult: CultDef = of(content, player)
		if cult == null or player.eliminated:
			continue
		for army: ArmyState in state.armies_of(player.id, true):
			var home: SiteState = home_at(content, state, army.pos, player.id) if not army.captives.is_empty() else null
			if home != null:
				_unload(army, home)
		for site: SiteState in state.sites_of(player.id):
			if site.water > 0:
				events.append_array(_drink(content, state, player, cult, site))
		events.append_array(_follow_the_cube(content, state, player, cult))
	return events


## The captives at [param site] drink the changed water: as many change as must until the last month.
static func _drink(content: ContentDB, state: GameState, player: PlayerState, cult: CultDef, site: SiteState) -> Array[GameEvent]:
	var some: int = _take(site.captives, ceili(Horde.count(site.captives) / float(site.water)))
	site.water -= 1
	if some <= 0:
		return []
	var turned: Dictionary[String, int] = HordeDef.draw(cult.changed, some, state.rng.derived(["water", state.turn, site.id]))
	for unit_id: String in turned:
		if turned[unit_id] > 0:
			var army: ArmyState = Leadership.guard_on(state, site.pos, player.id)
			var fresh: bool = army.is_empty()
			for _i: int in turned[unit_id]:
				army.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))
			if fresh:
				army.rest(content)
	ArmyState.moves += 1
	return [GameEvent.make(GameEvent.WATER_TURNED, {"player": player.id, "site": site.id, "count": some, "left": site.water, "pos": site.pos.to_dict()})]


## Keeps an eye on the Cube of [param player]: with its bearer, lost since he died, or back again.
static func _follow_the_cube(content: ContentDB, state: GameState, player: PlayerState, cult: CultDef) -> Array[GameEvent]:
	for army: ArmyState in state.armies_of(player.id, true):
		for item: ItemState in army.items:
			if item.def_id == cult.risen:
				return []
			if item.def_id != cult.cube:
				continue
			var bearer: UnitState = Items.unit_in(army, item.bearer)
			if bearer != null:
				player.herald_xp = bearer.xp
				player.cube_back = 0
				return []
	if player.cube_back == 0:
		player.cube_back = state.turn + cult.returns
		return [GameEvent.make(GameEvent.CUBE_LOST, {"player": player.id, "months": cult.returns})]
	if state.turn < player.cube_back:
		return []
	var finder: ArmyState = _finder(content, state, player)
	if finder == null:
		return []
	Items.give(content, state, finder, cult.risen)
	player.cube_back = 0
	if player.is_ai:
		var chosen: UnitState = finder.commander()
		for item: ItemState in finder.items:
			if item.def_id == cult.risen:
				finder.items.erase(item)
				break
		return awaken(content, state, finder, chosen)
	return [GameEvent.make(GameEvent.CUBE_RISEN, {"player": player.id, "army": finder.id, "pos": finder.pos.to_dict()})]


## Whom the Cube comes to: a commander at a dock of [param player], or in the depths of the sea; of several the best leader.
static func _finder(content: ContentDB, state: GameState, player: PlayerState) -> ArmyState:
	var best: ArmyState = null
	var most: int = -1
	for army: ArmyState in state.armies_of(player.id):
		if army.leaderless() or Builders.leads(content, army):
			continue
		if home_at(content, state, army.pos, player.id) == null and Depths.sea_of(content, state, army.pos.world) == null:
			continue
		var lead: int = content.get_unit(army.commander().def_id).leadership
		if lead > most:
			best = army
			most = lead
	return best


## Whether [param unit] can become the Herald: a commander who is no builder.
static func can_awaken(content: ContentDB, unit: UnitState) -> bool:
	var def: UnitDef = content.get_unit(unit.def_id) if unit != null else null
	return def != null and def.commander and not def.builder


## [param unit] of [param army] uses the Cube and becomes the Herald: at the first level, with none of the sacrifices, but as experienced as he was.
static func awaken(content: ContentDB, state: GameState, army: ArmyState, unit: UnitState) -> Array[GameEvent]:
	var player: PlayerState = state.players[army.owner]
	var cult: CultDef = of(content, player)
	Training.become(content, unit, content.get_unit(cult.levels[0].unit))
	unit.xp = maxi(unit.xp, player.herald_xp)
	unit.spells = PackedStringArray()
	unit.hp = Traits.fighting_def(content, army, unit).hp
	_hand_over(content, state, cult, army, unit)
	return [GameEvent.make(GameEvent.HERALD_CHANGED, {"player": army.owner, "army": army.id, "level": 1, "unit": unit.def_id, "again": true})]
