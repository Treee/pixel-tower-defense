# DayCycle

`game/day_cycle.gd` · extends `Node`

Time of day and the light it gives. The sun rises in the west, arcs across the north of the sky (so at noon it lights the map from the top) and sets in the east; at night the moon takes the same path. Emits `light_changed` every frame; main passes it to the GPU world's lighting pass. Runs on game time, so it stops while the game is paused.

## Signals

- `light_changed(direction: Vector3, light_color: Color, ambient: Color, glow: Color, night: float)`: The light to use now: *direction* toward the sun or moon (x east, y south, z up), *light_color* with its strength in alpha, the *ambient* sky light, and the buildings' *glow* (strength in alpha; 0 by day), and *night*: 0 by day to 1 at night.

## Properties

- `@export day_length: float = 360.0`: Game seconds for a whole day and night.
- `@export_range(0.0, 1.0) time_of_day: float = 0.3`: 0 midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset. A run starts in the morning.
- `@export_range(0.0, 80.0) sun_tilt_degrees: float = 35.0`: How far the sun's path leans north: 0 = straight overhead at noon.
- `@export noon_sun: Color = Color(1.0, 0.96, 0.86)`
- `@export low_sun: Color = Color(1.0, 0.6, 0.35)`
- `@export sun_strength: float = 0.75`
- `@export moon: Color = Color(0.45, 0.55, 0.8)`
- `@export moon_strength: float = 0.4`
- `@export day_ambient: Color = Color(0.42, 0.42, 0.48)`
- `@export dusk_ambient: Color = Color(0.4, 0.3, 0.38)`
- `@export night_ambient: Color = Color(0.32, 0.36, 0.52)`
- `@export building_glow: Color = Color(1.0, 0.78, 0.5)`: Buildings' own light at night: lights their bodies and pools on the ground around them.
- `@export glow_strength: float = 1.2`

## Methods

- `sun_direction(t: float) -> Vector3`: Toward the sun at time *t* (below the horizon at night: z < 0).
- `light_direction(t: float) -> Vector3`: Toward whichever of the sun and moon is up.
- `sun_height(t: float) -> float`: How high the sun is: 1 at noon, 0 at the horizon, negative at night.
- `light_color(t: float) -> Color`: The direct light's color, its strength in alpha. Fades out at the horizon, so the switch between sun and moon can't be seen.
- `ambient(t: float) -> Color`: Sky light: day, a warm dusk around sunrise and sunset, and night.
- `glow(t: float) -> Color`: The buildings' glow: off by day, rising through dusk to full strength at night.
- `night_share(t: float) -> float`: How far into the night it is: 0 by day, rising through dusk to 1 once the sun is down.

## Private methods

`_process`

## In scenes and resources

- `game/main.tscn` node `DayCycle` (Node)

## Used by

[Main](Main.md)

## Tested by

[test_day_cycle](test_day_cycle.md)
