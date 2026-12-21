class_name WorldPlanet
extends RefCounted
## A world's icon as a small planet: assets/worlds/<world id>.png when it exists, else a globe painted from the
## world's own map (each terrain's colour, the average of its art where it has some), lit from the upper left,
## with a rim in its sky's colour. Subworlds ([member WorldDef.subworld_of]) are drawn smaller: a world above its
## parent wears a pale ring of cloud over its top, a world beneath it a dark arc under its bottom.

const ART_KIND: String = "worlds"
## Pixels across a painted planet.
const SIDE: int = 96
## A subworld's planet, as a share of a world's.
const SUBWORLD_SCALE: float = 0.74
## Map samples across and down, smoothly scaled onto the globe.
const SAMPLES: int = 40

## Painted planets by world index, for the game they were painted for.
static var _made: Dictionary[int, Texture2D] = {}
static var _made_for: Object = null
static var _terrain_colours: Dictionary[String, Color] = {}


## The planet of world [param index] of the game running.
static func of(content: ContentDB, state: GameState, index: int) -> Texture2D:
	if _made_for != state:
		_made.clear()
		_made_for = state
	if _made.has(index):
		return _made[index]
	var map: WorldMap = state.worlds[index]
	var art: Texture2D = PlaceholderArt.texture(ART_KIND, map.def_id)
	_made[index] = art if art != null else ImageTexture.create_from_image(paint(content, map))
	return _made[index]


## The order of [param shown] (world indexes) in the world bar, left to right. The first world of its own stands in
## the middle, the others left or right of it ([member WorldDef.bar_side], else the side with fewer), outward in
## game order. A subworld stands beside its parent: one above it on its left, one beneath it on its right; a
## subworld whose parent is not shown stands as a world of its own.
static func bar_order(content: ContentDB, state: GameState, shown: Array[int]) -> Array[int]:
	var parent_of: Dictionary[int, int] = {}
	var tops: Array[int] = []
	for index: int in shown:
		var def: WorldDef = content.get_world(state.worlds[index].def_id)
		var parent: int = state.world_index_of(def.subworld_of) if def != null and not def.subworld_of.is_empty() else -1
		if parent >= 0 and shown.has(parent):
			parent_of[index] = parent
		else:
			tops.append(index)
	var groups: Dictionary[int, Array] = {}
	for top: int in tops:
		var above: Array[int] = []
		var beneath: Array[int] = []
		for index: int in shown:
			if parent_of.has(index) and parent_of[index] == top:
				var def: WorldDef = content.get_world(state.worlds[index].def_id)
				(above if def.layer == WorldDef.ABOVE else beneath).append(index)
		above.reverse()
		var group: Array[int] = above
		group.append(top)
		group.append_array(beneath)
		groups[top] = group
	var order: Array[int] = []
	if tops.is_empty():
		return order
	var left: Array[int] = []
	var right: Array[int] = []
	var left_size: int = 0
	var right_size: int = 0
	for top: int in tops.slice(1):
		var def: WorldDef = content.get_world(state.worlds[top].def_id)
		var side: String = def.bar_side if def != null else ""
		if side.is_empty():
			side = "left" if left_size < right_size else "right"
		if side == "left":
			left.append(top)
			left_size += groups[top].size()
		else:
			right.append(top)
			right_size += groups[top].size()
	left.reverse()
	for top: int in left:
		order.append_array(groups[top])
	order.append_array(groups[tops[0]])
	for top: int in right:
		order.append_array(groups[top])
	return order


## Forgets the planets painted (art read anew, or the map changed).
static func forget() -> void:
	_made.clear()
	_terrain_colours.clear()


## [param map] painted as a globe [constant SIDE] pixels across (smaller for a subworld).
static func paint(content: ContentDB, map: WorldMap) -> Image:
	var def: WorldDef = content.get_world(map.def_id)
	var look: WorldLook = def.look if def != null else WorldLook.new()
	var sub: bool = def != null and not def.subworld_of.is_empty()
	# The map in a few samples, so the globe shows its seas and lands, not single tiles.
	var grid: Image = Image.create_empty(SAMPLES, SAMPLES, false, Image.FORMAT_RGBA8)
	for sy: int in SAMPLES:
		for sx: int in SAMPLES:
			var cell: Vector2i = Vector2i(floori((sx + 0.5) * map.width / float(SAMPLES)), floori((sy + 0.5) * map.height / float(SAMPLES)))
			grid.set_pixel(sx, sy, _colour(content, map.terrain_at(cell), look))
	grid.resize(SAMPLES * 4, SAMPLES * 4, Image.INTERPOLATE_BILINEAR)
	var image: Image = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var radius: float = SIDE * 0.5 * (SUBWORLD_SCALE if sub else 0.9)
	var middle: Vector2 = Vector2(SIDE, SIDE) * 0.5
	var light: Vector3 = Vector3(-0.55, -0.6, 0.6).normalized()
	for y: int in SIDE:
		for x: int in SIDE:
			var at: Vector2 = (Vector2(x + 0.5, y + 0.5) - middle) / radius
			var reach: float = at.length()
			if reach > 1.05:
				continue
			var inside: float = clampf((1.0 - reach) * radius + 0.5, 0.0, 1.0)
			var flat: Vector2 = at.limit_length(1.0)
			var depth: float = sqrt(maxf(1.0 - flat.length_squared(), 0.0))
			# The front half of the globe shows most of the map, its edges squeezed toward the rim.
			var u: float = 0.5 + atan2(flat.x, depth) / PI * 0.95
			var v: float = 0.5 + asin(clampf(flat.y, -1.0, 1.0)) / PI * 0.95
			var ground: Color = grid.get_pixel(clampi(floori(u * grid.get_width()), 0, grid.get_width() - 1),
				clampi(floori(v * grid.get_height()), 0, grid.get_height() - 1))
			var normal: Vector3 = Vector3(flat.x, flat.y, depth)
			var shade: float = clampf(normal.dot(light), 0.0, 1.0) * 0.75 + 0.3
			var colour: Color = Color(ground.r * shade, ground.g * shade, ground.b * shade)
			# The sky's colour along the rim, like air seen edge-on.
			colour = colour.lerp(look.sky_bottom, pow(1.0 - depth, 3.0) * 0.7)
			colour.a = inside
			image.set_pixel(x, y, colour)
	if sub and def.layer == WorldDef.ABOVE:
		_arc(image, middle, radius * 1.18, PI * 1.12, PI * 1.88, Color(1, 1, 1, 0.85), radius * 0.16)
	elif sub:
		_arc(image, middle, radius * 1.18, PI * 0.12, PI * 0.88, Color(0.08, 0.04, 0.06, 0.9), radius * 0.16)
	return image


## The colour terrain [param terrain_id] shows on a planet: the average of its art, else its own colour; open sky
## shows the sky, cloud shows white.
static func _colour(content: ContentDB, terrain_id: String, look: WorldLook) -> Color:
	var terrain: TerrainDef = content.get_terrain(terrain_id)
	if terrain != null and terrain.cloud > 0.0:
		return Color(0.96, 0.97, 1.0)
	if terrain != null and terrain.see_through:
		return look.sky_top
	if _terrain_colours.has(terrain_id):
		return _terrain_colours[terrain_id]
	var colour: Color = terrain.color if terrain != null else Color.MAGENTA
	var ground: TerrainGround = TerrainGround.of_terrain(content, terrain_id)
	var art: Texture2D = ground.art if ground.art != null else (ground.variants[0] if not ground.variants.is_empty() else null)
	var picture: Image = null
	if art is CanvasTexture:
		var canvas: CanvasTexture = art
		picture = canvas.diffuse_texture.get_image() if canvas.diffuse_texture != null else null
	elif art != null:
		picture = art.get_image()
	if picture != null:
		picture = picture.duplicate()
		if picture.is_compressed():
			picture.decompress()
		picture.clear_mipmaps()
		picture.convert(Image.FORMAT_RGBA8)
		picture.resize(4, 4, Image.INTERPOLATE_BILINEAR)
		var total: Color = Color(0, 0, 0, 0)
		for py: int in 4:
			for px: int in 4:
				total += picture.get_pixel(px, py)
		colour = Color(total.r / 16.0, total.g / 16.0, total.b / 16.0)
	_terrain_colours[terrain_id] = colour
	return colour


## A soft arc around [param middle] from angle [param from] to [param to] (radians, clockwise from the right).
static func _arc(image: Image, middle: Vector2, radius: float, from: float, to: float, colour: Color, width: float) -> void:
	for y: int in image.get_height():
		for x: int in image.get_width():
			var offset: Vector2 = Vector2(x + 0.5, y + 0.5) - middle
			var angle: float = fposmod(offset.angle(), TAU)
			if angle < from or angle > to:
				continue
			var near: float = 1.0 - absf(offset.length() - radius) / (width * 0.5)
			if near <= 0.0:
				continue
			var fade: float = sin((angle - from) / (to - from) * PI)
			var under: Color = image.get_pixel(x, y)
			var alpha: float = colour.a * clampf(near * 1.5, 0.0, 1.0) * fade
			if under.a < 0.01:
				# Over nothing: the arc's own colour, not a blend with the empty pixel's black.
				image.set_pixel(x, y, Color(colour.r, colour.g, colour.b, alpha))
				continue
			image.set_pixel(x, y, Color(lerpf(under.r, colour.r, alpha), lerpf(under.g, colour.g, alpha), lerpf(under.b, colour.b, alpha),
				maxf(under.a, alpha)))
