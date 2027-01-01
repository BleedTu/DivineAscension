class_name ContentDB
extends RefCounted
## All game content read from the data/ folder: terrain, worlds, units, factions and general rules.
##
## Responsible for: loading the JSON files (terrain, worlds, units, factions, sites, independents, rituals, items,
## events, secrets, victory, rules),
## turning them into typed defs and checking that every reference
## resolves (a faction's commander exists, a world's bands name real terrain...).
## Must never: hold game state. Content is read-only once loaded; the same content is shared by every game.

## One month of the calendar.
class Month:
	var name: String = ""
	var season: String = ""

## One level of experience ([Experience]): its name, the experience a unit of the reference power needs for it,
## and what it adds: [member percent] percent to hit points, attack, defense and strength, and morale.
class ExperienceLevel:
	var id: String = ""
	var name: String = ""
	var xp: int = 0
	var percent: int = 0
	var morale: int = 0

## The number (1 first) of the experience level with id [param level_id]; past the last when there is none.
func experience_level_index(level_id: String) -> int:
	for index: int in xp_levels.size():
		if xp_levels[index].id == level_id:
			return index + 1
	return xp_levels.size() + 1


## The command rank of every faction's hero ([member FactionDef.commander]).
const HERO_COMMAND_RANK: int = 10

const DEFAULT_DIR: String = "res://data"

## Problems found while loading; empty when the content is usable.
var errors: PackedStringArray = PackedStringArray()
## The mods loaded on top of the game's own content, in load order ([ModList]).
var mods: Array[ModList.Mod] = []
## Entries more than one mod changed, for the mod report: "units.json unit 'x': mod a, then mod b".
var mod_overlaps: PackedStringArray = PackedStringArray()
## Which mod last changed each entry, by "<file> <key> '<id>'".
var _changed_by: Dictionary[String, String] = {}
var terrain: Dictionary[String, TerrainDef] = {}
## Terrain ids in file order: the order the map view lists them in and saves use for their palette.
var terrain_order: PackedStringArray = PackedStringArray()
## The NPC faction of the merchants ([Merchants]); null for none.
var guild: FactionDef = null
## The NPC faction of the pirates ([Pirates]); null for none.
var pirates: FactionDef = null
var worlds: Dictionary[String, WorldDef] = {}
var world_order: PackedStringArray = PackedStringArray()
## The kinds of world a new game can be played on ([WorldTypeDef]), and their ids in file order: the first is the default.
var world_types: Dictionary[String, WorldTypeDef] = {}
var world_type_order: PackedStringArray = PackedStringArray()
## Every kind of unit as it is once it became a commander ([method UnitDef.as_commander]); not among [member units], for nobody recruits them.
var risen: Dictionary[String, UnitDef] = {}
## Races ([RaceDef]) and their ids in file order; what each kind of unit can wear once worked out ([method slots_of]).
var races: Dictionary[String, RaceDef] = {}
var race_order: PackedStringArray = PackedStringArray()
var _bodies: Dictionary[String, Dictionary] = {}
## How many items an army's baggage holds ([member ItemDef.room] adds to it).
var baggage: int = 24
## The map sizes a new game can have (data/rules.json "map"): the Mortal Realm's width and height in tiles; the
## other worlds follow it ([method world_size]). [member default_map_size] is picked unless the player chooses.
## What armies of ordinary soldiers pay for a step, by their kinds: worked out once ([method Traits.walk_costs]).
var walks: Dictionary[String, RefCounted] = {}
var map_sizes: Array[int] = [64, 128, 256, 512]
var default_map_size: int = 128
## Gate pairs joining worlds, in file order.
var gate_links: Array[GateLinkDef] = []
## Action points to step through a gate.
var gate_cost: int = 2
## What players stockpile and pay with (data/resources.json), and their ids in the order they are shown.
var resources: Dictionary[String, ResourceDef] = {}
var resource_order: PackedStringArray = PackedStringArray()
var units: Dictionary[String, UnitDef] = {}
var traits: Dictionary[String, TraitDef] = {}
var site_traits: Dictionary[String, SiteTraitDef] = {}
## Independents that move over the map ([Bands]), and how wild animals appear on a world with land for them: the chance
## each month in percent, the months without any after some did, and how many groups there are at most (on a world of the
## base size).
var bands: Dictionary[String, BandDef] = {}
## The first of them that lives as a swarm ([Swarm]); null for none.
var swarm_band: BandDef = null
## How groups that no player leads think and walk (data/rules.json "minds").
var minds: MindsDef = MindsDef.from_dict({})
## Madness ([Madness]): points for a month in a biome of the sea (its id) or beside a site (its kind), and for a battle against units of a
## tag; how many fade a month; how likely the Broken walk off, in percent; what the Lost become; whom they join.
var madness_biomes: Dictionary[String, int] = {}
var madness_sites: Dictionary[String, int] = {}
var madness_battle: int = 0
var madness_tag: String = ""
var madness_fades: int = 3
var madness_deserts: int = 10
var madness_becomes: Dictionary[String, String] = {}
var madness_faction: String = ""
## How the stars move ([Stars]).
var stars: StarsDef = StarsDef.new()
## How the Game Director paces what they do to the players (data/rules.json "director").
var director: DirectorDef = DirectorDef.new()
var wildlife_chance: int = 0
var wildlife_rest: int = 0
var wildlife_most: int = 0
## The same beneath the sea, and how many are there when a game begins.
var wildlife_sea: int = 0
var wildlife_sea_first: int = 0
## How rich in animals each biome of the sea is, in percent of the richest, by biome id; missing: 100.
var sea_life: Dictionary[String, int] = {}
## How new life comes to the seas ([SeaLife]): the chance in percent a month in an empty one, how far from the players' armies and sites, how
## long and how far around nothing comes where they killed something; and a hunter for those left in peace: how likely, how near [least, most].
var sea_chance: int = 20
var sea_away: int = 6
var sea_quiet_months: int = 12
var sea_quiet_tiles: int = 6
var sea_hunter_chance: int = 60
var sea_hunter_near: Vector2i = Vector2i(8, 12)
## What goes on in the deep ([Abyss]).
var abyss: AbyssDef = AbyssDef.new()
## Trait ids in file order.
var trait_order: PackedStringArray = PackedStringArray()
## Weapons units name by id (data/weapons.json).
var weapons: Dictionary[String, WeaponDef] = {}
## Battle spells casters know (data/spells.json).
var spells: Dictionary[String, SpellDef] = {}
var spell_order: PackedStringArray = PackedStringArray()
var factions: Dictionary[String, FactionDef] = {}
var faction_order: PackedStringArray = PackedStringArray()
## NPC factions ([member FactionDef.npc]), in file order; not in [member faction_order], which players choose from.
var npc_faction_order: PackedStringArray = PackedStringArray()
var sites: Dictionary[String, SiteDef] = {}
var groups: Dictionary[String, GroupDef] = {}
var battle_objects: Dictionary[String, BattleObjectDef] = {}
var battle_layouts: Dictionary[String, BattleLayoutDef] = {}
## The kinds of sites that guard what is near them beneath the sea, and those that keep the weight of the deep off ([member SiteDef.thralls]).
var reefs: PackedStringArray = PackedStringArray()
var deep_gates: PackedStringArray = PackedStringArray()
## And those whose light draws ships.
var false_lights: PackedStringArray = PackedStringArray()
var rituals: Dictionary[String, RitualDef] = {}
## Mercenary offers by id, and their ids in file order.
## Names of their own for sites, by kind ([TownNames]).
var site_names: Dictionary[String, PackedStringArray] = {}
var mercenaries: Dictionary[String, MercenaryDef] = {}
## How experienced mercenaries can be, and how far their price goes up and down each month, in percent.
var mercenary_levels: Array[MercenaryDef.Level] = []
var mercenary_spread: int = 0
var mercenary_order: PackedStringArray = PackedStringArray()
## Ritual ids in file order: the order they are listed and tried in.
var ritual_order: PackedStringArray = PackedStringArray()
var items: Dictionary[String, ItemDef] = {}
var item_order: PackedStringArray = PackedStringArray()
var loot_tables: Dictionary[String, LootTableDef] = {}
var events: Dictionary[String, EventDef] = {}
## Event ids in file order: the order they are weighed in.
var event_order: PackedStringArray = PackedStringArray()
var secrets: Dictionary[String, SecretDef] = {}
## Regions and control (data/regions.json).
var regions: RegionsDef = RegionsDef.new()
## The classes of the people (data/classes.json).
var classes: ClassesDef = ClassesDef.from_dict({}, PackedStringArray())
## How rebellions go (data/rebellions.json).
var rebellions: RebellionsDef = RebellionsDef.new()
## Ways to win besides conquest (data/victory.json), in file order.
var victories: Array[VictoryDef] = []
## Whether there are a Chaos level and random events at all (data/rules.json "chaos" "enabled").
var chaos_enabled: bool = true
## The Chaos level: where it starts, its monthly rise and its top, and the monthly event chance (percent, plus
## percent per point of Chaos).
var chaos_start: int = 0
## Percent chance that a damage roll at its maximum rolls again and adds (an "exploding" die); very rare.
var explode_chance: float = 4.0
## Wounds ([Wounds]): a blow taking at least this percent of a unit's most hit points, or an exploding roll, is a
## heavy blow; each heavy blow wounds a surviving unit with this percent chance (one new wound a battle at most).
var wound_threshold: int = 35
var wound_chance: int = 30
## The trait ids that are wounds, in data order.
var wound_ids: PackedStringArray = PackedStringArray()
## The debug panel (F12) and its cheats ([DebugCommand]) can be used by human players.
var debug_tools: bool = false
var chaos_per_month: int = 1
var chaos_max: int = 100
var event_chance: float = 12.0
var event_chance_per_chaos: float = 0.4
var diagonal_movement: bool = true
## Battle length in rounds; the defender holds when time runs out.
var max_rounds: int = 60
## Battlefield height in squares, and its narrowest width (big armies widen it).
var field_height: int = 20
var min_field_width: int = 28
## Battlefield height for big armies at most, and the open columns behind each army.
var field_height_max: int = 120
## Big armies make the field taller: this many times the square root of the squares the bigger side covers
## (at least [member field_height]), so an army stands about a quarter as deep as the field is tall.
var field_tallness: float = 2.0
var field_margin: int = 8
## Empty columns between the armies when a battle starts.
var middle_gap: int = 14
## The fog of war ([Sight]): how many tiles around them a player's armies and sites see.
var sight_army: int = 3
var sight_site: int = 2
## What boats get above ground that others hold beneath the sea, in percent ([Fishing]).
var fishing_held: int = 50
## The sites whose boats fish ([member SiteDef.fishing]), and those with something to fish above them: ids.
var fishing_docks: PackedStringArray = PackedStringArray()
var fishing_grounds: PackedStringArray = PackedStringArray()
## What a building with workers makes in percent with no good ground around it, and how much more for each good tile ([Yields]).
var ground_least: int = 60
var ground_each: int = 10
## An ambush ([Stealth]): the empty columns between the armies, and the rounds the surprised side does nothing.
var ambush_gap: int = 2
## Battles beneath the sea: the damage of bows, slings and the like there, in percent; and for who has [constant TraitDef.AQUATIC_ADAPTED] the
## chance (percent) that a blow or shot does more, how much more (percent), and at most.
var sea_shots: int = 10
var adapted_chance: int = 7
var adapted_more: int = 25
var adapted_most: int = 6
## What a shell with thorns gives back of the damage it takes ([constant TraitDef.THORNS]): this many percent, at most so much.
var thorns_share: int = 15
var thorns_most: int = 4
## What a flare does to everybody beside the burning one, friend or foe, from the least to the most ([constant TraitDef.FLARES]).
var flare_damage: Vector2i = Vector2i(4, 9)
var ambush_rounds: int = 2
## How much less often ranged attacks hit a unit in cover.
var cover_penalty: float = 0.2
## Share of an army lost before its units start to flee, without commanders ([method Battle.break_point]).
var rout_losses: float = 0.5
## How much later an army breaks for each command rank of its highest-ranked commander still fighting, and for
## each rank of the highest-ranked commander of its side's other armies (shares of the army).
var morale_rank_step: float = 0.02
var morale_support_step: float = 0.01
## How much sooner an army breaks once every commander it had has fallen or fled.
var morale_leader_lost: float = 0.15
## Battle orders ([member ArmyState.battle_order], see rules.json): a holding defender sallies once the
## attackers' strength is below this share of its own, or after this round.
var sally_strength: float = 0.7
var hold_rounds: int = 40
## An alarm shell ([constant TraitDef.ALARM_SHELL]) may sound from this round on, with this chance in percent each round.
var alarm_from: int = 7
var alarm_chance: int = 15
## Units on a wall hit those below this much more often.
var shoot_down: float = 0.1
## A sortie ([Sortie]): how near an enemy must come to the gate (squares), the percent of losses that calls it back, how many
## rounds the gate waits after the first is home and stays open at most, and how much more morale those left outside have
## than what they roll against.
var sortie_range: int = 10
var sortie_losses: int = 33
var sortie_wait: int = 2
var sortie_open: int = 12
var sortie_nerve: int = 2
## Hit and run: rounds of melee before a charging unit falls back, and how far it falls back; how near an enemy
## may come before a ranged unit steps back.
var run_melee_rounds: int = 2
var run_back_steps: int = 3
var skirmish_range: int = 2
## How many more steps a unit walks to reach the kind of enemy its army prefers rather than the nearest.
var focus_detour: int = 3
## Hit points units regain each month, as a percentage of their maximum.
var heal_percent: int = 10
var calendar: Array[Month] = []
## Experience (data/rules.json "experience"; [Experience]): what a battle gives, how much more strong units and
## commanders need, and the levels in order.
var xp_survive: int = 2
var xp_kill: int = 1
var xp_damage: int = 10
var xp_commander: float = 2.0
var xp_power_reference: float = 25.0
var xp_power_exponent: float = 0.5
var xp_levels: Array[ExperienceLevel] = []
## Each unit kind's experience factor once worked out ([method Experience.factor]).
var xp_factors: Dictionary[String, float] = {}
## The experience each kind of unit needs for each level, and what it is at each level, once worked out
## ([method Experience.level_at], [method Experience.at_level]), by unit id.
var xp_needed: Dictionary[String, PackedInt32Array] = {}
var xp_raised: Dictionary[String, Array] = {}
## Relations between players (data/rules.json "relations"; [Relations]): the lines between levels, the standing
## each level starts at, what a battle and a site taken cost, and how much a grudge fades each month.
var relation_hostile_below: int = -25
var relation_friendly_from: int = 25
var relation_allied_from: int = 60
var relation_start: Dictionary[String, int] = {"hostile": -50, "neutral": 0, "friendly": 40, "allied": 80}
var relation_battle: int = 25
var relation_site_taken: int = 15
var relation_recover: int = 1


## The worlds a game starting on [param start_world] is played on: that world first, then every world joined
## to it through gates (directly or through other worlds), then every sealed world (reached only through a
## ritual) with the worlds joined to it, in the order of data/worlds.json. With [param with_sealed] false,
## only the worlds that can be reached from the start without a ritual.
func worlds_linked_from(start_world: String, with_sealed: bool = true) -> PackedStringArray:
	var found: PackedStringArray = _linked_from(start_world, with_sealed)
	# Subworlds come with their parent, whatever their gates say.
	for world_id: String in world_order:
		if not found.has(world_id) and found.has(worlds[world_id].subworld_of):
			found.append(world_id)
	return found


## [param world_id]'s parent world for a subworld, else [param world_id] itself.
func parent_of(world_id: String) -> String:
	var def: WorldDef = get_world(world_id)
	return def.subworld_of if def != null and not def.subworld_of.is_empty() else world_id


## The subworlds of [param world_id], in file order.
func subworlds_of(world_id: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for other: String in world_order:
		if worlds[other].subworld_of == world_id:
			found.append(other)
	return found


## How big [param world_id] is in a game of [param map_size] (0: the base size, see [member WorldDef.width]):
## [member WorldDef.size_share] of the map size, square; a subworld is its parent's size.
func world_size(world_id: String, map_size: int) -> Vector2i:
	var def: WorldDef = get_world(parent_of(world_id))
	if def == null:
		return Vector2i.ZERO
	if map_size <= 0:
		return Vector2i(def.width, def.height)
	var side: int = maxi(roundi(map_size * def.size_share), 16)
	return Vector2i(side, side)


## How many times the base size's area [param world_id] has in a game of [param map_size]: what its counts grow
## by ([method WorldDef.scaled]).
func area_ratio(world_id: String, map_size: int) -> float:
	var def: WorldDef = get_world(parent_of(world_id))
	if def == null:
		return 1.0
	var size: Vector2i = world_size(world_id, map_size)
	return float(size.x * size.y) / float(def.width * def.height)


func _linked_from(start_world: String, with_sealed: bool) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray([start_world])
	_add_linked(found)
	if not with_sealed:
		return found
	for world_id: String in world_order:
		if not found.has(world_id) and worlds[world_id].sealed:
			found.append(world_id)
			_add_linked(found)
	return found


## Adds to [param found] every world joined through gates to a world already in it, in file order.
func _add_linked(found: PackedStringArray) -> void:
	var grew: bool = true
	while grew:
		grew = false
		for world_id: String in world_order:
			if found.has(world_id):
				continue
			for link: GateLinkDef in gate_links:
				if link.worlds.has(world_id) and (found.has(link.worlds[0]) or found.has(link.worlds[1])):
					found.append(world_id)
					grew = true
					break


## Loads every content file from [param dir], then the changes of [param with_mods] in their order. Check
## [member errors] before using the result.
##
## A mod's content file holds only the entries it changes, under the same key ("units", "factions"...). An
## entry whose id is new is added. One whose id exists changes that entry: the fields it gives replace the
## old ones (fields holding objects are changed field by field in turn), "<field>+": [...] adds to a list
## field instead of replacing it, "replace": true replaces the whole entry and "remove": true removes it.
## A mod's rules.json changes the rules the same way.
static func load_from_dir(dir: String = DEFAULT_DIR, with_mods: Array[ModList.Mod] = []) -> ContentDB:
	var db: ContentDB = ContentDB.new()
	db.mods = with_mods
	for entry: Dictionary in db._read_list(dir, "resources.json", "resources"):
		var resource: ResourceDef = ResourceDef.from_dict(entry, db.errors)
		db._add(db.resources, resource.id, resource, "resource")
		db.resource_order.append(resource.id)
	for entry: Dictionary in db._read_list(dir, "terrain.json", "terrain"):
		var def: TerrainDef = TerrainDef.from_dict(entry, db.errors)
		db._add(db.terrain, def.id, def, "terrain")
		db.terrain_order.append(def.id)
	for entry: Dictionary in db._read_list(dir, "worlds.json", "worlds"):
		var def: WorldDef = WorldDef.from_dict(entry, db.errors)
		db._add(db.worlds, def.id, def, "world")
		if not def.inside:
			db.world_order.append(def.id)
	for entry: Dictionary in db._read_list(dir, "world_types.json", "world_types"):
		var type: WorldTypeDef = WorldTypeDef.from_dict(entry, db.errors)
		db._add(db.world_types, type.id, type, "world type")
		db.world_type_order.append(type.id)
	for entry: Dictionary in db._read_list(dir, "rituals.json", "rituals"):
		var ritual: RitualDef = RitualDef.from_dict(entry, db.errors)
		db._add(db.rituals, ritual.id, ritual, "ritual")
		db.ritual_order.append(ritual.id)
	for entry: Dictionary in db._read_list(dir, "mercenaries.json", "offers"):
		var offer: MercenaryDef = MercenaryDef.from_dict(entry, db.errors)
		db._add(db.mercenaries, offer.id, offer, "mercenary offer")
		db.mercenary_order.append(offer.id)
	for entry: Dictionary in db._read_list(dir, "mercenaries.json", "levels"):
		db.mercenary_levels.append(MercenaryDef.Level.from_dict(entry))
	db.mercenary_spread = clampi(DictRead.get_int(db._read_file(dir.path_join("mercenaries.json")), "spread"), 0, 90)
	for entry: Dictionary in db._read_list(dir, "races.json", "races"):
		var race: RaceDef = RaceDef.from_dict(entry, db.errors)
		db._add(db.races, race.id, race, "race")
		db.race_order.append(race.id)
	for entry: Dictionary in db._read_list(dir, "items.json", "items"):
		var item: ItemDef = ItemDef.from_dict(entry, db.errors)
		db._add(db.items, item.id, item, "item")
		db.item_order.append(item.id)
	for entry: Dictionary in db._read_list(dir, "items.json", "loot_tables"):
		var table: LootTableDef = LootTableDef.from_dict(entry, db.errors)
		db._add(db.loot_tables, table.id, table, "loot table")
	for entry: Dictionary in db._read_list(dir, "events.json", "events"):
		var event_def: EventDef = EventDef.from_dict(entry, db.errors)
		db._add(db.events, event_def.id, event_def, "event")
		db.event_order.append(event_def.id)
	for entry: Dictionary in db._read_list(dir, "secrets.json", "secrets"):
		var secret: SecretDef = SecretDef.from_dict(entry, db.errors)
		db._add(db.secrets, secret.id, secret, "secret")
	for entry: Dictionary in db._read_list(dir, "victory.json", "victories"):
		var victory: VictoryDef = VictoryDef.from_dict(entry, db.errors)
		for other: VictoryDef in db.victories:
			if other.id == victory.id:
				db.errors.append("duplicate victory id '%s'" % victory.id)
		db.victories.append(victory)
	for entry: Dictionary in db._read_list(dir, "worlds.json", "gates"):
		db.gate_links.append(GateLinkDef.from_dict(entry, db.errors))
	for entry: Dictionary in db._read_list(dir, "weapons.json", "weapons"):
		var weapon: WeaponDef = WeaponDef.from_dict(entry, "weapon list", db.errors)
		db._add(db.weapons, weapon.id, weapon, "weapon")
	for entry: Dictionary in db._read_list(dir, "spells.json", "spells"):
		var spell: SpellDef = SpellDef.from_dict(entry, db.errors)
		db._add(db.spells, spell.id, spell, "spell")
		db.spell_order.append(spell.id)
	for entry: Dictionary in db._read_list(dir, "traits.json", "traits"):
		var trait_def: TraitDef = TraitDef.from_dict(entry, db.errors)
		db._add(db.traits, trait_def.id, trait_def, "trait")
		db.trait_order.append(trait_def.id)
		if trait_def.wound:
			db.wound_ids.append(trait_def.id)
	for entry: Dictionary in db._read_list(dir, "units.json", "units"):
		var def: UnitDef = UnitDef.from_dict(entry, db.errors, db.weapons, db.spells)
		var own: PackedStringArray = def.traits
		def.traits = PackedStringArray()
		for trait_id: String in own:
			if db.traits.has(trait_id):
				def.add_trait(db.traits[trait_id], db.weapons, db.spells)
			else:
				db.errors.append("unit '%s': unknown trait '%s'" % [def.id, trait_id])
		db._add(db.units, def.id, def, "unit")
	for entry: Dictionary in db._read_list(dir, "factions.json", "factions"):
		var def: FactionDef = FactionDef.from_dict(entry, db.errors)
		db._add(db.factions, def.id, def, "faction")
		if def.npc:
			db.npc_faction_order.append(def.id)
			if def.trade != null and db.guild == null:
				db.guild = def
			if def.piracy != null and db.pirates == null:
				db.pirates = def
		else:
			db.faction_order.append(def.id)
	for entry: Dictionary in db._read_list(dir, "sites.json", "sites"):
		var def: SiteDef = SiteDef.from_dict(entry, db.errors)
		db._add(db.sites, def.id, def, "site")
		if def.thralls != null and not def.thralls.layout.is_empty():
			db.reefs.append(def.id)
		if def.thralls != null and def.thralls.gate:
			db.deep_gates.append(def.id)
		if def.thralls != null and def.thralls.lures > 0:
			db.false_lights.append(def.id)
	var named: Dictionary = DictRead.get_dict(db._read_file(dir.path_join("sites.json")), "names")
	for kind: Variant in named:
		db.site_names[str(kind)] = DictRead.get_string_array(named, str(kind))
	for entry: Dictionary in db._read_list(dir, "site_traits.json", "site_traits"):
		var site_trait: SiteTraitDef = SiteTraitDef.from_dict(entry, db.errors)
		db._add(db.site_traits, site_trait.id, site_trait, "site trait")
	for entry: Dictionary in db._read_list(dir, "bands.json", "bands"):
		var band: BandDef = BandDef.from_dict(entry, db.errors)
		db._add(db.bands, band.id, band, "band")
		if band.swarm != null and db.swarm_band == null:
			db.swarm_band = band
	var wildlife: Dictionary = DictRead.get_dict(db._read_file(dir.path_join("bands.json")), "wildlife")
	db.wildlife_chance = clampi(DictRead.get_int(wildlife, "chance"), 0, 100)
	db.wildlife_rest = maxi(DictRead.get_int(wildlife, "rest"), 0)
	db.wildlife_most = maxi(DictRead.get_int(wildlife, "most"), 0)
	db.wildlife_sea = maxi(DictRead.get_int(wildlife, "sea_most", db.wildlife_most), 0)
	var sea: Dictionary = DictRead.get_dict(wildlife, "sea")
	db.sea_chance = clampi(DictRead.get_int(sea, "chance", db.sea_chance), 0, 100)
	db.sea_away = maxi(DictRead.get_int(sea, "away", db.sea_away), 0)
	db.sea_quiet_months = maxi(DictRead.get_int(sea, "quiet_months", db.sea_quiet_months), 0)
	db.sea_quiet_tiles = maxi(DictRead.get_int(sea, "quiet_tiles", db.sea_quiet_tiles), 0)
	db.sea_hunter_chance = clampi(DictRead.get_int(sea, "hunter_chance", db.sea_hunter_chance), 0, 100)
	db.abyss = AbyssDef.from_dict(DictRead.get_dict(wildlife, "abyss"))
	db.sea_hunter_near = MindsDef._pair(sea, "hunter_near", db.sea_hunter_near, 0)
	var life: Dictionary = DictRead.get_dict(DictRead.get_dict(wildlife, "sea"), "life")
	for biome_id: Variant in life:
		db.sea_life[str(biome_id)] = clampi(DictRead.get_int(life, str(biome_id), 100), 0, 100)
	db.wildlife_sea_first = maxi(DictRead.get_int(wildlife, "sea_first"), 0)
	for def: SiteDef in db.sites.values():
		for trait_id: String in def.traits:
			if db.site_traits.has(trait_id) and not db.site_traits[trait_id].band.is_empty():
				def.band = db.site_traits[trait_id].band
	for entry: Dictionary in db._read_list(dir, "independents.json", "groups"):
		var def: GroupDef = GroupDef.from_dict(entry, db.errors)
		db._add(db.groups, def.id, def, "independent group")
	for entry: Dictionary in db._read_list(dir, "battlefield.json", "objects"):
		var def: BattleObjectDef = BattleObjectDef.from_dict(entry, db.errors)
		db._add(db.battle_objects, def.id, def, "battle object")
	for entry: Dictionary in db._read_list(dir, "battlefield.json", "layouts"):
		var def: BattleLayoutDef = BattleLayoutDef.from_dict(entry, db.errors)
		db._add(db.battle_layouts, def.id, def, "battle layout")
	db._read_rules(dir)
	db._read_regions(dir)
	db._read_classes(dir)
	db._read_rebellions(dir)
	db._check_references()
	db._translate()
	# A faction's hero (its starting commander) always counts most.
	for faction_id: String in db.faction_order:
		var hero: UnitDef = db.get_unit(db.get_faction(faction_id).commander)
		if hero != null:
			hero.command_rank = HERO_COMMAND_RANK
	for unit: UnitDef in db.units.values():
		if not unit.commander:
			var leader: UnitDef = unit.as_commander()
			db.risen[leader.id] = leader
	return db


func get_secret(id: String) -> SecretDef:
	if not secrets.has(id):
		return null
	return secrets[id]


func get_victory(id: String) -> VictoryDef:
	for victory: VictoryDef in victories:
		if victory.id == id:
			return victory
	return null


## The ways a player of [param faction_id] can win besides conquest: global ones first, then the faction's own.
func victories_for(faction_id: String) -> Array[VictoryDef]:
	var found: Array[VictoryDef] = []
	for victory: VictoryDef in victories:
		if victory.faction.is_empty():
			found.append(victory)
	for victory: VictoryDef in victories:
		if not victory.faction.is_empty() and victory.faction == faction_id:
			found.append(victory)
	return found


func get_item(id: String) -> ItemDef:
	if not items.has(id):
		return null
	return items[id]


func get_loot_table(id: String) -> LootTableDef:
	if not loot_tables.has(id):
		return null
	return loot_tables[id]


func get_event(id: String) -> EventDef:
	if not events.has(id):
		return null
	return events[id]


func get_terrain(id: String) -> TerrainDef:
	if not terrain.has(id):
		return null
	return terrain[id]


func get_trait(id: String) -> TraitDef:
	if not traits.has(id):
		return null
	return traits[id]


## The traits of the sites of kind [param site_id].
func traits_of_site(site_id: String) -> Array[SiteTraitDef]:
	var found: Array[SiteTraitDef] = []
	if sites.has(site_id):
		for trait_id: String in sites[site_id].traits:
			if site_traits.has(trait_id):
				found.append(site_traits[trait_id])
	return found


## The traits named in [param ids] that exist.
func traits_of(ids: PackedStringArray) -> Array[TraitDef]:
	var found: Array[TraitDef] = []
	for trait_id: String in ids:
		if traits.has(trait_id):
			found.append(traits[trait_id])
	return found


func get_unit(id: String) -> UnitDef:
	if units.has(id):
		return units[id]
	return risen[id] if risen.has(id) else null


## What a unit of kind [param id] is once it became a commander; null when it is one already.
func commander_of(id: String) -> UnitDef:
	return risen[id + UnitDef.RISEN] if risen.has(id + UnitDef.RISEN) else null


## The kind of world with [param id]; the default for "" (saves from before there were any), null for one that does not exist.
func get_world_type(id: String) -> WorldTypeDef:
	if id.is_empty() and not world_type_order.is_empty():
		return world_types[world_type_order[0]]
	return world_types[id] if world_types.has(id) else null


## The race of [param unit]: the one it names, else the first with one of its tags, else the first of all; null without any races.
func race_of(unit: UnitDef) -> RaceDef:
	if race_order.is_empty():
		return null
	if races.has(unit.race):
		return races[unit.race]
	for id: String in race_order:
		for tag: String in races[id].tags:
			if unit.tags.has(tag):
				return races[id]
	return races[race_order[0]]


## How many items of each kind [param unit] can wear: its race's slots, with its own changes.
func slots_of(unit: UnitDef) -> Dictionary[String, int]:
	if not _bodies.has(unit.id):
		var body: Dictionary[String, int] = {}
		var race: RaceDef = race_of(unit)
		if race != null:
			body.assign(race.slots)
		body.merge(unit.slots, true)
		_bodies[unit.id] = body
	return _bodies[unit.id]


func get_faction(id: String) -> FactionDef:
	if not factions.has(id):
		return null
	return factions[id]


## The kinds of sites that [param fits] (SiteDef -> bool) says yes to, for [method GameState.sites_of_kinds].
func sites_that(fits: Callable) -> PackedStringArray:
	var kinds: PackedStringArray = PackedStringArray()
	for def: SiteDef in sites.values():
		if fits.call(def) == true:
			kinds.append(def.id)
	return kinds


func get_site(id: String) -> SiteDef:
	if not sites.has(id):
		return null
	return sites[id]


func get_group(id: String) -> GroupDef:
	if not groups.has(id):
		return null
	return groups[id]


func get_battle_object(id: String) -> BattleObjectDef:
	if not battle_objects.has(id):
		return null
	return battle_objects[id]


func get_battle_layout(id: String) -> BattleLayoutDef:
	if not battle_layouts.has(id):
		return null
	return battle_layouts[id]


func get_ritual(id: String) -> RitualDef:
	if not rituals.has(id):
		return null
	return rituals[id]


func get_mercenary(id: String) -> MercenaryDef:
	if not mercenaries.has(id):
		return null
	return mercenaries[id]


## The mercenary offers a player of [param faction_id] may get, in file order.
func mercenaries_for(faction_id: String) -> Array[MercenaryDef]:
	var found: Array[MercenaryDef] = []
	for offer_id: String in mercenary_order:
		if mercenaries.has(offer_id) and mercenaries[offer_id].faction == faction_id:
			found.append(mercenaries[offer_id])
	return found


## The rituals a player of [param faction_id] may cast, in file order.
func rituals_for(faction_id: String) -> Array[RitualDef]:
	var found: Array[RitualDef] = []
	for ritual_id: String in ritual_order:
		if rituals.has(ritual_id) and rituals[ritual_id].open_to(faction_id):
			found.append(rituals[ritual_id])
	return found


func get_world(id: String) -> WorldDef:
	if not worlds.has(id):
		return null
	return worlds[id]


## The calendar month for a turn number (turn 0 is the first month).
func month_for_turn(turn: int) -> Month:
	if calendar.is_empty():
		var fallback: Month = Month.new()
		fallback.name = Lang.t("Month %d") % (turn + 1)
		return fallback
	return calendar[turn % calendar.size()]


## The year (starting at 1) a turn number falls in.
func year_for_turn(turn: int) -> int:
	return floori(float(turn) / float(maxi(calendar.size(), 1))) + 1


## The entries under [param key] in [param file_name]: the game's own, with every mod's changes made.
func _read_list(dir: String, file_name: String, key: String) -> Array[Dictionary]:
	var path: String = dir.path_join(file_name)
	if not FileAccess.file_exists(path):
		errors.append("missing content file %s" % path)
		return []
	var entries: Array[Dictionary] = DictRead.get_dict_array(_read_file(path), key)
	for mod: ModList.Mod in mods:
		var mod_path: String = mod.path.path_join("data").path_join(file_name)
		if FileAccess.file_exists(mod_path):
			for change: Dictionary in DictRead.get_dict_array(_read_file(mod_path), key):
				_apply_change(entries, change, mod, "%s %s" % [file_name, key])
	return entries


## The JSON object in [param path]; {} (and an error) when it is none.
func _read_file(path: String) -> Dictionary:
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		errors.append("%s is not a JSON object" % path)
		return {}
	return parsed


## Makes one mod entry's change to [param entries] (see [method load_from_dir]).
func _apply_change(entries: Array[Dictionary], change: Dictionary, mod: ModList.Mod, what: String) -> void:
	var id: String = DictRead.get_string(change, "id")
	var at: int = -1
	for index: int in entries.size():
		if not id.is_empty() and DictRead.get_string(entries[index], "id") == id:
			at = index
	var removing: bool = DictRead.get_bool(change, "remove")
	var replacing: bool = DictRead.get_bool(change, "replace")
	var fields: Dictionary = change.duplicate(true)
	fields.erase("remove")
	fields.erase("replace")
	var entry_key: String = "%s '%s'" % [what, id]
	if at < 0:
		if removing:
			errors.append("mod '%s' removes %s '%s', which does not exist" % [mod.id, what, id])
		else:
			entries.append(_merged({}, fields))
			_changed_by[entry_key] = mod.id
		return
	if _changed_by.has(entry_key) and _changed_by[entry_key] != mod.id:
		mod_overlaps.append("%s: mod %s, then mod %s" % [entry_key, _changed_by[entry_key], mod.id])
	_changed_by[entry_key] = mod.id
	if removing:
		entries.remove_at(at)
	elif replacing:
		entries[at] = _merged({}, fields)
	else:
		entries[at] = _merged(entries[at], fields)


## [param base] with [param changes] made: given fields replace, objects change field by field, and
## "<field>+" adds its list to the list in <field>.
static func _merged(base: Dictionary, changes: Dictionary) -> Dictionary:
	var result: Dictionary = base.duplicate(true)
	for key: Variant in changes:
		var field: String = str(key)
		var value: Variant = changes[key]
		if field.ends_with("+") and value is Array:
			var list_field: String = field.trim_suffix("+")
			var list: Array = []
			if result.has(list_field) and result[list_field] is Array:
				var old: Array = result[list_field]
				list.append_array(old)
			var added: Array = value
			list.append_array(added)
			result[list_field] = list
		elif value is Dictionary and result.has(field) and result[field] is Dictionary:
			var old_fields: Dictionary = result[field]
			var new_fields: Dictionary = value
			result[field] = _merged(old_fields, new_fields)
		else:
			result[field] = value
	return result


## data/regions.json with the mods' changes, which name only the fields they change, like those to rules.json.
func _read_regions(dir: String) -> void:
	var data: Dictionary = _read_file(dir.path_join("regions.json"))
	for mod: ModList.Mod in mods:
		var mod_path: String = mod.path.path_join("data").path_join("regions.json")
		if FileAccess.file_exists(mod_path):
			data = _merged(data, _read_file(mod_path))
	regions = RegionsDef.from_dict(data, errors)
	regions.check(self)


## data/classes.json with the mods' changes; a mod that names "classes" replaces the whole list, "factions" adds to it.
func _read_classes(dir: String) -> void:
	var data: Dictionary = _read_file(dir.path_join("classes.json"))
	for mod: ModList.Mod in mods:
		var mod_path: String = mod.path.path_join("data").path_join("classes.json")
		if FileAccess.file_exists(mod_path):
			data = _merged(data, _read_file(mod_path))
	classes = ClassesDef.from_dict(data, errors)
	classes.check(self)


## data/rebellions.json with the mods' changes; without the file nobody rebels.
func _read_rebellions(dir: String) -> void:
	var path: String = dir.path_join("rebellions.json")
	var data: Dictionary = _read_file(path) if FileAccess.file_exists(path) else {}
	for mod: ModList.Mod in mods:
		var mod_path: String = mod.path.path_join("data").path_join("rebellions.json")
		if FileAccess.file_exists(mod_path):
			data = _merged(data, _read_file(mod_path))
	rebellions = RebellionsDef.from_dict(data, errors)
	rebellions.check(self)


func _read_rules(dir: String) -> void:
	var path: String = dir.path_join("rules.json")
	if not FileAccess.file_exists(path):
		errors.append("missing content file %s" % path)
		return
	var data: Dictionary = _read_file(path)
	for mod: ModList.Mod in mods:
		var mod_path: String = mod.path.path_join("data").path_join("rules.json")
		if FileAccess.file_exists(mod_path):
			data = _merged(data, _read_file(mod_path))
	diagonal_movement = DictRead.get_bool(data, "diagonal_movement", true)
	var map: Dictionary = DictRead.get_dict(data, "map")
	if map.has("sizes"):
		map_sizes.clear()
		for raw: Variant in DictRead.get_array(map, "sizes"):
			var size: int = roundi(DictRead.to_float(raw))
			if size >= 16 and size <= 1024:
				map_sizes.append(size)
		if map_sizes.is_empty():
			errors.append("rules.json map: no sizes between 16 and 1024")
			map_sizes.append(64)
	default_map_size = DictRead.get_int(map, "default", default_map_size)
	if not map_sizes.has(default_map_size):
		errors.append("rules.json map: the default size %d is not one of the sizes" % default_map_size)
		default_map_size = map_sizes[0]
	gate_cost = clampi(DictRead.get_int(data, "gate_cost", 2), 1, 100)
	debug_tools = DictRead.get_bool(data, "debug_tools", false)
	var combat: Dictionary = DictRead.get_dict(data, "combat")
	max_rounds = maxi(DictRead.get_int(combat, "max_rounds", 60), 1)
	field_height = clampi(DictRead.get_int(combat, "field_height", 20), 4, 100)
	min_field_width = clampi(DictRead.get_int(combat, "min_field_width", 28), 8, 400)
	field_height_max = clampi(DictRead.get_int(combat, "field_height_max", 120), field_height, 200)
	field_tallness = clampf(DictRead.get_float(combat, "field_tallness", 2.0), 0.0, 10.0)
	field_margin = clampi(DictRead.get_int(combat, "field_margin", 8), 0, 100)
	baggage = maxi(DictRead.get_int(DictRead.get_dict(data, "items"), "baggage", baggage), 0)
	minds = MindsDef.from_dict(DictRead.get_dict(data, "minds"))
	var madness: Dictionary = DictRead.get_dict(data, "madness")
	var points: Dictionary = DictRead.get_dict(madness, "biomes")
	for key: Variant in points:
		madness_biomes[str(key)] = maxi(DictRead.get_int(points, str(key)), 0)
	points = DictRead.get_dict(madness, "sites")
	for key: Variant in points:
		madness_sites[str(key)] = maxi(DictRead.get_int(points, str(key)), 0)
	madness_battle = maxi(DictRead.get_int(DictRead.get_dict(madness, "battle"), "points"), 0)
	madness_tag = DictRead.get_string(DictRead.get_dict(madness, "battle"), "tag")
	madness_fades = maxi(DictRead.get_int(madness, "fades", 3), 0)
	madness_deserts = clampi(DictRead.get_int(madness, "deserts", 10), 0, 100)
	madness_faction = DictRead.get_string(madness, "faction")
	var becomes: Dictionary = DictRead.get_dict(madness, "becomes")
	for key: Variant in becomes:
		madness_becomes[str(key)] = DictRead.get_string(becomes, str(key))
	stars = StarsDef.from_dict(DictRead.get_dict(data, "stars"))
	director = DirectorDef.from_dict(DictRead.get_dict(data, "director"))
	var sight: Dictionary = DictRead.get_dict(data, "sight")
	sight_army = clampi(DictRead.get_int(sight, "army", 3), 1, 20)
	sight_site = clampi(DictRead.get_int(sight, "site", 2), 1, 20)
	var good_ground: Dictionary = DictRead.get_dict(data, "ground")
	ground_least = clampi(DictRead.get_int(good_ground, "least", 60), 0, 100)
	ground_each = clampi(DictRead.get_int(good_ground, "each", 10), 0, 100)
	fishing_held = clampi(DictRead.get_int(DictRead.get_dict(data, "fishing"), "held", 50), 1, 100)
	ambush_gap = clampi(DictRead.get_int(combat, "ambush_gap", 2), 2, 100)
	var beneath: Dictionary = DictRead.get_dict(combat, "beneath_the_sea")
	sea_shots = clampi(DictRead.get_int(beneath, "shots", 10), 0, 100)
	adapted_chance = clampi(DictRead.get_int(beneath, "adapted_chance", 7), 0, 100)
	adapted_more = maxi(DictRead.get_int(beneath, "adapted_more", 25), 0)
	adapted_most = maxi(DictRead.get_int(beneath, "adapted_most", 6), 0)
	thorns_share = clampi(DictRead.get_int(combat, "thorns_share", 15), 0, 100)
	thorns_most = maxi(DictRead.get_int(combat, "thorns_most", 4), 0)
	flare_damage = MindsDef._pair(combat, "flare_damage", flare_damage, 0)
	ambush_rounds = clampi(DictRead.get_int(combat, "ambush_rounds", 2), 0, 10)
	middle_gap = clampi(DictRead.get_int(combat, "middle_gap", 14), 2, 100)
	cover_penalty = clampf(DictRead.get_float(combat, "cover_penalty", 0.2), 0.0, 1.0)
	rout_losses = clampf(DictRead.get_float(combat, "rout_losses", 0.5), 0.0, 1.0)
	morale_rank_step = clampf(DictRead.get_float(combat, "morale_rank_step", 0.02), 0.0, 0.2)
	morale_support_step = clampf(DictRead.get_float(combat, "morale_support_step", 0.01), 0.0, 0.2)
	morale_leader_lost = clampf(DictRead.get_float(combat, "morale_leader_lost", 0.15), 0.0, 1.0)
	sally_strength = clampf(DictRead.get_float(combat, "sally_strength", 0.7), 0.0, 10.0)
	alarm_from = maxi(DictRead.get_int(combat, "alarm_from", 7), 1)
	alarm_chance = clampi(DictRead.get_int(combat, "alarm_chance", 15), 0, 100)
	hold_rounds = clampi(DictRead.get_int(combat, "hold_rounds", 40), 0, 1000)
	shoot_down = clampf(DictRead.get_float(combat, "shoot_down", 0.1), 0.0, 1.0)
	var sortie: Dictionary = DictRead.get_dict(combat, "sortie")
	sortie_range = maxi(DictRead.get_int(sortie, "range", 10), 1)
	sortie_losses = clampi(DictRead.get_int(sortie, "losses", 33), 1, 100)
	sortie_wait = maxi(DictRead.get_int(sortie, "wait", 2), 0)
	sortie_open = maxi(DictRead.get_int(sortie, "open", 12), 1)
	sortie_nerve = DictRead.get_int(sortie, "nerve", 2)
	run_melee_rounds = clampi(DictRead.get_int(combat, "run_melee_rounds", 2), 1, 100)
	run_back_steps = clampi(DictRead.get_int(combat, "run_back_steps", 3), 1, 100)
	skirmish_range = clampi(DictRead.get_int(combat, "skirmish_range", 2), 1, 100)
	focus_detour = clampi(DictRead.get_int(combat, "focus_detour", 3), 0, 100)
	explode_chance = clampf(DictRead.get_float(combat, "explode_chance", 4.0), 0.0, 100.0)
	wound_threshold = clampi(DictRead.get_int(combat, "wound_threshold", 35), 1, 100)
	wound_chance = clampi(DictRead.get_int(combat, "wound_chance", 30), 0, 100)
	heal_percent = clampi(DictRead.get_int(combat, "heal_percent", 10), 0, 100)
	var chaos: Dictionary = DictRead.get_dict(data, "chaos")
	chaos_enabled = DictRead.get_bool(chaos, "enabled", true)
	chaos_max = maxi(DictRead.get_int(chaos, "max", 100), 1)
	chaos_start = clampi(DictRead.get_int(chaos, "start", 0), 0, chaos_max)
	chaos_per_month = DictRead.get_int(chaos, "per_month", 1)
	event_chance = clampf(DictRead.get_float(chaos, "event_chance", 12.0), 0.0, 100.0)
	event_chance_per_chaos = maxf(DictRead.get_float(chaos, "event_chance_per_chaos", 0.4), 0.0)
	var experience: Dictionary = DictRead.get_dict(data, "experience")
	xp_survive = maxi(DictRead.get_int(experience, "survive", 2), 0)
	xp_kill = maxi(DictRead.get_int(experience, "kill", 1), 0)
	xp_damage = maxi(DictRead.get_int(experience, "damage", 10), 0)
	xp_commander = maxf(DictRead.get_float(experience, "commander", 2.0), 0.1)
	xp_power_reference = maxf(DictRead.get_float(experience, "power_reference", 25.0), 1.0)
	xp_power_exponent = clampf(DictRead.get_float(experience, "power_exponent", 0.5), 0.0, 2.0)
	var last_xp: int = 0
	for entry: Dictionary in DictRead.get_dict_array(experience, "levels"):
		var level: ExperienceLevel = ExperienceLevel.new()
		level.id = DictRead.get_string(entry, "id")
		level.name = DictRead.get_string(entry, "name", level.id)
		level.xp = DictRead.get_int(entry, "xp")
		level.percent = DictRead.get_int(entry, "percent")
		level.morale = DictRead.get_int(entry, "morale")
		if level.xp <= last_xp:
			errors.append("experience level '%s': xp must be more than the level before's (%d)" % [level.id, last_xp])
			continue
		last_xp = level.xp
		xp_levels.append(level)
	var relations: Dictionary = DictRead.get_dict(data, "relations")
	relation_hostile_below = clampi(DictRead.get_int(relations, "hostile_below", -25), -99, 0)
	relation_friendly_from = clampi(DictRead.get_int(relations, "friendly_from", 25), 1, 99)
	relation_allied_from = clampi(DictRead.get_int(relations, "allied_from", 60), relation_friendly_from + 1, 100)
	var starts: Dictionary = DictRead.get_dict(relations, "start")
	for level_id: String in ["hostile", "neutral", "friendly", "allied"]:
		if starts.has(level_id):
			relation_start[level_id] = clampi(DictRead.get_int(starts, level_id), -100, 100)
	relation_start["hostile"] = mini(relation_start["hostile"], relation_hostile_below - 1)
	relation_battle = maxi(DictRead.get_int(relations, "battle", 25), 0)
	relation_site_taken = maxi(DictRead.get_int(relations, "site_taken", 15), 0)
	relation_recover = maxi(DictRead.get_int(relations, "recover", 1), 0)
	for entry: Dictionary in DictRead.get_dict_array(data, "calendar"):
		var month: Month = Month.new()
		month.name = DictRead.get_string(entry, "name")
		month.season = DictRead.get_string(entry, "season")
		calendar.append(month)


## The names in data/bands.json and data/site_traits.json, and the camps of the sites that have such traits.
func _check_bands() -> void:
	for site_trait: SiteTraitDef in site_traits.values():
		if not site_trait.grants.is_empty() and not traits.has(site_trait.grants):
			errors.append("site trait '%s' grants unknown trait '%s'" % [site_trait.id, site_trait.grants])
		if not site_trait.offer.is_empty() and not mercenaries.has(site_trait.offer):
			errors.append("site trait '%s' names unknown mercenary offer '%s'" % [site_trait.id, site_trait.offer])
	for site: SiteDef in sites.values():
		for trait_id: String in site.traits:
			if not site_traits.has(trait_id):
				errors.append("site '%s' has unknown site trait '%s'" % [site.id, trait_id])
		if not site.band.is_empty() and not bands.has(site.band):
			errors.append("site '%s': its trait names unknown band '%s'" % [site.id, site.band])
		if not site.band.is_empty() and not (site.is_lair and site.capturable):
			errors.append("site '%s': where independents gather needs a lair block and must be capturable" % site.id)
	for group: GroupDef in groups.values():
		if not group.band.is_empty() and not bands.has(group.band):
			errors.append("group '%s' names unknown band '%s'" % [group.id, group.band])
	for band: BandDef in bands.values():
		var lands: PackedStringArray = PackedStringArray()
		if band.queen != null:
			lands.append_array(band.queen.terrain)
			if not units.has(band.queen.unit):
				errors.append("band '%s': unknown queen '%s'" % [band.id, band.queen.unit])
		if band.animals != null:
			lands.append_array(band.animals.terrain)
			if not units.has(band.animals.unit):
				errors.append("band '%s': unknown animal '%s'" % [band.id, band.animals.unit])
		if band.hunts != null:
			for shunned: String in band.hunts.shuns:
				if not bands.has(shunned):
					errors.append("band '%s' shuns unknown band '%s'" % [band.id, shunned])
		for terrain_id: String in lands:
			if not terrain.has(terrain_id):
				errors.append("band '%s' names unknown terrain '%s'" % [band.id, terrain_id])
		for good: String in band.takes:
			if not resources.has(good):
				errors.append("band '%s' takes unknown resource '%s'" % [band.id, good])
		for wanted: String in band.seeks:
			if not resources.has(wanted) and not [BandDef.SETTLEMENT, BandDef.LARGE, BandDef.ITEMS].has(wanted):
				errors.append("band '%s' seeks unknown '%s'" % [band.id, wanted])
		for unit_id: String in band.stays:
			if not units.has(unit_id):
				errors.append("band '%s': unknown unit '%s' stays at home" % [band.id, unit_id])
		if band.brood != null:
			for kind: BandDef.Kind in band.brood.kinds:
				if not units.has(kind.unit):
					errors.append("band '%s' raises unknown unit '%s'" % [band.id, kind.unit])
	for faction: FactionDef in factions.values():
		if faction.dynasty != null and (get_unit(faction.dynasty.queen) == null or get_unit(faction.dynasty.heir) == null or get_site(faction.dynasty.palace) == null):
			errors.append("faction '%s': its dynasty names an unknown unit or site" % faction.id)
		if faction.realm != null:
			_check_realm(faction.id, faction.realm)
		if faction.trade != null:
			_check_trade(faction.id, faction.trade)
		if faction.piracy != null:
			_check_piracy(faction.id, faction.piracy)
		if faction.cult != null:
			faction.cult.check(self, "faction '%s'" % faction.id)
		if faction.horde != null:
			_check_horde(faction.id, faction.horde)
		if faction.relic != null and (get_item(faction.relic.item) == null or get_site(faction.relic.temple) == null):
			errors.append("faction '%s': its relic names an unknown item or temple" % faction.id)
	for site: SiteDef in sites.values():
		for lot: SiteDef.Lot in site.thralls.lots if site.thralls != null else [] as Array[SiteDef.Lot]:
			for unit_id: String in lot.units:
				if not units.has(unit_id):
					errors.append("site '%s' makes unknown unit '%s'" % [site.id, unit_id])
		for weave: SiteDef.Weave in site.thralls.weaves if site.thralls != null else [] as Array[SiteDef.Weave]:
			if not units.has(weave.unit):
				errors.append("site '%s' makes unknown unit '%s'" % [site.id, weave.unit])
		if site.thralls != null and not site.thralls.layout.is_empty() and not battle_layouts.has(site.thralls.layout):
			errors.append("site '%s' names unknown battle layout '%s'" % [site.id, site.thralls.layout])
		if not site.race.is_empty() and not regions.people_growth.has(site.race):
			errors.append("site '%s': people of unknown race '%s'" % [site.id, site.race])


## Shows the content's names, descriptions and texts in the player's language ([Lang]); the data stays English.
func _translate() -> void:
	var defs: Array[Object] = []
	for collection: Dictionary in [resources, terrain, worlds, world_types, races, units, weapons, spells, factions, sites, groups, battle_objects,
			rituals, items, events, secrets, traits, site_traits, bands]:
		for def: Object in collection.values():
			defs.append(def)
	for victory: VictoryDef in victories:
		defs.append(victory)
	for unit: UnitDef in units.values():
		for weapon: WeaponDef in unit.weapons:
			defs.append(weapon)
	for month: Month in calendar:
		defs.append(month)
	for kind: ClassesDef.Kind in classes.all():
		defs.append(kind)
	for standing: ClassesDef.Standing in classes.standings:
		defs.append(standing)
	for level: ExperienceLevel in xp_levels:
		defs.append(level)
	for faction: FactionDef in factions.values():
		if faction.subject != null:
			for rank: SubjectDef.Rank in faction.subject.ranks:
				defs.append(rank)
		if faction.senate != null:
			for proposal: SenateDef.Proposal in faction.senate.proposals:
				defs.append(proposal)
		if faction.coalitions != null:
			for banner: CoalitionsDef.Banner in faction.coalitions.banners:
				defs.append(banner)
	for race: RaceDef in races.values():
		for class_id: String in race.classes:
			race.classes[class_id] = Lang.t(race.classes[class_id])
	for site: SiteDef in sites.values():
		if site.above != null:
			defs.append(site.above)
	for def: Object in defs:
		for field: String in ["name", "description", "text"]:
			var value: Variant = def.get(field)
			if value is String and not str(value).is_empty():
				def.set(field, Lang.t(str(value)))


func _add(into: Dictionary, id: String, def: RefCounted, kind: String) -> void:
	if id.is_empty():
		return
	if into.has(id):
		errors.append("duplicate %s id '%s'" % [kind, id])
		return
	into[id] = def


## Reports resource ids in [param amounts] that data/resources.json does not have.
func _check_resources(amounts: Dictionary[String, int], what: String) -> void:
	for resource_id: String in amounts:
		if not resources.has(resource_id):
			errors.append("%s names unknown resource '%s'" % [what, resource_id])


## What one of [param resource_id] is worth to the AI, beside one gold.
func resource_value(resource_id: String) -> float:
	return resources[resource_id].value if resources.has(resource_id) else 1.0


func _check_references() -> void:
	for kind: String in ["huge", "large", "caster", "shooter", "shield", "swift", "other"]:
		if not madness_becomes.is_empty() and (not madness_becomes.has(kind) or not units.has(madness_becomes[kind])):
			errors.append("rules.json madness: becomes names no unit for '%s'" % kind)
	for spell: SpellDef in spells.values():
		if not spell.hatch_unit.is_empty() and not units.has(spell.hatch_unit):
			errors.append("spell '%s' hatches unknown unit '%s'" % [spell.id, spell.hatch_unit])
	for unit: UnitDef in units.values():
		_check_resources(unit.cost, "unit '%s'" % unit.id)
	for site: SiteDef in sites.values():
		_check_resources(site.income, "site '%s'" % site.id)
		if site.fishing > 0:
			fishing_docks.append(site.id)
		if site.above != null and not site.above.catch_each.is_empty():
			_check_resources(site.above.catch_each, "what is fished above site '%s'" % site.id)
			fishing_grounds.append(site.id)
		_check_resources(site.bounty, "site '%s'" % site.id)
	for ritual: RitualDef in rituals.values():
		_check_resources(ritual.cost, "ritual '%s'" % ritual.id)
		_check_resources(ritual.gain, "ritual '%s'" % ritual.id)
	for offer: MercenaryDef in mercenaries.values():
		_check_resources(offer.goods, "mercenary offer '%s'" % offer.id)
	for item: ItemDef in items.values():
		_check_resources(item.income, "item '%s'" % item.id)
	for faction: FactionDef in factions.values():
		_check_resources(faction.start_resources, "faction '%s'" % faction.id)
		for site_id: String in faction.gathers:
			_check_resources(faction.gathered_at(site_id), "faction '%s'" % faction.id)
	for trait_def: TraitDef in traits.values():
		for weapon_id: String in trait_def.weapons:
			if not weapons.has(weapon_id):
				errors.append("trait '%s': unknown weapon '%s'" % [trait_def.id, weapon_id])
		for spell_id: String in trait_def.spells:
			if not spells.has(spell_id):
				errors.append("trait '%s': unknown spell '%s'" % [trait_def.id, spell_id])
		for terrain_id: String in trait_def.terrain_cost:
			if not terrain.has(terrain_id):
				errors.append("trait '%s': unknown terrain '%s'" % [trait_def.id, terrain_id])
	for item: ItemDef in items.values():
		for trait_id: String in item.traits:
			if not traits.has(trait_id):
				errors.append("item '%s': unknown trait '%s'" % [item.id, trait_id])
		for trait_id: String in item.treats:
			if not traits.has(trait_id) or not traits[trait_id].wound:
				errors.append("item '%s' treats '%s', which is not a wound in data/traits.json" % [item.id, trait_id])
	for world: WorldDef in worlds.values():
		for terrain_id: String in world.referenced_terrain():
			if not terrain.has(terrain_id):
				errors.append("world '%s' names unknown terrain '%s'" % [world.id, terrain_id])
	for type: WorldTypeDef in world_types.values():
		for band: WorldDef.Band in type.elevation_bands:
			if band.terrain != WorldDef.LOWLAND and not terrain.has(band.terrain):
				errors.append("world type '%s' names unknown terrain '%s'" % [type.id, band.terrain])
		if not type.ford.is_empty() and not terrain.has(type.ford):
			errors.append("world type '%s' names unknown terrain '%s'" % [type.id, type.ford])
	for world: WorldDef in worlds.values():
		for site_id: String in world.referenced_sites():
			if not sites.has(site_id):
				errors.append("world '%s' names unknown site '%s'" % [world.id, site_id])
	for world: WorldDef in worlds.values():
		if world.subworld_of.is_empty():
			continue
		if not worlds.has(world.subworld_of):
			errors.append("world '%s' is a subworld of unknown world '%s'" % [world.id, world.subworld_of])
		elif not worlds[world.subworld_of].subworld_of.is_empty():
			errors.append("world '%s' is a subworld of '%s', itself a subworld" % [world.id, world.subworld_of])
		elif world.sealed:
			errors.append("world '%s' is a subworld, so it cannot be sealed" % world.id)
	for link: GateLinkDef in gate_links:
		if not sites.has(link.site):
			errors.append("gate names unknown site '%s'" % link.site)
		for terrain_id: String in link.terrain:
			if not terrain.has(terrain_id):
				errors.append("gate '%s' names unknown terrain '%s'" % [link.site, terrain_id])
		if link.stacked and link.worlds.size() == 2 and worlds.has(link.worlds[0]) and worlds.has(link.worlds[1]) \
				and parent_of(link.worlds[0]) != parent_of(link.worlds[1]):
			errors.append("gate '%s' is stacked, so it joins a world and its subworld (or two of its subworlds)" % link.site)
		for world_id: String in link.worlds:
			if not worlds.has(world_id):
				errors.append("gate '%s' names unknown world '%s'" % [link.site, world_id])
		for world_id: String in link.guards:
			if not link.worlds.has(world_id):
				errors.append("gate '%s' guards world '%s' it does not join" % [link.site, world_id])
			if not groups.has(link.guards[world_id]):
				errors.append("gate '%s' names unknown group '%s'" % [link.site, link.guards[world_id]])
	for site: SiteDef in sites.values():
		if not site.guard.is_empty() and not groups.has(site.guard):
			errors.append("site '%s' names unknown group '%s'" % [site.id, site.guard])
		if site.buried and site.plunder == null:
			errors.append("site '%s' is buried but has nothing to plunder" % site.id)
		if site.plunder != null and not site.plunder.leaves.is_empty() and not sites.has(site.plunder.leaves):
			errors.append("site '%s' leaves unknown site '%s'" % [site.id, site.plunder.leaves])
		if site.is_lair and not units.has(site.grow_unit):
			errors.append("site '%s' grows unknown unit '%s'" % [site.id, site.grow_unit])
		if not site.rare_unit.is_empty() and not units.has(site.rare_unit):
			errors.append("site '%s' grows unknown unit '%s'" % [site.id, site.rare_unit])
		if site.is_lair and not site.cleared_into.is_empty() and not sites.has(site.cleared_into):
			errors.append("site '%s' clears into unknown site '%s'" % [site.id, site.cleared_into])
	_find_ground()
	_check_bands()
	for race: RaceDef in races.values():
		race.check(self)
	abyss.check(self)
	for item: ItemDef in items.values():
		if not item.fuses.is_empty() and not traits.has(item.fuses):
			errors.append("item '%s' fuses into unknown trait '%s'" % [item.id, item.fuses])
		if not item.shows.is_empty() and (not sites.has(item.shows) or not sites[item.shows].buried):
			errors.append("item '%s' shows '%s', which is nothing buried" % [item.id, item.shows])
	for site: SiteDef in sites.values():
		if site.grows != null:
			_check_resources(site.grows.cost, "site '%s'" % site.id)
			if not sites.has(site.grows.into):
				errors.append("site '%s' grows into unknown site '%s'" % [site.id, site.grows.into])
		if site.build != null:
			_check_resources(site.build.cost, "site '%s'" % site.id)
			for terrain_id: String in site.build.terrain:
				if get_terrain(terrain_id) == null:
					errors.append("site '%s' is built on unknown terrain '%s'" % [site.id, terrain_id])
		for unit_id: String in site.ships.kinds if site.ships != null else PackedStringArray():
			if not units.has(unit_id) or units[unit_id].carries == 0:
				errors.append("site '%s' builds '%s', which is no ship" % [site.id, unit_id])
		for unit_id: String in site.garrison:
			if not units.has(unit_id):
				errors.append("site '%s' garrisons unknown unit '%s'" % [site.id, unit_id])
		if not site.loot.is_empty() and not loot_tables.has(site.loot):
			errors.append("site '%s' names unknown loot table '%s'" % [site.id, site.loot])
		if not site.battle_layout.is_empty() and not battle_layouts.has(site.battle_layout):
			errors.append("site '%s' names unknown battle layout '%s'" % [site.id, site.battle_layout])
	for unit: UnitDef in units.values():
		for biome_id: String in unit.wreck:
			if not sites.has(unit.wreck[biome_id]):
				errors.append("unit '%s' sinks into unknown site '%s'" % [unit.id, unit.wreck[biome_id]])
	for layout: BattleLayoutDef in battle_layouts.values():
		for object_id: String in layout.referenced_objects():
			if not battle_objects.has(object_id):
				errors.append("battle layout '%s' names unknown object '%s'" % [layout.id, object_id])
	for terrain_def: TerrainDef in terrain.values():
		if not terrain_def.ground.is_empty() and (not terrain.has(terrain_def.ground) or terrain_def.ground == terrain_def.id):
			errors.append("terrain '%s' names unknown ground '%s'" % [terrain_def.id, terrain_def.ground])
		for scatter: BattleLayoutDef.Scatter in terrain_def.battle:
			if not battle_objects.has(scatter.object):
				errors.append("terrain '%s' names unknown battle object '%s'" % [terrain_def.id, scatter.object])
	for offer: MercenaryDef in mercenaries.values():
		if not offer.faction.is_empty() and not factions.has(offer.faction):
			errors.append("mercenary offer '%s' names unknown faction '%s'" % [offer.id, offer.faction])
		if not offer.race.is_empty() and not races.has(offer.race):
			errors.append("mercenary offer '%s' names unknown race '%s'" % [offer.id, offer.race])
		if not units.has(offer.unit):
			errors.append("mercenary offer '%s' names unknown unit '%s'" % [offer.id, offer.unit])
	for kind: String in site_names:
		if not sites.has(kind):
			errors.append("sites.json names unknown site '%s' in names" % kind)
	for level: MercenaryDef.Level in mercenary_levels:
		if experience_level_index(level.level) > xp_levels.size():
			errors.append("mercenaries name unknown experience level '%s'" % level.level)
	for ritual: RitualDef in rituals.values():
		if not ritual.faction.is_empty() and not factions.has(ritual.faction):
			errors.append("ritual '%s' names unknown faction '%s'" % [ritual.id, ritual.faction])
		if ritual.kind == RitualDef.ITEM and not items.has(ritual.item):
			errors.append("ritual '%s' gives unknown item '%s'" % [ritual.id, ritual.item])
		if ritual.kind == RitualDef.BESTOW and not traits.has(ritual.trait_id):
			errors.append("ritual '%s' bestows unknown trait '%s'" % [ritual.id, ritual.trait_id])
		if ritual.boon and (get_faction(ritual.faction) == null or get_faction(ritual.faction).cult == null or get_faction(ritual.faction).cult.offering == null):
			errors.append("ritual '%s' is an offering for a faction without a god who answers" % ritual.id)
		for site_id: String in ritual.counts:
			if not sites.has(site_id):
				errors.append("ritual '%s' counts units for unknown site '%s'" % [ritual.id, site_id])
		for site_id: String in ritual.sites:
			if not sites.has(site_id):
				errors.append("ritual '%s' needs unknown site '%s'" % [ritual.id, site_id])
		if ritual.calling != null:
			ritual.calling.check(self, "ritual '%s'" % ritual.id)
		if ritual.kind == RitualDef.SUMMON and not units.has(ritual.unit):
			errors.append("ritual '%s' summons unknown unit '%s'" % [ritual.id, ritual.unit])
		if ritual.kind == RitualDef.TRAVEL and ritual.world != RitualDef.ANY_WORLD and not worlds.has(ritual.world):
			errors.append("ritual '%s' travels to unknown world '%s'" % [ritual.id, ritual.world])
		for commander_id: String in ritual.commanders:
			if not units.has(commander_id):
				errors.append("ritual '%s' names unknown commander '%s'" % [ritual.id, commander_id])
		if ritual.kind == RitualDef.OPEN_WAY:
			if not worlds.has(ritual.world):
				errors.append("ritual '%s' opens the way to unknown world '%s'" % [ritual.id, ritual.world])
			if not sites.has(ritual.site):
				errors.append("ritual '%s' opens the way with unknown site '%s'" % [ritual.id, ritual.site])
		if not ritual.secret.is_empty() and not secrets.has(ritual.secret):
			errors.append("ritual '%s' needs unknown secret '%s'" % [ritual.id, ritual.secret])
		for requirement: RequirementDef in ritual.requires:
			for problem: String in requirement.problems(self):
				errors.append("ritual '%s' needs %s" % [ritual.id, problem])
	for victory: VictoryDef in victories:
		if not victory.faction.is_empty() and not factions.has(victory.faction):
			errors.append("victory '%s' names unknown faction '%s'" % [victory.id, victory.faction])
		for requirement: RequirementDef in victory.requires:
			for problem: String in requirement.problems(self):
				errors.append("victory '%s' needs %s" % [victory.id, problem])
	for unit_def: UnitDef in units.values():
		if not unit_def.secret.is_empty() and not secrets.has(unit_def.secret):
			errors.append("unit '%s' holds unknown secret '%s'" % [unit_def.id, unit_def.secret])
		for promoted: String in unit_def.promotes_into:
			if not units.has(promoted):
				errors.append("unit '%s' is promoted into unknown unit '%s'" % [unit_def.id, promoted])
	for ritual_def: RitualDef in rituals.values():
		if ritual_def.kind == RitualDef.TRAIN and not (units.has(ritual_def.from) and units.has(ritual_def.unit)):
			errors.append("ritual '%s' trains unknown units" % ritual_def.id)
	for world: WorldDef in worlds.values():
		if not world.hidden_until.is_empty() and not secrets.has(world.hidden_until):
			errors.append("world '%s' is hidden until unknown secret '%s'" % [world.id, world.hidden_until])
	for faction: FactionDef in factions.values():
		for site_id: String in faction.gathers:
			if not sites.has(site_id):
				errors.append("faction '%s' gathers from unknown site '%s'" % [faction.id, site_id])
	for group: GroupDef in groups.values():
		for entry: GroupDef.Entry in group.entries:
			if not units.has(entry.unit):
				errors.append("group '%s' names unknown unit '%s'" % [group.id, entry.unit])
	for faction: FactionDef in factions.values():
		for unit_id: String in faction.start_builders:
			if get_unit(unit_id) == null or not get_unit(unit_id).builder:
				errors.append("faction '%s' starts with '%s', which is no builder" % [faction.id, unit_id])
		for unit_id: String in faction.recruits:
			if not units.has(unit_id):
				errors.append("faction '%s' recruits unknown unit '%s'" % [faction.id, unit_id])
		var commander: UnitDef = get_unit(faction.commander)
		if commander == null:
			errors.append("faction '%s' names unknown commander '%s'" % [faction.id, faction.commander])
		elif not commander.commander:
			errors.append("faction '%s': unit '%s' is not a commander" % [faction.id, faction.commander])
		for unit_id: String in faction.start_units.keys() + faction.start_guard.keys():
			if not units.has(unit_id):
				errors.append("faction '%s' names unknown unit '%s'" % [faction.id, unit_id])
		if faction.subject != null and (not factions.has(faction.subject.of) or not factions[faction.subject.of].npc):
			errors.append("faction '%s' serves '%s', which is no NPC faction" % [faction.id, faction.subject.of])
		if not faction.start_site.is_empty() and not sites.has(faction.start_site):
			errors.append("faction '%s' starts on unknown site '%s'" % [faction.id, faction.start_site])
	for table: LootTableDef in loot_tables.values():
		for item_id: String in table.items:
			if not items.has(item_id):
				errors.append("loot table '%s' names unknown item '%s'" % [table.id, item_id])
	for event_def: EventDef in events.values():
		for site_id: String in event_def.site_types:
			if not sites.has(site_id):
				errors.append("event '%s' names unknown site '%s'" % [event_def.id, site_id])
		for effect: EventDef.Effect in event_def.effects:
			if effect.kind == EventDef.UNITS and not units.has(effect.unit):
				errors.append("event '%s' names unknown unit '%s'" % [event_def.id, effect.unit])
			if effect.kind == EventDef.ITEM and not loot_tables.has(effect.table):
				errors.append("event '%s' names unknown loot table '%s'" % [event_def.id, effect.table])
			if (effect.kind == EventDef.REVOLT or effect.kind == EventDef.SPAWN) and not groups.has(effect.group):
				errors.append("event '%s' names unknown group '%s'" % [event_def.id, effect.group])
	if terrain.is_empty():
		errors.append("no terrain defined")
	if worlds.is_empty():
		errors.append("no worlds defined")
	if factions.is_empty():
		errors.append("no factions defined")


## The ground of buildings with workers ([member SiteDef.ground]): what the smallest of each kind is built on. Boats care for no land.
func _find_ground() -> void:
	for first: SiteDef in sites.values():
		if first.build == null:
			continue
		var def: SiteDef = first
		while def != null and def.workers > 0 and def.ground.is_empty() and def.fishing == 0:
			def.ground = first.build.terrain
			def = sites[def.grows.into] if def.grows != null and sites.has(def.grows.into) else null


## The units, sites, bands and terrain that the "horde" of faction [param faction_id] names must exist, and its seer must be a commander.
func _check_horde(faction_id: String, horde: HordeDef) -> void:
	for band: String in [horde.circle, horde.lost]:
		if not bands.has(band):
			errors.append("faction '%s': unknown band '%s' in its horde" % [faction_id, band])
	for site_id: String in horde.homes:
		if get_site(site_id) == null:
			errors.append("faction '%s': unknown site '%s' in its horde" % [faction_id, site_id])
	for unit_id: String in horde.kinds.keys() + horde.changed.keys() + [horde.seer]:
		if get_unit(unit_id) == null:
			errors.append("faction '%s': unknown unit '%s' in its horde" % [faction_id, unit_id])
	if get_unit(horde.seer) != null and not get_unit(horde.seer).commander:
		errors.append("faction '%s': the seer '%s' of its horde is no commander" % [faction_id, horde.seer])
	for terrain_id: String in Array(horde.ground) + Array(horde.deep_ground) + Array(horde.hunt_ground) + Array(horde.take_ground):
		if not terrain.has(terrain_id):
			errors.append("faction '%s': unknown terrain '%s' in its horde" % [faction_id, terrain_id])


## The sites, units, bands and resources that the "piracy" of faction [param faction_id] names must exist.
func _check_piracy(faction_id: String, piracy: PiracyDef) -> void:
	for site_id: String in piracy.coves:
		if get_site(site_id) == null:
			errors.append("faction '%s': unknown site '%s' in its piracy" % [faction_id, site_id])
	for band_id: String in [piracy.band, piracy.stranded] as Array[String]:
		if not bands.has(band_id):
			errors.append("faction '%s': unknown band '%s' in its piracy" % [faction_id, band_id])
	for unit_id: String in piracy.crew.keys() + [piracy.ship]:
		if get_unit(unit_id) == null:
			errors.append("faction '%s': unknown unit '%s' in its piracy" % [faction_id, unit_id])
		elif get_unit(unit_id).commander or (get_unit(unit_id).carries > 0) != (unit_id == piracy.ship):
			errors.append("faction '%s': '%s' in its piracy: a ship that carries people, and a crew without commanders" % [faction_id, unit_id])
	_check_resources(piracy.takes, "faction '%s'" % faction_id)


## The sites, units, bands and resources that the "trade" of faction [param faction_id] names must exist.
func _check_trade(faction_id: String, trade: TradeDef) -> void:
	for site_id: String in trade.pays.keys() + Array(trade.bans):
		if get_site(site_id) == null:
			errors.append("faction '%s': unknown site '%s' in its trade" % [faction_id, site_id])
	for party: TradeDef.Party in [trade.caravans, trade.ships, trade.own] as Array[TradeDef.Party]:
		if not bands.has(party.band):
			errors.append("faction '%s': unknown band '%s' in its trade" % [faction_id, party.band])
		for unit_id: String in party.units:
			if get_unit(unit_id) == null:
				errors.append("faction '%s': unknown unit '%s' in its trade" % [faction_id, unit_id])
			elif get_unit(unit_id).commander:
				errors.append("faction '%s': '%s' in its trade is a commander: merchants take no orders" % [faction_id, unit_id])
		for good: String in party.goods:
			if not resources.has(good):
				errors.append("faction '%s': unknown resource '%s' in its trade" % [faction_id, good])
	_check_resources(trade.cost, "faction '%s'" % faction_id)
	_check_resources(trade.atone, "faction '%s'" % faction_id)


## The units, sites, bands and terrain that the "realm" of faction [param faction_id] names must exist.
func _check_realm(faction_id: String, realm: RealmDef) -> void:
	for band: String in [realm.caravan, realm.refugees, realm.settlers, realm.journey]:
		if not band.is_empty() and not bands.has(band):
			errors.append("faction '%s': unknown band '%s' in its realm" % [faction_id, band])
	for site_id: String in Array(realm.core) + Array(realm.sacred) + Array(realm.fed) + Array(realm.refuge) + ([realm.journey_to] if not realm.journey_to.is_empty() else []):
		if get_site(site_id) == null:
			errors.append("faction '%s': unknown site '%s' in its realm" % [faction_id, site_id])
	for unit_id: String in realm.caravan_units.keys() + realm.settler_escort.keys() + ([realm.folk_unit] if not realm.folk_unit.is_empty() else []):
		if get_unit(unit_id) == null:
			errors.append("faction '%s': unknown unit '%s' in its realm" % [faction_id, unit_id])
	for terrain_id: String in realm.caravan_ground:
		if not terrain.has(terrain_id):
			errors.append("faction '%s': unknown terrain '%s' in its realm" % [faction_id, terrain_id])
