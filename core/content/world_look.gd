class_name WorldLook
extends RefCounted
## How a world looks around and over its map: the sky behind it and the light on it ("look" in
## data/worlds.json). Only the game's drawing reads it; no rule does.
##
## sky: top and bottom = the sky's colours from the top of the screen to the bottom; clouds = the colour of the
## clouds drifting far below the map, cloud_amount = 0 (none) to 1 (overcast); sparks = 0 to 1, specks
## rising through the sky (embers in Hell, dust underground), spark_color their colour; haze = 0 to 1, how much
## of the sky's lower colour veils the world seen below this one (see [member WorldDef.below]).
## light: tint = colour the map's light is multiplied with (white = unchanged); brightness, saturation and
## contrast = 1 unchanged; shadows = 0 to 1, how dark the shadows of passing clouds fall on the map; glow =
## how strongly glowing terrain and lit sites shine (0 none, 1 strong, for dark worlds).
## night: the same light fields, used instead of light while night falls (a ritual's doing; the default is
## always day). A world without night uses a cool, dark moonlight.

## The sky behind the map.
var sky_top: Color = Color(0.36, 0.55, 0.78)
var sky_bottom: Color = Color(0.68, 0.8, 0.92)
var clouds: Color = Color(1, 1, 1)
var cloud_amount: float = 0.4
var sparks: float = 0.0
var spark_color: Color = Color(1.0, 0.6, 0.25)
var haze: float = 0.0
var light: Light = Light.new()
var night: Light = null


## Light on the map at one time of day.
class Light:
	var tint: Color = Color.WHITE
	var brightness: float = 1.0
	var saturation: float = 1.0
	var contrast: float = 1.0
	var shadows: float = 0.0
	var glow: float = 0.0

	static func from_dict(data: Dictionary, base: Light) -> Light:
		var made: Light = Light.new()
		made.tint = Color.from_string(DictRead.get_string(data, "tint"), base.tint)
		made.brightness = DictRead.get_float(data, "brightness", base.brightness)
		made.saturation = DictRead.get_float(data, "saturation", base.saturation)
		made.contrast = DictRead.get_float(data, "contrast", base.contrast)
		made.shadows = clampf(DictRead.get_float(data, "shadows", base.shadows), 0.0, 1.0)
		made.glow = maxf(DictRead.get_float(data, "glow", base.glow), 0.0)
		return made


## The night used when a world names none: cool, dark moonlight in which lit sites stand out.
static func moonlight() -> Light:
	var moon: Light = Light.new()
	moon.tint = Color(0.62, 0.7, 0.95)
	moon.brightness = 0.55
	moon.saturation = 0.6
	moon.contrast = 1.05
	moon.shadows = 0.0
	moon.glow = 1.0
	return moon


## The light at night: the world's own, or [method moonlight].
func night_light() -> Light:
	return night if night != null else moonlight()


static func from_dict(data: Dictionary) -> WorldLook:
	var look: WorldLook = WorldLook.new()
	var sky: Dictionary = DictRead.get_dict(data, "sky")
	look.sky_top = Color.from_string(DictRead.get_string(sky, "top"), look.sky_top)
	look.sky_bottom = Color.from_string(DictRead.get_string(sky, "bottom"), look.sky_bottom)
	look.clouds = Color.from_string(DictRead.get_string(sky, "clouds"), look.clouds)
	look.cloud_amount = clampf(DictRead.get_float(sky, "cloud_amount", look.cloud_amount), 0.0, 1.0)
	look.sparks = clampf(DictRead.get_float(sky, "sparks", look.sparks), 0.0, 1.0)
	look.spark_color = Color.from_string(DictRead.get_string(sky, "spark_color"), look.spark_color)
	look.haze = clampf(DictRead.get_float(sky, "haze", look.haze), 0.0, 1.0)
	look.light = Light.from_dict(DictRead.get_dict(data, "light"), Light.new())
	if data.has("night"):
		look.night = Light.from_dict(DictRead.get_dict(data, "night"), moonlight())
	return look
