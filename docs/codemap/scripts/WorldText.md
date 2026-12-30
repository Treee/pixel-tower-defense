# WorldText

`game/ui/world_text.gd` · extends `RefCounted`

The words for things in the world that aren't the player's buildings: the ground under the cursor (material, a debris pile's units), enemies (hover tooltip and card) and dens. Pure, so it is unit tested. Each text is a Dictionary: title, status (may be empty), severity (BuildingInfo.Severity, the status color) and lines.

## Constants

- `DAMAGE_SOURCES: Array[String] = ["guns", "railguns", "mortars", "pulses"]`: Damage type names, in ElementCatalog.RESIST order (bludgeon, pierce, blast, area).

## Methods

- `static undiscovered() -> Dictionary`: Ground the player has never seen, while such ground is black: says nothing about it.
- `static ground(result: ProbeResult, black: bool = false) -> Dictionary`: The ground at the probe's point (null result: nothing known yet). *black*: undiscovered ground is black, so only that stays unnamed and ground seen before is told as last seen.
- `static enemy(variant: EnemyVariant, hp_scale: float, hp: float, alive: bool = true, statuses: int = 0) -> Dictionary`: A hovered or followed enemy: *variant* at *hp_scale* with *hp* left and *statuses* (StatusCatalog bits) on it, named in the status line. Null variant (a slot reused since): only its HP.
- `static stack(variant: EnemyVariant, hp_scale: float, count: int, wound: float, statuses: int = 0) -> Dictionary`: A hovered pixel horde stack: *count* enemies of *variant* (at *hp_scale*) on one pixel, the top one *wound* hurt (a share of its HP), its ground carrying *statuses* (StatusCatalog bits). Null variant: only the count.
- `static damage_taken(resist: Vector4) -> String`: "Resists railguns ×0.5 · weak to mortars ×1.5", or "" when every type hits normally.
- `static den(state: DenDirector.State, left: int, kinds: String, restless: float = 0.0, stir_at: float = 0.5, noise_on: bool = true) -> Dictionary`: A den in *state* (DenDirector.State): *left* enemies still inside (a sleeping den's would-be horde), of *kinds*. *noise_on*: noise can wake it, by how *restless* it is.
- `static nest(activity: float, rate: float, noise_on: bool = true) -> Dictionary`: A nest (the player knows it as a burrow, user 2026-12-17: an exit of the horde's tunnels, it can't be destroyed): how stirred up noise has made it (*activity* 0 to 1) and its share of the stream (*rate*, a multiplier). Without noise (*noise_on*) it always streams the same.

## Private methods

`_text`, `_num`

## Uses

[BuildingInfo](BuildingInfo.md), [DenDirector](DenDirector.md), [EnemyVariant](EnemyVariant.md), [PixelMaterial](PixelMaterial.md), [ProbeResult](ProbeResult.md), [StatusCatalog](StatusCatalog.md)

## Used by

[Main](Main.md)

## Tested by

[test_noise](test_noise.md), [test_undiscovered_scenarios](test_undiscovered_scenarios.md), [test_world_probe](test_world_probe.md)
