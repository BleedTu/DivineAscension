class_name LeviathanState
extends RefCounted
## The Leviathan of this game ([Leviathan]).

## The site it is on the map (id), the one at its throat inside, and the world inside it (its place among the game's worlds).
var site: int = -1
var throat: int = -1
var world: int = -1
## Who tamed it; [constant GameState.NOBODY]: it is wild.
var owner: int = GameState.NOBODY
## How many captives each player gave it to tame it, and the month of their last offering that could have tamed it.
var given: Dictionary[int, int] = {}
var tried: Dictionary[int, int] = {}
## Under an owner: captives still to eat, and for how many months it has starved.
var belly: int = 0
var hunger: int = 0
## How many tiles it swam in the month [member swam_turn], and the last month it swallowed ships.
var swam: int = 0
var swam_turn: int = -1
var swallowed_turn: int = -1
## Who stood on it and knows what it is.
var known: Array[int] = []


func to_dict() -> Dictionary:
	var gifts: Array = []
	for player: int in given:
		gifts.append([player, given[player], tried[player] if tried.has(player) else -1])
	return {"site": site, "throat": throat, "world": world, "owner": owner, "given": gifts, "belly": belly, "hunger": hunger,
		"swam": swam, "swam_turn": swam_turn, "swallowed": swallowed_turn, "known": known.duplicate()}


static func from_dict(data: Dictionary) -> LeviathanState:
	var beast: LeviathanState = LeviathanState.new()
	beast.site = DictRead.get_int(data, "site", -1)
	beast.throat = DictRead.get_int(data, "throat", -1)
	beast.world = DictRead.get_int(data, "world", -1)
	beast.owner = DictRead.get_int(data, "owner", GameState.NOBODY)
	for entry: Variant in DictRead.get_array(data, "given"):
		var gift: Array = entry if entry is Array else []
		if gift.size() == 3:
			var player: int = roundi(DictRead.to_float(gift[0]))
			beast.given[player] = maxi(roundi(DictRead.to_float(gift[1])), 0)
			beast.tried[player] = roundi(DictRead.to_float(gift[2]))
	beast.belly = maxi(DictRead.get_int(data, "belly"), 0)
	beast.hunger = maxi(DictRead.get_int(data, "hunger"), 0)
	beast.swam = maxi(DictRead.get_int(data, "swam"), 0)
	beast.swam_turn = DictRead.get_int(data, "swam_turn", -1)
	beast.swallowed_turn = DictRead.get_int(data, "swallowed", -1)
	for player: Variant in DictRead.get_array(data, "known"):
		beast.known.append(roundi(DictRead.to_float(player)))
	return beast
