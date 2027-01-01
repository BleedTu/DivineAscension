class_name RegionInfo
extends RefCounted
## What the player reads about regions and control ([RegionControl]), shown by [TileBar], and the news of a region
## entering another band.


## Goods made each month, and how much of them the current player gets.
class Goods:
	var made: Dictionary[String, int] = {}
	var got: Dictionary[String, int] = {}


## The people of a region ([Population]) and whom they obey (a player's id, or [constant GameState.NOBODY]).
class People:
	var free: int = 0
	var working: int = 0
	var born: int = 0
	## How many the land feeds, and how well fed the others are ([Provision]).
	var start: int = 0
	var fed: int = 100
	## The elites among them, and how happy the commoners are ([Classes]).
	var elites: int = 0
	var happiness: int = 0
	## How loyal the commoners are, in percent, and how many more people came than left last month ([Migration]).
	var loyalty: int = 0
	var moved: int = 0
	## The places there are to live, and how many are taken ([Housing]).
	var places: int = 0
	var taken: int = 0
	var commander: int = GameState.NOBODY


## Something to look out for on a tile: a symbol of the interface, a number (0: none) and what it means.
class Note:
	var symbol: String = ""
	var number: int = 0
	var text: String = ""

	static func make(sign_of: String, words: String, count: int = 0) -> Note:
		var note: Note = Note.new()
		note.symbol = sign_of
		note.text = words
		note.number = count
		return note


static func people(world: int, region: int) -> People:
	var state: GameState = Game.core.state
	var lives: RegionMap.Region = state.worlds[world].regions.list[region]
	var found: People = People.new()
	found.free = lives.free_people()
	found.working = Population.workers_in(Game.content, state, world, region)
	var room: Housing.Room = Housing.of(Game.content, state, Vector2i(world, region))
	found.places = floori(room.places / 100.0)
	found.taken = ceili(room.needed() / 100.0)
	var born: Dictionary[String, int] = Population.births(Game.content, lives, Housing.births_percent(Game.content, room))
	for race: String in born:
		found.born += born[race]
	found.start = lives.start
	found.fed = lives.fed
	found.elites = lives.elite_people()
	found.happiness = lives.moods[ClassesDef.COMMONERS].happiness if lives.moods.has(ClassesDef.COMMONERS) else Game.content.classes.start
	found.loyalty = lives.moods[ClassesDef.COMMONERS].loyalty if lives.moods.has(ClassesDef.COMMONERS) else Game.content.classes.loyalty_people
	found.moved = lives.moved
	found.commander = Population.commander_of(Game.content, state, world, region)
	return found


## Whether the current player knows how the people of [param region] live: where they know who controls it.
static func knows_people(world: int, region: int) -> bool:
	var state: GameState = Game.core.state
	return Population.on(state, world) != null and not state.worlds[world].regions.list[region].ocean \
		and RegionControl.known_to(Game.content, state, state.current().id, world, region)


## The regions (world, region) where the current player holds a site or whose people obey them, their home's first.
static func own_regions() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var state: GameState = Game.core.state
	var me: PlayerState = state.current()
	var home: SiteState = state.get_site(me.home_site)
	var sites: Array[SiteState] = state.sites_of(me.id)
	if home != null and home.owner == me.id:
		sites.push_front(home)
	for site: SiteState in sites:
		if Population.region_at(state, site.pos) == null:
			continue
		var place: Vector2i = Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell))
		if not found.has(place):
			found.append(place)
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for region: int in map.list.size() if map != null else 0:
			if map.is_present(me.id, region) and not found.has(Vector2i(world, region)) \
					and Population.commander_of(Game.content, state, world, region) == me.id:
				found.append(Vector2i(world, region))
	return found


## Who [param owner_id] is: a player's name, or that nobody rules them.
static func owner_name(owner_id: int) -> String:
	var players: Array[PlayerState] = Game.core.state.players
	return players[owner_id].name if owner_id >= 0 and owner_id < players.size() else Lang.t("the wild")


## What to call [param army]: its kind of band, else its commander, else a guard.
static func army_name(army: ArmyState) -> String:
	if army.band != null:
		return Bands.name_of(Game.content, army)
	var leader: UnitDef = Game.content.get_unit(army.commander().def_id) if not army.leaderless() else null
	return leader.name if leader != null else Lang.t("Guard without a commander")


## Where merchants are going and what they carry ([Merchants]).
static func journey_text(state: GameState, army: ArmyState) -> String:
	var aim: SiteState = state.get_site(army.band.home if army.band.errand == BandState.HOME else army.band.mark)
	var says: String = "%s: %s" % [Bands.name_of(Game.content, army), Lang.t("on the way to %s") % TownNames.of(Game.content, aim) if aim != null else Lang.t("resting")]
	return says if army.band.goods.is_empty() else "%s. %s" % [says, Lang.t("They carry %s") % Economy.describe(army.band.goods)]


## How many captives [param army] drags along: the Deep Ones ([Horde]) and rebelling elites ([EliteRaids]) do.
static func captives_of(army: ArmyState) -> int:
	if not army.captives.is_empty():
		return Horde.count(army.captives)
	if army.band != null and not army.band.captives.is_empty():
		return Horde.count(army.band.captives)
	var rebellion: RebellionState = Game.core.state.players[army.owner].rebellion if army.owner >= 0 else null
	if rebellion == null or not rebellion.hauls.has(army.id):
		return 0
	return rebellion.hauls[army.id].people(Game.content.rebellions.kinds[ClassesDef.ELITES].sale_months)


static func race_name(race: String) -> String:
	if race == Classes.SLAVE:
		return Lang.t("Slaves")
	return Game.content.races[race].name if Game.content.races.has(race) else race.capitalize()


## What the people of [param race] call class [param class_id] ([member RaceDef.classes]); "" for those who have no names of their own.
static func class_name_of(race: String, class_id: String) -> String:
	if not Game.content.races.has(race) or not Game.content.races[race].classes.has(class_id):
		return ""
	return Game.content.races[race].classes[class_id]


## How well fed the people of a region are and what comes of it ([Provision]).
static func fed_text(fed: int) -> String:
	var text: String = Lang.t("Well fed: %d%%") % fed
	if fed > 100:
		return text + "\n" + Lang.t("More are born than usual")
	if fed == 100:
		return text
	text += "\n" + (Lang.t("Hungry: fewer are born") if fed > 50 else Lang.t("Hungry: nobody is born"))
	if Provision.work_percent(fed) < 100:
		text += "\n" + Lang.t("Their work makes only %d%%") % Provision.work_percent(fed)
	return text


## How full a region is and what comes of it ([Housing]).
static func room_text(places: int, taken: int) -> String:
	var text: String = Lang.t("%d of %d places to live are taken") % [taken, places]
	return text if taken <= places else text + "\n" + Lang.t("Too crowded: people are unhappy and fewer are born")


## How happy the commoners of a region are and what comes of it ([Classes]).
static func happy_text(happiness: int) -> String:
	var text: String = Lang.t("Happiness of the commoners: %d") % happiness
	return text if happiness >= Game.content.classes.calm else text + "\n" + Lang.t("Unhappy: they work and multiply less, and may rebel")


## How many more people came to a region than left it last month, or the other way round.
static func moved_text(moved: int) -> String:
	if moved > 0:
		return Lang.n("%d person moved here last month", "%d people moved here last month", moved) % moved
	return Lang.n("%d person moved away last month", "%d people moved away last month", -moved) % -moved


## What comes of the upkeep of [param site] that was not paid ([member SiteState.kept]).
static func unpaid_text(site: SiteState) -> String:
	return Lang.t("Its upkeep was not paid: it makes only %d%%") % (50 + floori(site.kept / 2.0))


## How much a building of kind [param def] makes on [param pos] because of the ground around it ([Yields]); [param viewer]: as far as
## that player knows.
static func ground_text(def: SiteDef, pos: WorldPos, viewer: int = GameState.NOBODY) -> String:
	return Lang.t("It makes %d%%: %d of the 8 tiles around it are good ground") % [Yields.percent(Game.content, Game.core.state, pos, def, viewer),
		Yields.around(Game.core.state, pos, def, viewer)]


## What good ground is for a building of kind [param def]: "Plains, Weald Clearing".
static func ground_names(def: SiteDef) -> String:
	var names: PackedStringArray = PackedStringArray()
	for terrain_id: String in def.ground:
		names.append(Game.content.get_terrain(terrain_id).name)
	return ", ".join(names)


## How far a site of kind [param site_id] reaches: the control it gives and how far it sees; "" for most.
static func reach_text(site_id: String, force: Vector2i) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if force.x > 0:
		parts.append(Lang.t("Control up to %d tiles away") % force.y)
	var far: int = Sight.far_of(Game.content, site_id)
	if far > Game.content.sight_site:
		parts.append(Lang.t("sees %d tiles") % far)
	return ", ".join(parts)


## Who supervises [param site], and what comes of it when elites are missing ([Supervisors]).
static func supervised_text(site: SiteState) -> String:
	var needed: int = Game.content.get_site(site.def_id).supervisors
	var there: int = Supervisors.at(Game.content, Game.core.state, site)
	var text: String = Lang.n("%d of %d supervisor", "%d of %d supervisors", needed) % [there, needed]
	if there >= needed or not Population.works(Game.content, Game.core.state, site):
		return text
	return Lang.t("%s: it makes only %d%%. Elites of its region supervise it.") % [text, Supervisors.percent(Game.content, Game.core.state, site)]


## The same for soldiers.
static func fed_army_text(fed: int) -> String:
	var text: String = Lang.t("Well fed: %d%%") % fed
	if fed == 100:
		return text
	text += "\n" + Lang.t("They deal %d%% of their usual damage") % Provision.damage_percent(fed)
	return text + ("\n" + Lang.t("They do not heal") if fed < 100 else "")


## Whom the people of a region obey ([method Population.commander_of]).
static func obeyed(commander: int) -> String:
	if commander == Game.core.state.current().id:
		return Lang.t("They obey you")
	return Lang.t("They obey %s") % owner_name(commander) if commander >= 0 else Lang.t("Independent: they obey nobody")


## What the crown of a region says: who holds its main tile ([method main_holder]).
static func crown_text(holder: int) -> String:
	if holder == Game.core.state.current().id:
		return Lang.t("You hold the main tile of this region")
	if holder == Sight.UNKNOWN:
		return Lang.t("You do not know who holds the main tile of this region")
	return Lang.t("%s holds the main tile of this region") % owner_name(holder) if holder >= 0 else Lang.t("Nobody holds the main tile of this region")


## The recruitments left this month at [param site] and how many there are: none for sites that are not yours.
static func recruits_left(site: SiteState) -> Vector2i:
	var state: GameState = Game.core.state
	if site.owner != state.current().id:
		return Vector2i.ZERO
	var all: int = RecruitCommand.slots_at(Game.content, state, site)
	return Vector2i(site.slots_left(all, state.turn), all)


## What a player's strength on a tile is made of: for each part a symbol, how much, and what it is.
static func reasons(parts: RegionControl.Parts) -> Array[Array]:
	return [["crown", parts.centre, Lang.t("From holding the main tile of the region")],
		["castle", parts.fort, Lang.t("From your home or a fort nearby")],
		["swords", parts.troops, Lang.t("From your troops nearby")],
		["unseen", parts.herald, Lang.t("From your veiled Herald in this region. Nobody knows whose it is")],
		["flag", parts.held, Lang.t("From holding the site here")],
		["ocean", parts.water, Lang.t("Through the water: half of your strength above or beneath")]]


## What to look out for on a tile; [param site]: the site there, as far as the current player knows.
static func notes(pos: WorldPos, terrain: TerrainDef, site: SiteState) -> Array[Note]:
	var state: GameState = Game.core.state
	var found: Array[Note] = []
	var biome: SeaDef.Biome = Depths.biome_at(Game.content, state, pos)
	if biome != null:
		found.append(Note.make("lantern", Lang.t("%s: armies see %d tiles far") % [biome.name, biome.sight], biome.sight))
	if Madness.source_at(Game.content, state, pos) > 0:
		found.append(Note.make("madness", Lang.t("It wears down the mind: every month here brings madness nearer to those who are not at home in the deep")))
		found.append(Note.make("weak_shots", Lang.t("Bows and slings do only %d%% of their damage in a battle here") % Game.content.sea_shots))
	var lane: Vector2i = Depths.current_at(state, pos)
	if lane.x >= 0:
		found.append(Note.make("current", Lang.t("A current: it carries armies up to %d tiles along when the month ends") % Depths.sea_of(Game.content, state, pos.world).current_speed))
	if terrain.harm_type == Perils.PRESSURE and Cult.gated(Game.content, state, state.current().id, pos):
		found.append(Note.make("pressure", Lang.t("The weight of the deep sea; your Deep Gate keeps it off your armies here")))
	elif terrain.harm_type == Perils.PRESSURE:
		found.append(Note.make("pressure", Lang.t("The weight of the deep sea: armies not born to it lose %d%% a month") % terrain.harm_percent))
	elif terrain.harm_percent > 0:
		var cold: bool = terrain.harm_type == "cold"
		found.append(Note.make("cold" if cold else "heat", (Lang.t("Bitter cold: armies without a shelter lose %d%% a month") if cold
			else Lang.t("Scorching heat: armies without a shelter lose %d%% a month")) % terrain.harm_percent))
	found.append_array(_sea_notes(pos, site))
	if terrain.conceals:
		found.append(Note.make("hidden", Lang.t("Hides armies")))
	var lying: int = Items.on_ground(state, pos).size()
	if lying > 0 and Sight.sees(Game.content, state, state.current().id, pos):
		found.append(Note.make("chest", Lang.n("%d item lies here: an army on this tile can take it (U)", "%d items lie here: an army on this tile can take them (U)", lying) % lying, lying))
	if state.current().marks.has(Pathfinder.node(pos)):
		found.append(Note.make("chest", Lang.t("Your map has a cross here: an army on this tile can dig with a shovel (U)")))
	for army: ArmyState in state.armies_at(pos):
		if Merchants.are(Game.content, army) and not Stealth.hidden_from(Game.content, state, state.current().id, army) and Sight.sees(Game.content, state, state.current().id, pos):
			found.append(Note.make("chest", journey_text(state, army)))
		elif Pirates.are(Game.content, army) and not army.band.goods.is_empty() and Sight.sees(Game.content, state, state.current().id, pos):
			found.append(Note.make("chest", Lang.t("%s with their loot: %s. Whoever beats them has it") % [Bands.name_of(Game.content, army), Economy.describe(army.band.goods)]))
		var dragged: int = captives_of(army)
		if dragged > 0 and not Stealth.hidden_from(Game.content, state, state.current().id, army) and Sight.sees(Game.content, state, state.current().id, pos):
			found.append(Note.make("slave", Lang.n("%s drag %d captive along. Whoever beats them sets the captive free", "%s drag %d captives along. Whoever beats them sets the captives free",
				dragged) % [Bands.name_of(Game.content, army) if army.band != null else owner_name(army.owner), dragged], dragged))
	if Infiltration.rules_of(Game.content, state, state.current().id) != null:
		var rot: int = floori(Infiltration.corruption_at(state, state.current().id, pos) / 10.0)
		if rot > 0:
			found.append(Note.make("unseen", Lang.t("%d%% of this region is secretly yours. From %d%% on a Tentacle Cultist can hide in its towns. Click the region for your orders") % [
				rot, Infiltration.rules_of(Game.content, state, state.current().id).town_from], rot))
	if site != null:
		var def: SiteDef = Game.content.get_site(site.def_id)
		var status: String = site_status(site)
		if not status.is_empty():
			var closed: bool = Population.is_closed(Game.content, state, site)
			found.append(Note.make("lock" if closed else ("house" if site.growing > 0 else "hammer"), status, 0 if closed else maxi(site.building, site.growing)))
		if site.kept < 100 and not def.upkeep.is_empty() and site.owner == state.current().id and Population.works(Game.content, state, site):
			found.append(Note.make("upkeep", unpaid_text(site)))
		if site.owner == state.current().id and Population.works(Game.content, state, site) and Supervisors.percent(Game.content, state, site) < 100:
			found.append(Note.make("elite", supervised_text(site)))
		if def.crew > 0 and site.building == 0 and not Garrisons.mans(Game.content, state, site) and site.owner == state.current().id:
			found.append(Note.make("soldier", crew_text(site)))
		if site.link != null and not Leviathan.veiled(state, state.current().id, site):
			found.append(Note.make("portal", Lang.t("Leads to %s (%d, %d)") % [MapView.world_name(site.link.world), site.link.cell.x, site.link.cell.y]))
		for trait_id: String in def.traits:
			var site_trait: SiteTraitDef = Game.content.site_traits[trait_id]
			found.append(Note.make(site_trait.icon, "%s: %s" % [site_trait.name, site_trait.description]))
		var guests: ArmyState = Gatherers.band_at(state, site)
		if guests != null and (site.owner == state.current().id or Sight.sees(Game.content, state, state.current().id, pos)):
			found.append(Note.make("gatherers", Lang.n("%s work here: for %d more month all it makes is theirs", "%s work here: for %d more months all it makes is theirs", guests.band.idle) % [
				Bands.name_of(Game.content, guests), guests.band.idle], guests.band.idle))
		if site.eggs > 0 and site.owner < 0 and Sight.sees(Game.content, state, state.current().id, pos):
			found.append(Note.make("eggs", Lang.n("%d egg lies here and waits for food", "%d eggs lie here and wait for food", site.eggs) % site.eggs, site.eggs))
		if site.eaten > 0 and site.owner < 0 and Sight.sees(Game.content, state, state.current().id, pos):
			found.append(Note.make("food", Lang.t("What this nest has eaten so far. The more it was, the greater the creatures it raises."), site.eaten))
		if site.larder != SiteState.NO_LARDER and Sight.sees(Game.content, state, state.current().id, pos):
			found.append(Note.make("food", Lang.t("It has nothing to eat: its people starve and its guards grow weak") if Caravans.starves(site)
				else Lang.n("Food for %d more month, if no caravan comes", "Food for %d more months, if no caravan comes", site.larder) % site.larder, maxi(site.larder, 0)))
		if site.emptied:
			found.append(Note.make("house", Lang.t("Its people have fled")))
		var held: int = Horde.count(site.captives)
		if held > 0 and Sight.sees(Game.content, state, state.current().id, pos):
			var thralls: SiteDef.Thralls = Game.content.get_site(site.def_id).thralls
			if thralls != null and thralls.dreams:
				found.append(Note.make("slave", Lang.n("%d captive sleeps here. Whoever takes the place sets them free", "%d captives sleep here. Whoever takes the place sets them free", held) % held, held))
			elif thralls != null and not thralls.is_pool() and thralls.offers == 0:
				found.append(Note.make("slave", Lang.n("%d captive works here. Whoever takes the place sets them free", "%d captives work here. Whoever takes the place sets them free", held) % held, held))
			elif site.owner >= 0 and Cult.of(Game.content, state.players[site.owner]) != null:
				found.append(Note.make("slave", Lang.n("%d captive is held here. Changed water makes Deep Ones of them, or they die for the Cube. Whoever takes the place sets them free",
					"%d captives are held here. Changed water makes Deep Ones of them, or they die for the Cube. Whoever takes the place sets them free", held) % held, held))
			else:
				found.append(Note.make("slave", Lang.n("%d captive is held here. Every month some are turned, until nobody is left. Whoever takes the place sets them free",
					"%d captives are held here. Every month some are turned, until nobody is left. Whoever takes the place sets them free", held) % held, held))
		if site.hidden and site.owner == state.current().id and site.building == 0:
			found.append(Note.make("unseen", Lang.t("Nobody else knows of this place. Each month it is discovered with %d%%") % Infiltration.site_risk(Game.content, state, site)))
		if site.cloaked and site.owner == state.current().id:
			found.append(Note.make("unseen", Lang.t("Hidden: nobody else sees this dock until somebody comes within one tile of it")))
		if site.water > 0 and site.owner == state.current().id:
			found.append(Note.make("ocean", Lang.n("The water here is changed for %d more month", "The water here is changed for %d more months", site.water) % site.water, site.water))
		if def.plunder != null:
			found.append(Note.make("chest", Lang.t("Whoever comes first takes all that is in it, once and for all")))
		if site.lasts > 0:
			found.append(Note.make("food", Lang.n("Eaten up in %d month. It draws the hunters of the deep", "Eaten up in %d months. It draws the hunters of the deep",
				site.lasts) % site.lasts, site.lasts))
		if def.holy:
			found.append(Note.make("holy", Lang.t("Holy")))
		if site.rumbling:
			found.append(Note.make("rumble", Lang.t("It rumbles: it erupts when the month ends")))
		if def.dry_every > 0:
			found.append(Note.make("dry", Lang.t("Run dry") if def.dry_after(site.worked) else Lang.t("Running dry")))
	if not Sight.sees(Game.content, state, state.current().id, pos):
		found.append(Note.make("unseen", Lang.t("Out of sight")))
	return found


## How many soldiers [param site] needs and has, and what they are for.
static func crew_text(site: SiteState) -> String:
	return Lang.t("%d of the %d soldiers it needs are here. Without them it gives no control, sees no farther than others and recruits nobody. Choose some under Troops (T) and leave them here.") % [
		Garrisons.at(Game.content, Game.core.state, site), Game.content.get_site(site.def_id).crew]


## Why [param site] makes nothing now; "" when it works.
static func site_status(site: SiteState) -> String:
	if Population.is_closed(Game.content, Game.core.state, site):
		return Lang.t("Closed: nobody works there")
	if Builders.missing_at(Game.content, Game.core.state, site):
		return Lang.n("Waits for a builder, %d month of work left", "Waits for a builder, %d months of work left", maxi(site.building, site.growing)) % maxi(site.building, site.growing)
	if site.building > 0:
		return Lang.n("Being built: %d month left", "Being built: %d months left", site.building) % site.building
	if site.growing > 0:
		return Lang.n("Grows into: %s, %d month left", "Grows into: %s, %d months left", site.growing) % [Game.content.get_site(Game.content.get_site(site.def_id).grows.into).name, site.growing]
	return ""


## What can be built on the land of tile [param cell]; empty where a site stands or nobody lives.
static func building_ground(world: int, cell: Vector2i) -> Array[SiteDef]:
	var state: GameState = Game.core.state
	var found: Array[SiteDef] = []
	var pos: WorldPos = WorldPos.at(world, cell)
	var peopled: bool = Population.region_at(state, pos) != null
	var sea: bool = Depths.sea_of(Game.content, state, world) != null
	if state.site_at(pos) != null:
		return found
	for building: SiteDef in Game.content.sites.values():
		if (peopled or (sea and building.thralls != null)) and BuildCommand.known_to(Game.content, state, state.current().id, building) and building.build.terrain.has(state.worlds[world].terrain_at(cell)):
			found.append(building)
	return found


static func name_of(world: int, region: int) -> String:
	return Game.content.regions.name_of(Game.core.state.worlds[world].regions.list[region].words)


## The goods of the held sites of [param region], as far as the current player knows.
static func goods(world: int, region: int) -> Goods:
	var sites: Array[SiteState] = []
	for site: SiteState in RegionControl.paying_sites(Game.content, Game.core.state, world, region):
		if Sight.known_owner(Game.content, Game.core.state, Game.core.state.current().id, site) >= 0:
			sites.append(site)
	return _goods_of(sites)


## The goods made on tile [param cell], as far as the current player knows. A site nobody holds pays nobody.
static func tile_goods(world: int, cell: Vector2i) -> Goods:
	var state: GameState = Game.core.state
	var site: SiteState = state.site_at(WorldPos.at(world, cell))
	var known: int = Sight.known_owner(Game.content, state, state.current().id, site) if site != null else Sight.UNKNOWN
	if known == Sight.UNKNOWN:
		return Goods.new()
	var sites: Array[SiteState] = [site]
	var found: Goods = _goods_of(sites)
	if known < 0:
		found.got.clear()
	return found


## What shows on the sea at [param pos] of what lies beneath it, what boats catch there, and how far those of a dock go ([Fishing]).
static func _sea_notes(pos: WorldPos, site: SiteState) -> Array[Note]:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var found: Array[Note] = []
	var def: SiteDef = Game.content.get_site(site.def_id) if site != null else null
	if def != null and def.fishing > 0:
		var near: Array[Fishing.Ground] = Fishing.in_reach(Game.content, state, pos, def.fishing, me)
		found.append(Note.make("fish", (Lang.n("Its boats fish %d ground on the sea, up to %d tiles away", "Its boats fish %d grounds on the sea, up to %d tiles away", near.size())
			% [near.size(), def.fishing]) if not near.is_empty() else Lang.t("You know no fishing or pearl ground near it: its boats go up to %d tiles far") % def.fishing, near.size()))
	if def != null and def.above != null and not def.above.catch_each.is_empty():
		found.append(Note.make("fish", Lang.t("Boats fish on the sea above it. Whoever holds it lowers what the boats of others get to %d%%") % Game.content.fishing_held))
	match Fishing.sign_at(Game.content, state, me, pos):
		Fishing.BUBBLES:
			found.append(Note.make("bubbles", Lang.t("The water bubbles: hot vents lie beneath")))
		Fishing.GLOW:
			found.append(Note.make("green_glow", Lang.t("A green glow from the deep: a Sunken City lies beneath")))
		Fishing.BIRDS, Fishing.GLIMMER:
			var ground: Fishing.Ground = Fishing.ground_at(Game.content, state, pos)
			if ground != null:
				found.append(Note.make("pearl" if ground.above.shows == Fishing.GLIMMER else "fish", ground_told(ground)))
	return found


## "Fishing ground: 10 food a month for the docks that reach it", and who shares it or lowers it.
static func ground_told(ground: Fishing.Ground) -> String:
	var state: GameState = Game.core.state
	var parts: PackedStringArray = PackedStringArray([Lang.t("%s: %s a month for a dock near it") % [ground.above.name, Economy.describe(ground.above.catch_each)]])
	var docks: int = Fishing.fished_by(Game.content, state, ground, state.current().id).size()
	if docks > 1:
		parts.append(Lang.n("%d dock shares it", "%d docks share it", docks) % docks)
	if Fishing.is_held(ground, state.current().id):
		parts.append(Lang.t("others hold the sea floor here, so your boats get only %d%%") % Game.content.fishing_held)
	return ", ".join(parts)


## What a building of kind [param def] would make on a tile with all its workers, and what the current player would get of it with
## the control they have there now.
static func planned_goods(pos: WorldPos, def: SiteDef) -> Goods:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var found: Goods = Goods.new()
	found.made = WorldRules.income_on(Game.content, state, def, pos, 0, null, me)
	var map: RegionMap = RegionControl.on(state, pos.world)
	var share: int = map.share_at(me, map.tile_of(pos.cell)) if map != null and def.thralls == null else 100
	var gold: int = Classes.gold_left_at(Game.content, state, state.current(), pos, true, not Classes.leaders_of(Game.content, state, me).is_empty())
	for resource_id: String in found.made:
		found.got[resource_id] = floori(found.made[resource_id] * share * (gold if resource_id == Classes.GOLD else Classes.WHOLE) / (100.0 * Classes.WHOLE))
	return found


static func _goods_of(sites: Array[SiteState]) -> Goods:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var found: Goods = Goods.new()
	var shares: Dictionary[String, int] = {}
	var led: bool = not Classes.leaders_of(Game.content, state, me).is_empty()
	for site: SiteState in sites:
		var paid: Dictionary[String, int] = WorldRules.site_income(Game.content, state, site)
		for resource_id: String in paid:
			found.made[resource_id] = (found.made[resource_id] if found.made.has(resource_id) else 0) + paid[resource_id]
			shares[resource_id] = (shares[resource_id] if shares.has(resource_id) else 0) + paid[resource_id] * RegionControl.goods_of(Game.content, state, me, site) \
				* (Classes.gold_left(Game.content, state, state.current(), site, led) if resource_id == Classes.GOLD else Classes.WHOLE)
	for resource_id: String in shares:
		if shares[resource_id] >= 100 * Classes.WHOLE:
			found.got[resource_id] = floori(shares[resource_id] / (100.0 * Classes.WHOLE))
	return found


## Who holds the main tile of [param region], as far as the current player knows: -1 for nobody (or no site there),
## [constant Sight.UNKNOWN] when they do not know.
static func main_holder(world: int, region: int) -> int:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var pos: WorldPos = WorldPos.at(world, state.worlds[world].regions.list[region].centre)
	if not Sight.explored(state, me, pos):
		return Sight.UNKNOWN
	var site: SiteState = state.site_at(pos)
	return Sight.known_owner(Game.content, state, me, site) if site != null else -1


static func band_name(band: String) -> String:
	match band:
		"wild":
			return Lang.t("wild")
		"contested":
			return Lang.t("contested")
		"held":
			return Lang.t("held")
		"core":
			return Lang.t("core")
	return band


## The news of a [constant GameEvent.CONTROL_CHANGED].
static func news(event: GameEvent) -> String:
	var map: RegionMap = Game.core.state.worlds[DictRead.get_int(event.data, "world")].regions
	var called: String = Game.content.regions.name_of(map.list[DictRead.get_int(event.data, "region")].words)
	var band: String = DictRead.get_string(event.data, "to")
	return (Lang.t("Your control of %s grows to %d: it is %s now.") if DictRead.get_bool(event.data, "up")
		else Lang.t("Your control of %s slips to %d: it is %s now.")) % [called, DictRead.get_int(event.data, "control"), band_name(band)]
