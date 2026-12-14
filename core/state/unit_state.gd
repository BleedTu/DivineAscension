class_name UnitState
extends RefCounted
## One living unit (a commander or a soldier) and what has happened to it.

var id: int = 0
## Which entry of data/units.json this unit is.
var def_id: String = ""
var hp: int = 1


static func create(unit_id: int, def: UnitDef) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.id = unit_id
	unit.def_id = def.id
	unit.hp = def.hp
	return unit


func to_dict() -> Dictionary:
	return {"id": id, "def": def_id, "hp": hp}


static func from_dict(data: Dictionary) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.id = DictRead.get_int(data, "id")
	unit.def_id = DictRead.get_string(data, "def")
	unit.hp = DictRead.get_int(data, "hp", 1)
	return unit
