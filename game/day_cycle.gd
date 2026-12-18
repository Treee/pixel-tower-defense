class_name DayCycle
extends Node
## Time of day and the light it gives. The sun rises in the west, arcs across the north of the
## sky (so at noon it lights the map from the top) and sets in the east; at night the moon
## takes the same path. Emits [signal light_changed] every frame; main passes it to the GPU
## world's lighting pass. Runs on game time, so it stops while the game is paused.

## The light to use now: [param direction] toward the sun or moon (x east, y south, z up),
## [param light_color] with its strength in alpha, the [param ambient] sky light, and the
## buildings' [param glow] (strength in alpha; 0 by day), and [param night]: 0 by day to 1 at night.
signal light_changed(direction: Vector3, light_color: Color, ambient: Color, glow: Color, night: float)

## Game seconds for a whole day and night.
@export var day_length: float = 360.0
## 0 midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset. A run starts in the morning.
@export_range(0.0, 1.0) var time_of_day: float = 0.3
## How far the sun's path leans north: 0 = straight overhead at noon.
@export_range(0.0, 80.0) var sun_tilt_degrees: float = 35.0

@export_group("Colors")
@export var noon_sun: Color = Color(1.0, 0.96, 0.86)
@export var low_sun: Color = Color(1.0, 0.6, 0.35)
@export var sun_strength: float = 0.75
@export var moon: Color = Color(0.45, 0.55, 0.8)
@export var moon_strength: float = 0.4
@export var day_ambient: Color = Color(0.42, 0.42, 0.48)
@export var dusk_ambient: Color = Color(0.4, 0.3, 0.38)
@export var night_ambient: Color = Color(0.32, 0.36, 0.52)
## Buildings' own light at night: lights their bodies and pools on the ground around them.
@export var building_glow: Color = Color(1.0, 0.78, 0.5)
@export var glow_strength: float = 1.2


func _process(delta: float) -> void:
	time_of_day = fposmod(time_of_day + delta / day_length, 1.0)
	light_changed.emit(light_direction(time_of_day), light_color(time_of_day), ambient(time_of_day),
		glow(time_of_day), night_share(time_of_day))


## Toward the sun at time [param t] (below the horizon at night: z < 0).
func sun_direction(t: float) -> Vector3:
	var angle: float = (t - 0.25) * TAU # 0 at sunrise, PI at sunset.
	var tilt: float = deg_to_rad(sun_tilt_degrees)
	# x: west (-1) at sunrise to east (+1) at sunset; up and toward the north (-y) at noon.
	return Vector3(-cos(angle), -sin(angle) * sin(tilt), sin(angle) * cos(tilt))


## Toward whichever of the sun and moon is up.
func light_direction(t: float) -> Vector3:
	var sun: Vector3 = sun_direction(t)
	if sun.z >= 0.0:
		return sun
	# The moon follows the same path half a day later.
	return sun_direction(fposmod(t + 0.5, 1.0))


## How high the sun is: 1 at noon, 0 at the horizon, negative at night.
func sun_height(t: float) -> float:
	return sun_direction(t).z / cos(deg_to_rad(sun_tilt_degrees))


## The direct light's color, its strength in alpha. Fades out at the horizon, so the switch
## between sun and moon can't be seen.
func light_color(t: float) -> Color:
	var height: float = sun_height(t)
	if height >= 0.0:
		var sun: Color = low_sun.lerp(noon_sun, smoothstep(0.0, 0.5, height))
		sun.a = sun_strength * smoothstep(0.0, 0.15, height)
		return sun
	var night: Color = moon
	night.a = moon_strength * smoothstep(0.0, 0.15, -height)
	return night


## Sky light: day, a warm dusk around sunrise and sunset, and night.
func ambient(t: float) -> Color:
	var height: float = sun_height(t)
	var day: Color = dusk_ambient.lerp(day_ambient, smoothstep(0.0, 0.35, height))
	return night_ambient.lerp(day, smoothstep(-0.2, 0.05, height))


## The buildings' glow: off by day, rising through dusk to full strength at night.
func glow(t: float) -> Color:
	var color: Color = building_glow
	color.a = glow_strength * night_share(t)
	return color


## How far into the night it is: 0 by day, rising through dusk to 1 once the sun is down.
func night_share(t: float) -> float:
	return 1.0 - smoothstep(-0.05, 0.25, sun_height(t))
