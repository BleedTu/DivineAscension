class_name RitualMenu
extends ModalPanel
## The ritual menu of a commander: the treasury (stock and monthly income), the Chaos level, and every ritual
## the player knows, grouped by type ([RitualDef]), with its cost and movement. Rituals that cannot be cast
## now are greyed out, with the reason as their tooltip; clicking one asks to cast it ([signal cast_requested]).

signal cast_requested(command: CastRitualCommand)

var army_id: int = -1
## The ritual (id) for which the player is choosing how many are sacrificed; "" for none. And how many so far.
var _choosing: String = ""
var _amount: int = 0
## The list, to keep it where it was when the window is made anew.
var _list: ScrollContainer


func open(army: int) -> void:
	army_id = army
	_choosing = ""
	refresh()
	visible = true


func refresh() -> void:
	var at: int = _list.scroll_vertical if is_instance_valid(_list) and visible else 0
	clear_body()
	var state: GameState = Game.core.state if Game.core != null else null
	var army: ArmyState = state.get_army(army_id) if state != null else null
	var leader: UnitState = army.commander() if army != null and not army.leaderless() else null
	var leader_def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	if leader_def == null:
		set_title(Lang.t("Rituals"))
		body.add_child(Parchment.label(Lang.t("No commander here."), Color(0.9, 0.85, 0.7)))
		body.add_child(ModalPanel.button(Lang.t("Exit"), close))
		return
	set_title(leader_def.name)
	var head: HBoxContainer = HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(Parchment.portrait(leader_def.id, 48.0))
	body.add_child(head)
	var player: PlayerState = state.players[army.owner]
	body.add_child(ModalPanel.header(Lang.t("Treasury")))
	body.add_child(Parchment.box(_treasury(state, player)))
	if Game.content.chaos_enabled:
		body.add_child(ModalPanel.header(Lang.t("Chaos Level")))
		body.add_child(Parchment.box(_chaos(state)))
	body.add_child(ModalPanel.header(Lang.t("Rituals")))
	if Cult.of(Game.content, player) != null:
		var stars: HBoxContainer = TileWindow.told("stars", stars_text(state, player.id))
		stars.tooltip_text = Lang.t("How the stars stand decides what the god answers to the Offering: a blessing when they stand perfectly, a curse when they stand badly, either of them when nobody can read them. A Deep One can read them.")
		stars.mouse_filter = Control.MOUSE_FILTER_STOP
		body.add_child(Parchment.box(stars))
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	list.custom_minimum_size = Vector2(520, 0)
	_list_rituals(list, state, army, player, leader_def)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The list scrolls when it would not fit the window (everything else takes about 440 px).
	var room: float = maxf(get_viewport_rect().size.y - 440.0, 120.0)
	scroll.custom_minimum_size = Vector2(540, minf(list.get_child_count() * 30.0 + 10.0, room))
	scroll.add_child(list)
	_list = scroll
	if at > 0:
		# Once it knows how long it is.
		get_tree().process_frame.connect(func() -> void:
			if is_instance_valid(scroll):
				scroll.scroll_vertical = at, CONNECT_ONE_SHOT)
	body.add_child(Parchment.box(scroll))
	var exit: Button = ModalPanel.exit_button(close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)


func _treasury(state: GameState, player: PlayerState) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 28)
	var income: Dictionary[String, int] = Economy.income_of(Game.content, state, player.id)
	for resource_id: String in Economy.shown_to(Game.content, player):
		var gained: int = income[resource_id] if income.has(resource_id) else 0
		var cell: HBoxContainer = HBoxContainer.new()
		cell.add_child(ResourceIcon.make(resource_id, 22.0))
		cell.add_child(Parchment.label("%d (%+d)" % [player.resources[resource_id] if player.resources.has(resource_id) else 0, gained]))
		grid.add_child(cell)
	return grid


func _chaos(state: GameState) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	var bar: ProgressBar = ProgressBar.new()
	bar.max_value = Game.content.chaos_max
	bar.value = state.chaos
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(440, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = Color(0.75, 0.2, 0.25)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	row.add_child(Parchment.label("%d / %d" % [state.chaos, Game.content.chaos_max]))
	return row


func _list_rituals(list: VBoxContainer, state: GameState, army: ArmyState, player: PlayerState, leader_def: UnitDef) -> void:
	for type_id: String in RitualDef.TYPES:
		var rows: Array[Control] = []
		for ritual: RitualDef in Game.content.rituals_for(player.faction_id):
			if ritual.kind != type_id or not ritual.known_by(player) or not (leader_def.caster or ritual.any_commander):
				continue
			if not ritual.commanders.is_empty() and not ritual.commanders.has(leader_def.id):
				continue
			if ritual.kind == RitualDef.TRAVEL and ritual.world == RitualDef.ANY_WORLD:
				# One row for each other world of the game.
				for index: int in state.worlds.size():
					if index != army.pos.world:
						rows.append(_row(state, army, ritual, state.worlds[index].def_id))
			else:
				rows.append(_row(state, army, ritual))
				if ritual.kind == RitualDef.WAKE and _choosing == ritual.id:
					rows.append(_amount_row(state, army, ritual))
		if rows.is_empty():
			continue
		list.add_child(Parchment.band(RitualDef.type_name(type_id)))
		for row: Control in rows:
			list.add_child(row)
	if list.get_child_count() == 0:
		list.add_child(Parchment.label(Lang.t("This commander knows no rituals.")))


## One ritual: a flat button with its name, cost and movement in columns. [param world_id]: the world a travel
## ritual open to any world goes to.
func _row(state: GameState, army: ArmyState, ritual: RitualDef, world_id: String = "") -> Button:
	var command: CastRitualCommand = CastRitualCommand.create(army.owner, army.id, ritual.id, world_id)
	# The place is picked afterwards.
	command.asking = ritual.kind == RitualDef.DREAM or ritual.kind == RitualDef.WAKE
	var going_on: bool = army.rite != null and army.rite.ritual == ritual.id
	var check: CommandResult = command.validate(Game.content, state)
	var row: Button = Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, 28)
	row.disabled = not check.ok and not going_on
	var says: String = describe(ritual) + ("\n" + rite_text(Cult.of_army(Game.content, state, army), army.commander()) if ritual.rises else "") \
		+ ("\n" + call_text(state, army.owner, ritual.calling) if ritual.kind == RitualDef.CALL else "")
	row.tooltip_text = says if check.ok else "%s\n%s" % [says, check.reason]
	if going_on:
		row.tooltip_text = "%s\n%s" % [rite_going(army), Lang.t("Click to stop it. The blood is lost, and nobody dies.")]
	var ink: Color = Parchment.INK if check.ok or going_on else Parchment.FADED_INK
	var columns: HBoxContainer = HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var world_def: WorldDef = Game.content.get_world(world_id)
	var title: Label = Parchment.label(ritual.name if world_id.is_empty() else "%s: %s" % [ritual.name,
		world_def.name if world_def != null else world_id], ink)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(title)
	var price: Label = Parchment.label(Economy.describe(ritual.cost_with(Game.core.state.get_army(army_id))) if ritual.kind != RitualDef.WAKE else Lang.t("his blood"), ink)
	price.custom_minimum_size = Vector2(180, 0)
	columns.add_child(price)
	var moves: Label = Parchment.label(Lang.t("a month") if ritual.whole_month else Lang.t("%d move") % (army.rite.left if going_on else ritual.ap), ink)
	moves.custom_minimum_size = Vector2(64, 0)
	moves.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	columns.add_child(moves)
	for label: Label in [title, price, moves]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(columns)
	row.pressed.connect(func() -> void:
		if going_on:
			Game.submit(StopRiteCommand.create(army.owner, army.id))
			refresh()
		elif ritual.kind == RitualDef.WAKE:
			_choosing = ritual.id if _choosing.is_empty() else ""
			_amount = 0
			refresh()
		else:
			cast_requested.emit(command))
	return row


## A slider for how many people are sacrificed, what it costs, and the button that begins it.
func _amount_row(state: GameState, army: ArmyState, ritual: RitualDef) -> HBoxContainer:
	var most: int = Rites.most(Game.content, state, army, ritual)
	_amount = clampi(_amount if _amount > 0 else most, 1, maxi(most, 1))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var pick: HSlider = HSlider.new()
	pick.min_value = 1
	pick.max_value = maxi(most, 1)
	pick.value = _amount
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pick.tooltip_text = Lang.t("How many captives die")
	row.add_child(pick)
	row.add_child(TileBar.icon("slave", 18.0))
	var many: Label = Parchment.label(str(_amount))
	many.custom_minimum_size = Vector2(34, 0)
	row.add_child(many)
	var blood: Label = Parchment.label("")
	blood.custom_minimum_size = Vector2(96, 0)
	blood.add_theme_color_override("font_color", Color(0.62, 0.1, 0.1))
	blood.tooltip_text = Lang.t("The hit points it costs him, and those he has")
	blood.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(blood)
	var tell: Callable = func() -> void:
		many.text = str(_amount)
		blood.text = Lang.t("%d of %d blood") % [Rites.blood_for(ritual, _amount), army.commander().hp]
	tell.call()
	pick.value_changed.connect(func(value: float) -> void:
		_amount = roundi(value)
		tell.call())
	var begin: Button = ModalPanel.button(Lang.t("Begin"), func() -> void:
		var command: CastRitualCommand = CastRitualCommand.create(army.owner, army.id, ritual.id)
		command.victims = _amount
		_choosing = ""
		cast_requested.emit(command))
	ModalPanel.solid(begin)
	row.add_child(begin)
	return row


## What may answer a call now, and how likely, as far as player [param viewer] knows the stars.
static func call_text(state: GameState, viewer: int, def: CallingDef) -> String:
	if not Stars.known(Game.content, state, viewer):
		return Lang.t("You do not know how the stars stand.")
	var chances: Dictionary[String, int] = Calling.percents(def, Stars.phase(Game.content, state).kind)
	var parts: PackedStringArray = PackedStringArray()
	for answer: String in chances:
		parts.append("%s %d%%" % [answer_name(answer), chances[answer]])
	return Lang.t("As the stars stand now: %s.") % ", ".join(parts)


static func answer_name(answer: String) -> String:
	match answer:
		"fish":
			return Lang.t("fish")
		"creatures":
			return Lang.t("creatures of the sea")
		"turned":
			return Lang.t("Deep Ones")
	return Lang.t("ancient Deep Ones")


## How far the long ritual of [param army] is.
static func rite_going(army: ArmyState) -> String:
	return Lang.n("%d captive is to be sacrificed. It takes %d more movement.", "%d captives are to be sacrificed. It takes %d more movement.", army.rite.count) % [army.rite.count, army.rite.left]


## How the stars stand, as far as player [param viewer] knows; who dreams of them also knows what comes next.
static func stars_text(state: GameState, viewer: int) -> String:
	if not Stars.known(Game.content, state, viewer):
		return Lang.t("You do not know how the stars stand.")
	var now: Stars.Phase = Stars.phase(Game.content, state)
	var months: int = now.until - state.turn + 1
	var told: String = phase_text(now.kind, months)
	if Cult.reads_stars(Game.content, state, viewer):
		told += " " + (Lang.t("After that they stand perfectly.") if now.kind == Stars.BAD else (Lang.t("After that nobody can read them.") if now.kind == Stars.PERFECT
			else Lang.t("After that they stand badly.")))
	return told


## [param months] months of phase [param kind], this one included.
static func phase_text(kind: String, months: int) -> String:
	match kind:
		Stars.PERFECT:
			return Lang.n("The stars stand perfectly, for %d month.", "The stars stand perfectly, for %d months.", months) % months
		Stars.UNREADABLE:
			return Lang.n("Nobody can say what the stars mean, for %d month.", "Nobody can say what the stars mean, for %d months.", months) % months
	return Lang.n("The stars stand badly, for %d month.", "The stars stand badly, for %d months.", months) % months


## How many captives cultist [param unit] of [param cult] sacrificed, and how likely the next offering changes him; "" for everyone else.
static func rite_text(cult: CultDef, unit: UnitState) -> String:
	if cult == null or unit == null or not cult.paths.has(unit.def_id):
		return ""
	var path: CultDef.Path = cult.paths[unit.def_id]
	var next: int = unit.offered
	for ritual: RitualDef in Game.content.rituals.values():
		next += ritual.count if ritual.rises else 0
	var into: String = Game.content.get_unit(path.into).name
	if path.chance(next) == 0:
		return Lang.t("Sacrificed so far: %d. It takes at least %d before he can become a %s.") % [unit.offered, path.steps[0].x, into]
	return Lang.t("Sacrificed so far: %d. The next offering makes him a %s with %d%%.") % [unit.offered, into, path.chance(next)]


## What a ritual does, in a sentence.
static func describe(ritual: RitualDef) -> String:
	match ritual.kind:
		RitualDef.SUMMON:
			var unit: UnitDef = Game.content.get_unit(ritual.unit)
			var unit_name: String = unit.name if unit != null else ritual.unit
			if ritual.counts.is_empty():
				return Lang.t("Summons %d x %s into this army.") % [ritual.count, unit_name]
			var parts: PackedStringArray = PackedStringArray()
			for site_id: String in ritual.counts:
				var site: SiteDef = Game.content.get_site(site_id)
				parts.append(Lang.t("%d at a %s") % [ritual.counts[site_id], (site.name if site != null else site_id).to_lower()])
			return Lang.t("Summons %s into this army: %s.") % [unit_name, ", ".join(parts)]
		RitualDef.HEAL:
			if ritual.cures == "all":
				return Lang.t("Heals every unit in this army to full health and treats every wound, lost limbs too.")
			if ritual.cures == "rest":
				return Lang.t("Heals every unit in this army to full health and treats the wounds that would heal with rest.")
			return Lang.t("Heals every unit in this army to full health.")
		RitualDef.BESTOW:
			var trait_def: TraitDef = Game.content.get_trait(ritual.trait_id)
			var named: String = trait_def.name if trait_def != null else ritual.trait_id
			var what: String = (" (%s)" % trait_def.description) if trait_def != null and not trait_def.description.is_empty() else ""
			if ritual.months > 0:
				return Lang.n("Every unit in this army becomes %s for %d month.%s", "Every unit in this army becomes %s for %d months.%s",
					ritual.months) % [named, ritual.months, what]
			return Lang.t("Every unit in this army becomes %s for good.%s") % [named, what]
		RitualDef.GAIN:
			return Lang.t("Gives %s.") % Economy.describe(ritual.gain)
		RitualDef.TRAIN:
			var raw: UnitDef = Game.content.get_unit(ritual.from)
			var trained: UnitDef = Game.content.get_unit(ritual.unit)
			return Lang.t("Trains every %s in this army (at least %d) into %s, %s more each; %d to %d percent of them die in training.") % [
				raw.name if raw != null else ritual.from, ritual.at_least, trained.name if trained != null else ritual.unit,
				Economy.describe(ritual.cost_each), ritual.deaths.x, ritual.deaths.y]
		RitualDef.ITEM:
			var item: ItemDef = Game.content.get_item(ritual.item)
			return Lang.t("Forges %s for this army.") % (item.name if item != null else ritual.item)
		RitualDef.SACRIFICE:
			if ritual.others > 0:
				return Lang.t("The Herald gives his former family to the Cube: %d sacrifices. Their deaths bring %s. Only once.") % [ritual.others, Economy.describe(ritual.gain)]
			if not ritual.unit.is_empty():
				return Lang.t("%d captives here die, and one of them stands up again as a %s. The Cube does not count them.") % [ritual.count, Game.content.get_unit(ritual.unit).name]
			if ritual.boon:
				return Lang.t("%d captives die for the god of the depths, at a dock or in the Drowned Ruins, and he answers with a blessing or a curse that stays with the Herald. It depends on the stars. The Cube counts the dead. Takes the whole month.") % ritual.count
			if ritual.rises:
				return Lang.t("The cultist sacrifices %d captives for himself. Every offering may change him, the more of them the likelier.") % ritual.count
			return Lang.t("Up to %d captives here die for the Cube, which counts them.") % ritual.count
		RitualDef.CHANGE:
			return Lang.n("For %d month the captives at this dock drink changed water. Nobody knows what each becomes: mostly weak Deep Ones who have only just turned, seldom something strong.",
				"For %d months the captives at this dock drink changed water. Nobody knows what each becomes: mostly weak Deep Ones who have only just turned, seldom something strong.", ritual.months) % ritual.months
		RitualDef.DREAM:
			return Lang.t("You see a region of your choice, however far away, until the next month ends: through the dreams of the people who sleep there.")
		RitualDef.CALL:
			return Lang.t("Only on the water or beneath it. Something answers and joins this army: creatures of the sea, Deep Ones, or even some of the ancient ones. Or only a swarm of fish. It depends on the stars. Whoever comes can be seen, also beside a veiled Herald.")
		RitualDef.WAKE:
			var risen: UnitDef = Game.content.get_unit(ritual.unit)
			return Lang.t("You choose how many captives die here. Each of them stands up again as a %s, but %d to %d%% only die. It costs him 1 hit point for every %d people, at once, and all his movement until %d are spent. The Cube does not count them.") % [
				risen.name, ritual.deaths.x, ritual.deaths.y, ritual.blood, ritual.ap]
		RitualDef.READ:
			return Lang.t("A Deep One of this army reads in the stars how they stand and for how long. It takes %d captives, and in %d%% of the cases they tell nothing.") % [ritual.count, Game.content.stars.fails]
		RitualDef.CLOAK:
			return Lang.t("This dock vanishes from everybody's sight. Whoever comes within one tile of it finds it again.")
		RitualDef.RAZE:
			return Lang.t("Destroys the camp or nest you hold here for good: nobody gathers there any more, and the tile is free again. Takes the whole month.")
		RitualDef.TRAVEL:
			return Lang.t("The army steps into another world, at the same spot or the nearest open ground.")
		RitualDef.OPEN_WAY:
			var parts: PackedStringArray = PackedStringArray()
			for requirement: RequirementDef in ritual.requires:
				parts.append(requirement.describe(Game.content))
			var needs: String = Lang.t(" Needs you to %s.") % ", ".join(parts) if not parts.is_empty() else ""
			var once: String = Lang.t(" Can be cast only once.") if ritual.once else ""
			var world: WorldDef = Game.content.get_world(ritual.world)
			return Lang.t("Opens a rift here to %s.%s%s") % [world.name if world != null else ritual.world, needs, once]
	return ""
