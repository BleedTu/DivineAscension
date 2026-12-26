class_name Heartland
extends RefCounted
## NPC factions that guard the heart of their land: everything within [member RealmDef.around] tiles of their palace, their city and their temple
## ([member RealmDef.core]). Not their regions: those are long bands beneath the sea, and end close beside the palace.
##
## - An army of somebody they are neutral with that they see there is told to turn around and leave, and the nearest patrol goes and stands
##   beside it as long as it is there.
## - One that goes farther in after that (nearer to one of those sites than when it was warned) makes its player their enemy.
## - Within [member RealmDef.close] tiles of a sacred site there is no warning: they are enemies at once.
##
## Friends may go everywhere. Those who leave are forgotten. As enemies ([constant Relations.HOSTILE]) they are attacked ([Alarm]); that fades with
## time like every hostility, as long as they do not strike back.

## How far away a patrol may be that goes to an intruder, in tiles.
const ESCORT: int = 12


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		player.called.clear()
		var faction: FactionDef = content.get_faction(player.faction_id) if player.npc and not player.eliminated and not player.fallen else null
		if faction != null and faction.realm != null and not faction.realm.core.is_empty():
			events.append_array(_look(content, state, player, faction.realm))
	return events


static func _look(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var heart: Array[SiteState] = state.sites_of(player.id).filter(func(site: SiteState) -> bool: return realm.core.has(site.def_id))
	var eyes: Eyes = null
	var here: Dictionary[int, bool] = {}
	for other: PlayerState in state.players:
		if other.npc or other.eliminated or heart.is_empty():
			continue
		for army: ArmyState in state.armies_of(other.id, true):
			var depth: int = _depth(realm, heart, army.pos)
			var holy: int = _gap_to(heart.filter(func(site: SiteState) -> bool: return realm.sacred.has(site.def_id)), army.pos)
			if (depth < 0 and holy > realm.close) or Relations.level(content, state, player.id, other.id) != Relations.NEUTRAL:
				continue
			if eyes == null:
				eyes = Eyes.of_player(content, state, player)
			if not eyes.sees_army(content, state, army):
				if player.warned.has(army.id):
					here[army.id] = true
				continue
			var told: Dictionary = {"faction": player.id, "army": army.id, "owner": other.id, "pos": army.pos.to_dict()}
			if holy <= realm.close or (player.warned.has(army.id) and depth < player.warned[army.id]):
				told["why"] = "sacred" if holy <= realm.close else "farther"
				events.append(GameEvent.make(GameEvent.TRESPASS, told))
				var turned: GameEvent = Relations.hostile_act(content, state, player.id, other.id, 0, "trespass")
				if turned != null:
					events.append(turned)
				continue
			here[army.id] = true
			if not player.warned.has(army.id):
				player.warned[army.id] = depth
				told["why"] = "warned"
				events.append(GameEvent.make(GameEvent.TRESPASS, told))
			events.append_array(_escort(content, state, player, army))
	for army_id: int in player.warned.keys():
		if not here.has(army_id):
			player.warned.erase(army_id)
	return events


## How many tiles [param pos] is away from the nearest of [param heart] when it is in the heart of the land; -1 when it is not.
static func _depth(realm: RealmDef, heart: Array[SiteState], pos: WorldPos) -> int:
	var gap: int = _gap_to(heart, pos)
	return gap if gap <= realm.around else -1


static func _gap_to(sites: Array[SiteState], pos: WorldPos) -> int:
	var least: int = 1 << 20
	for site: SiteState in sites:
		if site.pos.world == pos.world:
			least = mini(least, Gatherers._gap(site.pos, pos))
	return least


## The nearest of its patrols goes and stands beside [param intruder].
static func _escort(content: ContentDB, state: GameState, player: PlayerState, intruder: ArmyState) -> Array[GameEvent]:
	var nearest: ArmyState = null
	for army: ArmyState in Alarm.helpers(content, state, player, intruder.pos, ESCORT):
		nearest = army if nearest == null else nearest
	if nearest == null:
		return []
	player.called[nearest.id] = true
	if Gatherers._gap(nearest.pos, intruder.pos) <= 1:
		return []
	return Alarm.go(content, state, player, nearest, intruder.pos)
