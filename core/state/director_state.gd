class_name DirectorState
extends RefCounted
## What the Game Director ([Director]) remembers of one human player.

## How much trouble they had lately, 0 to 100.
var pressure: int = 0
## Months since the last trouble.
var calm: int = 0
## Months the breather still lasts; below 0: the months until there can be another one.
var breather: int = 0
## Months their luck still lasts ([member DirectorDef.luck]).
var luck: int = 0


func to_dict() -> Dictionary:
	return {"pressure": pressure, "calm": calm, "breather": breather, "luck": luck}


static func from_dict(data: Dictionary) -> DirectorState:
	var made: DirectorState = DirectorState.new()
	made.pressure = DictRead.get_int(data, "pressure")
	made.calm = DictRead.get_int(data, "calm")
	made.breather = DictRead.get_int(data, "breather")
	made.luck = DictRead.get_int(data, "luck")
	return made
