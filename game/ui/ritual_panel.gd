class_name RitualPanel
extends PanelContainer
## Lists the rituals the selected army's commander can cast, with their cost and effect. A button is greyed out,
## with the reason as its tooltip, when the ritual cannot be cast now. Rituals hidden behind a secret the player
## has not learned are not listed. Hidden for armies that cannot cast.

var _list: VBoxContainer


func _ready() -> void:
	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(360, 0)
	add_child(_list)
	visible = false


## Shows the rituals for [param army_id] (or hides the panel).
func show_for(army_id: int) -> void:
	for child: Node in _list.get_children():
		child.queue_free()
	var state: GameState = Game.core.state if Game.core != null else null
	var army: ArmyState = state.get_army(army_id) if state != null else null
	var leader: UnitState = army.commander() if army != null else null
	var leader_def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	if army == null or army.owner != state.current().id or leader_def == null or state.is_over():
		visible = false
		return
	var player: PlayerState = state.players[army.owner]
	var rituals: Array[RitualDef] = []
	for ritual: RitualDef in Game.content.rituals_for(player.faction_id):
		if ritual.known_by(player) and (leader_def.caster or ritual.any_commander):
			rituals.append(ritual)
	if rituals.is_empty():
		visible = false
		return
	visible = true
	var title: Label = Label.new()
	title.text = "Rituals of the %s" % leader_def.name
	_list.add_child(title)
	for ritual: RitualDef in rituals:
		var command: CastRitualCommand = CastRitualCommand.create(player.id, army.id, ritual.id)
		var check: CommandResult = command.validate(Game.content, state)
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s  -  %s, %d move" % [ritual.name, Economy.describe(ritual.cost), ritual.ap]
		button.tooltip_text = describe(ritual) if check.ok else "%s\n%s" % [describe(ritual), check.reason]
		button.disabled = not check.ok
		button.pressed.connect(func() -> void: Game.submit(command))
		_list.add_child(button)


## What a ritual does, in a sentence.
static func describe(ritual: RitualDef) -> String:
	match ritual.kind:
		RitualDef.SUMMON:
			var unit: UnitDef = Game.content.get_unit(ritual.unit)
			return "Summons %d x %s into this army." % [ritual.count, unit.name if unit != null else ritual.unit]
		RitualDef.RAISE:
			var levy: UnitDef = Game.content.get_unit(ritual.unit)
			var parts: PackedStringArray = PackedStringArray()
			for site_id: String in ritual.counts:
				var site: SiteDef = Game.content.get_site(site_id)
				parts.append("%d at a %s" % [ritual.counts[site_id], (site.name if site != null else site_id).to_lower()])
			return "Raises %s into this army: %s." % [levy.name if levy != null else ritual.unit, ", ".join(parts)]
		RitualDef.HEAL:
			return "Heals every unit in this army to full health."
		RitualDef.GAIN:
			return "Gives %s." % Economy.describe(ritual.gain)
		RitualDef.ITEM:
			var item: ItemDef = Game.content.get_item(ritual.item)
			return "Gives this army %s." % (item.name if item != null else ritual.item)
		RitualDef.OPEN_WAY:
			var parts: PackedStringArray = PackedStringArray()
			for requirement: RequirementDef in ritual.requires:
				parts.append(requirement.describe(Game.content))
			var needs: String = " Needs you to %s." % ", ".join(parts) if not parts.is_empty() else ""
			var once: String = " Can be cast only once." if ritual.once else ""
			var world: WorldDef = Game.content.get_world(ritual.world)
			return "Opens a rift here to %s.%s%s" % [world.name if world != null else ritual.world, needs, once]
	return ""
