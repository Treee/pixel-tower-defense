# ElementCatalog

`game/data/element_catalog.gd` · extends `RefCounted`

Elemental affinities an enemy variant can roll (shown by its color). Each element resists one damage type, is weak to another and has one effect. Damage types are what the turrets deal: the gun hits (bludgeon), the railgun pierces, the mortar blasts (and sets fires), the pulse damages everything in an area.

## Constants

- `POISON: int = 5`: Turret ammo only (EL_POISON in common.glslinc): enemies don't roll it, so it has no NAMES entry.
- `AMMO: Array[int] = [FIRE, FROST, ELECTRIC, ACID, POISON]`: Elements a refinery can make into ammo (user, 2026-12-21: the player picks one per refinery).
- `AMMO_NAMES: Array[String]`: Ammo names and colors by element id (Electric is "Lightning" as ammo; Poison is ammo only).
- `AMMO_EFFECTS: Array[String]`: What each ammo does to an enemy it hits, by element id.
- `BLUDGEON: int = 0`: Damage types, in the order of RESIST's columns (and the GPU variant's resist vec4).
- `RESISTED: float = 0.5`: Damage taken by a resisted type, and by the type an element is weak to.
- `RESIST: Array[Vector4]`: Damage taken per damage type (bludgeon, pierce, blast, area).
- `FIRE_DAMAGE: Array[float] = [1.0, 0.0, WEAK, 1.0, 1.0]`: Damage taken from standing in fire (fire mobs are immune; frost burns like blast).

Also: `NONE: int = 0`, `FIRE: int = 1`, `FROST: int = 2`, `ELECTRIC: int = 3`, `ACID: int = 4`, `AMMO_COLORS: Array[Color]`, `PIERCE: int = 1`, `BLAST: int = 2`, `AREA: int = 3`, `WEAK: float = 1.5`, `NAMES: Array[String] = ["", "Fire", "Frost", "Electric", "Acid"]`, `COLORS: Array[Color]`, `DESCRIPTIONS: Array[String]`

## Methods

- `static count() -> int`

## Used by

[BuildController](BuildController.md), [BuildingCatalog](BuildingCatalog.md), [Buildings](Buildings.md), [DebugPanel](DebugPanel.md), [DenDirector](DenDirector.md), [EnemyVariant](EnemyVariant.md), [GpuWorld](GpuWorld.md), [HordeLayer](HordeLayer.md), [Inspector](Inspector.md), [Main](Main.md), [WaveDirector](WaveDirector.md)

## Tested by

[ScenarioTest](ScenarioTest.md), [test_beam_scenarios](test_beam_scenarios.md), [test_boss_scenarios](test_boss_scenarios.md), [test_building_damage](test_building_damage.md), [test_cave_scenarios](test_cave_scenarios.md), [test_dens](test_dens.md), [test_grove_scenarios](test_grove_scenarios.md), [test_horde_element_scenarios](test_horde_element_scenarios.md), [test_horde_scenarios](test_horde_scenarios.md), [test_pickup_scenarios](test_pickup_scenarios.md), [test_power_scenarios](test_power_scenarios.md), [test_refinery](test_refinery.md), [test_refinery_scenarios](test_refinery_scenarios.md), [test_sandbox_tools](test_sandbox_tools.md), [test_status_scenarios](test_status_scenarios.md), [test_target_scenarios](test_target_scenarios.md), [test_turret_upload](test_turret_upload.md), [test_waves](test_waves.md), [test_world_probe](test_world_probe.md)
