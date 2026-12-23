class_name ClassMood
extends RefCounted
## How one class of people feels ([Classes]): that of a region ([member RegionMap.Region.moods]) or of a player
## ([member PlayerState.moods]).

## Out of 100.
var happiness: int = 60
## Hundredths of a percent: how likely the class is to rebel.
var rebellion: int = 0
## What each of them owns, in hundred thousandths of a gold piece (a commoner earns very little).
var wealth: int = 0
## What they kept of last month's gold together, in the same.
var kept: int = 0
## Points lost to a blow that still weighs on them, by what it was ([constant Classes.CONQUERED] ...).
var blows: Dictionary[String, int] = {}


func to_dict() -> Dictionary:
	var data: Dictionary = {"happiness": happiness, "rebellion": rebellion, "wealth": wealth, "kept": kept}
	if not blows.is_empty():
		data["blows"] = blows.duplicate()
	return data


static func from_dict(data: Dictionary) -> ClassMood:
	var mood: ClassMood = ClassMood.new()
	mood.happiness = clampi(DictRead.get_int(data, "happiness", 60), 0, 100)
	mood.rebellion = clampi(DictRead.get_int(data, "rebellion"), 0, 10000)
	mood.wealth = maxi(DictRead.get_int(data, "wealth"), 0)
	mood.kept = maxi(DictRead.get_int(data, "kept"), 0)
	var struck: Dictionary = DictRead.get_dict(data, "blows")
	for cause: Variant in struck:
		mood.blows[str(cause)] = clampi(DictRead.get_int(struck, str(cause)), 0, 100)
	return mood


static func told(moods: Dictionary[String, ClassMood]) -> Dictionary:
	var data: Dictionary = {}
	for class_id: String in moods:
		data[class_id] = moods[class_id].to_dict()
	return data


static func read(data: Dictionary) -> Dictionary[String, ClassMood]:
	var found: Dictionary[String, ClassMood] = {}
	for class_id: Variant in data:
		found[str(class_id)] = from_dict(DictRead.get_dict(data, str(class_id)))
	return found
