class_name LandPlanner
extends RefCounted
## What the AI player does with the people of its regions ([Population]): which sites it opens and closes, what it
## builds where, and how many it leaves to multiply rather than train.
##
## It keeps [constant KEPT_FREE] percent of a region's people free, builds what it earns least of, and in danger
## closes the sites around its home to recruit their workers. Its armies eat first, and a good its stores will run out of
## ([Provision]) is worth more to it. Everything goes through ordinary commands.

## Percent of a region's people it leaves free when it builds, opens a site or recruits.
const KEPT_FREE: int = 50
## The best tiles of a region it looks at for each building.
const TILES_EACH: int = 3
## How little of a resource it earns makes it worth more: the worth of its goods grows by up to this many times.
const LACK: float = 2.0
## With this much of a resource in stock, more of it is worth half.
const PLENTY: float = 200.0
## A good its store will run out of within this many months is worth this many times more.
const FORESIGHT: int = 12
const SHORTAGE: float = 4.0
## With fewer troops than this it recruits before it saves for a building.
const TROOPS_FIRST: int = 20
## Fewer free people than this at a threatened home: its sites close.
const TOO_FEW: int = 15
## Gold it keeps when it enlarges a building.
const PURSE: int = 30

## It makes room for its people where a region is this full, in percent of its places ([Housing]); a new hamlet there is
## worth this much more for every percent above, up to a limit.
const FULL: int = 90
const ROOM_WORTH: float = 2.0
const MOST_ROOM_WORTH: float = 120.0
## It builds towers that need soldiers ([Garrisons]) once it has this many troops, one at a time and one a region; the lookout and
## recruits there are worth this much beside the control.
const TROOPS_FOR_TOWER: int = 40
const TOWER_WORTH: float = 60.0

## One building it could put up, or enlarge.
class Spot:
	var pos: WorldPos
	## What will stand there.
	var building: SiteDef
	## The site to enlarge; 0 for a new building.
	var site_id: int = 0
	var cost: Dictionary[String, int] = {}
	var months: int = 1
	var region: int = -1
	var value: float = 0.0

	## Its value for each gold piece.
	func rate() -> float:
		return value / LandPlanner._gold_of(cost)


## It lowers a tax by this much where a class is less happy than [constant TOO_UNHAPPY], and raises it, up to
## [constant MOST_TAX], where it is happier than [constant CONTENT].
const TAX_STEP: int = 10
const TOO_UNHAPPY: int = 50
const CONTENT: int = 58
const MOST_TAX: int = 70
## Rebellion from this percent on anywhere: it lowers the tax of the class, however happy the others are.
const RESTLESS: int = 15
## With this much gold it needs no higher taxes.
const RICH: int = 1500
## Rebels this strong, in percent of what they started with, get what they want.
const TOO_STRONG: int = 150
## With fewer leaders than this it spares those who rebelled.
const FEW_LEADERS: int = 2


## Taxes its classes as high as they bear, and lower where rebellion grows, but never its soldiers, and gives its people a ruler when theirs is dead: the
## commander whose word counts most, the more experienced of two.
static func rule_people(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var state: GameState = core.state
	var player: PlayerState = state.players[player_id]
	if player.ruler == 0:
		var best: UnitState = null
		for leader: UnitState in Classes.leaders_of(core.content, state, player_id):
			var rated: Vector2i = Vector2i(core.content.get_unit(leader.def_id).command_rank, leader.xp)
			if best == null or rated > Vector2i(core.content.get_unit(best.def_id).command_rank, best.xp):
				best = leader
		if best != null:
			events.append_array(core.submit(ChooseRulerCommand.create(player_id, best.id)).events)
	events.append_array(_answer_rebels(core, player_id))
	for prisoner: UnitState in player.prisoners.duplicate():
		# It spares them only when it has hardly anybody else to lead its troops.
		var spare: bool = Classes.leaders_of(core.content, state, player_id).size() < FEW_LEADERS and Usurpers.court_of(core.content, state, player_id) != null
		events.append_array(core.submit(JudgeCommand.create(player_id, prisoner.id, spare)).events)
	var regions: Array[Vector2i] = Classes.regions_of(core.content, state, player_id)
	for class_id: String in [ClassesDef.LEADERS, ClassesDef.ELITES, ClassesDef.COMMONERS]:
		var places: Array[Vector2i] = regions
		if class_id == ClassesDef.LEADERS:
			places = [Classes.ALL]
		# Their happiness on average, by how many they are.
		var felt: int = 0
		var heads: int = 0
		var restless: bool = false
		for place: Vector2i in places:
			var moods: Dictionary[String, ClassMood] = state.worlds[place.x].regions.list[place.y].moods if place != Classes.ALL else player.moods
			if moods.has(class_id):
				var here: int = Classes.count(core.content, state, player_id, class_id, place, regions)
				felt += moods[class_id].happiness * here
				heads += here
				restless = restless or (moods[class_id].rebellion >= RESTLESS * 100 and moods[class_id].happiness < core.content.classes.calm)
		var tax: int = Classes.tax_of(core.content, player, class_id)
		var wanted: int = tax
		if restless or (heads > 0 and felt < TOO_UNHAPPY * heads):
			wanted = maxi(tax - TAX_STEP, 0)
		elif heads > 0 and felt > CONTENT * heads and (player.resources["gold"] if player.resources.has("gold") else 0) < RICH:
			wanted = mini(tax + TAX_STEP, maxi(MOST_TAX, tax))
		if wanted != tax:
			events.append_array(core.submit(SetTaxCommand.create(player_id, class_id, wanted)).events)
	return events


## The price of the settlement it would let grow if it could pay: the cheapest in a region that is nearly full. It saves
## for that, and goods it lacks for it are worth more. Set by [method make_room] each turn.
static var _home_cost: Dictionary[String, int] = {}
## The dock where it wants a ship built ([method SeaPlanner.ship_wanted]); null for none. Set by [method spots] each turn.
static var _ship_dock: SiteState = null


## Gives in to rebels who have grown to [constant TOO_STRONG] percent or fought for long, the oldest first, when it can pay
## without emptying its stores.
static func _answer_rebels(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for seat: PlayerState in Rebellions.all_against(core.state, player_id):
		if seat.rebellion.strength < TOO_STRONG and not (Usurpers.runs(seat) and seat.rebellion.holding > 0) and not Rebellions.lasts(core.content, core.state, seat):
			continue
		var twice: Dictionary[String, int] = Rebellions.price_of(core.content, core.state, seat)
		for good: String in twice:
			twice[good] *= 2
		if (not twice.is_empty() or Usurpers.runs(seat)) and Economy.can_afford(core.state.players[player_id], twice):
			events.append_array(core.submit(GiveInCommand.create(player_id, seat.id)).events)
	return events


## Lets a settlement grow in every region that is nearly full or was promised it, the cheapest one it can.
static func make_room(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	_home_cost = {}
	for place: Vector2i in Classes.regions_of(core.content, core.state, player_id):
		var moods: Dictionary[String, ClassMood] = core.state.worlds[place.x].regions.list[place.y].moods
		var promised: bool = moods.has(ClassesDef.COMMONERS) and moods[ClassesDef.COMMONERS].promised > 0
		if Housing.of(core.content, core.state, place).percent_later() < FULL and not promised:
			continue
		var best: GrowCommand = null
		var least: int = 0
		for site: SiteState in RegionControl.sites_in(core.content, core.state, place.x, place.y):
			var def: SiteDef = core.content.get_site(site.def_id)
			if site.owner != player_id or def == null or def.grows == null or def.housing <= 0:
				continue
			if site.growing > 0:
				continue
			var order: GrowCommand = GrowCommand.create(player_id, site.id)
			var gold: int = def.grows.cost["gold"] if def.grows.cost.has("gold") else 0
			if order.validate(core.content, core.state).ok:
				if best == null or gold < least:
					best = order
					least = gold
			elif site.building == 0 and not Economy.can_afford(core.state.players[player_id], def.grows.cost) \
					and Housing.people_in(core.content, core.state, place) >= def.grows.people \
					and (_home_cost.is_empty() or gold < _home_cost["gold"]):
				_home_cost = def.grows.cost.duplicate()
				_home_cost["gold"] = gold
		if best != null:
			events.append_array(core.submit(best).events)
	return events


## The gold in [param price], at least 1.
static func _gold_of(price: Dictionary[String, int]) -> float:
	return maxf(price["gold"] if price.has("gold") else 0, 1.0)


## How much [param goods] every month are worth to [param player_id]: more what it earns and has little of.
static func _worth_of(core: GameCore, player_id: int, goods: Dictionary[String, int], income: Dictionary[String, int]) -> float:
	var worth: float = 0.0
	var stock: Dictionary[String, int] = core.state.players[player_id].resources
	for resource_id: String in goods:
		var earned: int = income[resource_id] if income.has(resource_id) else 0
		var needed: float = (1.0 + LACK * 10.0 / (10.0 + maxi(earned, 0))) * PLENTY / (PLENTY + maxi(stock[resource_id] if stock.has(resource_id) else 0, 0))
		if runs_out(stock, income, resource_id) or _lacks_for_homes(stock, resource_id):
			needed *= SHORTAGE
		worth += goods[resource_id] * 3.0 * core.content.resource_value(resource_id) * needed
	return worth


## Whether [param stock] has too little of [param resource_id] to let a settlement grow.
static func _lacks_for_homes(stock: Dictionary[String, int], resource_id: String) -> bool:
	return _home_cost.has(resource_id) and (stock[resource_id] if stock.has(resource_id) else 0) < _home_cost[resource_id]


static func _troops(core: GameCore, player_id: int) -> int:
	var troops: int = 0
	for army: ArmyState in core.state.armies_of(player_id, true):
		troops += army.size()
	return troops


## Its armies eat before its people.
static func feed_armies_first(core: GameCore, player_id: int) -> Array[GameEvent]:
	if core.state.players[player_id].shares.has(Provision.ARMIES):
		return []
	return core.submit(SetShareCommand.create(player_id, Provision.ARMIES, 100, Provision.FIRST)).events


## What [param player_id] earns each month after what its people, armies and buildings take.
static func left_over(core: GameCore, player_id: int) -> Dictionary[String, int]:
	var left: Dictionary[String, int] = Economy.income_of(core.content, core.state, player_id)
	var asked: Dictionary[String, int] = Provision.forecast(core.content, core.state, core.state.players[player_id]).asked()
	for resource_id: String in asked:
		left[resource_id] = (left[resource_id] if left.has(resource_id) else 0) - asked[resource_id]
	return left


## Opens the closed sites it has people for; at a home in danger it closes them all instead.
static func open_sites(core: GameCore, player_id: int, threatened: bool) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var state: GameState = core.state
	var home: SiteState = state.get_site(state.players[player_id].home_site)
	for site: SiteState in state.sites_of(player_id):
		var def: SiteDef = core.content.get_site(site.def_id)
		var region: RegionMap.Region = Population.region_at(state, site.pos)
		if region == null or def == null or def.workers <= 0:
			continue
		var closed: bool = Population.is_closed(core.content, state, site)
		var at_home: bool = home != null and region == Population.region_at(state, home.pos)
		var order: WorkCommand = null
		if threatened and at_home:
			if not closed and region.free_people() < TOO_FEW:
				order = WorkCommand.create(player_id, site.id, false)
		elif closed and can_spare(core, site.pos, def.workers):
			order = WorkCommand.create(player_id, site.id, true)
		if order != null and order.validate(core.content, state).ok:
			events.append_array(core.submit(order).events)
	return events


## Whether enough of the people at [param pos] stay free when [param count] of them are taken; always where sites and
## recruits need no people.
static func can_spare(core: GameCore, pos: WorldPos, count: int) -> bool:
	var region: RegionMap.Region = Population.region_at(core.state, pos)
	if region == null:
		return true
	var index: int = core.state.worlds[pos.world].regions.region_at(pos.cell)
	var free: int = region.free_people()
	var all: int = free + Population.workers_in(core.content, core.state, pos.world, index)
	return (free - count) * 100 >= all * KEPT_FREE


## Everything worth building in the regions whose people obey [param player_id], money aside: the best tiles for each
## building where enough people stay free, and once it has troops the buildings worth enlarging.
static func spots(core: GameCore, player_id: int) -> Array[Spot]:
	var found: Array[Spot] = []
	var state: GameState = core.state
	var content: ContentDB = core.content
	var income: Dictionary[String, int] = {}
	var enlarges: bool = _troops(core, player_id) >= TROOPS_FIRST
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		if map == null:
			continue
		if income.is_empty():
			income = left_over(core, player_id)
		for region: int in map.list.size():
			if not map.is_present(player_id, region) or map.list[region].ocean \
					or Population.commander_of(content, state, world, region) != player_id:
				continue
			for building: SiteDef in content.sites.values():
				if building.thralls != null or building.market:
					# Markets are another matter ([TradePlanner]).
					continue
				if building.build != null and building.crew > 0:
					_add_tower(core, player_id, Vector2i(world, region), building, income, found)
				elif building.build != null and can_spare(core, WorldPos.at(world, map.list[region].middle), building.workers) \
						and (building.build.full == 0 or Housing.of(content, state, Vector2i(world, region)).percent_later() >= FULL):
					_add_best_tiles(core, player_id, world, region, building, income, found)
			if enlarges:
				_add_larger(core, player_id, Vector2i(world, region), income, found)
	SeaPlanner.add_dock(core, player_id, found)
	SeaPlanner.add_fishers(core, player_id, income, found)
	TradePlanner.add_market(core, player_id, found)
	_ship_dock = SeaPlanner.ship_wanted(core, player_id)
	return found


## The buildings of region [param place] worth enlarging: only where enough people stay free and elites are left to
## supervise the larger one.
static func _add_larger(core: GameCore, player_id: int, place: Vector2i, income: Dictionary[String, int], found: Array[Spot]) -> void:
	var idle: int = Supervisors.idle(core.content, core.state, place)
	for site: SiteState in RegionControl.sites_in(core.content, core.state, place.x, place.y):
		var def: SiteDef = core.content.get_site(site.def_id)
		if site.owner != player_id or def == null or def.grows == null or def.workers <= 0 or site.growing > 0 or site.building > 0:
			continue
		var larger: SiteDef = core.content.get_site(def.grows.into)
		if not can_spare(core, site.pos, larger.workers - site.worker_count()) or idle + Supervisors.at(core.content, core.state, site) < larger.supervisors:
			continue
		var more: Dictionary[String, int] = WorldRules.income_on(core.content, core.state, larger, site.pos)
		var now: Dictionary[String, int] = WorldRules.income_on(core.content, core.state, def, site.pos)
		for resource_id: String in now:
			more[resource_id] = (more[resource_id] if more.has(resource_id) else 0) - now[resource_id]
		var spot: Spot = Spot.new()
		spot.pos = site.pos
		spot.building = larger
		spot.site_id = site.id
		spot.cost = def.grows.cost
		spot.months = maxi(def.grows.months, 1)
		spot.region = place.y
		spot.value = _worth_of(core, player_id, more, income) * RegionControl.goods_of(core.content, core.state, player_id, site) / 100.0
		if spot.value > 0.0:
			found.append(spot)


## Whether [param player] has everything but the gold for [param price], which it can save for.
static func _has_goods(player: PlayerState, price: Dictionary[String, int]) -> bool:
	for resource_id: String in price:
		if resource_id != "gold" and (player.resources[resource_id] if player.resources.has(resource_id) else 0) < price[resource_id]:
			return false
	return true


## The best tile of region [param place] for tower [param building]: where it strengthens the control of sites that pay most. Only
## with the stone in stock, and when no tower waits for its soldiers.
static func _add_tower(core: GameCore, player_id: int, place: Vector2i, building: SiteDef, income: Dictionary[String, int], found: Array[Spot]) -> void:
	var state: GameState = core.state
	var content: ContentDB = core.content
	var force: Vector2i = content.regions.force_of(building.id)
	if force.x <= 0 or _troops(core, player_id) < TROOPS_FOR_TOWER or not _has_goods(state.players[player_id], building.build.cost):
		return
	var map: RegionMap = state.worlds[place.x].regions
	for site: SiteState in state.sites_of(player_id):
		var def: SiteDef = content.get_site(site.def_id)
		if def.crew > 0 and (Garrisons.staying(state, site) < def.crew or (site.pos.world == place.x and map.region_at(site.pos.cell) == place.y)):
			return
	# The sites it could reach, what they pay, and how much control is still missing there.
	var near: Array[Vector2i] = []
	var gains: Array[Vector3] = []
	var around: Array[int] = [place.y]
	around.append_array(map.neighbours_of(place.y))
	for region: int in around:
		for site: SiteState in RegionControl.paying_sites(content, state, place.x, region):
			var parts: RegionControl.Parts = RegionControl.parts_at(content, state, player_id, place.x, site.pos.cell, null, false)
			near.append(site.pos.cell)
			gains.append(Vector3(_worth_of(core, player_id, content.get_site(site.def_id).income, income), parts.total(), parts.fort))
	var best: Spot = Spot.new()
	for tile: int in map.tiles_of(place.y):
		var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
		if not building.build.terrain.has(state.worlds[place.x].terrain_at(cell)) or state.site_at(WorldPos.at(place.x, cell)) != null:
			continue
		var worth: float = TOWER_WORTH
		for index: int in near.size():
			var there: float = force.x * maxf(1.0 - Vector2(near[index] - cell).length() / (force.y + 1.0), 0.0)
			worth += gains[index].x * clampf(there - gains[index].z, 0.0, 100.0 - gains[index].y) / 100.0
		if worth > best.value:
			best.value = worth
			best.pos = WorldPos.at(place.x, cell)
	if best.pos == null:
		return
	best.building = building
	best.cost = building.build.cost
	best.months = maxi(building.build.months, 1)
	best.region = place.y
	found.append(best)


static func _add_best_tiles(core: GameCore, player_id: int, world: int, region: int, building: SiteDef,
		income: Dictionary[String, int], found: Array[Spot]) -> void:
	var state: GameState = core.state
	var map: RegionMap = state.worlds[world].regions
	# (control times what the ground gives, tile, the ground's percent): the best first, the first of them when equal.
	var best: Array[Vector3i] = []
	var most: int = core.content.ground_least + 8 * core.content.ground_each if Yields.matters(building) else 100
	for tile: int in map.tiles_of(region):
		var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
		if not building.build.terrain.has(state.worlds[world].terrain_at(cell)):
			continue
		# Its own site adds to its control of the tile.
		var control: int = mini(map.share_at(player_id, tile) + core.content.regions.held, 100)
		if best.size() == TILES_EACH and control * most <= best[-1].x:
			continue
		var pos: WorldPos = WorldPos.at(world, cell)
		if state.site_at(pos) != null:
			continue
		var ground: int = Yields.percent(core.content, state, pos, building)
		best.append(Vector3i(control * ground, -tile, ground))
		best.sort()
		best.reverse()
		if best.size() > TILES_EACH:
			best.pop_back()
	var stock: Dictionary[String, int] = state.players[player_id].resources
	var made: float = _worth_of(core, player_id, building.income, income)
	var room: float = 0.0
	if building.housing > 0:
		room = clampf((Housing.of(core.content, state, Vector2i(world, region)).percent_later() - FULL) * ROOM_WORTH, 0.0, MOST_ROOM_WORTH)
	if building.supervisors > 0 and Supervisors.idle(core.content, state, Vector2i(world, region)) < building.supervisors:
		made *= core.content.classes.unsupervised / 100.0
	for resource_id: String in building.upkeep:
		# A building it cannot keep up makes half.
		if runs_out(stock, income, resource_id):
			made *= 0.5
	room -= _worth_of(core, player_id, building.upkeep, income)
	for rated: Vector3i in best:
		var worth: float = made * rated.z / 100.0 + room
		if worth <= 0.0:
			continue
		var spot: Spot = Spot.new()
		spot.pos = WorldPos.at(world, Vector2i(-rated.y % map.width, floori(float(-rated.y) / map.width)))
		spot.building = building
		spot.cost = building.build.cost
		spot.months = maxi(building.build.months, 1)
		spot.region = region
		spot.value = worth * rated.x / rated.z / 100.0
		found.append(spot)


## Whether [param stock] of [param resource_id] will be gone within [constant FORESIGHT] months with [param income].
static func runs_out(stock: Dictionary[String, int], income: Dictionary[String, int], resource_id: String) -> bool:
	return (stock[resource_id] if stock.has(resource_id) else 0) + (income[resource_id] if income.has(resource_id) else 0) * FORESIGHT < 0


## What [param player_id] keeps back when it recruits, once it has troops: the price of a builder when it has none, else of
## what brings most for its gold and of the homes it wants.
static func saving(core: GameCore, player_id: int, wanted: Array[Spot]) -> Dictionary[String, int]:
	if _troops(core, player_id) < TROOPS_FIRST:
		return {}
	if wanted.is_empty():
		return _home_cost
	if _builders(core, player_id).is_empty():
		var unit: UnitDef = _builder_kind(core, player_id)
		return unit.cost if unit != null else {}
	var best: Spot = null
	for spot: Spot in wanted:
		if best == null or spot.rate() > best.rate():
			best = spot
	var kept: Dictionary[String, int] = best.cost.duplicate()
	for resource_id: String in _home_cost:
		kept[resource_id] = maxi(kept[resource_id] if kept.has(resource_id) else 0, _home_cost[resource_id])
	var ship: Dictionary[String, int] = _ship_cost(core, player_id)
	for resource_id: String in ship:
		kept[resource_id] = maxi(kept[resource_id] if kept.has(resource_id) else 0, ship[resource_id])
	var caravan: Dictionary[String, int] = TradePlanner.saves_for(core, player_id)
	for resource_id: String in caravan:
		kept[resource_id] = maxi(kept[resource_id] if kept.has(resource_id) else 0, caravan[resource_id])
	var tribute: Dictionary[String, int] = PiratePlanner.saves_for(core, player_id)
	for resource_id: String in tribute:
		kept[resource_id] = maxi(kept[resource_id] if kept.has(resource_id) else 0, tribute[resource_id])
	return kept


## The price of the ship [param player_id] saves for: it does once it has the wood and iron for it, and only the gold is missing.
static func _ship_cost(core: GameCore, player_id: int) -> Dictionary[String, int]:
	if _ship_dock == null or _ship_dock.owner != player_id:
		return {}
	var cost: Dictionary[String, int] = SeaPlanner.ship_at(core, player_id, _ship_dock).cost
	return cost if _has_goods(core.state.players[player_id], cost) else ({} as Dictionary[String, int])


# --- Builders ([Builders]) ---

## It wants one more builder for every so many regions, up to a limit.
const REGIONS_PER_BUILDER: int = 2
const MOST_BUILDERS: int = 3
## Enemies who can walk and are this close to a builder send them home, unless stronger troops of its own stand there.
const DANGER_RANGE: int = 2


static func _builders(core: GameCore, player_id: int) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	for army: ArmyState in core.state.armies_of(player_id):
		if Builders.leads(core.content, army):
			found.append(army)
	return found


## The builder [param player_id] can recruit, or null.
static func _builder_kind(core: GameCore, player_id: int) -> UnitDef:
	var faction: FactionDef = core.content.get_faction(core.state.players[player_id].faction_id)
	for unit_id: String in faction.recruits if faction != null else PackedStringArray():
		var unit: UnitDef = core.content.get_unit(unit_id)
		if unit != null and unit.builder:
			return unit
	return null


## Recruits a builder at [param home] when [param player_id] has too few for its regions, something to build and enough
## people; the first before anything else, others once it has troops.
static func raise_builder(core: GameCore, player_id: int, home: SiteState, wanted: Array[Spot]) -> Array[GameEvent]:
	var unit: UnitDef = _builder_kind(core, player_id)
	var have: int = _builders(core, player_id).size()
	var regions: int = Classes.regions_of(core.content, core.state, player_id).size()
	# Rich, it keeps one more.
	var more: int = 1 if (core.state.players[player_id].resources["gold"] if core.state.players[player_id].resources.has("gold") else 0) >= RICH else 0
	if unit == null or wanted.is_empty() or have >= mini(1 + floori(regions / float(REGIONS_PER_BUILDER)), MOST_BUILDERS) + more \
			or (have > 0 and _troops(core, player_id) < TROOPS_FIRST) or not can_spare(core, home.pos, unit.people):
		return []
	var order: RecruitCommand = RecruitCommand.create(player_id, home.id, unit.id)
	return core.submit(order).events if order.validate(core.content, core.state).ok else ([] as Array[GameEvent])


## Gives every builder of [param player_id] their orders: away from enemies, on with unfinished work, else to the best of
## [param wanted] it can pay for, or toward the best of all while it saves.
static func direct_builders(core: GameCore, player_id: int, wanted: Array[Spot]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var state: GameState = core.state
	var claimed: Dictionary[String, int] = {}
	var taken: Dictionary[Vector3i, bool] = {}
	var free: Array[ArmyState] = []
	for army: ArmyState in _builders(core, player_id):
		var site: SiteState = state.site_at(army.pos)
		if _in_danger(core, player_id, army.pos):
			var home: SiteState = state.get_site(state.players[player_id].home_site)
			if home != null and home.owner == player_id:
				events.append_array(_walk(core, army, Pathfinder.node(home.pos), _far(core, army)))
		elif site != null and site.owner == player_id and Builders.work_at(core.content, site) and not taken.has(Pathfinder.node(site.pos)):
			taken[Pathfinder.node(site.pos)] = true
		else:
			free.append(army)
	var dock: SiteState = _ship_dock if _ship_dock != null and _can_pay_ship(core, player_id) else null
	for army: ArmyState in free:
		if dock != null and army == free[0]:
			events.append_array(SeaPlanner.build_ship(core, army, dock))
			continue
		events.append_array(_employ(core, player_id, army, wanted, claimed, taken))
	return events


## Whether [param player_id] can pay for the ship it wants.
static func _can_pay_ship(core: GameCore, player_id: int) -> bool:
	return Economy.can_afford(core.state.players[player_id], SeaPlanner.ship_at(core, player_id, _ship_dock).cost)


## Finds work for builder [param army]; [param claimed] is what the others are on their way to pay, [param taken] where
## they work or go.
static func _employ(core: GameCore, player_id: int, army: ArmyState, wanted: Array[Spot], claimed: Dictionary[String, int],
		taken: Dictionary[Vector3i, bool]) -> Array[GameEvent]:
	var state: GameState = core.state
	var far: Pathfinder.Reach = _far(core, army)
	var pace: float = maxi(army.max_ap(core.content), 1)
	var target: Vector3i = far.start
	var best_score: float = 0.0
	for site: SiteState in state.sites_of(player_id):
		var node: Vector3i = Pathfinder.node(site.pos)
		if Builders.work_at(core.content, site) and not taken.has(node) and _distance(far, node) >= 0 and not _in_danger(core, player_id, site.pos):
			var score: float = 1.0 / (1.0 + _distance(far, node))
			if score > best_score:
				best_score = score
				target = node
	var job: Spot = null
	if best_score == 0.0:
		var hoped: Spot = null
		for spot: Spot in wanted:
			var node: Vector3i = Pathfinder.node(spot.pos)
			if taken.has(node) or _distance(far, node) < 0 or _in_danger(core, player_id, spot.pos):
				continue
			if hoped == null or spot.rate() > hoped.rate():
				hoped = spot
			var score: float = spot.value / (_distance(far, node) / pace + spot.months)
			if score > best_score and _can_pay(core, player_id, spot, claimed):
				best_score = score
				job = spot
		if job == null and hoped == null:
			return []
		target = Pathfinder.node((job if job != null else hoped).pos)
	taken[target] = true
	var events: Array[GameEvent] = _walk(core, army, target, far)
	if job == null:
		return events
	if Pathfinder.node(army.pos) == target:
		var order: Command = GrowCommand.create(player_id, job.site_id)
		if job.site_id == 0:
			order = BuildCommand.create(player_id, army.id, job.building.id)
		if order.validate(core.content, state).ok:
			events.append_array(core.submit(order).events)
			return events
	for resource_id: String in job.cost:
		claimed[resource_id] = (claimed[resource_id] if claimed.has(resource_id) else 0) + job.cost[resource_id]
	return events


## Whether [param player_id] can pay for [param spot] after [param claimed]; enlarging leaves some gold in the purse.
static func _can_pay(core: GameCore, player_id: int, spot: Spot, claimed: Dictionary[String, int]) -> bool:
	var price: Dictionary[String, int] = claimed.duplicate()
	for resource_id: String in spot.cost:
		price[resource_id] = (price[resource_id] if price.has(resource_id) else 0) + spot.cost[resource_id]
	# What it saves for homes stays, unless this makes homes or a good it lacks for them, or is a tower, which costs little gold.
	var stock: Dictionary[String, int] = core.state.players[player_id].resources
	var helps: bool = spot.building.housing > 0 or spot.building.crew > 0
	for resource_id: String in spot.building.income:
		helps = helps or _lacks_for_homes(stock, resource_id)
	for resource_id: String in _home_cost if not helps else ({} as Dictionary[String, int]):
		price[resource_id] = (price[resource_id] if price.has(resource_id) else 0) + _home_cost[resource_id]
	var ship: Dictionary[String, int] = _ship_cost(core, player_id) if not helps else ({} as Dictionary[String, int])
	for resource_id: String in ship:
		price[resource_id] = (price[resource_id] if price.has(resource_id) else 0) + ship[resource_id]
	if spot.site_id != 0:
		price["gold"] = (price["gold"] if price.has("gold") else 0) + PURSE
	return Economy.can_afford(core.state.players[player_id], price)


## Steps to [param node]; 0 where the builder stands, -1 when there is no way.
static func _distance(far: Pathfinder.Reach, node: Vector3i) -> int:
	return 0 if node == far.start else far.cost_to(node)


## How far [param army] gets in the next months.
static func _far(core: GameCore, army: ArmyState) -> Pathfinder.Reach:
	var graph: Pathfinder.Graph = MovementRules.graph_of(core.content, core.state)
	graph.costs = Traits.walk_costs(core.content, army)
	var here: Vector3i = Pathfinder.node(army.pos)
	var horizon: int = maxi(army.max_ap(core.content), 1) * ConquestBot.SEARCH_MONTHS
	return Pathfinder.reachable(graph, here, horizon, MovementRules.blocked_for(core.content, core.state, army.owner, MovementRules.around(graph, here, horizon)))


## Walks [param army] along its way to [param target] as far as it gets this month.
static func _walk(core: GameCore, army: ArmyState, target: Vector3i, far: Pathfinder.Reach) -> Array[GameEvent]:
	if target == far.start or far.cost_to(target) < 0 or army.ap <= 0:
		return []
	var reach: Pathfinder.Reach = core.reach_of(army.id)
	var goal: Vector3i = far.start
	for step: Vector3i in far.path_to(target):
		if reach.can_reach(step):
			goal = step
	if goal == far.start:
		return []
	return core.submit(MoveCommand.create(army.owner, army.id, Pathfinder.pos_of(goal))).events


## Whether enemies who can walk (rivals and bands) are near [param pos], stronger than [param player_id]'s troops there.
static func _in_danger(core: GameCore, player_id: int, pos: WorldPos) -> bool:
	var threat: float = 0.0
	var guard: float = 0.0
	for army: ArmyState in core.state.armies_on(pos.world):
		var gap: Vector2i = (army.pos.cell - pos.cell).abs()
		if maxi(gap.x, gap.y) > DANGER_RANGE:
			continue
		if army.owner == player_id:
			guard += ConquestBot.army_power(core.content, army) if gap == Vector2i.ZERO and not Builders.leads(core.content, army) else 0.0
		elif (army.owner >= 0 or army.band != null) and Relations.can_attack(core.content, core.state, army.owner, player_id) \
				and not Stealth.hidden_from(core.content, core.state, player_id, army):
			threat += ConquestBot.army_power(core.content, army)
	return threat > guard
