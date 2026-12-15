class_name ItemState
extends RefCounted
## One item an army carries: worn by one of its commanders, or in its baggage.

const BAGGAGE: int = 0

var id: int = 0
## Which entry of data/items.json this item is.
var def_id: String = ""
## Unit id of the commander wearing it, or [constant BAGGAGE].
var bearer: int = BAGGAGE


static func create(item_id: int, def: String) -> ItemState:
	var item: ItemState = ItemState.new()
	item.id = item_id
	item.def_id = def
	return item


func to_dict() -> Dictionary:
	return {"id": id, "def": def_id, "bearer": bearer}


static func from_dict(data: Dictionary) -> ItemState:
	var item: ItemState = ItemState.new()
	item.id = DictRead.get_int(data, "id")
	item.def_id = DictRead.get_string(data, "def")
	item.bearer = DictRead.get_int(data, "bearer")
	return item
