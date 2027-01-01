class_name CommanderPanel
extends PanelContainer
## The top-right panel for the selected army: its commander's name, the command points its troops take up of its
## commanders' leadership ([Leadership]), and what it can do: open the ritual menu
## (Q), see and swap its troops (T) and see the commander's stats (I). For leaderless troops only the troops.
## With a way planned on the map ([member planned]), also go on along it (M). A builder ([Builders]) has a crew instead of
## troops, and can build in a region with people (V). On a tile with a way to another world (a gate, Skyreach Peak), also go through it (E); who can dive ([Depths]) goes
## beneath the sea and up again with the same key.

signal rituals_requested(army_id: int)
signal troops_requested(army_id: int)
signal stats_requested(army_id: int)
signal portal_requested(army_id: int)
signal build_requested(army_id: int)
signal move_requested(army_id: int)
## The army brings an NPC faction its lost treasure ([OfferRelicCommand]).
signal offer_requested(army_id: int)

var army_id: int = -1
## Whether a way is planned for the selected armies ([method MapView.has_route]); set before [method show_for].
var planned: bool = false
var _title: Label
var _leadership: Label
var _aboard: Label
var _captives: Label
var _rite: Label
## What its Deep Ones do to the people around them ([Hunger]): eat them, take them off.
var _hunger: HBoxContainer
var _eat: Button
var _take: Button
## How well fed the army is, when it is not simply well fed ([Provision]).
var _fed: Label
## How long the army can stay beneath the sea, when not for good.
var _air: Label
var _rituals: Button
var _troops: Button
var _stats: Button
var _portal: Button
var _feed: Button
var _cross: Button
var _hide: Button
var _build: Button
var _move: Button
var _offer: Button


func _ready() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(220, 0)
	add_child(column)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", Color(0.93, 0.86, 0.68))
	column.add_child(_title)
	_leadership = Label.new()
	_leadership.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leadership.add_theme_font_size_override("font_size", 13)
	_leadership.mouse_filter = Control.MOUSE_FILTER_PASS
	_leadership.tooltip_text = Lang.t("Command points the troops take up, of what the commanders can lead.")
	column.add_child(_leadership)
	_fed = Label.new()
	_fed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fed.add_theme_font_size_override("font_size", 13)
	_fed.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_fed)
	_air = Label.new()
	_air.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_air.add_theme_font_size_override("font_size", 13)
	_air.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_air)
	_aboard = Label.new()
	_aboard.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aboard.add_theme_font_size_override("font_size", 13)
	_aboard.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_aboard)
	_captives = Label.new()
	_captives.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_captives.add_theme_font_size_override("font_size", 13)
	_captives.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_captives)
	_rite = Label.new()
	_rite.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rite.add_theme_font_size_override("font_size", 13)
	_rite.add_theme_color_override("font_color", Color(0.9, 0.45, 0.4))
	_rite.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_rite)
	_hunger = HBoxContainer.new()
	_hunger.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_hunger)
	_eat = _order_icon("jaw")
	_take = _order_icon("slave")
	column.add_child(HSeparator.new())
	_move = _button(Lang.t("Move (M)"), func() -> void: move_requested.emit(army_id))
	_move.tooltip_text = ""
	column.add_child(_move)
	_rituals = _button(Lang.t("Rituals (Q)"), func() -> void: rituals_requested.emit(army_id))
	column.add_child(_rituals)
	_troops = _button(Lang.t("Troops (T)"), func() -> void: troops_requested.emit(army_id))
	column.add_child(_troops)
	_stats = _button(Lang.t("Stats (I)"), func() -> void: stats_requested.emit(army_id))
	column.add_child(_stats)
	_build = _button(Lang.t("Build (V)"), func() -> void: build_requested.emit(army_id))
	column.add_child(_build)
	_offer = _button("", func() -> void: offer_requested.emit(army_id))
	_offer.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	column.add_child(_offer)
	_portal = _button("", func() -> void: portal_requested.emit(army_id))
	column.add_child(_portal)
	_feed = _button("", func() -> void: Game.submit(LeviathanCommand.create(Game.core.state.current().id, LeviathanCommand.FEED, army_id)))
	column.add_child(_feed)
	_cross = _button("", func() -> void: Game.submit(LeviathanCommand.create(Game.core.state.current().id, LeviathanCommand.CROSS, army_id)))
	column.add_child(_cross)
	_hide = _button("", func() -> void:
		var town: SiteState = Infiltration.town_for(Game.content, Game.core.state, Game.core.state.get_army(army_id))
		if town != null:
			Game.submit(InfiltrateCommand.create(Game.core.state.current().id, InfiltrateCommand.ENTER, town.id, army_id)))
	column.add_child(_hide)
	visible = false


## Shows the panel for [param army] of the player in turn, or hides it.
func show_for(army: int) -> void:
	army_id = army
	var state: GameState = Game.core.state if Game.core != null else null
	var shown: ArmyState = state.get_army(army) if state != null else null
	if shown == null or shown.owner != state.current().id or state.is_over():
		visible = false
		return
	visible = true
	var leader: UnitState = shown.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	var led: bool = not shown.leaderless()
	_title.text = def.name if led and def != null else Lang.t("Leaderless troops (%d)") % shown.size()
	_leadership.visible = led
	var used: int = Leadership.used(Game.content, shown)
	var lead: int = Leadership.of(Game.content, shown)
	var builds: bool = Builders.leads(Game.content, shown)
	_leadership.text = Lang.t("Crew: %d workmen") % def.people if builds else Lang.t("Leadership %d / %d") % [used, lead]
	_leadership.tooltip_text = Lang.t("Cannot lead troops. The crew are free again where you dismiss the builder (Stats).") if builds \
		else Lang.t("Command points the troops take up, of what the commanders can lead.")
	_leadership.add_theme_color_override("font_color", Color(0.95, 0.55, 0.45) if used > lead else Color(0.8, 0.8, 0.78))
	var fed: int = Provision.fed_of(Game.content, shown)
	_fed.visible = fed != 100
	_fed.text = Lang.t("Well fed: %d%%") % fed
	_fed.tooltip_text = RegionInfo.fed_army_text(fed)
	_fed.add_theme_color_override("font_color", Color(0.95, 0.72, 0.42) if fed < 100 else Color(0.6, 0.85, 0.55))
	_show_air(state, shown)
	_show_aboard(state, shown)
	_captives.visible = not shown.captives.is_empty()
	_captives.text = Lang.t("Captives: %d / %d") % [Horde.count(shown.captives), Cult.room_of(Game.content, shown)]
	_captives.tooltip_text = Lang.t("Each soldier drags one along, a Slave Hulk holds 100. At a dock or pens of yours they are held when the month ends. Whoever beats this army sets them free.")
	_rite.visible = shown.rite != null
	if shown.rite != null:
		_rite.text = Lang.t("%s: %d move to go") % [Game.content.get_ritual(shown.rite.ritual).name, shown.rite.left]
		_rite.tooltip_text = RitualMenu.rite_going(shown)
	_show_hunger(state, shown)
	_move.visible = led and planned
	_move.text = Lang.t("Go on with the plans (M)") if shown.waits else Lang.t("Move (M)")
	_move.tooltip_text = Lang.t("This builder was sent away and waits. Now they go on with what is planned.") if shown.waits \
		else Lang.t("Go on along the way drawn on the map now, as far as this month's movement goes. When you end the turn, everyone with a way walks on by themselves.")
	_rituals.visible = led and not builds
	_troops.visible = not builds
	_stats.visible = led
	_rituals.disabled = not led or not has_rituals(state, shown)
	_rituals.tooltip_text = "" if not _rituals.disabled else Lang.t("This commander knows no rituals.")
	_build.visible = builds and LandWindow.has_people()
	var taker: PlayerState = Relics.taker(Game.content, state, shown) if led else null
	_offer.visible = taker != null
	if taker != null:
		var treasure: ItemDef = Game.content.get_item(Game.content.get_faction(taker.faction_id).relic.item)
		_offer.text = Lang.t("Offer the %s") % treasure.name
		_offer.tooltip_text = Lang.t("Give it back at the temple. You lose it for good, and %s are your friends, whatever was before.") % taker.name
	_show_leviathan(state, shown, led)
	var town: SiteState = Infiltration.town_for(Game.content, state, shown) if led else null
	_hide.visible = town != null
	if town != null:
		var refused: String = Infiltration.refusal(Game.content, state, shown, town)
		_hide.text = Lang.t("Hide in %s") % TownNames.of(Game.content, town)
		_hide.disabled = not refused.is_empty()
		_hide.tooltip_text = refused if not refused.is_empty() else Lang.t("He vanishes from the map and wins the town for the cult, month by month. Click on the town to see how far he is.")
	var way: WorldPos = way_out(state, shown)
	_portal.visible = way != null
	if way != null:
		var world: WorldDef = Game.content.get_world(state.worlds[way.world].def_id)
		_portal.text = Lang.t("Enter %s (E)") % (world.name if world != null else Lang.t("world %d") % (way.world + 1))
		_portal.disabled = shown.ap <= 0
		_portal.tooltip_text = Lang.t("No movement left this month.") if _portal.disabled else ""
		return
	var beyond: WorldPos = Depths.other_side(Game.content, state, shown.pos) if led and shown.attack_target == null else null
	if beyond == null:
		return
	var down: bool = state.worlds[beyond.world].above >= 0
	var why: String = Depths.refusal(Game.content, state, shown)
	_portal.visible = true
	_portal.text = Lang.t("Dive (E)") if down else Lang.t("Come up (E)")
	_portal.disabled = not why.is_empty()
	_portal.tooltip_text = why if not why.is_empty() else (Lang.t("Down into %s. It takes the whole month's movement.") if down
		else Lang.t("Up to %s. It takes the whole month's movement.")) % MapView.world_name(beyond.world)


## A small button for an order that holds until it is told otherwise.
func _order_icon(symbol: String) -> Button:
	var made: Button = Button.new()
	made.toggle_mode = true
	made.focus_mode = Control.FOCUS_NONE
	made.icon = PlaceholderArt.smooth_texture("ui", symbol)
	made.expand_icon = true
	made.custom_minimum_size = Vector2(44, 34)
	var chosen: StyleBoxFlat = StyleBoxFlat.new()
	chosen.bg_color = Color(0.32, 0.25, 0.12, 0.95)
	chosen.border_color = Color(0.95, 0.78, 0.4)
	chosen.set_border_width_all(2)
	chosen.set_corner_radius_all(4)
	chosen.set_content_margin_all(4)
	for look: String in ["pressed", "hover_pressed"]:
		made.add_theme_stylebox_override(look, chosen)
	made.pressed.connect(func() -> void: Game.submit(SetHungerCommand.create(Game.core.state.current().id, army_id, _eat.button_pressed, _take.button_pressed)))
	_hunger.add_child(made)
	return made


## Whether its Deep Ones eat the people here and take them off, and what a month of it brings.
func _show_hunger(state: GameState, army: ArmyState) -> void:
	_hunger.visible = Hunger.can_eat(Game.content, army)
	if not _hunger.visible:
		return
	var feast: RegionsDef.Feast = Game.content.regions.feast
	var why: String = Hunger.refusal(Game.content, state, army)
	_eat.set_pressed_no_signal(army.eats)
	_eat.modulate = Color.WHITE if army.eats else Color(1, 1, 1, 0.6)
	var eaten: int = Hunger.meal(Game.content, state, army) if why.is_empty() else 0
	_eat.tooltip_text = (Lang.t("They eat the people here (on).") if army.eats else Lang.t("They leave the people here alone. Click: they eat them.")) + "\n" \
		+ (why if not why.is_empty() else Lang.t("Each month here: %d people, that is %d food.") % [eaten, eaten * feast.food]) + "\n" \
		+ Lang.t("Deep Ones who eat heal %d%% of their health at once, and 1 hit point every round of a battle. Some people flee, and the others hate you: they are hard to rule for a long time.") % feast.heals
	_take.visible = Hunger.can_take(Game.content, state, army)
	_take.set_pressed_no_signal(army.takes)
	_take.modulate = Color.WHITE if army.takes else Color(1, 1, 1, 0.6)
	var hauled: Vector2i = Hunger.haul(Game.content, state, army) if why.is_empty() else Vector2i.ZERO
	_take.tooltip_text = (Lang.t("They take the people here captive (on).") if army.takes else Lang.t("They take nobody captive here. Click: they do.")) + "\n" \
		+ (why if not why.is_empty() else Lang.t("Each month here, as things stand: %d captives, and %d people flee.") % [hauled.x, hauled.y]) + "\n" \
		+ Lang.t("The more control of the region you have, the more they catch and the fewer flee. Your army brings control when it stays. Each soldier drags one along.")


## At the Leviathan: feeding it; beside it on the surface, or inside: going on or off.
func _show_leviathan(state: GameState, army: ArmyState, led: bool) -> void:
	var may: bool = led and state.leviathan != null and Leviathan.knows(state, army.owner)
	_feed.visible = may and Leviathan.is_at(state, army) and Leviathan.gifts_of(Game.content, army) > 0
	if _feed.visible:
		var why: String = Leviathan.feed_refusal(Game.content, state, army)
		var slaves: int = Leviathan.slaves_of(Game.content, army).size()
		_feed.text = Lang.t("Feed the Leviathan (%d)") % Leviathan.gifts_of(Game.content, army)
		_feed.disabled = not why.is_empty()
		_feed.tooltip_text = why if not why.is_empty() else (Lang.t("It eats all captives of this army.") if slaves == 0
			else Lang.t("It eats all captives and all %d slaves of this army. Your other slaves will hear of it, and rise up very soon.") % slaves)
	var inside: bool = may and Leviathan.is_up(state) and army.pos.equals(state.get_site(state.leviathan.throat).pos)
	_cross.visible = inside or (may and Leviathan.beside(Game.content, state, army))
	if _cross.visible:
		var why: String = Leviathan.cross_refusal(Game.content, state, army)
		_cross.text = Lang.t("Go ashore") if inside else Lang.t("Into the Leviathan")
		_cross.disabled = not why.is_empty()
		_cross.tooltip_text = why if not why.is_empty() else Lang.t("It takes the rest of the month. Ships stay behind.")


## How many months of air the army has left beneath the sea: of the one with the least.
func _show_air(state: GameState, army: ArmyState) -> void:
	var least: int = -1
	if Depths.sea_of(Game.content, state, army.pos.world) != null:
		for unit: UnitState in army.units:
			var left: int = Depths.air_left(Traits.fighting_def(Game.content, army, unit), unit)
			least = left if left >= 0 and (least < 0 or left < least) else least
	_air.visible = least >= 0
	_air.text = Lang.n("Air for %d more month", "Air for %d more months", least) % least if least > 0 else Lang.t("No air left: come up!")
	_air.tooltip_text = Lang.t("Afterwards they drown: they lose %d%% of their hit points every month until they come up.") % Depths.DROWNING
	_air.add_theme_color_override("font_color", Color(0.6, 0.85, 0.95) if least > 2 else Color(0.98, 0.62, 0.42))


## At sea: how many places the army takes and has on its ships, or how many of its player's soldiers there are in the water.
func _show_aboard(state: GameState, army: ArmyState) -> void:
	var places: int = Ships.places(Game.content, army)
	var needed: int = Ships.needs(Game.content, army)
	var spare: int = Ships.spare_at(Game.content, state, army.pos, army.owner)
	_aboard.visible = Ships.on_water(Game.content, state, army.pos) and (places > 0 or needed > 0)
	if not _aboard.visible:
		return
	if spare >= 0 and Cult.follows_light(Game.content, state, army):
		_aboard.text = Lang.t("Follows a light")
		_aboard.tooltip_text = Lang.t("The crew sees nothing but the light on the coast and does not sail on. Each month they may wake. If they do not, the ships are lost.")
		_aboard.add_theme_color_override("font_color", Color(0.98, 0.62, 0.42))
		return
	_aboard.text = Lang.t("Aboard: %d / %d") % [needed, places] if spare >= 0 else Lang.t("In the water: %d!") % -spare
	_aboard.tooltip_text = Lang.t("Places on the ships: one for each soldier, more for large beings. Who swims or flies needs none.") if spare >= 0 \
		else Lang.t("No ship has room for them. They lose %d%% of their health every month. Get ashore.") % Ships.DROWNING
	_aboard.add_theme_color_override("font_color", Color(0.6, 0.85, 0.95) if spare >= 0 else Color(0.98, 0.62, 0.42))


## Where the way on [param army]'s tile leads (its other end), or null when the tile has none.
static func way_out(state: GameState, army: ArmyState) -> WorldPos:
	var site: SiteState = state.site_at(army.pos)
	return site.link if site != null and site.link != null else null


## Whether the shown army stands on a way to another world and can still move (for the E key).
func has_portal_now() -> bool:
	return visible and _portal.visible and not _portal.disabled


## Whether there is a way to go on along (for the M key).
func has_move_now() -> bool:
	return visible and _move.visible


## Whether the shown army's commander has rituals to open (for the Q key).
func has_rituals_now() -> bool:
	return visible and not _rituals.disabled and _rituals.visible


## Whether the shown army has a commander (for the I key).
func has_leader_now() -> bool:
	return visible and _stats.visible


## Whether the commander of [param army] knows any ritual it may cast.
static func has_rituals(state: GameState, army: ArmyState) -> bool:
	var leader: UnitState = army.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	if def == null or army.leaderless():
		return false
	var player: PlayerState = state.players[army.owner]
	for ritual: RitualDef in Game.content.rituals_for(player.faction_id):
		if ritual.known_by(player) and (def.caster or ritual.any_commander):
			return true
	return false


func _button(text: String, action: Callable) -> Button:
	var made: Button = Button.new()
	made.text = text
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(action)
	return made
