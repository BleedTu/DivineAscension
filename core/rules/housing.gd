class_name Housing
extends RefCounted
## Where the people of a region live (numbers: data/classes.json "housing", [member SiteDef.housing]): the land houses a
## few, its settlements most. It is no hard limit: more people than places make commoners (and elites, who are housed
## first) unhappy, slow the births down and make the slaves, who are housed last, stir faster ([Classes]). Soldiers live
## with their army. Players make room by founding hamlets ([BuildCommand]) and letting settlements grow
## ([GrowCommand]).

## The places of a region and what each class would take up, in hundredths of a place.
class Room:
	var places: int = 0
	## More places once every settlement that is being built or grows is done.
	var coming: int = 0
	var elites: int = 0
	var commoners: int = 0
	var slaves: int = 0

	func needed() -> int:
		return elites + commoners + slaves

	## How full it is, in percent; more than 100 when it is too small.
	func percent() -> int:
		return _of(needed())

	## The same once the places that are being made are there.
	func percent_later() -> int:
		return ceili(needed() * 100.0 / maxi(places + coming, 1))

	## How full it is for [param class_id] and those housed before it.
	func percent_for(class_id: String) -> int:
		return _of(elites if class_id == ClassesDef.ELITES else elites + commoners)

	## Percent of the slaves who find no place.
	func slaves_outside() -> int:
		if slaves == 0:
			return 0
		return 100 - floori(clampi(places - elites - commoners, 0, slaves) * 100.0 / slaves)

	func _of(taken: int) -> int:
		return ceili(taken * 100.0 / maxi(places, 1))


## The places of region [param place] (world, region) and who takes them.
static func of(content: ContentDB, state: GameState, place: Vector2i) -> Room:
	var rules: ClassesDef = content.classes
	var room: Room = Room.new()
	room.places = rules.land_housing * 100
	var working: int = 0
	var enslaved: int = 0
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and site.building > 0:
			room.coming += def.housing * 100
		elif def != null:
			room.places += def.housing * 100
			if site.growing > 0 and def.grows != null:
				room.coming += maxi(content.get_site(def.grows.into).housing - def.housing, 0) * 100
		working += site.worker_count()
		enslaved += site.workers[Classes.SLAVE] if site.workers.has(Classes.SLAVE) else 0
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	enslaved += region.free[Classes.SLAVE] if region.free.has(Classes.SLAVE) else 0
	room.elites = region.elite_people() * rules.place_elite
	room.slaves = enslaved * rules.place_slave
	room.commoners = (region.free_people() + working - enslaved) * rules.place_commoner
	return room


## Points of happiness [param class_id] loses for want of room.
static func crowding(content: ContentDB, room: Room, class_id: String) -> int:
	return mini(roundi(maxi(room.percent_for(class_id) - 100, 0) * content.classes.crowd / 10.0), content.classes.crowd_most)


## Percent of the usual births where people live as in [param room]: fewer the fuller it is, never none.
static func births_percent(content: ContentDB, room: Room) -> int:
	return maxi(200 - maxi(room.percent(), 100), content.classes.crowd_births)


## Everyone who lives in region [param place].
static func people_in(content: ContentDB, state: GameState, place: Vector2i) -> int:
	return state.worlds[place.x].regions.list[place.y].residents() + Population.workers_in(content, state, place.x, place.y)
