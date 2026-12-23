# DebugPanel

`game/ui/debug_panel.gd` · extends `CanvasLayer`

Lists the debug tools: debug keys (read live from the Input Map), switches for the world's debug settings, the time of day and a few cheats (Debug tab), the map builder (Map tab: MapTools) and the spawn controller (Spawns tab: SpawnTools). Opens with ~ (toggle_debug_panel). Only signals what the player picks; main applies it and hands the current values back through `show_settings()`.

## Signals

- `setting_changed(setting: StringName, value: Variant)`: A switch or the time slider changed: *setting* is one of the TOGGLES ids, &"time_of_day" (*value* a float, 0-1), &"bot_profile" (an index) or &"turret_element" (an ElementCatalog id); switches send a bool.
- `cheat_pressed(cheat: StringName)`: A cheat button was pressed: one of the CHEATS ids.

## Properties

- `@onready map_tools: MapTools = %Map`: The Map and Spawns tabs (main connects to their signals).
- `@onready spawn_tools: SpawnTools = %Spawns`

## Constants

- `KEYS: Array[Array]`: Keys listed: [action, what it does].
- `TOGGLES: Array[Array]`: Switches: [id, label]. Main maps each id to the setting it controls.
- `KEY_SYMBOLS: Dictionary[String, String]`: Key names shown as the symbol on the key.
- `TURRET_ELEMENTS: Array[Array]`: Elements the turret element picker offers: [ElementCatalog id, label], with charges that never run out; in play only a refinery's aura gives an element (roster step 3).
- `CHEATS: Array[Array]`: Cheat buttons: [id, label].

## Methods

- `toggle() -> void`
- `show_settings(values: Dictionary[StringName, Variant]) -> void`: Shows the current values (setting id → bool, plus &"time_of_day" → float, &"bot_profile" → index and &"turret_element" → ElementCatalog id) without emitting `setting_changed`.
- `static key_text(action: StringName) -> String`: The key bound to *action*, as the player's keyboard labels it.
- `static time_text(t: float) -> String`: A time of day (0-1, 0 = midnight) as a clock, e.g. "06:00".

## Private methods

`_ready`, `_add_bot_profiles`, `_add_turret_elements`, `_on_time_changed`, `_add_label`

## In scenes and resources

- `game/ui/debug_panel.tscn` node `.` (CanvasLayer)

## Uses

[BotPlayer](BotPlayer.md), [ElementCatalog](ElementCatalog.md), [MapTools](MapTools.md), [SpawnTools](SpawnTools.md)

## Used by

[Main](Main.md)

## Tested by

[test_debug_panel](test_debug_panel.md)
