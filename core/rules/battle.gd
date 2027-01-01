class_name Battle
extends RefCounted
## Resolves a whole battle in one step on its own [Battlefield] and records everything that happened as a log.
##
## Responsible for: the combat rules. Side 0 attacks from the left, side 1 defends on the right. The field is
## built from the overworld tile (its terrain and its site's layout, see [Battle.Setting]).
## Each round:
## 0. Lasting effects ([BattleEffects]): burning and poison hurt.
## 1. Movement. The attacker's units move first, then the defender's. A unit with an enemy next to it, or a
##    ranged unit with an enemy within range, stays put; the others step toward the nearest enemy
##    ([member UnitDef.battle_move] squares), or toward the nearest enemy of the kind their army prefers
##    ([member ArmyState.battle_focus]) when that is at most [member ContentDB.focus_detour] steps further.
##    A unit whose best way forward is an obstacle stops to break it. Fleeing units run for their own edge and
##    leave the battle there. Orders ([member ArmyState.battle_order]):
##    - Hold (defenders only; on Auto, defenders behind a wall): the units keep their places, shooting and
##      fighting whoever reaches them; once the wall is breached (or an enemy stands inside it) the melee units
##      come out to meet the enemy, while the archers keep their places. All of the side sallies once the attackers' strength falls below
##      [member ContentDB.sally_strength] of its own, or after round [member ContentDB.hold_rounds].
##    - Sortie (defenders behind a wall): as Hold, but the melee units charge out of the gate when enemies come near it, and
##      run back when it goes badly ([Sortie]).
##    - Hit and run: a unit with a charge falls back [member ContentDB.run_back_steps] squares after
##      [member ContentDB.run_melee_rounds] rounds of melee, then charges again (with its charge again). A ranged
##      unit with shots left steps back when an enemy comes within [member ContentDB.skirmish_range] squares.
##      Leaving melee gives every enemy next to the unit a free strike.
## 2. Attacks, in a shuffled order. A unit with an enemy within reach of its melee weapons strikes with every
##    one of them (long weapons reach past the front rank); otherwise a ranged unit with shots left shoots the
##    nearest enemy in range. Of the enemies it could strike, it picks the one that struck at it last round,
##    else one of the kind its army prefers, else (in melee) a commander, else any (half damage beyond half range, harder to hit in cover); otherwise a blocked unit
##    hits the obstacle in its way. Obstacles are always hit. Stunned and sleeping units do nothing; held ones
##    strike but do not move.
## 3. Morale, army by army: an army that has lost its share of its units ([method break_point]) starts to flee,
##    unit by unit (fearless units never do). Its highest-ranked commander still fighting holds it together
##    longer ([member UnitDef.command_rank]), the side's highest-ranked other commander helps every army a
##    little, and an army that has lost every commander breaks sooner. Then lasting effects count down.
##
## Each army deploys in its own band of the side's line, or merged with the side's other merged armies; its
## player sets where beforehand ([member ArmyState.band_order], [member ArmyState.band_line],
## [member ArmyState.merged]). Without a set place, the armies stand with the one with the highest-ranked
## commander in the middle and the others above and below it in turn ([method _bands_of]).
##
## Walls: a defender with a ranged weapon right behind a wall stands on it ([method Battlefield.height_at]): shots from below hit
## it less often (instead of the cover's part), and it hits those below a little more often. No melee weapon reaches through
## or over a wall that stands, except those of units that fly or are very large ([constant GIANT]).
##
## A tower: everyone in it stands above those outside it, whatever they fight with. Defenders on Auto in the tower hold it;
## those around it wait too, until an enemy is near or strikes at them ([method _rouse]).
##
## A strike: hit chance from attack against defence (better against helpless targets); damage rolled (a roll at
## its maximum very rarely explodes: rolls again and adds), plus strength in melee and charge on the first
## round of melee; minus a random part of the target's armour (halved by armour-piercing weapons, ignored by
## armour-negating ones); then the target's resistance to the damage type. A hit that gets through may also
## cause the weapon's effects. Sweep carries the damage left after a kill to another enemy; cleave strikes
## every enemy next to the wielder; area weapons strike everyone in their area, friend or foe, each rolled
## apart ([WeaponDef]).
##
## Spells ([SpellDef]): a unit with spells in its slots ([method UnitState.slotted]) casts the first one that
## is ready and has a target instead of attacking, at most one a round. Each spell waits out its cooldown
## between casts; once first cast it can be used for its fatigue rounds, then rests. Spell strikes never miss;
## area spells strike friend and foe, so casters aim them where they hit more enemies than friends.
## The battle ends when one side has nobody left fighting, or after [member ContentDB.max_rounds] rounds (the
## defender holds).
## Changes only the hit points of the units that fought. Removing the dead, scattering beaten armies and
## moving the winner is done by [ConquestRules] from the report.

const ATTACKER: int = 0
const DEFENDER: int = 1
## Units this many squares wide strike over walls, at those standing on them.
const GIANT: int = 3
## Ids of units hatched in battle start here: no unit of the game has one so high.
const HATCHED: int = 2000000000
## What is left of the chance to hit with a shot through a dark cloud ([Murk]).
const MURK_HITS: float = 0.25
## It lies so many squares before those it hides.
const MURK_AHEAD: int = 3

## One unit in the battle.
class Fighter:
	var unit: UnitState
	var def: UnitDef
	var army_id: int = 0
	var side: int = 0
	var hp: int = 0
	## Its top-left square; a large being covers [member size] x [member size] squares from here.
	var cell: Vector2i = Vector2i.ZERO
	var size: int = 1
	## Its place in the line-up (ties between equally near enemies go to the earlier one); set by [BattleCrowd].
	var order: int = 0
	var dead: bool = false
	var routed: bool = false
	## Ran off the field while fleeing.
	var fled: bool = false
	## The obstacle this unit stopped at this round, to break in the attack phase.
	var blocked_by: Battlefield.Obstacle = null
	## Lasting effects on it, by kind ([BattleEffects]).
	var statuses: Dictionary[String, BattleEffects.Status] = {}
	## Shots left, by the index of a ranged weapon with limited ammo in [member UnitDef.weapons].
	var shots: Dictionary[int, int] = {}
	## Moved this round (for charges), and has fought in melee before (a charge comes only once).
	var moved: bool = false
	var engaged: bool = false
	## The spells it casts, in the order it tries them, and their timing this battle by spell id.
	var slotted: Array[SpellDef] = []
	var timers: Dictionary[String, SpellTimer] = {}
	## Its army's orders ([member ArmyState.battle_order]) as it fights them: a holding defender keeps its place;
	## hit and run falls back after melee (a [member charger]) or keeps its distance (with shots left); and the
	## kind of enemy it prefers ([member ArmyState.battle_focus], "" none).
	var holding: bool = false
	## Holds only until an enemy comes near: outside a tower, on Auto.
	var waits: bool = false
	var hit_and_run: bool = false
	var focus: String = ""
	## Has a melee weapon with a charge.
	var charger: bool = false
	## Who last struck at it, and in which round: it strikes back first.
	var struck_by: Fighter = null
	var struck_round: int = -1
	## The enemy it last found in reach ([method BattleCrowd.any_within]).
	var seen: Fighter = null
	## Hit and run: rounds fought in melee since its last charge, and squares still to fall back.
	var melee_rounds: int = 0
	var falling_back: int = 0
	## Runs back to its gate ([Sortie]), and has turned its back on the enemies beside it already.
	var returning: bool = false
	var turned: bool = false
	## How many percent of its usual damage it deals ([method Provision.damage_percent]).
	var vigor: int = 100
	## Flies over obstacles ([constant TraitDef.FLYING]).
	var flies: bool = false
	## At sea ([Decks]): swims or flies; the ship it began on (-1: none); and the round it fell into the water, 0 while it is not in it.
	var crosses: bool = false
	var hull: int = -1
	## Points of morale it has less, for the sight of a hideous enemy ([constant TraitDef.HIDEOUS]).
	var dread: int = 0
	var overboard: int = 0
	## Changed sides: until this round nobody strikes at it (0: anybody may).
	var spared: int = 0
	## Hatched in this battle ([SpellDef]): in no army, and gone when it ends.
	var hatched: bool = false
	## Chance in percent each round to strike whoever is nearest ([constant TraitDef.UNHINGED]); 0 in an army that commands the corrupted.
	var unhinged: int = 0
	## In an army that commands the corrupted: nobody there strikes a friend out of madness.
	var commanded: bool = false
	## The damage type of each heavy blow it took ([Wounds]), in order.
	var heavy_blows: PackedStringArray = PackedStringArray()
	## Enemies it killed and hit points of harm it dealt to enemies, for its experience ([Experience]).
	var kills: int = 0
	var harm: int = 0

	## [param who] of army [param in_army] on [param on_side], as [param fighting_def] says it fights, not on the field yet.
	static func of(who: UnitState, fighting_def: UnitDef, in_army: int, on_side: int, in_water: bool) -> Fighter:
		var fighter: Fighter = Fighter.new()
		fighter.unit = who
		fighter.def = fighting_def
		fighter.army_id = in_army
		fighter.side = on_side
		fighter.hp = who.hp
		fighter.vigor = Provision.damage_percent(who.fed)
		for weapon: WeaponDef in fighting_def.melee_weapons():
			fighter.charger = fighter.charger or weapon.charge > 0
		fighter.size = clampi(fighting_def.size, 1, UnitDef.MAX_SIZE)
		fighter.flies = fighting_def.has_rule(TraitDef.FLYING) or (in_water and fighting_def.has_rule(TraitDef.MARINE))
		fighter.crosses = fighter.flies or fighting_def.has_rule(TraitDef.SWIMMING)
		fighter.slotted = who.slotted(fighting_def)
		for index: int in fighting_def.weapons.size():
			if fighting_def.weapons[index].ranged and fighting_def.weapons[index].ammo > 0:
				fighter.shots[index] = fighting_def.weapons[index].ammo
		return fighter

	## It is a [param kind] from now on, with as large a part of its hit points left as before.
	func become(kind: UnitDef, in_water: bool) -> void:
		hp = clampi(roundi(kind.hp * hp / float(maxi(def.hp, 1))), 1, kind.hp)
		unit.hp = hp
		def = kind
		flies = kind.has_rule(TraitDef.FLYING) or (in_water and kind.has_rule(TraitDef.MARINE))
		crosses = flies or kind.has_rule(TraitDef.SWIMMING)
		slotted = []
		shots.clear()
		charger = false
		for index: int in kind.weapons.size():
			charger = charger or (not kind.weapons[index].ranged and kind.weapons[index].charge > 0)
			if kind.weapons[index].ranged and kind.weapons[index].ammo > 0:
				shots[index] = kind.weapons[index].ammo
		hit_and_run = false
		falling_back = 0
		returning = false
		unhinged = 0
		commanded = true

	func timer(spell_id: String) -> SpellTimer:
		if not timers.has(spell_id):
			timers[spell_id] = SpellTimer.new()
		return timers[spell_id]

	## Its resistance to [param type_id] in percent.
	func resist(type_id: String) -> int:
		return def.resist_to(type_id)

	## Its first ranged weapon that still has shots, or null.
	func usable_ranged() -> WeaponDef:
		if not def.shoots() or statuses.has(BattleEffects.BLINDED):
			return null
		for index: int in def.weapons.size():
			var weapon: WeaponDef = def.weapons[index]
			if weapon.ranged and (not shots.has(index) or shots[index] > 0):
				return weapon
		return null

	## Uses one shot of [param weapon] when its ammo is limited.
	func spend_shot(weapon: WeaponDef) -> void:
		var index: int = def.weapons.find(weapon)
		if shots.has(index):
			shots[index] = maxi(shots[index] - 1, 0)

	func active() -> bool:
		return not dead and not routed

	func morale() -> int:
		return def.morale - dread - (BattleEffects.morale_lost(self) if not statuses.is_empty() else 0)

	func on_field() -> bool:
		return not dead and not fled

	## Every square it covers, standing with its top-left square on [param anchor].
	func cells_at(anchor: Vector2i) -> Array[Vector2i]:
		var found: Array[Vector2i] = []
		for dy: int in size:
			for dx: int in size:
				found.append(anchor + Vector2i(dx, dy))
		return found

	func cells() -> Array[Vector2i]:
		return cells_at(cell)

## A dark cloud on the field: missiles into it or through it mostly miss.
class Murk:
	var at: Vector2 = Vector2.ZERO
	## How far it reaches from its middle, and the last round it is there.
	var size: int = 1
	var until: int = 0

	## Whether a shot from [param from] to [param to] passes through it.
	func between(from: Vector2, to: Vector2) -> bool:
		return Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) <= size + 0.5

## When one caster may next cast one spell, in rounds.
class SpellTimer:
	## The first round it may be cast again after its cooldown.
	var ready: int = 1
	## The last round of its fatigue window, or -1 while none is open.
	var window_end: int = -1
	## The first round it may be cast again after resting.
	var rest_until: int = 0

## Where a battle is fought: the overworld tile's terrain and its site's battle layout.
class Setting:
	var terrain_id: String = "plains"
	var layout_id: String = ""
	## The side that ambushes the other ([method Stealth.ambusher]), or -1: the armies start only
	## [member ContentDB.ambush_gap] columns apart and the other side does nothing in the first
	## [member ContentDB.ambush_rounds] rounds.
	var ambusher: int = -1
	## The defenders have an alarm shell: they guard a spire or a nest of a swarm ([method Swarm.keeps_shell]).
	var shell: bool = false
	## The armies (ids) of ancient Deep Ones, who may know the Herald ([Offering]).
	var ancients: Dictionary[int, bool] = {}
	## A battle at sea ([Decks]): the attackers (army id) who come from the coast and what it is there, and the side those without a ship
	## chose ([member ArmyState.flank]) by army.
	var ashore: Dictionary[int, bool] = {}
	var shore_terrain: String = ""
	var flanks: Dictionary[int, String] = {}

	static func of(terrain: String, layout: String = "") -> Setting:
		var setting: Setting = Setting.new()
		setting.terrain_id = terrain
		setting.layout_id = layout
		return setting

	## The setting of a battle at [param pos]: the tile's terrain and the layout of the site there, if any, and
	## whether [param attackers] ambush the defenders there or walk into an ambush.
	static func at(content: ContentDB, state: GameState, pos: WorldPos, attackers: Array[ArmyState] = []) -> Setting:
		var setting: Setting = Setting.new()
		setting.terrain_id = state.worlds[pos.world].terrain_at(pos.cell)
		var site: SiteState = state.site_at(pos)
		var site_def: SiteDef = content.get_site(site.def_id) if site != null else null
		setting.layout_id = site_def.battle_layout if site_def != null and site.building == 0 and not _from_within(state, attackers) else ""
		if setting.layout_id.is_empty():
			setting.layout_id = Cult.reef_layout(content, state, pos, attackers)
		setting.ambusher = Stealth.ambusher(content, state, attackers, pos)
		setting.shell = Swarm.keeps_shell(content, site)
		setting.ancients = Offering.ancients(content, state, attackers + state.armies_at(pos))
		if Ships.on_water(content, state, pos):
			for army: ArmyState in attackers:
				if not Ships.on_water(content, state, army.pos) and Ships.needs(content, army) > 0:
					setting.ashore[army.id] = true
					setting.shore_terrain = state.worlds[army.pos.world].terrain_at(army.pos.cell)
		return setting

	## Whether it is fought beneath the sea.
	func in_water(content: ContentDB) -> bool:
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		return terrain != null and terrain.underwater

	## Whether all of [param attackers] are soldiers who fight for the garrison they belonged to: no wall stops them ([Mutiny]).
	static func _from_within(state: GameState, attackers: Array[ArmyState]) -> bool:
		for army: ArmyState in attackers:
			if army.within:
				continue
			if army.owner < 0 or state.players[army.owner].rebellion == null or not state.players[army.owner].rebellion.inside.has(army.id):
				return false
		return not attackers.is_empty()

## The outcome and the full log, for the rules and for the replay.
class Report:
	## [constant ATTACKER] or [constant DEFENDER].
	var winner: int = DEFENDER
	var rounds: int = 0
	## The round in which an alarm shell sounded; 0 for never.
	var alarm: int = 0
	## Owner id of each side.
	var owners: Array[int] = [0, 0]
	## The field at the start: width, height, terrain, layout, wall_x, objects [{oid, def, x, y, hp}], and the
	## ambusher's side when there was an ambush.
	var field: Dictionary = {}
	## Every unit at the start: uid, def, side, army, rank, hp, max_hp, x, y (top-left square), size.
	var units: Array[Dictionary] = []
	## In order, each with its round and kind:
	## move {unit, x, y} · strike {actor, target, weapon, type, ranged, hit, damage, killed, crit (an exploding
	## roll), area (struck by an area attack), sweep (carried over from a kill), drained (healed the actor),
	## spell (a spell's strike), shot, splash (pictures of [EffectArt])} · cast {actor, spell, target, type, friendly} · heal {actor, unit, amount, spell} ·
	## fatigue {unit, spell, rounds} (a spell rests) ·
	## at sea ([Decks]): throw, splash (fell into the water), climb {unit, x, y} · sail {ship, x, y, units} · planks {planks: [[x, y, w, h]], early} ·
	## taken {ship, side} · hull {ship, damage} · sink {ship} ·
	## break {actor, object, damage, destroyed} · rout {unit} · flee {unit} (left the field) ·
	## effect {unit, effect, actor, rounds} (took hold) · resist {unit, effect} · tick {unit, effect, actor,
	## damage, killed} (burning or poison) · thorns {actor, unit, damage, killed} (a shell gave a part of the blow back) ·
	## mimic {unit, def} (it looks and fights like this kind now) · hatch {actor, unit: as in [member units]} (joins the battle; it is in no army and none of the other lists) · recover {unit, effect} (wore off) · gate {open, objects} · abandon {units} (the
	## gate closed before they were back) · surrender {unit} (gives itself up and is out of the battle) ·
	## alarm {unit} (it sounds its shell: [Swarm]) · join {actor, unit, army} (it changes sides and fights for that army now) ·
	## turn {actor, unit, army, def, hp, max_hp} (it lost its mind, is a Deep One now and fights for that army) ·
	## murk {actor, x, y, size, rounds} (a dark cloud lies there from now on).
	var actions: Array[Dictionary] = []
	var dead: Array[int] = []
	## Survivors who fled (on or off the field).
	var routed: Array[int] = []
	## Who changed sides (unit id), and the army it fought for in the end ([Offering]).
	var joined: Dictionary[int, int] = {}
	## Who lost its mind in the battle (unit id), and the Deep One it became ([Madness]). They are among [member joined] too.
	var turned: Dictionary[int, String] = {}
	## Points of madness (by unit id) from spells ([member SpellDef.madness]).
	var madness: Dictionary[int, int] = {}
	## Wounds the survivors keep ([Wounds]): {unit, trait}.
	var wounds: Array[Dictionary] = []
	## Experience the survivors gained ([Experience]): {unit, xp}, and level when it rose to a new level.
	var experience: Array[Dictionary] = []

	## The whole report as data. It shares its lists with the report (a big battle's log is long): change neither.
	func to_dict() -> Dictionary:
		var data: Dictionary = {"winner": winner, "rounds": rounds, "owners": owners, "field": field, "units": units, "actions": actions,
			"dead": dead, "routed": routed, "wounds": wounds, "experience": experience}
		if alarm > 0:
			data["alarm"] = alarm
		if not joined.is_empty():
			data["joined"] = joined
		if not madness.is_empty():
			data["madness"] = madness
		return data


## How [param attackers] and [param defenders] (either may be empty) stand on the battlefield of [param setting]
## before a fight: a [Report] with the field and the units only (no actions), for showing an army's troops.
## Use its own [param rng] (not the game's), so looking changes nothing.
static func muster(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState],
		setting: Setting = null) -> Report:
	var report: Report = Report.new()
	report.owners = [attackers[0].owner if not attackers.is_empty() else GameState.NOBODY,
		defenders[0].owner if not defenders.is_empty() else GameState.NOBODY]
	report.winner = ATTACKER
	var lineup: Lineup = _line_up(content, rng, attackers, defenders, setting if setting != null else Setting.new(), report)
	if lineup.field.decks != null:
		report.units.append_array(lineup.field.decks.at_the_helm())
	return report


static func fight(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState],
		setting: Setting = null) -> Report:
	var where: Setting = setting if setting != null else Setting.new()
	var in_water: bool = where.in_water(content)
	var report: Report = Report.new()
	report.owners = [attackers[0].owner, defenders[0].owner]
	var lineup: Lineup = _line_up(content, rng, attackers, defenders, where, report)
	var field: Battlefield = lineup.field
	var fighters: Array[Fighter] = lineup.fighters
	var crowd: BattleCrowd = BattleCrowd.of(field, fighters)
	# Each army's size and whether it had a commander, as the battle starts, for morale.
	var start_counts: Dictionary[int, int] = {}
	var led: Dictionary[int, bool] = {}
	for fighter: Fighter in fighters:
		start_counts[fighter.army_id] = (start_counts[fighter.army_id] if start_counts.has(fighter.army_id) else 0) + 1
		if fighter.def.command_rank > 0:
			led[fighter.army_id] = true
	# The armies that command the corrupted.
	var ruled: Dictionary[int, bool] = {}
	var healing: Array[Fighter] = []
	var bulwarks: Array[Fighter] = []
	var burning: Array[Fighter] = []
	for fighter: Fighter in fighters:
		if fighter.def.has_rule(TraitDef.REGENERATE):
			healing.append(fighter)
		if fighter.def.has_rule(TraitDef.BULWARK):
			bulwarks.append(fighter)
		if fighter.def.has_rule(TraitDef.FLARES):
			burning.append(fighter)
		if fighter.def.has_rule(TraitDef.COMMANDS_CORRUPTED):
			ruled[fighter.army_id] = true
	if not ruled.is_empty():
		for fighter: Fighter in fighters:
			fighter.commanded = ruled.has(fighter.army_id)
	var murks: Array[Murk] = []
	# The squares of the wall, to find its breaches.
	var wall: Array[Vector2i] = []
	for cell: Vector2i in field.obstacles:
		if field.obstacles[cell].def.wall:
			wall.append(cell)
	var horrors: Array[Fighter] = fighters.filter(func(fighter: Fighter) -> bool: return fighter.def.has_rule(TraitDef.HIDEOUS))
	var beheld: Array[int] = [0, 0]
	if not horrors.is_empty():
		beheld = _behold(horrors, fighters, beheld)
		report.field["dread"] = beheld
	var ordered: Dictionary[int, bool] = {}
	for army: ArmyState in defenders:
		if army.battle_order == ArmyState.ORDER_SORTIE:
			ordered[army.id] = true
	var sortie: Sortie = Sortie.of(field, fighters, ordered)
	var shells: Array[Fighter] = fighters.filter(func(fighter: Fighter) -> bool: 
		return fighter.def.has_rule(TraitDef.ALARM_SHELL) or (where.shell and fighter.side == DEFENDER))
	for round_number: int in range(1, content.max_rounds + 1):
		if crowd.fighting[ATTACKER] == 0 or crowd.fighting[DEFENDER] == 0:
			break
		report.rounds = round_number
		_lasting_harm(fighters, crowd, round_number, report)
		if crowd.fighting[ATTACKER] == 0 or crowd.fighting[DEFENDER] == 0:
			break
		var strike: Strike = Strike.new()
		strike.content = content
		strike.field = field
		strike.fighters = fighters
		strike.crowd = crowd
		strike.rng = rng
		strike.round_number = round_number
		strike.report = report
		strike.in_water = in_water
		strike.bulwarks = bulwarks
		strike.start_counts = start_counts
		strike.ancients = where.ancients
		while not murks.is_empty() and murks[0].until < round_number:
			murks.pop_front()
		strike.murks = murks
		if not report.joined.is_empty():
			crowd.end_mercy(round_number)
		if field.decks != null:
			field.decks.begin_round(strike)
			if crowd.fighting[ATTACKER] == 0 or crowd.fighting[DEFENDER] == 0:
				break
		_rouse(strike)
		var sallied: bool = _sally(strike, sortie)
		if sortie != null:
			sortie.begin_round(strike, sallied)
		strike.surprised = 1 - where.ambusher if where.ambusher >= 0 and round_number <= content.ambush_rounds else -1
		for side: int in 2:
			if side != strike.surprised:
				_move_side(strike, side, wall, sortie)
		_sting(strike)
		_flare(strike, burning)
		if crowd.fighting[ATTACKER] == 0 or crowd.fighting[DEFENDER] == 0:
			break
		_attack_phase(strike)
		if not horrors.is_empty():
			beheld = _behold(horrors, fighters, beheld)
		_check_morale(content, fighters, crowd, start_counts, led, rng, round_number, report)
		if not shells.is_empty() and report.alarm == 0 and round_number >= content.alarm_from:
			_sound(strike, shells)
		_wear_off(fighters, rng, round_number, report)
		_regenerate(healing, round_number, report)
	report.winner = ATTACKER if crowd.fighting[ATTACKER] > 0 and crowd.fighting[DEFENDER] == 0 else DEFENDER
	if field.decks != null:
		report.dead.append_array(field.decks.settle())
	for fighter: Fighter in fighters:
		# Units that remember each other would keep each other in memory for good.
		fighter.struck_by = null
		fighter.seen = null
		if fighter.hatched:
			continue
		if fighter.dead:
			report.dead.append(fighter.unit.id)
		elif fighter.routed:
			report.routed.append(fighter.unit.id)
		if not fighter.dead and not fighter.heavy_blows.is_empty():
			var wound: String = Wounds.roll(content, rng, fighter.def, fighter.heavy_blows)
			if not wound.is_empty():
				report.wounds.append({"unit": fighter.unit.id, "trait": wound})
		if not fighter.dead:
			_gain_experience(content, fighter, report)
	return report


## What [param fighter], a survivor, learned in the battle; a new level is noted with it.
static func _gain_experience(content: ContentDB, fighter: Fighter, report: Report) -> void:
	var gained: int = Experience.earned(content, fighter.kills, fighter.harm)
	if gained <= 0:
		return
	var entry: Dictionary = {"unit": fighter.unit.id, "xp": gained}
	var kind: UnitDef = content.get_unit(fighter.unit.def_id)
	var now: int = Experience.level_at(content, kind, fighter.unit.xp)
	var then: int = Experience.level_at(content, kind, fighter.unit.xp + gained)
	if then > now:
		entry["level"] = then
	report.experience.append(entry)


## Chance that an attack lands: 50% at equal skill, 5 points per point of difference, between 10% and 95%.
static func hit_chance(attack: int, defense: int) -> float:
	return clampf(0.5 + 0.05 * (attack - defense), 0.1, 0.95)


static func _move_side(strike: Strike, side: int, wall: Array[Vector2i], sortie: Sortie = null) -> void:
	var field: Battlefield = strike.field
	var crowd: BattleCrowd = strike.crowd
	var fighters: Array[Fighter] = strike.fighters
	var content: ContentDB = strike.content
	var round_number: int = strike.round_number
	var report: Report = strike.report
	crowd.look()
	var ways: Ways = Ways.new(field, crowd, side)
	if field.decks != null:
		field.decks.begin_moves(side, crowd.side_fighting[1 - side], crowd.costs)
	var breached: bool = _breached(side, field, fighters, wall)
	# Behind a belt those near enough meet the enemies who come through it.
	var met: bool = side == DEFENDER and not field.belt.is_empty() and _reached(fighters, field.belt_columns.y + 1)
	var skirmished: Dictionary[int, bool] = _skirmish(strike, side, ways)
	# The way home for those who run back to their gate.
	var homeward: PackedInt32Array = field.distances(sortie.home(field), side, crowd.costs) if sortie != null and side == DEFENDER \
		and sortie.stage == Sortie.BACK else PackedInt32Array()
	for fighter: Fighter in _shuffled(crowd.side_standing[side], strike.rng):
		if not skirmished.is_empty() and skirmished.has(fighter.order):
			continue
		fighter.blocked_by = null
		fighter.moved = false
		var from: Vector2i = fighter.cell
		if not fighter.statuses.is_empty() and not BattleEffects.can_move(fighter):
			continue
		if fighter.overboard > 0:
			continue
		if fighter.routed and field.decks != null and not field.decks.hulls.is_empty():
			field.decks.flee(strike, fighter, ways.away())
		elif fighter.routed:
			_flee(fighter, field, crowd, round_number, report)
		elif _stung(fighter, field) and strike.rng.range_int(1, 100) <= field.belt_of.holds:
			# Caught in it for this round.
			continue
		elif fighter.returning and not homeward.is_empty():
			_run_home(strike, fighter, homeward)
		elif fighter.falling_back > 0 or (fighter.hit_and_run and fighter.charger and fighter.melee_rounds >= content.run_melee_rounds):
			_fall_back(strike, fighter, ways)
		elif fighter.holding:
			# Once the wall is breached, the melee units meet the enemy coming through; the archers keep their places.
			if (breached or (met and crowd.any_within(fighter, MEET))) and fighter.usable_ranged() == null and not _holds_position(fighter, crowd, ways):
				var out: PackedInt32Array = ways.nearest()
				for _step: int in BattleEffects.battle_move_of(fighter):
					if not _step_toward_enemy(fighter, field, out, crowd) or _in_touch(fighter, crowd, ways):
						break
		elif _holds_position(fighter, crowd, ways) or (not fighter.slotted.is_empty() and _could_cast(fighter, crowd, round_number)):
			continue
		else:
			# Flying units go over walls, trees and rocks, toward their focus too.
			var flying: bool = (fighter.flies and not field.obstacles.is_empty()) or (field.decks != null and fighter.crosses)
			var way: PackedInt32Array = ways.flight() if flying else ways.nearest()
			if not fighter.focus.is_empty():
				var aim: PackedInt32Array = ways.toward(fighter.focus, flying)
				if not aim.is_empty() and _footprint_distance(fighter, fighter.cell, field, aim) \
						<= _footprint_distance(fighter, fighter.cell, field, way) + content.focus_detour:
					way = aim
			for _step: int in BattleEffects.battle_move_of(fighter):
				if not _step_toward_enemy(fighter, field, way, crowd) or _in_touch(fighter, crowd, ways) or _stung(fighter, field):
					break
		fighter.moved = fighter.cell != from
		if fighter.on_field() and fighter.cell != from:
			report.actions.append({"round": round_number, "kind": "move", "unit": fighter.unit.id, "x": fighter.cell.x, "y": fighter.cell.y})


## Hit and run archers of [param side] step back when an enemy comes within [member ContentDB.skirmish_range]
## squares: those threatened and every such archer standing next to them, the rear first so the front has room.
## Returns those that moved (or tried), by [member Fighter.order].
static func _skirmish(strike: Strike, side: int, ways: Ways) -> Dictionary[int, bool]:
	var group: Dictionary[int, bool] = {}
	var crowd: BattleCrowd = strike.crowd
	if not crowd.runners[side]:
		return group
	var queue: Array[Fighter] = []
	for fighter: Fighter in crowd.side_fighting[side]:
		if _skirmisher(fighter, side, crowd) and crowd.any_within(fighter, strike.content.skirmish_range):
			group[fighter.order] = true
			queue.append(fighter)
	var index: int = 0
	while index < queue.size():
		var fighter: Fighter = queue[index]
		index += 1
		for cell: Vector2i in fighter.cells():
			for offset: Vector2i in Battlefield.NEIGHBOURS:
				var other: Fighter = crowd.unit_on(cell + offset)
				if other != null and not group.has(other.order) and _skirmisher(other, side, crowd):
					group[other.order] = true
					queue.append(other)
	if queue.is_empty():
		return group
	var away: PackedInt32Array = ways.away()
	# The rear first: farthest from the enemy.
	queue.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		var far_a: int = _footprint_distance(a, a.cell, strike.field, away)
		var far_b: int = _footprint_distance(b, b.cell, strike.field, away)
		return far_a > far_b or (far_a == far_b and a.order < b.order))
	for fighter: Fighter in queue:
		fighter.blocked_by = null
		var from: Vector2i = fighter.cell
		for _step: int in BattleEffects.battle_move_of(fighter):
			if not _step_away(fighter, strike.field, away, crowd):
				break
		fighter.moved = fighter.cell != from
		if fighter.moved:
			strike.report.actions.append({"round": strike.round_number, "kind": "move", "unit": fighter.unit.id,
				"x": fighter.cell.x, "y": fighter.cell.y})
	return group


## Whether [param fighter] keeps its distance this round: a hit and run unit of [param side] with shots left,
## free to move and not already in melee.
static func _skirmisher(fighter: Fighter, side: int, crowd: BattleCrowd) -> bool:
	return fighter.side == side and fighter.hit_and_run and fighter.active() and not fighter.routed \
		and fighter.falling_back == 0 and fighter.usable_ranged() != null and BattleEffects.can_move(fighter) \
		and not crowd.touched(fighter)


## Defenders waiting around their tower go for the enemy when one is within [member ContentDB.sortie_range] squares or struck at
## them.
static func _rouse(strike: Strike) -> void:
	if not strike.field.tower.has_area():
		return
	for fighter: Fighter in strike.fighters:
		if fighter.waits and fighter.active() and (fighter.struck_by != null or strike.crowd.any_within(fighter, strike.content.sortie_range)):
			fighter.waits = false
			fighter.holding = false


## Ends the hold of every holding defender once the attackers' strength (worth times health of those still
## fighting, [method UnitDef.power]) is below [member ContentDB.sally_strength] of the defenders', or after round
## [member ContentDB.hold_rounds]; behind a belt ([member Battlefield.belt]) after [member Battlefield.belt_patience] rounds, or when weak attackers are in it.
## Against weak attackers they come out of their gate, which stays open then. With a [param sortie], only that comes out.
## Returns whether they sally now.
static func _sally(strike: Strike, sortie: Sortie) -> bool:
	var content: ContentDB = strike.content
	var fighters: Array[Fighter] = strike.fighters
	var holding: bool = false
	for fighter: Fighter in fighters:
		if fighter.holding and fighter.active():
			holding = true
			break
	if not holding:
		return false
	var strength: Array[float] = [0.0, 0.0]
	for fighter: Fighter in fighters:
		if fighter.active():
			strength[fighter.side] += fighter.def.power() * float(fighter.hp) / float(maxi(fighter.def.hp, 1))
	var weak: bool = strength[ATTACKER] < content.sally_strength * strength[DEFENDER]
	var field: Battlefield = strike.field
	if not field.belt.is_empty():
		# Behind a belt they let everybody come into it first, the weak too, and wait less long for those who do not come.
		if strike.round_number <= field.belt_patience and not (weak and _reached(fighters, field.belt_columns.x)):
			return false
	elif strike.round_number <= content.hold_rounds and not weak:
		return false
	if sortie != null:
		return true
	for fighter: Fighter in fighters:
		fighter.holding = false
	if weak and not strike.field.gate.is_empty() and not strike.field.gate_open and not strike.field.gate_broken():
		Sortie.open(strike)
	return true


## Whether an attacker still fighting has come as far as column [param column].
static func _reached(fighters: Array[Fighter], column: int) -> bool:
	return fighters.any(func(fighter: Fighter) -> bool:
		return fighter.side == ATTACKER and fighter.active() and fighter.cell.x + fighter.size - 1 >= column)


## The distances one side moves by in one round, each worked out when a unit first asks for it: the enemies stand
## still while the side moves, and where its own units stood at first is noted ([member BattleCrowd.costs]).
class Ways:
	var _field: Battlefield
	var _side: int = 0
	var _enemies: Array[Fighter] = []
	var _costs: PackedInt32Array = PackedInt32Array()
	var _nearest: PackedInt32Array = PackedInt32Array()
	var _flight: PackedInt32Array = PackedInt32Array()
	var _away: PackedInt32Array = PackedInt32Array()
	var _aims: Dictionary[String, PackedInt32Array] = {}

	func _init(field: Battlefield, crowd: BattleCrowd, side: int) -> void:
		_field = field
		_side = side
		_enemies.assign(crowd.side_fighting[1 - side] if crowd.spared == 0 else crowd.side_fighting[1 - side].filter(func(enemy: Fighter) -> bool: return enemy.spared == 0))
		_costs = crowd.costs.duplicate()

	func ground() -> Battlefield:
		return _field

	## Steps to the nearest enemy.
	func nearest() -> PackedInt32Array:
		if _nearest.is_empty():
			_nearest = _field.distances(_cells(""), _side, _costs)
		return _nearest

	## [method nearest] once a unit asked for it; empty before.
	func known() -> PackedInt32Array:
		return _nearest

	## Steps to the nearest enemy for units flying over obstacles.
	func flight() -> PackedInt32Array:
		if _flight.is_empty():
			_flight = _field.distances(_cells(""), _side, _costs, true)
		return _flight

	## Steps from the enemy over open ground (not around other units), for units falling back.
	func away() -> PackedInt32Array:
		if _away.is_empty():
			_away = _field.distances(_cells(""), _side)
		return _away

	## Steps to the nearest enemy of rank [param kind] ([member Fighter.focus]); empty when none is left fighting.
	func toward(kind: String, over_obstacles: bool) -> PackedInt32Array:
		var key: String = kind + ("^" if over_obstacles else "")
		if not _aims.has(key):
			var cells: Array[Vector2i] = _cells(kind)
			_aims[key] = PackedInt32Array() if cells.is_empty() else _field.distances(cells, _side, _costs, over_obstacles)
		return _aims[key]

	## The squares of the enemies of rank [param kind] ("": of all).
	func _cells(kind: String) -> Array[Vector2i]:
		var cells: Array[Vector2i] = []
		for enemy: Fighter in _enemies:
			if not kind.is_empty() and enemy.def.rank != kind:
				continue
			if enemy.size == 1:
				cells.append(enemy.cell)
			else:
				cells.append_array(enemy.cells())
		return cells


## Whether the defenders' wall is breached (a square of it broken) or an enemy stands inside it, for holding
## defenders ([param side]) behind a wall.
static func _breached(side: int, field: Battlefield, fighters: Array[Fighter], wall: Array[Vector2i]) -> bool:
	if side != DEFENDER or wall.is_empty():
		return false
	for cell: Vector2i in wall:
		if field.obstacle_at(cell) == null and not (field.gate_open and field.gate_at(cell)):
			return true
	for fighter: Fighter in fighters:
		if fighter.side != side and fighter.active() and (field.inside(fighter.cell) or field.inside(fighter.cell + Vector2i.ONE * (fighter.size - 1))):
			return true
	return false


## [param fighter] runs for its gate by [param homeward] (steps to the squares behind it), leaving melee once: every enemy beside
## it gets a free strike.
static func _run_home(strike: Strike, fighter: Fighter, homeward: PackedInt32Array) -> void:
	if not fighter.turned:
		fighter.turned = true
		_free_strikes(strike, fighter)
		if not fighter.active():
			return
	for _step: int in BattleEffects.battle_move_of(fighter):
		if not _step_toward_enemy(fighter, strike.field, homeward, strike.crowd):
			break


## Every enemy beside [param fighter], who turns away from them, strikes it once.
static func _free_strikes(strike: Strike, fighter: Fighter) -> void:
	for enemy: Fighter in strike.crowd.beside(fighter):
		var weapon: WeaponDef = enemy.def.melee_weapon()
		if weapon != null and enemy.active() and BattleEffects.can_act(enemy):
			_strike(strike, enemy, fighter, weapon, 0, false)
		if not fighter.active():
			return


## Hit and run: [param fighter] leaves melee (every enemy next to it gets a free strike) and falls back
## [member ContentDB.run_back_steps] squares over its moves; then its charge is ready again. Stops early when
## it has nowhere to go.
static func _fall_back(strike: Strike, fighter: Fighter, ways: Ways) -> void:
	if fighter.falling_back == 0:
		fighter.falling_back = strike.content.run_back_steps
		fighter.melee_rounds = 0
		_free_strikes(strike, fighter)
		if not fighter.active():
			return
	for _step: int in BattleEffects.battle_move_of(fighter):
		if not _step_away(fighter, strike.field, ways.away(), strike.crowd):
			fighter.falling_back = 0
		else:
			fighter.falling_back -= 1
		if fighter.falling_back == 0:
			fighter.engaged = false
			return


## Steps to the free neighbouring position farthest from the enemy ([param dist]), if that is farther than
## where it stands. Returns whether it moved.
static func _step_away(fighter: Fighter, field: Battlefield, dist: PackedInt32Array, crowd: BattleCrowd) -> bool:
	var here: int = _footprint_distance(fighter, fighter.cell, field, dist)
	var best: int = here
	var best_cell: Vector2i = fighter.cell
	for offset: Vector2i in Battlefield.NEIGHBOURS:
		var next: Vector2i = fighter.cell + offset
		var score: int = _footprint_distance(fighter, next, field, dist)
		if score < Battlefield.BLOCKED and score > best and _fits(fighter, next, field, crowd):
			best = score
			best_cell = next
	if best_cell == fighter.cell:
		return false
	crowd.place(fighter, best_cell)
	return true


## A unit stays where it is when it can already fight: an enemy next to it or within reach of a long weapon,
## or one within reach of a ranged weapon with shots left.
static func _holds_position(fighter: Fighter, crowd: BattleCrowd, ways: Ways) -> bool:
	if _in_touch(fighter, crowd, ways):
		return true
	if (fighter.def.melee_reach() > 1 or fighter.size >= GIANT) and crowd.any_within(fighter, _reach_of(ways.ground(), fighter, fighter.def.melee_reach())) \
			and not struck_over(ways.ground(), crowd, fighter, _reach_of(ways.ground(), fighter, fighter.def.melee_reach())).is_empty():
		return true
	var ranged: WeaponDef = fighter.usable_ranged()
	return ranged != null and crowd.any_within(fighter, ranged.reach)


## Whether a fighting enemy touches [param fighter] while its side moves (and the enemies stand still).
## A square next to an enemy costs at most one step onto a taken square, so once its side's distances are known
## most units, farther away, need no look around.
static func _in_touch(fighter: Fighter, crowd: BattleCrowd, ways: Ways) -> bool:
	if fighter.size == 1 and not fighter.flies and not (fighter.crosses and ways.ground().decks != null):
		var dist: PackedInt32Array = ways.known()
		if not dist.is_empty() and dist[crowd.number_of(fighter.cell)] > 1 + Battlefield.CROWD_COST:
			return false
	return crowd.touched(fighter)


## Steps to the neighbouring position closest to an enemy (for a large being, the one that brings its nearest
## square closest). Stops (and remembers the obstacle) when the best way forward is through an obstacle.
## Returns whether the unit moved.
static func _step_toward_enemy(fighter: Fighter, field: Battlefield, dist: PackedInt32Array,
		crowd: BattleCrowd) -> bool:
	if fighter.size == 1:
		return _step_one(fighter, field, dist, crowd)
	if field.decks != null and not fighter.crosses:
		return field.decks.step_broad(fighter, crowd)
	var here: int = _footprint_distance(fighter, fighter.cell, field, dist)
	# The neighbouring positions nearest the enemy first (equally near ones in the order of NEIGHBOURS), as
	# score * 8 + the neighbour's number in one sorted list.
	var options: PackedInt32Array = PackedInt32Array()
	for index: int in Battlefield.NEIGHBOURS.size():
		var score: int = _footprint_distance(fighter, fighter.cell + Battlefield.NEIGHBOURS[index], field, dist)
		if score < Battlefield.BLOCKED:
			options.append(score * 8 + index)
	options.sort()
	var open_ground: bool = field.obstacles.is_empty() or fighter.flies
	for option: int in options:
		var next: Vector2i = fighter.cell + Battlefield.NEIGHBOURS[option % 8]
		if not open_ground:
			var blocked: bool = false
			var breakable: Battlefield.Obstacle = null
			for cell: Vector2i in fighter.cells_at(next):
				var obstacle: Battlefield.Obstacle = field.obstacle_at(cell)
				if obstacle == null:
					continue
				if Battlefield.can_break(obstacle, fighter.side) and obstacle.def.breaks_with(fighter.def.melee_weapon()):
					breakable = obstacle if breakable == null else breakable
				else:
					blocked = true
			if blocked:
				continue
			if breakable != null:
				fighter.blocked_by = breakable
				return false
		@warning_ignore("integer_division")
		if option / 8 >= here or not crowd.free_for(fighter, next):
			continue
		crowd.place(fighter, next)
		return true
	return false


## [method _step_toward_enemy] for a unit of one square, in one look around: this runs for every unit every step.
static func _step_one(fighter: Fighter, field: Battlefield, dist: PackedInt32Array, crowd: BattleCrowd) -> bool:
	var at: int = crowd.number_of(fighter.cell)
	var here: int = dist[at]
	var open_ground: bool = field.obstacles.is_empty() or fighter.flies
	# Obstacles worth breaking count even when they are no nearer to the enemy.
	var best: int = here if open_ground else Battlefield.BLOCKED
	var best_step: int = -1
	var breakable: Battlefield.Obstacle = null
	for step: int in 8:
		var next: int = at + crowd.steps[step]
		var score: int = dist[next]
		if score >= best:
			continue
		if not open_ground:
			var obstacle: Battlefield.Obstacle = field.obstacle_at(fighter.cell + Battlefield.NEIGHBOURS[step])
			if obstacle != null:
				if Battlefield.can_break(obstacle, fighter.side) and obstacle.def.breaks_with(fighter.def.melee_weapon()):
					best = score
					best_step = step
					breakable = obstacle
				continue
			if score >= here:
				continue
		if crowd.is_free(next):
			best = score
			best_step = step
			breakable = null
	if best_step < 0:
		return false
	if breakable != null:
		fighter.blocked_by = breakable
		return false
	crowd.place(fighter, fighter.cell + Battlefield.NEIGHBOURS[best_step])
	return true


## The distance to the nearest enemy from the closest square [param fighter] would cover with its top-left
## square on [param anchor]; [constant Battlefield.BLOCKED] when it would not fit on the field.
static func _footprint_distance(fighter: Fighter, anchor: Vector2i, field: Battlefield, dist: PackedInt32Array) -> int:
	if fighter.size == 1:
		return dist[field.number_of(anchor)]
	var best: int = Battlefield.BLOCKED
	for cell: Vector2i in fighter.cells_at(anchor):
		if not field.in_bounds(cell):
			return Battlefield.BLOCKED
		best = mini(best, dist[field.number_of(cell)])
	return best


## How far [param fighter]'s melee weapon of [param reach] strikes: very large units reach over a wall to those on it.
static func _reach_of(field: Battlefield, fighter: Fighter, reach: int) -> int:
	return maxi(reach, 2) if fighter.size >= GIANT and field.walled() else reach


## The nearest enemies [param fighter] can strike with a weapon of [param reach]: nobody behind a wall that stands, unless it
## flies or is very large.
static func struck_over(field: Battlefield, crowd: BattleCrowd, fighter: Fighter, reach: int) -> Array[Fighter]:
	if not field.walled() or fighter.flies or fighter.size >= GIANT:
		return crowd.nearest_enemies(fighter, reach)
	var open: Array[Fighter] = []
	var least: int = reach + 1
	for enemy: Fighter in crowd.foes_within(fighter, reach):
		var away: int = gap(fighter, enemy)
		if away > least or field.walled_off(fighter.cell, fighter.size, enemy.cell, enemy.size):
			continue
		if away < least:
			least = away
			open.clear()
		open.append(enemy)
	return open


## A fleeing unit runs toward its own edge and leaves the field when it gets there. A defender outside the wall cannot get
## there: it runs off along the wall, to the nearer side of the field.
static func _flee(fighter: Fighter, field: Battlefield, crowd: BattleCrowd, round_number: int,
		report: Report) -> void:
	if fighter.side == DEFENDER and fighter.cell.x < field.wall_x:
		_flee_along(fighter, field, crowd, round_number, report)
		return
	var direction: int = -1 if fighter.side == ATTACKER else 1
	for _step: int in fighter.def.battle_move:
		var edge: int = fighter.cell.x + (direction if direction < 0 else fighter.size - 1 + direction)
		if field.escaped(edge, fighter.side):
			crowd.vacate(fighter)
			fighter.fled = true
			report.actions.append({"round": round_number, "kind": "flee", "unit": fighter.unit.id})
			return
		for dy: int in [0, -1, 1]:
			var next: Vector2i = fighter.cell + Vector2i(direction, dy)
			if _fits(fighter, next, field, crowd):
				crowd.place(fighter, next)
				break
			if dy == -1 and field.tower.has_area() and field.tower.grow(1).has_point(fighter.cell + Vector2i(direction, 0)):
				# Around the tower.
				var aside: Vector2i = fighter.cell + Vector2i(0, -1 if fighter.cell.y < field.tower.get_center().y else 1)
				if _fits(fighter, aside, field, crowd):
					crowd.place(fighter, aside)
					break


static func _flee_along(fighter: Fighter, field: Battlefield, crowd: BattleCrowd, round_number: int, report: Report) -> void:
	var direction: int = -1 if fighter.cell.y < field.height / 2.0 else 1
	for _step: int in fighter.def.battle_move:
		if fighter.cell.y + direction < 0 or fighter.cell.y + fighter.size - 1 + direction >= field.height:
			crowd.vacate(fighter)
			fighter.fled = true
			report.actions.append({"round": round_number, "kind": "flee", "unit": fighter.unit.id})
			return
		for dx: int in [0, -1, 1]:
			var next: Vector2i = fighter.cell + Vector2i(dx, direction)
			if _fits(fighter, next, field, crowd):
				crowd.place(fighter, next)
				break


## Whether [param fighter] could stand at [param anchor]: on the field, clear of obstacles and other units.
static func _fits(fighter: Fighter, anchor: Vector2i, field: Battlefield, crowd: BattleCrowd) -> bool:
	for cell: Vector2i in fighter.cells_at(anchor):
		if not field.in_bounds(cell) or (field.obstacle_at(cell) != null and not fighter.flies):
			return false
	if field.decks != null and not fighter.crosses and field.decks.wet_at(anchor, fighter.size):
		return false
	return crowd.free_for(fighter, anchor)


static func _attack_phase(strike: Strike) -> void:
	var field: Battlefield = strike.field
	var crowd: BattleCrowd = strike.crowd
	var rng: GameRng = strike.rng
	var round_number: int = strike.round_number
	var report: Report = strike.report
	crowd.look()
	for fighter: Fighter in _shuffled(crowd.standing, rng):
		if fighter.dead or fighter.routed or fighter.side == strike.surprised or fighter.overboard > 0:
			continue
		if not fighter.statuses.is_empty() and not BattleEffects.can_act(fighter):
			continue
		if crowd.fighting[1 - fighter.side] == 0:
			return
		var wild: int = BattleEffects.wildness(fighter)
		if wild > 0 and rng.range_int(1, 100) <= wild and _lash_out(strike, fighter):
			continue
		if not fighter.slotted.is_empty() and _cast(strike, fighter):
			continue
		var strikes_to: int = _reach_of(field, fighter, fighter.def.strikes_to())
		var near: bool = crowd.touched(fighter) or (strikes_to > 1 and not crowd.out_of_reach(fighter, strikes_to))
		if near and _melee(strike, fighter):
			fighter.engaged = true
			if fighter.hit_and_run and fighter.charger:
				fighter.melee_rounds += 1
			continue
		var ranged: WeaponDef = fighter.usable_ranged()
		var in_reach: Array[Fighter] = []
		if ranged != null:
			in_reach = crowd.nearest_enemies(fighter, ranged.reach)
		if not in_reach.is_empty():
			fighter.spend_shot(ranged)
			for shot: int in ranged.attacks:
				var aim: Array[Fighter] = in_reach if shot == 0 else crowd.nearest_enemies(fighter, ranged.reach)
				if aim.is_empty():
					break
				_attack(strike, fighter, _shot_at(strike, fighter, aim, ranged.reach), ranged)
		elif fighter.blocked_by != null:
			_break(field, fighter, rng, round_number, report)


## The unhinged [param fighter] strikes at a friend when one stands nearer than any enemy; false when none does, then it fights on as ever.
static func _lash_out(strike: Strike, fighter: Fighter) -> bool:
	var weapon: WeaponDef = fighter.def.melee_weapon()
	if weapon == null:
		return false
	var nearest: Fighter = null
	for friend: Fighter in strike.crowd.friends_within(fighter, weapon.reach):
		if friend.active() and (nearest == null or gap(fighter, friend) < gap(fighter, nearest)):
			nearest = friend
	if nearest == null or (strike.crowd.touched(fighter) and gap(fighter, nearest) >= 1 and strike.rng.range_int(0, 1) == 0):
		return false
	_strike(strike, fighter, nearest, weapon, 0, false)
	return true


## Casts the first slotted spell that is ready and has a target. Returns whether a spell was cast.
static func _cast(strike: Strike, fighter: Fighter) -> bool:
	var now: int = strike.round_number
	for spell: SpellDef in fighter.slotted:
		var timer: SpellTimer = fighter.timer(spell.id)
		if timer.window_end >= 0 and now > timer.window_end:
			# Fatigue: the spell's window is over; it rests before it can be cast again.
			timer.rest_until = timer.window_end + spell.rest + 1
			timer.window_end = -1
			if spell.rest > 0:
				strike.report.actions.append({"round": now, "kind": "fatigue", "unit": fighter.unit.id, "spell": spell.name,
					"rounds": spell.rest})
		if now < timer.ready or now < timer.rest_until:
			continue
		var aim: Fighter = _spell_target(strike, fighter, spell)
		if aim == null:
			continue
		if spell.fatigue > 0 and timer.window_end < 0:
			timer.window_end = now + spell.fatigue - 1
		timer.ready = now + spell.cooldown + 1
		strike.report.actions.append({"round": now, "kind": "cast", "actor": fighter.unit.id, "spell": spell.name,
			"target": aim.unit.id, "type": spell.strike.damage_type, "friendly": spell.target != SpellDef.ENEMY}.merged(_pictures(spell.strike, false)))
		if spell.target == SpellDef.ENEMY:
			_attack(strike, fighter, aim, spell.strike)
			if spell.madness > 0:
				# Last: whom it turns is no enemy any more.
				_madden(strike, fighter, aim, spell)
		else:
			for friend: Fighter in _spell_friends(strike, aim, spell):
				_bless(strike, fighter, friend, spell)
			_hatch(strike, fighter, spell)
			if spell.murk_size > 0:
				var murk: Murk = Murk.new()
				# Before them, so that they walk into it and it lies between them and the shooters.
				murk.at = Vector2(aim.cell) + Vector2.ONE * (aim.size - 1) * 0.5 + Vector2(MURK_AHEAD if fighter.side == ATTACKER else -MURK_AHEAD, 0)
				murk.size = spell.murk_size
				murk.until = now + spell.murk_rounds - 1
				strike.murks.append(murk)
				strike.report.actions.append({"round": now, "kind": "murk", "actor": fighter.unit.id, "x": murk.at.x, "y": murk.at.y, "size": murk.size, "rounds": spell.murk_rounds})
			if spell.mimic:
				_take_shape(strike, fighter, spell)
			if spell.calls_max > 0:
				_call(strike, fighter, spell)
		return true
	return false


## Whether a ready spell of [param fighter]'s could reach an enemy now (so it holds its place to cast).
static func _could_cast(fighter: Fighter, crowd: BattleCrowd, now: int) -> bool:
	for spell: SpellDef in fighter.slotted:
		if spell.target != SpellDef.ENEMY:
			continue
		var timer: SpellTimer = fighter.timer(spell.id)
		var rest_until: int = timer.rest_until
		if timer.window_end >= 0 and now > timer.window_end:
			rest_until = timer.window_end + spell.rest + 1
		if now >= timer.ready and now >= rest_until and crowd.any_within(fighter, spell.reach):
			return true
	return false


## Who [param spell] is aimed at, or null when it is not worth casting. Enemy spells: the nearest enemy in
## range, or for area spells the one whose area holds the most enemies against friends (each friend counting
## double); spells that only cause effects look for enemies without them. Ally spells: another friend in range
## where they help most (healing the wounded, effects on those without them, more for friends in melee).
static func _spell_target(strike: Strike, fighter: Fighter, spell: SpellDef) -> Fighter:
	var best: Fighter = null
	var best_score: float = 0.0
	if spell.target == SpellDef.ENEMY:
		if strike.crowd.out_of_reach(fighter, spell.reach):
			return null
		var first_effect: String = spell.strike.effects[0].effect if not spell.strike.effects.is_empty() else ""
		for other: Fighter in strike.crowd.side_fighting[1 - fighter.side]:
			if other.dead or other.routed or other.spared > 0 or gap(fighter, other) > spell.reach:
				continue
			var score: float = 0.0
			var struck_all: Array[Fighter] = [other]
			if spell.strike.area != WeaponDef.SINGLE:
				struck_all = _in_area(strike, fighter, other, spell.strike)
			for struck: Fighter in struck_all:
				var worth: float = 1.0
				if not spell.deals_damage() and (struck.statuses.has(first_effect) or BattleEffects.immune(struck, first_effect)):
					worth = 0.0
				score += worth if struck.side != fighter.side else -2.0
			# Nearer targets first among equals.
			score -= gap(fighter, other) * 0.01
			if score > best_score:
				best_score = score
				best = other
		return best if best_score >= 0.5 else null
	if spell.murk_size > 0:
		return _worst_shot_at(strike, fighter, spell)
	# How much it would help each friend: areas around friends near each other hold the same ones.
	var help: Dictionary[Fighter, float] = {}
	for other: Fighter in strike.crowd.side_fighting[fighter.side]:
		if other.dead or other.routed:
			continue
		# Self spells are for the caster alone; ally spells are aimed at another friend (a burst may still
		# reach the caster).
		if (spell.target == SpellDef.SELF) != (other == fighter):
			continue
		if gap(fighter, other) > spell.reach and other != fighter:
			continue
		var score: float = 1.0 if not spell.hatch_unit.is_empty() and fighter.hp * 100 <= spell.hatch_below * fighter.def.hp else 0.0
		if spell.mimic and _shape(strike, fighter, spell) != null:
			score = 1.0
		if spell.calls_max > 0 and strike.round_number >= spell.calls_from and not _who_hears(strike, fighter).is_empty():
			score = 1.0
		for friend: Fighter in _spell_friends(strike, other, spell):
			if not help.has(friend):
				help[friend] = _help(strike, friend, spell)
			score += help[friend]
		if score > best_score:
			best_score = score
			best = other
	return best if best_score >= 1.0 else null


## The friend around whom the cloud of [param spell] hides most who do not shoot themselves and stand in no other cloud; null when hardly anybody would be
## hidden, or no enemy shoots.
static func _worst_shot_at(strike: Strike, fighter: Fighter, spell: SpellDef) -> Fighter:
	var best: Fighter = null
	var most: int = 1
	var shooters: Array = strike.crowd.side_fighting[1 - fighter.side].filter(func(enemy: Fighter) -> bool: return enemy.active() and enemy.usable_ranged() != null)
	if shooters.is_empty():
		return null
	for other: Fighter in strike.crowd.side_fighting[fighter.side]:
		if not other.active() or gap(fighter, other) > spell.reach:
			continue
		var hidden: int = 0
		for friend: Fighter in [other] + strike.crowd.friends_within(other, spell.murk_size):
			var stands: Vector2 = Vector2(friend.cell)
			if friend.usable_ranged() != null:
				hidden -= 1
			elif not strike.murks.any(func(murk: Murk) -> bool: return murk.at.distance_to(stands) <= murk.size + MURK_AHEAD):
				hidden += 1
		if hidden > most and shooters.any(func(enemy: Fighter) -> bool: return gap(enemy, other) <= enemy.usable_ranged().reach + MURK_AHEAD):
			most = hidden
			best = other
	return best


## Everyone [param spell] strikes when aimed at [param aim] hears the Void: points of madness, which count after the battle. An enemy whose mind is lost
## by it becomes a Deep One at once, when [param fighter]'s army commands the corrupted, and fights for it. (Giants change only when the month ends.)
static func _madden(strike: Strike, fighter: Fighter, aim: Fighter, spell: SpellDef) -> void:
	var struck: Array[Fighter] = [aim]
	if spell.strike.area != WeaponDef.SINGLE:
		struck = _in_area(strike, fighter, aim, spell.strike)
	for other: Fighter in struck:
		if other.on_field() and not other.hatched and not Madness.immune(other.def):
			var points: int = (strike.report.madness[other.unit.id] if strike.report.madness.has(other.unit.id) else 0) + spell.madness
			strike.report.madness[other.unit.id] = points
			if fighter.commanded and other.side != fighter.side and other.active() and other.size <= 2 and Madness.is_lost(other.unit.madness + points):
				_turn_deep(strike, fighter, other)


## The mind of [param other] is lost: it is a Deep One now, and fights for the army of [param fighter] from now on.
static func _turn_deep(strike: Strike, fighter: Fighter, other: Fighter) -> void:
	var def: UnitDef = strike.content.get_unit(Madness.deep_one_of(strike.content, strike.content.get_unit(other.unit.def_id)))
	other.become(def, strike.in_water)
	_win_over(strike, fighter, other, 0)
	strike.report.turned[other.unit.id] = def.id
	strike.report.actions.append({"round": strike.round_number, "kind": "turn", "actor": fighter.unit.id, "unit": other.unit.id, "army": fighter.army_id, "def": def.id,
		"hp": other.hp, "max_hp": def.hp})
	_forget_friends(strike)


## How much [param spell] would help [param friend]: hit points it would heal, and 2 for each effect it lacks
## (3 when it is fighting in melee).
static func _help(strike: Strike, friend: Fighter, spell: SpellDef) -> float:
	var score: float = 0.0
	if spell.heal_max > 0 and not friend.def.has_rule(TraitDef.UNHEALABLE):
		var missing: int = friend.def.hp - friend.hp
		if missing >= spell.heal_min:
			score += mini(missing, spell.heal_max)
	var fighting: bool = strike.crowd.touched(friend)
	for on_hit: WeaponDef.OnHit in spell.strike.effects:
		if not friend.statuses.has(on_hit.effect):
			score += 3.0 if fighting else 2.0
	return score


## The friends an ally or self spell aimed at [param center] touches: it alone, or everyone on its side
## within the burst.
static func _spell_friends(strike: Strike, center: Fighter, spell: SpellDef) -> Array[Fighter]:
	var friends: Array[Fighter] = [center]
	if spell.strike.area == WeaponDef.BURST:
		friends.append_array(strike.crowd.friends_within(center, maxi(spell.strike.area_size, 1)))
	return friends


## Heals [param friend] and puts the spell's effects on it.
static func _bless(strike: Strike, fighter: Fighter, friend: Fighter, spell: SpellDef) -> void:
	if spell.heal_max > 0 and friend.hp < friend.def.hp and not friend.def.has_rule(TraitDef.UNHEALABLE):
		var amount: int = mini(strike.rng.range_int(spell.heal_min, spell.heal_max), friend.def.hp - friend.hp)
		friend.hp += amount
		friend.unit.hp = friend.hp
		strike.report.actions.append({"round": strike.round_number, "kind": "heal", "actor": fighter.unit.id,
			"unit": friend.unit.id, "amount": amount, "spell": spell.name})
	for on_hit: WeaponDef.OnHit in spell.strike.effects:
		if strike.rng.range_int(1, 100) <= on_hit.chance:
			_affect(strike, friend, on_hit.effect, on_hit.power, on_hit.rounds, fighter.unit.id)


## The young [param spell] hatches: they take the free squares nearest to [param fighter], those toward the enemy first, and fight for
## its army from the next round on. Where there is no room, fewer hatch.
static func _hatch(strike: Strike, fighter: Fighter, spell: SpellDef) -> void:
	var def: UnitDef = strike.content.get_unit(spell.hatch_unit) if not spell.hatch_unit.is_empty() else null
	if def == null:
		return
	var ahead: int = 1 if fighter.side == ATTACKER else -1
	for _number: int in strike.rng.range_int(spell.hatch_min, spell.hatch_max):
		var young: Fighter = Fighter.of(UnitState.create(HATCHED + strike.fighters.size(), def), def, fighter.army_id,
			fighter.side, strike.in_water)
		young.hatched = true
		young.focus = fighter.focus
		var best: Vector2i = Vector2i(-1, -1)
		var best_way: int = BattleCrowd.FAR_OFF
		for y: int in range(fighter.cell.y - young.size - 1, fighter.cell.y + fighter.size + 2):
			for x: int in range(fighter.cell.x - young.size - 1, fighter.cell.x + fighter.size + 2):
				var anchor: Vector2i = Vector2i(x, y)
				if not strike.field.in_bounds(anchor):
					continue
				# Twice the way from the middle, less for squares before her.
				var way: int = absi(2 * x + young.size - 2 * fighter.cell.x - fighter.size) + absi(2 * y + young.size - 2 * fighter.cell.y - fighter.size) \
					- ahead * signi(2 * x + young.size - 2 * fighter.cell.x - fighter.size) * 4
				young.cell = anchor
				if way < best_way and _fits_new(young, strike.field, strike.crowd):
					best_way = way
					best = anchor
		if best.x < 0:
			return
		young.cell = best
		strike.crowd.join(young)
		if strike.start_counts.has(young.army_id):
			strike.start_counts[young.army_id] += 1
		var shown: Dictionary = _shown(strike.content, young)
		strike.report.actions.append({"round": strike.round_number, "kind": "hatch", "actor": fighter.unit.id, "unit": shown})


## The enemies of [param fighter] who may know the Herald: ancient Deep Ones who still fight, but none of their leaders.
static func _who_hears(strike: Strike, fighter: Fighter) -> Array[Fighter]:
	var found: Array[Fighter] = []
	if strike.ancients.is_empty():
		return found
	for other: Fighter in strike.crowd.side_fighting[1 - fighter.side]:
		if other.active() and strike.ancients.has(other.army_id) and not other.def.commander and not other.hatched:
			found.append(other)
	return found


## Some of those who hear [param spell] know [param fighter], and fight for his army from now on.
static func _call(strike: Strike, fighter: Fighter, spell: SpellDef) -> void:
	var able: Array[Fighter] = _who_hears(strike, fighter)
	# Those nearest to him know him first.
	able.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		return gap(fighter, a) < gap(fighter, b) or (gap(fighter, a) == gap(fighter, b) and a.order < b.order))
	var some: int = maxi(roundi(able.size() * strike.rng.range_int(spell.calls_min, spell.calls_max) / 100.0), 1)
	for other: Fighter in able.slice(0, some):
		_win_over(strike, fighter, other, spell.calls_spared)
		strike.report.actions.append({"round": strike.round_number, "kind": "join", "actor": fighter.unit.id, "unit": other.unit.id, "army": fighter.army_id})
	_forget_friends(strike)


## [param other] changes sides: it belongs to the army of [param fighter] now. Nobody strikes at it for [param spared] rounds.
static func _win_over(strike: Strike, fighter: Fighter, other: Fighter, spared: int) -> void:
	other.spared = strike.round_number + spared if spared > 0 else 0
	strike.crowd.change_sides(other)
	for army_id: int in [other.army_id, fighter.army_id]:
		if strike.start_counts.has(army_id):
			strike.start_counts[army_id] += 1 if army_id == fighter.army_id else -1
	other.army_id = fighter.army_id
	other.focus = fighter.focus
	other.holding = false
	other.waits = false
	strike.report.joined[other.unit.id] = fighter.army_id


## Nobody goes on after somebody who is a friend now.
static func _forget_friends(strike: Strike) -> void:
	for other: Fighter in strike.fighters:
		if other.seen != null and other.seen.side == other.side:
			other.seen = null
		if other.struck_by != null and other.struck_by.side == other.side:
			other.struck_by = null
	strike.crowd.look()


## Whose shape [param fighter] takes with [param spell]: the strongest enemy it can see near that is no larger; null for none.
static func _shape(strike: Strike, fighter: Fighter, spell: SpellDef) -> Fighter:
	var best: Fighter = null
	for other: Fighter in strike.crowd.side_fighting[1 - fighter.side]:
		if other.dead or other.routed or other.size > fighter.size or gap(fighter, other) > spell.reach:
			continue
		if best == null or other.def.power() > best.def.power():
			best = other
	return best


## [param fighter] looks and fights like the enemy it found from now on; its size, its hit points and its other spells stay its own.
static func _take_shape(strike: Strike, fighter: Fighter, spell: SpellDef) -> void:
	var other: Fighter = _shape(strike, fighter, spell)
	if other == null:
		return
	fighter.def = other.def.shape_for(fighter.def)
	fighter.slotted = fighter.slotted.filter(func(known: SpellDef) -> bool: return known != spell)
	fighter.shots.clear()
	fighter.charger = false
	for index: int in fighter.def.weapons.size():
		var weapon: WeaponDef = fighter.def.weapons[index]
		if weapon.ranged and weapon.ammo > 0:
			fighter.shots[index] = weapon.ammo
		fighter.charger = fighter.charger or (not weapon.ranged and weapon.charge > 0)
	strike.report.actions.append({"round": strike.round_number, "kind": "mimic", "unit": fighter.unit.id, "def": other.def.id})


## Whether [param fighter], not on the field yet, has room on its [member Fighter.cell].
static func _fits_new(fighter: Fighter, field: Battlefield, crowd: BattleCrowd) -> bool:
	for cell: Vector2i in fighter.cells():
		if not field.in_bounds(cell) or field.obstacle_at(cell) != null or crowd.unit_on(cell) != null:
			return false
	return field.decks == null or fighter.crosses or not field.decks.wet_at(fighter.cell, fighter.size)


## [param fighter] as the report shows it ([member Report.units]).
static func _shown(content: ContentDB, fighter: Fighter) -> Dictionary:
	var shown: Dictionary = {"uid": fighter.unit.id, "def": fighter.unit.def_id, "side": fighter.side,
		"army": fighter.army_id, "rank": fighter.def.rank, "hp": fighter.hp, "max_hp": fighter.def.hp,
		"x": fighter.cell.x, "y": fighter.cell.y, "size": fighter.size}
	if not fighter.def.traits.is_empty():
		shown["traits"] = Array(fighter.def.traits)
	var level: int = Experience.level_of(content, fighter.unit)
	if level > 0:
		shown["level"] = level
	return shown


## Everything one attack needs to know about the battle.
class Strike:
	var content: ContentDB
	var field: Battlefield
	var fighters: Array[Fighter] = []
	var crowd: BattleCrowd
	var rng: GameRng
	var round_number: int = 0
	## Beneath the sea ([member TerrainDef.underwater]).
	var in_water: bool = false
	## Everyone who shields the friends behind it ([constant TraitDef.BULWARK]).
	var bulwarks: Array[Fighter] = []
	## How many units each army began with, by its id, and what hatched since (for morale).
	var start_counts: Dictionary[int, int] = {}
	## The armies of ancient Deep Ones ([member Setting.ancients]).
	var ancients: Dictionary[int, bool] = {}
	## The dark clouds on the field, the oldest first.
	var murks: Array[Murk] = []
	## The side caught in an ambush, which does nothing this round; -1 for none.
	var surprised: int = -1
	var report: Report


## Strikes with every melee weapon that reaches an enemy. Returns whether the fighter fought in melee.
static func _melee(strike: Strike, fighter: Fighter) -> bool:
	var fought: bool = false
	for weapon: WeaponDef in fighter.def.melee_weapons():
		for _blow: int in weapon.attacks:
			var targets: Array[Fighter] = strike.crowd.beside(fighter)
			var reach: int = _reach_of(strike.field, fighter, weapon.reach)
			if targets.is_empty() and reach > 1:
				targets = struck_over(strike.field, strike.crowd, fighter, reach)
			if targets.is_empty():
				break
			fought = true
			if weapon.cleave:
				for index: int in targets.size():
					_attack(strike, fighter, targets[index], weapon, index)
			else:
				_attack(strike, fighter, _pick(strike, fighter, targets, true), weapon)
	return fought


## Whom [param fighter] strikes of [param targets]: the one that struck at it last round, else one of the kind
## its army prefers, else (in [param melee]) a commander, else any of them.
static func _pick(strike: Strike, fighter: Fighter, targets: Array[Fighter], melee: bool) -> Fighter:
	if _struck_back(strike, fighter) and targets.has(fighter.struck_by):
		return fighter.struck_by
	var pool: Array[Fighter] = targets
	var preferred: Array[Fighter] = []
	if not fighter.focus.is_empty():
		preferred = targets.filter(func(other: Fighter) -> bool: return other.def.rank == fighter.focus)
	if preferred.is_empty() and melee:
		preferred = targets.filter(func(other: Fighter) -> bool: return other.def.command_rank > 0)
	if not preferred.is_empty():
		pool = preferred
	return pool[strike.rng.range_int(0, pool.size() - 1)]


## Whom [param fighter] shoots ([param nearest]: the nearest enemies in [param reach]): the one that struck at
## it last round if in reach, else one of the kind its army prefers in reach, else one of the nearest.
static func _shot_at(strike: Strike, fighter: Fighter, nearest: Array[Fighter], reach: int) -> Fighter:
	if _struck_back(strike, fighter) and gap(fighter, fighter.struck_by) <= reach:
		return fighter.struck_by
	if not fighter.focus.is_empty():
		var preferred: Array[Fighter] = strike.crowd.enemies_within(fighter, reach, fighter.focus)
		if not preferred.is_empty():
			return preferred[strike.rng.range_int(0, preferred.size() - 1)]
	return nearest[strike.rng.range_int(0, nearest.size() - 1)]


## Whether the enemy that last struck at [param fighter] did so last round or this one and still fights.
static func _struck_back(strike: Strike, fighter: Fighter) -> bool:
	return fighter.struck_by != null and fighter.struck_round >= strike.round_number - 1 and fighter.struck_by.active()


## One attack with [param weapon] on [param target]: everyone in its area for area weapons, each rolled apart.
## [param penalty] is taken off the damage (cleave).
static func _attack(strike: Strike, fighter: Fighter, target: Fighter, weapon: WeaponDef, penalty: int = 0) -> void:
	if weapon.area == WeaponDef.SINGLE:
		_strike(strike, fighter, target, weapon, penalty, false)
		return
	for struck: Fighter in _in_area(strike, fighter, target, weapon):
		_strike(strike, fighter, struck, weapon, penalty, struck != target)


## Rolls to hit [param target], then deals the damage.
static func _strike(strike: Strike, fighter: Fighter, target: Fighter, weapon: WeaponDef, penalty: int, area_hit: bool) -> void:
	if not target.on_field() or fighter.dead:
		return
	if target.side != fighter.side:
		target.struck_by = fighter
		target.struck_round = strike.round_number
	# Spells never miss.
	var hit: bool = weapon.magic
	if not hit:
		var chance: float = hit_chance(BattleEffects.attack_of(fighter), BattleEffects.defense_of(target)) + BattleEffects.hit_bonus(target)
		if fighter.statuses.has(BattleEffects.BLINDED):
			chance -= BattleEffects.BLIND_MISS
		if weapon.ranged:
			chance += _shot_bonus(strike, fighter, target)
			if not strike.bulwarks.is_empty():
				chance -= _shielded(strike, fighter, target)
			if not strike.murks.is_empty():
				var from: Vector2 = Vector2(fighter.cell) + Vector2.ONE * (fighter.size - 1) * 0.5
				var to: Vector2 = Vector2(target.cell) + Vector2.ONE * (target.size - 1) * 0.5
				if strike.murks.any(func(murk: Murk) -> bool: return murk.between(from, to)):
					chance *= MURK_HITS
		hit = strike.rng.unit_float() < clampf(chance, 0.05, 0.98)
	if not hit:
		strike.report.actions.append({"round": strike.round_number, "kind": "strike", "actor": fighter.unit.id,
			"target": target.unit.id, "weapon": weapon.name, "type": weapon.damage_type, "ranged": weapon.ranged, "hit": false,
			"damage": 0, "killed": false, "area": area_hit}.merged(_pictures(weapon, area_hit)))
		return
	var rolled: Array[int] = roll_damage(weapon, strike.content.explode_chance, strike.rng)
	var damage: int = rolled[0]
	if weapon.ranged and not weapon.magic and gap(fighter, target) * 2 > weapon.reach:
		damage = floori(damage / 2.0)
	if not weapon.ranged:
		damage += BattleEffects.strength_of(fighter)
		if fighter.moved and not fighter.engaged:
			damage += weapon.charge
	if fighter.vigor != 100:
		# Hungry or very well fed: the parts of a point count as the chance of one more.
		var parts: int = damage * fighter.vigor
		damage = floori(parts / 100.0) + (1 if strike.rng.range_int(0, 99) < parts % 100 else 0)
	if strike.in_water:
		damage = _in_water(strike, fighter, weapon, damage)
	_deal(strike, fighter, target, weapon, damage - penalty, {"crit": rolled[1] == 1, "area": area_hit, "spell": weapon.magic}.merged(_pictures(weapon, area_hit)))


## What flies and bursts in the replay when [param weapon] strikes the one it is aimed at (nothing for the others in its area).
static func _pictures(weapon: WeaponDef, area_hit: bool) -> Dictionary:
	var shown: Dictionary = {}
	if not area_hit and not weapon.shot.is_empty():
		shown["shot"] = weapon.shot
	if not area_hit and not weapon.splash.is_empty():
		shown["splash"] = weapon.splash
	return shown


## What is left of [param damage] beneath the sea: bows, slings and the like hardly do anything ([member ContentDB.sea_shots]), harpoons
## ([member WeaponDef.works_in_water]) and spells all of it. Who is adapted to the water shoots there as well as above, and now and then
## does more.
static func _in_water(strike: Strike, fighter: Fighter, weapon: WeaponDef, damage: int) -> int:
	if weapon.magic or damage <= 0:
		return damage
	if fighter.def.has_rule(TraitDef.AQUATIC_ADAPTED):
		if strike.rng.range_int(1, 100) > strike.content.adapted_chance:
			return damage
		return damage + clampi(ceili(damage * strike.content.adapted_more / 100.0), 0, strike.content.adapted_most)
	if not weapon.ranged or weapon.works_in_water or not DamageTypes.PHYSICAL.has(weapon.damage_type):
		return damage
	# The parts of a point count as the chance of one more.
	var parts: int = damage * strike.content.sea_shots
	return floori(parts / 100.0) + (1 if strike.rng.range_int(0, 99) < parts % 100 else 0)


## What walls and cover add to the chance that [param fighter] shoots [param target].
static func _shot_bonus(strike: Strike, fighter: Fighter, target: Fighter) -> float:
	var field: Battlefield = strike.field
	if field.tower.has_area():
		if field.inside(target.cell) and field.inside(fighter.cell):
			return 0.0
		var up: int = field.above(target.cell, fighter.cell)
		if up > 0:
			return -up / 100.0 if not fighter.flies else 0.0
		if field.above(fighter.cell, target.cell) > 0:
			# Over their own walls.
			var behind: bool = target.size == 1 and not field.tower.grow(2).has_point(target.cell) and field.has_cover(target.cell, fighter.cell)
			return (strike.content.shoot_down if not target.flies else 0.0) - (strike.content.cover_penalty if behind else 0.0)
	# Whoever flies shoots from above, also at a wall.
	if on_wall(field, target) and fighter.cell.x < field.wall_x and not fighter.flies:
		return -field.height_at(target.cell) / 100.0
	if on_wall(field, fighter) and target.cell.x < field.wall_x and not target.flies:
		# Over the wall: only what stands before it still covers them.
		var hidden: bool = target.size == 1 and target.cell.x + 1 != field.wall_x and field.has_cover(target.cell, fighter.cell)
		return strike.content.shoot_down - (strike.content.cover_penalty if hidden else 0.0)
	# Large beings are too big to hide behind cover.
	return -strike.content.cover_penalty if target.size == 1 and field.has_cover(target.cell, fighter.cell) else 0.0


## How much harder [param target] is to shoot for [param fighter] behind a friend with great shields: one no smaller than it, at most one
## square from it, on the side the shot comes from.
static func _shielded(strike: Strike, fighter: Fighter, target: Fighter) -> float:
	var middle: Vector2 = Vector2(target.cell) + Vector2.ONE * target.size * 0.5
	var toward: Vector2 = (Vector2(fighter.cell) + Vector2.ONE * fighter.size * 0.5 - middle).normalized()
	var best: int = 0
	for shield: Fighter in strike.bulwarks:
		if shield.side != target.side or shield == target or not shield.active() or shield.size < target.size or gap(shield, target) > 2:
			continue
		var there: Vector2 = Vector2(shield.cell) + Vector2.ONE * shield.size * 0.5 - middle
		if there.normalized().dot(toward) >= 0.7:
			best = maxi(best, shield.def.rule(TraitDef.BULWARK))
	return best / 100.0


## Whether [param fighter] stands on the wall: a defender of one square with a ranged weapon right behind a piece that stands.
static func on_wall(field: Battlefield, fighter: Fighter) -> bool:
	return fighter.side == DEFENDER and fighter.size == 1 and fighter.def.shoots() and field.height_at(fighter.cell) > 0


## Deals [param raw] damage of [param weapon] to [param target]: its armour (by the weapon's armour mode), its
## weakness and its resistance count; then drain, the weapon's effects and sweep. Logs a strike.
static func _deal(strike: Strike, fighter: Fighter, target: Fighter, weapon: WeaponDef, raw: int, extra: Dictionary) -> void:
	# Physical blows pass through the ethereal three times in four.
	if target.def.has_rule(TraitDef.ETHEREAL) and DamageTypes.PHYSICAL.has(weapon.damage_type) \
			and strike.rng.range_int(1, 4) > 1:
		var through: Dictionary = {"round": strike.round_number, "kind": "strike", "actor": fighter.unit.id,
			"target": target.unit.id, "weapon": weapon.name, "type": weapon.damage_type, "ranged": weapon.ranged,
			"hit": true, "damage": 0, "killed": false, "through": true}
		through.merge(extra)
		strike.report.actions.append(through)
		return
	var armor: int = BattleEffects.armor_of(target)
	if weapon.armor_mode == WeaponDef.PIERCING:
		armor = floori(armor / 2.0)
	elif weapon.armor_mode == WeaponDef.NEGATING:
		armor = 0
	var damage: int = maxi(raw - strike.rng.range_int(0, armor), 0)
	if damage > 0:
		damage += BattleEffects.damage_taken_bonus(target)
	damage = DamageTypes.resisted(damage, target.resist(weapon.damage_type))
	if not weapon.magic and fighter.def.has_rule(TraitDef.BURNING_BLOWS):
		damage += DamageTypes.resisted(fighter.def.rule(TraitDef.BURNING_BLOWS), target.resist(DamageTypes.FIRE))
	var before: int = target.hp
	_hurt(strike, target, damage)
	if target.side != fighter.side:
		fighter.harm += before - maxi(target.hp, 0)
		if target.dead:
			fighter.kills += 1
	if damage > 0 and not target.dead and (damage * 100 >= strike.content.wound_threshold * target.def.hp \
			or DictRead.get_bool(extra, "crit")):
		target.heavy_blows.append(weapon.damage_type)
	var action: Dictionary = {"round": strike.round_number, "kind": "strike", "actor": fighter.unit.id, "target": target.unit.id,
		"weapon": weapon.name, "type": weapon.damage_type, "ranged": weapon.ranged, "hit": true, "damage": damage,
		"killed": target.dead}
	action.merge(extra)
	if weapon.drain and damage > 0 and fighter.on_field() and not fighter.def.has_rule(TraitDef.UNHEALABLE):
		var healed: int = mini(damage, fighter.def.hp - fighter.hp)
		if healed > 0:
			fighter.hp += healed
			fighter.unit.hp = fighter.hp
			action["drained"] = healed
	strike.report.actions.append(action)
	if damage > 0 and BattleEffects.hurt(target) and not target.dead:
		strike.report.actions.append({"round": strike.round_number, "kind": "recover", "unit": target.unit.id,
			"effect": BattleEffects.ASLEEP})
	# Physical blows must get through to do more; other damage types work on any hit.
	if not target.dead and (damage > 0 or not DamageTypes.PHYSICAL.has(weapon.damage_type)):
		for on_hit: WeaponDef.OnHit in weapon.effects:
			if strike.rng.range_int(1, 100) <= on_hit.chance:
				_affect(strike, target, on_hit.effect, on_hit.power, on_hit.rounds, fighter.unit.id)
	if strike.field != null and strike.field.decks != null and not weapon.magic and (weapon.siege > 0 or fighter.size >= GIANT):
		strike.field.decks.strain(strike, target.cell, fighter.side, raw + weapon.siege)
	if weapon.throws > 0 and strike.field != null and target.on_field():
		_throw(strike, target, weapon.throws)
	if weapon.sweep and target.dead and damage > before and not DictRead.get_bool(extra, "sweep"):
		var next: Array[Fighter] = strike.crowd.beside(fighter)
		if not next.is_empty():
			_deal(strike, fighter, next[strike.rng.range_int(0, next.size() - 1)], weapon, damage - before, {"sweep": true})
	if damage > 0 and target.def.has_rule(TraitDef.THORNS) and fighter != target and not fighter.dead \
			and strike.rng.range_int(1, 100) <= target.def.rule(TraitDef.THORNS):
		_give_back(strike, target, fighter, damage)


## [param target] is thrown in any direction, up to [param squares] squares and at least half as far; one less for each square a larger being is
## wider. It comes down where there is room on the way; into water, it is in it ([Decks]).
static func _throw(strike: Strike, target: Fighter, squares: int) -> void:
	var far: int = strike.rng.range_int(ceili(squares / 2.0), squares) - (target.size - 1)
	var step: Vector2i = Battlefield.NEIGHBOURS[strike.rng.range_int(0, Battlefield.NEIGHBOURS.size() - 1)]
	var landing: Vector2i = target.cell
	for index: int in range(1, far + 1):
		var next: Vector2i = target.cell + step * index
		if target.cells_at(next).any(func(cell: Vector2i) -> bool: return not strike.field.in_bounds(cell) or strike.field.obstacle_at(cell) != null):
			break
		if strike.crowd.free_for(target, next):
			landing = next
	if landing == target.cell:
		return
	strike.crowd.place(target, landing)
	strike.report.actions.append({"round": strike.round_number, "kind": "throw", "unit": target.unit.id, "x": landing.x, "y": landing.y})
	if strike.field.decks != null:
		if target.overboard > 0 and not strike.field.decks.wet_at(landing, target.size):
			target.overboard = 0
		elif strike.field.decks.wet_at(landing, target.size):
			Decks.drop(strike, target)


## The shell of [param target] throws a part of the [param damage] it took back at [param fighter], armour or not ([constant TraitDef.THORNS]).
static func _give_back(strike: Strike, target: Fighter, fighter: Fighter, damage: int) -> void:
	var back: int = mini(ceili(damage * strike.content.thorns_share / 100.0), strike.content.thorns_most)
	if back <= 0:
		return
	var before: int = fighter.hp
	_hurt(strike, fighter, back)
	if fighter.side != target.side:
		target.harm += before - maxi(fighter.hp, 0)
		if fighter.dead:
			target.kills += 1
	strike.report.actions.append({"round": strike.round_number, "kind": "thorns", "actor": target.unit.id, "unit": fighter.unit.id,
		"damage": back, "killed": fighter.dead})


## Takes [param damage] off [param target]; the immortal keep 1 hit point. Takes the dead off the field.
static func _hurt(strike: Strike, target: Fighter, damage: int) -> void:
	target.hp -= damage
	if target.def.immortal:
		target.hp = maxi(target.hp, 1)
	target.unit.hp = maxi(target.hp, 0)
	if target.hp <= 0:
		strike.crowd.fall(target)


## Puts a lasting effect on [param target] and logs what happened.
static func _affect(strike: Strike, target: Fighter, kind: String, power: int, rounds: int, source: int) -> void:
	var outcome: String = BattleEffects.apply(target, kind, power, rounds, source, strike.rng)
	var base: Dictionary = {"round": strike.round_number, "unit": target.unit.id, "effect": kind}
	match outcome:
		"applied":
			var status: BattleEffects.Status = target.statuses[kind]
			base.merge({"kind": "effect", "actor": source, "rounds": status.rounds})
			strike.report.actions.append(base)
		"resisted":
			base["kind"] = "resist"
			strike.report.actions.append(base)
		"routed":
			strike.crowd.rout(target)
			strike.report.actions.append({"round": strike.round_number, "kind": "rout", "unit": target.unit.id})


## Rolls [param weapon]'s damage: [damage, 1 when the roll exploded else 0]. A roll at the maximum explodes with
## [param explode_chance] percent: another roll is added, less 1, and may explode again.
static func roll_damage(weapon: WeaponDef, explode_chance: float, rng: GameRng) -> Array[int]:
	var roll: int = rng.range_int(weapon.damage_min, weapon.damage_max)
	var total: int = roll
	var exploded: int = 0
	while roll == weapon.damage_max and weapon.damage_max > weapon.damage_min and rng.unit_float() * 100.0 < explode_chance:
		roll = rng.range_int(weapon.damage_min, weapon.damage_max)
		total += maxi(roll - 1, 0)
		exploded = 1
	return [total, exploded]


## Everyone [param weapon]'s area covers when aimed at [param target], friend or foe (never the wielder), the
## target first.
static func _in_area(strike: Strike, fighter: Fighter, target: Fighter, weapon: WeaponDef) -> Array[Fighter]:
	var struck: Array[Fighter] = [target]
	var cells: Array[Vector2i] = []
	var size: int = maxi(weapon.area_size, 1)
	var origin: Vector2 = Vector2(fighter.cell) + Vector2.ONE * (fighter.size - 1) * 0.5
	var aim: Vector2 = Vector2(target.cell) + Vector2.ONE * (target.size - 1) * 0.5
	var heading: Vector2 = (aim - origin).normalized()
	match weapon.area:
		WeaponDef.BURST:
			for cell: Vector2i in target.cells():
				for dy: int in range(-size, size + 1):
					for dx: int in range(-size, size + 1):
						cells.append(cell + Vector2i(dx, dy))
		WeaponDef.LINE:
			var reach: int = gap(fighter, target) + size
			for step: int in range(1, reach + 1):
				var spot: Vector2 = origin + heading * step
				cells.append(Vector2i(roundi(spot.x), roundi(spot.y)))
		WeaponDef.CONE:
			var low: Vector2i = fighter.cell - Vector2i(size, size)
			for dy: int in range(0, fighter.size + size * 2):
				for dx: int in range(0, fighter.size + size * 2):
					var cell: Vector2i = low + Vector2i(dx, dy)
					var toward: Vector2 = Vector2(cell) - origin
					if toward.length() > 0.0 and toward.normalized().dot(heading) >= 0.7:
						cells.append(cell)
	for cell: Vector2i in cells:
		var other: Fighter = strike.crowd.unit_on(cell)
		if other != null and other != fighter and not struck.has(other):
			struck.append(other)
	return struck


## How near an enemy who came through a belt must be for a waiting defender to go for him, in squares.
const MEET: int = 5


## Whether [param fighter] stands in something that stings it ([member Battlefield.belt]).
static func _stung(fighter: Fighter, field: Battlefield) -> bool:
	if field.belt.is_empty() or not field.stings_at(fighter.cell, fighter.size):
		return false
	for tag: String in field.belt_of.spares:
		if fighter.def.tags.has(tag):
			return false
	return true


## Whoever stands in the belt after everybody moved is stung.
static func _sting(strike: Strike) -> void:
	if strike.field.belt.is_empty():
		return
	var what: BattleObjectDef = strike.field.belt_of
	for fighter: Fighter in strike.fighters:
		if not fighter.on_field() or not _stung(fighter, strike.field):
			continue
		var harm: int = roundi(strike.rng.range_int(what.sting.x, what.sting.y) * (100 - fighter.resist(what.sting_type)) / 100.0)
		if harm <= 0:
			continue
		fighter.hp -= harm
		if fighter.def.immortal:
			fighter.hp = maxi(fighter.hp, 1)
		fighter.unit.hp = maxi(fighter.hp, 0)
		if fighter.hp <= 0:
			strike.crowd.fall(fighter)
		strike.report.actions.append({"round": strike.round_number, "kind": "tick", "unit": fighter.unit.id, "effect": BattleEffects.POISONED,
			"actor": 0, "damage": harm, "killed": fighter.dead})


## Those with a flame in them ([param burning], [constant TraitDef.FLARES]) flare up now and then and burn everybody beside them, friend or
## foe, whom fire can hurt.
static func _flare(strike: Strike, burning: Array[Fighter]) -> void:
	for fighter: Fighter in burning:
		if not fighter.on_field() or strike.rng.range_int(1, 100) > fighter.def.rule(TraitDef.FLARES):
			continue
		var near: Array[Fighter] = strike.fighters.filter(func(other: Fighter) -> bool: return other != fighter and other.on_field() and gap(fighter, other) <= 1)
		strike.report.actions.append({"round": strike.round_number, "kind": "flare", "unit": fighter.unit.id, "victims": near.size()})
		for victim: Fighter in near:
			var harm: int = DamageTypes.resisted(strike.rng.range_int(strike.content.flare_damage.x, strike.content.flare_damage.y), victim.resist(DamageTypes.FIRE))
			if harm <= 0:
				continue
			var before: int = victim.hp
			_hurt(strike, victim, harm)
			if victim.side != fighter.side:
				fighter.harm += before - maxi(victim.hp, 0)
				fighter.kills += 1 if victim.dead else 0
			strike.report.actions.append({"round": strike.round_number, "kind": "tick", "unit": victim.unit.id, "effect": BattleEffects.BURNING,
				"actor": fighter.unit.id, "damage": harm, "killed": victim.dead})


## Burning and poison hurt, at the start of a round.
static func _lasting_harm(fighters: Array[Fighter], crowd: BattleCrowd, round_number: int,
		report: Report) -> void:
	for fighter: Fighter in fighters:
		if fighter.statuses.is_empty() or not fighter.on_field():
			continue
		for hurt: Array in BattleEffects.round_damage(fighter):
			var kind: String = hurt[0]
			var damage: int = hurt[1]
			var status: BattleEffects.Status = fighter.statuses[kind]
			fighter.hp -= damage
			if fighter.def.immortal:
				fighter.hp = maxi(fighter.hp, 1)
			fighter.unit.hp = maxi(fighter.hp, 0)
			if fighter.hp <= 0:
				crowd.fall(fighter)
			report.actions.append({"round": round_number, "kind": "tick", "unit": fighter.unit.id, "effect": kind,
				"actor": status.source, "damage": damage, "killed": fighter.dead})
			if fighter.dead:
				break


## The units that regenerate ([param healing], [constant TraitDef.REGENERATE]) heal at the end of a round.
static func _regenerate(healing: Array[Fighter], round_number: int, report: Report) -> void:
	for fighter: Fighter in healing:
		if not fighter.on_field() or fighter.hp >= fighter.def.hp:
			continue
		var amount: int = mini(fighter.def.rule(TraitDef.REGENERATE), fighter.def.hp - fighter.hp)
		fighter.hp += amount
		fighter.unit.hp = fighter.hp
		report.actions.append({"round": round_number, "kind": "heal", "unit": fighter.unit.id, "amount": amount,
			"trait": TraitDef.REGENERATE})


## One of those with a shell ([param bearers]) who still fights may sound the alarm, while there is somebody left to sound it against.
static func _sound(strike: Strike, bearers: Array[Fighter]) -> void:
	if strike.crowd.fighting[ATTACKER] == 0 or strike.crowd.fighting[DEFENDER] == 0 or strike.rng.range_int(1, 100) > strike.content.alarm_chance:
		return
	var able: Array[Fighter] = bearers.filter(func(fighter: Fighter) -> bool: return fighter.active() and not fighter.routed)
	if able.is_empty():
		return
	strike.report.alarm = strike.round_number
	strike.report.actions.append({"round": strike.round_number, "kind": "alarm", "unit": able[strike.rng.range_int(0, able.size() - 1)].unit.id})


## Lasting effects count down at the end of a round.
static func _wear_off(fighters: Array[Fighter], rng: GameRng, round_number: int, report: Report) -> void:
	for fighter: Fighter in fighters:
		if fighter.statuses.is_empty() or not fighter.on_field():
			continue
		for kind: String in BattleEffects.wear_off(fighter, rng):
			report.actions.append({"round": round_number, "kind": "recover", "unit": fighter.unit.id, "effect": kind})


## Hits the obstacle in the unit's way. Obstacles never dodge; armour still softens the blow. Siege weapons
## hit harder.
static func _break(field: Battlefield, fighter: Fighter, rng: GameRng, round_number: int, report: Report) -> void:
	var obstacle: Battlefield.Obstacle = fighter.blocked_by
	if field.obstacle_at(obstacle.cell) != obstacle:
		return
	var weapon: WeaponDef = fighter.def.melee_weapon()
	var damage: int = rng.range_int(weapon.damage_min, weapon.damage_max) + BattleEffects.strength_of(fighter) + weapon.siege
	damage = maxi(damage - rng.range_int(0, obstacle.def.armor), 0)
	obstacle.hp -= damage
	var destroyed: bool = obstacle.hp <= 0
	if destroyed:
		field.obstacles.erase(obstacle.cell)
	report.actions.append({"round": round_number, "kind": "break", "actor": fighter.unit.id, "object": obstacle.id,
		"damage": damage, "destroyed": destroyed})


## The share of its units an army may lose before it starts to flee: [member ContentDB.rout_losses], later for
## each rank of its highest-ranked commander still fighting ([param own_rank]) and of its side's highest-ranked
## other commander ([param support_rank]), sooner once every commander it had is gone ([param leader_lost]).
static func break_point(content: ContentDB, own_rank: int, support_rank: int, leader_lost: bool) -> float:
	var share: float = content.rout_losses + content.morale_rank_step * own_rank + content.morale_support_step * support_rank
	if leader_lost:
		share -= content.morale_leader_lost
	return clampf(share, 0.05, 0.95)


## Morale, army by army (see the class notes): the units of each army past its break point roll to flee.
## What the sight of the [param horrors] still fighting takes from the morale of each side's enemies; [param before]: what it was. Returns the
## levels by the side that has to look at them.
static func _behold(horrors: Array[Fighter], fighters: Array[Fighter], before: Array[int]) -> Array[int]:
	var levels: Array[int] = [0, 0]
	for horror: Fighter in horrors:
		if horror.active() and horror.on_field():
			levels[1 - horror.side] = maxi(levels[1 - horror.side], horror.def.rule(TraitDef.HIDEOUS))
	if levels == before:
		return levels
	for fighter: Fighter in fighters:
		var level: int = levels[fighter.side]
		fighter.dread = 0 if fighter.def.rule(TraitDef.MENTAL_FORTITUDE) >= level or fighter.def.has_rule(TraitDef.UNSHAKEN) else level
	return levels


static func _check_morale(content: ContentDB, fighters: Array[Fighter], crowd: BattleCrowd, start_counts: Dictionary[int, int],
		led: Dictionary[int, bool], rng: GameRng, round_number: int, report: Report) -> void:
	var fighting: Dictionary[int, int] = {}
	var rank: Dictionary[int, int] = {}
	var side_of: Dictionary[int, int] = {}
	for side: int in 2:
		# An army's units follow each other in the list: count them up and note the sum when the next one begins.
		var army_id: int = 0
		var count: int = 0
		var best: int = 0
		for fighter: Fighter in crowd.side_standing[side]:
			if fighter.dead or fighter.routed:
				continue
			if fighter.army_id != army_id:
				_count_army(army_id, count, best, fighting, rank)
				army_id = fighter.army_id
				count = 0
				best = 0
			if count == 0:
				side_of[army_id] = side
			count += 1
			if fighter.def.command_rank > best:
				best = fighter.def.command_rank
		_count_army(army_id, count, best, fighting, rank)
	var breaking: Dictionary[int, bool] = {}
	for army_id: int in start_counts:
		var own: int = rank[army_id] if rank.has(army_id) else 0
		var support: int = 0
		for other_id: int in rank:
			if other_id != army_id and side_of.has(army_id) and side_of[other_id] == side_of[army_id]:
				support = maxi(support, rank[other_id])
		var lost: float = 1.0 - float(fighting[army_id] if fighting.has(army_id) else 0) / float(maxi(start_counts[army_id], 1))
		if lost >= break_point(content, own, support, led.has(army_id) and own == 0):
			breaking[army_id] = true
	if breaking.is_empty():
		return
	for side: int in 2:
		for fighter: Fighter in fighters:
			if fighter.side != side or not breaking.has(fighter.army_id) or not fighter.active() \
					or fighter.def.morale >= UnitDef.FEARLESS:
				continue
			if rng.range_int(1, 20) > fighter.morale() + 6:
				crowd.rout(fighter)
				report.actions.append({"round": round_number, "kind": "rout", "unit": fighter.unit.id})


## Adds [param count] fighting units and a commander of rank [param best] to an army's sums.
static func _count_army(army_id: int, count: int, best: int, fighting: Dictionary[int, int], rank: Dictionary[int, int]) -> void:
	if count == 0:
		return
	fighting[army_id] = (fighting[army_id] if fighting.has(army_id) else 0) + count
	rank[army_id] = maxi(rank[army_id] if rank.has(army_id) else 0, best)


## Steps between the nearest squares of two units, diagonal steps counting as one (1 = touching).
static func gap(a: Fighter, b: Fighter) -> int:
	var gap_x: int = maxi(maxi(b.cell.x - (a.cell.x + a.size - 1), a.cell.x - (b.cell.x + b.size - 1)), 0)
	var gap_y: int = maxi(maxi(b.cell.y - (a.cell.y + a.size - 1), a.cell.y - (b.cell.y + b.size - 1)), 0)
	return maxi(gap_x, gap_y)


## [param fighters] in a random order (with the game's generator, so it is repeatable).
static func _shuffled(fighters: Array, rng: GameRng) -> Array[Fighter]:
	var order: Array[Fighter] = []
	order.assign(fighters)
	rng.shuffle(order)
	return order


static func _typed_ranks(source: Dictionary) -> Dictionary[String, PackedInt32Array]:
	var typed: Dictionary[String, PackedInt32Array] = {}
	for key: Variant in source.keys():
		var ids: PackedInt32Array = source[key]
		typed[str(key)] = ids
	return typed


## A side's bands, top first, as the armies in each ([param armies] in their [method formation]), each band
## [Battlefield.Band] holding its armies' units by rank ([param ranks]: each army's units by rank).
static func _bands_of(content: ContentDB, armies: Array[ArmyState], ranks: Dictionary[int, Dictionary]) -> Array[Battlefield.Band]:
	var by_id: Dictionary[int, ArmyState] = {}
	var kinds: Dictionary[int, String] = {}
	var heads: Dictionary[int, bool] = {}
	for army: ArmyState in armies:
		by_id[army.id] = army
		for unit: UnitState in army.units:
			kinds[unit.id] = unit.def_id
			var def: UnitDef = content.get_unit(unit.def_id)
			if def != null and def.commander:
				heads[unit.id] = true
	var bands: Array[Battlefield.Band] = []
	for group: PackedInt32Array in formation(content, armies):
		var band: Battlefield.Band = Battlefield.Band.of({} as Dictionary[String, PackedInt32Array], clampi(by_id[group[0]].band_line, 0, 1))
		for army_id: int in group:
			if not ranks.has(army_id):
				continue
			var army_ranks: Dictionary[String, PackedInt32Array] = _typed_ranks(ranks[army_id])
			for rank: String in army_ranks:
				var ids: PackedInt32Array = band.ranks[rank] if band.ranks.has(rank) else PackedInt32Array()
				ids.append_array(army_ranks[rank])
				band.ranks[rank] = ids
		if not band.ranks.is_empty():
			band.shape = by_id[group[0]].shape
			band.heads = heads
			for rank: String in band.ranks:
				band.ranks[rank] = _by_kind(band.ranks[rank], kinds, heads)
			bands.append(band)
	return bands


## [param ids] with those of one kind next to each other ([param kinds]: unit id -> def id), the kinds and the units of each in
## the order they came in, commanders ([param heads]) last.
static func _by_kind(ids: PackedInt32Array, kinds: Dictionary[int, String], heads: Dictionary[int, bool]) -> PackedInt32Array:
	var groups: Dictionary[String, PackedInt32Array] = {}
	var last: PackedInt32Array = PackedInt32Array()
	for unit_id: int in ids:
		if heads.has(unit_id):
			last.append(unit_id)
			continue
		var group: PackedInt32Array = groups[kinds[unit_id]] if groups.has(kinds[unit_id]) else PackedInt32Array()
		group.append(unit_id)
		groups[kinds[unit_id]] = group
	var sorted: PackedInt32Array = PackedInt32Array()
	for kind: String in groups:
		sorted.append_array(groups[kind])
	sorted.append_array(last)
	return sorted


## How a side's [param armies] stand in battle: its bands top first, each as the ids of the armies in it. Each
## army has its own band, except merged armies ([member ArmyState.merged]), which share one in the place of the
## first of them (and its line). Armies with a set place ([member ArmyState.band_order]) stand in that order, the
## others after them; without set places, the army with the highest-ranked commander (then the biggest, then the
## oldest) stands in the middle and the others above and below it in turn. Armies without units are left out.
static func formation(content: ContentDB, armies: Array[ArmyState]) -> Array[PackedInt32Array]:
	var groups: Array[PackedInt32Array] = []
	# Per group: set place (none: after every set one), best command rank, units, first army id.
	var keys: Array[PackedInt32Array] = []
	var merged_at: int = -1
	var placed: bool = false
	for army: ArmyState in armies:
		if army.is_empty():
			continue
		var best: int = 0
		for unit: UnitState in army.units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def != null:
				best = maxi(best, def.command_rank)
		placed = placed or army.band_order >= 0
		if army.merged and merged_at >= 0:
			groups[merged_at].append(army.id)
			var key: PackedInt32Array = keys[merged_at]
			key[1] = maxi(key[1], best)
			key[2] += army.size()
			keys[merged_at] = key
			continue
		if army.merged:
			merged_at = groups.size()
		groups.append(PackedInt32Array([army.id]))
		keys.append(PackedInt32Array([army.band_order if army.band_order >= 0 else 1 << 20, best, army.size(), army.id]))
	var order: Array[int] = []
	for index: int in groups.size():
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool:
		var key_a: PackedInt32Array = keys[a]
		var key_b: PackedInt32Array = keys[b]
		if key_a[0] != key_b[0]:
			return key_a[0] < key_b[0]
		if key_a[1] != key_b[1]:
			return key_a[1] > key_b[1]
		if key_a[2] != key_b[2]:
			return key_a[2] > key_b[2]
		return key_a[3] < key_b[3])
	var arranged: Array[PackedInt32Array] = []
	for place: int in order.size():
		var group: PackedInt32Array = groups[order[place]]
		if placed:
			arranged.append(group)
		elif place % 2 == 1:
			arranged.push_front(group)
		else:
			arranged.append(group)
	return arranged


## Where the players placed their units ([member UnitState.spot]): the armies with the highest-ranked commander
## placed first ([param at_sea]: among ships, where spots on land mean nothing, and the other way round; keeping their spots when two armies want the same squares), then in their line's order.
static func _placing(content: ContentDB, attackers: Array[ArmyState], defenders: Array[ArmyState], at_sea: bool = false) -> Battlefield.Placing:
	var placing: Battlefield.Placing = Battlefield.Placing.new()
	var by_id: Dictionary[int, ArmyState] = {}
	var keys: Dictionary[int, PackedInt32Array] = {}
	var listed: Array[int] = []
	for side: int in 2:
		var armies: Array[ArmyState] = attackers if side == ATTACKER else defenders
		var place: int = 0
		for group: PackedInt32Array in formation(content, armies):
			for army_id: int in group:
				keys[army_id] = PackedInt32Array([0, place])
				place += 1
		for army: ArmyState in armies:
			by_id[army.id] = army
			var best: int = 0
			for unit: UnitState in army.units:
				placing.army_of[unit.id] = army.id
				placing.kind_of[unit.id] = unit.def_id
				if unit.has_spot() and unit.spot_at_sea() == at_sea:
					placing.spots[unit.id] = unit.spot
				var def: UnitDef = content.get_unit(unit.def_id)
				if def != null:
					best = maxi(best, def.command_rank)
					if def.command_rank > 0:
						placing.leaders[unit.id] = true
					if def.shoots() and def.size <= 1:
						placing.shooters[unit.id] = true
			if keys.has(army.id):
				keys[army.id][0] = best
				listed.append(army.id)
	listed.sort_custom(func(a: int, b: int) -> bool:
		if keys[a][0] != keys[b][0]:
			return keys[a][0] > keys[b][0]
		if keys[a][1] != keys[b][1]:
			return keys[a][1] < keys[b][1]
		return a < b)
	placing.order = PackedInt32Array(listed)
	return placing


## The field and the fighters standing on it, before the first round.
class Lineup:
	var field: Battlefield
	var fighters: Array[Fighter] = []


## Builds the field, deploys both sides and records the field and the units in [param report].
static func _line_up(content: ContentDB, rng: GameRng, attackers: Array[ArmyState], defenders: Array[ArmyState],
		where: Setting, report: Report) -> Lineup:
	var fighters: Array[Fighter] = []
	# Each army's units by rank, in placing order.
	var ranks: Dictionary[int, Dictionary] = {}
	var sizes: Dictionary[int, int] = {}
	var orders: Dictionary[int, String] = {}
	var steady: Dictionary[int, bool] = {}
	# The traits lent by what a unit wears, by its id, for everyone who wears something: hidden from others who look on.
	var lent: Dictionary[int, PackedStringArray] = {}
	var in_water: bool = where.in_water(content)
	for side: int in 2:
		for army: ArmyState in (attackers if side == ATTACKER else defenders):
			orders[army.id] = army.battle_order
			steady[army.id] = Formations.holds(army.shape)
			for unit: UnitState in army.units:
				if Ships.is_ship(content, unit.def_id):
					# The ground of a battle at sea ([Decks]); it waits offshore in one on land.
					continue
				var fighter: Fighter = Fighter.of(unit, Items.fighting_def(content, army, unit), army.id, side, in_water)
				fighter.hit_and_run = army.battle_order == ArmyState.ORDER_HIT_AND_RUN
				fighter.focus = army.battle_focus
				if fighter.def.has_rule(TraitDef.UNHINGED) and not Madness.commanded(content, army):
					fighter.unhinged = fighter.def.rule(TraitDef.UNHINGED)
				if fighter.size > 1:
					sizes[unit.id] = fighter.size
				if Onlook.wears(army, unit):
					lent[unit.id] = Onlook.lent_traits(content, army, unit)
				fighters.append(fighter)
				if not ranks.has(army.id):
					ranks[army.id] = {}
				var army_ranks: Dictionary = ranks[army.id]
				if not army_ranks.has(fighter.def.rank):
					army_ranks[fighter.def.rank] = PackedInt32Array()
				var ids: PackedInt32Array = army_ranks[fighter.def.rank]
				ids.append(unit.id)
				army_ranks[fighter.def.rank] = ids
	var field: Battlefield = null
	var wet: bool = Decks.needed(content, where, attackers + defenders, fighters)
	if wet:
		for army: ArmyState in attackers + defenders:
			where.flanks[army.id] = army.flank
		field = Decks.lay(content, where, attackers, defenders, fighters, _placing(content, attackers, defenders, true))
	if field == null:
		field = Battlefield.build_bands(content, rng, where.terrain_id, where.layout_id,
			_bands_of(content, attackers, ranks), _bands_of(content, defenders, ranks), sizes,
			_placing(content, attackers, defenders), content.ambush_gap if where.ambusher >= 0 else -1)
		if wet:
			Decks.flood(field)
	elif not where.shore_terrain.is_empty():
		field.decks.shore_terrain = where.shore_terrain
	for fighter: Fighter in fighters:
		fighter.cell = field.deployment[fighter.unit.id]
		# Defenders hold when ordered to, or on Auto behind a wall or in a formation made for it.
		var order: String = orders[fighter.army_id]
		fighter.holding = fighter.side == DEFENDER and (order == ArmyState.ORDER_HOLD
			or ((order == ArmyState.ORDER_AUTO or order == ArmyState.ORDER_SORTIE) and (field.walled() or not field.belt.is_empty()))
			or (order == ArmyState.ORDER_AUTO and steady[fighter.army_id]))
		if fighter.side == DEFENDER and order == ArmyState.ORDER_HOLD:
			# Who is ordered to hold does so as long as anywhere.
			field.belt_patience = content.hold_rounds
		fighter.waits = fighter.holding and order != ArmyState.ORDER_HOLD and field.tower.has_area() and not field.tower.has_point(fighter.cell)
		var shown: Dictionary = _shown(content, fighter)
		if lent.has(fighter.unit.id):
			shown["lent"] = Array(lent[fighter.unit.id])
		report.units.append(shown)
	report.field = field.to_dict()
	if where.ambusher >= 0:
		report.field["ambusher"] = where.ambusher
	var lineup: Lineup = Lineup.new()
	lineup.field = field
	lineup.fighters = fighters
	return lineup
