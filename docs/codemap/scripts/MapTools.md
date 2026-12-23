# MapTools

`game/ui/map_tools.gd` · extends `ScrollContainer`

The debug panel's Map tab: generator settings for a new map (layout, seed, sizes), presets of them, the paint brush, and saved maps. Only signals; main restarts the run on the new map, switches the brush and saves or loads maps.

## Signals

- `new_map_requested(terrain: TerrainSettings, map_seed: int, hollow: float)`: Start a new run on a map made from *terrain*, *map_seed* and *hollow*.
- `paint_changed(on: bool, material: int, radius: int)`: The brush was switched on or off, or its material or size changed. *material* is the PixelMaterial id plus any pile units × 256, with the force bit (paints over bedrock).
- `map_save_requested(path: String)`: Save the current world to *path* / start a new run on the map saved there.
- `map_load_requested(path: String)`

## Constants

- `CAVES: int = -1`: The underground world's entry in LAYOUTS (TerrainSettings.caves) and the surface world's (TerrainSettings.surface_biomes).
- `LAYOUTS: Array[Array]`: Layouts: [label, tunnel count] (0 tunnels = Open: no cocoon; CAVES = the underground world; SURFACE = the surface world with biomes).
- `MATERIALS: Array[Array]`: Brush materials: [label, material value]. Piles carry their units in bits 8-15, acid its life.
- `FORCE: int = 1 << 30`: Paint bit: may paint over bedrock (PAINT_FORCE in common.glslinc).
- `DEFAULT_COCOON: float = 0.8`: Cocoon size used when switching from Open back to a cocoon layout.

Also: `SURFACE: int = -2`, `PRESET_FOLDER: String = "user://map_presets"`

## Methods

- `show_map(terrain: TerrainSettings, map_seed: int, hollow: float) -> void`: Shows the map being played: *terrain* (copied, so edits don't touch it), its seed and hollow radius.
- `stop_tools() -> void`: Switches the brush off (when the panel closes).
- `edited_terrain() -> TerrainSettings`: Settings for a new map: the edited copy with this tab's values.
- `show_status(text: String) -> void`: Shows a message under the buttons (main reports saves this way).

## Private methods

`_ready`, `_show_terrain`, `_on_layout_selected`, `_refresh_labels`, `_on_new_map`, `_emit_paint`, `_on_save_preset`, `_on_load_preset`, `_on_save_map`, `_on_load_map`, `_refresh_lists`, `_list_files`, `_fill_list`

## In scenes and resources

- `game/ui/map_tools.tscn` node `.` (ScrollContainer)

## Uses

[MapFile](MapFile.md), [PixelMaterial](PixelMaterial.md), [TerrainSettings](TerrainSettings.md)

## Used by

[DebugPanel](DebugPanel.md), [Main](Main.md)
