class_name DecreeState
extends RefCounted
## One of the Kaiser's decrees ([Decrees]): conquer [member site], destroy [member army], or keep the peace with
## player [member target] until month [member until].

var id: int = 0
var kind: String = ""
var site: int = -1
var army: int = -1
var target: int = -1
var issued: int = 0
var until: int = 0
## Subjects who broke a peace decree; they get no reward at its end.
var broken: Array[int] = []


func to_dict() -> Dictionary:
	return {"id": id, "kind": kind, "site": site, "army": army, "target": target, "issued": issued, "until": until,
		"broken": broken.duplicate()}


static func from_dict(data: Dictionary) -> DecreeState:
	var decree: DecreeState = DecreeState.new()
	decree.id = DictRead.get_int(data, "id")
	decree.kind = DictRead.get_string(data, "kind")
	decree.site = DictRead.get_int(data, "site", -1)
	decree.army = DictRead.get_int(data, "army", -1)
	decree.target = DictRead.get_int(data, "target", -1)
	decree.issued = DictRead.get_int(data, "issued")
	decree.until = DictRead.get_int(data, "until")
	for value: Variant in DictRead.get_array(data, "broken"):
		decree.broken.append(roundi(DictRead.to_float(value)))
	return decree
