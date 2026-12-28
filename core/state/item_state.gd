class_name ItemState
extends RefCounted
## One item an army carries: worn by one of its units, or in its baggage. Or one that lies on the ground ([member GameState.ground]).

const BAGGAGE: int = 0

var id: int = 0
## Which entry of data/items.json this item is.
var def_id: String = ""
## Unit id of the unit wearing it, or [constant BAGGAGE].
var bearer: int = BAGGAGE
## Which of the places for its kind it is worn in, from 0 (a human has four for rings).
var place: int = 0
## What it has counted: the sacrifices of the Perfect Cube ([Cult]).
var count: int = 0
## It goes where its bearer goes and nowhere else ([member ItemDef.bound]).
var bound: bool = false


static func create(item_id: int, def: String) -> ItemState:
	var item: ItemState = ItemState.new()
	item.id = item_id
	item.def_id = def
	return item


func to_dict() -> Dictionary:
	var data: Dictionary = {"id": id, "def": def_id, "bearer": bearer}
	if place > 0:
		data["place"] = place
	if count > 0:
		data["count"] = count
	if bound:
		data["bound"] = true
	return data


static func from_dict(data: Dictionary) -> ItemState:
	var item: ItemState = ItemState.new()
	item.id = DictRead.get_int(data, "id")
	item.def_id = DictRead.get_string(data, "def")
	item.bearer = DictRead.get_int(data, "bearer")
	item.place = DictRead.get_int(data, "place")
	item.count = maxi(DictRead.get_int(data, "count"), 0)
	item.bound = DictRead.get_bool(data, "bound", false)
	return item
