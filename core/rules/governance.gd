class_name Governance
extends RefCounted
## Ruling over people of another race (data: "standings" in data/classes.json, "opinions", "levies" and "rebels" in data/races.json).
##
## - Whoever the people of a region obey ([method Population.commander_of]) decides how those of another race live, race by race and in all their
##   regions alike: their standing ([ClassesDef.Standing], [SetStandingCommand]). It says who of them may become soldiers and
##   elites, and how much they mind. Their own race always has every right. A new standing holds for some months before the next change.
## - As slaves they count as slaves ([member RegionMap.Region.bound]): no happiness, less work, no births, and a rebellion that grows by itself.
##   They stay of their race, so they can be freed again.
## - What a race thinks of its ruler ([method opinion]) weighs on its happiness for good. Of some it thinks so badly that it rises at once
##   ([constant HATE]), unless enslaved.
## - While an NPC faction of their race still has its dynasty ([Dynasty]), their hearts are with it ([method loyal_elsewhere]).
## - A race whose queen married into a player's faction is kin ([Marriage], [member PlayerState.kin]): no strangers, with every right.
## - Soldiers of a race are recruited in its own towns ([method recruits_at]), its commanders are rare mercenaries ([Mercenaries]).
##
## Only players who take turns govern ([method Provision.active]); NPC factions rule their own.

## The standing of a ruler's own race.
const PRIMARY: String = "primary"
## The opinions entry that counts for every ruler of another race without one of their own.
const STRANGERS: String = "strangers"
## An opinion this bad is no opinion any more: they rise up at once.
const HATE: int = -100


## Of which race [param player] is: that of the hero of their faction.
static func race_of(content: ContentDB, player: PlayerState) -> String:
	var faction: FactionDef = content.get_faction(player.faction_id)
	var hero: UnitDef = content.get_unit(faction.commander) if faction != null else null
	var race: RaceDef = content.race_of(hero) if hero != null else null
	return race.id if race != null else content.regions.people_race


## Whether people of [param race] are strangers to [param player].
static func foreign(content: ContentDB, player: PlayerState, race: String) -> bool:
	return other_race(content, player, race) and not player.kin.has(race)


## Whether [param race] is another one than that of [param player], kin or not.
static func other_race(content: ContentDB, player: PlayerState, race: String) -> bool:
	return not race.is_empty() and race != Classes.SLAVE and race != race_of(content, player)


## How people of [param race] live under [param player]; null for their own race and their kin, who have every right.
static func standing_of(content: ContentDB, player: PlayerState, race: String) -> ClassesDef.Standing:
	if not foreign(content, player, race):
		return null
	return content.classes.standing_named(player.standings[race] if player.standings.has(race) else content.classes.standing_first)


## Whether people of [param race] under [param player] may become soldiers.
static func may_fight(content: ContentDB, player: PlayerState, race: String) -> bool:
	var standing: ClassesDef.Standing = standing_of(content, player, race)
	return standing == null or standing.soldiers


## Whether people of [param race] under [param player] may be elites.
static func may_rise(content: ContentDB, player: PlayerState, race: String) -> bool:
	var standing: ClassesDef.Standing = standing_of(content, player, race)
	return standing == null or standing.elites


## What [param race] thinks of [param player], in points of happiness: 0 of their own.
static func opinion(content: ContentDB, race: String, player: PlayerState) -> int:
	var def: RaceDef = content.races[race] if content.races.has(race) else null
	if def == null or player.kin.has(race):
		return 0
	if def.opinions.has(player.faction_id):
		return def.opinions[player.faction_id]
	var theirs: String = race_of(content, player)
	if def.opinions.has(theirs):
		return def.opinions[theirs]
	return def.opinions[STRANGERS] if theirs != race and def.opinions.has(STRANGERS) else 0


## Whether a dynasty of [param race] still stands that is not [param player]'s: their people wait for it.
static func loyal_elsewhere(content: ContentDB, state: GameState, race: String, player: PlayerState) -> bool:
	for other: PlayerState in state.players:
		if other == player or not other.npc or other.fallen or other.eliminated:
			continue
		var faction: FactionDef = content.get_faction(other.faction_id)
		if faction != null and faction.dynasty != null and race_of(content, other) == race:
			return true
	return false


## The strangers in the regions that obey [param player], race -> how many; with [param kin] those who are kin instead.
static func strangers_of(content: ContentDB, state: GameState, player: PlayerState, kin: bool = false) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for place: Vector2i in Classes.regions_of(content, state, player.id):
		var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
		var homes: Array[Dictionary] = [region.free, region.elites]
		for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
			homes.append(site.workers)
		for home: Dictionary[String, int] in homes:
			for race: String in home:
				if home[race] > 0 and (player.kin.has(race) if kin else foreign(content, player, race)):
					found[race] = (found[race] if found.has(race) else 0) + home[race]
	return found


# --- Each month, and when the standing changes ---

## Region [param place] lives as [param ruler] says from now on (null: nobody who governs). Returns the news when people of a race the ruler never
## had obey them for the first time.
static func settle(content: ContentDB, state: GameState, place: Vector2i, ruler: PlayerState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	region.bound.clear()
	if ruler == null or not Provision.active(state, ruler):
		return events
	var races: PackedStringArray = PackedStringArray(region.free.keys())
	for race: String in region.elites:
		if not races.has(race):
			races.append(race)
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		for race: String in site.workers:
			if not races.has(race):
				races.append(race)
	for race: String in races:
		var standing: ClassesDef.Standing = standing_of(content, ruler, race)
		if standing == null:
			continue
		if not ruler.standings.has(race) and Population.main_race(region) == race:
			ruler.standings[race] = standing.id
			events.append(GameEvent.make(GameEvent.STRANGERS_RULED, {"player": ruler.id, "race": race, "standing": standing.id, "world": place.x, "region": place.y}))
		if standing.slaves:
			region.bound.append(race)
		if not standing.elites and region.elites.has(race):
			# They are nobody special any more.
			region.free[race] = (region.free[race] if region.free.has(race) else 0) + region.elites[race]
			region.elites.erase(race)
	return events


## People of [param race] live as [param standing_id] says in all regions of [param player] from now on. Losing rights is a blow; the anger of
## those enslaved is the anger of the slaves.
static func change(content: ContentDB, state: GameState, player: PlayerState, race: String, standing_id: String) -> void:
	var before: ClassesDef.Standing = standing_of(content, player, race)
	player.standings[race] = standing_id
	player.standings_set[race] = state.turn
	var now: ClassesDef.Standing = standing_of(content, player, race)
	for place: Vector2i in Classes.regions_of(content, state, player.id):
		var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
		if Population.main_race(region) == race:
			for class_id: String in region.moods.keys():
				var mood: ClassMood = region.moods[class_id]
				if now.slaves:
					var slaves: ClassMood = Classes.mood_of(content, state, player, ClassesDef.SLAVES, Classes.ALL)
					slaves.rebellion = maxi(slaves.rebellion, mood.rebellion)
					player.moods[ClassesDef.SLAVES] = slaves
				elif content.classes.rank_of(now) > content.classes.rank_of(before):
					Classes.strike(mood, Classes.DEGRADED, content.classes.degraded)
			if now.slaves:
				region.moods.clear()
		settle(content, state, place, player)


## All slaves of [param player] are free ([Rebellions]): so are the races held as slaves.
static func free_all(content: ContentDB, state: GameState, player: PlayerState) -> void:
	for race: String in player.standings.keys():
		if standing_of(content, player, race) != null and standing_of(content, player, race).slaves:
			change(content, state, player, race, content.classes.standing_freed)


## In how many months [param player] may change the standing of [param race] again; 0: now.
static func months_until(content: ContentDB, state: GameState, player: PlayerState, race: String) -> int:
	if not player.standings_set.has(race):
		return 0
	return maxi(player.standings_set[race] + content.classes.standing_months - state.turn, 0)


# --- Soldiers of other races ---

## Whom [param player] can recruit at [param site] by their faction and by the people who live there, as unit ids. Beneath the sea and in towns of
## strangers only the people there.
static func recruits_at(content: ContentDB, state: GameState, player: PlayerState, site: SiteState) -> PackedStringArray:
	var faction: FactionDef = content.get_faction(player.faction_id)
	var def: SiteDef = content.get_site(site.def_id)
	if faction == null or def == null:
		return PackedStringArray()
	if not other_race(content, player, def.race) or not content.races.has(def.race) or not Provision.active(state, player):
		return faction.recruits
	return content.races[def.race].levies if may_fight(content, player, def.race) else PackedStringArray()
