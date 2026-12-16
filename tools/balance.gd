extends SceneTree
## Battle arena for balancing units, in seconds instead of whole AI games. A unit fights every other unit with
## armies of equal price, many battles each (half attacking, half defending), on all processor cores. Prints
## its win rate and price efficiency against each, and flags the matchups outside the expected range. Run:
##   "$GODOT" --headless --path . -s res://tools/balance.gd -- --unit=dawn_swordsman
##   --unit=a,b         these units (default: every unit you can recruit or hire)
##   --vs=a,b           only against these units (default: every unit but commanders, uniques and summons)
##   --battles=60       battles per matchup           --terrain=plains  --layout=town_palisade
##   --iron=2           gold one iron is worth        --high=65 --low=35  flag limits (win %)
##   --summary          one line per unit only (the default with several units)
##   --single           one process only (slower; for debugging)
##
## Price of a unit: its recruit cost per unit (or its mercenary price), gold plus iron at --iron. Units nobody
## can buy (independents) get a price from their battle power at the average gold per power of the units you
## can buy; such prices are marked "~" and are rougher.
## Efficiency: the price of the enemies killed over the price of the own units lost (higher is better; "inf"
## when it lost none).
##
## Responsible for: quick numbers for tuning units in data/. Changes no files.

const DEFAULT_BATTLES: int = 60
## Largest army either side brings: bigger armies give steadier numbers but slower battles.
const MAX_COUNT: int = 24
## Price both armies aim for, in gold.
const TARGET_BUDGET: float = 130.0
## How long to wait for a worker's results after it seems to have finished, in milliseconds.
const WORKER_WAIT_MSEC: int = 30000
## Largest price difference between the armies that still counts as a fair match.
const MAX_MISMATCH: float = 0.15

var content: ContentDB
var iron_value: float = 2.0
## The price of each unit, and whether it is estimated from its power.
var prices: Dictionary[String, float] = {}
var estimated: Dictionary[String, bool] = {}
var setting: Battle.Setting
## One battle each: [unit, opponent, unit count, opponent count, unit attacks, seed].
var jobs: Array[Array] = []
## Per battle: [unit won, the price it killed, the price it lost, the battle ran out of rounds].
var results: Array = []


func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	content = ContentDB.load_from_dir()
	if not content.errors.is_empty():
		print("Content errors:\n  " + "\n  ".join(content.errors))
		quit(1)
		return
	iron_value = _option(options, "iron", "2").to_float()
	var battles: int = maxi(2, _option(options, "battles", str(DEFAULT_BATTLES)).to_int())
	var high: float = _option(options, "high", "65").to_float()
	var low: float = _option(options, "low", "35").to_float()
	setting = Battle.Setting.of(_option(options, "terrain", "plains"), _option(options, "layout", ""))
	_price_units()

	var tested: PackedStringArray = _list(options, "unit", _buyable())
	var opponents: PackedStringArray = _list(options, "vs", _arena_units())
	for unit_id: String in tested + opponents:
		if content.get_unit(unit_id) == null:
			print("Unknown unit: %s" % unit_id)
			quit(1)
			return
	var summary: bool = options.has("summary") or tested.size() > 1

	var started: int = Time.get_ticks_msec()
	var matchups: Array[PackedStringArray] = []
	for unit_id: String in tested:
		for opponent_id: String in opponents:
			if opponent_id != unit_id:
				matchups.append(PackedStringArray([unit_id, opponent_id]))
	for pair: PackedStringArray in matchups:
		var counts: Vector2i = _counts(prices[pair[0]], prices[pair[1]])
		if counts == Vector2i.ZERO:
			continue
		for index: int in battles:
			jobs.append([pair[0], pair[1], counts.x, counts.y, index % 2 == 0, index + 1])
	results.resize(jobs.size())
	if options.has("shard"):
		# A worker process: fights its share of the battles and writes the results for the main process.
		var shard: int = options["shard"].to_int()
		var shards: int = _option(options, "shards", "1").to_int()
		var mine: Dictionary = {}
		for index: int in range(shard, jobs.size(), shards):
			_run_job(index)
			mine[str(index)] = results[index]
		# Written under another name and renamed when complete, so the main process never reads half a file.
		var partial: String = options["out"] + ".part"
		var file: FileAccess = FileAccess.open(partial, FileAccess.WRITE)
		file.store_string(JSON.stringify(mine))
		file.close()
		DirAccess.rename_absolute(partial, options["out"])
		quit()
		return
	if options.has("single") or jobs.size() < 40:
		for index: int in jobs.size():
			_run_job(index)
	elif not _run_in_processes():
		quit(1)
		return

	var flagged: int = 0
	var job_index: int = 0
	for unit_id: String in tested:
		var lines: PackedStringArray = []
		var wins_total: float = 0.0
		var matchup_count: int = 0
		var unit_flags: PackedStringArray = []
		for opponent_id: String in opponents:
			if opponent_id == unit_id:
				continue
			if _counts(prices[unit_id], prices[opponent_id]) == Vector2i.ZERO:
				lines.append("  %-16s %s%5.1f  no fair match within %d units a side" % [opponent_id,
					"~" if estimated[opponent_id] else " ", prices[opponent_id], MAX_COUNT])
				continue
			var won: int = 0
			var held: int = 0
			var killed: float = 0.0
			var lost: float = 0.0
			var first: Array = jobs[job_index]
			var count_mine: int = first[2]
			var count_theirs: int = first[3]
			var counts: Vector2i = Vector2i(count_mine, count_theirs)
			for _battle: int in battles:
				var result: Array = results[job_index]
				won += 1 if result[0] else 0
				killed += result[1]
				lost += result[2]
				held += 1 if result[3] else 0
				job_index += 1
			var rate: float = 100.0 * won / battles
			wins_total += rate
			matchup_count += 1
			var flag: String = ""
			if rate > high:
				flag = "STRONG"
			elif rate < low:
				flag = "WEAK"
			if not flag.is_empty():
				flagged += 1
				unit_flags.append("%s vs %s %.0f%%" % [flag.to_lower(), opponent_id, rate])
			lines.append("  %-16s %s%5.1f  %2d v %-2d %4.0f%%  %5s%s  %s" % [opponent_id,
				"~" if estimated[opponent_id] else " ", prices[opponent_id], counts.x, counts.y, rate,
				"inf" if lost <= 0.0 else "%.2f" % (killed / lost),
				"  (%d ran out of rounds)" % held if held > 0 else "", flag])
		var average: float = wins_total / maxf(matchup_count, 1)
		if summary:
			print("%-16s price %5.1f  power %6.0f  average win %3.0f%%  %s" % [unit_id, prices[unit_id],
				content.get_unit(unit_id).power(), average, "; ".join(unit_flags) if not unit_flags.is_empty() else "ok"])
		else:
			var def: UnitDef = content.get_unit(unit_id)
			print("%s: price %.1f (%s), power %.0f, %d battles a matchup on %s%s" % [unit_id, prices[unit_id],
				_cost_text(def), def.power(), battles, setting.terrain_id,
				" with " + setting.layout_id if not setting.layout_id.is_empty() else ""])
			print("  %-16s %6s  %-7s %5s  %5s" % ["against", "price", "armies", "wins", "eff"])
			for line: String in lines:
				print(line)
			print("  average win %.0f%%; %s" % [average, "%d flagged (outside %.0f-%.0f%%)" % [unit_flags.size(), low, high]
				if not unit_flags.is_empty() else "nothing flagged"])
	print("%d battles in %.1f s; %s" % [jobs.size(), (Time.get_ticks_msec() - started) / 1000.0,
		"%d matchups flagged" % flagged if flagged > 0 else "all matchups within %.0f-%.0f%%" % [low, high]])
	quit()


## Splits the battles over one Godot process per processor core (threads share the content and barely speed up)
## and collects their results. False when a worker failed.
func _run_in_processes() -> bool:
	var shards: int = clampi(OS.get_processor_count(), 1, 16)
	var folder: String = OS.get_cache_dir().path_join("divine_ascension_balance")
	DirAccess.make_dir_recursive_absolute(folder)
	var pids: Array[int] = []
	var outs: PackedStringArray = []
	for shard: int in shards:
		var out: String = folder.path_join("shard_%d_%d.json" % [OS.get_process_id(), shard])
		DirAccess.remove_absolute(out)
		outs.append(out)
		var arguments: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s",
			"res://tools/balance.gd", "--"]
		arguments.append_array(OS.get_cmdline_user_args())
		arguments.append_array(["--shard=%d" % shard, "--shards=%d" % shards, "--out=" + out])
		pids.append(OS.create_process(OS.get_executable_path(), arguments))
	for pid: int in pids:
		while pid > 0 and OS.is_process_running(pid):
			OS.delay_msec(50)
	for out: String in outs:
		# A worker may not count as running yet right after it is started: wait for its file a while.
		var waited: int = 0
		while not FileAccess.file_exists(out) and waited < WORKER_WAIT_MSEC:
			OS.delay_msec(50)
			waited += 50
		if not FileAccess.file_exists(out):
			print("A worker process failed (no %s); run with --single to see its error." % out)
			return false
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(out))
		DirAccess.remove_absolute(out)
		if not parsed is Dictionary:
			print("A worker process wrote unreadable results.")
			return false
		var found: Dictionary = parsed
		for key: String in found:
			results[key.to_int()] = found[key]
	return true


## Fights battle [param index] of [member jobs] and stores its result.
func _run_job(index: int) -> void:
	var job: Array = jobs[index]
	var unit_id: String = job[0]
	var opponent_id: String = job[1]
	var count_mine: int = job[2]
	var count_theirs: int = job[3]
	var unit_attacks: bool = job[4]
	var ids: Array[int] = [1]
	var mine: ArmyState = _army(unit_id, count_mine, ids)
	var theirs: ArmyState = _army(opponent_id, count_theirs, ids)
	var rng: GameRng = GameRng.from_seed(hash([job[0], job[1], job[5]]))
	var attackers: Array[ArmyState] = [mine]
	var defenders: Array[ArmyState] = [theirs]
	if not unit_attacks:
		attackers = [theirs]
		defenders = [mine]
	var report: Battle.Report = Battle.fight(content, rng, attackers, defenders, setting)
	var my_side: int = Battle.ATTACKER if unit_attacks else Battle.DEFENDER
	var killed: float = 0.0
	var lost: float = 0.0
	for entry: Dictionary in report.units:
		if report.dead.has(DictRead.get_int(entry, "uid")):
			var price: float = prices[DictRead.get_string(entry, "def")]
			if DictRead.get_int(entry, "side") == my_side:
				lost += price
			else:
				killed += price
	results[index] = [report.winner == my_side, killed, lost, report.rounds >= content.max_rounds]


func _army(unit_id: String, count: int, ids: Array[int]) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = ids[0]
	ids[0] += 1
	var def: UnitDef = content.get_unit(unit_id)
	for _i: int in count:
		army.units.append(UnitState.create(ids[0], def))
		ids[0] += 1
	return army


## Unit counts for equal prices: as close to equal as whole units allow, near [constant TARGET_BUDGET].
## Zero when no counts up to [constant MAX_COUNT] come within [constant MAX_MISMATCH].
func _counts(price_a: float, price_b: float) -> Vector2i:
	var best: Vector2i = Vector2i.ZERO
	var best_score: float = INF
	for count_a: int in range(1, MAX_COUNT + 1):
		var count_b: int = roundi(count_a * price_a / price_b)
		if count_b < 1 or count_b > MAX_COUNT:
			continue
		var spent_a: float = count_a * price_a
		var mismatch: float = absf(spent_a - count_b * price_b) / spent_a
		if mismatch > MAX_MISMATCH:
			continue
		var score: float = mismatch + 0.05 * absf(spent_a - TARGET_BUDGET) / TARGET_BUDGET
		if score < best_score:
			best_score = score
			best = Vector2i(count_a, count_b)
	return best


func _price_units() -> void:
	var hired: Dictionary[String, float] = {}
	for offer_id: String in content.mercenary_order:
		var offer: MercenaryDef = content.mercenaries[offer_id]
		var each: float = _gold(offer.cost) / offer.count
		hired[offer.unit] = minf(hired[offer.unit], each) if hired.has(offer.unit) else each
	var gold_per_power: float = 0.0
	var priced: int = 0
	for unit_id: String in content.units:
		var def: UnitDef = content.units[unit_id]
		if not def.cost.is_empty() and _gold(def.cost) > 0:
			prices[unit_id] = _gold(def.cost) / def.recruit_count
		elif hired.has(unit_id):
			prices[unit_id] = hired[unit_id]
		else:
			continue
		estimated[unit_id] = false
		if not def.commander:
			gold_per_power += prices[unit_id] / def.power()
			priced += 1
	gold_per_power /= maxf(priced, 1)
	for unit_id: String in content.units:
		if not prices.has(unit_id):
			prices[unit_id] = maxf(content.units[unit_id].power() * gold_per_power, 1.0)
			estimated[unit_id] = true


func _gold(cost: Dictionary[String, int]) -> float:
	return (cost["gold"] if cost.has("gold") else 0) + (cost["iron"] if cost.has("iron") else 0) * iron_value


func _cost_text(def: UnitDef) -> String:
	if estimated[def.id]:
		return "estimated from power"
	if def.cost.is_empty():
		return "hired"
	var parts: PackedStringArray = []
	for resource: String in def.cost:
		parts.append("%d %s" % [def.cost[resource], resource])
	return ", ".join(parts) + (" for %d" % def.recruit_count if def.recruit_count > 1 else "")


## Units a player can recruit or hire, commanders included.
func _buyable() -> PackedStringArray:
	var found: PackedStringArray = []
	for unit_id: String in content.units:
		if not estimated[unit_id]:
			found.append(unit_id)
	return found


## Default opponents: every troop unit (no commanders, uniques or summoned beings).
func _arena_units() -> PackedStringArray:
	var found: PackedStringArray = []
	for unit_id: String in content.units:
		var def: UnitDef = content.units[unit_id]
		if not def.commander and not def.tags.has("unique") and not def.tags.has("summoned"):
			found.append(unit_id)
	return found


func _list(options: Dictionary[String, String], key: String, fallback: PackedStringArray) -> PackedStringArray:
	return options[key].split(",", false) if options.has(key) and not options[key].is_empty() else fallback


func _option(options: Dictionary[String, String], key: String, fallback: String) -> String:
	return options[key] if options.has(key) else fallback
