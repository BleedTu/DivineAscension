class_name UnitStats
extends ModalPanel
## A unit's stats window (for any unit: commanders from their panel, every unit on a battlefield by right
## click): its numbers (health, strength, morale, armour, ...), the items it wears, its weapons
## and spells in combat, and its description. Spells are not in the game yet, so that table stays empty.


## Shows unit [param unit_id] of army [param army_id] (its commander when [param unit_id] is 0).
func open(army_id: int, unit_id: int = 0) -> void:
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	var unit: UnitState = null
	if army != null:
		for candidate: UnitState in army.units:
			if candidate.id == unit_id or (unit_id == 0 and candidate.id == army.leader_id):
				unit = candidate
		if unit == null and not army.units.is_empty():
			unit = army.units[0]
	if unit == null:
		return
	var worn: PackedStringArray = PackedStringArray()
	for item: ItemState in army.items:
		var item_def: ItemDef = Game.content.get_item(item.def_id)
		if item.bearer == unit.id and item_def != null:
			worn.append(item_def.name)
	show_unit(unit.def_id, unit.hp, worn)


## Shows a unit of kind [param def_id] with [param hp] hit points left, wearing [param worn] (item names): for
## units that are not in the game's armies (a past battle, a site's garrison).
func show_unit(def_id: String, hp: int, worn: PackedStringArray = PackedStringArray()) -> void:
	clear_body()
	var def: UnitDef = Game.content.get_unit(def_id)
	if def == null:
		return
	set_title(def.name)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	top.add_child(_numbers(def, hp))
	top.add_child(Parchment.portrait(def.id, 96.0))
	body.add_child(top)
	if not worn.is_empty():
		body.add_child(Parchment.label("Wears: %s" % ", ".join(worn), Color(0.9, 0.85, 0.7)))
	var resists: String = resist_text(def)
	if not resists.is_empty():
		body.add_child(Parchment.label(resists, Color(0.9, 0.85, 0.7)))
	body.add_child(Parchment.box(_table(["Weapon", "Range", "Damage", "Type", "Special"], _weapon_rows(def), "No weapons.")))
	body.add_child(Parchment.box(_table(["Spells", "Level", "Range", "Special"], [], "No spells yet.")))
	var text: Label = Parchment.label(def.description if not def.description.is_empty() else "No description yet.",
		Color(0.88, 0.84, 0.74) if not def.description.is_empty() else Color(0.6, 0.57, 0.5))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(640, 0)
	body.add_child(text)
	var exit: Button = ModalPanel.button("Exit (Esc)", close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)
	visible = true


func _numbers(def: UnitDef, hp: int) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 22)
	var light: Color = Color(0.9, 0.86, 0.76)
	var pairs: Array[Array] = [
		["Hit Points", "%d/%d" % [hp, def.hp]], ["Magic Resistance", str(def.magic_resistance)],
		["Attack", str(def.attack)], ["Defense", str(def.defense)],
		["Strength", str(def.strength)], ["Armor", str(def.armor)],
		["Morale", "fearless" if def.morale >= UnitDef.FEARLESS else str(def.morale)], ["Rank", def.rank],
		["Move", str(def.move)], ["Battle move", str(def.battle_move)],
		["Size", "%dx%d" % [def.size, def.size]], ["Role", _role(def)],
	]
	for pair: Array in pairs:
		var key: Label = Parchment.label(str(pair[0]), Color(0.75, 0.72, 0.64))
		var value: Label = Parchment.label(str(pair[1]), light)
		value.custom_minimum_size = Vector2(90, 0)
		grid.add_child(key)
		grid.add_child(value)
	return grid


static func _role(def: UnitDef) -> String:
	if def.commander:
		return "caster commander" if def.caster else "commander"
	return "troops"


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
		parts.append("Resists: " + ", ".join(strong))
	if not weak.is_empty():
		parts.append("Weak to: " + ", ".join(weak))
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
