class_name TownNames
extends RefCounted
## Names of their own for sites that would all be called the same (data/sites.json "names": towns for now). Each gets one from its
## kind's pool that no other site has, picked by the game's own seed, and keeps it for good; when the pool is used up its names come
## again with a number (Aldermoot II). The game's dice do not move.


## Gives every site of a kind with names that has none yet its name: at the start, for a village that became a town, and in games
## saved before there were names.
static func fill(content: ContentDB, state: GameState) -> void:
	var used: Dictionary[String, bool] = {}
	var nameless: Array[SiteState] = []
	for id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[id]
		if not site.name.is_empty():
			used[site.name] = true
		elif content.site_names.has(site.def_id):
			nameless.append(site)
	for site: SiteState in nameless:
		var pool: Array = Array(content.site_names[site.def_id])
		if pool.is_empty():
			continue
		var rng: GameRng = state.rng.derived(["site names", site.def_id, site.id])
		rng.shuffle(pool)
		var round_of: int = 1
		while site.name.is_empty():
			for word: String in pool:
				var called: String = word if round_of == 1 else "%s %s" % [word, _roman(round_of)]
				if not used.has(called):
					site.name = called
					used[called] = true
					break
			round_of += 1


## What [param site] is called: its own name, else its kind's.
static func of(content: ContentDB, site: SiteState) -> String:
	return site.name if not site.name.is_empty() else content.get_site(site.def_id).name


## [method of] with its kind behind a name of its own: "Aldermoot (Town)".
static func with_kind(content: ContentDB, site: SiteState) -> String:
	var kind: String = content.get_site(site.def_id).name
	return kind if site.name.is_empty() else Lang.t("%s (%s)") % [site.name, kind]


static func _roman(number: int) -> String:
	const PARTS: Array[Array] = [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
	var text: String = ""
	for part: Array in PARTS:
		var worth: int = part[0]
		while number >= worth:
			text += str(part[1])
			number -= worth
	return text
