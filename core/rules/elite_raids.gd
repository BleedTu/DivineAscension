class_name EliteRaids
extends RefCounted
## The elites' rebellion ([Rebellions]; numbers: data/rebellions.json, kind "elites"): they want no land, but riches.
##
## - Outbreak ([method rise]): 40% of the elites of one region, at least three, each with hired men. They leave their work, so
##   buildings lack supervisors ([Supervisors]).
## - They have no camp and hold nothing. They hide in the regions beside theirs, and are seen only from near by, or by towers
##   that see far ([method Stealth.hidden_from]).
## - Every few months each band rides out to a site of their old ruler whose guards are too weak to stop them ([method open_to]), in their
##   own region or one beside it (how strong they are they only guess until they see them, [method Director.guess]; after a year up to two away), takes goods and carries off commoners ([method _rob]), and hides again.
## - The captives are sold bit by bit, from the first month on ([method _sell]). With the gold they hire more men ([method _hire]).
## - A band beaten in battle loses everything it carries ([method drop]): the captives not sold yet go home, and the victor gets the goods.
## - They cannot win and never stop by themselves. Those who give up are elites of their region again; hired men leave.

## They stay so many tiles away from their old ruler's sites and armies when they hide, if they can.
const FAR: int = 3
## How much rather (in tiles) they hide where somebody else rules.
const ABROAD: int = 2
## They keep away from sites with stronger armies so near.
const PATROL: int = 2


## Whether [param seat] are rebelling elites.
static func runs(seat: PlayerState) -> bool:
	return seat != null and seat.rebellion != null and seat.rebellion.class_id == ClassesDef.ELITES


# --- The outbreak ---

## The region of [param player] whose elites rise up next, the unhappiest first; [constant Classes.ALL] for none.
static func ripest(content: ContentDB, state: GameState, player: int) -> Vector2i:
	var best: Vector2i = Classes.ALL
	var least: int = 101
	if not content.rebellions.kinds.has(ClassesDef.ELITES):
		return best
	for place: Vector2i in Classes.regions_of(content, state, player):
		var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
		if not region.moods.has(ClassesDef.ELITES) or region.elite_people() < content.rebellions.kinds[ClassesDef.ELITES].least:
			continue
		var mood: ClassMood = region.moods[ClassesDef.ELITES]
		if mood.rebellion >= Classes.FULL_REBELLION and mood.happiness < least:
			best = place
			least = mood.happiness
	return best


## The elites of region [param place] rise against [param player]. Returns the news.
static func rise(content: ContentDB, state: GameState, player: int, place: Vector2i) -> Array[GameEvent]:
	var kind: RebellionsDef.Kind = content.rebellions.kinds[ClassesDef.ELITES]
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	var all: int = region.elite_people()
	var count: int = mini(maxi(roundi(all * state.rng.range_int(kind.joins.x, kind.joins.y) / 100.0), kind.least), all)
	var left: int = count
	for race: String in region.elites.keys():
		var some: int = mini(region.elites[race], left)
		region.elites[race] -= some
		left -= some
	var seat: PlayerState = Rebellions._new_seat(content, state, player, place)
	var rebellion: RebellionState = Rebellions._begin(content, state, seat, player, ClassesDef.ELITES, place)
	var bands: int = mini(count, kind.bands.y)
	var spots: Array[WorldPos] = Rebellions._spread(content, state, place, [], bands)
	left = count
	for index: int in bands:
		# More elites than bands: some ride together, each with their own men.
		var riders: int = ceili(left / float(bands - index))
		left -= riders
		var band: ArmyState = Rebellions._raise(content, state, seat.id, spots[index % spots.size()], kind, 1 + riders * kind.band)
		for _more: int in riders - 1:
			band.units.append(UnitState.create(state.new_id(), content.get_unit(content.rebellions.leader)))
		band.rest(content)
		var haul: HaulState = HaulState.new()
		haul.next = state.turn + 1 + index % 3
		rebellion.hauls[band.id] = haul
	rebellion.seen = WorldPos.at(place.x, region.middle)
	rebellion.start = maxi(Rebellions.points_of(content, state, seat), 1)
	return [GameEvent.make(GameEvent.REBELLION_STARTED, {"player": player, "by": seat.id, "class": ClassesDef.ELITES, "world": place.x,
		"region": place.y, "count": count, "men": Rebellions.fighters_of(state, seat.id) - count, "bands": bands, "sites": 0, "camp": -1,
		"pos": rebellion.seen.to_dict()})]


# --- What the bands do ---

## The bands of [param seat] raid, or hide.
static func march(content: ContentDB, state: GameState, seat: PlayerState, events: Array[GameEvent]) -> void:
	var rebellion: RebellionState = seat.rebellion
	# The sites (ids) others ride to already.
	var claimed: Dictionary[int, bool] = {}
	var lands: Array[int] = hunting_grounds(content, state, seat)
	var eyes: Eyes = Eyes.of_player(content, state, seat)
	for army: ArmyState in state.armies_of(seat.id).duplicate():
		if rebellion.fleeing.has(army.id) or army.attack_target != null:
			continue
		if not rebellion.hauls.has(army.id):
			rebellion.hauls[army.id] = HaulState.new()
		var haul: HaulState = rebellion.hauls[army.id]
		var target: SiteState = null
		if state.turn >= haul.next and not RebelMoves.outmatched(content, state, seat, army):
			target = _target(content, state, seat, army, haul, lands, claimed, eyes)
		if target == null:
			_go_hide(content, state, seat, army, haul, events)
			continue
		claimed[target.id] = true
		haul.hide = Vector2i(-1, -1)
		if Rebellions._gap(target.pos.cell, army.pos.cell) > 1 and not _walk(content, state, seat, army, target.pos, events):
			# No way there: another one next month.
			haul.last = target.id
			continue
		if Rebellions._gap(target.pos.cell, army.pos.cell) > 1:
			continue
		if not open_to(content, state, seat, army, target, Eyes.of_army(content, state, army)):
			# From near by they see that it is too strong.
			haul.last = target.id
			continue
		events.append(_rob(content, state, seat, army, haul, target))
		haul.last = target.id
		haul.next = state.turn + state.rng.range_int(content.rebellions.kinds[ClassesDef.ELITES].rest.x, content.rebellions.kinds[ClassesDef.ELITES].rest.y)


## The regions (of the world of theirs) the rebels of [param seat] raid: their own, those beside it, and once they have fought for long those
## beside these too.
static func hunting_grounds(content: ContentDB, state: GameState, seat: PlayerState) -> Array[int]:
	var map: RegionMap = state.worlds[seat.rebellion.place.x].regions
	var found: Array[int] = [seat.rebellion.place.y]
	for _step: int in 2 if Rebellions.lasts(content, state, seat) else 1:
		for region: int in found.duplicate():
			for beside: int in map.neighbours_of(region):
				if not found.has(beside) and not map.list[beside].ocean:
					found.append(beside)
	return found


## The site [param army] raids: one open to it that pays most for the way, none of [param claimed], and not the one it raided last if there is
## another; null for none.
static func _target(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, haul: HaulState, lands: Array[int], claimed: Dictionary[int, bool], eyes: Eyes) -> SiteState:
	var best: SiteState = null
	var most: float = 0.0
	if army.pos.world != seat.rebellion.place.x:
		return null
	for region: int in lands:
		for site: SiteState in RegionControl.sites_in(content, state, army.pos.world, region):
			if claimed.has(site.id) or not open_to(content, state, seat, army, site, eyes):
				continue
			var def: SiteDef = content.get_site(site.def_id)
			var worth: float = (5.0 + Rebellions.worth_of(content, def) + (10.0 if def.housing > 0 else 0.0)) / (3.0 + Rebellions._gap(site.pos.cell, army.pos.cell))
			worth *= 0.1 if site.id == haul.last else 1.0
			if worth > most:
				most = worth
				best = site
	return best


## Whether [param army] can rob [param site]: it is worth it, and the troops and garrison there, behind their walls, are too weak to stop it, and no
## stronger army is near by. What [param eyes] do not see they only guess; null: they see everything.
static func open_to(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, site: SiteState, eyes: Eyes = null) -> bool:
	if not Mutiny.worth_robbing(content, state, seat, site):
		return false
	var own: float = NpcFactions.power_of(content, [army])
	var guards: float = NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, site.pos, seat.id)) + ConquestRules.garrison_power(content, state, site, seat.id)
	if eyes != null and not eyes.sees(site.pos):
		guards = Director.guess(content, state, guards, [site.id])
	if guards > 0.0 and own < guards * ConquestRules.wall_factor(content, site) * content.rebellions.odds:
		return false
	var patrols: float = 0.0
	for foe: ArmyState in state.armies_within(site.pos.world, Rect2i(site.pos.cell - Vector2i.ONE * PATROL, Vector2i.ONE * (PATROL * 2 + 1))):
		if foe.owner == seat.rebellion.against and (eyes == null or eyes.sees_army(content, state, foe)) and not foe.leaderless() and not Builders.leads(content, foe):
			patrols += NpcFactions.power_of(content, [foe])
	return patrols <= own


## [param army] takes goods from the stores of the ruler, more from a rich site, and commoners of the region, more from a settlement.
static func _rob(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, haul: HaulState, site: SiteState) -> GameEvent:
	var kind: RebellionsDef.Kind = content.rebellions.kinds[ClassesDef.ELITES]
	var holder: PlayerState = state.players[seat.rebellion.against]
	var def: SiteDef = content.get_site(site.def_id)
	var wanted: Dictionary[String, int] = {}
	for good: String in content.rebellions.plunder:
		wanted[good] = content.rebellions.plunder[good] * army.size()
	for good: String in def.income:
		wanted[good] = (wanted[good] if wanted.has(good) else 0) + def.income[good] * kind.loot_months
	var taken: Dictionary[String, int] = {}
	for good: String in wanted:
		var amount: int = mini(wanted[good], holder.resources[good] if holder.resources.has(good) else 0)
		if amount > 0:
			taken[good] = amount
			holder.resources[good] -= amount
			haul.goods[good] = (haul.goods[good] if haul.goods.has(good) else 0) + amount
	var place: Vector2i = Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell))
	var riders: int = ceili(army.size() * kind.captives * (2 if def.housing > 0 else 1) / 100.0)
	var people: int = _carry_off(content, state, haul, place, mini(riders, floori(Classes.commoners_in(content, state, place) * kind.captives_most / 100.0)))
	seat.rebellion.seen = site.pos.duplicate_pos()
	return GameEvent.make(GameEvent.REBELS_PLUNDERED, {"player": holder.id, "by": seat.id, "site": site.id, "taken": taken, "people": people, "pos": site.pos.to_dict()})


## [param count] commoners of region [param place], or as many as there are, free ones first, become captives of [param haul]. Returns how many.
static func _carry_off(content: ContentDB, state: GameState, haul: HaulState, place: Vector2i, count: int) -> int:
	var sources: Array[Dictionary] = [state.worlds[place.x].regions.list[place.y].free]
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		sources.append(site.workers)
	var by_race: Dictionary[String, int] = {}
	var left: int = count
	for source: Dictionary[String, int] in sources:
		for race: String in source.keys():
			var some: int = mini(source[race], left) if not state.worlds[place.x].regions.list[place.y].enslaves(race) else 0
			if some > 0:
				source[race] -= some
				left -= some
				by_race[race] = (by_race[race] if by_race.has(race) else 0) + some
	for race: String in by_race:
		var captives: HaulState.Captives = HaulState.Captives.new()
		captives.from = place
		captives.race = race
		captives.taken = by_race[race]
		haul.captives.append(captives)
	return count - left


## [param army] goes to a tile away from their old ruler, in a region beside theirs.
static func _go_hide(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, haul: HaulState, events: Array[GameEvent]) -> void:
	if haul.hide.x < 0 or RebelMoves.outmatched(content, state, seat, army):
		haul.hide = _hideout(content, state, seat, army)
	var goal: WorldPos = WorldPos.at(army.pos.world, haul.hide)
	if not goal.equals(army.pos) and not _walk(content, state, seat, army, goal, events):
		# As near as it gets.
		haul.hide = army.pos.cell


static func _hideout(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState) -> Vector2i:
	var place: Vector2i = seat.rebellion.place
	var map: RegionMap = state.worlds[place.x].regions
	if army.pos.world != place.x:
		return army.pos.cell
	var threats: Array[Vector2i] = []
	for site: SiteState in state.sites_of(seat.rebellion.against):
		if site.pos.world == place.x:
			threats.append(site.pos.cell)
	for foe: ArmyState in state.armies_of(seat.rebellion.against, true):
		if foe.pos.world == place.x:
			threats.append(foe.pos.cell)
	var lands: Array[int] = []
	for beside: int in map.neighbours_of(place.y):
		if not map.list[beside].ocean:
			lands.append(beside)
	if lands.is_empty():
		lands.append(place.y)
	var best: Vector2i = army.pos.cell
	var most: int = -1000000
	for region: int in lands:
		var abroad: int = ABROAD if map.list[region].obeys != seat.rebellion.against else 0
		for tile: int in map.tiles_of(region):
			var cell: Vector2i = Vector2i(tile % map.width, floori(tile / float(map.width)))
			var score: int = abroad - Rebellions._gap(cell, army.pos.cell)
			if score + FAR * 100 <= most:
				continue
			var near: int = FAR
			for threat: Vector2i in threats:
				near = mini(near, Rebellions._gap(threat, cell))
			score += near * 100
			if score > most and (cell == army.pos.cell or Rebellions._is_free(content, state, WorldPos.at(place.x, cell))):
				most = score
				best = cell
	return best


## [param army] goes toward [param goal]. False when it gets no nearer.
static func _walk(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, goal: WorldPos, events: Array[GameEvent]) -> bool:
	if army.ap <= 0:
		return true
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	var walked: Array[GameEvent] = NpcFactions.approach(content, state, seat, army, reach, RebelMoves._sorted(reach.costs), goal)
	events.append_array(walked)
	return not walked.is_empty()


# --- Each month ---

## The bands of [param seat] sell captives and hire men. Returns the news.
static func month_passed(content: ContentDB, state: GameState, seat: PlayerState) -> Array[GameEvent]:
	var news: Array[GameEvent] = []
	for army_id: int in seat.rebellion.hauls.keys():
		if state.get_army(army_id) == null:
			# Gone without a fight against anybody who could take it.
			news.append_array(drop(content, state, seat, army_id, seat.rebellion.against))
	var sold: int = 0
	for army_id: int in seat.rebellion.hauls:
		sold += _sell(content, seat.rebellion.hauls[army_id])
		_hire(content, state, seat, state.get_army(army_id), seat.rebellion.hauls[army_id])
	seat.rebellion.sold += sold
	if sold > 0:
		news.append(GameEvent.make(GameEvent.CAPTIVES_SOLD, {"player": seat.rebellion.against, "by": seat.id, "count": sold, "left": captives_of(content, seat)}))
	return news


## Sells this month's part of the captives of [param haul]. Returns how many.
static func _sell(content: ContentDB, haul: HaulState) -> int:
	var kind: RebellionsDef.Kind = content.rebellions.kinds[ClassesDef.ELITES]
	var sold: int = 0
	for some: HaulState.Captives in haul.captives:
		sold += some.sold(some.months + 1, kind.sale_months) - some.sold(some.months, kind.sale_months)
		some.months += 1
	haul.captives = haul.captives.filter(func(some: HaulState.Captives) -> bool: return some.left(kind.sale_months) > 0)
	if sold > 0:
		haul.goods[Rebellions.GOLD] = (haul.goods[Rebellions.GOLD] if haul.goods.has(Rebellions.GOLD) else 0) + sold * kind.sale_price
	return sold


## [param army] hires men with its gold while it hides, a few each month, as many as its leader can lead and the rebels can grow to.
static func _hire(content: ContentDB, state: GameState, seat: PlayerState, army: ArmyState, haul: HaulState) -> void:
	var kind: RebellionsDef.Kind = content.rebellions.kinds[ClassesDef.ELITES]
	if army == null or army.leaderless() or seat.rebellion.fleeing.has(army.id) or state.turn >= haul.next or not haul.goods.has(Rebellions.GOLD):
		return
	var room: int = floori((Rebellions.most_of(content, state, seat) - Rebellions.percent_of(content, state, seat)) * seat.rebellion.start / 100.0)
	var count: int = mini(mini(kind.hires, floori(haul.goods[Rebellions.GOLD] / float(kind.hire_price))), mini(room, Leadership.room(content, army)))
	for _i: int in count:
		army.units.append(UnitState.create(state.new_id(), content.get_unit(kind.troop_at(army.size() - 1))))
	haul.goods[Rebellions.GOLD] -= maxi(count, 0) * kind.hire_price


## Whether the rebels of [param seat] have nobody left to rob: the ruler is gone, or holds nothing anywhere near.
static func idle(content: ContentDB, state: GameState, seat: PlayerState) -> bool:
	if state.players[seat.rebellion.against].eliminated:
		return true
	for region: int in hunting_grounds(content, state, seat):
		for site: SiteState in RegionControl.sites_in(content, state, seat.rebellion.place.x, region):
			if site.owner == seat.rebellion.against:
				return false
	return true


# --- What they carry ---

## How many captives the bands of [param seat] still hold.
static func captives_of(content: ContentDB, seat: PlayerState) -> int:
	var count: int = 0
	for haul: HaulState in seat.rebellion.hauls.values():
		count += haul.people(content.rebellions.kinds[ClassesDef.ELITES].sale_months)
	return count


## The goods the bands of [param seat] carry.
static func goods_of(seat: PlayerState) -> Dictionary[String, int]:
	var all: Dictionary[String, int] = {}
	for haul: HaulState in seat.rebellion.hauls.values():
		for good: String in haul.goods:
			if haul.goods[good] > 0:
				all[good] = (all[good] if all.has(good) else 0) + haul.goods[good]
	return all


## What army [param army_id] of [param seat] carried now goes with [param to], whom its people joined.
static func hand_over(seat: PlayerState, army_id: int, to: int) -> void:
	if seat.rebellion == null or not seat.rebellion.hauls.has(army_id):
		return
	var from: HaulState = seat.rebellion.hauls[army_id]
	seat.rebellion.hauls.erase(army_id)
	if not seat.rebellion.hauls.has(to):
		seat.rebellion.hauls[to] = from
		return
	var haul: HaulState = seat.rebellion.hauls[to]
	haul.captives.append_array(from.captives)
	for good: String in from.goods:
		haul.goods[good] = (haul.goods[good] if haul.goods.has(good) else 0) + from.goods[good]


## Army [param army_id] of [param seat] loses what it carries: the captives go home, and player [param victor] (nobody: -1) gets the
## goods. Returns the news.
static func drop(content: ContentDB, state: GameState, seat: PlayerState, army_id: int, victor: int) -> Array[GameEvent]:
	if seat.rebellion == null or not seat.rebellion.hauls.has(army_id):
		return []
	var haul: HaulState = seat.rebellion.hauls[army_id]
	seat.rebellion.hauls.erase(army_id)
	var freed: int = free_captives(content, state, haul)
	var goods: Dictionary[String, int] = {}
	for good: String in haul.goods:
		if victor >= 0 and haul.goods[good] > 0:
			goods[good] = haul.goods[good]
	if victor >= 0:
		Economy.add(state.players[victor], goods)
	if freed == 0 and goods.is_empty():
		return []
	return [GameEvent.make(GameEvent.LOOT_RECOVERED, {"player": seat.rebellion.against, "by": seat.id, "victor": victor, "people": freed, "taken": goods})]


## The captives of [param haul] who are not sold go home. Returns how many.
static func free_captives(content: ContentDB, state: GameState, haul: HaulState) -> int:
	var freed: int = 0
	for some: HaulState.Captives in haul.captives:
		var left: int = some.left(content.rebellions.kinds[ClassesDef.ELITES].sale_months)
		Rebellions._add_free(state, some.from, some.race, left)
		freed += left
	haul.captives.clear()
	return freed


## Of [param units] who give up, the elites live in their region again; hired men leave.
static func go_home(content: ContentDB, state: GameState, seat: PlayerState, units: Array[UnitState]) -> void:
	var place: Vector2i = seat.rebellion.place
	var elites: Dictionary[String, int] = state.worlds[place.x].regions.list[place.y].elites
	var race: String = content.regions.people_race
	elites[race] = (elites[race] if elites.has(race) else 0) + elites_in(content, units)


static func elites_in(content: ContentDB, units: Array[UnitState]) -> int:
	return units.filter(func(unit: UnitState) -> bool: return unit.def_id == content.rebellions.leader).size()
