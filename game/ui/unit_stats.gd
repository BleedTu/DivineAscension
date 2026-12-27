class_name UnitStats
extends ModalPanel
## A unit's stats window (for any unit: commanders from their panel, every unit on a battlefield by right
## click): its numbers (health, strength, morale, armour, ...), the items it wears, its weapons and battle
## spells, and its description. For a caster of yours, clicking a spell puts it into one of its spell slots or
## takes it out ([SetSpellsCommand]): only slotted spells are cast in battle.

## The player wants to change what this unit wears ([EquipmentWindow]).
signal equipment_requested(army_id: int, unit_id: int)

const SLOTTED_INK: Color = Color(0.25, 0.4, 0.15)

## Opens the equipment; null for a unit that is not the player's.
var _bag: Button


func _init() -> void:
	# One size for every unit; a long page scrolls.
	fixed_size = true


## U opens the equipment of the unit shown, when it is the player's.
func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if visible and _bag != null and is_instance_valid(_bag) and key != null and key.pressed and not key.echo and key.physical_keycode == KEY_U:
		_bag.pressed.emit()
		get_viewport().set_input_as_handled()
		return
	super(event)


## Shows unit [param unit_id] of army [param army_id] (its commander when [param unit_id] is 0).
func open(army_id: int, unit_id: int = 0) -> void:
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	var unit: UnitState = null
	if army != null:
		for candidate: UnitState in army.units:
			if candidate.id == unit_id or (unit_id == 0 and candidate.id == army.leader_id):
				unit = candidate
		if unit == null and not army.is_empty():
			unit = army.units[0]
	if unit == null:
		return
	var yours: bool = army.owner == Game.core.state.current().id
	var def: UnitDef = Traits.fighting_def(Game.content, army, unit, yours)
	# What others wear is secret, also the hit points it adds.
	var secret: bool = not yours and Onlook.wears(army, unit)
	_show(def, mini(unit.hp, def.hp) if secret else unit.hp, army, unit, Experience.level_of(Game.content, unit), secret)


## Shows a unit of kind [param def_id] with [param hp] hit points left, having [param traits] (all its trait ids, as a battle report lists them) at experience [param level]: for
## units that are not in the game's armies (a past battle, a site's garrison). [param secret]: it is not yours and wears something.
func show_unit(def_id: String, hp: int, traits: PackedStringArray = PackedStringArray(), level: int = 0, secret: bool = false) -> void:
	var def: UnitDef = Game.content.get_unit(def_id)
	if def != null:
		var shown: UnitDef = def.with_traits(Game.content.traits_of(traits), Game.content.weapons, Game.content.spells)
		shown = Experience.at_level(Game.content, shown, level)
		_show(shown, mini(hp, shown.hp) if secret else hp, null, null, level, secret)


func _show(def: UnitDef, hp: int, army: ArmyState, unit: UnitState, level: int, secret: bool = false) -> void:
	clear_body()
	if def == null:
		return
	_bag = null
	set_title(def.name)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	top.add_child(_numbers(def, hp))
	top.add_child(Parchment.portrait(def.id, 96.0))
	body.add_child(top)
	if secret:
		_add_secret()
	elif unit != null and army.owner == Game.core.state.current().id:
		_add_worn(army, unit)
	var timed: Dictionary[String, int] = {}
	if unit != null:
		timed = Traits.held(Game.content, army, unit)
	body.add_child(experience_label(def.id, unit.xp if unit != null else -1, level))
	var rite: String = RitualMenu.rite_text(Cult.of_army(Game.content, Game.core.state, army), unit) if army != null and army.owner == Game.core.state.current().id else ""
	if not rite.is_empty():
		body.add_child(Parchment.label(rite, Color(0.75, 0.72, 0.64)))
	if _is_leader(army, unit):
		var loyalty: int = Classes.loyalty_of(Game.content, unit)
		var loyal: Label = Parchment.label(Lang.t("Loyalty: %d%%") % loyalty, TraitIcon.BOON if loyalty >= Game.content.classes.loyalty_start else Color(0.95, 0.55, 0.45) if loyalty < Game.content.classes.loyalty_hired else Color(0.9, 0.85, 0.7))
		loyal.tooltip_text = Lang.t("The more loyal, the less likely to rebel. It follows the happiness of your leaders, a point a month.")
		loyal.mouse_filter = Control.MOUSE_FILTER_PASS
		body.add_child(loyal)
	body.add_child(_traits_row(def, timed))
	var resists: String = resist_text(def)
	if not resists.is_empty():
		body.add_child(Parchment.label(resists, Color(0.9, 0.85, 0.7)))
	body.add_child(Parchment.box(_table([Lang.t("Weapon"), Lang.t("Range"), Lang.t("Damage"), Lang.t("Type"), Lang.t("Special")], _weapon_rows(def), Lang.t("No weapons."))))
	_add_spells(def, army, unit)
	var text: Label = Parchment.label(def.description if not def.description.is_empty() else Lang.t("No description yet."),
		Color(0.88, 0.84, 0.74) if not def.description.is_empty() else Color(0.6, 0.57, 0.5))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(640, 0)
	body.add_child(text)
	if army != null and unit != null and Game.core != null and army.owner == Game.core.state.current().id:
		_add_dismiss(army, unit)
	footer.add_child(ModalPanel.exit_button(close))
	visible = true


## A bag that says the unit wears something, but not what.
func _add_secret() -> void:
	var sign_of: TextureRect = TileBar.icon("bag", 32.0, Color(1, 1, 1, 0.75))
	sign_of.tooltip_text = Lang.t("It wears something you cannot see. It may be stronger than its numbers here.")
	sign_of.mouse_filter = Control.MOUSE_FILTER_STOP
	sign_of.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body.add_child(sign_of)


## What the unit wears, as pictures; for the player's own, a bag to change it.
func _add_worn(army: ArmyState, unit: UnitState) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	if army.owner == Game.core.state.current().id and Items.can_wear(Game.content, Game.content.get_unit(unit.def_id)):
		var bag: Button = ModalPanel.button("", func() -> void: equipment_requested.emit(army.id, unit.id))
		bag.custom_minimum_size = Vector2(44, 40)
		bag.icon = PlaceholderArt.smooth_texture("ui", "bag")
		bag.expand_icon = true
		bag.tooltip_text = Lang.t("Equipment (U)")
		ModalPanel.solid(bag)
		line.add_child(bag)
		_bag = bag
	for slot: String in ItemDef.SLOTS:
		for item: ItemState in Items.worn(Game.content, army, unit.id, slot):
			line.add_child(ItemCell.create(ItemCell.Where.SHOWN, 40.0, item))
	if line.get_child_count() > 0:
		body.add_child(line)


## Whether [param unit] of [param army] is one of the player's leaders, who have a loyalty ([Classes]).
static func _is_leader(army: ArmyState, unit: UnitState) -> bool:
	if army == null or unit == null or Game.core == null or not Game.core.state.regions or army.owner != Game.core.state.current().id:
		return false
	return Classes.leaders_of(Game.content, Game.core.state, army.owner).has(unit)


## Buttons (in the footer) to send this unit home, or every crippled unit of its army (lasting wounds), for good.
func _add_dismiss(army: ArmyState, unit: UnitState) -> void:
	var row: HBoxContainer = footer
	if unit.id != army.leader_id:
		row.add_child(ModalPanel.button(Lang.t("Dismiss this unit"), _dismiss.bind(army.id, [unit.id] as Array[int])))
	elif Builders.leads(Game.content, army):
		var send: Button = ModalPanel.button(Lang.t("Dismiss builder and crew"), _dismiss.bind(army.id, [unit.id] as Array[int]))
		send.tooltip_text = Lang.t("%d people settle in the region where they stand.") % Game.content.get_unit(unit.def_id).people
		row.add_child(send)
	var crippled: Array[int] = []
	for hurt: UnitState in Wounds.wounded_units(army, Game.content, true):
		if hurt.id != army.leader_id:
			crippled.append(hurt.id)
	if not crippled.is_empty():
		var all_button: Button = ModalPanel.button(Lang.n("Dismiss the crippled (%d unit)", "Dismiss the crippled (%d units)",
			crippled.size()) % crippled.size(), _dismiss.bind(army.id, crippled))
		all_button.tooltip_text = Lang.t("Sends home every unit of this army with a lasting wound (not its commander).")
		row.add_child(all_button)


func _dismiss(army_id: int, unit_ids: Array[int]) -> void:
	if Game.submit(DismissUnitsCommand.create(Game.core.state.current().id, army_id, unit_ids)):
		close()


## The spells table: every known spell, the slotted ones marked. Yours can be changed by clicking.
func _add_spells(def: UnitDef, army: ArmyState, unit: UnitState) -> void:
	if def.spells.is_empty():
		body.add_child(Parchment.box(_table([Lang.t("Spells"), Lang.t("Level"), Lang.t("Range"), Lang.t("Special")], [], Lang.t("No spells."))))
		return
	var state: GameState = Game.core.state if Game.core != null else null
	var editable: bool = army != null and unit != null and state != null and not state.is_over() \
		and army.owner == state.current().id
	var slotted: PackedStringArray = PackedStringArray()
	if unit != null:
		for spell: SpellDef in unit.slotted(def):
			slotted.append(spell.id)
	else:
		for index: int in mini(def.spell_slots, def.spells.size()):
			slotted.append(def.spells[index].id)
	var hint: String = Lang.t("Spell slots: %d of %d used") % [slotted.size(), def.spell_slots]
	if editable:
		hint += Lang.t("  ·  click a spell to put it in a slot or take it out; only slotted spells are cast in battle")
	body.add_child(Parchment.label(hint, Color(0.9, 0.85, 0.7)))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 20)
	var headings: PackedStringArray = PackedStringArray([Lang.t("Slot"), Lang.t("Spell"), Lang.t("Level"), Lang.t("Range"), Lang.t("Damage"), Lang.t("Special")])
	var widths: PackedFloat32Array = PackedFloat32Array([60, 170, 50, 60, 70, 380])
	for index: int in headings.size():
		var heading: Label = Parchment.label(headings[index], Color(0.3, 0.2, 0.1), 17)
		heading.custom_minimum_size = Vector2(widths[index], 0)
		grid.add_child(heading)
	for spell: SpellDef in def.spells:
		var used: bool = slotted.has(spell.id)
		if editable:
			grid.add_child(ModalPanel.button("[x]" if used else "[  ]", _toggle.bind(army.id, unit.id, spell.id, slotted)))
		else:
			grid.add_child(Parchment.label(Lang.t("slot") if used else "", SLOTTED_INK))
		var ink: Color = SLOTTED_INK if used else Parchment.FADED_INK
		grid.add_child(Parchment.label(spell.name, ink))
		grid.add_child(Parchment.label(str(spell.level), ink))
		grid.add_child(Parchment.label(str(spell.reach) if spell.target != SpellDef.SELF else Lang.t("self"), ink))
		var damage: String = "%d-%d" % [spell.strike.damage_min, spell.strike.damage_max] if spell.deals_damage() else "-"
		grid.add_child(Parchment.label(damage, ink))
		var special: Label = Parchment.label(spell.describe(), ink, 14)
		special.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		special.custom_minimum_size = Vector2(380, 0)
		grid.add_child(special)
	body.add_child(Parchment.box(grid))


## Puts [param spell_id] into a slot of the caster, or takes it out, then shows the window again.
func _toggle(army_id: int, unit_id: int, spell_id: String, slotted: PackedStringArray) -> void:
	var chosen: PackedStringArray = slotted.duplicate()
	if chosen.has(spell_id):
		chosen.remove_at(chosen.find(spell_id))
	else:
		chosen.append(spell_id)
	if Game.submit(SetSpellsCommand.create(Game.core.state.current().id, army_id, unit_id, chosen)):
		open(army_id, unit_id)


func _numbers(def: UnitDef, hp: int) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 22)
	var light: Color = Color(0.9, 0.86, 0.76)
	var pairs: Array[Array] = [
		[Lang.t("Hit Points"), "%d/%d" % [hp, def.hp]], [Lang.t("Magic Resistance"), str(def.magic_resistance)],
		[Lang.t("Attack"), str(def.attack)], [Lang.t("Defense"), str(def.defense)],
		[Lang.t("Strength"), str(def.strength)], [Lang.t("Armor"), str(def.armor)],
		[Lang.t("Morale"), Lang.t("fearless") if def.morale >= UnitDef.FEARLESS else str(def.morale)], [Lang.t("Rank"), Lang.t(def.rank)],
		[Lang.t("Move"), str(def.move)], [Lang.t("Battle move"), str(def.battle_move)],
		[Lang.t("Size"), "%dx%d" % [def.size, def.size]], [Lang.t("Role"), _role(def)],
		[Lang.t("Crew"), str(def.people)] if def.builder else [Lang.t("Leadership"), str(def.leadership)] if def.commander else [Lang.t("Command points"), str(def.command_points)],
	]
	if def.commander:
		pairs.append([Lang.t("Command rank"), str(def.command_rank)])
	for pair: Array in pairs:
		var key: Label = Parchment.label(str(pair[0]), Color(0.75, 0.72, 0.64))
		var value: Label = Parchment.label(str(pair[1]), light)
		value.custom_minimum_size = Vector2(90, 0)
		grid.add_child(key)
		grid.add_child(value)
	return grid


## Its experience ([Experience]): its level and how far to the next ("Experienced · 23 / 65 experience to
## Battle-hardened"), only the level when [param xp] is not known (-1); hovering shows what its level adds.
static func experience_label(def_id: String, xp: int, level: int) -> Label:
	var kind: UnitDef = Game.content.get_unit(def_id)
	var levels: Array[ContentDB.ExperienceLevel] = Game.content.xp_levels
	var parts: PackedStringArray = PackedStringArray()
	var reached: ContentDB.ExperienceLevel = Experience.level_def(Game.content, level)
	parts.append(reached.name if reached != null else Lang.t("No experience level yet"))
	if xp >= 0 and kind != null:
		if level < levels.size():
			parts.append(Lang.t("%d / %d experience to %s") % [xp, Experience.needed(Game.content, kind, level + 1), levels[level].name])
		else:
			parts.append(Lang.t("%d experience") % xp)
	var label: Label = Parchment.label(Lang.t("Experience: %s") % " · ".join(parts),
		TraitIcon.BOON if reached != null else Color(0.75, 0.72, 0.64))
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	var lines: PackedStringArray = PackedStringArray([Lang.t("Units gain experience by surviving battles, killing enemies and dealing harm. Stronger units and commanders need more for each level.")])
	for index: int in levels.size():
		var step: ContentDB.ExperienceLevel = levels[index]
		var needs: String = (" (%d)" % Experience.needed(Game.content, kind, index + 1)) if kind != null else ""
		lines.append(Lang.t("%s%s: +%d%% hit points, attack, defense and strength, +%d morale") % [step.name, needs, step.percent, step.morale])
	label.tooltip_text = "\n".join(lines)
	return label


## Opens the full effects of trait [param trait_id] in the shown unit's trait row, as pressing its icon does.
func open_trait(trait_id: String) -> void:
	for icon: Node in find_children("*", "TraitIcon", true, false):
		var trait_icon: TraitIcon = icon as TraitIcon
		if trait_icon != null and trait_icon.trait_def.id == trait_id:
			trait_icon.button_pressed = true
			trait_icon.pressed.emit()


## The traits as a row of icons ([TraitIcon]): hovering one shows its name and description, pressing it opens
## its full effects below the row (pressing it again, or another, closes them).
static func _traits_row(def: UnitDef, timed: Dictionary[String, int]) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	var row: HFlowContainer = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	column.add_child(row)
	var details: PanelContainer = PanelContainer.new()
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = Color(0.12, 0.1, 0.08, 0.92)
	look.set_border_width_all(1)
	look.border_color = Color(0.45, 0.38, 0.26)
	look.set_content_margin_all(10)
	details.add_theme_stylebox_override("panel", look)
	details.visible = false
	column.add_child(details)
	row.add_child(Parchment.label(Lang.t("Traits"), Color(0.75, 0.72, 0.64)))
	if def.traits.is_empty():
		row.add_child(Parchment.label(Lang.t("none"), Color(0.6, 0.57, 0.5)))
	var icons: Array[TraitIcon] = []
	for trait_id: String in def.traits:
		var trait_def: TraitDef = Game.content.get_trait(trait_id)
		if trait_def == null:
			continue
		var icon: TraitIcon = TraitIcon.create(trait_def, timed[trait_id] if timed.has(trait_id) else Traits.FOREVER)
		icons.append(icon)
		row.add_child(icon)
	for icon: TraitIcon in icons:
		icon.pressed.connect(func() -> void:
			for other: TraitIcon in icons:
				if other != icon:
					other.set_pressed_no_signal(false)
					other.queue_redraw()
			details.visible = icon.button_pressed
			if icon.button_pressed:
				_fill_trait_details(details, icon.trait_def, icon.months))
	return column


## The full effects of [param trait_def] in [param details]: name, months left, description, what it changes.
static func _fill_trait_details(details: PanelContainer, trait_def: TraitDef, months: int) -> void:
	for old: Node in details.get_children():
		old.queue_free()
	var lines: VBoxContainer = VBoxContainer.new()
	lines.add_theme_constant_override("separation", 3)
	details.add_child(lines)
	var heading: String = trait_def.name
	if months > Traits.FOREVER:
		heading += "  " + Lang.n("(%d month left)", "(%d months left)", months) % months
	elif not trait_def.good:
		heading += "  " + Lang.t("(a flaw)")
	lines.add_child(Parchment.label(heading, TraitIcon.BOON if trait_def.good else TraitIcon.FLAW, 18))
	var text_color: Color = Color(0.88, 0.84, 0.74)
	if not trait_def.description.is_empty():
		var about: Label = Parchment.label(trait_def.description, text_color)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size = Vector2(600, 0)
		lines.add_child(about)
	for effect: String in trait_def.effect_lines(Game.content):
		var line: Label = Parchment.label("•  " + effect, Color(0.8, 0.77, 0.66), 15)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size = Vector2(600, 0)
		lines.add_child(line)


static func _role(def: UnitDef) -> String:
	if def.builder:
		return Lang.t("builder")
	if def.commander:
		return Lang.t("caster commander") if def.caster else Lang.t("commander")
	return Lang.t("troops")


static func _weapon_rows(def: UnitDef) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	for weapon: WeaponDef in def.weapons:
		var damage: String = "%d-%d" % [weapon.damage_min, weapon.damage_max]
		if weapon.attacks > 1:
			damage += " x%d" % weapon.attacks
		rows.append(PackedStringArray([weapon.name, str(weapon.reach), damage, DamageTypes.name_of(weapon.damage_type),
			weapon.describe()]))
	return rows


## "Resists: Fire 100%, Cold 25% · Weak to: Radiant 50%", or "" for a unit with no resistances.
static func resist_text(def: UnitDef) -> String:
	var strong: PackedStringArray = PackedStringArray()
	var weak: PackedStringArray = PackedStringArray()
	for type_id: String in DamageTypes.ALL:
		var value: int = def.resist_to(type_id)
		if value > 0:
			strong.append("%s %d%%" % [DamageTypes.name_of(type_id), value])
		elif value < 0:
			weak.append("%s %d%%" % [DamageTypes.name_of(type_id), -value])
	var parts: PackedStringArray = PackedStringArray()
	if not strong.is_empty():
		parts.append(Lang.t("Resists: ") + ", ".join(strong))
	if not weak.is_empty():
		parts.append(Lang.t("Weak to: ") + ", ".join(weak))
	return "   ·   ".join(parts)


static func _table(headings: PackedStringArray, rows: Array[PackedStringArray], empty: String) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = headings.size()
	grid.add_theme_constant_override("h_separation", 26)
	for index: int in headings.size():
		var heading: Label = Parchment.label(headings[index], Color(0.3, 0.2, 0.1), 17)
		heading.custom_minimum_size = Vector2(220 if index == 0 else (90 if index < headings.size() - 1 else 260), 0)
		grid.add_child(heading)
	for row: PackedStringArray in rows:
		for cell: String in row:
			grid.add_child(Parchment.label(cell))
	if rows.is_empty():
		grid.add_child(Parchment.label(empty, Parchment.FADED_INK))
		for _index: int in headings.size() - 1:
			grid.add_child(Control.new())
	return grid
