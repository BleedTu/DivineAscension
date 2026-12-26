class_name SwarmAlarm
extends RefCounted
## An alarm that calls a swarm of independents together ([Swarm]).

## The band whose swarm it is, the place it sounded at, and the month it is over.
var band: String = ""
var pos: WorldPos = WorldPos.new()
var until: int = 0


static func create(band_id: String, at: WorldPos, end: int) -> SwarmAlarm:
	var alarm: SwarmAlarm = SwarmAlarm.new()
	alarm.band = band_id
	alarm.pos = at.duplicate_pos()
	alarm.until = end
	return alarm


func to_dict() -> Dictionary:
	return {"band": band, "pos": pos.to_dict(), "until": until}


static func from_dict(data: Dictionary) -> SwarmAlarm:
	return SwarmAlarm.create(DictRead.get_string(data, "band"), WorldPos.from_dict(DictRead.get_dict(data, "pos")), DictRead.get_int(data, "until"))
