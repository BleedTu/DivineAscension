class_name SetSpellsCommand
extends Command
## Chooses which of a caster's known spells go into its spell slots, to be cast in its next battles. Costs
## nothing. Battles are fought at the end of the month, so a choice made during the month counts for them.

const TYPE: String = "set_spells"

var army_id: int = 0
var unit_id: int = 0
## Spell ids, in the order the caster tries them.
var spells: PackedStringArray = PackedStringArray()


static func create(player_id: int, army: int, unit: int, chosen: PackedStringArray) -> SetSpellsCommand:
	var command: SetSpellsCommand = SetSpellsCommand.new()
	command.player = player_id
	command.army_id = army
	command.unit_id = unit
	command.spells = chosen
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	var caster: UnitState = _caster(army)
	if caster == null:
		return CommandResult.refused(Lang.t("That unit is not in the army."))
	var def: UnitDef = content.get_unit(caster.def_id)
	if def == null or def.spells.is_empty():
		return CommandResult.refused(Lang.t("That unit knows no spells."))
	if spells.size() > def.spell_slots:
		return CommandResult.refused(Lang.t("It has only %d spell slots.") % def.spell_slots)
	var seen: Dictionary[String, bool] = {}
	for spell_id: String in spells:
		if def.known_spell(spell_id) == null:
			return CommandResult.refused(Lang.t("It does not know that spell."))
		if seen.has(spell_id):
			return CommandResult.refused(Lang.t("A spell can fill only one slot."))
		seen[spell_id] = true
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var caster: UnitState = _caster(state.get_army(army_id))
	caster.spells = spells.duplicate()
	caster.chose_spells = true
	return [GameEvent.make(GameEvent.SPELLS_CHOSEN, {"player": player, "army": army_id, "unit": unit_id,
		"spells": Array(spells)})]


func _caster(army: ArmyState) -> UnitState:
	for unit: UnitState in army.units:
		if unit.id == unit_id:
			return unit
	return null


func _fields() -> Dictionary:
	return {"army": army_id, "unit": unit_id, "spells": Array(spells)}


static func from_fields(data: Dictionary) -> SetSpellsCommand:
	return SetSpellsCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_int(data, "unit"),
		DictRead.get_string_array(data, "spells"))
