class_name Leviathan
extends RefCounted
## The one Leviathan of a game ([LeviathanDef], [LeviathanState]): a living city that swims. Only while [member GameState.roaming] is on.
##
## - On the map it is a site with a way in, like a gate; inside it is a small world of its own, some tiles of flesh with walls around them. The
##   way moves with it.
## - Wild it hibernates in the deep and drifts a tile now and then. In the deep it looks like ruins; whoever steps on it knows what it is, and on the
##   surface everybody does ([method seen_as]).
## - It is tamed with captives, or slaves by those who keep none, which angers all their slaves. From a number on each offering may be the one,
##   likelier the more it got, and in the end for certain ([method feed]). Whoever is at the wild beast without captives may be eaten.
## - Its owner lets it swim beneath the sea or on the surface ([method swim], [method turn_over]) and go on land from it and back. From outside
##   nobody can harm it. Whoever is alone inside with an army when a month ends, has it.
## - It needs much food each month, or fewer captives. Starving it eats the people inside, then it breaks free; what is built inside stays.
## - On the surface it swallows ships of its owner's enemies beside it, once a month ([method swallow]). Sometimes some of the crew live, and
##   stand inside.


## The Leviathan of [param state]'s game; null for none.
static func of(state: GameState) -> LeviathanState:
	return state.leviathan


static func place(state: GameState) -> WorldPos:
	return state.get_site(state.leviathan.site).pos


## Puts it into the deep of world [param world], once in a game.
static func start(content: ContentDB, state: GameState, world: int) -> void:
	var rules: LeviathanDef = content.abyss.leviathan
	if rules.site.is_empty() or state.leviathan != null:
		return
	var rng: GameRng = state.rng.derived(["leviathan"])
	var at: WorldPos = _den(content, state, world, rng)
	if at == null:
		return
	var inside: WorldMap = WorldMap.create(rules.world, rules.side + 4, rules.side + 4, rules.wall)
	for y: int in rules.side:
		for x: int in rules.side:
			inside.set_terrain(Vector2i(x + 2, y + 2), rules.ground)
	var mouth: Vector2i = Vector2i(floori(rules.side / 2.0) + 2, rules.side + 2)
	inside.set_terrain(mouth, rules.ground)
	state.worlds.append(inside)
	var beast: LeviathanState = LeviathanState.new()
	beast.world = state.worlds.size() - 1
	var outer: SiteState = SiteState.create(state.new_id(), content.get_site(rules.site), at)
	var throat: SiteState = SiteState.create(state.new_id(), content.get_site(rules.throat), WorldPos.at(beast.world, mouth))
	outer.link = throat.pos.duplicate_pos()
	throat.link = at.duplicate_pos()
	state.sites[outer.id] = outer
	state.sites[throat.id] = throat
	beast.site = outer.id
	beast.throat = throat.id
	state.leviathan = beast


## A free tile of the deep of world [param world] with the deep all around it, far from everybody where there is such a place.
static func _den(content: ContentDB, state: GameState, world: int, rng: GameRng) -> WorldPos:
	var map: WorldMap = state.worlds[world]
	var best: WorldPos = null
	var most: int = -1
	for _try: int in 400:
		var pos: WorldPos = WorldPos.at(world, Vector2i(rng.range_int(1, map.width - 2), rng.range_int(1, map.height - 2)))
		if not content.abyss.terrain.has(map.terrain_at(pos.cell)) or state.site_at(pos) != null or not state.armies_at(pos).is_empty():
			continue
		var deep: int = 0
		for y: int in range(-1, 2):
			for x: int in range(-1, 2):
				deep += 1 if content.abyss.terrain.has(map.terrain_at(pos.cell + Vector2i(x, y))) else 0
		if deep > most:
			best = pos
			most = deep
		if most == 9:
			break
	return best


# --- Who knows it ---

## The kind of site [param site] looks like to player [param viewer]: the Leviathan like ruins, until they stood on it.
static func seen_as(content: ContentDB, state: GameState, viewer: int, site: SiteState) -> String:
	if state.leviathan == null or site.id != state.leviathan.site or knows(state, viewer):
		return site.def_id
	return content.abyss.leviathan.looks


static func knows(state: GameState, player: int) -> bool:
	return state.leviathan != null and (state.leviathan.owner == player or state.leviathan.known.has(player) or is_up(state))


## Whether [param site] hides from [param viewer] what it is.
static func veiled(state: GameState, viewer: int, site: SiteState) -> bool:
	return site != null and state.leviathan != null and site.id == state.leviathan.site and not knows(state, viewer)


## Players with an army on it learn what it is. Returns the events.
static func noticed(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var beast: LeviathanState = state.leviathan
	if beast == null:
		return events
	var at: WorldPos = place(state)
	for player: PlayerState in state.players:
		if player.is_ai or player.npc or player.eliminated or beast.known.has(player.id):
			continue
		for army: ArmyState in state.armies_of(player.id, true):
			if army.pos.world == beast.world or army.pos.equals(at):
				beast.known.append(player.id)
				events.append(GameEvent.make(GameEvent.LEVIATHAN_FOUND, {"player": player.id, "pos": at.to_dict()}))
				break
	return events


static func near(a: Vector2i, b: Vector2i) -> bool:
	return maxi(absi(a.x - b.x), absi(a.y - b.y)) <= 1


# --- Taming and feeding ---

## The slaves among the soldiers of [param army].
static func slaves_of(content: ContentDB, army: ArmyState) -> Array[UnitState]:
	return army.units.filter(func(unit: UnitState) -> bool: return Classes.is_slave(content.get_unit(unit.def_id)))


## How many people [param army] could give it: its captives and its slaves.
static func gifts_of(content: ContentDB, army: ArmyState) -> int:
	return Horde.count(army.captives) + slaves_of(content, army).size()


## Whether [param army] is at it: on its tile, or inside.
static func is_at(state: GameState, army: ArmyState) -> bool:
	return state.leviathan != null and (army.pos.world == state.leviathan.world or army.pos.equals(place(state)))


## Why [param army] cannot feed it; "" when it can.
static func feed_refusal(content: ContentDB, state: GameState, army: ArmyState) -> String:
	if not is_at(state, army):
		return Lang.t("The army must be at the Leviathan.")
	if state.leviathan.owner >= 0 and state.leviathan.owner != army.owner:
		return Lang.t("It obeys somebody else.")
	return "" if gifts_of(content, army) > 0 else Lang.t("The army has neither captives nor slaves with it.")


## [param army] gives it all its captives and slaves. Wild it counts them, and may be tamed, once a month each; its owner fills its belly.
static func feed(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var beast: LeviathanState = state.leviathan
	var rules: LeviathanDef = content.abyss.leviathan
	var events: Array[GameEvent] = []
	var slaves: Array[UnitState] = slaves_of(content, army)
	var some: int = gifts_of(content, army)
	army.captives.clear()
	if not slaves.is_empty():
		army.units = army.units.filter(func(unit: UnitState) -> bool: return not slaves.has(unit))
		Items.drop_from_dead(army)
		_anger(content, state, state.players[army.owner], slaves.size())
	var told: Dictionary = {"player": army.owner, "army": army.id, "count": some, "slaves": slaves.size(), "pos": army.pos.to_dict()}
	if beast.owner == army.owner:
		beast.belly += some
		beast.hunger = 0
		told["belly"] = beast.belly
	else:
		beast.given[army.owner] = (beast.given[army.owner] if beast.given.has(army.owner) else 0) + some
		var chance: int = rules.chance(beast.given[army.owner])
		var may: bool = not beast.tried.has(army.owner) or beast.tried[army.owner] != state.turn
		told["given"] = beast.given[army.owner]
		if chance >= 100 or (chance > 0 and may and state.rng.range_int(1, 100) <= chance):
			_take(state, army.owner)
			told["tamed"] = true
		if chance > 0:
			beast.tried[army.owner] = state.turn
	events.append(GameEvent.make(GameEvent.LEVIATHAN_FED, told))
	if army.is_empty():
		events.append(ConquestRules.leave_behind(state, army))
	return events


## The slaves of [param player] saw [param some] of them eaten.
static func _anger(content: ContentDB, state: GameState, player: PlayerState, some: int) -> void:
	if not state.regions:
		return
	var mood: ClassMood = Classes.mood_of(content, state, player, ClassesDef.SLAVES, Classes.ALL)
	mood.rebellion = mini(mood.rebellion + some * content.abyss.leviathan.slave_anger, Classes.FULL_REBELLION)
	player.moods[ClassesDef.SLAVES] = mood


static func _take(state: GameState, player: int) -> void:
	var beast: LeviathanState = state.leviathan
	beast.owner = player
	beast.given.clear()
	beast.tried.clear()
	beast.belly = 0
	beast.hunger = 0
	if player >= 0 and not beast.known.has(player):
		beast.known.append(player)
	state.get_site(beast.site).owner = player
	state.get_site(beast.throat).owner = player


# --- Swimming ---

## How many tiles it can still swim this month.
static func steps_left(content: ContentDB, state: GameState) -> int:
	var beast: LeviathanState = state.leviathan
	return content.abyss.leviathan.speed - (beast.swam if beast.swam_turn == state.turn else 0)


## Whether it can be on [param pos]: sea, or ground beneath it, without a site.
static func _fits(content: ContentDB, state: GameState, pos: WorldPos) -> bool:
	var map: WorldMap = state.worlds[pos.world]
	if not map.in_bounds(pos.cell):
		return false
	var there: SiteState = state.site_at(pos)
	if there != null and there.id != state.leviathan.site:
		return false
	var terrain: TerrainDef = content.get_terrain(map.terrain_at(pos.cell))
	return (terrain.passable and terrain.underwater) if map.above >= 0 else Ships.on_water(content, state, pos)


## Where it can swim this month: tile -> how many steps.
static func reach(content: ContentDB, state: GameState) -> Dictionary[Vector2i, int]:
	var from: WorldPos = place(state)
	var found: Dictionary[Vector2i, int] = {from.cell: 0}
	var open: Array[Vector2i] = [from.cell]
	var left: int = steps_left(content, state)
	while not open.is_empty():
		var cell: Vector2i = open.pop_front()
		if found[cell] >= left:
			continue
		for y: int in range(-1, 2):
			for x: int in range(-1, 2):
				var next: Vector2i = cell + Vector2i(x, y)
				if not found.has(next) and _fits(content, state, WorldPos.at(from.world, next)):
					found[next] = found[cell] + 1
					open.append(next)
	found.erase(from.cell)
	return found


static func _swim_to(state: GameState, pos: WorldPos, steps: int) -> void:
	var beast: LeviathanState = state.leviathan
	beast.swam = (beast.swam if beast.swam_turn == state.turn else 0) + steps
	beast.swam_turn = state.turn
	var outer: SiteState = state.get_site(beast.site)
	state.get_site(beast.throat).link = pos.duplicate_pos()
	outer.pos = pos.duplicate_pos()
	# Nobody knows any more where it is, but its owner and who sees it there.
	for player: PlayerState in state.players:
		if player.id != beast.owner:
			player.known_sites.erase(outer.id)


## It swims to [param pos] on its world ([method reach]). Returns the events.
static func swim(content: ContentDB, state: GameState, pos: WorldPos) -> Array[GameEvent]:
	var from: WorldPos = place(state).duplicate_pos()
	_swim_to(state, pos, reach(content, state)[pos.cell])
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.LEVIATHAN_SWAM, {"player": state.leviathan.owner, "from": from.to_dict(), "to": pos.to_dict()})]
	events.append_array(swallow(content, state))
	return events


## Where it comes up or goes down; null where it cannot.
static func other_side(content: ContentDB, state: GameState) -> WorldPos:
	var at: WorldPos = place(state)
	var other: int = state.worlds[at.world].above if state.worlds[at.world].above >= 0 else Depths.beneath(state, at.world)
	var to: WorldPos = WorldPos.at(other, at.cell) if other >= 0 else null
	return to if to != null and _fits(content, state, to) else null


## Why its owner cannot let it come up or go down now; "" when they can.
static func turn_refusal(content: ContentDB, state: GameState) -> String:
	if steps_left(content, state) < content.abyss.leviathan.speed:
		return Lang.t("It takes the whole month.")
	return "" if other_side(content, state) != null else Lang.t("There is no room for it on the other side.")


static func turn_over(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var from: WorldPos = place(state).duplicate_pos()
	var to: WorldPos = other_side(content, state)
	_swim_to(state, to, content.abyss.leviathan.speed)
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.LEVIATHAN_SWAM, {"player": state.leviathan.owner, "from": from.to_dict(), "to": to.to_dict()})]
	events.append_array(swallow(content, state))
	return events


## Whether it is on the surface.
static func is_up(state: GameState) -> bool:
	return state.leviathan != null and state.worlds[place(state).world].above < 0


# --- On and off at the coast ---

## Where [param army], at its throat inside, can step on land from it; null for nowhere.
static func shore_for(content: ContentDB, state: GameState, army: ArmyState) -> WorldPos:
	if not is_up(state) or not army.pos.equals(state.get_site(state.leviathan.throat).pos):
		return null
	var at: WorldPos = place(state)
	var costs: Dictionary[String, int] = Traits.walk_costs(content, army)
	for ring: Array in [Pathfinder.STRAIGHT, [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]]:
		for step: Vector2i in ring:
			var pos: WorldPos = WorldPos.at(at.world, at.cell + step)
			if not state.worlds[pos.world].in_bounds(pos.cell) or Ships.on_water(content, state, pos):
				continue
			var terrain_id: String = state.worlds[pos.world].terrain_at(pos.cell)
			if costs.has(terrain_id) and costs[terrain_id] > 0 and ConquestRules.hostile_armies_at(content, state, pos, army.owner).is_empty():
				return pos
	return null


## Whether [param army] could go into it from the coast or a ship beside it on the surface.
static func beside(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	var at: WorldPos = place(state)
	return is_up(state) and army.pos.world == at.world and near(army.pos.cell, at.cell) and (not army.pos.equals(at) or Ships.places(content, army) > 0)


## Why [param army] cannot go into it from beside it, or out onto the land; "" when it can.
static func cross_refusal(content: ContentDB, state: GameState, army: ArmyState) -> String:
	if army.ap <= 0 or army.attack_target != null:
		return Lang.t("No movement left this month.")
	if army.pos.world == state.leviathan.world:
		return "" if shore_for(content, state, army) != null else Lang.t("There is no free land beside it.")
	if not beside(content, state, army):
		return Lang.t("It must be on the surface, right beside the army.")
	return "" if ConquestRules.hostile_armies_at(content, state, state.get_site(state.leviathan.throat).pos, army.owner).is_empty() else Lang.t("Enemies wait at its throat.")


static func cross(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var from: WorldPos = army.pos.duplicate_pos()
	var to: WorldPos = shore_for(content, state, army) if army.pos.world == state.leviathan.world else state.get_site(state.leviathan.throat).pos.duplicate_pos()
	Ships.leave(content, state, army)
	army.pos = to
	army.spend_all()
	army.goal = null
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": to.to_dict(),
		"path": [[to.cell.x, to.cell.y, to.world]]})]
	events.append_array(ConquestRules.enter(content, state, army))
	return events


# --- Ships ---

## On the surface it swallows one fleet beside it that its owner may attack, once a month. With some luck a part of the crew lives and stands
## inside; all others fill its belly. Returns the events.
static func swallow(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var beast: LeviathanState = state.leviathan
	var rules: LeviathanDef = content.abyss.leviathan
	if beast.owner < 0 or not is_up(state) or beast.swallowed_turn == state.turn:
		return []
	var at: WorldPos = place(state)
	for army: ArmyState in state.all_armies():
		if army.pos.world != at.world or not near(army.pos.cell, at.cell) or army.owner == beast.owner or Ships.places(content, army) == 0 \
				or not Ships.on_water(content, state, army.pos) or (army.owner >= 0 and not Relations.can_attack(content, state, beast.owner, army.owner)):
			continue
		beast.swallowed_turn = state.turn
		var crew: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return not Ships.is_ship(content, unit.def_id))
		var ships: int = army.size() - crew.size()
		var told: Dictionary = {"player": beast.owner, "owner": army.owner, "army": army.id, "ships": ships, "crew": crew.size(), "pos": army.pos.to_dict()}
		beast.belly += crew.size() + Horde.count(army.captives)
		army.captives.clear()
		var room: WorldPos = _room_inside(content, state, army.owner)
		var alive: int = 0
		if not crew.is_empty() and army.owner >= 0 and room != null and state.rng.range_int(1, 100) <= rules.survive:
			alive = clampi(roundi(crew.size() * state.rng.range_int(rules.survivors.x, rules.survivors.y) / 100.0), 1, crew.size())
		told["alive"] = alive
		if alive == 0:
			state.remove_army(army.id)
			return [GameEvent.make(GameEvent.LEVIATHAN_SWALLOWED, told)]
		beast.belly -= alive
		# Who leads them lives before all others.
		crew.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.id == army.leader_id and b.id != army.leader_id)
		army.units = crew.slice(0, alive)
		Items.drop_from_dead(army)
		army.goal = null
		army.attack_target = null
		army.pos = room
		army.spend_all()
		var events: Array[GameEvent] = [GameEvent.make(GameEvent.LEVIATHAN_SWALLOWED, told)]
		events.append_array(ConquestRules.enter(content, state, army))
		return events
	return []


## A tile inside where nobody stands whom [param player] would have to fight, one without a site if there is one; null for none.
static func _room_inside(content: ContentDB, state: GameState, player: int) -> WorldPos:
	var map: WorldMap = state.worlds[state.leviathan.world]
	var built: WorldPos = null
	for tile: int in map.tiles.size():
		var pos: WorldPos = WorldPos.at(state.leviathan.world, Vector2i(tile % map.width, floori(float(tile) / map.width)))
		if map.terrain_at(pos.cell) != content.abyss.leviathan.ground or not state.armies_at(pos).is_empty():
			continue
		if state.site_at(pos) == null:
			return pos
		built = pos if built == null and player >= 0 else built
	return built


# --- Month by month ---

static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var beast: LeviathanState = state.leviathan
	if beast == null:
		return events
	if beast.owner >= 0 and state.players[beast.owner].eliminated:
		_break_free(content, state, events)
	events.append_array(_who_holds_it(content, state))
	if beast.owner < 0:
		_bite(content, state, events)
		_drift(content, state)
	else:
		events.append_array(swallow(content, state))
		_eat(content, state, events)
	return events


static func _inside(state: GameState) -> Array[ArmyState]:
	return state.armies_on(state.leviathan.world).filter(func(army: ArmyState) -> bool: return army.owner >= 0)


## Whoever has an army inside while its owner has none, takes it from them.
static func _who_holds_it(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var beast: LeviathanState = state.leviathan
	var there: Array[ArmyState] = _inside(state)
	if beast.owner < 0 or there.is_empty() or there.any(func(army: ArmyState) -> bool:
			return army.owner == beast.owner or not Relations.can_attack(content, state, army.owner, beast.owner)):
		return []
	var from: int = beast.owner
	var belly: int = beast.belly
	_take(state, there[0].owner)
	beast.belly = belly
	return [GameEvent.make(GameEvent.LEVIATHAN_TAKEN, {"player": beast.owner, "from": from, "pos": place(state).to_dict()})]


## Wild it may eat a part of those who are at it without captives.
static func _bite(content: ContentDB, state: GameState, events: Array[GameEvent]) -> void:
	var rules: LeviathanDef = content.abyss.leviathan
	var there: Array[ArmyState] = _inside(state)
	there.append_array(state.armies_at(place(state)))
	for army: ArmyState in there:
		if army.owner < 0 or state.players[army.owner].npc or gifts_of(content, army) > 0 or state.rng.range_int(1, 100) > rules.bites:
			continue
		_devour(content, state, army, rules.bitten, events)


## [param percent] of the units of [param army], at least one, are eaten; its commander last.
static func _devour(content: ContentDB, state: GameState, army: ArmyState, percent: int, events: Array[GameEvent]) -> void:
	var left: int = maxi(ceili(army.size() * percent / 100.0), 1)
	var losses: Dictionary[int, int] = {}
	var others: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return unit.id != army.leader_id)
	state.rng.shuffle(others)
	for unit: UnitState in others + army.units.filter(func(one: UnitState) -> bool: return one.id == army.leader_id):
		if left > 0:
			losses[unit.id] = maxi(unit.hp, 1)
			left -= 1
	Perils.hurt(content, state, army, losses, {"why": "eaten"}, events)


static func _drift(content: ContentDB, state: GameState) -> void:
	if state.rng.range_int(1, 100) > content.abyss.leviathan.drifts:
		return
	var at: WorldPos = place(state)
	var free: Array[Vector2i] = []
	for step: Vector2i in Pathfinder.STRAIGHT:
		var next: WorldPos = WorldPos.at(at.world, at.cell + step)
		if _fits(content, state, next) and content.abyss.terrain.has(state.worlds[at.world].terrain_at(next.cell)) and state.armies_at(next).is_empty():
			free.append(next.cell)
	if not free.is_empty() and state.armies_at(at).is_empty():
		_swim_to(state, WorldPos.at(at.world, free[state.rng.range_int(0, free.size() - 1)]), 1)


## What it eats this month under its owner: captives out of its belly, else food; else it eats the people inside, and in the end breaks free.
static func _eat(content: ContentDB, state: GameState, events: Array[GameEvent]) -> void:
	var beast: LeviathanState = state.leviathan
	var rules: LeviathanDef = content.abyss.leviathan
	var owner: PlayerState = state.players[beast.owner]
	if beast.belly >= rules.eats_captives:
		beast.belly -= rules.eats_captives
		beast.hunger = 0
		return
	var price: Dictionary[String, int] = {"food": rules.eats_food}
	if Economy.can_afford(owner, price):
		Economy.pay(owner, price)
		beast.hunger = 0
		return
	beast.belly = 0
	beast.hunger += 1
	events.append(GameEvent.make(GameEvent.LEVIATHAN_STARVES, {"player": beast.owner, "months": rules.patience - beast.hunger, "pos": place(state).to_dict()}))
	for site: SiteState in state.sites_of(beast.owner):
		if site.pos.world == beast.world and not site.captives.is_empty():
			Cult._take(site.captives, ceili(Horde.count(site.captives) * rules.gnaws / 100.0))
	for army: ArmyState in _inside(state):
		_devour(content, state, army, rules.gnaws, events)
	if beast.hunger >= rules.patience:
		_break_free(content, state, events)


## It obeys nobody any more and goes back to sleep, beneath the sea if it can.
static func _break_free(content: ContentDB, state: GameState, events: Array[GameEvent]) -> void:
	var from: int = state.leviathan.owner
	_take(state, GameState.NOBODY)
	var below: WorldPos = other_side(content, state) if is_up(state) else null
	if below != null:
		_swim_to(state, below, 0)
	events.append(GameEvent.make(GameEvent.LEVIATHAN_FREE, {"player": from, "pos": place(state).to_dict()}))
