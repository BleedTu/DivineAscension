class_name CoalitionState
extends RefCounted
## A political coalition of an NPC overlord's subjects ([Coalitions]): its banner (an index into
## [member CoalitionsDef.banners]), its head and its other members (player ids).

var id: int = 0
## The overlord whose subjects these are.
var lord: int = -1
var banner: int = 0
var head: int = -1
var members: Array[int] = []


func has(player_id: int) -> bool:
	return head == player_id or members.has(player_id)


## The head first, then the members.
func everyone() -> Array[int]:
	var all: Array[int] = [head]
	all.append_array(members)
	return all


func to_dict() -> Dictionary:
	return {"id": id, "lord": lord, "banner": banner, "head": head, "members": members.duplicate()}


static func from_dict(data: Dictionary) -> CoalitionState:
	var coalition: CoalitionState = CoalitionState.new()
	coalition.id = DictRead.get_int(data, "id")
	coalition.lord = DictRead.get_int(data, "lord", -1)
	coalition.banner = DictRead.get_int(data, "banner")
	coalition.head = DictRead.get_int(data, "head", -1)
	for value: Variant in DictRead.get_array(data, "members"):
		coalition.members.append(roundi(DictRead.to_float(value)))
	return coalition
