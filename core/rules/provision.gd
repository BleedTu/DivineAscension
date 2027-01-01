class_name Provision
extends RefCounted
## What a faction's stores feed and keep up each month, in games with regions (numbers: data/regions.json "food", and
## [member SiteDef.upkeep]):
##
## - food: the land feeds as many people of a region as it started with ([member RegionMap.Region.start]); the others eat
##   from the store of the player they obey, and so do the soldiers of every army but those who need no food. Regions
##   that obey nobody, or an NPC faction, live on the food made there and take nobody's;
## - upkeep: sites that need workers take a little of another good from whoever holds them;
## - wages: soldiers want gold ([method Classes.wage_of]).
##
## The player sets how much each gets ("percent" of what it needs) and who comes first when the store does not reach
## ("rank"): for all armies, all regions and all buildings ([constant ARMIES], [constant REGIONS], [constant UPKEEP]), and
## apart from those for one army, region or kind of building ([SetShareCommand], [member PlayerState.shares]).
##
## Nobody feels it at once. How well fed people and soldiers are ([member RegionMap.Region.fed], [member UnitState.fed])
## moves a step a month toward what they got, and counts from the next month on: for births ([method growth_percent]),
## work ([method work_percent]), damage in battle ([method damage_percent]) and healing (none below 100).

const ARMIES: String = "armies"
const REGIONS: String = "regions"
const UPKEEP: String = "upkeep"
## The one claim for gold: it cannot be set ([SetTaxCommand] lowers it).
const WAGES: String = "wages"
## Who gets theirs first when there is too little.
const FIRST: int = 0
const EQUAL: int = 1
const LAST: int = 2
## In a setting: as set for all of them.
const AS_ALL: int = -1

## What one army, region or kind of building asks of the store. Amounts are in hundredths.
class Claim:
	var key: String = ""
	var army: ArmyState = null
	## (world, region); (-1, -1) for others.
	var place: Vector2i = Vector2i(-1, -1)
	var region: RegionMap.Region = null
	## The sites of one kind, and the good they take.
	var sites: Array[SiteState] = []
	var good: String = "food"
	## What it takes at 100 percent, and on top at the most it can be set to.
	var need: int = 0
	var extra: int = 0
	var most: int = 100
	var percent: int = 100
	var rank: int = EQUAL
	var given: int = 0

	## What it takes as it is set.
	func cost() -> int:
		if percent <= 100 or extra == 0:
			return floori(need * mini(percent, 100) / 100.0)
		return need + floori(extra * (percent - 100) / float(most - 100))

	## The percent of its need that [member given] is.
	func got() -> int:
		if need == 0 and percent <= 100:
			return 100
		if given >= cost():
			return percent
		if given <= need:
			return floori(given * 100.0 / need) if need > 0 else 100
		return 100 + floori((given - need) * float(most - 100) / extra)

	func short() -> bool:
		return given < cost()

## Everything one player's stores give this month.
class Plan:
	var player: int = -1
	var food: Array[Claim] = []
	var upkeep: Array[Claim] = []
	## The wages of the soldiers, if they want any ([Classes]).
	var wages: Array[Claim] = []
	## Whole goods taken from the store.
	var taken: Dictionary[String, int] = {}

	## What everyone asks for as they are set, whether the store reaches or not, in whole goods.
	func asked() -> Dictionary[String, int]:
		var total: Dictionary[String, int] = {}
		for claim: Claim in food + upkeep + wages:
			total[claim.good] = (total[claim.good] if total.has(claim.good) else 0) + claim.cost()
		for good: String in total:
			total[good] = ceili(total[good] / 100.0)
		return total

	## What [param claims] take of [param good], in whole goods.
	static func sum(claims: Array[Claim], good: String) -> int:
		var total: int = 0
		for claim: Claim in claims:
			total += claim.given if claim.good == good else 0
		return ceili(total / 100.0)


## Whether anyone eats and anything needs upkeep: in games whose regions have people, all but NPC factions.
static func active(state: GameState, player: PlayerState) -> bool:
	return state.regions and not player.npc and not player.eliminated


## What [param key] is set to for [param player]: (percent, rank), each from the setting for all of them where it has none
## of its own.
static func setting(player: PlayerState, key: String) -> Vector2i:
	var all: String = all_of(key)
	var found: Vector2i = player.shares[all] if player.shares.has(all) else Vector2i(100, EQUAL)
	if key != all and player.shares.has(key):
		var own: Vector2i = player.shares[key]
		found = Vector2i(own.x if own.x != AS_ALL else found.x, own.y if own.y != AS_ALL else found.y)
	return found


## Which setting covers [param key]: [constant ARMIES], [constant REGIONS] or [constant UPKEEP]; "" for no such key.
static func all_of(key: String) -> String:
	if key == ARMIES or key.begins_with("army:"):
		return ARMIES
	if key == REGIONS or key.begins_with("region:"):
		return REGIONS
	return UPKEEP if key == UPKEEP or key.begins_with("upkeep:") else ""


static func army_key(army_id: int) -> String:
	return "army:%d" % army_id


static func region_key(world: int, region: int) -> String:
	return "region:%d:%d" % [world, region]


static func upkeep_key(def_id: String) -> String:
	return "upkeep:%s" % def_id


## The most percent [param key] can be set to.
static func most_of(content: ContentDB, key: String) -> int:
	match all_of(key):
		ARMIES:
			return content.regions.food_army_most
		REGIONS:
			return content.regions.food_people_most
	return 100


## What the stores of every player give this month as they are now, income in. Make them before the people multiply, then
## [method apply] them.
static func plans(content: ContentDB, state: GameState) -> Array[Plan]:
	var found: Array[Plan] = []
	if not state.regions:
		return found
	var obeying: Dictionary[int, Array] = _regions_by_player(content, state)
	for player: PlayerState in state.players:
		if active(state, player):
			found.append(_plan(content, state, player, obeying[player.id] if obeying.has(player.id) else [], player.resources))
	return found


## What the stores of [param player] will give at the end of this month, with the month's income.
static func forecast(content: ContentDB, state: GameState, player: PlayerState) -> Plan:
	if not active(state, player):
		return Plan.new()
	var stock: Dictionary[String, int] = player.resources.duplicate()
	var income: Dictionary[String, int] = Economy.income_of(content, state, player.id)
	for resource_id: String in income:
		stock[resource_id] = (stock[resource_id] if stock.has(resource_id) else 0) + income[resource_id]
	var obeying: Dictionary[int, Array] = _regions_by_player(content, state)
	return _plan(content, state, player, obeying[player.id] if obeying.has(player.id) else [], stock)


## The regions (world, region) whose people obey each player.
static func _regions_by_player(content: ContentDB, state: GameState) -> Dictionary[int, Array]:
	var found: Dictionary[int, Array] = {}
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for region: int in map.list.size() if map != null else 0:
			var commander: int = Population.commander_of(content, state, world, region) if not map.list[region].ocean else GameState.NOBODY
			if commander < 0:
				continue
			if not found.has(commander):
				found[commander] = []
			found[commander].append(Vector2i(world, region))
	return found


static func _plan(content: ContentDB, state: GameState, player: PlayerState, obeying: Array, stock: Dictionary[String, int]) -> Plan:
	var plan: Plan = Plan.new()
	plan.player = player.id
	var rules: RegionsDef = content.regions
	for army: ArmyState in state.armies_of(player.id, true):
		if army.band != null:
			# Caravans live on what they cut.
			continue
		var claim: Claim = _claim(content, player, army_key(army.id))
		claim.army = army
		var eaters: int = 0
		for squad: ArmyState.Squad in army.squads():
			eaters += squad.count * _soldier_eats(content, squad.def_id) if kind_eats(content, squad.def_id) else 0
		claim.need = floori(eaters / float(rules.food_soldiers))
		claim.extra = floori(claim.need * rules.food_army_extra / 100.0)
		if eaters > 0:
			plan.food.append(claim)
	for place: Vector2i in obeying:
		var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
		var claim: Claim = _claim(content, player, region_key(place.x, place.y))
		claim.place = place
		claim.region = region
		var people: int = region.residents() + Population.workers_in(content, state, place.x, place.y)
		claim.need = governed_need(content, state, place, people)
		claim.extra = floori(people * 100.0 / rules.food_people_extra)
		plan.food.append(claim)
	var kinds: Dictionary[String, Array] = {}
	for site: SiteState in state.sites_of(player.id):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or def.upkeep.is_empty() or Population.on(state, site.pos.world) == null or not Population.works(content, state, site):
			continue
		if not kinds.has(def.id):
			kinds[def.id] = []
		kinds[def.id].append(site)
	for def_id: String in kinds:
		for good: String in content.get_site(def_id).upkeep:
			var claim: Claim = _claim(content, player, upkeep_key(def_id))
			claim.good = good
			claim.sites.assign(kinds[def_id])
			claim.need = content.get_site(def_id).upkeep[good] * claim.sites.size() * 100
			plan.upkeep.append(claim)
	var owed: int = Classes.wages_of(content, state, player.id)
	if owed > 0:
		var claim: Claim = Claim.new()
		claim.key = WAGES
		claim.good = Classes.GOLD
		claim.need = floori(owed * (100 - Classes.tax_of(content, player, ClassesDef.SOLDIERS)) / 100.0)
		plan.wages.append(claim)
	# Wages go first, then what buildings take: only food is eaten, and no building takes food.
	for claims: Array[Claim] in [plan.wages, plan.upkeep, plan.food]:
		var goods: PackedStringArray = PackedStringArray()
		for claim: Claim in claims:
			if not goods.has(claim.good):
				goods.append(claim.good)
		for good: String in goods:
			var before: int = plan.taken[good] if plan.taken.has(good) else 0
			_share(claims, good, maxi((stock[good] if stock.has(good) else 0) - before, 0) * 100)
			plan.taken[good] = before + Plan.sum(claims, good)
	return plan


static func _claim(content: ContentDB, player: PlayerState, key: String) -> Claim:
	var claim: Claim = Claim.new()
	var chosen: Vector2i = setting(player, key)
	claim.key = key
	claim.most = most_of(content, key)
	claim.percent = mini(chosen.x, claim.most)
	claim.rank = chosen.y
	return claim


## Gives those of [param claims] that ask for [param good] their part of [param pool]: rank by rank, and all of one rank
## the same share when it does not reach.
static func _share(claims: Array[Claim], good: String, pool: int) -> void:
	for rank: int in [FIRST, EQUAL, LAST]:
		var asked: int = 0
		for claim: Claim in claims:
			asked += claim.cost() if claim.good == good and claim.rank == rank else 0
		var left: int = pool
		for claim: Claim in claims:
			if claim.good == good and claim.rank == rank:
				claim.given = claim.cost() if asked <= pool else floori(claim.cost() * float(pool) / asked)
				left -= claim.given
		pool = left


## Hundredths of food the people of [param region] need each month beyond what its land gives, when [param people] live
## there.
static func need_of(content: ContentDB, region: RegionMap.Region, people: int) -> int:
	return floori(maxi(people - region.start, 0) * 100.0 / content.regions.food_people)


## The same where a player governs: some races eat more ([member RaceDef.eats_people]).
static func governed_need(content: ContentDB, state: GameState, place: Vector2i, people: int) -> int:
	return floori(unfed(content, state, place, people) * 100.0 / content.regions.food_people)


## How many meals [param people] living in region [param place] do not get there: what the land does not give, less what
## caravans brought ([Caravans]).
static func unfed(content: ContentDB, state: GameState, place: Vector2i, people: int) -> int:
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	var brought: int = Caravans.fed_percent(content, state, place.x, place.y)
	var missing: int = maxi(ceili(people * appetite(content, state, region) / 100.0) - from_land(content, state, region), 0)
	return ceili(missing * (100 - maxi(brought, 0)) / 100.0)


## How many meals the land of [param region] gives.
static func from_land(content: ContentDB, state: GameState, region: RegionMap.Region) -> int:
	if appetite(content, state, region) == 100:
		return region.start
	return floori(region.start * content.races[Population.main_race(region)].land_feeds / 100.0)


## How much the people of [param region] eat, in percent of what humans do. Those who live as they always did, under nobody who governs, find
## what they need themselves.
static func appetite(content: ContentDB, state: GameState, region: RegionMap.Region) -> int:
	var race: String = Population.main_race(region)
	if region.obeys < 0 or region.obeys >= state.players.size() or not active(state, state.players[region.obeys]) or not content.races.has(race):
		return 100
	return content.races[race].eats_people


## The same for a soldier of kind [param unit_id].
static func _soldier_eats(content: ContentDB, unit_id: String) -> int:
	var race: RaceDef = content.race_of(content.get_unit(unit_id))
	return race.eats_soldiers if race != null else 100


## Whether [param unit] needs food: not spirits, angels, demons and the like.
static func eats(content: ContentDB, unit: UnitState) -> bool:
	return kind_eats(content, unit.def_id)


static func kind_eats(content: ContentDB, unit_id: String) -> bool:
	var def: UnitDef = content.get_unit(unit_id)
	if def == null:
		return false
	for tag: String in def.tags:
		if content.regions.food_fasting.has(tag):
			return false
	return true


## Pays for [param meals] ([method plans]) and moves everyone's hunger a step; then the regions that live on their own.
static func apply(content: ContentDB, state: GameState, meals: Array[Plan]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var step: int = content.regions.food_change
	var fed: Dictionary[Vector2i, bool] = {}
	for plan: Plan in meals:
		Economy.pay(state.players[plan.player], plan.taken)
		var hungry: Dictionary = {"player": plan.player, "armies": 0, "regions": 0}
		for claim: Claim in plan.food:
			var got: int = claim.got()
			if claim.army != null:
				for unit: UnitState in claim.army.units:
					if eats(content, unit):
						unit.fed = toward(unit.fed, got, step)
			else:
				claim.region.fed = toward(claim.region.fed, got, step)
				fed[claim.place] = true
			if claim.short():
				var who: String = "armies" if claim.army != null else "regions"
				hungry[who] = DictRead.get_int(hungry, who) + 1
		var kept: Dictionary[int, int] = {}
		for claim: Claim in plan.upkeep:
			for site: SiteState in claim.sites:
				kept[site.id] = mini(kept[site.id] if kept.has(site.id) else 100, claim.got())
				site.kept = kept[site.id]
		var unpaid: Dictionary[String, int] = {}
		for claim: Claim in plan.upkeep:
			if claim.short():
				unpaid[claim.good] = (unpaid[claim.good] if unpaid.has(claim.good) else 0) + claim.sites.size()
		if DictRead.get_int(hungry, "armies") + DictRead.get_int(hungry, "regions") > 0:
			events.append(GameEvent.make(GameEvent.FOOD_SHORT, hungry))
		for good: String in unpaid:
			events.append(GameEvent.make(GameEvent.UPKEEP_SHORT, {"player": plan.player, "good": good, "sites": unpaid[good]}))
		var player: PlayerState = state.players[plan.player]
		player.paid = plan.wages[0].got() if not plan.wages.is_empty() else 100
		player.wages = plan.wages[0].given if not plan.wages.is_empty() else 0
		if player.paid < 100:
			events.append(GameEvent.make(GameEvent.WAGES_SHORT, {"player": plan.player, "percent": player.paid}))
		_forget_gone(state, player)
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for region: int in map.list.size() if map != null else 0:
			if not map.list[region].ocean and not fed.has(Vector2i(world, region)):
				var brought: int = Caravans.fed_percent(content, state, world, region)
				map.list[region].fed = toward(map.list[region].fed, brought if brought >= 0 else own_food(content, state, world, region), step)
	return events


## Drops the settings of armies that are gone.
static func _forget_gone(state: GameState, player: PlayerState) -> void:
	for key: String in player.shares.keys():
		if key.begins_with("army:") and state.get_army(key.trim_prefix("army:").to_int()) == null:
			player.shares.erase(key)


## How many percent of what its people need is made in [param region] itself: what those who obey nobody live on.
static func own_food(content: ContentDB, state: GameState, world: int, region: int) -> int:
	var lives: RegionMap.Region = state.worlds[world].regions.list[region]
	var need: int = need_of(content, lives, lives.residents() + Population.workers_in(content, state, world, region))
	if need == 0:
		return 100
	var made: int = 0
	for site: SiteState in RegionControl.paying_sites(content, state, world, region):
		var def: SiteDef = content.get_site(site.def_id)
		if not def.income.has("food") and def.fishing == 0:
			continue
		var income: Dictionary[String, int] = WorldRules.site_income(content, state, site)
		made += income["food"] if income.has("food") else 0
	return mini(floori(made * 10000.0 / need), 100)


static func toward(from: int, goal: int, step: int) -> int:
	return clampi(goal, from - step, from + step)


## How many percent of the usual births people have who are fed [param fed] percent: none from half on down.
static func growth_percent(fed: int) -> int:
	return fed if fed >= 100 else maxi((fed - 50) * 2, 0)


## How many percent of the usual workers make: all of it down to half the food, half of it without any.
static func work_percent(fed: int) -> int:
	return mini(50 + fed, 100)


## How many percent of the usual damage soldiers deal: three quarters without any food.
static func damage_percent(fed: int) -> int:
	return fed if fed >= 100 else 75 + floori(fed / 4.0)


## How many percent of what it makes [param site] makes now: hungry or unhappy workers make less, elites more
## ([Classes]), one without its supervisors ([Supervisors]) or its upkeep much less.
static func output_percent(content: ContentDB, state: GameState, site: SiteState) -> int:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null or def.workers <= 0:
		return 100
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	if region == null:
		return 100
	return floori(work_percent(region.fed) * (50 + floori(site.kept / 2.0)) * Classes.work_percent(content, state, site, region)
		* Supervisors.percent(content, state, site) / 1000000.0)


## How well fed the soldiers of [param army] are on average; 100 for those who need no food.
static func fed_of(content: ContentDB, army: ArmyState) -> int:
	var sum: int = 0
	var eaters: int = 0
	for unit: UnitState in army.units:
		if eats(content, unit):
			sum += unit.fed
			eaters += 1
	return roundi(sum / float(eaters)) if eaters > 0 else 100
