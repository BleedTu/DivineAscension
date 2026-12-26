class_name Progress
extends RefCounted
## How far a long piece of work is (a new game being made, a save being read), for a screen that shows it while another thread does the work. Only whole
## numbers are written meanwhile, so nobody ever reads half of something.

enum {
	## World number [member world] is being made.
	WORLD,
	## The gates between the worlds, and who guards what.
	GATES,
	REGIONS,
	## What lies beneath the sea.
	SEABED,
	READING,
	BUILDING,
	## The map is being drawn.
	MAP,
}

## Where each step begins, in thousandths of the whole. The first world takes the longest: the others share what is left of theirs.
const BEGINS: Dictionary[int, int] = {WORLD: 0, GATES: 330, REGIONS: 460, SEABED: 560, READING: 0, BUILDING: 200, MAP: 860}
const FIRST_WORLD: int = 150

## The worlds of the game (their ids): set before the work begins.
var worlds: PackedStringArray = PackedStringArray()
var step: int = WORLD
var world: int = 0
## How much is done, of a thousand.
var done: int = 0


## A game is read rather than made.
static func of_reading() -> Progress:
	var progress: Progress = Progress.new()
	progress.step = READING
	return progress


func reach(next_step: int, next_world: int = 0) -> void:
	world = next_world
	step = next_step
	done = BEGINS[next_step]
	if next_step == WORLD and next_world > 0:
		done = FIRST_WORLD + roundi((BEGINS[GATES] - FIRST_WORLD) * (next_world - 1) / maxf(worlds.size() - 1, 1.0))
