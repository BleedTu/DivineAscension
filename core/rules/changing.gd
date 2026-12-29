class_name Changing
extends RefCounted
## The people a cult changes in secret: the corrupted part of the free people of a region ([member RegionMap.Region.corruption], [Infiltration]). They
## live and work as before, and only their cult sees how many they are. It gives them orders, region by region:
##
## - Hide, as long as nothing else is said.
## - Come ([member RegionMap.Region.comes]): each month some slip away to the nearest dock or pens of the cult, and are Deep Ones when they get there.
## - Rise ([method rise]): when a commander of the cult stands in the region. A part of them become Deep Ones at once and fight for it, and the
##   others go back to their lives: the region has to be corrupted anew.
## - Sabotage ([method sabotage]): some of them die, and a watchtower or dock of others in the region cannot be used until it is repaired.
##
## Each month the ruler of the region may discover them, the likelier the more they are, when they slip away, and after a sabotage. Then the ruler
## knows how many they are ([member RegionMap.Region.known]), and can drive them out, to their cult, or have them killed, which the others do not forgive
## soon ([method purge]). Those who join later are not known.


## How many of the free people of [param region] are changing for [param player]; [param part] in tenths of a percent, below 0: their whole corruption.
static func count(region: RegionMap.Region, player: int, part: int = -1) -> int:
	var share: int = part if part >= 0 else (region.corruption[player] if region.corruption.has(player) else 0)
	return floori(region.free_people() * share / float(Infiltration.ALL))


static func region_of(state: GameState, place: Vector2i) -> RegionMap.Region:
	var map: RegionMap = Population.on(state, place.x) if place.x >= 0 and place.x < state.worlds.size() else null
	return map.list[place.y] if map != null and place.y >= 0 and place.y < map.list.size() else null


## Whom the people of region [param place] obey, if that is somebody else than [param player]; [constant GameState.NOBODY] for nobody.
static func lord_of(content: ContentDB, state: GameState, player: int, place: Vector2i) -> int:
	var lord: int = Population.commander_of(content, state, place.x, place.y)
	return lord if lord != player else GameState.NOBODY


## The dock or pens of [param player] nearest to region [param place], in its world or the one above or beneath it; null for none.
static func haven(content: ContentDB, state: GameState, player: int, place: Vector2i) -> SiteState:
	var cult: CultDef = Cult.of(content, state.players[player])
	var middle: WorldPos = WorldPos.at(place.x, region_of(state, place).centre)
	var best: SiteState = null
	for site: SiteState in state.sites_of(player):
		if cult != null and cult.homes.has(site.def_id) and site.building == 0 and Cult._gap(state, middle, site.pos) < (Cult._gap(state, middle, best.pos) if best != null else 100000):
			best = site
	return best


## The commander of [param player] in region [param place] whom they would follow; null for none.
static func caller(content: ContentDB, state: GameState, player: int, place: Vector2i) -> ArmyState:
	for army: ArmyState in state.armies_of(player):
		if army.pos.world == place.x and not army.leaderless() and not Builders.leads(content, army) and state.worlds[place.x].regions.region_at(army.pos.cell) == place.y:
			return army
	return null


## The sites of others in region [param place] that they could wreck.
static func targets(content: ContentDB, state: GameState, player: int, place: Vector2i) -> Array[SiteState]:
	var rules: CultDef.Secrets = Infiltration.rules_of(content, state, player)
	return RegionControl.sites_in(content, state, place.x, place.y).filter(func(site: SiteState) -> bool:
		return rules.wrecks.has(site.def_id) and site.owner >= 0 and site.owner != player and not site.unseen_by(player))


# --- What they can be told ---

## Why the changing of region [param place] cannot rise for [param player]; "" when they can.
static func rise_refusal(content: ContentDB, state: GameState, player: int, place: Vector2i) -> String:
	var rules: CultDef.Secrets = Infiltration.rules_of(content, state, player)
	var region: RegionMap.Region = region_of(state, place)
	var now: int = region.corruption[player] if region.corruption.has(player) else 0
	if now < rules.rises_region * 10:
		return Lang.t("The region is not ready: %d%% of it is corrupted, it takes %d%%.") % [floori(now / 10.0), rules.rises_region]
	if caller(content, state, player, place) == null:
		return Lang.t("A commander of yours has to stand in this region.")
	var lord: int = lord_of(content, state, player, place)
	return "" if lord < 0 or Relations.can_attack(content, state, player, lord) else Lang.t("You are at peace with its ruler.")


## How many Deep Ones would rise in region [param place].
static func risers(content: ContentDB, state: GameState, player: int, place: Vector2i) -> int:
	return floori(count(region_of(state, place), player) * Infiltration.rules_of(content, state, player).fights / 100.0)


## They rise, and are with the commander of [param player] at once.
static func rise(content: ContentDB, state: GameState, player: int, place: Vector2i) -> Array[GameEvent]:
	var region: RegionMap.Region = region_of(state, place)
	var army: ArmyState = caller(content, state, player, place)
	var lord: int = lord_of(content, state, player, place)
	var some: int = take_out(region, risers(content, state, player, place))
	forget(region, player)
	Cult._rise(content, state, state.players[player], army.pos, HordeDef.draw(Cult.of(content, state.players[player]).changed, some, state.rng.derived(["changing", state.turn, place.x, place.y, player])))
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.CHANGING_ROSE, _told(player, lord, place, some, army.pos))]
	if lord >= 0:
		_anger(content, state, player, lord, events)
	return events


## Why those of region [param place] cannot wreck [param site] for [param player]; "" when they can.
static func sabotage_refusal(content: ContentDB, state: GameState, player: int, place: Vector2i, site: SiteState) -> String:
	var rules: CultDef.Secrets = Infiltration.rules_of(content, state, player)
	var region: RegionMap.Region = region_of(state, place)
	if site == null or not targets(content, state, player, place).has(site):
		return Lang.t("There is nothing they could wreck.")
	if region.struck.has(player) and region.struck[player] == state.turn:
		return Lang.t("They have done something this month.")
	if site.building > 0:
		return Lang.t("It cannot be used as it is.")
	var there: int = count(region, player)
	if there < rules.wreck_costs:
		return Lang.t("It takes %d of them; %d are changing.") % [rules.wreck_costs, there]
	return "" if Relations.can_attack(content, state, player, site.owner) else Lang.t("You are at peace with its ruler.")


static func sabotage(content: ContentDB, state: GameState, player: int, place: Vector2i, site: SiteState) -> Array[GameEvent]:
	var rules: CultDef.Secrets = Infiltration.rules_of(content, state, player)
	var region: RegionMap.Region = region_of(state, place)
	_lose(region, player, rules.wreck_costs)
	region.struck[player] = state.turn
	site.building = rules.wreck_months
	var told: Dictionary = _told(player, site.owner, place, rules.wreck_costs, site.pos)
	told["site"] = site.id
	return [GameEvent.make(GameEvent.SITE_SABOTAGED, told)]


# --- Month by month ---

static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if Infiltration.rules_of(content, state, player.id) == null or player.eliminated:
			continue
		for world: int in state.worlds.size():
			var map: RegionMap = Population.on(state, world)
			for index: int in map.list.size() if map != null else 0:
				var region: RegionMap.Region = map.list[index]
				var place: Vector2i = Vector2i(world, index)
				if not region.corruption.has(player.id):
					forget(region, player.id)
					continue
				if region.known.has(player.id):
					region.known[player.id] = mini(region.known[player.id], region.corruption[player.id])
				if region.comes.has(player.id):
					_come(content, state, player, place, events)
				if region.corruption.has(player.id):
					_look(content, state, player.id, place, events)
	return events


## Some of them slip away and are Deep Ones when they reach the cult.
static func _come(content: ContentDB, state: GameState, player: PlayerState, place: Vector2i, events: Array[GameEvent]) -> void:
	var region: RegionMap.Region = region_of(state, place)
	var there: int = count(region, player.id)
	var home: SiteState = haven(content, state, player.id, place)
	if there <= 0 or home == null:
		return
	var some: int = _lose(region, player.id, ceili(there * Infiltration.rules_of(content, state, player.id).comes / 100.0))
	_arrive(content, state, player, home, some, place)
	events.append(GameEvent.make(GameEvent.CHANGING_CAME, _told(player.id, GameState.NOBODY, place, some, home.pos)))


static func _arrive(content: ContentDB, state: GameState, player: PlayerState, home: SiteState, some: int, place: Vector2i) -> void:
	Cult._rise(content, state, player, home.pos, HordeDef.draw(Cult.of(content, player).changed, some, state.rng.derived(["coming", state.turn, place.x, place.y, player.id])))


## How likely the ruler of region [param place] discovers the changing of [param player] this month, in percent.
static func risk(content: ContentDB, state: GameState, player: int, place: Vector2i) -> int:
	var rules: CultDef.Secrets = Infiltration.rules_of(content, state, player)
	var region: RegionMap.Region = region_of(state, place)
	if lord_of(content, state, player, place) < 0 or count(region, player) <= 0:
		return 0
	var percent: int = floori(region.corruption[player] * rules.seen / 1000.0)
	percent += rules.seen_coming if region.comes.has(player) else 0
	return mini(percent + (rules.seen_wreck if region.struck.has(player) and region.struck[player] == state.turn else 0), 100)


static func _look(content: ContentDB, state: GameState, player: int, place: Vector2i, events: Array[GameEvent]) -> void:
	var region: RegionMap.Region = region_of(state, place)
	var rng: GameRng = state.rng.derived(["found", state.turn, place.x, place.y, player])
	if rng.range_int(1, 100) > risk(content, state, player, place):
		return
	var lord: int = lord_of(content, state, player, place)
	region.known[player] = region.corruption[player]
	events.append(GameEvent.make(GameEvent.CHANGING_FOUND, _told(player, lord, place, count(region, player), WorldPos.at(place.x, region.centre))))
	_anger(content, state, player, lord, events)
	if state.players[lord].npc or state.players[lord].is_ai:
		events.append_array(purge(content, state, lord, player, place, rng.range_int(0, 1) == 0))


# --- What a ruler can do ---

## How many of the changing of [param player] in region [param place] its ruler knows.
static func known_count(state: GameState, player: int, place: Vector2i) -> int:
	var region: RegionMap.Region = region_of(state, place)
	return count(region, player, mini(region.known[player], region.corruption[player])) if region.known.has(player) and region.corruption.has(player) else 0


## [param lord] has those of [param player]'s changing killed whom they know in region [param place], or ([param out]) drives them out: then they go to their cult.
static func purge(content: ContentDB, state: GameState, lord: int, player: int, place: Vector2i, out: bool) -> Array[GameEvent]:
	var region: RegionMap.Region = region_of(state, place)
	var some: int = _lose(region, player, known_count(state, player, place))
	region.known.erase(player)
	var home: SiteState = haven(content, state, player, place) if out else null
	if home != null:
		_arrive(content, state, state.players[player], home, some, place)
	if not out:
		for class_id: String in region.moods:
			Classes.strike(region.moods[class_id], Classes.PURGED, Infiltration.rules_of(content, state, player).purge_blow)
	var told: Dictionary = _told(player, lord, place, some, WorldPos.at(place.x, region.centre))
	told["out"] = out
	return [GameEvent.make(GameEvent.CHANGING_PURGED, told)]


# --- Counting ---

## [param some] of the changing of [param player] are gone from [param region], and with them their part of its corruption. Returns how many.
static func _lose(region: RegionMap.Region, player: int, some: int) -> int:
	var there: int = count(region, player)
	var gone: int = take_out(region, mini(some, there))
	var left: int = region.free_people()
	var now: int = floori((there - gone) * Infiltration.ALL / float(left)) if left > 0 else 0
	if now > 0:
		region.corruption[player] = now
	else:
		forget(region, player)
	return gone


## Nobody is changing for [param player] in [param region] any more, and nothing is known of it.
static func forget(region: RegionMap.Region, player: int) -> void:
	for told: Dictionary[int, int] in [region.corruption, region.known, region.comes, region.struck]:
		told.erase(player)


## [param some] free people leave [param region], the largest people first. Returns how many there were.
static func take_out(region: RegionMap.Region, some: int) -> int:
	var gone: int = 0
	while gone < some and region.free_people() > 0:
		var race: String = Hunger._most(region)
		var part: int = mini(some - gone, region.free[race])
		region.free[race] -= part
		gone += part
	return gone


static func _anger(content: ContentDB, state: GameState, player: int, lord: int, events: Array[GameEvent]) -> void:
	var turned: GameEvent = Relations.hostile_act(content, state, player, lord, content.relation_site_taken)
	if turned != null:
		events.append(turned)


static func _told(player: int, lord: int, place: Vector2i, some: int, at: WorldPos) -> Dictionary:
	return {"player": player, "by": lord, "world": place.x, "region": place.y, "count": some, "pos": at.to_dict()}
