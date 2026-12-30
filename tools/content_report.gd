extends SceneTree
## Checks data/ and prints a report of every faction, item and event, for writing and balancing content.
## Broken references are listed first (the game refuses to start with them). Run:
##   "$GODOT" --headless --path . -s res://tools/content_report.gd
##   --out=report.md     also write the report to a file
##
## Power is the AI's rough fighting value of one unit (hp, armor, damage, skill); "per 100 gold" compares
## what a recruit buys. Use it to spot a unit or summon that is far off the rest, then confirm with
## tools/match_sim.gd.

func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var content: ContentDB = ContentDB.load_from_dir()
	var lines: PackedStringArray = PackedStringArray()
	lines.append("# Content report")
	lines.append("")
	if content.errors.is_empty():
		lines.append("No broken references.")
	else:
		lines.append("## %d problems (fix these first)" % content.errors.size())
		for error: String in content.errors:
			lines.append("- " + error)
	for faction_id: String in content.faction_order:
		_faction(content, content.get_faction(faction_id), lines)
	_items(content, lines)
	_events(content, lines)
	_victories(content, lines)
	_art(content, lines)
	var text: String = "\n".join(lines)
	print(text)
	if options.has("out"):
		var file: FileAccess = FileAccess.open(options["out"], FileAccess.WRITE)
		if file != null:
			file.store_string(text + "\n")
	quit(0 if content.errors.is_empty() else 1)


func _faction(content: ContentDB, faction: FactionDef, lines: PackedStringArray) -> void:
	lines.append("")
	lines.append("## %s (%s)" % [faction.name, faction.id])
	lines.append("Starts with %s; gathers %s." % [Economy.describe(faction.start_resources), _gathers(faction)])
	lines.append("")
	lines.append("| Unit | Rank | HP | Power | Group | Cost | Power per 100 gold |")
	lines.append("| --- | --- | --- | --- | --- | --- | --- |")
	var listed: PackedStringArray = PackedStringArray([faction.commander])
	for unit_id: String in faction.recruits:
		if not listed.has(unit_id):
			listed.append(unit_id)
	for ritual: RitualDef in content.rituals_for(faction.id):
		if ritual.kind == RitualDef.SUMMON and not listed.has(ritual.unit):
			listed.append(ritual.unit)
	for unit_id: String in listed:
		var unit: UnitDef = content.get_unit(unit_id)
		if unit == null:
			continue
		var gold: int = unit.cost["gold"] if unit.cost.has("gold") else 0
		var group: float = unit.power() * unit.recruit_count
		var role: String = " (commander%s)" % (", caster" if unit.caster else "") if unit.commander else ""
		lines.append("| %s%s | %s | %d | %.0f | %d | %s | %s |" % [unit.name, role, unit.rank, unit.hp, unit.power(), unit.recruit_count,
			Economy.describe(unit.cost) if faction.recruits.has(unit_id) or unit_id == faction.commander else "summoned",
			"%.0f" % (group * 100.0 / gold) if gold > 0 else "-"])
	lines.append("")
	lines.append("| Ritual | Kind | Cost | Move | Does | Chaos |")
	lines.append("| --- | --- | --- | --- | --- | --- |")
	for ritual: RitualDef in content.rituals_for(faction.id):
		lines.append("| %s | %s | %s | %d | %s | %+d |" % [ritual.name, ritual.kind, Economy.describe(ritual.cost), ritual.ap,
			_ritual_effect(content, ritual), ritual.chaos])


func _gathers(faction: FactionDef) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for site_id: String in faction.gathers:
		parts.append("%s at %s" % [Economy.describe(faction.gathered_at(site_id)), site_id])
	return ", ".join(parts) if not parts.is_empty() else "nothing of its own"


func _ritual_effect(content: ContentDB, ritual: RitualDef) -> String:
	match ritual.kind:
		RitualDef.SUMMON:
			var unit: UnitDef = content.get_unit(ritual.unit)
			return "%d x %s (power %.0f)" % [ritual.count, unit.name, unit.power() * ritual.count] if unit != null else ritual.unit
		RitualDef.GAIN:
			return Economy.describe(ritual.gain)
		RitualDef.ITEM:
			var item: ItemDef = content.get_item(ritual.item)
			return item.name if item != null else ritual.item
		RitualDef.SACRIFICE:
			return "%d captives at most, %d others for the Cube" % [ritual.count, ritual.others]
		RitualDef.CHANGE:
			return "turns the captives of a dock in %d months" % ritual.months
		RitualDef.OPEN_WAY:
			var world: WorldDef = content.get_world(ritual.world)
			var secret: String = " (hidden until: %s)" % ritual.secret if not ritual.secret.is_empty() else ""
			return "opens a rift to %s%s%s" % [world.name if world != null else ritual.world, secret, ", once" if ritual.once else ""]
	return "heal the army"


## Every way to win besides conquest, and every secret and where it is learned.
func _victories(content: ContentDB, lines: PackedStringArray) -> void:
	lines.append("")
	lines.append("## Ways to win")
	lines.append("")
	lines.append("Conquest (being the last player left) always wins.")
	lines.append("")
	lines.append("| Way to win | For | Months | Needs |")
	lines.append("| --- | --- | --- | --- |")
	for victory: VictoryDef in content.victories:
		var needs: PackedStringArray = PackedStringArray()
		for requirement: RequirementDef in victory.requires:
			needs.append(requirement.describe(content))
		lines.append("| %s | %s | %d | %s |" % [victory.name, victory.faction if not victory.faction.is_empty() else "everyone",
			victory.months, ", ".join(needs)])
	var factions_without: PackedStringArray = PackedStringArray()
	for faction_id: String in content.faction_order:
		var own: bool = false
		for victory: VictoryDef in content.victories:
			own = own or victory.faction == faction_id
		if not own:
			factions_without.append(faction_id)
	if not factions_without.is_empty():
		lines.append("")
		lines.append("Factions with no way to win of their own yet: %s." % ", ".join(factions_without))
	lines.append("")
	lines.append("| Secret | Learned by beating |")
	lines.append("| --- | --- |")
	for secret_id: String in content.secrets:
		var holders: PackedStringArray = PackedStringArray()
		for unit_id: String in content.units:
			if content.units[unit_id].secret == secret_id:
				holders.append(content.units[unit_id].name)
		lines.append("| %s | %s |" % [content.secrets[secret_id].name, ", ".join(holders) if not holders.is_empty() else "nobody (unreachable)"])


## Which content has art yet, and art files of the wrong size or named after no content id.
func _art(content: ContentDB, lines: PackedStringArray) -> void:
	lines.append("")
	lines.append("## Art")
	lines.append("")
	lines.append("Sizes follow assets/README.md (units 64x64, large and huge beings 128x128 (or 256x256 for size 3 and 4), items 32x32 or 64x64).")
	lines.append("")
	lines.append("| Folder | Has art | Missing | Sizes allowed | Problems |")
	lines.append("| --- | --- | --- | --- | --- |")
	var ids: Dictionary[String, PackedStringArray] = {
		"terrain": content.terrain_order,
		"sites": PackedStringArray(content.sites.keys()),
		"units": PackedStringArray(content.units.keys()),
		"battle": PackedStringArray(content.battle_objects.keys()),
		"items": content.item_order,
	}
	for kind: String in PlaceholderArt.SIZES:
		var allowed: Array = PlaceholderArt.SIZES[kind]
		var problems: PackedStringArray = PackedStringArray()
		var found: int = 0
		for id: String in ids[kind]:
			var size: Vector2 = PlaceholderArt.size_of(kind, id)
			if size == Vector2.ZERO:
				if kind == "terrain" and PlaceholderArt.texture(kind, id + "_1") != null:
					found += 1
				continue
			found += 1
			if size.x != size.y:
				problems.append("%s.png is %dx%d, not square" % [id, size.x, size.y])
			elif not allowed.has(int(size.x)) and not (kind == "terrain" and int(size.x) % PlaceholderArt.TERRAIN_SHEET == 0
					and allowed.has(floori(size.x / PlaceholderArt.TERRAIN_SHEET))):
				problems.append("%s.png is %dx%d" % [id, size.x, size.y])
		var poses: int = 0
		var dir: DirAccess = DirAccess.open("res://assets/" + kind)
		if dir != null:
			for file_name: String in dir.get_files():
				if file_name.get_extension() != "png" or ids[kind].has(file_name.get_basename()):
					continue
				# A whole-tile terrain picture: <terrain id>_<number>.png.
				var numbered: String = file_name.get_basename()
				if kind == "terrain" and numbered.get_slice("_", numbered.get_slice_count("_") - 1).is_valid_int() \
						and ids[kind].has(numbered.substr(0, numbered.rfind("_"))):
					continue
				# An attack animation: <unit id>_attack_anim.png, square frames as tall as the standing sprite.
				var casting: bool = file_name.get_basename().ends_with(AttackAnimation.CAST_SUFFIX)
				var suffix: String = AttackAnimation.CAST_SUFFIX if casting else AttackAnimation.SUFFIX
				var animated: String = file_name.get_basename().trim_suffix(suffix)
				if kind == "units" and animated != file_name.get_basename() and ids[kind].has(animated):
					var strip: Vector2 = PlaceholderArt.size_of(kind, animated + suffix)
					var moves: AttackAnimation = AttackAnimation.of(animated, casting)
					if moves == null or (strip.y != PlaceholderArt.size_of(kind, animated).y and not moves.canvas.has_area()):
						problems.append("%s does not match %s.png or its .json" % [file_name, animated])
					continue
				var unit_id: String = file_name.get_basename().trim_suffix(PlaceholderArt.ATTACK_POSE)
				if kind != "units" or not file_name.get_basename().ends_with(PlaceholderArt.ATTACK_POSE) or not ids[kind].has(unit_id):
					problems.append("%s matches no %s id" % [file_name, kind])
					continue
				poses += 1
				var standing: Vector2 = PlaceholderArt.size_of(kind, unit_id)
				var pose: Vector2 = PlaceholderArt.size_of(kind, unit_id + PlaceholderArt.ATTACK_POSE)
				if standing == Vector2.ZERO:
					problems.append("%s has no standing sprite %s.png" % [file_name, unit_id])
				elif pose != standing:
					problems.append("%s is %dx%d, its standing sprite %dx%d" % [file_name, pose.x, pose.y, standing.x, standing.y])
		var sizes: PackedStringArray = PackedStringArray()
		for value: Variant in allowed:
			sizes.append("%dx%d" % [value, value])
		lines.append("| assets/%s | %d%s | %d | %s | %s |" % [kind, found, " (%d with an attack pose)" % poses if poses > 0 else "",
			ids[kind].size() - found, ", ".join(sizes),
			"; ".join(problems) if not problems.is_empty() else "none"])


func _items(content: ContentDB, lines: PackedStringArray) -> void:
	lines.append("")
	lines.append("## Items")
	lines.append("")
	lines.append("| Item | Slot | Effect | Value | Found in |")
	lines.append("| --- | --- | --- | --- | --- |")
	for item_id: String in content.item_order:
		var item: ItemDef = content.get_item(item_id)
		var sources: PackedStringArray = PackedStringArray()
		for table: LootTableDef in content.loot_tables.values():
			if table.items.has(item_id):
				sources.append(table.id)
		for ritual: RitualDef in content.rituals.values():
			if ritual.kind == RitualDef.ITEM and ritual.item == item_id:
				sources.append("ritual " + ritual.id)
		lines.append("| %s | %s | %s | %.0f | %s |" % [item.name, item.slot, item.describe(), item.value(),
			", ".join(sources) if not sources.is_empty() else "nowhere"])


func _events(content: ContentDB, lines: PackedStringArray) -> void:
	lines.append("")
	lines.append("## Events")
	lines.append("")
	lines.append("Chance a month for each player: %.0f%% at Chaos 0, %.0f%% at Chaos 50, %.0f%% at Chaos %d. Chaos rises %d a month." % [
		content.event_chance, minf(content.event_chance + content.event_chance_per_chaos * 50, 100.0),
		minf(content.event_chance + content.event_chance_per_chaos * content.chaos_max, 100.0), content.chaos_max, content.chaos_per_month])
	lines.append("")
	lines.append("| Event | Chaos | Weight | Target | Effects |")
	lines.append("| --- | --- | --- | --- | --- |")
	for event_id: String in content.event_order:
		var event_def: EventDef = content.get_event(event_id)
		var effects: PackedStringArray = PackedStringArray()
		for effect: EventDef.Effect in event_def.effects:
			effects.append(effect.kind)
		var target: String = event_def.target
		if not event_def.site_types.is_empty():
			target += " (%s)" % ", ".join(event_def.site_types)
		lines.append("| %s | %d-%d | %d | %s | %s |" % [event_def.name, event_def.min_chaos, event_def.max_chaos, event_def.weight, target,
			", ".join(effects)])
