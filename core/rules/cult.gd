class_name Cult
extends RefCounted
## How the Children of the Sunken City grow ([CultDef]). Nobody trains soldiers for them: they take people captive and turn them.
##
## - Captives: after a battle an army of theirs drags off half of the fallen, and a tenth of the people of a place it takes, one for each
##   soldier ([member ArmyState.captives]). At a dock of theirs they are held ([member SiteState.captives]). Who beats the army or takes the
##   place sets them free ([method Horde.set_free]).
## - The changed water ([constant RitualDef.CHANGE]): for some months the captives of a dock drink it. Each month a part of them become Deep
##   Ones, newly turned and weak for the most part; at the end nobody is left.
## - Of those who die in its rituals a few stand up again as ghouls, and a ritual of its own makes many of them ([Rites]).
## - Their buildings ([member SiteDef.thralls]) have captives for workers, who come from the nearest docks and pens when one is begun. Black
##   Nets and Drowned Pens make goods by their work; a Tide Altar offers some to the Cube each month, wherever it is, unless told to rest. A
##   Spawning Pool stands in for hiring: each month the stars ask for a number of captives, and nobody knows what comes out ([method asked],
##   [method offer_to_pool]). Those two also use the captives of docks and pens near them ([CultOrderCommand]).
##   A Flesh Loom makes one large Deep One of several small ones who stand there ([method weave]). A Bone Reef guards what its holder has near
##   it beneath the sea with stinging bones ([method reef_layout]), a Deep Gate keeps the weight of the deep sea off armies ([method gated]).
##   In a Dream Cradle captives sleep and dream of far places ([method _dream]). A Slave Hulk is a ship that holds captives
##   ([member UnitDef.holds]). A False Light draws enemy fleets that come near: they cannot sail on, some wake, the others are wrecked and their
##   crews are captives ([method _shine]).
## - Cultists: the Herald makes one of 50 captives ([member RitualDef.unit]). A cultist rises by the captives he sacrifices himself: from a
##   baseline on each offering may be the one, and with every milestone it is likelier ([member CultDef.paths], [member UnitState.offered]).
## - The Perfect Cube: their hero, the Herald, carries it and cannot lay it down. It counts who is sacrificed to it
##   ([constant RitualDef.SACRIFICE], [member ItemState.count]). With enough of them he becomes something else ([member CultDef.levels]).
##   His third level takes an item instead: he finds it himself in the Sunken Cities, month by month ([method _search]).
## - When the Herald dies the Cube is gone. Some months later it comes back to a commander at one of their docks, or in the depths of the sea.
##   Whoever uses it becomes the Herald ([method awaken]): at his first level and with none of the sacrifices, but with all his experience.


## Where a cult has its first places beneath the sea, tried in this order: at least so many tiles from the sites of others (x), at most so many from its
## home (y), and in no region that somebody else commands (z: 1).
const BELOW: Array[Vector3i] = [Vector3i(4, 10, 1), Vector3i(2, 16, 1), Vector3i(3, 40, 1), Vector3i(1, 60, 0)]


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


## What a cult has beneath the sea from the start ([member CultDef.below]): on free ground nearest to its home, away from the sites of others, finished and
## with captives. Run when everything else beneath the sea is there.
static func start_below(content: ContentDB, state: GameState) -> void:
	for player: PlayerState in state.players:
		var cult: CultDef = of(content, player)
		var home: SiteState = state.get_site(player.home_site) if cult != null else null
		var below: int = Depths.beneath(state, home.pos.world) if home != null else -1
		if below < 0 or cult.below.is_empty():
			continue
		# The others stand near the first.
		var near: WorldPos = WorldPos.at(below, home.pos.cell)
		for site_id: String in cult.below:
			for _one: int in cult.below[site_id]:
				var at: WorldPos = _free_below(content, state, player.id, content.get_site(site_id), near)
				if at == null:
					break
				var site: SiteState = SiteState.create(state.new_id(), content.get_site(site_id), at)
				site.owner = player.id
				if cult.below_captives > 0:
					site.captives[content.regions.people_race] = cult.below_captives
				state.sites[site.id] = site
				near = at
		if state.regions:
			RegionControl.settle(content, state, player.id)


## The free tile nearest to [param near] on which [param kind] can stand, with no site beside it, by the rules of [constant BELOW]; null for none.
static func _free_below(content: ContentDB, state: GameState, player: int, kind: SiteDef, near: WorldPos) -> WorldPos:
	var map: WorldMap = state.worlds[near.world]
	for rule: Vector3i in BELOW:
		for ring: int in rule.y + 1:
			for y: int in range(-ring, ring + 1):
				for x: int in range(-ring, ring + 1) if absi(y) == ring else ([-ring, ring] as Array[int]):
					var at: WorldPos = WorldPos.at(near.world, near.cell + Vector2i(x, y))
					if not map.in_bounds(at.cell) or not kind.build.terrain.has(map.terrain_at(at.cell)) or not state.armies_at(at).is_empty() \
							or not state.sites_within(at.world, Rect2i(at.cell - Vector2i.ONE, Vector2i(3, 3))).is_empty():
						continue
					var ruler: int = Population.commander_of(content, state, at.world, state.worlds[at.world].regions.region_at(at.cell)) if rule.z == 1 and state.regions else player
					if ruler != player and ruler != GameState.NOBODY:
						continue
					var around: Rect2i = Rect2i(at.cell - Vector2i.ONE * rule.x, Vector2i.ONE * (rule.x * 2 + 1))
					if state.sites_within(at.world, around).all(func(other: SiteState) -> bool: return other.owner == player):
						return at
	return null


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


## The docks and pens of player [param owner] with captives, the nearest to [param pos] first; only those within [param reach] tiles, above
## and beneath the sea alike, unless it is below 0.
static func keepers(content: ContentDB, state: GameState, owner: int, pos: WorldPos, reach: int = -1) -> Array[SiteState]:
	var found: Array[SiteState] = []
	var cult: CultDef = of(content, state.players[owner])
	for site: SiteState in state.sites_of(owner):
		if cult != null and cult.homes.has(site.def_id) and site.building == 0 and not site.captives.is_empty() \
				and (reach < 0 or _gap(state, pos, site.pos) <= reach):
			found.append(site)
	found.sort_custom(func(a: SiteState, b: SiteState) -> bool:
		var one: int = _gap(state, pos, a.pos)
		var other: int = _gap(state, pos, b.pos)
		return one < other or (one == other and a.id < b.id))
	return found


static func _gap(state: GameState, a: WorldPos, b: WorldPos) -> int:
	var away: Vector2i = (a.cell - b.cell).abs()
	var joined: bool = a.world == b.world or state.worlds[a.world].above == b.world or state.worlds[b.world].above == a.world
	return maxi(away.x, away.y) + (0 if joined else 100000)


## How many captives all docks and pens of player [param owner] hold.
static func held_by(content: ContentDB, state: GameState, owner: int) -> int:
	var count: int = 0
	for site: SiteState in keepers(content, state, owner, WorldPos.new()):
		count += Horde.count(site.captives)
	return count


## All captives of player [param owner], by where they are: "held" in docks and pens, "working" in other buildings (those being put up
## included), "dragged" along by armies.
static func whereabouts(content: ContentDB, state: GameState, owner: int) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {"held": held_by(content, state, owner), "working": 0, "dragged": 0}
	for site: SiteState in state.sites_of(owner):
		found["working"] += Horde.count(site.captives)
	found["working"] -= found["held"]
	for army: ArmyState in state.armies_of(owner):
		found["dragged"] += Horde.count(army.captives)
	return found


## How many captives other docks and pens in reach of [param place] hold.
static func held_near(content: ContentDB, state: GameState, place: SiteState) -> int:
	var count: int = 0
	for site: SiteState in keepers(content, state, place.owner, place.pos, of(content, state.players[place.owner]).reach):
		count += Horde.count(site.captives) if site != place else 0
	return count


## Up to [param some] captives come to [param place] from the nearest docks and pens of its holder. Returns how many.
static func bring(content: ContentDB, state: GameState, place: SiteState, some: int, reach: int = -1) -> int:
	var brought: int = 0
	for site: SiteState in keepers(content, state, place.owner, place.pos, reach):
		if site != place and brought < some:
			brought += _take(site.captives, some - brought, place.captives)
	return brought


## Whether the builders of [param player] know how to put up [param building], or to enlarge something into it. Those of a cult know what is made for
## captives and little else ([member CultDef.builds]); everybody else knows all the rest.
static func can_build(content: ContentDB, player: PlayerState, building: SiteDef) -> bool:
	var cult: CultDef = of(content, player)
	return (cult == null) == (building.thralls == null) or (cult != null and cult.builds.has(building.id))


## How many times the captives at [param site] make its income.
static func loads(thralls: SiteDef.Thralls, site: SiteState) -> int:
	return floori(mini(Horde.count(site.captives), thralls.most) / float(thralls.each)) if thralls.each > 0 else 0


## Takes [param some] of the captives in [param held], from the largest people first, into [param into]. Returns how many there were.
static func _take(held: Dictionary[String, int], some: int, into: Dictionary[String, int] = {}) -> int:
	var taken: int = 0
	while taken < some and not held.is_empty():
		var most: String = held.keys()[0]
		for race: String in held:
			if held[race] > held[most]:
				most = race
		var part: int = mini(some - taken, held[most])
		held[most] -= part
		taken += part
		into[most] = (into[most] if into.has(most) else 0) + part
		if held[most] <= 0:
			held.erase(most)
	return taken


## How many captives [param army] can take along: one for each soldier, and what its ships hold.
static func room_of(content: ContentDB, army: ArmyState) -> int:
	var room: int = army.size()
	for unit: UnitState in army.units:
		room += content.get_unit(unit.def_id).holds
	return room


static func _drag_off(content: ContentDB, army: ArmyState, race: String, some: int) -> int:
	var part: int = clampi(room_of(content, army) - Horde.count(army.captives), 0, some)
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
			var part: int = _drag_off(content, army, race, some)
			some -= part
			all += part
	if all > 0:
		events.append(_told_taken(winners[0], all))
	var fed: GameEvent = Hunger.eat_dead(content, state, winners, losers, fell, all)
	if fed != null:
		events.append(fed)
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
	var part: int = _drag_off(content, army, most, mini(some, region.free[most]))
	if part <= 0:
		return []
	region.free[most] -= part
	return [_told_taken(army, part)]


static func _told_taken(army: ArmyState, count: int) -> GameEvent:
	return GameEvent.make(GameEvent.CAPTIVES_TAKEN, {"player": army.owner, "army": army.id, "count": count, "pos": army.pos.to_dict()})


# --- Rituals ---

## Why [param army] cannot cast [param ritual] here; "" when it can.
static func refusal(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef) -> String:
	if ritual.kind == RitualDef.SACRIFICE and (ritual.rises or ritual.boon or not ritual.unit.is_empty()):
		if ritual.boon and cube_of(content, state, army) == null:
			return Lang.t("Only whoever carries the Cube can do that.")
		if ritual.boon and not Offering.holy_here(content, state, army):
			return Lang.t("The army must stand at a dock or pens of yours, or in the Drowned Ruins.")
		var there: int = captives_at(content, state, army)
		return "" if there >= ritual.count else Lang.t("It takes %d captives; %d are here.") % [ritual.count, there]
	if ritual.kind == RitualDef.SACRIFICE:
		if cube_of(content, state, army) == null:
			return Lang.t("Only whoever carries the Cube can do that.")
		if ritual.count > 0 and captives_at(content, state, army) == 0:
			return Lang.t("There are no captives here.")
		return ""
	var home: SiteState = home_at(content, state, army.pos, army.owner)
	if home == null:
		return Lang.t("The army must stand at a dock or pens of yours.")
	if home.water > 0:
		return Lang.n("The water here is changed already, for %d more month.", "The water here is changed already, for %d more months.", home.water) % home.water
	return "" if captives_at(content, state, army) > 0 else Lang.t("There are no captives here who could drink it.")


## Up to [param some] of the captives [param army] can use here die, its own first. Returns how many.
static func spend_captives(content: ContentDB, state: GameState, army: ArmyState, some: int) -> int:
	var home: SiteState = home_at(content, state, army.pos, army.owner)
	var given: int = _take(army.captives, some)
	return given + (_take(home.captives, some - given) if home != null and given < some else 0)


## Offers up to [param ritual]'s number of captives to the Cube of [param army], and those who die once and for all with the first offering; or
## makes a cultist of them, or the cultist who leads the army sacrifices them for himself. Returns
## the events; [param told] gets how many.
static func offer(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef, told: Dictionary) -> Array[GameEvent]:
	var given: int = spend_captives(content, state, army, ritual.count)
	told["count"] = given + ritual.others
	var remains: GameEvent = Rites.by_chance(content, state, army, given)
	var ghouls: Array[GameEvent] = []
	if remains != null:
		ghouls.append(remains)
	if not ritual.unit.is_empty():
		Builders.raise(content, state, army.pos, army.owner, content.get_unit(ritual.unit))
		ghouls.push_front(GameEvent.make(GameEvent.CULTIST_MADE, {"player": army.owner, "army": army.id, "count": given, "unit": ritual.unit}))
		return ghouls
	if ritual.rises:
		ghouls.push_front(_rise_by(content, state, army, given))
		return ghouls
	if ritual.boon:
		var answered: Array[GameEvent] = [Offering.answer(content, state, army)]
		return answered + _feed(content, state, army, given) + ghouls
	Economy.add(state.players[army.owner], ritual.gain)
	return _feed(content, state, army, given + ritual.others) + ghouls


## The commander of [param army] sacrificed [param some] captives himself, and may become more than he was.
static func _rise_by(content: ContentDB, state: GameState, army: ArmyState, some: int) -> GameEvent:
	var unit: UnitState = army.commander()
	var cult: CultDef = of_army(content, state, army)
	unit.offered += some
	var told: Dictionary = {"player": army.owner, "army": army.id, "count": unit.offered, "unit": ""}
	if cult.paths.has(unit.def_id) and state.rng.range_int(1, 100) <= cult.paths[unit.def_id].chance(unit.offered):
		told["unit"] = cult.paths[unit.def_id].into
		unit.offered = 0
		Training.become(content, unit, content.get_unit(cult.paths[unit.def_id].into))
		unit.hp = Traits.fighting_def(content, army, unit).hp
	return GameEvent.make(GameEvent.CULTIST_RITE, told)


## The Cube of [param army] counts [param some] more sacrifices; its bearer changes when they are enough.
static func _feed(content: ContentDB, state: GameState, army: ArmyState, some: int) -> Array[GameEvent]:
	var cube: ItemState = cube_of(content, state, army)
	var cult: CultDef = of_army(content, state, army)
	cube.count += some
	var bearer: UnitState = Items.unit_in(army, cube.bearer)
	var reached: CultDef.Level = cult.levels[0]
	var now: int = -1
	for level: CultDef.Level in cult.levels:
		reached = level if level.item.is_empty() and cube.count >= level.sacrifices else reached
		if bearer != null and level.unit == bearer.def_id:
			now = cult.levels.find(level)
	if bearer == null or cult.levels.find(reached) <= now:
		return []
	return [raise_to(content, state, army, bearer, reached)]


## [param bearer] of the Cube in [param army] becomes what he is at [param level].
static func raise_to(content: ContentDB, state: GameState, army: ArmyState, bearer: UnitState, level: CultDef.Level) -> GameEvent:
	Training.become(content, bearer, content.get_unit(level.unit))
	bearer.hp = Traits.fighting_def(content, army, bearer).hp
	return GameEvent.make(GameEvent.HERALD_CHANGED, {"player": army.owner, "army": army.id, "level": of_army(content, state, army).levels.find(level) + 1,
		"unit": level.unit})


# --- The search in the ruins ---

## Whether [param unit] of [param army] reaches his next level by using [param item_id].
static func can_rise(content: ContentDB, state: GameState, army: ArmyState, unit: UnitState, item_id: String) -> bool:
	var cult: CultDef = of_army(content, state, army)
	var next: CultDef.Level = cult.after(unit.def_id) if cult != null and unit != null else null
	return next != null and next.item == item_id


## The level whose item the hero of [param player] can look for now: his next one, unless somebody of theirs has the item already. Null for none.
static func sought(content: ContentDB, state: GameState, player: PlayerState) -> CultDef.Level:
	var cult: CultDef = of(content, player)
	var army: ArmyState = bearer_army(content, state, player) if cult != null else null
	var herald: UnitState = Items.unit_in(army, cube_of(content, state, army).bearer) if army != null else null
	var next: CultDef.Level = cult.after(herald.def_id) if herald != null else null
	if next == null or next.item.is_empty():
		return null
	for other: ArmyState in state.armies_of(player.id, true):
		if other.items.any(func(item: ItemState) -> bool: return item.def_id == next.item):
			return null
	return next


## Whether there is something to search for [param level] at [param pos]: only inside, so whoever holds the place has to be beaten first.
static func ruins_at(state: GameState, pos: WorldPos, level: CultDef.Level) -> bool:
	var site: SiteState = state.site_at(pos)
	return site != null and level.seek.has(site.def_id)


## The Herald of [param player] searches the ruins where he stands, when he did nothing else all month.
static func _search(content: ContentDB, state: GameState, player: PlayerState) -> Array[GameEvent]:
	var level: CultDef.Level = sought(content, state, player)
	var army: ArmyState = bearer_army(content, state, player) if level != null else null
	if army == null or army.ap < army.max_ap(content) or not ruins_at(state, army.pos, level):
		return []
	var found: bool = state.rng.derived(["search", state.turn, army.id]).range_int(1, 100) <= level.chance
	if found:
		Items.give(content, state, army, level.item)
	return [GameEvent.make(GameEvent.RUINS_SEARCHED, {"player": player.id, "army": army.id, "item": level.item if found else "", "pos": army.pos.to_dict()})]


## The water of the dock where [param army] stands is changed for [param months] months; its captives stay there.
static func change_water(content: ContentDB, state: GameState, army: ArmyState, months: int) -> void:
	var home: SiteState = home_at(content, state, army.pos, army.owner)
	home.water = maxi(months - Offering.gift(content, army, TraitDef.QUICK_CHANGE), 1)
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
			var home: SiteState = state.site_at(army.pos) if not army.captives.is_empty() else null
			if home != null and home.owner == player.id and home.building == 0 and (cult.homes.has(home.def_id) or content.get_site(home.def_id).thralls != null):
				_unload(army, home)
		for site: SiteState in state.sites_of(player.id):
			var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
			if thralls != null and site.building == 0 and thralls.offers > 0 and site.order != CultOrderCommand.REST:
				events.append_array(_offer_at(content, state, player, cult, site, thralls))
			if thralls != null and site.building == 0 and thralls.lures > 0:
				_shine(content, state, player, cult, site, thralls, events)
			if thralls != null and site.building == 0 and thralls.dreams:
				events.append_array(_dream(content, state, player, site, loads(thralls, site)))
			if site.water > 0:
				events.append_array(_drink(content, state, player, cult, site))
		events.append_array(_search(content, state, player))
		events.append_array(_follow_the_cube(content, state, player, cult))
	return events


## The captives at [param site] drink the changed water: as many change as must until the last month.
static func _drink(content: ContentDB, state: GameState, player: PlayerState, cult: CultDef, site: SiteState) -> Array[GameEvent]:
	var some: int = _take(site.captives, ceili(Horde.count(site.captives) / float(site.water)))
	site.water -= 1
	if some <= 0:
		return []
	var turned: Dictionary[String, int] = HordeDef.draw(cult.changed, some, state.rng.derived(["water", state.turn, site.id]))
	_rise(content, state, player, site.pos, turned)
	return [GameEvent.make(GameEvent.WATER_TURNED, {"player": player.id, "site": site.id, "count": some, "left": site.water, "pos": site.pos.to_dict()})]


## Units (id -> count) come out of the water at [param pos] and guard it; a commander has an army of his own.
static func _rise(content: ContentDB, state: GameState, player: PlayerState, pos: WorldPos, turned: Dictionary[String, int]) -> void:
	for unit_id: String in turned:
		if content.get_unit(unit_id).commander:
			for _i: int in turned[unit_id]:
				Builders.raise(content, state, pos, player.id, content.get_unit(unit_id))
		elif turned[unit_id] > 0:
			var army: ArmyState = Leadership.guard_on(state, pos, player.id)
			var fresh: bool = army.is_empty()
			for _i: int in turned[unit_id]:
				army.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))
			if fresh:
				army.rest(content)
	ArmyState.moves += 1


## Takes up to [param some] captives for the pool or altar [param site]: its own first, then those of docks and pens in reach.
static func _use(content: ContentDB, state: GameState, cult: CultDef, site: SiteState, some: int) -> int:
	var used: int = _take(site.captives, some)
	for keeper: SiteState in keepers(content, state, site.owner, site.pos, cult.reach):
		if used < some:
			used += _take(keeper.captives, some - used)
	return used


## How many captives the stars ask for this month at every pool like [param thralls]: they stand the same for all the world.
static func asked(state: GameState, thralls: SiteDef.Thralls, months_ahead: int = 0) -> int:
	return state.rng.derived(["stars", state.turn + months_ahead]).range_int(thralls.asks.x, thralls.asks.y)


## Why the pool [param site] cannot get its offering now; "" when it can.
static func pool_refusal(content: ContentDB, state: GameState, site: SiteState) -> String:
	var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
	if site.recruited_turn == state.turn:
		return Lang.t("The pool had its offering this month.")
	var need: int = asked(state, thralls)
	var there: int = Horde.count(site.captives) + held_near(content, state, site)
	if there < need:
		return Lang.t("The stars ask for %d captives; %d are here and near.") % [need, there]
	return "" if Economy.can_afford(state.players[site.owner], thralls.fee) else Lang.t("Not enough resources (%s).") % Economy.describe(thralls.fee)


## The pool [param site] gets as many captives as the stars ask for. For every ten or so one lot is drawn: much or little, fine or worthless,
## but never more units than captives.
static func offer_to_pool(content: ContentDB, state: GameState, site: SiteState) -> Array[GameEvent]:
	var player: PlayerState = state.players[site.owner]
	var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
	Economy.pay(player, thralls.fee)
	site.recruited_turn = state.turn
	var given: int = _use(content, state, of(content, player), site, asked(state, thralls))
	var rng: GameRng = state.rng.derived(["pool", state.turn, site.id])
	var made: Dictionary[String, int] = {}
	var left: int = given
	var all: int = 0
	for lot: SiteDef.Lot in thralls.lots:
		all += lot.weight
	for _draw: int in ceili(given / float(thralls.per_lot)):
		var roll: int = rng.range_int(1, all)
		for lot: SiteDef.Lot in thralls.lots:
			roll -= lot.weight
			if roll > 0:
				continue
			var some: int = mini(rng.range_int(lot.count.x, lot.count.y), left)
			left -= some
			var drawn: Dictionary[String, int] = HordeDef.draw(lot.units, some, rng)
			for unit_id: String in drawn:
				made[unit_id] = (made[unit_id] if made.has(unit_id) else 0) + drawn[unit_id]
			break
	_rise(content, state, player, site.pos, made)
	return [GameEvent.make(GameEvent.POOL_SPAWNED, {"player": player.id, "site": site.id, "count": given, "units": made, "pos": site.pos.to_dict()})]


## The small Deep Ones of its holder at the loom [param site], the weakest first: soldiers only.
static func strands(content: ContentDB, state: GameState, site: SiteState) -> Array[UnitState]:
	var found: Array[UnitState] = []
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner != site.owner:
			continue
		for unit: UnitState in army.units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def.tags.has("deep_one") and def.size == 1 and not def.commander:
				found.append(unit)
	found.sort_custom(func(a: UnitState, b: UnitState) -> bool:
		var one: float = content.get_unit(a.def_id).power()
		var other: float = content.get_unit(b.def_id).power()
		return one < other or (one == other and (a.xp < b.xp or (a.xp == b.xp and a.id < b.id))))
	return found


static func weave_of(thralls: SiteDef.Thralls, unit_id: String) -> SiteDef.Weave:
	for weave: SiteDef.Weave in thralls.weaves:
		if weave.unit == unit_id:
			return weave
	return null


## Why the loom [param site] cannot make [param weave] now; "" when it can.
static func loom_refusal(content: ContentDB, state: GameState, site: SiteState, weave: SiteDef.Weave) -> String:
	if site.recruited_turn == state.turn:
		return Lang.t("The loom made something this month.")
	var there: int = strands(content, state, site).size()
	if there < weave.takes:
		return Lang.t("It takes %d small Deep Ones; %d stand here.") % [weave.takes, there]
	return "" if Economy.can_afford(state.players[site.owner], weave.cost) else Lang.t("Not enough resources (%s).") % Economy.describe(weave.cost)


## Small Deep Ones at the loom [param site], the weakest first, become one large one.
static func weave_at(content: ContentDB, state: GameState, site: SiteState, weave: SiteDef.Weave) -> Array[GameEvent]:
	Economy.pay(state.players[site.owner], weave.cost)
	site.recruited_turn = state.turn
	var gone: Dictionary[int, bool] = {}
	for unit: UnitState in strands(content, state, site).slice(0, weave.takes):
		gone[unit.id] = true
	for army: ArmyState in state.armies_at(site.pos).duplicate():
		if army.owner != site.owner:
			continue
		var stay: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return not gone.has(unit.id))
		if stay.size() == army.units.size():
			continue
		army.units = stay
		Items.drop_from_dead(army)
		if army.is_empty():
			state.remove_army(army.id)
	_rise(content, state, state.players[site.owner], site.pos, {weave.unit: 1})
	return [GameEvent.make(GameEvent.FLESH_WOVEN, {"player": site.owner, "site": site.id, "count": weave.takes, "unit": weave.unit, "pos": site.pos.to_dict()})]


## The battle layout of a reef that guards [param pos] beneath the sea against [param attackers]; "" for none.
static func reef_layout(content: ContentDB, state: GameState, pos: WorldPos, attackers: Array[ArmyState]) -> String:
	if content.reefs.is_empty() or state.worlds[pos.world].above < 0:
		return ""
	for site: SiteState in state.sites_of_kinds(content.reefs):
		var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
		if site.owner < 0 or site.building > 0 or site.pos.world != pos.world or _gap(state, site.pos, pos) > thralls.guards \
				or attackers.any(func(army: ArmyState) -> bool: return army.owner == site.owner):
			continue
		var there: SiteState = state.site_at(pos)
		if (there != null and there.owner == site.owner) or state.armies_at(pos).any(func(army: ArmyState) -> bool: return army.owner == site.owner):
			return thralls.layout
	return ""


## Whether a gate of [param player] keeps the weight of the deep sea off at [param pos].
static func gated(content: ContentDB, state: GameState, player: int, pos: WorldPos) -> bool:
	return state.sites_of_kinds(content.deep_gates).any(func(site: SiteState) -> bool:
		return site.owner == player and site.building == 0 and site.pos.world == pos.world and _gap(state, site.pos, pos) <= content.get_site(site.def_id).thralls.guards)


## Whether [param army] follows a false light and cannot sail on.
static func follows_light(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	return state.sites_of_kinds(content.false_lights).any(func(site: SiteState) -> bool:
		return site.owner >= 0 and site.owner != army.owner and site.lured.has(army.id) and site.lured[army.id] > 0 and of(content, state.players[site.owner]) != null \
			and _in_light(content, state, site, army))


static func _in_light(content: ContentDB, state: GameState, site: SiteState, army: ArmyState) -> bool:
	return army.pos.world == site.pos.world and _gap(state, army.pos, site.pos) <= content.get_site(site.def_id).thralls.lures \
		and Ships.places(content, army) > 0 and Ships.on_water(content, state, army.pos)


## A new month: fleets that follow a light stay where they are. Run after the armies have rested.
static func hold_ships(content: ContentDB, state: GameState) -> void:
	for site: SiteState in state.sites_of_kinds(content.false_lights):
		for fleet: int in site.lured:
			var army: ArmyState = state.get_army(fleet)
			if army != null and follows_light(content, state, army):
				army.spend_all()


## A month of the false light [param site]: who follows it may wake or is wrecked in the end, and enemy fleets that came near follow it now.
static func _shine(content: ContentDB, state: GameState, player: PlayerState, cult: CultDef, site: SiteState, thralls: SiteDef.Thralls, events: Array[GameEvent]) -> void:
	for fleet: int in site.lured.keys():
		var army: ArmyState = state.get_army(fleet)
		if army == null or not _in_light(content, state, site, army):
			site.lured.erase(fleet)
			continue
		if site.lured[fleet] < 0:
			continue
		var told: Dictionary = {"player": player.id, "owner": army.owner, "army": fleet, "pos": army.pos.to_dict()}
		if state.rng.range_int(1, 100) <= thralls.wakes:
			site.lured[fleet] = -1
			events.append(GameEvent.make(GameEvent.FLEET_WOKE, told))
		elif site.lured[fleet] >= thralls.months:
			site.lured.erase(fleet)
			told["count"] = _wreck(content, state, cult, site, army, events)
			events.append(GameEvent.make(GameEvent.FLEET_WRECKED, told))
		else:
			site.lured[fleet] += 1
	var near: Rect2i = Rect2i(site.pos.cell - Vector2i.ONE * thralls.lures, Vector2i.ONE * (thralls.lures * 2 + 1))
	for army: ArmyState in state.armies_within(site.pos.world, near):
		if army.owner != player.id and not site.lured.has(army.id) and _in_light(content, state, site, army) \
				and (army.owner < 0 or Relations.can_attack(content, state, player.id, army.owner)):
			site.lured[army.id] = 1
			events.append(GameEvent.make(GameEvent.FLEET_LURED, {"player": player.id, "owner": army.owner, "army": army.id, "pos": army.pos.to_dict()}))


## The ships of [param army] break on the rocks below the light [param site]. Its crew and the captives on board are brought to the nearest dock or pens.
## Returns how many.
static func _wreck(content: ContentDB, state: GameState, cult: CultDef, site: SiteState, army: ArmyState, events: Array[GameEvent]) -> int:
	var home: SiteState = site
	var best: int = 100000
	for other: SiteState in state.sites_of(site.owner):
		if cult.homes.has(other.def_id) and other.building == 0 and _gap(state, site.pos, other.pos) < best:
			best = _gap(state, site.pos, other.pos)
			home = other
	var count: int = Horde.count(army.captives)
	_unload(army, home)
	for unit: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit.def_id)
		if def.carries > 0:
			events.append(Ships.sink(content, state, army.owner, army.pos, unit.def_id))
			continue
		var race: String = Population.race_of(content, def)
		if not race.is_empty():
			home.captives[race] = (home.captives[race] if home.captives.has(race) else 0) + 1
			count += 1
	state.remove_army(army.id)
	return count


## A dream shows the land this far around the place dreamt of.
const DREAM_SIGHT: int = 5


## A month in the cradle [param site]: [param some] times somebody dreams of a place of others that [param player] does not know yet, on this
## world or beneath or above its sea.
static func _dream(content: ContentDB, state: GameState, player: PlayerState, site: SiteState, some: int) -> Array[GameEvent]:
	if some <= 0 or not Sight.fogged(state, player.id):
		return []
	var unknown: Array[SiteState] = []
	for site_id: int in state.site_ids_sorted():
		var other: SiteState = state.sites[site_id]
		if _gap(state, site.pos, other.pos) < 100000 and not content.get_site(other.def_id).buried and not Sight.explored(state, player.id, other.pos):
			unknown.append(other)
	var rng: GameRng = state.rng.derived(["dream", state.turn, site.id])
	var events: Array[GameEvent] = []
	for _load: int in mini(some, unknown.size()):
		var seen: SiteState = unknown.pop_at(rng.range_int(0, unknown.size() - 1))
		Sight.reveal(state, player, seen.pos, DREAM_SIGHT)
		events.append(GameEvent.make(GameEvent.DREAMT, {"player": player.id, "site": seen.id, "pos": seen.pos.to_dict()}))
	return events


## Whether [param player] knows what the stars will ask for next month.
static func reads_stars(content: ContentDB, state: GameState, player: int) -> bool:
	return state.sites_of(player).any(func(site: SiteState) -> bool:
		var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
		return thralls != null and thralls.dreams and site.building == 0 and loads(thralls, site) > 0)


## A new month: what the stars ask of the pools of each player who can give it. Returns the events.
static func stars_moved(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if player.eliminated or of(content, player) == null:
			continue
		for site: SiteState in state.sites_of(player.id):
			var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
			if thralls != null and thralls.is_pool() and site.building == 0 and pool_refusal(content, state, site).is_empty():
				events.append(GameEvent.make(GameEvent.STARS_ASK, {"player": player.id, "count": asked(state, thralls), "pos": site.pos.to_dict()}))
				break
	return events


## The army of [param player] that carries the Cube, or null while it is gone.
static func bearer_army(content: ContentDB, state: GameState, player: PlayerState) -> ArmyState:
	for army: ArmyState in state.armies_of(player.id, true):
		if cube_of(content, state, army) != null:
			return army
	return null


## A month of the altar [param site]: nobody dies while the Cube is gone.
static func _offer_at(content: ContentDB, state: GameState, player: PlayerState, cult: CultDef, site: SiteState, thralls: SiteDef.Thralls) -> Array[GameEvent]:
	var army: ArmyState = bearer_army(content, state, player)
	var some: int = _use(content, state, cult, site, thralls.offers) if army != null else 0
	if some == 0:
		return []
	for resource_id: String in thralls.gain:
		Economy.add(player, {resource_id: floori(thralls.gain[resource_id] * some / float(thralls.offers))})
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.ALTAR_FED, {"player": player.id, "site": site.id, "count": some, "pos": site.pos.to_dict()})]
	events.append_array(_feed(content, state, army, some))
	return events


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


## Whether [param unit_id] is what commoners fight as when they take up arms ([member CultDef.Secrets.commoner]).
static func is_commoner(content: ContentDB, unit_id: String) -> bool:
	return content.factions.values().any(func(faction: FactionDef) -> bool: return faction.cult != null and faction.cult.secrets != null and faction.cult.secrets.commoner == unit_id)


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
