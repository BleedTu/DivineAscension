class_name GameEvent
extends RefCounted
## Something that happened in the game, reported by the core so the presentation can show it
## (animate a move, play a battle, show a message). Events describe; they never change the state.

const ARMY_MOVED: String = "army_moved"
const TURN_ENDED: String = "turn_ended"
const PLAYER_TURN_STARTED: String = "player_turn_started"
const MONTH_STARTED: String = "month_started"
## A battle fought at the end of a month (see [method ConquestRules.resolve_attacks]): the
## [method Battle.Report.to_dict] plus pos, attacker (first attacking army), attackers (army ids), leaders (unit
## ids of the commanders on both sides) and spoils (item def ids the winner took from the beaten).
const BATTLE: String = "battle"
## Troops moved from one of a player's armies to another on the same tile: player, from, to (army ids), units
## (unit ids).
const UNITS_TRANSFERRED: String = "units_transferred"
## An army was ordered to attack a tile at the end of the month: army, owner, target, from.
const ATTACK_ORDERED: String = "attack_ordered"
const SITE_CAPTURED: String = "site_captured"
const LAIR_CLEARED: String = "lair_cleared"
const LAIR_GREW: String = "lair_grew"
## Independents ([Bands]) plundered a site: site, owner, band (data/bands.json id), taken (resource -> amount), died
## (people), lost (whether its holder lost it), pos.
const SITE_RAIDED: String = "site_raided"
## A camp left without troops belongs to its independents again: site, from (who held it), band, pos.
const CAMP_RETURNED: String = "camp_returned"
## Independents founded a new camp: site, band, pos.
const CAMP_FOUNDED: String = "camp_founded"
const ARMY_DESTROYED: String = "army_destroyed"
## An army's commander fell in battle and its survivors stay on the tile, leaderless: army, owner, pos, count.
const ARMY_LEADERLESS: String = "army_leaderless"
## An army's commander fell in battle and others lead its survivors now: army, owner, pos, leader (the unit id of the
## commander in the army who took over, or ""), joined (how many joined other armies instead).
const ARMY_REGROUPED: String = "army_regrouped"
## An army stood on burning ground (lava) at the end of the month: army, owner, pos, terrain, lost (units
## that burned to death), hurt (units hurt).
const ARMY_BURNED: String = "army_burned"
## Cold, heat, an eruption or breaking ice hurt an army ([Perils]): army, owner, pos, lost (units that died), why
## ("cold", "fire", "eruption", "thaw", "drowning", "water", "siren"), and terrain or site.
const ARMY_WORN: String = "army_worn"
## Madness took hold of units of an army ([Madness]): army, owner, pos, rose (trait id -> units that reached that level), turned (became
## Deep Ones), kept (these serve on), left (walked off).
const MINDS_SLIPPED: String = "minds_slipped"
## An NPC faction with a dynasty ([Dynasty]): its queen is dead ({faction, heirs}), an heir was crowned ({faction, heirs, pos}), or nobody is left
## ({faction}). And its lost treasure was brought to its temple ([Relics]: {faction, by, item, pos}).
const QUEEN_FELL: String = "queen_fell"
const QUEEN_CROWNED: String = "queen_crowned"
const DYNASTY_FELL: String = "dynasty_fell"
const RELIC_OFFERED: String = "relic_offered"
## An NPC faction that guards the heart of its land ([Heartland]) saw an army there: faction, army, owner, pos, why ("warned"; "farther" and "sacred":
## its player is an enemy now). It gathers against an army ([Alarm]): faction, against (owner), army, pos, site (where), bands (how many).
const TRESPASS: String = "trespass"
const ALARM_RAISED: String = "alarm_raised"
## A place of an NPC faction has nothing to eat ([Caravans]): faction, site, pos. A band was robbed: player, band, goods, home (the site it was for).
const PLACE_STARVES: String = "place_starves"
const BAND_ROBBED: String = "band_robbed"
## People fled from a place that fell ([Settlers]): faction, by, site, to (site), folk, pos. An empty place was settled again: faction, site, pos.
const PLACE_FLED: String = "place_fled"
const PLACE_REBUILT: String = "place_rebuilt"
## The queen of an NPC faction left for the temple ([RoyalJourney]): faction, pos, to (site).
const QUEEN_TRAVELS: String = "queen_travels"
## An alarm shell sounded in a battle ([Swarm]): band, pos, against (the player who fights them, -1 for nobody), groups and count (who set out).
const SWARM_CALLED: String = "swarm_called"
## The eggs of a nest became food of whoever took it ([Hive]): player, site, food, pos.
const EGGS_TAKEN: String = "eggs_taken"
## The horde of an NPC faction ([Horde]) takes people out of a region: by (player), race, count, fled (to other regions), world, region, pos. Captives were set
## free: player (who freed them), by (whose captives they were), freed (race -> how many go home), pos.
const PEOPLE_TAKEN: String = "people_taken"
const CAPTIVES_FREED: String = "captives_freed"
## Gatherers of an NPC faction settled at somebody's site ([Gatherers]): site, owner, by (player), band, months, pos.
const SITE_BLOCKED: String = "site_blocked"
## A site began to rumble (it erupts when the month ends), erupted, or has run dry: site, owner, pos.
const SITE_RUMBLES: String = "site_rumbles"
const SITE_ERUPTED: String = "site_erupted"
const SITE_DRY: String = "site_dry"
## Many tiles of a world changed their terrain: world, why ("frozen", "thawed"), tiles (how many).
const TERRAIN_CHANGED: String = "terrain_changed"
## An army walked into an enemy it had not seen ([Stealth]) and stopped in front of it: army, owner, by (the
## enemy's owner), pos (the enemy's tile).
const ARMY_HALTED: String = "army_halted"
const INCOME: String = "income"
const RECRUITED: String = "recruited"
## Mercenaries turned up for a player at the start of the month: player, offers (data/mercenaries.json ids).
const MERCENARIES_OFFERED: String = "mercenaries_offered"
## A player hired mercenaries: player, offer, site, unit, count, army.
const MERCENARY_HIRED: String = "mercenary_hired"
const WORLD_TAMED: String = "world_tamed"
## An army stepped through a gate: army, owner, from (world index), to (world index).
const GATE_CROSSED: String = "gate_crossed"
## A ritual was cast: player, army, ritual, and for summonings unit, count and units (the new unit ids).
const RITUAL_CAST: String = "ritual_cast"
## A player learned a secret (data/secrets.json) by beating the unit that held it: player, secret, unit.
const SECRET_LEARNED: String = "secret_learned"
## A trait held for a time ran out: army, owner, trait (data/traits.json id), unit (-1: the whole army's).
const TRAIT_ENDED: String = "trait_ended"
## A ritual opened a passage to another world: player, world (index), from and to (positions).
const WAY_OPENED: String = "way_opened"
## A player met every requirement of a way to win for another month: player, goal (id), months, needed.
const GOAL_PROGRESS: String = "goal_progress"
## A player stopped meeting a way to win they had been counting months for: player, goal.
const GOAL_BROKEN: String = "goal_broken"
## A player has no army and no site to recruit one: player.
const PLAYER_ELIMINATED: String = "player_eliminated"
## The game is over: player, victory ("conquest" or a way to win's id from data/victory.json).
const GAME_WON: String = "game_won"
## People of another race obey a player for the first time: player, race, standing (how they live now), world, region. And a player decided how
## they live: player, race, standing ([Governance]).
const STRANGERS_RULED: String = "strangers_ruled"
const STANDING_SET: String = "standing_set"
## The queen of an NPC faction married into a player's, with all she had ([Marriage]): player, faction (which it was), race.
const QUEEN_WED: String = "queen_wed"
## A caravan did not come back in time ([Caravans]): player, site (its home), step (how much bigger the next ones are).
const CARAVAN_LOST: String = "caravan_lost"
## Merchants reached a place or came from there ([Merchants]): player (its holder), site, gold, pos. A player's own caravan was outfitted: player,
## site, army, pos; it is home again: player, site, goods, pos. The guild trades no more with a player: player, site (what they took), pos;
## and it does again: player, sites (what they gave back).
const MERCHANTS_PAID: String = "merchants_paid"
const CARAVAN_RAISED: String = "caravan_raised"
const CARAVAN_HOME: String = "caravan_home"
const MERCHANTS_BANNED: String = "merchants_banned"
const MERCHANTS_BACK: String = "merchants_back"
## Deals with pirates ([Pirates]): a player paid to be left alone: player, gold, until (month); hired them: player, gold, against, until; bought captives:
## player, gold, count. They leave a player alone no more: player, broken (whether that one broke the peace).
const PIRATES_PAID: String = "pirates_paid"
const PIRATES_HIRED: String = "pirates_hired"
const SLAVES_BOUGHT: String = "slaves_bought"
const PIRATES_BACK: String = "pirates_back"
## Pirates who had lost all their ports have a new one ([Pirates]): site, pos.
const PIRATES_RETURNED: String = "pirates_returned"
## An NPC faction pays a player back ([Vengeance]): player, faction, what (hunters and raid: they set out; ashore: they came onto the land; left: they go
## home), count, pos.
const VENGEANCE: String = "vengeance"
## A dock built a ship ([BuildShipCommand]): player, site, unit, army (the ships it lies with), pos.
const SHIP_BUILT: String = "ship_built"
## A player took ships of another ([Ships]): player, from, count, pos. And a ship went down: owner, unit, pos, wreck (the site it became, -1: none).
const SHIPS_TAKEN: String = "ships_taken"
const SHIP_SUNK: String = "ship_sunk"
## A cult ([Cult]): its army dragged people off: player, army, count, pos. Captives drank changed water: player, site, count, left (months), pos. Its
## hero became something else, or a commander became its hero (again): player, army, level, unit. The hero is dead and the Cube gone: player, months.
## It is back with an army: player, army, pos.
const CAPTIVES_TAKEN: String = "captives_taken"
const WATER_TURNED: String = "water_turned"
## A pool of a cult got captives and made units of them: {player, site, count, units (id -> count), pos}; the stars ask for some there: {player,
## count, pos}; an altar offered some: {player, site, count, pos}. The hero made a cultist of captives: {player, army, count, unit}. A cultist
## sacrificed some himself: {player, army, count (all since he last rose), unit (what he became, "": nothing yet)}.
const POOL_SPAWNED: String = "pool_spawned"
## A loom made a large Deep One of small ones: {player, site, count, unit, pos}. Somebody in a cradle dreamt of a place: {player, site, pos}.
const FLESH_WOVEN: String = "flesh_woven"
const DREAMT: String = "dreamt"
## An army of player eats people or takes them off from now on, or not: {player, army, eats, takes}. Deep Ones of by ate people of a region ([Hunger]):
## {by, race, count, fled, food (none for an NPC faction), world, region, pos}. They ate fallen enemies: {player, army, food, pos}.
const HUNGER_SET: String = "hunger_set"
const PEOPLE_EATEN: String = "people_eaten"
const DEAD_EATEN: String = "dead_eaten"
## Those who are changing in a region for the cult of player ([Changing]); by = whom the region obeys (-1: nobody). They reached a dock (pos) of the cult,
## rose beside its commander, wrecked a site (count: how many of them it cost), were discovered, and killed or driven out: {player, by, world, region,
## count, pos, and site or out}.
const CHANGING_CAME: String = "changing_came"
const CHANGING_ROSE: String = "changing_rose"
const SITE_SABOTAGED: String = "site_sabotaged"
const CHANGING_FOUND: String = "changing_found"
const CHANGING_PURGED: String = "changing_purged"
## A false light of player: a fleet of owner follows it, woke from it, or was wrecked (count: captives of its crew): {player, owner, army, pos, count}.
const FLEET_LURED: String = "fleet_lured"
const FLEET_WOKE: String = "fleet_woke"
const FLEET_WRECKED: String = "fleet_wrecked"
## The Leviathan ([Leviathan]). A player saw what it is: {player, pos}. It was fed: {player, army, count, slaves, pos, and belly or given and maybe
## tamed}. It swam: {player, from, to}. It swallowed ships: {player, owner, army, ships, crew, alive, pos}. Somebody took it from inside: {player,
## from, pos}. It starves: {player, months (left), pos}, and obeys nobody any more: {player (who had it), pos}.
const LEVIATHAN_FOUND: String = "leviathan_found"
const LEVIATHAN_FED: String = "leviathan_fed"
const LEVIATHAN_SWAM: String = "leviathan_swam"
const LEVIATHAN_SWALLOWED: String = "leviathan_swallowed"
const LEVIATHAN_TAKEN: String = "leviathan_taken"
const LEVIATHAN_STARVES: String = "leviathan_starves"
const LEVIATHAN_FREE: String = "leviathan_free"
## In secret ([Infiltration]). A cultist went into a town: {player, site, pos}. A hidden site was discovered: {player, by (who rules there), site,
## pos}; a cultist in a town was: {player, by, site, pos, fled, hunters (how many)}. A town took up arms: {player, by, site, count, pos}.
const AGENT_HID: String = "agent_hid"
const SECRET_SITE_FOUND: String = "secret_site_found"
## Of the veiled ([Veil]). An army of others walked into them: {player, army, by, pos}. Somebody came near a hidden dock: {player, by, site, pos}. The
## ruler of a region feels that somebody without a name controls a part of it: {player (who), by (the ruler), world, region, pos}.
const VEIL_PIERCED: String = "veil_pierced"
const DOCK_FOUND: String = "dock_found"
const STRANGER_FELT: String = "stranger_felt"
const AGENT_FOUND: String = "agent_found"
const TOWN_RISES: String = "town_rises"
const STARS_ASK: String = "stars_ask"
## Somebody of a player read the stars: {player, phase ([constant Stars.PHASES]; "": they told nothing), months (it lasts, this one included)}.
const STARS_READ: String = "stars_read"
## The Offering to the Cube ([Offering]). The god answered: {player, army, good, trait ("": he had them all), fed (he hungered and does no more)}. He
## got nothing for too long: {player, army, trait (the blessing he took back, "" for none)}. Ancient Deep Ones changed sides in a battle: {player, army, count}.
## The Herald spent a month searching ruins: {player, army, item ("": he found nothing), pos}.
const RUINS_SEARCHED: String = "ruins_searched"
const OFFERING_ANSWERED: String = "offering_answered"
const GOD_TOOK_BACK: String = "god_took_back"
const ANCIENTS_JOINED: String = "ancients_joined"
## Units lost their minds in a battle against a cult and fight for it as Deep Ones now ([Madness]): player, army, from (their old owner), count.
const LOST_JOINED: String = "lost_joined"
## Something answered the Call of the Depths ([Calling]): player, army, pos, answer ("fish": food; else unit, count and left, how many of them stand guard
## because nobody can lead them).
const DEEP_ANSWERED: String = "deep_answered"
## People who were sacrificed stand up again as ghouls ([Rites]): player, army, count, died (who only died; -1: a by-product of another ritual), unit, pos. The
## long ritual of an army is over before it was done: player, army, pos.
const GHOULS_ROSE: String = "ghouls_rose"
const RITE_BROKEN: String = "rite_broken"
const ALTAR_FED: String = "altar_fed"
const CULTIST_MADE: String = "cultist_made"
const CULTIST_RITE: String = "cultist_rite"
const HERALD_CHANGED: String = "herald_changed"
const CUBE_LOST: String = "cube_lost"
const CUBE_RISEN: String = "cube_risen"
## A player sends the caravans of those they rule, or keeps them at home ([Caravans]): player, on.
const CARAVANS_SET: String = "caravans_set"
## An army got an item: {player, army, item, def, source (site, event, ritual, loot)}.
const ITEM_FOUND: String = "item_found"
## An item was put on, taken off or handed to another army: {player, army, item, to_army?, bearer}.
const ITEM_MOVED: String = "item_moved"
## Somebody emptied a place for good ([Treasures]): {player, army, def (the site's kind), goods, pos}.
const SITE_PLUNDERED: String = "site_plundered"
## A dead giant sank into the deep ([Abyss]): {site, pos, told (the players who know of it)}. And there is nothing left of one: {player (who held it, -1: nobody), pos}.
const WHALE_FELL: String = "whale_fell"
const WHALE_GONE: String = "whale_gone"
## An item was used up: {player, army, def, unit?, unit_def?, pos?, found?} (the unit that swallowed it and what
## it was, the place a map showed, or whether a shovel, which is kept, found anything).
const ITEM_USED: String = "item_used"
## {player, army, count, pos}: an army left so many items on the ground: its baggage does not hold them.
const ITEMS_LEFT: String = "items_left"
## A caster's spell slots were chosen. {player, army, unit, spells}
const SPELLS_CHOSEN: String = "spells_chosen"
## Troops sent home for good ([DismissUnitsCommand]): player, army, units.
const UNITS_DISMISSED: String = "units_dismissed"
## A player set where an army stands in battle: {player, army, order, line, merged} ([SetFormationCommand]).
const FORMATION_SET: String = "formation_set"
## A player placed units for battle: {player, count} ([PlaceUnitsCommand]).
const UNITS_PLACED: String = "units_placed"
## An army's battle order was set: {player, army, order, focus}.
const BATTLE_ORDER_SET: String = "battle_order_set"
## A random event happened: {event, player, text, army?, pos?}.
const WORLD_EVENT: String = "world_event"
## A cheat from the debug panel was used: {player, action} ([DebugCommand]).
const CHEATED: String = "cheated"
## The clouds of a world drifted at the end of the month: {world, carried (army ids moved with them)}
## ([CloudDrift]). Each carried army also has its own [constant ARMY_MOVED].
const CLOUDS_DRIFTED: String = "clouds_drifted"
## The relation of two players changed level ([Relations]): players [a, b], from, to (levels), standing, by
## (who acted), why ("attack", "war", "time", "debug").
const RELATION_CHANGED: String = "relation_changed"
## A subject paid its overlord's tax on its gold income ([Imperium]): {player, to, gold, percent}.
const TAX_PAID: String = "tax_paid"
## A subject's favor changed: {player, amount, favor, why ("gold", "army", "debug"), from_rank, rank}.
const FAVOR_CHANGED: String = "favor_changed"
## A subject's favor fell so low it lost its title and is a noble now: {player}.
const TITLE_LOST: String = "title_lost"
## An overlord's army now serves a subject: {player, army, until (month), why ("asked", "given", "bought")}.
const ARMY_LENT: String = "army_lent"
## An army lent or sold to a subject went back to its overlord: {player, army, to}.
const ARMY_RETURNED: String = "army_returned"
## A subject's damage ledger grew too long: its overlord demands {player, to, gold, until (month)}.
const COMPENSATION_DEMANDED: String = "compensation_demanded"
## A subject paid the compensation demanded: {player, to, gold}.
const COMPENSATION_PAID: String = "compensation_paid"
## A subject did not pay and is a rebel now; its overlord orders its termination: {player, by}.
const REBEL_DECLARED: String = "rebel_declared"
## An overlord's ruler issued a decree ([Decrees]): {by, decree ([method DecreeState.to_dict])}.
const DECREE_ISSUED: String = "decree_issued"
## A decree ended: {by, decree, outcome ("done", "kept", "broken", "lapsed", "void"), player (who did it or broke
## it, -1 when nobody)}.
const DECREE_ENDED: String = "decree_ended"
## A senator whose home was taken submitted to the taker: {player, to, coalition}.
const SENATOR_SUBMITTED: String = "senator_submitted"
## A coalition was founded: {coalition, head}.
const COALITION_FOUNDED: String = "coalition_founded"
## A coalition member paid its head tribute: {player, to, gold}.
const TRIBUTE_PAID: String = "tribute_paid"
## An overlord's Senate was called for month at, to vote on proposal: {by, at, proposal}.
const SENATE_CALLED: String = "senate_called"
## The Senate meets in a few months: {by, at, proposal}.
const SENATE_SOON: String = "senate_soon"
## The Senate met: {by, proposal, attended, missed (player ids), for, against, outcome ("passed", "rejected",
## "vetoed")}.
const SENATE_MET: String = "senate_met"
## An NPC senator started a feud: {player, against, site}.
const FEUD_STARTED: String = "feud_started"
## A human player's control of a region entered another band ([RegionControl]): {player, world, region, from, to
## (band ids), control, up}.
const CONTROL_CHANGED: String = "control_changed"
## A player began to build ([BuildCommand]): {player, site, army, months}.
const BUILDING_STARTED: String = "building_started"
## An army got or lost a planned way or building; one stopped on its way; a builder dropped a plan ([Orders]).
const WAY_PLANNED: String = "way_planned"
const WAY_STOPPED: String = "way_stopped"
const BUILD_PLAN_DROPPED: String = "build_plan_dropped"
## A building is finished: {player (its holder), site}.
const BUILDING_DONE: String = "building_done"
## A settlement of "player" begins to grow ([GrowCommand]): {player, site, to (the larger kind), months}; and has grown:
## {player (its holder), site, from (what it was)}.
const SITE_GROWS: String = "site_grows"
const SITE_GREW: String = "site_grew"
## A player closed a site or opened it again ([WorkCommand]): {player, site, open}.
const WORK_CHANGED: String = "work_changed"
## The store of "player" did not reach for so many of their "armies" and "regions" ([Provision]).
const FOOD_SHORT: String = "food_short"
## There was too little of "good" for the upkeep of "sites" of "player"'s sites ([Provision]).
const UPKEEP_SHORT: String = "upkeep_short"
## "player" set how much "key" gets of their stores ([SetShareCommand]).
const SHARE_SET: String = "share_set"
## "player" set the tax of "class" to "percent" ([SetTaxCommand]).
const TAX_SET: String = "tax_set"
## The ruler of "player" is dead ([Classes]); they choose another ([ChooseRulerCommand]).
const RULER_DIED: String = "ruler_died"
## "player" made leader "unit" (its id) their ruler.
const RULER_CHOSEN: String = "ruler_chosen"
## Hunger killed so many "people" of the regions that obey "player" and so many of their "soldiers" ([method Classes.starve]).
const STARVED: String = "starved"
## A "region" of "world" obeys "to" instead of "player" now, and so many "people" (commoners) and "elites" loyal to
## "player" fled to their other regions ([method Migration.flee]).
const PEOPLE_FLED: String = "people_fled"
## Rebellion among "class" of "player" passed a percent worth a warning ([member ClassesDef.warn]): "percent" now, complete
## in "months" at this pace (-1: it does not grow), in "region" of "world" (-1, -1: everywhere).
const UNREST: String = "unrest"
## A "class" of "player" rose up in "region" of "world" ([Rebellions]): "count" people with so many "bands", who hold so many
## "sites" and a "camp" (its site id) at "pos"; "by" is the seat of the rebels.
const REBELLION_STARTED: String = "rebellion_started"
## The rebellion of "by" against "player" is over; "outcome": "beaten", "appeased" (they were given what they want), "won" (the region is theirs)
## or "lost" (the region obeys somebody else). So many went home ("returned").
const REBELLION_ENDED: String = "rebellion_ended"
## Rebels ("by") beaten at "pos": "count" survivors fled to the others, or gave up and went home.
const REBELS_FLED: String = "rebels_fled"
const REBELS_GAVE_UP: String = "rebels_gave_up"
## Loyal soldiers joined the rebels, and rebels plundered a site they came past ([Mutiny]).
const SOLDIERS_DESERTED: String = "soldiers_deserted"
const REBELS_PLUNDERED: String = "rebels_plundered"
## Rebelling elites ([EliteRaids]) sold "count" captives and hold "left" more; and one of their bands was beaten by player "victor": so many
## captives ("people") go home, and the victor gets the goods ("taken").
const CAPTIVES_SOLD: String = "captives_sold"
const LOOT_RECOVERED: String = "loot_recovered"
## Leaders who rebel ([Usurpers]): "by" hold the home of "player" and rule in "months" months; the first of them took the throne ("unit", a
## "def", instead of the "old" ruler); the peace of those who were given "region" is over; and "player" decided about prisoner "unit" (a "def"):
## "spared" with a "trait", or executed.
const THRONE_HELD: String = "throne_held"
const USURPED: String = "usurped"
const PEACE_OVER: String = "peace_over"
const LEADER_JUDGED: String = "leader_judged"
## A rebellion lasts: unrest spreads from it now, or its rebels raid and others may rise too.
const REBELLION_LASTS: String = "rebellion_lasts"
## "player" destroyed the camp of the rebels "by" at "pos".
const REBEL_CAMP_DESTROYED: String = "rebel_camp_destroyed"
## What "player" promised the people of "region" of "world" was done, or not in time.
const PROMISE_KEPT: String = "promise_kept"
const PROMISE_BROKEN: String = "promise_broken"
## The soldiers of "player" got only "percent" of their wages ([Provision]).
const WAGES_SHORT: String = "wages_short"

var type: String = ""
var data: Dictionary = {}


static func make(event_type: String, event_data: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = event_type
	event.data = event_data
	return event


func _to_string() -> String:
	return "%s %s" % [type, data]
