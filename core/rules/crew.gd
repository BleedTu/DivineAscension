class_name Crew
extends RefCounted
## Looks through many armies at once on some of the computer's other cores, for the month's end on big maps: most of the thousands of armies there need
## nothing, and finding that out is all the work. Only for what looks at (or changes) nothing but the armies it is given and reads what nobody
## changes meanwhile: the content's own entries, never what it works out and remembers ([method Traits.fighting_def], [method Experience.at_level]).

## With fewer armies than this one core is as fast.
const LEAST: int = 600
## More cores than this only wait for each other: they all read the same content.
const CORES: int = 4

## The part of the armies one core looks at.
class Part:
	var armies: Array[ArmyState] = []
	var found: Array[ArmyState] = []


## Shares [param count] pieces of work out among the cores: [param work] (int, int, int -> void) gets the number of its share, its first piece and the
## one after its last. How many shares there are at most is [method shares].
static func share(count: int, work: Callable) -> void:
	var parts: int = shares()
	if parts < 2:
		work.call(0, 0, count)
		return
	var task: int = WorkerThreadPool.add_group_task(func(number: int) -> void:
		work.call(number, floori(count * number / float(parts)), floori(count * (number + 1) / float(parts))), parts, -1, true, "share")
	WorkerThreadPool.wait_for_group_task_completion(task)


static func shares() -> int:
	return maxi(mini(OS.get_processor_count() - 1, CORES), 1)


## What [param pick] (Array[ArmyState], Array[ArmyState] -> void: it adds those of the first list it picks to the second) picks from [param armies], in
## their order.
static func sift(armies: Array[ArmyState], pick: Callable) -> Array[ArmyState]:
	var found: Array[ArmyState] = []
	var count: int = mini(OS.get_processor_count() - 1, CORES)
	if armies.size() < LEAST or count < 2:
		pick.call(armies, found)
		return found
	var each: int = ceili(armies.size() / float(count))
	var parts: Array[Part] = []
	for number: int in count:
		var part: Part = Part.new()
		part.armies = armies.slice(number * each, (number + 1) * each)
		parts.append(part)
	var task: int = WorkerThreadPool.add_group_task(func(number: int) -> void: pick.call(parts[number].armies, parts[number].found), count, -1, true, "armies")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for part: Part in parts:
		found.append_array(part.found)
	return found
