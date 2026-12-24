class_name Hotkeys
extends RefCounted
## The number keys 1 to 9 of a player's commanders on one tile. Every commander there has one: the number the player gave them
## ([member ArmyState.hotkey]), else the lowest free one, the oldest army first and builders last. Commanders put together share a
## number ([member ArmyState.group]). When two who were numbered on different tiles meet with the same number, the older one keeps
## it and the other gets the next free one there. A tenth commander has none (0), nor have troops without a commander.

const MOST: int = 9


## The number of each army in [param armies] (one player's, on one tile), by army id.
static func numbers(content: ContentDB, armies: Array[ArmyState]) -> Dictionary[int, int]:
	var found: Dictionary[int, int] = {}
	# Who has each number: a group's id, or the army's own (below 0).
	var taken: Dictionary[int, int] = {}
	var waiting: Array[ArmyState] = []
	for army: ArmyState in _in_order(content, armies):
		found[army.id] = 0
		if army.hotkey > 0 and not taken.has(army.hotkey):
			taken[army.hotkey] = _key_of(army)
			found[army.id] = army.hotkey
		elif army.hotkey > 0 and taken[army.hotkey] == _key_of(army):
			found[army.id] = army.hotkey
		else:
			waiting.append(army)
	for army: ArmyState in waiting:
		for number: int in range(1, MOST + 1):
			if not taken.has(number) or taken[number] == _key_of(army):
				taken[number] = _key_of(army)
				found[army.id] = number
				break
	return found


## The armies of [param armies] in the order of their numbers; those with the same one stand together, those without come last,
## troops without a commander after them.
static func sorted(content: ContentDB, armies: Array[ArmyState]) -> Array[ArmyState]:
	var by_number: Dictionary[int, int] = numbers(content, armies)
	var list: Array[ArmyState] = armies.duplicate()
	var place: Callable = func(army: ArmyState) -> int:
		if not by_number.has(army.id):
			return MOST + 2
		return by_number[army.id] if by_number[army.id] > 0 else MOST + 1
	list.sort_custom(func(a: ArmyState, b: ArmyState) -> bool:
		var place_a: int = place.call(a)
		var place_b: int = place.call(b)
		return place_a < place_b or (place_a == place_b and a.id < b.id))
	return list


## The numbers and groups of all commanders in [param armies] (army id -> number, group) once army [param chosen] gets [param
## number]: alone, and whoever had it takes the chosen one's old number (the next free one when others still have that); or
## [param together] with whoever has it, as a group. [param fresh_group]: a group id nobody has.
static func assigned(content: ContentDB, armies: Array[ArmyState], chosen: int, number: int, together: bool, fresh_group: int) -> Dictionary[int, Vector2i]:
	var old: Dictionary[int, int] = numbers(content, armies)
	var result: Dictionary[int, Vector2i] = {}
	var others: Array[int] = []
	for army: ArmyState in armies:
		if not old.has(army.id):
			continue
		result[army.id] = Vector2i(old[army.id], army.group)
		if army.id != chosen and old[army.id] == number:
			others.append(army.id)
	if not result.has(chosen):
		return {}
	if together and not others.is_empty():
		var group: int = result[others[0]].y if result[others[0]].y > 0 else fresh_group
		others.append(chosen)
		for army_id: int in others:
			result[army_id] = Vector2i(number, group)
		return result
	result[chosen] = Vector2i(number, 0)
	if others.is_empty():
		return result
	var used: Dictionary[int, bool] = {}
	for army_id: int in result:
		if not others.has(army_id):
			used[result[army_id].x] = true
	var next: int = old[chosen]
	if next == 0 or used.has(next):
		next = 0
		for free: int in range(MOST, 0, -1):
			next = free if not used.has(free) else next
	for army_id: int in others:
		result[army_id] = Vector2i(next, result[army_id].y)
	return result


## A group's members on a tile have one key; an army alone has its own.
static func _key_of(army: ArmyState) -> int:
	return army.group if army.group > 0 else -army.id


## Those with a commander: numbers given first, then by age, builders last.
static func _in_order(content: ContentDB, armies: Array[ArmyState]) -> Array[ArmyState]:
	var led: Array[ArmyState] = armies.filter(func(army: ArmyState) -> bool: return not army.leaderless())
	led.sort_custom(func(a: ArmyState, b: ArmyState) -> bool:
		var builds_a: bool = Builders.leads(content, a)
		var builds_b: bool = Builders.leads(content, b)
		return a.id < b.id if builds_a == builds_b else builds_b)
	return led
