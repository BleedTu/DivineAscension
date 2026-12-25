class_name Director
extends RefCounted
## The Game Director: the mind behind all groups that no player leads. It knows everything, but does not tell them: they have their own eyes
## ([Eyes]) and their memory. It has three tasks.
##
## **It whispers.** To a group that does not know where to go it names a rough area, now and then a wrong one ([method whisper]); of a strength
## nobody saw it gives a guess ([method guess]). Only what they should know it tells them plainly: their home, places they have raided, a large
## city, an order of their lord, and who took their camp. It also gives them their pace ([method tiles_of]): who knows little rests or
## strolls, who knows where to go marches. (data/rules.json "minds", [MindsDef])
##
## **It paces.** For each human player it keeps in mind how much trouble they had ([DirectorState]). Trouble may build up; at its peak they get
## a breather; left in peace too long, they are found more easily. It decides how many bands may be after a player at once ([method room_for]),
## keeps them from all going for the same place, and matches the party to the place ([method weight]). (data/rules.json "director",
## [DirectorDef])
##
## **It rewards, hardly.** Who beat something strong finds an item at a site a little more likely for a while ([method luck_of]).
##
## What it may not do: make anything out of nothing; touch the dice of a battle or a number the players are shown; help or hurt anybody for
## how rich they are (it looks at what happened to them); more than double or halve a chance. A band that sees a player's village with its own
## eyes goes for it, breather or not.

## Tiles a month for a group that marches: no limit but its movement.
const ALL: int = 1000
## It loses its way this month and goes somewhere.
const ASTRAY: int = -1
## From this many units on a raiding party is a large one ([method weight]).
const LARGE_PARTY: int = 8
## A battle was hard when the beaten were at least so strong, compared with the victor.
const BRAVE: float = 0.9
## Tiles looked at for one a whisper can name.
const TRIES: int = 12


## A tile near [param truth] ([member MindsDef.blur]) for a group at [param from]; now and then ([member MindsDef.wrong]) one as far away
## somewhere else. [param precise]: right beside it and never wrong. Only tiles whose terrain has a price in [param costs] and that can be reached count; [param truth] itself when there is no other.
static func whisper(content: ContentDB, state: GameState, from: WorldPos, truth: WorldPos, costs: Dictionary[String, int],
		precise: bool = false) -> WorldPos:
	var map: WorldMap = state.worlds[truth.world]
	var blur: Vector2i = content.minds.blur if not precise else Vector2i(0, 1)
	var away: int = maxi(absi(truth.cell.x - from.cell.x), absi(truth.cell.y - from.cell.y))
	var wrong: bool = not precise and _chance(state, content.minds.wrong)
	for _try: int in TRIES:
		var cell: Vector2i = truth.cell
		if wrong:
			cell = from.cell + Vector2i(state.rng.range_int(-away, away), state.rng.range_int(-away, away))
		else:
			var off: int = state.rng.range_int(blur.x, blur.y)
			cell += Vector2i(state.rng.range_int(-off, off), state.rng.range_int(-off, off))
		if map.in_bounds(cell) and cell != from.cell and costs.has(map.terrain_at(cell)) and costs[map.terrain_at(cell)] > 0 \
				and Landmass.joined(content, map, costs, from.cell, cell):
			return WorldPos.at(truth.world, cell)
	return truth.duplicate_pos()


## About how strong something is that nobody of theirs sees: [param truth], up to [member MindsDef.guess] percent off. The same all month for
## the same [param salt].
static func guess(content: ContentDB, state: GameState, truth: float, salt: Array) -> float:
	var off: int = content.minds.guess
	return truth * (100 + state.rng.derived(["guess", state.turn] + salt).range_int(-off, off)) / 100.0


## How many tiles a group that knows [param known] ([constant MindsDef.NOTHING] and so on) walks this month at most: 0 when it rests,
## [constant ALL] when it marches, [constant ASTRAY] when it loses its way. [param own]: paces of its kind, before the common ones.
static func tiles_of(content: ContentDB, state: GameState, known: String, own: Dictionary[String, MindsDef.Pace] = {}) -> int:
	var pace: MindsDef.Pace = own[known] if own.has(known) else content.minds.paces[known]
	var roll: int = state.rng.range_int(1, 100)
	if roll <= pace.rest:
		return 0
	if roll <= pace.rest + pace.little:
		return little(content, state)
	return ASTRAY if roll <= pace.rest + pace.little + pace.astray else ALL


## The tiles of a little walk.
static func little(content: ContentDB, state: GameState) -> int:
	return state.rng.range_int(content.minds.little.x, content.minds.little.y)


static func _chance(state: GameState, percent: int) -> bool:
	return percent > 0 and state.rng.range_int(1, 100) <= percent


# --- Pacing ---

## What the raiding bands are after while they decide a month.
class Plan:
	## Player id -> how many are after them; site id -> how many are after it.
	var after: Dictionary[int, int] = {}
	var aimed: Dictionary[int, int] = {}


	## A band is after [param site] now.
	func add(site: SiteState) -> void:
		aimed[site.id] = (aimed[site.id] if aimed.has(site.id) else 0) + 1
		if site.owner >= 0:
			after[site.owner] = (after[site.owner] if after.has(site.owner) else 0) + 1


## What the raiding bands are after now ([member BandState.mark]).
static func plan_of(state: GameState) -> Plan:
	var plan: Plan = Plan.new()
	for army: ArmyState in state.armies_of(GameState.NEUTRAL, true):
		if army.band != null and army.band.errand == BandState.RAID and army.band.aim() != null:
			var site: SiteState = state.get_site(army.band.mark)
			if site != null:
				plan.add(site)
	return plan


## What it remembers of player [param player_id]; null for those it does not pace: AI rivals, NPC factions and nobody. Asking changes nothing:
## before the first month is over there is nothing to remember yet.
static func memory_of(state: GameState, player_id: int) -> DirectorState:
	if player_id < 0 or player_id >= state.players.size():
		return null
	var player: PlayerState = state.players[player_id]
	if player.is_ai or player.npc or player.eliminated:
		return null
	return player.director if player.director != null else DirectorState.new()


## How many bands may be after player [param player_id] at once now: more as the game goes on and their realm grows, half as many under
## pressure, none new in a breather, one more when it was calm for too long.
static func room_for(content: ContentDB, state: GameState, player_id: int) -> int:
	var memory: DirectorState = memory_of(state, player_id)
	var def: DirectorDef = content.director
	if memory == null:
		# AI rivals: only never too many at once.
		return Director.ALL if player_id < 0 or state.players[player_id].npc else def.bands_most
	if memory.breather > 0:
		return 0
	var room: int = def.bands_first + floori(state.turn / float(def.bands_months)) + floori(state.sites_of(player_id).size() / float(def.bands_sites))
	if too_calm(content, state, player_id):
		room += 1
	room = mini(room, def.bands_most)
	return ceili(room / 2.0) if memory.pressure * 2 >= def.peak else room


## Whether the Director sends one more band after player [param player_id].
static func has_room(content: ContentDB, state: GameState, plan: Plan, player_id: int) -> bool:
	return (plan.after[player_id] if plan.after.has(player_id) else 0) < room_for(content, state, player_id)


## How gladly it sends a band of [param units] units and [param strength] to [param site], which [param need] is enough to take: 1 as it is,
## 0 not at all. Large parties rather where they are needed, small ones where nobody stops them; fewer where others go already, more to who
## was left in peace too long, and rather where no strong army of theirs is near.
static func weight(content: ContentDB, state: GameState, plan: Plan, site: SiteState, units: int, strength: float, need: float) -> float:
	if not has_room(content, state, plan, site.owner):
		return 0.0
	var share: float = clampf(need / maxf(strength, 1.0), 0.0, 1.0)
	var fit: float = lerpf(0.5, 1.5, share) if units >= LARGE_PARTY else lerpf(1.25, 0.75, share)
	if too_calm(content, state, site.owner):
		fit *= content.director.likelier / 100.0
	if _watched(content, state, site, strength):
		fit *= content.director.rarer / 100.0
	return fit * (content.director.crowd / 100.0 if plan.aimed.has(site.id) else 1.0)


## Whether an army under a commander that a band of [param strength] would run from is near [param site], so near that it would see it.
static func _watched(content: ContentDB, state: GameState, site: SiteState, strength: float) -> bool:
	var near: int = content.sight_army
	for army: ArmyState in state.armies_within(site.pos.world, Rect2i(site.pos.cell - Vector2i(near, near), Vector2i.ONE * (near * 2 + 1))):
		if army.owner == site.owner and not army.leaderless() and NpcFactions.power_of(content, [army]) > strength * content.minds.flees:
			return true
	return false


## Whether player [param player_id] has been left in peace for too long.
static func too_calm(content: ContentDB, state: GameState, player_id: int) -> bool:
	var memory: DirectorState = memory_of(state, player_id)
	return memory != null and memory.breather <= 0 and memory.calm >= content.director.calm


## The chance [param chance] (percent a month) that the camp at [param camp], whose raiders hear [param hears] tiles far, sends some:
## likelier when a player near has been left in peace for too long, rarer when all those near need a breather.
static func chance_of(content: ContentDB, state: GameState, camp: WorldPos, hears: int, chance: int) -> int:
	var near: int = 0
	var resting: int = 0
	for player: PlayerState in state.players:
		var memory: DirectorState = memory_of(state, player.id)
		if memory == null or (memory.breather <= 0 and memory.calm < content.director.calm):
			continue
		for site: SiteState in state.sites_of(player.id):
			if site.pos.world == camp.world and maxi(absi(site.pos.cell.x - camp.cell.x), absi(site.pos.cell.y - camp.cell.y)) <= hears:
				near += 1
				resting += 1 if memory.breather > 0 else 0
				break
	if near == 0:
		return chance
	return roundi(chance * (content.director.rarer if resting == near else content.director.likelier) / 100.0)


## How many percent points likelier player [param player_id] finds an item at a site: hardly any, and only for a while after they beat
## something strong.
static func luck_of(content: ContentDB, state: GameState, player_id: int) -> int:
	var memory: DirectorState = memory_of(state, player_id)
	return content.director.luck if memory != null and memory.luck > 0 else 0


## The month is over: [param events] tell what happened to each human player.
static func month_passed(content: ContentDB, state: GameState, events: Array[GameEvent]) -> void:
	for player: PlayerState in state.players:
		var memory: DirectorState = memory_of(state, player.id)
		if memory == null:
			continue
		player.director = memory
		var def: DirectorDef = content.director
		var trouble: int = _trouble_of(content, state, player.id, events)
		memory.pressure = clampi(memory.pressure - def.eases + trouble, 0, 100)
		# A battle is no trouble when they began it, but it is not calm either.
		memory.calm = memory.calm + 1 if trouble == 0 and not events.any(func(event: GameEvent) -> bool: return _fought(event, player.id)) else 0
		if memory.breather > 0:
			memory.breather -= 1
			if memory.breather == 0:
				memory.breather = -def.between
		elif memory.breather < 0:
			memory.breather += 1
		elif memory.pressure >= def.peak:
			memory.breather = state.rng.range_int(def.breather.x, def.breather.y)
		memory.luck = maxi(memory.luck - 1, 0)
		if events.any(func(event: GameEvent) -> bool: return _was_brave(content, event, player.id)):
			memory.luck = def.luck_months


static func _trouble_of(content: ContentDB, state: GameState, player_id: int, events: Array[GameEvent]) -> int:
	var total: int = Rebellions.all_against(state, player_id).size() * _weighs(content, DirectorDef.REBELLION)
	for event: GameEvent in events:
		var data: Dictionary = event.data
		match event.type:
			GameEvent.SITE_RAIDED:
				total += _weighs(content, DirectorDef.RAID) if DictRead.get_int(data, "owner", -1) == player_id else 0
			GameEvent.REBELS_PLUNDERED:
				total += _weighs(content, DirectorDef.PLUNDERED) if DictRead.get_int(data, "player", -1) == player_id else 0
			GameEvent.SITE_CAPTURED:
				total += _weighs(content, DirectorDef.SITE_LOST) if DictRead.get_int(data, "from", -1) == player_id else 0
			GameEvent.FOOD_SHORT:
				total += _weighs(content, DirectorDef.HUNGER) if DictRead.get_int(data, "player", -1) == player_id else 0
			GameEvent.ARMY_DESTROYED:
				total += _weighs(content, DirectorDef.BEATEN) if DictRead.get_int(data, "owner", -1) == player_id else 0
			GameEvent.BATTLE:
				# Battles they began themselves are no trouble.
				total += _weighs(content, DirectorDef.ATTACKED) if _owner_on(data, Battle.DEFENDER) == player_id else 0
	return total


static func _fought(event: GameEvent, player_id: int) -> bool:
	return event.type == GameEvent.BATTLE and (_owner_on(event.data, Battle.ATTACKER) == player_id or _owner_on(event.data, Battle.DEFENDER) == player_id)


static func _weighs(content: ContentDB, trouble: String) -> int:
	return content.director.weighs[trouble] if content.director.weighs.has(trouble) else 0


static func _owner_on(battle: Dictionary, side: int) -> int:
	var owners: Array = DictRead.get_array(battle, "owners")
	return roundi(DictRead.to_float(owners[side], -99.0)) if side < owners.size() else -99


## Whether player [param player_id] won the battle [param event] against somebody about as strong as they or stronger.
static func _was_brave(content: ContentDB, event: GameEvent, player_id: int) -> bool:
	if event.type != GameEvent.BATTLE:
		return false
	var winner: int = DictRead.get_int(event.data, "winner", -1)
	if winner < 0 or _owner_on(event.data, winner) != player_id:
		return false
	var power: Array[float] = [0.0, 0.0]
	for unit: Dictionary in DictRead.get_dict_array(event.data, "units"):
		var def: UnitDef = content.get_unit(DictRead.get_string(unit, "def"))
		var side: int = DictRead.get_int(unit, "side")
		if def != null and side >= 0 and side < 2:
			power[side] += def.power()
	return power[1 - winner] >= power[winner] * BRAVE
