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

## One building it could put up.
class Spot:
	var pos: WorldPos
	var building: SiteDef
	var region: int = -1
	var value: float = 0.0


## It lowers a tax by this much where a class is less happy than [constant TOO_UNHAPPY], and raises it, up to
## [constant MOST_TAX], where it is happier than [constant CONTENT].
const TAX_STEP: int = 10
const TOO_UNHAPPY: int = 45
const CONTENT: int = 58
const MOST_TAX: int = 70


## Taxes its classes as high as they bear, but never its soldiers, and gives its people a ruler when theirs is dead: the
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
	var regions: Array[Vector2i] = Classes.regions_of(core.content, state, player_id)
	for class_id: String in [ClassesDef.LEADERS, ClassesDef.ELITES, ClassesDef.COMMONERS]:
		var places: Array[Vector2i] = regions
		if class_id == ClassesDef.LEADERS:
			places = [Classes.ALL]
		# Their happiness on average, by how many they are.
		var felt: int = 0
		var heads: int = 0
		for place: Vector2i in places:
			var moods: Dictionary[String, ClassMood] = state.worlds[place.x].regions.list[place.y].moods if place != Classes.ALL else player.moods
			if moods.has(class_id):
				var here: int = Classes.count(core.content, state, player_id, class_id, place, regions)
				felt += moods[class_id].happiness * here
				heads += here
		var tax: int = Classes.tax_of(core.content, player, class_id)
		var wanted: int = tax
		if heads > 0 and felt < TOO_UNHAPPY * heads:
			wanted = maxi(tax - TAX_STEP, 0)
		elif heads > 0 and felt > CONTENT * heads:
			wanted = mini(tax + TAX_STEP, maxi(MOST_TAX, tax))
		if wanted != tax:
			events.append_array(core.submit(SetTaxCommand.create(player_id, class_id, wanted)).events)
	return events


## Lets a settlement grow in every region that is nearly full, the cheapest one it can.
static func make_room(core: GameCore, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for place: Vector2i in Classes.regions_of(core.content, core.state, player_id):
		if Housing.of(core.content, core.state, place).percent_later() < FULL:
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
			if (best == null or gold < least) and order.validate(core.content, core.state).ok:
				best = order
				least = gold
		if best != null:
			events.append_array(core.submit(best).events)
	return events


## What the larger building it wants most costs, while it cannot pay for it, and how much a gold piece spent on it is
## worth: [method saving] keeps that back unless something new is worth more.
static var _larger_cost: Dictionary[String, int] = {}
static var _larger_rate: float = 0.0


## Enlarges the one of its buildings that gains most for its price, once it has troops: only where enough people stay
## free and the region has elites left to supervise it, and some gold stays in the purse.
static func enlarge(core: GameCore, player_id: int) -> Array[GameEvent]:
	_larger_cost = {}
	_larger_rate = 0.0
	if _troops(core, player_id) < TROOPS_FIRST:
		return []
	var state: GameState = core.state
	var income: Dictionary[String, int] = {}
	var best: GrowCommand = null
	for place: Vector2i in Classes.regions_of(core.content, state, player_id):
		var idle: int = Supervisors.idle(core.content, state, place)
		for site: SiteState in RegionControl.sites_in(core.content, state, place.x, place.y):
			var def: SiteDef = core.content.get_site(site.def_id)
			if site.owner != player_id or def == null or def.grows == null or def.workers <= 0 or site.growing > 0 or site.building > 0:
				continue
			var larger: SiteDef = core.content.get_site(def.grows.into)
			if not can_spare(core, site.pos, larger.workers - site.worker_count()) or idle + Supervisors.at(core.content, state, site) < larger.supervisors:
				continue
			var more: Dictionary[String, int] = larger.income.duplicate()
			for resource_id: String in def.income:
				more[resource_id] -= def.income[resource_id]
			if income.is_empty():
				income = left_over(core, player_id)
			var rate: float = _worth_of(core, player_id, more, income) * RegionControl.goods_of(state, player_id, site) / 100.0 / _gold_of(def.grows.cost)
			if rate > _larger_rate:
				_larger_rate = rate
				_larger_cost = def.grows.cost.duplicate()
				best = GrowCommand.create(player_id, site.id)
	if best == null:
		return []
	_larger_cost["gold"] = (_larger_cost["gold"] if _larger_cost.has("gold") else 0) + PURSE
	if not Economy.can_afford(state.players[player_id], _larger_cost) or not best.validate(core.content, state).ok:
		return []
	_larger_cost = {}
	_larger_rate = 0.0
	return core.submit(best).events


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
		if runs_out(stock, income, resource_id):
			needed *= SHORTAGE
		worth += goods[resource_id] * 3.0 * core.content.resource_value(resource_id) * needed
	return worth


static func _troops(core: GameCore, player_id: int) -> int:
	var troops: int = 0
	for army: ArmyState in core.state.armies_of(player_id, true):
		troops += army.units.size()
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
## building where enough people stay free.
static func spots(core: GameCore, player_id: int) -> Array[Spot]:
	var found: Array[Spot] = []
	var state: GameState = core.state
	var content: ContentDB = core.content
	var income: Dictionary[String, int] = {}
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
				if building.build != null and can_spare(core, WorldPos.at(world, map.list[region].middle), building.workers) \
						and (building.build.full == 0 or Housing.of(content, state, Vector2i(world, region)).percent_later() >= FULL):
					_add_best_tiles(core, player_id, world, region, building, income, found)
	return found


static func _add_best_tiles(core: GameCore, player_id: int, world: int, region: int, building: SiteDef,
		income: Dictionary[String, int], found: Array[Spot]) -> void:
	var state: GameState = core.state
	var map: RegionMap = state.worlds[world].regions
	var best: Array[Vector2i] = []
	for tile: int in map.tiles_of(region):
		var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
		if not building.build.terrain.has(state.worlds[world].terrain_at(cell)):
			continue
		# (control, tile): the strongest first, the first of them when equal.
		var rated: Vector2i = Vector2i(map.share_at(player_id, tile), -tile)
		if best.size() == TILES_EACH and rated <= best[-1]:
			continue
		if state.site_at(WorldPos.at(world, cell)) != null:
			continue
		best.append(rated)
		best.sort()
		best.reverse()
		if best.size() > TILES_EACH:
			best.pop_back()
	var stock: Dictionary[String, int] = state.players[player_id].resources
	var worth: float = _worth_of(core, player_id, building.income, income)
	if building.housing > 0:
		worth += clampf((Housing.of(core.content, state, Vector2i(world, region)).percent_later() - FULL) * ROOM_WORTH, 0.0, MOST_ROOM_WORTH)
	if building.supervisors > 0 and Supervisors.idle(core.content, state, Vector2i(world, region)) < building.supervisors:
		worth *= core.content.classes.unsupervised / 100.0
	for resource_id: String in building.upkeep:
		# A building it cannot keep up makes half.
		if runs_out(stock, income, resource_id):
			worth *= 0.5
	worth -= _worth_of(core, player_id, building.upkeep, income)
	if worth <= 0.0:
		return
	for rated: Vector2i in best:
		var spot: Spot = Spot.new()
		spot.pos = WorldPos.at(world, Vector2i(-rated.y % map.width, floori(float(-rated.y) / map.width)))
		spot.building = building
		spot.region = region
		# Its own site adds to its control of the tile.
		spot.value = worth * mini(rated.x + core.content.regions.held, 100) / 100.0
		found.append(spot)


## Whether [param stock] of [param resource_id] will be gone within [constant FORESIGHT] months with [param income].
static func runs_out(stock: Dictionary[String, int], income: Dictionary[String, int], resource_id: String) -> bool:
	return (stock[resource_id] if stock.has(resource_id) else 0) + (income[resource_id] if income.has(resource_id) else 0) * FORESIGHT < 0


## What [param player_id] keeps back when it recruits, once it has troops: the price of the building it wants most, or
## of enlarging one when that brings more for its gold.
static func saving(core: GameCore, player_id: int, wanted: Array[Spot]) -> Dictionary[String, int]:
	var best: Spot = null
	for spot: Spot in wanted:
		if best == null or spot.value > best.value:
			best = spot
	if (best == null and _larger_cost.is_empty()) or _troops(core, player_id) < TROOPS_FIRST:
		return {}
	if best == null or best.value / _gold_of(best.building.build.cost) < _larger_rate:
		return _larger_cost
	return best.building.build.cost


## Those of [param wanted] that [param player_id] can pay for after [param claimed] (the prices of what its armies are on
## their way to build), and not in a region [param taken] already.
static func affordable(core: GameCore, player_id: int, wanted: Array[Spot], claimed: Dictionary[String, int], taken: PackedInt32Array) -> Array[Spot]:
	var found: Array[Spot] = []
	for spot: Spot in wanted:
		var price: Dictionary[String, int] = claimed.duplicate()
		for resource_id: String in spot.building.build.cost:
			price[resource_id] = (price[resource_id] if price.has(resource_id) else 0) + spot.building.build.cost[resource_id]
		if not taken.has(spot.region) and Economy.can_afford(core.state.players[player_id], price):
			found.append(spot)
	return found
