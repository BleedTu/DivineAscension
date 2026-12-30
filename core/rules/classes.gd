class_name Classes
extends RefCounted
## The classes of a faction's people, in games whose regions have people ([Population]); numbers: data/classes.json.
##
## - who belongs to which ([method count]): the ruler (one unit, [member PlayerState.ruler]), the leaders (every other
##   commander), the soldiers (troops who want wages), the commoners and elites of the regions, and the slaves (troops and
##   people tagged so). Everyone but the ruler feels as a class: commoners and elites in each region apart
##   ([member RegionMap.Region.moods]), the others all of a player's together ([member PlayerState.moods]);
## - gold: of what reaches a player ([RegionControl]), a share belongs to the classes; the player's tax decides how much of
##   that share they take ([method gold_left]). Soldiers get wages instead ([Provision] pays them), which can be taxed too;
## - prosperity: what each of them owns, from what they kept ([method prosperity]). Rich commoners become elites, who add to
##   all work in their region;
## - happiness: moves each month toward what taxes, needs and blows make of it ([method reasons]). Unhappy people work and
##   multiply less, and their rebellion percent rises month after month ([method unrest]). When it is complete they rise up ([Rebellions]);
## - people of another race than their ruler's live as the ruler decides ([Governance]), and what they think of strangers weighs on them;
## - slaves have no happiness: rebellion grows among them by itself, faster the more they are and the fewer have
##   a place to live ([Housing]);
## - each leader has a loyalty ([method loyalty_of]), which makes them more or less likely to rebel than the others ([Usurpers]); that of the
##   class is the one in the middle ([method leaders_loyalty]). The soldiers have one together ([method soldier_loyalty_reasons]);
## - commoners and elites of each region have one too ([method loyalty_reasons]): it moves slowly, slows down their
##   rebellion or speeds it up, and decides who flees when the region gets a new master ([Migration]).

# Why a class is as happy as it is ([Reason]); those from CONQUERED on are blows that fade.
const START: String = "start"
const TAX: String = "tax"
const HUNGER: String = "hunger"
const PLENTY: String = "plenty"
const UNPAID: String = "unpaid"
const CROWDED: String = "crowded"
const ENEMIES: String = "enemies"
const NO_RULER: String = "no_ruler"
const STRANGER: String = "stranger"
const STANDING: String = "standing"
const DYNASTY: String = "dynasty"
const EATEN: String = "eaten"
const DEGRADED: String = "degraded"
const PURGED: String = "purged"
const CONQUERED: String = "conquered"
const DEFEAT: String = "defeat"
const RULER_DEAD: String = "ruler_dead"
## Units and people with this tag, or of this race, are slaves.
const SLAVE: String = "slave"
const GOLD: String = "gold"
# Why the loyalty of commoners and elites moves ([method loyalty_reasons]).
const HAPPY: String = "happy"
const RICH: String = "rich"
const UNHAPPY: String = "unhappy"
const STARVING: String = "starving"
const HOMELESS: String = "homeless"
## Hundredths of a percent: a class this rebellious rises up.
const FULL_REBELLION: int = 10000
## In place of a region: all of a player's.
const ALL: Vector2i = Vector2i(-1, -1)
## Ten thousandths: everything.
const WHOLE: int = 10000
## Hundred thousandths of a gold piece ([member ClassMood.wealth]) in a hundredth of one.
const FINE: int = 1000

## Something that weighs on a class, in points of happiness.
class Reason:
	var cause: String = ""
	var points: int = 0

	static func make(of_cause: String, of_points: int) -> Reason:
		var reason: Reason = Reason.new()
		reason.cause = of_cause
		reason.points = of_points
		return reason

## What the classes keep of one player's gold each month, in hundred thousandths of a gold piece.
class Purse:
	var leaders: int = 0
	## By region (world, region): (commoners, elites).
	var regions: Dictionary[Vector2i, Vector2i] = {}

	func of(class_id: String) -> int:
		if class_id == ClassesDef.LEADERS:
			return leaders
		var total: int = 0
		for place: Vector2i in regions:
			total += regions[place].x if class_id == ClassesDef.COMMONERS else (regions[place].y if class_id == ClassesDef.ELITES else 0)
		return total


# --- Who belongs to which ---

static func is_slave(def: UnitDef) -> bool:
	return def != null and def.tags.has(SLAVE)


## Hundredths of gold [param def] wants each month; 0 for commanders and those who fight for no pay.
static func wage_of(content: ContentDB, def: UnitDef) -> int:
	if def == null or def.commander:
		return 0
	for tag: String in def.tags:
		if content.classes.wage_none.has(tag):
			return 0
	return content.classes.wage_mercenary if def.tags.has("mercenary") else content.classes.wage_soldier


## Hundredths of gold the soldiers of [param player] want each month, before tax.
static func wages_of(content: ContentDB, state: GameState, player: int) -> int:
	var owed: int = 0
	for army: ArmyState in state.armies_of(player, true):
		for unit: UnitState in army.units:
			owed += wage_of(content, content.get_unit(unit.def_id))
	return owed


## The commanders of [param player] but the ruler and the builders.
static func leaders_of(content: ContentDB, state: GameState, player: int) -> Array[UnitState]:
	var found: Array[UnitState] = []
	var ruler: int = state.players[player].ruler
	for army: ArmyState in state.armies_of(player, true):
		for unit: UnitState in army.units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def != null and def.commander and not def.builder and unit.id != ruler:
				found.append(unit)
	return found


## The ruler of [param player]; null when nobody rules.
static func ruler_of(state: GameState, player: int) -> UnitState:
	var ruler: int = state.players[player].ruler
	if ruler <= 0:
		return null
	for army: ArmyState in state.armies_of(player, true):
		for unit: UnitState in army.units:
			if unit.id == ruler:
				return unit
	return null


## How many slaves live and work in region [param place].
static func slaves_in(content: ContentDB, state: GameState, place: Vector2i) -> int:
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	var found: int = region.slaves_among(region.free)
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		found += region.slaves_among(site.workers)
	return found


static func commoners_in(content: ContentDB, state: GameState, place: Vector2i) -> int:
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	return region.free_people() + Population.workers_in(content, state, place.x, place.y) - slaves_in(content, state, place)


## How many of [param player]'s people are of [param class_id]: in region [param place], or in all of [param obeying]
## (the regions that obey them) and their armies for [constant ALL].
static func count(content: ContentDB, state: GameState, player: int, class_id: String, place: Vector2i, obeying: Array[Vector2i]) -> int:
	var here: Array[Vector2i] = obeying
	if place != ALL:
		here = [place]
	var found: int = 0
	match class_id:
		ClassesDef.RULER:
			return 1 if place == ALL and ruler_of(state, player) != null else 0
		ClassesDef.LEADERS:
			return leaders_of(content, state, player).size() if place == ALL else 0
		ClassesDef.ELITES:
			for at: Vector2i in here:
				found += state.worlds[at.x].regions.list[at.y].elite_people()
		ClassesDef.COMMONERS:
			for at: Vector2i in here:
				found += commoners_in(content, state, at)
		ClassesDef.SLAVES:
			for at: Vector2i in here:
				found += slaves_in(content, state, at)
	if place == ALL and (class_id == ClassesDef.SLAVES or class_id == ClassesDef.SOLDIERS):
		for army: ArmyState in state.armies_of(player, true):
			for unit: UnitState in army.units:
				var def: UnitDef = content.get_unit(unit.def_id)
				if is_slave(def) if class_id == ClassesDef.SLAVES else wage_of(content, def) > 0:
					found += 1
	return found


## The regions (world, region) whose people obey [param player].
static func regions_of(content: ContentDB, state: GameState, player: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for region: int in map.list.size() if map != null else 0:
			if map.is_present(player, region) and not map.list[region].ocean and Population.commander_of(content, state, world, region) == player:
				found.append(Vector2i(world, region))
	return found


# --- Gold ---

## Percent of the share of [param class_id] (of their wages for soldiers) that [param player] takes.
static func tax_of(content: ContentDB, player: PlayerState, class_id: String) -> int:
	return player.taxes[class_id] if player.taxes.has(class_id) else content.classes.of(player.faction_id, class_id).tax


## Percent of the gold that [param class_id] keeps of what reaches [param player].
static func _kept(content: ContentDB, player: PlayerState, class_id: String) -> int:
	return content.classes.of(player.faction_id, class_id).share * (100 - tax_of(content, player, class_id))


## How many ten thousandths of the gold from [param site] that reaches [param player] are left to them when the classes
## have kept theirs. [param led]: they have leaders.
static func gold_left(content: ContentDB, state: GameState, player: PlayerState, site: SiteState, led: bool) -> int:
	return gold_left_at(content, state, player, site.pos, site.worker_count() > 0, led)


## The same for what a site at [param pos] makes; [param staffed]: it has workers.
static func gold_left_at(content: ContentDB, state: GameState, player: PlayerState, pos: WorldPos, staffed: bool, led: bool) -> int:
	if not Provision.active(state, player):
		return WHOLE
	var left: int = WHOLE
	if led:
		left -= _kept(content, player, ClassesDef.LEADERS)
	var region: RegionMap.Region = Population.region_at(state, pos)
	if region == null:
		return left
	if not region.free.is_empty() or staffed:
		left -= _kept(content, player, ClassesDef.COMMONERS)
	if not region.elites.is_empty():
		left -= _kept(content, player, ClassesDef.ELITES)
	return left


static func purse_of(content: ContentDB, state: GameState, player: PlayerState) -> Purse:
	var purse: Purse = Purse.new()
	if not Provision.active(state, player):
		return purse
	var leaders: int = _kept(content, player, ClassesDef.LEADERS) if not leaders_of(content, state, player.id).is_empty() else 0
	var commoners: int = _kept(content, player, ClassesDef.COMMONERS)
	var elites: int = _kept(content, player, ClassesDef.ELITES)
	for site: SiteState in state.sites_of(player.id) + RegionControl.tapped_by(content, state, player.id):
		var made: Dictionary[String, int] = Economy.made_for_owner(content, state, site) if site.owner == player.id \
			else WorldRules.site_income(content, state, site)
		if not made.has(GOLD):
			continue
		# Hundredths of gold; times ten thousandths, that is a tenth of FINE.
		var gold: int = made[GOLD] * RegionControl.goods_of(content, state, player.id, site)
		purse.leaders += floori(gold * leaders / 10.0)
		var region: RegionMap.Region = Population.region_at(state, site.pos)
		if region == null:
			continue
		var place: Vector2i = Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell))
		var had: Vector2i = purse.regions[place] if purse.regions.has(place) else Vector2i.ZERO
		if not region.free.is_empty() or site.worker_count() > 0:
			had.x += floori(gold * commoners / 10.0)
		if not region.elites.is_empty():
			had.y += floori(gold * elites / 10.0)
		purse.regions[place] = had
	return purse


# --- What they feel ---

## The mood of [param class_id]: in region [param place], or of all [param player] has for the classes that feel together.
static func mood_of(content: ContentDB, state: GameState, player: PlayerState, class_id: String, place: Vector2i) -> ClassMood:
	var moods: Dictionary[String, ClassMood] = state.worlds[place.x].regions.list[place.y].moods if place != ALL else player.moods
	return moods[class_id] if moods.has(class_id) else fresh(content, player.faction_id if player != null else "", class_id)


## The mood a class starts with: neither rich nor poor.
static func fresh(content: ContentDB, faction_id: String, class_id: String) -> ClassMood:
	var mood: ClassMood = ClassMood.new()
	mood.happiness = content.classes.start
	mood.loyalty = content.classes.loyalty_people
	mood.wealth = floori(content.classes.of(faction_id, class_id).ample * FINE / 2.0)
	return mood


## How rich a class with [param mood] is, in percent of what counts as rich for it.
static func prosperity(kind: ClassesDef.Kind, mood: ClassMood) -> int:
	return clampi(floori(mood.wealth * 100.0 / (kind.ample * FINE)), 0, 100)


## Everything that weighs on [param class_id] of [param player] (null: of nobody) in region [param place], or in all of
## them for leaders and soldiers. Their happiness moves toward the sum. [param threats]: [method threats].
static func reasons(content: ContentDB, state: GameState, player: PlayerState, class_id: String, place: Vector2i,
		threats_now: Dictionary[Vector2i, PackedInt32Array]) -> Array[Reason]:
	var rules: ClassesDef = content.classes
	var ruled: bool = player != null and Provision.active(state, player)
	var kind: ClassesDef.Kind = rules.of(player.faction_id if player != null else "", class_id)
	var found: Array[Reason] = [Reason.make(START, rules.start)]
	if ruled:
		_add(found, TAX, mini(roundi((kind.fair - tax_of(content, player, class_id)) * kind.anger / 10.0), rules.thanks))
	var race: String = Population.main_race(state.worlds[place.x].regions.list[place.y]) if place != ALL and ruled else ""
	if ruled and Governance.foreign(content, player, race):
		_add(found, STRANGER, Governance.opinion(content, race, player))
		_add(found, STANDING, -Governance.standing_of(content, player, race).minds)
		if Governance.loyal_elsewhere(content, state, race, player):
			_add(found, DYNASTY, -rules.dynasty)
	if ruled and place != ALL and state.worlds[place.x].regions.list[place.y].eaten_by.has(player.id):
		_add(found, EATEN, -state.worlds[place.x].regions.list[place.y].eaten_by[player.id])
	if kind.needs.has(ClassesDef.FOOD) and place != ALL:
		var fed: int = state.worlds[place.x].regions.list[place.y].fed
		_add(found, HUNGER, -roundi(maxi(100 - fed, 0) * rules.hunger / 100.0))
		_add(found, PLENTY, roundi(maxi(fed - 100, 0) * rules.plenty / 10.0))
	if kind.needs.has(ClassesDef.ROOM) and place != ALL:
		_add(found, CROWDED, -Housing.crowding(content, Housing.of(content, state, place), class_id))
	if kind.needs.has(ClassesDef.PAY) and ruled:
		_add(found, UNPAID, -roundi((100 - player.paid) * rules.unpaid / 100.0))
	if place != ALL and ruled and threats_now.has(place):
		for owner: int in threats_now[place]:
			if Relations.at_war(content, state, owner, player.id):
				_add(found, ENEMIES, -rules.enemies)
				break
	if ruled and player.ruler == 0:
		_add(found, NO_RULER, -rules.no_ruler)
	var mood: ClassMood = mood_of(content, state, player, class_id, place)
	for cause: String in mood.blows:
		_add(found, cause, -mood.blows[cause])
	return found


## What moves the loyalty of the commoners or elites of region [param place], in points a month: being happy, with enough
## to eat and a place to live, and being rich or growing richer; against it unhappiness, starving and crowding.
static func loyalty_reasons(content: ContentDB, state: GameState, kind: ClassesDef.Kind, mood: ClassMood, place: Vector2i) -> Array[Reason]:
	var rules: ClassesDef = content.classes
	var found: Array[Reason] = []
	var fed: int = state.worlds[place.x].regions.list[place.y].fed
	var full: int = Housing.of(content, state, place).percent_for(kind.id)
	if mood.happiness < rules.calm:
		_add(found, UNHAPPY, -rules.loyalty_unhappy)
	elif mood.happiness >= rules.start and fed >= 100 and full <= 100:
		_add(found, HAPPY, rules.loyalty_happy)
	if (mood.richer or prosperity(kind, mood) >= rules.elite_from) and mood.happiness >= rules.calm:
		_add(found, RICH, rules.loyalty_rich)
	if fed < rules.starve_below:
		_add(found, STARVING, -rules.loyalty_starving)
	if full >= rules.loyalty_crowded_from:
		_add(found, HOMELESS, -rules.loyalty_crowded)
	return found


static func _add(found: Array[Reason], cause: String, points: int) -> void:
	if points != 0:
		found.append(Reason.make(cause, points))


static func sum(found: Array[Reason]) -> int:
	var total: int = 0
	for reason: Reason in found:
		total += reason.points
	return clampi(total, 0, 100)


## Whose armies stand in each region (world, region): players only.
static func threats(state: GameState) -> Dictionary[Vector2i, PackedInt32Array]:
	var found: Dictionary[Vector2i, PackedInt32Array] = {}
	for army: ArmyState in state.owned_armies():
		var map: RegionMap = Population.on(state, army.pos.world)
		if map == null:
			continue
		var place: Vector2i = Vector2i(army.pos.world, map.region_at(army.pos.cell))
		if not found.has(place):
			found[place] = PackedInt32Array()
		if not found[place].has(army.owner):
			found[place].append(army.owner)
	return found


## How loyal leader [param unit] is, out of 100.
static func loyalty_of(content: ContentDB, unit: UnitState) -> int:
	if Traits.unit_has(content, unit, TraitDef.DEVOTED):
		return 100
	if unit.loyalty >= 0:
		return unit.loyalty
	var def: UnitDef = content.get_unit(unit.def_id)
	return content.classes.loyalty_hired if def != null and def.tags.has("mercenary") else content.classes.loyalty_start


## How loyal [param leaders] are as a class, out of 100: as the one in the middle; -1 for none.
static func leaders_loyalty(content: ContentDB, leaders: Array[UnitState]) -> int:
	var all: Array[int] = []
	for leader: UnitState in leaders:
		all.append(loyalty_of(content, leader))
	all.sort()
	var half: int = floori(all.size() / 2.0)
	if all.is_empty():
		return -1
	return all[half] if all.size() % 2 == 1 else roundi((all[half - 1] + all[half]) / 2.0)


## What moves the loyalty of the soldiers of [param player] who feel [param mood], in points a month: being happy, and wealth; against it
## unhappiness and wages that were not paid.
static func soldier_loyalty_reasons(content: ContentDB, player: PlayerState, mood: ClassMood) -> Array[Reason]:
	var rules: ClassesDef = content.classes
	var found: Array[Reason] = []
	if mood.happiness < rules.calm:
		_add(found, UNHAPPY, -rules.loyalty_unhappy)
	elif mood.happiness >= rules.start and player.paid >= 100:
		_add(found, HAPPY, rules.loyalty_happy)
	if mood.happiness >= rules.calm and prosperity(rules.of(player.faction_id, ClassesDef.SOLDIERS), mood) >= rules.elite_from:
		_add(found, RICH, rules.loyalty_rich)
	if player.paid < 100:
		_add(found, UNPAID, -rules.loyalty_unpaid)
	return found


## Hundredths of a percent: how rebellious leader [param unit] is, where the leaders feel [param mood].
static func risk_of(content: ContentDB, mood: ClassMood, unit: UnitState) -> int:
	return mini(floori(mood.rebellion * (100 - loyalty_of(content, unit)) * 2 / 100.0), 10000)


# --- What comes of it ---

## Percent of their work the people of [param region] do, by the happiness of the commoners.
static func will_percent(content: ContentDB, region: RegionMap.Region) -> int:
	var calm: float = _calm(content, region)
	return roundi(content.classes.work_least + (100 - content.classes.work_least) * calm)


## Percent of the usual births in [param region], by the same.
static func growth_percent(content: ContentDB, region: RegionMap.Region) -> int:
	return roundi(100 * _calm(content, region))


## 1 when the commoners of [param region] are calm or happy, down to 0.
static func _calm(content: ContentDB, region: RegionMap.Region) -> float:
	if not region.moods.has(ClassesDef.COMMONERS):
		return 1.0
	return minf(region.moods[ClassesDef.COMMONERS].happiness / float(content.classes.calm), 1.0)


## Percent of what [param site] would make that it makes with these people: how willing they are, more with elites in the
## region, less with slaves at work.
static func work_percent(content: ContentDB, state: GameState, site: SiteState, region: RegionMap.Region) -> int:
	var percent: float = will_percent(content, region)
	var slaves: int = region.slaves_among(site.workers)
	if slaves > 0:
		percent *= 1.0 - (100 - content.classes.slave_work) / 100.0 * slaves / maxi(site.worker_count(), 1)
	return floori(percent * (100 + elite_bonus(content, state, site.pos.world, region)) / 100.0)


## Percent added to all work in [param region] of [param world] by its elites.
static func elite_bonus(content: ContentDB, state: GameState, world: int, region: RegionMap.Region) -> int:
	if region.elites.is_empty():
		return 0
	var elites: int = region.elite_people()
	var all: int = region.residents() + Population.workers_in(content, state, world, state.worlds[world].regions.list.find(region))
	return roundi(content.classes.elite_work * elites / float(maxi(all, 1)))


# --- Each month ---

## Finds who rules each player and whom each region obeys, in a new game or a save from before the classes.
static func start(content: ContentDB, state: GameState) -> void:
	for player: PlayerState in state.players:
		if player.ruler != PlayerState.UNKNOWN_RULER or not Provision.active(state, player):
			continue
		var faction: FactionDef = content.get_faction(player.faction_id)
		var first: int = 0
		for unit: UnitState in leaders_of(content, state, player.id):
			first = unit.id if first == 0 else first
			if faction != null and unit.def_id == faction.commander:
				player.ruler = unit.id
				break
		if player.ruler == PlayerState.UNKNOWN_RULER:
			player.ruler = first
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for region: int in map.list.size() if map != null else 0:
			if map.list[region].obeys == RegionMap.UNKNOWN_MASTER and not map.list[region].ocean:
				map.list[region].obeys = Population.commander_of(content, state, world, region)


## How everyone feels after a month in which [param fought] happened, at the end of it.
static func month_passed(content: ContentDB, state: GameState, fought: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.regions:
		return events
	var beaten: Dictionary[int, bool] = _beaten(fought)
	var bereft: Dictionary[int, bool] = {}
	var threats_now: Dictionary[Vector2i, PackedInt32Array] = threats(state)
	var kept: Dictionary[Vector2i, Vector2i] = {}
	for player: PlayerState in state.players:
		if not Provision.active(state, player):
			continue
		if player.ruler > 0 and ruler_of(state, player.id) == null:
			player.ruler = 0
			bereft[player.id] = true
			events.append(GameEvent.make(GameEvent.RULER_DIED, {"player": player.id}))
		var purse: Purse = purse_of(content, state, player)
		for place: Vector2i in purse.regions:
			kept[place] = (kept[place] if kept.has(place) else Vector2i.ZERO) + purse.regions[place]
		_leaders_feel(content, state, player, purse.leaders, bereft.has(player.id), threats_now, events)
		_soldiers_feel(content, state, player, beaten.has(player.id), bereft.has(player.id), threats_now, events)
	var slaves: Dictionary[int, int] = {}
	var outside: Dictionary[int, int] = {}
	var people: Dictionary[int, int] = {}
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for index: int in map.list.size() if map != null else 0:
			var region: RegionMap.Region = map.list[index]
			if region.ocean:
				continue
			var place: Vector2i = Vector2i(world, index)
			var master: int = Population.commander_of(content, state, world, index)
			var conquered: bool = master >= 0 and region.obeys != master and region.obeys != RegionMap.UNKNOWN_MASTER
			var again: bool = region.ruled.has(master)
			if conquered:
				events.append_array(Migration.flee(content, state, place, region.obeys, master))
				if region.obeys >= 0 and not region.ruled.has(region.obeys):
					region.ruled.append(region.obeys)
			events.append_array(Governance.settle(content, state, place, state.players[master] if master >= 0 else null))
			if master >= 0:
				region.obeys = master
				var enslaved: int = slaves_in(content, state, place)
				slaves[master] = (slaves[master] if slaves.has(master) else 0) + enslaved
				outside[master] = (outside[master] if outside.has(master) else 0) + slaves_outside(content, state, place)
				people[master] = (people[master] if people.has(master) else 0) + region.residents() + Population.workers_in(content, state, world, index)
			var ruler: PlayerState = state.players[master] if master >= 0 else null
			var earned: Vector2i = kept[place] if kept.has(place) else Vector2i.ZERO
			for class_id: String in [ClassesDef.COMMONERS, ClassesDef.ELITES]:
				var heads: int = commoners_in(content, state, place) if class_id == ClassesDef.COMMONERS else region.elite_people()
				if heads <= 0:
					region.moods.erase(class_id)
					continue
				var mood: ClassMood = mood_of(content, state, ruler, class_id, place)
				region.moods[class_id] = mood
				if conquered:
					# They were angry with their old master.
					mood.rebellion = 0
					mood.promised = 0
					if ruler.rebellion != null:
						# Their own people rule them now.
						mood.loyalty = content.classes.loyalty_start
					else:
						strike(mood, CONQUERED, content.classes.conquered)
						mood.loyalty = content.classes.loyalty_back if again else content.classes.loyalty_conquered
				if bereft.has(master):
					strike(mood, RULER_DEAD, content.classes.ruler_dead)
				if master >= 0 or earned != Vector2i.ZERO:
					_earn(content, mood, earned.x if class_id == ClassesDef.COMMONERS else earned.y, heads)
				var kind: ClassesDef.Kind = content.classes.of(ruler.faction_id if ruler != null else "", class_id)
				var before: int = mood.rebellion
				var bold: int = Rebellions.boldness(content, state, ruler)
				_feel(content, kind, mood, sum(reasons(content, state, ruler, class_id, place, threats_now)), mood.loyalty, bold)
				var race: String = Population.main_race(region)
				if ruler != null and Governance.other_race(content, ruler, race) and Provision.active(state, ruler):
					if class_id == ClassesDef.ELITES:
						# They rise together with the others.
						mood.rebellion = 0
					elif Governance.opinion(content, race, ruler) <= Governance.HATE:
						mood.rebellion = FULL_REBELLION
				elif not race in ["", content.regions.people_race, SLAVE]:
					# Nobody knows what they think of their own rulers.
					mood.rebellion = 0
				if class_id == ClassesDef.COMMONERS and before >= FULL_REBELLION and Rebellions.burns(state, place):
					# Until it is over.
					mood.rebellion = FULL_REBELLION
				if master >= 0:
					_warn(content, events, master, class_id, place, before, mood.rebellion, unrest(content, mood.happiness, mood.loyalty, bold))
				if master >= 0 and not conquered:
					for reason: Reason in loyalty_reasons(content, state, kind, mood, place):
						mood.loyalty = clampi(mood.loyalty + reason.points, 0, 100)
			_rise(content, state, place, ruler)
	for player: PlayerState in state.players:
		if Provision.active(state, player):
			_slaves_stir(content, state, player, slaves[player.id] if slaves.has(player.id) else 0, outside[player.id] if outside.has(player.id) else 0, people[player.id] if people.has(player.id) else 0, events)
	return events


## The players who lost a battle.
static func _beaten(fought: Array[GameEvent]) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	for event: GameEvent in fought:
		if event.type != GameEvent.BATTLE:
			continue
		var owners: Array = DictRead.get_array(event.data, "owners")
		var winner: int = DictRead.get_int(event.data, "winner", -1)
		if owners.size() == 2 and (winner == Battle.ATTACKER or winner == Battle.DEFENDER):
			found[roundi(DictRead.to_float(owners[1 - winner]))] = true
	return found


## A blow of [param points]: they lose them at once, and win them back as it fades.
static func strike(mood: ClassMood, cause: String, points: int) -> void:
	var had: int = mood.blows[cause] if mood.blows.has(cause) else 0
	if points > had:
		mood.blows[cause] = points
		mood.happiness = maxi(mood.happiness - (points - had), 0)


## [param kept] is shared by [param heads] of them, who use up part of what they own.
static func _earn(content: ContentDB, mood: ClassMood, kept: int, heads: int) -> void:
	mood.kept = kept
	var had: int = mood.wealth
	mood.wealth += floori(kept / float(maxi(heads, 1))) - ceili(mood.wealth * content.classes.spend / 100.0)
	mood.richer = mood.wealth > had


## How many hundredths of a percent rebellion moves in a month among people this happy: up while they are unhappy, the
## faster the unhappier, else down. With [param loyalty] (percent; 50: as usual) it grows twice as fast without any, and not
## at all with all of it; [param bold] percent faster among people whose ruler gave in to rebels.
static func unrest(content: ContentDB, happiness: int, loyalty: int = 50, bold: int = 0) -> int:
	var rules: ClassesDef = content.classes
	if happiness >= rules.calm:
		return -rules.settle * 100
	return floori((rules.calm - happiness) * rules.rise * (100 - loyalty) * 2 * (100 + bold) / 10000.0)


## In how many months rebellion that stands at [param rebellion] hundredths of a percent and grows by [param pace] a month
## is complete; -1 when it does not grow.
static func months_left(rebellion: int, pace: int) -> int:
	return ceili((FULL_REBELLION - rebellion) / float(pace)) if pace > 0 else -1


## Moves happiness toward [param goal] and rebellion as [method unrest] says; the blows fade.
static func _feel(content: ContentDB, kind: ClassesDef.Kind, mood: ClassMood, goal: int, loyalty: int = 50, bold: int = 0) -> void:
	var rules: ClassesDef = content.classes
	mood.happiness = Provision.toward(mood.happiness, goal, kind.change)
	mood.rebellion = clampi(mood.rebellion + unrest(content, mood.happiness, loyalty, bold), 0, FULL_REBELLION)
	for cause: String in mood.blows.keys():
		mood.blows[cause] -= rules.fade
		if mood.blows[cause] <= 0:
			mood.blows.erase(cause)


static func _leaders_feel(content: ContentDB, state: GameState, player: PlayerState, kept: int, bereft: bool,
		threats_now: Dictionary[Vector2i, PackedInt32Array], events: Array[GameEvent]) -> void:
	var leaders: Array[UnitState] = leaders_of(content, state, player.id)
	var mood: ClassMood = mood_of(content, state, player, ClassesDef.LEADERS, ALL)
	player.moods[ClassesDef.LEADERS] = mood
	var before: int = worst_leader(content, mood, leaders)
	if bereft:
		strike(mood, RULER_DEAD, content.classes.ruler_dead_leaders)
	if not leaders.is_empty():
		_earn(content, mood, kept, leaders.size())
	_feel(content, content.classes.of(player.faction_id, ClassesDef.LEADERS), mood,
		sum(reasons(content, state, player, ClassesDef.LEADERS, ALL, threats_now)), 50, Rebellions.boldness(content, state, player))
	for leader: UnitState in leaders:
		leader.loyalty = Provision.toward(loyalty_of(content, leader), mood.happiness, 1)
	player.traitors = Usurpers.traitors_among(content, leaders)
	var now: int = worst_leader(content, mood, leaders)
	_warn(content, events, player.id, ClassesDef.LEADERS, ALL, before, now, now - before)


## How rebellious the worst of [param leaders] is, who feel [param mood], in hundredths of a percent.
static func worst_leader(content: ContentDB, mood: ClassMood, leaders: Array[UnitState]) -> int:
	var worst: int = 0
	for leader: UnitState in leaders:
		worst = maxi(worst, risk_of(content, mood, leader))
	return worst


## Adds the news that rebellion among [param class_id] of [param player] passed one of the percents in
## [member ClassesDef.warn] this month; [param pace]: how much it grows a month.
static func _warn(content: ContentDB, events: Array[GameEvent], player: int, class_id: String, place: Vector2i, before: int, now: int, pace: int) -> void:
	for step: int in content.classes.warn:
		if before < step * 100 and now >= step * 100:
			events.append(GameEvent.make(GameEvent.UNREST, {"player": player, "class": class_id, "world": place.x, "region": place.y,
				"percent": floori(now / 100.0), "months": months_left(now, pace)}))
			return


static func _soldiers_feel(content: ContentDB, state: GameState, player: PlayerState, beaten: bool, bereft: bool,
		threats_now: Dictionary[Vector2i, PackedInt32Array], events: Array[GameEvent]) -> void:
	var soldiers: int = count(content, state, player.id, ClassesDef.SOLDIERS, ALL, [])
	if soldiers == 0:
		player.moods.erase(ClassesDef.SOLDIERS)
		return
	var mood: ClassMood = mood_of(content, state, player, ClassesDef.SOLDIERS, ALL)
	player.moods[ClassesDef.SOLDIERS] = mood
	if beaten:
		strike(mood, DEFEAT, content.classes.defeat)
	if bereft:
		strike(mood, RULER_DEAD, content.classes.ruler_dead)
	_earn(content, mood, player.wages * FINE, soldiers)
	var bold: int = Rebellions.boldness(content, state, player)
	var before: int = mood.rebellion
	_feel(content, content.classes.of(player.faction_id, ClassesDef.SOLDIERS), mood,
		sum(reasons(content, state, player, ClassesDef.SOLDIERS, ALL, threats_now)), mood.loyalty, bold)
	_warn(content, events, player.id, ClassesDef.SOLDIERS, ALL, before, mood.rebellion, unrest(content, mood.happiness, mood.loyalty, bold))
	for reason: Reason in soldier_loyalty_reasons(content, player, mood):
		mood.loyalty = clampi(mood.loyalty + reason.points, 0, 100)


## Hundredths of a percent rebellion grows among slaves in a month who are [param share] percent of all people, when
## [param homeless] percent of them have no place to live.
static func stir(content: ContentDB, share: int, homeless: int, bold: int = 0) -> int:
	return roundi((10 + share * 2) * (1.0 + (content.classes.slaves_outside - 1) * homeless / 100.0) * (100 + bold) / 100.0)


## How many slaves of region [param place] have no place to live ([Housing]).
static func slaves_outside(content: ContentDB, state: GameState, place: Vector2i) -> int:
	var enslaved: int = slaves_in(content, state, place)
	return roundi(enslaved * Housing.of(content, state, place).slaves_outside() / 100.0) if enslaved > 0 else 0


static func _slaves_stir(content: ContentDB, state: GameState, player: PlayerState, in_regions: int, outside: int, people: int,
		events: Array[GameEvent]) -> void:
	var in_armies: int = count(content, state, player.id, ClassesDef.SLAVES, ALL, [])
	if in_regions + in_armies == 0:
		player.moods.erase(ClassesDef.SLAVES)
		return
	var mood: ClassMood = mood_of(content, state, player, ClassesDef.SLAVES, ALL)
	player.moods[ClassesDef.SLAVES] = mood
	mood.wealth = 0
	var before: int = mood.rebellion
	var pace: int = stir(content, slave_share(in_regions, in_armies, people), floori(outside * 100.0 / (in_regions + in_armies)), Rebellions.boldness(content, state, player))
	mood.rebellion = mini(mood.rebellion + pace, FULL_REBELLION)
	_warn(content, events, player.id, ClassesDef.SLAVES, ALL, before, mood.rebellion, pace)


## Percent of a player's people who are slaves: [param in_regions] of the [param people] there, and those in armies.
static func slave_share(in_regions: int, in_armies: int, people: int) -> int:
	return floori((in_regions + in_armies) * 100.0 / maxi(people + in_armies, 1))


## Some of the prosperous free commoners of region [param place] become elites, where a town or citadel stands.
static func _rise(content: ContentDB, state: GameState, place: Vector2i, ruler: PlayerState) -> void:
	var rules: ClassesDef = content.classes
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	if ruler == null or not region.moods.has(ClassesDef.COMMONERS) \
			or prosperity(rules.of(ruler.faction_id, ClassesDef.COMMONERS), region.moods[ClassesDef.COMMONERS]) < rules.elite_from \
			or not can_rise(content, state, place):
		return
	var all: int = region.residents() + Population.workers_in(content, state, place.x, place.y)
	var race: String = ""
	for other: String in region.free:
		if not region.enslaves(other) and Governance.may_rise(content, ruler, other) and region.free[other] > (region.free[race] if not race.is_empty() else 0):
			race = other
	if race.is_empty() or (region.elite_people() + 1) * 100 > all * rules.elite_most:
		return
	var risen: int = mini(maxi(floori(region.free[race] * rules.elite_rise / 100.0), 1), region.free[race])
	region.free[race] -= risen
	region.elites[race] = (region.elites[race] if region.elites.has(race) else 0) + risen


## Whether one of the sites stands in region [param place] whose people can become elites.
static func can_rise(content: ContentDB, state: GameState, place: Vector2i) -> bool:
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		if content.classes.elite_sites.has(site.def_id) and site.building <= 0:
			return true
	return false


## After months without food people die: those of a region its land does not feed, and soldiers.
static func starve(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.regions:
		return events
	var rules: ClassesDef = content.classes
	var dead: Dictionary[int, Vector2i] = {}
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for index: int in map.list.size() if map != null else 0:
			var region: RegionMap.Region = map.list[index]
			region.hungry = region.hungry + 1 if region.fed < rules.starve_below and not region.ocean else 0
			if region.hungry <= rules.starve_months:
				continue
			var unfed: int = region.residents() + Population.workers_in(content, state, world, index) - region.start
			if Provision.appetite(content, state, region) > 100:
				# Those who eat more are more than the land feeds sooner.
				unfed = ceili(Provision.unfed(content, state, Vector2i(world, index), unfed + region.start) * 100.0 / Provision.appetite(content, state, region))
			var lost: int = bury(content, state, Vector2i(world, index), ceili(maxi(unfed, 0) * rules.starve_die / 100.0))
			if region.obeys >= 0 and lost > 0:
				dead[region.obeys] = (dead[region.obeys] if dead.has(region.obeys) else Vector2i.ZERO) + Vector2i(lost, 0)
	for army: ArmyState in state.owned_armies():
		if army.asleep():
			# Those who are only counted have always had enough.
			continue
		var starving: Array[UnitState] = []
		for unit: UnitState in army.units:
			unit.hungry = unit.hungry + 1 if unit.fed < rules.starve_below else 0
			var def: UnitDef = content.get_unit(unit.def_id)
			if unit.hungry > rules.starve_months and def != null and not def.commander:
				starving.append(unit)
		if starving.is_empty():
			continue
		# The weakest first.
		starving.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.hp < b.hp if a.hp != b.hp else a.id < b.id)
		var fallen: Array[UnitState] = starving.slice(0, ceili(starving.size() * rules.starve_die / 100.0))
		var living: Array[UnitState] = []
		for unit: UnitState in army.units:
			if not fallen.has(unit):
				living.append(unit)
		army.units = living
		Items.drop_from_dead(army)
		dead[army.owner] = (dead[army.owner] if dead.has(army.owner) else Vector2i.ZERO) + Vector2i(0, fallen.size())
		if army.is_empty():
			events.append(ConquestRules.leave_behind(state, army))
	for player_id: int in dead:
		events.append(GameEvent.make(GameEvent.STARVED, {"player": player_id, "people": dead[player_id].x, "soldiers": dead[player_id].y}))
	return events


## Takes up to [param number] people from region [param place], the free ones first, then workers. How many it took.
static func bury(content: ContentDB, state: GameState, place: Vector2i, number: int) -> int:
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	var left: int = number
	var homes: Array[Dictionary] = [region.free]
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		homes.append(site.workers)
	for home: Dictionary[String, int] in homes:
		for race: String in home.keys():
			var taken: int = mini(left, home[race])
			home[race] -= taken
			left -= taken
	return number - left
