class_name PopulationPage
extends VBoxContainer
## The page of the [EconomyWindow] about the classes of the player's people ([Classes]), for all their regions or one of
## them: a table with how many there are, how happy and rich they are, the tax they pay ([SetTaxCommand]) and how likely
## they are to rebel; below it all about the chosen class: what makes them as happy as they are, what they earn, and for
## the leaders each one's loyalty, for an empty throne who could take it ([ChooseRulerCommand]).

## The player looks at another class, or another region ([constant Classes.ALL] for all).
signal chosen(class_id: String, place: Vector2i)
signal judge_requested

## The columns: the class, how many, happiness, prosperity, loyalty, tax, its percent, rebellion.
const WIDTHS: PackedFloat32Array = [180.0, 70.0, 140.0, 120.0, 120.0, 130.0, 50.0, 120.0]
const SYMBOLS: Dictionary[String, String] = {"ruler": "crown", "leaders": "leader", "elites": "elite", "soldiers": "soldier",
	"commoners": "people", "slaves": "slave"}
const GOOD: Color = Color(0.36, 0.52, 0.24)
const FAIR: Color = Color(0.72, 0.56, 0.2)
const BAD: Color = Color(0.72, 0.24, 0.15)
const RICH: Color = Color(0.78, 0.6, 0.18)

## One class as the table shows it.
class Row:
	var kind: ClassesDef.Kind
	var people: int = 0
	## Whether they have happiness and own something: not the ruler, slaves or a class nobody belongs to.
	var feels: bool = false
	var happiness: int = 0
	## Where their happiness is going.
	var goal: int = 0
	var prosperity: int = 0
	## Percent; -1 for those who have none.
	var loyalty: int = -1
	## Hundredths of a percent, of several regions the worst; -1 for those who never rebel. And how much it moves a month.
	var rebellion: int = -1
	var pace: int = 0
	## Of several regions, the one where it is worst.
	var worst: Vector2i = Classes.ALL
	var reasons: Array[Classes.Reason] = []

## A bar as long as a value out of 100, with its number.
class Meter:
	extends Control
	var value: int = 0
	var text: String = ""
	var color: Color = GOOD

	static func make(of_value: int, told: String, tint: Color, tooltip: String) -> Meter:
		var made: Meter = Meter.new()
		made.value = of_value
		made.text = told
		made.color = tint
		made.tooltip_text = tooltip
		made.custom_minimum_size = Vector2(0, 20)
		made.mouse_filter = Control.MOUSE_FILTER_PASS
		return made

	func _draw() -> void:
		var bar: Rect2 = Rect2(0, 1, size.x - 10, size.y - 2)
		draw_rect(bar, Color(0.17, 0.12, 0.08, 0.16))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampi(value, 0, 100) / 100.0, bar.size.y)), Color(color, 0.75))
		draw_rect(bar, Color(0.17, 0.12, 0.08, 0.55), false, 1.0)
		var font: Font = get_theme_default_font()
		draw_string(font, Vector2(6, size.y - 5), text, HORIZONTAL_ALIGNMENT_LEFT, bar.size.x - 8, 14, Parchment.INK)

var class_id: String = ""
## The region shown (world, region), or [constant Classes.ALL].
var place: Vector2i = Classes.ALL
## The regions whose people obey the player.
var regions: Array[Vector2i] = []
var rows: Array[Row] = []


static func make(of_class: String, of_place: Vector2i) -> PopulationPage:
	var page: PopulationPage = PopulationPage.new()
	var player: PlayerState = Game.core.state.current()
	page.regions = Classes.regions_of(Game.content, Game.core.state, player.id)
	page.place = of_place if page.regions.has(of_place) else Classes.ALL
	# An empty throne comes first.
	page.class_id = of_class if not of_class.is_empty() else (ClassesDef.RULER if player.ruler == 0 else ClassesDef.COMMONERS)
	page.rows = page.look()
	page.add_theme_constant_override("separation", 4)
	page._build()
	return page


static func width() -> float:
	var wide: float = 16.0 + 8.0 * (WIDTHS.size() - 1)
	for column: float in WIDTHS:
		wide += column
	return wide


## Every class, from the top.
func look() -> Array[Row]:
	var found: Array[Row] = []
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var threats: Dictionary[Vector2i, PackedInt32Array] = Classes.threats(state)
	for id: String in ClassesDef.ORDER:
		var row: Row = Row.new()
		row.kind = Game.content.classes.of(player.faction_id, id)
		row.people = Classes.count(Game.content, state, player.id, id, place, regions)
		found.append(row)
		if row.people == 0 or id == ClassesDef.RULER:
			continue
		if id == ClassesDef.SLAVES:
			row.rebellion = Classes.mood_of(Game.content, state, player, id, Classes.ALL).rebellion
			row.pace = _slaves_pace()
			continue
		row.feels = true
		if id == ClassesDef.LEADERS or id == ClassesDef.SOLDIERS:
			var mood: ClassMood = Classes.mood_of(Game.content, state, player, id, Classes.ALL)
			row.happiness = mood.happiness
			row.prosperity = Classes.prosperity(row.kind, mood)
			row.rebellion = mood.rebellion
			row.pace = Classes.unrest(Game.content, mood.happiness, mood.loyalty if id == ClassesDef.SOLDIERS else 50, Rebellions.boldness(Game.content, state, player))
			row.reasons = Classes.reasons(Game.content, state, player, id, Classes.ALL, threats)
			row.loyalty = mood.loyalty
			for leader: UnitState in Classes.leaders_of(Game.content, state, player.id) if id == ClassesDef.LEADERS else ([] as Array[UnitState]):
				var risk: int = Classes.risk_of(Game.content, mood, leader)
				if risk > row.rebellion:
					row.rebellion = risk
					row.pace = Classes.unrest(Game.content, mood.happiness, Classes.loyalty_of(Game.content, leader), Rebellions.boldness(Game.content, state, player))
			if id == ClassesDef.LEADERS:
				row.loyalty = Classes.leaders_loyalty(Game.content, Classes.leaders_of(Game.content, state, player.id))
		else:
			_average(row, player, id, threats)
		row.goal = Classes.sum(row.reasons)
	return found


## Fills [param row] with how the people of the shown regions feel on average, by how many live in each.
func _average(row: Row, player: PlayerState, id: String, threats: Dictionary[Vector2i, PackedInt32Array]) -> void:
	var state: GameState = Game.core.state
	var weights: Dictionary[String, int] = {}
	var causes: PackedStringArray = PackedStringArray()
	var happiness: int = 0
	var prosperity: int = 0
	var loyalty: int = 0
	var rebellion: int = -1
	var shown: Array[Vector2i] = regions
	if place != Classes.ALL:
		shown = [place]
	for at: Vector2i in shown:
		var heads: int = Classes.count(Game.content, state, player.id, id, at, regions)
		if heads == 0:
			continue
		var mood: ClassMood = Classes.mood_of(Game.content, state, player, id, at)
		happiness += mood.happiness * heads
		prosperity += Classes.prosperity(row.kind, mood) * heads
		loyalty += mood.loyalty * heads
		if mood.rebellion > rebellion:
			rebellion = mood.rebellion
			row.pace = Classes.unrest(Game.content, mood.happiness, mood.loyalty, Rebellions.boldness(Game.content, state, player))
			row.worst = at
		for reason: Classes.Reason in Classes.reasons(Game.content, state, player, id, at, threats):
			if not weights.has(reason.cause):
				weights[reason.cause] = 0
				causes.append(reason.cause)
			weights[reason.cause] += reason.points * heads
	row.happiness = roundi(happiness / float(row.people))
	row.prosperity = roundi(prosperity / float(row.people))
	row.loyalty = roundi(loyalty / float(row.people))
	row.rebellion = rebellion
	for cause: String in causes:
		var points: int = roundi(weights[cause] / float(row.people))
		if points != 0:
			row.reasons.append(Classes.Reason.make(cause, points))


func _build() -> void:
	add_child(_summary())
	add_child(_picker())
	var table: VBoxContainer = VBoxContainer.new()
	table.add_theme_constant_override("separation", 0)
	table.add_child(_captions())
	for row: Row in rows:
		table.add_child(_line(row))
	add_child(table)
	var strangers: Dictionary[String, int] = Governance.strangers_of(Game.content, Game.core.state, Game.core.state.current())
	for race: String in strangers:
		add_child(_stranger_line(race, strangers[race]))
	var kin: Dictionary[String, int] = Governance.strangers_of(Game.content, Game.core.state, Game.core.state.current(), true)
	for race: String in kin:
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.add_child(TileBar.icon("people", 22.0))
		line.add_child(Parchment.label("%s: %d" % [RegionInfo.race_name(race), kin[race]]))
		line.add_child(TileBar.icon("crown", 20.0))
		line.add_child(Parchment.label(Lang.t("Kin by marriage")))
		line.mouse_filter = Control.MOUSE_FILTER_PASS
		line.tooltip_text = Lang.t("Their Queen married into your faction: they have every right and serve you gladly.")
		_add_caravans(line)
		add_child(line)
	add_child(HSeparator.new())
	for row: Row in rows:
		if row.kind.id == class_id:
			add_child(_about(row))


## One other race the player rules: how many obey, what they think of strangers, and how they live, as symbols to choose from
## ([SetStandingCommand]): each shows the highest they can become.
func _stranger_line(race: String, people: int) -> HBoxContainer:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var held: ClassesDef.Standing = Governance.standing_of(Game.content, player, race)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.add_child(TileBar.icon("people", 22.0))
	line.add_child(Parchment.label("%s: %d" % [RegionInfo.race_name(race), people]))
	for standing: ClassesDef.Standing in Game.content.classes.standings:
		var command: SetStandingCommand = SetStandingCommand.create(player.id, race, standing.id)
		var check: CommandResult = command.validate(Game.content, state)
		var pick: Button = Button.new()
		pick.custom_minimum_size = Vector2(36, 32)
		pick.focus_mode = Control.FOCUS_NONE
		pick.disabled = not check.ok
		var plate: StyleBoxFlat = StyleBoxFlat.new()
		plate.bg_color = Color(0.17, 0.12, 0.08, 0.3 if standing == held else 0.06)
		plate.border_color = Color(0.17, 0.12, 0.08, 0.9 if standing == held else 0.3)
		plate.set_border_width_all(2 if standing == held else 1)
		plate.set_corner_radius_all(4)
		for state_of: String in ["normal", "hover", "pressed", "disabled"]:
			pick.add_theme_stylebox_override(state_of, plate)
		var sign_of: Control = TileBar.icon(_standing_symbol(standing), 22.0)
		sign_of.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sign_of.modulate.a = 1.0 if check.ok or standing == held else 0.4
		var middle: CenterContainer = CenterContainer.new()
		middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		middle.add_child(sign_of)
		pick.add_child(middle)
		var tip: String = "%s: %s" % [standing.name, standing.description]
		if standing.minds > 0:
			tip += "\n" + Lang.t("Happiness -%d") % standing.minds
		pick.tooltip_text = tip if check.ok or standing == held else tip + "\n" + check.reason
		pick.pressed.connect(func() -> void: Game.submit(command))
		line.add_child(pick)
	line.add_child(Parchment.label(held.name))
	var opinion: int = Governance.opinion(Game.content, race, player)
	if opinion != 0:
		var minds: HBoxContainer = HBoxContainer.new()
		minds.mouse_filter = Control.MOUSE_FILTER_PASS
		minds.tooltip_text = Lang.t("What they think of being ruled by you: it stays, however well they live")
		minds.add_child(TileBar.icon("unhappy" if opinion < 0 else "happy", 20.0))
		minds.add_child(Parchment.label("%+d" % opinion, BAD if opinion < 0 else GOOD))
		line.add_child(minds)
	if Governance.loyal_elsewhere(Game.content, state, race, player):
		var crown: HBoxContainer = HBoxContainer.new()
		crown.mouse_filter = Control.MOUSE_FILTER_PASS
		crown.tooltip_text = Lang.t("Their own dynasty still stands, and their hearts are with it. Only when it has fallen will this end.")
		crown.add_child(TileBar.icon("crown", 20.0))
		crown.add_child(Parchment.label("-%d" % Game.content.classes.dynasty, BAD))
		line.add_child(crown)
	_add_caravans(line)
	return line


## Whether their towns send caravans for kelp, to switch with a click ([SetCaravansCommand]), and how long the kelp lasts where it is shortest.
func _add_caravans(line: HBoxContainer) -> void:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var faction: FactionDef = Caravans.served(Game.content, state, player)
	if faction == null:
		return
	var least: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		if faction.realm.fed.has(site.def_id) and site.larder != SiteState.NO_LARDER and (least == null or site.larder < least.larder):
			least = site
	var send: CheckButton = CheckButton.new()
	send.focus_mode = Control.FOCUS_NONE
	send.button_pressed = not player.no_caravans
	send.tooltip_text = Lang.t("Send caravans to the kelp farms. They are taken from the people of the towns, paid from your store, and swim by themselves: guard their way. While a town has kelp it needs no food from your store.")
	send.toggled.connect(func(on: bool) -> void: Game.submit(SetCaravansCommand.create(player.id, on)))
	line.add_child(TileBar.icon("gatherers", 22.0))
	line.add_child(send)
	if least != null:
		var months: int = maxi(least.larder, 0)
		var lasts: HBoxContainer = HBoxContainer.new()
		lasts.mouse_filter = Control.MOUSE_FILTER_PASS
		lasts.tooltip_text = Lang.n("%s has kelp for %d more month, the least of your towns.", "%s has kelp for %d more months, the least of your towns.", months) % [
			TownNames.of(Game.content, least), months]
		lasts.add_child(TileBar.icon("food", 20.0))
		lasts.add_child(Parchment.label("%d" % months, BAD if months <= Caravans.DESPERATE else Parchment.INK))
		line.add_child(lasts)


static func _standing_symbol(standing: ClassesDef.Standing) -> String:
	if standing.slaves:
		return SYMBOLS[ClassesDef.SLAVES]
	if standing.elites:
		return SYMBOLS[ClassesDef.ELITES]
	return SYMBOLS[ClassesDef.SOLDIERS] if standing.soldiers else "hammer"


## What the regions bring, what the people keep of it and what the soldiers cost.
func _summary() -> HBoxContainer:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var income: Dictionary[String, int] = Economy.income_of(Game.content, state, player.id)
	var purse: Classes.Purse = Classes.purse_of(Game.content, state, player)
	var kept: int = purse.leaders + purse.of(ClassesDef.COMMONERS) + purse.of(ClassesDef.ELITES)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.add_child(ResourceIcon.make(Classes.GOLD, 22.0))
	line.add_child(Parchment.label(Lang.t("You get %d gold a month, your people keep %s, your soldiers want %s") % [
		income[Classes.GOLD] if income.has(Classes.GOLD) else 0, gold(kept), gold(wages() * Classes.FINE)]))
	if player.paid < 100:
		line.add_child(Parchment.label(Lang.t("Last month they got only %d%%") % player.paid, BAD))
	return line


## Hundredths of gold the soldiers want each month after tax.
static func wages() -> int:
	var player: PlayerState = Game.core.state.current()
	return floori(Classes.wages_of(Game.content, Game.core.state, player.id) * (100 - Classes.tax_of(Game.content, player, ClassesDef.SOLDIERS)) / 100.0)


## Hundred thousandths of a gold piece as text: "2.5".
static func gold(fine: int) -> String:
	return String.num(fine / (100.0 * Classes.FINE), 1)


func _picker() -> OptionButton:
	var pick: OptionButton = OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pick.custom_minimum_size = Vector2(260, 0)
	pick.add_item(Lang.t("All your regions"))
	for index: int in regions.size():
		pick.add_item(RegionInfo.name_of(regions[index].x, regions[index].y))
		if regions[index] == place:
			pick.select(index + 1)
	pick.item_selected.connect(func(index: int) -> void: chosen.emit(class_id, regions[index - 1] if index > 0 else Classes.ALL))
	return pick


func _captions() -> HBoxContainer:
	var line: HBoxContainer = _columns()
	var words: PackedStringArray = [Lang.t("Class"), Lang.t("People"), Lang.t("Happiness"), Lang.t("Prosperity"), Lang.t("Loyalty"), Lang.t("Tax"), "", Lang.t("Rebellion")]
	var tips: PackedStringArray = ["", "", Lang.t("From taxes and needs. Below %d they work and multiply less, and may rebel.") % Game.content.classes.calm,
		Lang.t("How much they own, from the gold they keep each month."), Lang.t("Grows slowly while they live well. The more loyal, the slower rebellion grows."),
		Lang.t("The part of their share of the gold you take, or of the soldiers' wages."), "",
		Lang.t("It rises while they are unhappy. At 100% they rise up.")]
	for index: int in words.size():
		var word: Label = Parchment.label(words[index], Parchment.FADED_INK, 13)
		word.tooltip_text = tips[index]
		word.mouse_filter = Control.MOUSE_FILTER_PASS
		_put(line, word, index)
	return line


static func _columns() -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.custom_minimum_size = Vector2(0, 32)
	return line


static func _put(line: HBoxContainer, cell: Control, column: int) -> void:
	cell.custom_minimum_size.x = WIDTHS[column]
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(cell)


static func mood_color(happiness: int) -> Color:
	if happiness < Game.content.classes.calm:
		return BAD
	return FAIR if happiness < Game.content.classes.start else GOOD


## How the rebellion of [param row] moves, and when it is complete at this pace.
static func pace_text(row: Row) -> String:
	if row.rebellion == 0 and row.pace <= 0:
		return Lang.t("Nobody thinks of rebellion")
	if row.rebellion >= Classes.FULL_REBELLION:
		return _ready_text(row)
	if row.pace <= 0:
		return Lang.t("Rebellion falls by %s%% a month") % String.num(-row.pace / 100.0, 1)
	var months: int = Classes.months_left(row.rebellion, row.pace)
	return Lang.n("Rebellion grows by %s%% a month: complete in %d month", "Rebellion grows by %s%% a month: complete in %d months", months) % [String.num(row.pace / 100.0, 1), months]


## What happens now that the rebellion of [param row] is complete.
static func _ready_text(row: Row) -> String:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	if not Game.content.rebellions.kinds.has(row.kind.id):
		return Lang.t("They are ready to rise up")
	for rebels: PlayerState in Rebellions.all_against(state, player.id):
		if rebels.rebellion.class_id == row.kind.id and (not [ClassesDef.COMMONERS, ClassesDef.ELITES].has(row.kind.id) or rebels.rebellion.place == row.worst):
			return Lang.t("They are in open rebellion")
		if rebels.rebellion.class_id == ClassesDef.ELITES and row.kind.id == ClassesDef.ELITES:
			# One region of elites at a time.
			return Lang.t("They will rise up when another rebellion is over")
	var wait: int = Rebellions.may_break_out(Game.content, state, player.id)
	if wait < 0:
		return Lang.t("They will rise up when another rebellion is over")
	if wait > 0:
		return Lang.n("They rise up in %d month even if the other rebellion goes on", "They rise up in %d months even if the other rebellion goes on", wait) % wait
	var calm: int = player.calm_until - state.turn
	if calm > 0:
		return Lang.n("They will rise up when the calm is over, in %d month", "They will rise up when the calm is over, in %d months", calm) % calm
	return Lang.t("They rise up when this month ends")


## What the player promised the people who feel [param mood], and how long they have; "" for nothing.
static func promise_text(mood: ClassMood) -> String:
	var months: int = mood.promised - Game.core.state.turn
	if mood.promised <= 0:
		return ""
	return Lang.n("You promised to enlarge a building or settlement here: %d month left", "You promised to enlarge a building or settlement here: %d months left", months) % months


static func loyal_color(loyalty: int) -> Color:
	if loyalty > Game.content.classes.flee_from:
		return GOOD
	return FAIR if loyalty >= Game.content.classes.loyalty_back else BAD


func _line(row: Row) -> PanelContainer:
	var frame: PanelContainer = PanelContainer.new()
	var look_of: StyleBoxFlat = StyleBoxFlat.new()
	look_of.bg_color = Color(0.17, 0.12, 0.08, 0.13 if row.kind.id == class_id else 0.0)
	look_of.set_corner_radius_all(3)
	frame.add_theme_stylebox_override("panel", look_of)
	frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	frame.gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			chosen.emit(row.kind.id, place))
	var line: HBoxContainer = _columns()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title: HBoxContainer = HBoxContainer.new()
	title.add_theme_constant_override("separation", 8)
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.tooltip_text = row.kind.description
	title.add_child(TileBar.icon(SYMBOLS[row.kind.id], 24.0))
	title.add_child(Parchment.label(row.kind.name))
	_put(line, title, 0)
	if row.kind.id == ClassesDef.RULER:
		var ruler: UnitState = Classes.ruler_of(Game.core.state, Game.core.state.current().id)
		line.add_child(Parchment.label(unit_name(ruler) if ruler != null else Lang.t("The throne is empty: choose a ruler"), Parchment.INK if ruler != null else BAD))
		frame.add_child(line)
		return frame
	_put(line, Parchment.label("%d" % row.people if row.people > 0 else "–", Parchment.INK if row.people > 0 else Parchment.FADED_INK), 1)
	if row.feels:
		var next: int = Provision.toward(row.happiness, row.goal, row.kind.change)
		_put(line, Meter.make(row.happiness, "%d" % row.happiness if next == row.happiness else "%d → %d" % [row.happiness, next], mood_color(row.happiness),
			Lang.t("%d now, %d next month, going to %d") % [row.happiness, next, row.goal]), 2)
		_put(line, Meter.make(row.prosperity, "%d%%" % row.prosperity, RICH, Lang.t("How much they own, from the gold they keep each month.")), 3)
	else:
		_put(line, Control.new(), 2)
		_put(line, Control.new(), 3)
	if row.feels and row.loyalty >= 0:
		_put(line, Meter.make(row.loyalty, "%d%%" % row.loyalty, loyal_color(row.loyalty), Lang.t("Grows slowly while they live well. The more loyal, the slower rebellion grows.")), 4)
	else:
		_put(line, Control.new(), 4)
	_add_tax(line, row)
	if row.rebellion >= 0:
		_put(line, Meter.make(ceili(row.rebellion / 100.0), "%s%%" % String.num(row.rebellion / 100.0, 1), BAD, pace_text(row) + "\n" + Lang.t("It rises while they are unhappy. At 100% they rise up.")), 7)
	else:
		_put(line, Control.new(), 7)
	frame.add_child(line)
	return frame


func _add_tax(line: HBoxContainer, row: Row) -> void:
	if not ClassesDef.TAXED.has(row.kind.id):
		_put(line, Control.new(), 5)
		_put(line, Control.new(), 6)
		return
	var player: PlayerState = Game.core.state.current()
	var tax: int = Classes.tax_of(Game.content, player, row.kind.id)
	var percent: Label = Parchment.label("%d%%" % tax)
	var slider: HSlider = HSlider.new()
	slider.max_value = 100.0
	slider.step = 5.0
	slider.value = tax
	slider.scrollable = false
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = Lang.t("They accept %d%% in all your regions") % row.kind.fair
	slider.value_changed.connect(func(value: float) -> void: percent.text = "%d%%" % roundi(value))
	slider.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			Game.submit(SetTaxCommand.create(player.id, row.kind.id, roundi(slider.value))))
	_put(line, slider, 5)
	_put(line, percent, 6)


## Everything about one class.
func _about(row: Row) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	var told: Label = Parchment.label(row.kind.description, Parchment.FADED_INK, 14)
	told.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(told)
	var halves: HBoxContainer = HBoxContainer.new()
	halves.add_theme_constant_override("separation", 40)
	if row.feels:
		halves.add_child(_why(row))
	var facts: VBoxContainer = VBoxContainer.new()
	facts.custom_minimum_size = Vector2(480, 0)
	facts.add_theme_constant_override("separation", 3)
	match row.kind.id:
		ClassesDef.RULER:
			_add_throne(facts)
		ClassesDef.LEADERS:
			_add_leaders(facts, row)
		ClassesDef.SOLDIERS:
			_add_soldiers(facts, row)
		ClassesDef.SLAVES:
			_add_slaves(facts, row)
		_:
			_add_people(facts, row)
	if row.feels:
		_fact(facts, "rebellion", pace_text(row))
	halves.add_child(facts)
	column.add_child(halves)
	return column


## What weighs on them, in points of happiness.
func _why(row: Row) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(330, 0)
	column.add_theme_constant_override("separation", 1)
	column.add_child(Parchment.label(Lang.t("Why they are this happy"), Parchment.FADED_INK, 14))
	for reason: Classes.Reason in row.reasons:
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var points: Label = Parchment.label("%+d" % reason.points, GOOD if reason.points > 0 else BAD)
		points.custom_minimum_size = Vector2(38, 0)
		points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(points)
		line.add_child(Parchment.label(cause_text(reason)))
		column.add_child(line)
	column.add_child(Parchment.label(Lang.t("Goes to %d, at most %d a month") % [row.goal, row.kind.change] if row.goal != row.happiness else Lang.t("It stays as it is"), Parchment.FADED_INK, 14))
	return column


static func cause_text(reason: Classes.Reason) -> String:
	match reason.cause:
		Classes.START:
			return Lang.t("Peaceful life")
		Classes.TAX:
			return Lang.t("Low taxes") if reason.points > 0 else Lang.t("High taxes")
		Classes.HUNGER:
			return Lang.t("Hunger")
		Classes.PLENTY:
			return Lang.t("Plenty to eat")
		Classes.CROWDED:
			return Lang.t("Too crowded")
		Classes.UNPAID:
			return Lang.t("Wages not paid")
		Classes.ENEMIES:
			return Lang.t("Enemy armies in the region")
		Classes.NO_RULER:
			return Lang.t("Nobody rules")
		Classes.STRANGER:
			return Lang.t("Ruled by strangers") if reason.points < 0 else Lang.t("They like their rulers")
		Classes.STANDING:
			return Lang.t("Fewer rights than others")
		Classes.DYNASTY:
			return Lang.t("Their own dynasty still stands")
		Classes.EATEN:
			return Lang.t("Your Deep Ones ate of them (fades)")
		Classes.DEGRADED:
			return Lang.t("Their rights were taken (fades)")
		Classes.PURGED:
			return Lang.t("You had people killed (fades)")
		Classes.CONQUERED:
			return Lang.t("New masters (fades)")
		Classes.DEFEAT:
			return Lang.t("A lost battle (fades)")
		Classes.RULER_DEAD:
			return Lang.t("The ruler died (fades)")
	return reason.cause


static func loyalty_text(reason: Classes.Reason) -> String:
	match reason.cause:
		Classes.HAPPY:
			return Lang.t("a good life")
		Classes.RICH:
			return Lang.t("wealth")
		Classes.UNHAPPY:
			return Lang.t("unhappiness")
		Classes.STARVING:
			return Lang.t("starvation")
		Classes.UNPAID:
			return Lang.t("unpaid wages")
		Classes.HOMELESS:
			return Lang.t("no place to live")
	return reason.cause


static func unit_name(unit: UnitState) -> String:
	return Game.content.get_unit(unit.def_id).name.trim_suffix(" (placeholder)")


static func _fact(into: VBoxContainer, symbol: String, text: String) -> void:
	into.add_child(TileWindow.told(symbol, text))


func _add_throne(facts: VBoxContainer) -> void:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var ruler: UnitState = Classes.ruler_of(state, player.id)
	if ruler != null:
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		line.add_child(Parchment.portrait(ruler.def_id))
		var told: VBoxContainer = VBoxContainer.new()
		told.add_child(Parchment.label(unit_name(ruler)))
		told.add_child(Parchment.label(Lang.t("Level %d") % Experience.level_of(Game.content, ruler), Parchment.FADED_INK))
		line.add_child(told)
		facts.add_child(line)
		return
	var leaders: Array[UnitState] = Classes.leaders_of(Game.content, state, player.id)
	facts.add_child(Parchment.label(Lang.t("Who takes the throne? The new ruler stays the commander they are and learns none of the hero's rituals.") if not leaders.is_empty()
		else Lang.t("You have no leader who could take the throne. Find a new commander first."), BAD))
	if player.ruler != 0:
		return
	for leader: UnitState in leaders:
		var line: HBoxContainer = _leader_line(leader, Classes.mood_of(Game.content, state, player, ClassesDef.LEADERS, Classes.ALL))
		line.add_child(ModalPanel.button(Lang.t("Crown"), func() -> void: Game.submit(ChooseRulerCommand.create(player.id, leader.id))))
		facts.add_child(line)


func _leader_line(leader: UnitState, mood: ClassMood) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.add_child(Parchment.portrait(leader.def_id, 32.0))
	var called: Label = Parchment.label(Lang.t("%s, level %d") % [unit_name(leader), Experience.level_of(Game.content, leader)])
	called.custom_minimum_size = Vector2(180, 0)
	line.add_child(called)
	var loyalty: int = Classes.loyalty_of(Game.content, leader)
	var loyal: Meter = Meter.make(loyalty, Lang.t("Loyalty %d") % loyalty, mood_color(loyalty), Lang.t("The more loyal, the less likely to rebel. It follows the happiness of your leaders, a point a month."))
	loyal.custom_minimum_size = Vector2(120, 20)
	loyal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(loyal)
	var risk: int = Classes.risk_of(Game.content, mood, leader)
	line.add_child(Parchment.label(Lang.t("Rebellion %s%%") % String.num(risk / 100.0, 1), BAD if risk > 0 else Parchment.FADED_INK))
	return line


func _add_leaders(facts: VBoxContainer, row: Row) -> void:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	if not player.prisoners.is_empty():
		var judge: Button = ModalPanel.button(Lang.n("%d rebel leader is your prisoner: decide", "%d rebel leaders are your prisoners: decide", player.prisoners.size()) % player.prisoners.size(),
			func() -> void: judge_requested.emit())
		judge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		facts.add_child(judge)
	if row.people == 0:
		facts.add_child(Parchment.label(_elsewhere(row), Parchment.FADED_INK))
		return
	var purse: Classes.Purse = Classes.purse_of(Game.content, state, player)
	facts.add_child(_with_gold(Lang.t("They keep %s gold a month together and own %d: rebels hire men with it") % [gold(purse.leaders), Usurpers.wealth_of(Game.content, state, player)]))
	var mood: ClassMood = Classes.mood_of(Game.content, state, player, ClassesDef.LEADERS, Classes.ALL)
	for leader: UnitState in Classes.leaders_of(Game.content, state, player.id):
		facts.add_child(_leader_line(leader, mood))


static func _with_gold(text: String) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.add_child(ResourceIcon.make(Classes.GOLD, 18.0))
	line.add_child(Parchment.label(text))
	return line


## Why the table shows none of [param row].
func _elsewhere(row: Row) -> String:
	if place != Classes.ALL and (row.kind.id == ClassesDef.LEADERS or row.kind.id == ClassesDef.SOLDIERS):
		return Lang.t("They belong to no region: look at all your regions.")
	if regions.is_empty() and row.kind.id == ClassesDef.COMMONERS:
		return Lang.t("The people of no region obey you now: you need the most control of one, at least %d.") % Game.content.regions.people_obey
	return Lang.t("You have none.")


func _add_soldiers(facts: VBoxContainer, row: Row) -> void:
	if row.people == 0:
		facts.add_child(Parchment.label(_elsewhere(row), Parchment.FADED_INK))
		return
	facts.add_child(_with_gold(Lang.t("They want %s gold a month") % gold(wages() * Classes.FINE)))
	facts.add_child(_with_gold(Lang.t("They got %d%% of it last month") % Game.core.state.current().paid))
	var rules: ClassesDef = Game.content.classes
	_fact(facts, "soldier", Lang.t("%s gold for 10 soldiers, %s for 10 mercenaries; spirits, slaves and commanders want none") % [
		String.num(rules.wage_soldier / 10.0, 1), String.num(rules.wage_mercenary / 10.0, 1)])
	var player: PlayerState = Game.core.state.current()
	var causes: PackedStringArray = PackedStringArray()
	var moves: int = 0
	for reason: Classes.Reason in Classes.soldier_loyalty_reasons(Game.content, player, Classes.mood_of(Game.content, Game.core.state, player, ClassesDef.SOLDIERS, Classes.ALL)):
		causes.append(loyalty_text(reason))
		moves += reason.points
	_fact(facts, "loyal", Lang.t("Loyalty %+d a month: %s") % [moves, ", ".join(causes)] if not causes.is_empty() else Lang.t("Their loyalty stays as it is"))
	_fact(facts, "leader", Lang.t("If a commander rebels, %d%% of his troops follow him: fewer, the happier and the more loyal they are") % Usurpers.following(Game.content, player))


## How much rebellion grows a month among the player's slaves, in hundredths of a percent.
func _slaves_pace() -> int:
	var state: GameState = Game.core.state
	var in_regions: int = 0
	var outside: int = 0
	var people: int = 0
	for at: Vector2i in regions:
		in_regions += Classes.slaves_in(Game.content, state, at)
		outside += Classes.slaves_outside(Game.content, state, at)
		people += Housing.people_in(Game.content, state, at)
	var in_armies: int = Classes.count(Game.content, state, state.current().id, ClassesDef.SLAVES, Classes.ALL, [])
	return Classes.stir(Game.content, Classes.slave_share(in_regions, in_armies, people), floori(outside * 100.0 / maxi(in_regions + in_armies, 1)),
		Rebellions.boldness(Game.content, state, state.current()))


func _add_slaves(facts: VBoxContainer, row: Row) -> void:
	if row.people == 0:
		facts.add_child(Parchment.label(Lang.t("You have none."), Parchment.FADED_INK))
		return
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var in_regions: int = 0
	var outside: int = 0
	var people: int = 0
	for at: Vector2i in regions:
		in_regions += Classes.slaves_in(Game.content, state, at)
		outside += Classes.slaves_outside(Game.content, state, at)
		people += state.worlds[at.x].regions.list[at.y].residents() + Population.workers_in(Game.content, state, at.x, at.y)
	var in_armies: int = Classes.count(Game.content, state, player.id, ClassesDef.SLAVES, Classes.ALL, [])
	var share: int = Classes.slave_share(in_regions, in_armies, people)
	_fact(facts, "slave", Lang.t("%d%% of your people are slaves: %d in your regions, %d in your armies") % [share, in_regions, in_armies])
	_fact(facts, "rebellion", pace_text(row))
	if outside > 0:
		_fact(facts, "house", Lang.n("%d slave has no place to live: rebellion grows faster", "%d slaves have no place to live: rebellion grows faster", outside) % outside)
	_fact(facts, "hammer", Lang.t("At work they make %d%% of what others make. Slaves you dismiss from an army can work where they stand.") % Game.content.classes.slave_work)


func _add_people(facts: VBoxContainer, row: Row) -> void:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var rules: ClassesDef = Game.content.classes
	if row.people == 0:
		facts.add_child(Parchment.label(_elsewhere(row), Parchment.FADED_INK))
	else:
		var purse: Classes.Purse = Classes.purse_of(Game.content, state, player)
		var kept: int = purse.of(row.kind.id)
		if place != Classes.ALL:
			var here: Vector2i = purse.regions[place] if purse.regions.has(place) else Vector2i.ZERO
			kept = here.x if row.kind.id == ClassesDef.COMMONERS else here.y
		facts.add_child(_with_gold(Lang.t("They keep %s gold a month together") % gold(kept)))
	if not regions.is_empty():
		_add_room(facts)
	if place != Classes.ALL and row.people > 0:
		_add_loyalty(facts, row)
	if row.kind.id == ClassesDef.COMMONERS:
		if place != Classes.ALL:
			var promised: String = promise_text(Classes.mood_of(Game.content, state, player, ClassesDef.COMMONERS, place))
			if not promised.is_empty():
				_fact(facts, "hammer", promised)
			var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
			_fact(facts, "ration" if region.fed >= 100 else "hunger", RegionInfo.fed_text(region.fed).get_slice("\n", 0))
			_fact(facts, "hammer", Lang.t("They do %d%% of their work") % Classes.will_percent(Game.content, region))
			_fact(facts, "growth", Lang.t("%d%% of the usual births") % floori(Classes.growth_percent(Game.content, region) * Provision.growth_percent(region.fed) / 100.0
				* Housing.births_percent(Game.content, Housing.of(Game.content, state, place)) / 100.0))
		_fact(facts, "elite", Lang.t("From %d%% prosperity on they rise to elites, where a town or citadel stands") % rules.elite_from)
		if place == Classes.ALL:
			_add_least_happy(facts)
	elif place != Classes.ALL and row.people > 0:
		_fact(facts, "hammer", Lang.t("All work in the region makes %d%% more through them") % Classes.elite_bonus(Game.content, state, place.x, state.worlds[place.x].regions.list[place.y]))
		_fact(facts, "elite", Lang.t("%d supervise buildings; the region needs %d") % [row.people - Supervisors.idle(Game.content, state, place), Supervisors.wanted(Game.content, state, place)])


## What moves the loyalty of the people of the shown region, who would flee, and who came or left.
func _add_loyalty(facts: VBoxContainer, row: Row) -> void:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var mood: ClassMood = Classes.mood_of(Game.content, state, player, row.kind.id, place)
	var why: Array[Classes.Reason] = Classes.loyalty_reasons(Game.content, state, row.kind, mood, place)
	var causes: PackedStringArray = PackedStringArray()
	var moves: int = 0
	for reason: Classes.Reason in why:
		causes.append(loyalty_text(reason))
		moves += reason.points
	_fact(facts, "loyal", Lang.t("Loyalty %+d a month: %s") % [moves, ", ".join(causes)] if not why.is_empty() else Lang.t("Their loyalty stays as it is"))
	var share: int = Migration.flight_percent(Game.content, mood.loyalty)
	if regions.size() > 1:
		_fact(facts, "flag", Lang.t("If you lose this region, %d%% of them flee to your others") % share if share > 0
			else Lang.t("If you lose this region, they stay: only those above %d%% loyalty flee to you") % Game.content.classes.flee_from)
	var moved: int = state.worlds[place.x].regions.list[place.y].moved
	if moved != 0:
		_fact(facts, "moving", RegionInfo.moved_text(moved))


## How many places to live there are and how many are taken.
func _add_room(facts: VBoxContainer) -> void:
	var places: int = 0
	var taken: int = 0
	for at: Vector2i in regions:
		if place == Classes.ALL or place == at:
			var room: Housing.Room = Housing.of(Game.content, Game.core.state, at)
			places += room.places
			taken += room.needed()
	_fact(facts, "house", Lang.t("%d of %d places to live are taken") % [ceili(taken / 100.0), floori(places / 100.0)])


## The region whose commoners are the least happy, to look at with a click.
func _add_least_happy(facts: VBoxContainer) -> void:
	var state: GameState = Game.core.state
	var worst: Vector2i = Classes.ALL
	var least: int = 101
	for at: Vector2i in regions:
		var happiness: int = Classes.mood_of(Game.content, state, state.current(), ClassesDef.COMMONERS, at).happiness
		if happiness < least:
			least = happiness
			worst = at
	if regions.size() < 2:
		return
	var look_there: Button = ModalPanel.button(Lang.t("Least happy: %s (%d)") % [RegionInfo.name_of(worst.x, worst.y), least], func() -> void: chosen.emit(class_id, worst))
	look_there.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	facts.add_child(look_there)
