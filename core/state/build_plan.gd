class_name BuildPlan
extends RefCounted
## A building a builder is to put up ([member ArmyState.works], [Orders]): what and where.

var def_id: String = ""
var pos: WorldPos = WorldPos.new()


static func make(building: String, at: WorldPos) -> BuildPlan:
	var plan: BuildPlan = BuildPlan.new()
	plan.def_id = building
	plan.pos = at.duplicate_pos()
	return plan


func to_dict() -> Dictionary:
	return {"def": def_id, "pos": pos.to_dict()}


static func from_dict(data: Dictionary) -> BuildPlan:
	return make(DictRead.get_string(data, "def"), WorldPos.from_dict(DictRead.get_dict(data, "pos")))
