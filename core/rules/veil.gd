class_name Veil
extends RefCounted
## What hides on the map where everybody could see it: the veiled, and docks a ritual has hidden.
##
## - The Herald and his cultists are veiled by nature ([constant TraitDef.VEILED]). An army of the veiled alone is seen by nobody but its player, not
##   even from the next tile. A ritual gives the veil to the Deep Ones of an army for some months, so that it hides as a whole. Captives cannot be hidden.
## - True Sight ([constant TraitDef.TRUE_SIGHT]) sees the veiled as far as the army of whoever has it sees.
## - Whoever walks into the veiled stops before them and sees them until the month ends. A battle takes the veil of the ritual away for good, and shows
##   those who are veiled by nature until the end of the next month ([method lift]).
## - The veiled Herald in a region of people where nothing openly belongs to his cult gains a little control of all of it, and changes its people
##   ([method whispers]). To others this control has no name ([member RegionMap.Region.masked]): the ruler of the region feels somebody from some
##   control on, and does not learn whom ([method month_passed]).
## - A hidden dock ([member SiteState.cloaked]) is seen by nobody else until an army of others comes within one tile of it ([method found_from]).

## A hidden dock is discovered from this many tiles away.
const NEAR: int = 1


# --- Veiled armies ---

## Whether [param army] is veiled now, for all but its player.
static func hides(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	return army.owner >= 0 and army.bared < state.turn and not army.is_empty() and army.captives.is_empty() and _all_veiled(content, army, _lent(content, army))


## Whether everyone in [param army] is veiled by nature or would be by [param shared], a trait of the whole army.
static func _all_veiled(content: ContentDB, army: ArmyState, shared: TraitDef) -> bool:
	if army.asleep():
		return army.squads().all(func(squad: ArmyState.Squad) -> bool: return _is_veiled(content.get_unit(squad.def_id), shared))
	var last: String = ""
	for unit: UnitState in army.units:
		if unit.def_id == last:
			continue
		if not _is_veiled(content.get_unit(unit.def_id), shared):
			return false
		last = unit.def_id
	return true


static func _is_veiled(def: UnitDef, shared: TraitDef) -> bool:
	return def != null and (def.has_rule(TraitDef.VEILED) or (shared != null and shared.suits(def)))


## The trait that veils [param army] as a whole; null for none.
static func _lent(content: ContentDB, army: ArmyState) -> TraitDef:
	for trait_id: String in army.traits:
		var def: TraitDef = content.get_trait(trait_id)
		if def != null and def.rules.has(TraitDef.VEILED):
			return def
	return null


## Why [param army] cannot be veiled by [param given]; "" when it can.
static func refusal(content: ContentDB, army: ArmyState, given: TraitDef) -> String:
	if not army.captives.is_empty():
		return Lang.t("Captives cannot be hidden.")
	return "" if _all_veiled(content, army, given) else Lang.t("Everyone in the army has to be a Deep One or a cultist.")


## [param army] fought: it is seen now.
static func lift(content: ContentDB, state: GameState, army: ArmyState) -> void:
	var lent: TraitDef = _lent(content, army)
	if army.owner < 0 or army.is_empty() or not _all_veiled(content, army, lent):
		if lent != null:
			Traits.remove(content, army, lent.id)
		return
	army.bared = state.turn + 1
	if lent != null:
		Traits.remove(content, army, lent.id)


## Whether player [param viewer] sees [param army] although it is veiled.
static func seen_through(content: ContentDB, state: GameState, viewer: int, army: ArmyState) -> bool:
	return viewer >= 0 and state.armies_of(viewer, true).any(func(looker: ArmyState) -> bool: return pierces(content, state, looker, army))


## Whether somebody in [param looker] has True Sight and [param army] is near enough for it.
static func pierces(content: ContentDB, state: GameState, looker: ArmyState, army: ArmyState) -> bool:
	return looker.pos.world == army.pos.world and Sight.reaches(Depths.sight_of(content, state, looker), army.pos.cell - looker.pos.cell) and _has_true_sight(content, looker)


static func _has_true_sight(content: ContentDB, army: ArmyState) -> bool:
	for item: ItemState in army.items:
		var def: ItemDef = content.get_item(item.def_id) if item.bearer != ItemState.BAGGAGE else null
		if def != null and _any_sees(content, def.traits):
			return true
	if _any_sees(content, PackedStringArray(army.traits.keys())):
		return true
	if army.asleep():
		return army.squads().any(func(squad: ArmyState.Squad) -> bool: return content.get_unit(squad.def_id).has_rule(TraitDef.TRUE_SIGHT))
	return army.units.any(func(unit: UnitState) -> bool:
		return content.get_unit(unit.def_id).has_rule(TraitDef.TRUE_SIGHT) or (not unit.traits.is_empty() and Traits.unit_has(content, unit, TraitDef.TRUE_SIGHT)))


static func _any_sees(content: ContentDB, trait_ids: PackedStringArray) -> bool:
	for trait_id: String in trait_ids:
		var def: TraitDef = content.get_trait(trait_id)
		if def != null and def.rules.has(TraitDef.TRUE_SIGHT):
			return true
	return false


# --- The Herald at work ---

## How much control of its whole region [param army] gains because the veiled Herald leads it; 0 for all others, and where people know his cult.
static func whispers(content: ContentDB, state: GameState, army: ArmyState) -> int:
	var cult: CultDef = Cult.of_army(content, state, army)
	if cult == null or cult.secrets == null or army.leaderless() or not cult.is_hero(army.commander().def_id) or not hides(content, state, army):
		return 0
	var map: RegionMap = Population.on(state, army.pos.world)
	var region: int = map.region_at(army.pos.cell) if map != null else -1
	if map == null or map.list[region].ocean or _is_known(content, state, army.owner, army.pos.world, region):
		return 0
	return cult.secrets.veil_control


## Whether something in region [param region] openly belongs to [param player].
static func _is_known(content: ContentDB, state: GameState, player: int, world: int, region: int) -> bool:
	return RegionControl.sites_in(content, state, world, region).any(func(site: SiteState) -> bool: return site.owner == player and not site.cloaked)


## Whether player [param viewer] sees the control [param player] has of [param region] without knowing whose it is.
static func masked(state: GameState, viewer: int, world: int, region: int, player: int) -> bool:
	return viewer != player and state.worlds[world].regions.list[region].masked.has(player)


## Whether player [param viewer] notices it at all.
static func unfelt(content: ContentDB, state: GameState, viewer: int, world: int, region: int, player: int) -> bool:
	return masked(state, viewer, world, region, player) \
		and RegionControl.control_of(content, state, player, world, region) < Infiltration.rules_of(content, state, player).unknown_from


## When everyone's control has moved: whose has no name for others, and which rulers feel it for the first time. And hidden docks others have come near to.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if SiteState.any_cloaked:
		for site_id: int in state.site_ids_sorted():
			_look_around(state, state.sites[site_id], events)
	mask(content, state, events)
	return events


static func mask(content: ContentDB, state: GameState, events: Array[GameEvent]) -> void:
	for player: PlayerState in state.players:
		var rules: CultDef.Secrets = Infiltration.rules_of(content, state, player.id)
		if rules == null:
			continue
		# Where they are seen, and where they hide.
		var open: Dictionary[Vector2i, bool] = {}
		var secret: Dictionary[Vector2i, bool] = {}
		for army: ArmyState in state.armies_of(player.id, true):
			if RegionControl.on(state, army.pos.world) != null:
				var here: Vector2i = Vector2i(army.pos.world, state.worlds[army.pos.world].regions.region_at(army.pos.cell))
				(secret if hides(content, state, army) else open)[here] = true
		for site: SiteState in state.sites_of(player.id):
			if RegionControl.on(state, site.pos.world) != null and not site.hidden:
				(secret if site.cloaked else open)[Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell))] = true
		for world: int in state.worlds.size():
			var map: RegionMap = Population.on(state, world)
			for index: int in map.list.size() if map != null else 0:
				var region: RegionMap.Region = map.list[index]
				var place: Vector2i = Vector2i(world, index)
				if not region.masked.has(player.id) and not secret.has(place):
					continue
				var control: int = RegionControl.control_of(content, state, player.id, world, index)
				if player.eliminated or open.has(place) or control >= content.regions.people_obey or not map.is_present(player.id, index):
					region.masked.erase(player.id)
					continue
				if not region.masked.has(player.id):
					region.masked[player.id] = 0
				var lord: int = Changing.lord_of(content, state, player.id, place)
				if control >= rules.unknown_from and region.masked[player.id] == 0 and lord >= 0:
					region.masked[player.id] = 1
					events.append(GameEvent.make(GameEvent.STRANGER_FELT, {"player": player.id, "by": lord, "world": world, "region": index,
						"pos": WorldPos.at(world, region.centre).to_dict()}))


# --- Hidden docks ---

## Why the dock where [param army] stands cannot be hidden; "" when it can.
static func dock_refusal(state: GameState, army: ArmyState) -> String:
	var site: SiteState = state.site_at(army.pos)
	if site.cloaked or site.hidden:
		return Lang.t("It is hidden already.")
	if site.building > 0:
		return Lang.t("It cannot be used as it is.")
	return Lang.t("Somebody else is too near.") if _finder(state, site) >= 0 else ""


## The first player with an army near enough to [param site] to find it, -1 for none. Independents tell nobody.
static func _finder(state: GameState, site: SiteState) -> int:
	for army: ArmyState in state.armies_within(site.pos.world, Rect2i(site.pos.cell - Vector2i.ONE * NEAR, Vector2i.ONE * (NEAR * 2 + 1))):
		if army.owner >= 0 and army.owner != site.owner:
			return army.owner
	return -1


static func _look_around(state: GameState, site: SiteState, events: Array[GameEvent]) -> void:
	var finder: int = _finder(state, site) if site.cloaked else -1
	if finder >= 0:
		events.append(_show(site, finder))


static func _show(site: SiteState, finder: int) -> GameEvent:
	site.cloaked = false
	return GameEvent.make(GameEvent.DOCK_FOUND, {"player": site.owner, "by": finder, "site": site.id, "pos": site.pos.to_dict()})


## An army of [param player] has come to [param pos]: the hidden docks of others beside it are discovered. Returns an event for each.
static func found_from(state: GameState, player: int, pos: WorldPos) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not SiteState.any_cloaked or player < 0:
		return events
	for site: SiteState in state.sites_within(pos.world, Rect2i(pos.cell - Vector2i.ONE * NEAR, Vector2i.ONE * (NEAR * 2 + 1))):
		if site.cloaked and site.owner != player:
			events.append(_show(site, player))
	return events
