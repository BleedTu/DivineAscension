class_name WorldInfo
extends ModalPanel
## What a world is, opened by right-clicking its planet in the world bar ([WorldBar]): its planet, where it lies,
## its description (data/worlds.json), the wild armies and sites left on it, and Ok.

## Called with a world index for its line of wilds ("Wilds left: 4"); "" for none.
var describe: Callable = Callable()


func open(world: int) -> void:
	if Game.core == null or world < 0 or world >= Game.core.state.worlds.size():
		return
	clear_body()
	var state: GameState = Game.core.state
	var def: WorldDef = Game.content.get_world(state.worlds[world].def_id)
	set_title(MapView.world_name(world))
	var head: HBoxContainer = HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	var picture: TextureRect = TextureRect.new()
	picture.texture = WorldPlanet.of(Game.content, state, world)
	picture.custom_minimum_size = Vector2(128, 128)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(picture)
	body.add_child(head)
	var lines: PackedStringArray = PackedStringArray()
	var where: String = WorldBar.place_of(world)
	if not where.is_empty():
		lines.append(where)
	if def != null and not def.description.is_empty():
		lines.append(def.description)
	if describe.is_valid():
		var extra: String = describe.call(world)
		if not extra.is_empty():
			lines.append(extra)
	var text: Label = Parchment.label("\n\n".join(lines))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(420, 0)
	body.add_child(Parchment.box(text))
	var ok: Button = ModalPanel.button(Lang.t("Ok"), close)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.custom_minimum_size = Vector2(120, 0)
	body.add_child(ok)
	visible = true
