class_name RebellionState
extends RefCounted
## The rebellion a seat of rebels fights ([member PlayerState.rebellion], [Rebellions]).

## Whom they rose against, which class they are, and the region (world, region) they want.
var against: int = -1
var class_id: String = ""
var place: Vector2i = Vector2i(-1, -1)
## Their race when they are strangers to their ruler ([Governance]); "" for the usual people.
var race: String = ""
## The site id of their camp; it may be gone.
var camp: int = -1
## The month it broke out.
var began: int = 0
## Their strength when it broke out, in points, and now, in percent of that.
var start: int = 1
var strength: int = 100
## For how many months in a row they have controlled enough of the region; leaders: held the throne.
var holding: int = 0
## They won: the region is theirs, and they only defend it.
var free: bool = false
## The armies (ids) that fled from a lost battle: beaten again, they give up.
var fleeing: Array[int] = []
## Soldiers ([Mutiny]): the armies (ids) that attack the garrison they came from, whose walls do not stop them; and after they won, the
## army on a raid (0: none) and the month the last raid was over.
var inside: Array[int] = []
var raider: int = 0
var raided: int = 0
## Elites ([EliteRaids]): what each of their bands (army id) carries, the last tile they were seen at, and how many people they sold.
var hauls: Dictionary[int, HaulState] = {}
var seen: WorldPos = null
var sold: int = 0
## Leaders ([Usurpers]): the unit ids of those who rose, the one who began it first; the site (id) they want for the throne; whether
## they march on it; and once they have a region of their own, the month their peace ends (0: it is over).
var leaders: Array[int] = []
var throne: int = -1
var marching: bool = false
var peace: int = 0


func to_dict() -> Dictionary:
	var data: Dictionary = {"against": against, "class": class_id, "world": place.x, "region": place.y, "camp": camp, "began": began,
		"start": start, "strength": strength, "holding": holding, "free": free, "fleeing": fleeing.duplicate(),
		"inside": inside.duplicate(), "raider": raider, "raided": raided}
	if not race.is_empty():
		data["race"] = race
	if class_id == ClassesDef.ELITES:
		var carried: Dictionary = {}
		for army_id: int in hauls:
			carried[str(army_id)] = hauls[army_id].to_dict()
		data["hauls"] = carried
		data["sold"] = sold
		if seen != null:
			data["seen"] = seen.to_dict()
	if class_id == ClassesDef.LEADERS:
		data["leaders"] = leaders.duplicate()
		data["throne"] = throne
		data["marching"] = marching
		data["peace"] = peace
	return data


static func from_dict(data: Dictionary) -> RebellionState:
	var made: RebellionState = RebellionState.new()
	made.against = DictRead.get_int(data, "against", -1)
	made.class_id = DictRead.get_string(data, "class")
	made.place = Vector2i(DictRead.get_int(data, "world", -1), DictRead.get_int(data, "region", -1))
	made.race = DictRead.get_string(data, "race")
	made.camp = DictRead.get_int(data, "camp", -1)
	made.began = DictRead.get_int(data, "began")
	made.start = maxi(DictRead.get_int(data, "start", 1), 1)
	made.strength = maxi(DictRead.get_int(data, "strength", 100), 0)
	made.holding = maxi(DictRead.get_int(data, "holding"), 0)
	made.free = DictRead.get_bool(data, "free", false)
	for army_id: Variant in DictRead.get_array(data, "fleeing"):
		made.fleeing.append(roundi(DictRead.to_float(army_id)))
	for army_id: Variant in DictRead.get_array(data, "inside"):
		made.inside.append(roundi(DictRead.to_float(army_id)))
	made.raider = DictRead.get_int(data, "raider")
	made.raided = DictRead.get_int(data, "raided")
	var carried: Dictionary = DictRead.get_dict(data, "hauls")
	for army_id: Variant in carried:
		made.hauls[str(army_id).to_int()] = HaulState.from_dict(DictRead.get_dict(carried, str(army_id)))
	made.sold = maxi(DictRead.get_int(data, "sold"), 0)
	for unit_id: Variant in DictRead.get_array(data, "leaders"):
		made.leaders.append(roundi(DictRead.to_float(unit_id)))
	made.throne = DictRead.get_int(data, "throne", -1)
	made.marching = DictRead.get_bool(data, "marching", false)
	made.peace = maxi(DictRead.get_int(data, "peace"), 0)
	if data.has("seen"):
		made.seen = WorldPos.from_dict(DictRead.get_dict(data, "seen"))
	return made
