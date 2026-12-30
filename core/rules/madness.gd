class_name Madness
extends RefCounted
## What the deep does to minds: every unit gathers hidden points of madness ([member UnitState.madness]) near the gods of the Void and their
## creatures, and each [constant STEP] of them raise its madness by one level, a trait it holds ([constant TRAITS], data/traits.json).
## Numbers: data/rules.json "madness".
##
## - Sources: a month in the Drowned Ruins or the Abyss, or beside certain sites (only the worst counts), battles against Deep Ones, and spells of the Void.
## - The first two levels fade in months away from all that. From the third on it stays until a ritual that heals every wound treats it.
## - Haunted units heal at half speed ([method Economy.heal_units]); Unhinged ones may strike a friend in battle ([Battle]); Broken soldiers
##   may walk off when the month ends, toward the Ruins. A Lost one becomes a Deep One and leaves to join the ancient ones; a commander counts
##   as dead then, but never walks off before.
## - Who commands the corrupted ([constant TraitDef.COMMANDS_CORRUPTED], a unit in the army or what it wears) loses nobody: the mad strike
##   only enemies and stay, and the Lost serve on as Deep Ones, without any ritual.
## - **Enemies whom a battle against such an army drives mad join it.** Who is Lost by a spell of the Void becomes a Deep One in the middle of the battle and
##   fights on for that army ([method Battle._turn_deep]), independents too; who is Lost by the horror of it goes over when the month ends.
## - Immune are those at home in the sea ([constant TraitDef.MARINE]), those who cannot go mad ([constant TraitDef.UNSHAKEN]: the Deep Ones,
##   the undead, things) and the mindless. Independents do not count.

const STEP: int = 25
const LOST: int = 5
## The trait of each level from the first to the fourth.
const TRAITS: PackedStringArray = ["uneasy", "haunted", "unhinged", "broken"]
## From this level on it does not fade.
const STAYS_FROM: int = 3
## The band of those who walked off, in data/bands.json.
const WANDERERS: String = "lost_minds"


static func level_of(unit: UnitState) -> int:
	return clampi(floori(unit.madness / float(STEP)), 0, LOST)


static func is_lost(points: int) -> bool:
	return points >= LOST * STEP


static func immune(def: UnitDef) -> bool:
	return def.has_rule(TraitDef.MARINE) or def.has_rule(TraitDef.UNSHAKEN) or def.has_rule(TraitDef.COMMANDS_CORRUPTED) or def.tags.has("mindless")


## Whether somebody in [param army] commands the corrupted.
static func commanded(content: ContentDB, army: ArmyState) -> bool:
	return army.units.any(func(unit: UnitState) -> bool:
		var def: UnitDef = Traits.fighting_def(content, army, unit)
		return def != null and def.has_rule(TraitDef.COMMANDS_CORRUPTED))


## What a month at [param pos] does to a mind.
static func source_at(content: ContentDB, state: GameState, pos: WorldPos) -> int:
	var worst: int = 0
	var biome: SeaDef.Biome = Depths.biome_at(content, state, pos)
	if biome != null and content.madness_biomes.has(biome.id):
		worst = content.madness_biomes[biome.id]
	if not content.madness_sites.is_empty() and state.worlds[pos.world].above >= 0:
		for site: SiteState in state.sites_within(pos.world, Rect2i(pos.cell - Vector2i.ONE, Vector2i(3, 3))):
			if content.madness_sites.has(site.def_id):
				worst = maxi(worst, content.madness_sites[site.def_id])
	return worst


## The month of every player's armies; [param fought]: this month's events, for the battles among them. Returns the news.
static func month_passed(content: ContentDB, state: GameState, fought: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var horrors: Dictionary[int, int] = _battles(content, fought)
	var masters: Dictionary[int, int] = _masters(content, state, fought) if not horrors.is_empty() else ({} as Dictionary[int, int])
	# Kinds of units whom nothing here can harm.
	var safe: Dictionary[String, bool] = {}
	for army: ArmyState in state.owned_armies():
		if army.asleep() and army.items.is_empty() and army.traits.is_empty():
			for squad: ArmyState.Squad in army.squads():
				if not safe.has(squad.def_id):
					safe[squad.def_id] = content.get_unit(squad.def_id) == null or immune(content.get_unit(squad.def_id))
			if army.squads().all(func(squad: ArmyState.Squad) -> bool: return safe[squad.def_id]):
				continue
		var here: int = source_at(content, state, army.pos)
		var touched: bool = here > 0
		for unit: UnitState in army.units:
			touched = touched or unit.madness > 0 or horrors.has(unit.id)
		if touched:
			_army_month(content, state, army, here, horrors, masters, events)
	return events


## Unit id -> the army that commands the corrupted (id) it fought against this month, where that one still stands.
static func _masters(content: ContentDB, state: GameState, fought: Array[GameEvent]) -> Dictionary[int, int]:
	var found: Dictionary[int, int] = {}
	for event: GameEvent in fought:
		if event.type != GameEvent.BATTLE:
			continue
		var units: Array[Dictionary] = DictRead.get_dict_array(event.data, "units")
		var master: Array[int] = [-1, -1]
		var looked: Dictionary[int, bool] = {}
		for unit: Dictionary in units:
			var army_id: int = DictRead.get_int(unit, "army", -1)
			if looked.has(army_id):
				continue
			looked[army_id] = true
			var army: ArmyState = state.get_army(army_id)
			if army != null and army.owner >= 0 and commanded(content, army):
				master[clampi(DictRead.get_int(unit, "side"), 0, 1)] = army_id
		for unit: Dictionary in units:
			var other: int = master[1 - clampi(DictRead.get_int(unit, "side"), 0, 1)]
			if other >= 0:
				found[DictRead.get_int(unit, "uid")] = other
	return found


## Unit id -> the points it gets from battles against those who drive others mad.
static func _battles(content: ContentDB, fought: Array[GameEvent]) -> Dictionary[int, int]:
	var found: Dictionary[int, int] = {}
	for event: GameEvent in fought:
		if event.type != GameEvent.BATTLE or content.madness_battle <= 0:
			continue
		var units: Array[Dictionary] = DictRead.get_dict_array(event.data, "units")
		var horror: Array[bool] = [false, false]
		for unit: Dictionary in units:
			var def: UnitDef = content.get_unit(DictRead.get_string(unit, "def"))
			if def != null and def.tags.has(content.madness_tag):
				horror[clampi(DictRead.get_int(unit, "side"), 0, 1)] = true
		for unit: Dictionary in units:
			if horror[1 - clampi(DictRead.get_int(unit, "side"), 0, 1)]:
				var id: int = DictRead.get_int(unit, "uid")
				found[id] = (found[id] if found.has(id) else 0) + content.madness_battle
		# What spells of the Void put into their minds.
		var heard: Dictionary = DictRead.get_dict(event.data, "madness")
		for unit_id: Variant in heard:
			var id: int = roundi(DictRead.to_float(unit_id))
			found[id] = (found[id] if found.has(id) else 0) + roundi(DictRead.to_float(heard[unit_id]))
	return found


static func _army_month(content: ContentDB, state: GameState, army: ArmyState, here: int, horrors: Dictionary[int, int], masters: Dictionary[int, int], events: Array[GameEvent]) -> void:
	var kept: bool = commanded(content, army)
	var rose: Dictionary[String, int] = {}
	var turned: Array[UnitState] = []
	var leaving: Array[UnitState] = []
	for unit: UnitState in army.units:
		var def: UnitDef = Traits.fighting_def(content, army, unit)
		if def == null:
			continue
		var gained: int = here + (horrors[unit.id] if horrors.has(unit.id) else 0)
		var before: int = level_of(unit)
		if immune(def):
			gained = 0
		if gained > 0:
			unit.madness += gained
		elif unit.madness > 0 and before < STAYS_FROM:
			unit.madness = maxi(unit.madness - content.madness_fades, 0)
		var now: int = level_of(unit)
		if now != before:
			show_level(content, army, unit)
		if now >= LOST:
			turned.append(unit)
		elif now > before:
			rose[TRAITS[now - 1]] = (rose[TRAITS[now - 1]] if rose.has(TRAITS[now - 1]) else 0) + 1
		if now == LOST - 1 and not kept and not def.commander and state.rng.range_int(1, 100) <= content.madness_deserts:
			leaving.append(unit)
	for unit: UnitState in turned:
		become_deep_one(content, unit)
	if rose.is_empty() and turned.is_empty() and leaving.is_empty():
		return
	events.append(GameEvent.make(GameEvent.MINDS_SLIPPED, {"army": army.id, "owner": army.owner, "pos": army.pos.to_dict(), "rose": rose,
		"turned": turned.size(), "kept": kept, "left": leaving.size()}))
	if not kept:
		leaving.append_array(_go_over(content, state, army, turned, masters, events))
	_walk_off(content, state, army, leaving, events)


## Those of [param turned] whom an army that commands the corrupted drove mad this month ([param masters]) leave [param army] for it. Returns the others.
static func _go_over(content: ContentDB, state: GameState, army: ArmyState, turned: Array[UnitState], masters: Dictionary[int, int], events: Array[GameEvent]) -> Array[UnitState]:
	var joined: Dictionary[int, int] = {}
	for unit: UnitState in turned:
		if masters.has(unit.id) and state.get_army(masters[unit.id]) != null:
			joined[unit.id] = masters[unit.id]
	if joined.is_empty():
		return turned
	var led: bool = not army.leaderless()
	events.append_array(Offering.recognised(state, joined, [army], [], joined.keys()))
	Offering.settle(content, state, joined)
	Items.drop_from_dead(army)
	var others: Array[UnitState] = turned.filter(func(unit: UnitState) -> bool: return not joined.has(unit.id))
	if others.is_empty() and (army.is_empty() or (led and army.leaderless() and not Leadership.take_lead(content, army))):
		events.append(ConquestRules.leave_behind(state, army))
	return others


## Gives [param unit] the trait of its level, and takes those of the others.
static func show_level(content: ContentDB, army: ArmyState, unit: UnitState) -> void:
	var before: Dictionary[int, int] = Traits.max_hp_of(content, army)
	var level: int = level_of(unit)
	for index: int in TRAITS.size():
		if index + 1 == level:
			unit.traits[TRAITS[index]] = Traits.FOREVER
		else:
			unit.traits.erase(TRAITS[index])
	Traits.fit_hp(content, army, before)


## [param unit] is a Deep One from now on, of the kind that suits what it was; it keeps its experience and as much of its health.
static func become_deep_one(content: ContentDB, unit: UnitState) -> void:
	var old: UnitDef = content.get_unit(unit.def_id)
	var def: UnitDef = content.get_unit(deep_one_of(content, old))
	unit.hp = clampi(roundi(def.hp * unit.hp / float(maxi(old.hp, 1))), 1, def.hp)
	unit.def_id = def.id
	unit.madness = 0
	for trait_id: String in TRAITS:
		unit.traits.erase(trait_id)
	unit.spells = PackedStringArray()
	unit.chose_spells = false


## Those who became Deep Ones in a battle ([member Battle.Report.turned]) stay it, with the hit points they have now.
static func keep_turned(content: ContentDB, armies: Array[ArmyState], turned: Dictionary[int, String]) -> void:
	for army: ArmyState in armies if not turned.is_empty() else ([] as Array[ArmyState]):
		for unit: UnitState in army.units:
			if turned.has(unit.id):
				var left: int = unit.hp
				become_deep_one(content, unit)
				unit.hp = clampi(left, 1, content.get_unit(unit.def_id).hp)


## Which Deep One a unit of kind [param def] becomes: the huge and the large by their size, others by how they fight.
static func deep_one_of(content: ContentDB, def: UnitDef) -> String:
	var kind: String = "other"
	if def.size >= 3:
		kind = "huge"
	elif def.size == 2:
		kind = "large"
	elif not def.spells.is_empty():
		kind = "caster"
	elif def.shoots():
		kind = "shooter"
	elif def.defense >= 13 or def.armor >= 4:
		kind = "shield"
	elif def.battle_move >= 2:
		kind = "swift"
	return content.madness_becomes[kind]


## Those in [param leaving] leave [param army] and go where the voices call them.
static func _walk_off(content: ContentDB, state: GameState, army: ArmyState, leaving: Array[UnitState], events: Array[GameEvent]) -> void:
	if leaving.is_empty():
		return
	var led: bool = not army.leaderless()
	army.units = army.units.filter(func(unit: UnitState) -> bool: return not leaving.has(unit))
	Items.drop_from_dead(army)
	var band: ArmyState = ArmyState.new()
	band.id = state.new_id()
	band.owner = GameState.NEUTRAL
	band.pos = army.pos.duplicate_pos()
	band.units = leaving
	band.band = BandState.create(WANDERERS, -1, BandState.LURED)
	band.rest(content)
	if army.is_empty() or (led and army.leaderless() and not Leadership.take_lead(content, army)):
		events.append(ConquestRules.leave_behind(state, army))
	# They are gone at once where nobody could follow: on another world than the Ruins, or where no way leads there.
	if _call(content, state, band) == null:
		join_the_deep(content, state, band)
	else:
		state.armies[band.id] = band
		if not state.armies_at(band.pos).all(func(other: ArmyState) -> bool: return other == band):
			var beside: WorldPos = _beside(content, state, band)
			if beside != null:
				band.pos = beside


## A free tile beside [param band]; null when there is none.
static func _beside(content: ContentDB, state: GameState, band: ArmyState) -> WorldPos:
	var costs: Dictionary[String, int] = Gatherers._costs(content, band)
	var map: WorldMap = state.worlds[band.pos.world]
	for direction: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var at: WorldPos = WorldPos.at(band.pos.world, band.pos.cell + direction)
		if map.in_bounds(at.cell) and costs[map.terrain_at(at.cell)] > 0 and state.site_at(at) == null and state.armies_at(at).is_empty():
			return at
	return null


## The Sunken City that calls the mad in [param band]: the nearest the ancient Deep Ones hold that they can get to; null for none.
static func _call(content: ContentDB, state: GameState, band: ArmyState) -> SiteState:
	var seat: PlayerState = NpcFactions.seat_of(state, content.madness_faction)
	if seat == null:
		return null
	var costs: Dictionary[String, int] = Gatherers._costs(content, band)
	var nearest: SiteState = null
	for site: SiteState in state.sites_of(seat.id):
		if site.pos.world == band.pos.world and Landmass.joined(content, state.worlds[site.pos.world], costs, band.pos.cell, site.pos.cell) \
				and (nearest == null or Gatherers._gap(site.pos, band.pos) < Gatherers._gap(nearest.pos, band.pos)):
			nearest = site
	return nearest


## A month of the mad in [param band] on their way to the Ruins; once beside a Sunken City they belong to it.
static func wander(content: ContentDB, state: GameState, band: ArmyState) -> Array[GameEvent]:
	var city: SiteState = _call(content, state, band)
	if city == null or Gatherers._gap(city.pos, band.pos) <= 1:
		join_the_deep(content, state, band)
		return []
	band.band.goal = city.pos.duplicate_pos()
	var events: Array[GameEvent] = Gatherers._walk(content, state, band)
	if Gatherers._gap(city.pos, band.pos) <= 1:
		join_the_deep(content, state, band)
	return events


## Those in [param band] are Deep Ones and strengthen the guard of the nearest city of the ancient ones, or of any; without one they are
## never seen again.
static func join_the_deep(content: ContentDB, state: GameState, band: ArmyState) -> void:
	var seat: PlayerState = NpcFactions.seat_of(state, content.madness_faction)
	var guard: ArmyState = null
	for site: SiteState in state.sites_of(seat.id) if seat != null else ([] as Array[SiteState]):
		for army: ArmyState in state.armies_at(site.pos):
			if army.owner == seat.id and army.band == null \
					and (guard == null or (army.pos.world == band.pos.world and Gatherers._gap(army.pos, band.pos) < Gatherers._gap(guard.pos, band.pos))):
				guard = army
	if guard != null:
		for unit: UnitState in band.units:
			if not content.get_unit(unit.def_id).tags.has(content.madness_tag):
				become_deep_one(content, unit)
			guard.units.append(unit)
		guard.rest(content)
	if state.armies.has(band.id):
		state.remove_army(band.id)


## A healing ritual treats the madness of [param army]: "rest" the levels that fade by themselves, "all" every one short of Lost.
static func treat(content: ContentDB, army: ArmyState, cures: String) -> int:
	var treated: int = 0
	for unit: UnitState in army.units:
		if unit.madness > 0 and (cures == "all" or (cures == "rest" and level_of(unit) < STAYS_FROM)):
			treated += 1 if level_of(unit) > 0 else 0
			unit.madness = 0
			show_level(content, army, unit)
	return treated
