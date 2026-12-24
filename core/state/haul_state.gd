class_name HaulState
extends RefCounted
## What one band of rebelling elites carries, and what it is up to ([EliteRaids], [member RebellionState.hauls]).

## Commoners carried off together. A part of them is sold each month until none is left.
class Captives:
	## Where they lived (world, region), who they are, and how many were taken.
	var from: Vector2i = Vector2i.ZERO
	var race: String = ""
	var taken: int = 0
	## For how many months they have been sold.
	var months: int = 0

	## How many are sold after [param after] of [param all] months. What is less than one waits until it adds up.
	func sold(after: int, all: int) -> int:
		return floori(taken * mini(after, all) / float(maxi(all, 1)))

	func left(all: int) -> int:
		return taken - sold(months, all)


var goods: Dictionary[String, int] = {}
var captives: Array[Captives] = []
## The month from which on it raids again, the site (id) it raided last, and the tile where it hides (x < 0: not chosen yet).
var next: int = 0
var last: int = 0
var hide: Vector2i = Vector2i(-1, -1)


## How many captives are not sold yet, when it takes [param months] to sell all.
func people(months: int) -> int:
	var count: int = 0
	for some: Captives in captives:
		count += some.left(months)
	return count


func to_dict() -> Dictionary:
	var held: Array[Dictionary] = []
	for some: Captives in captives:
		held.append({"world": some.from.x, "region": some.from.y, "race": some.race, "taken": some.taken, "months": some.months})
	return {"goods": goods.duplicate(), "captives": held, "next": next, "last": last, "hide": [hide.x, hide.y]}


static func from_dict(data: Dictionary) -> HaulState:
	var made: HaulState = HaulState.new()
	var held: Dictionary = DictRead.get_dict(data, "goods")
	for good: Variant in held:
		made.goods[str(good)] = maxi(DictRead.get_int(held, str(good)), 0)
	for told: Dictionary in DictRead.get_dict_array(data, "captives"):
		var some: Captives = Captives.new()
		some.from = Vector2i(DictRead.get_int(told, "world"), DictRead.get_int(told, "region"))
		some.race = DictRead.get_string(told, "race")
		some.taken = maxi(DictRead.get_int(told, "taken"), 0)
		some.months = maxi(DictRead.get_int(told, "months"), 0)
		made.captives.append(some)
	made.next = DictRead.get_int(data, "next")
	made.last = DictRead.get_int(data, "last")
	var at: Array = DictRead.get_array(data, "hide")
	if at.size() == 2:
		made.hide = Vector2i(roundi(DictRead.to_float(at[0])), roundi(DictRead.to_float(at[1])))
	return made
