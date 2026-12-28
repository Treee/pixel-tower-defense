extends ScenarioTest
## Remote build power in the whole game (DESIGN.md "Remote build power", user, 2026-12-28):
## build anywhere in sight; transmitters only speed up building and repair near them.

const RELAY: Vector2 = Vector2(50, 0)
## In reach of RELAY only, out of its EMP.
const GUN: Vector2 = Vector2(50, 18)
## Against RELAY; its EMP (5 px + its body) stays clear of the gun.
const ELECTRIC_SPOT: Vector2 = Vector2(55, 0)
const CORE_SIGHT: float = 40.0
## In the core's sight, out of its reach (28).
const NEAR_SPOT: Vector2 = Vector2(36, 0)
## Out of the core's sight, in the sight of a gun at NEAR_SPOT with no rock between.
const FAR_SPOT: Vector2 = Vector2(44, 24)


func test_buildings_go_anywhere_in_sight_and_build_themselves() -> void:
	# The arena's hollow would let the core see all of it: a small one, and a short core sight.
	await start_game(true, false, func(game: Main) -> void:
		(game.get_node("GpuWorld") as GpuWorld).core_sight = CORE_SIGHT, 20.0)
	var seen: bool = await run_until(func() -> bool: return actions.refusal(core_at + FAR_SPOT) == "Not in sight", 5.0)
	assert_true(seen, "ground out of sight is refused")
	assert_eq(build_at(FAR_SPOT, BuildingCatalog.GUN), BuildingLayout.NO_BUILDING)
	var gun: int = build_at(NEAR_SPOT, BuildingCatalog.GUN)
	assert_ne(gun, BuildingLayout.NO_BUILDING, "ground in sight takes it, with no transmitter near")
	var built: bool = await run_until(func() -> bool: return buildings.layout.is_built(gun), 5.0)
	assert_true(built, "it builds itself")
	var armed: bool = await run_until(func() -> bool: return buildings.info(gun).ammo >= 1.0, 5.0)
	assert_true(armed, "and gets ammo from the pool")
	var opened: bool = await run_until(func() -> bool: return actions.can_place(core_at + FAR_SPOT), 5.0)
	assert_true(opened, "what it sees is open to build on (%s)" % actions.refusal(core_at + FAR_SPOT))


func test_an_emp_on_a_transmitter_only_slows_the_work_near_it() -> void:
	await start_game()
	var relay: int = place_built(RELAY, BuildingCatalog.TRANSMITTER)
	var gun: int = place_built(GUN, BuildingCatalog.GUN)
	assert_does_not_have([relay, gun], BuildingLayout.NO_BUILDING, "everything fits")
	var at: Vector2 = core_at + GUN
	assert_gt(buildings.build_rate_at(at), buildings.site_rate(), "the transmitter helps")
	var layer: PowerLayer = PowerLayer.new(buildings, world_px)
	assert_not_null(layer.field(), "the Build speed overlay has a picture")
	assert_eq(layer.value_at(at), PowerLayer.cover_text(PowerLayer.Cover.POWERED, buildings.build_rate_at(at)))
	var armed: bool = await run_until(func() -> bool: return buildings.info(gun).ammo > 0.0, 20.0)
	assert_true(armed, "the gun has ammo")

	await spawn_still(enemy(EnemyCatalog.MULTIPIXEL, ElementCatalog.ELECTRIC), ELECTRIC_SPOT)
	var went_dark: bool = await run_until(func() -> bool: return buildings.is_dark(relay), 10.0)
	assert_true(went_dark, "the electric enemy's death darkened the transmitter")
	assert_true(buildings.has_power(gun), "the gun keeps its power")
	assert_eq(buildings.build_rate_at(at), buildings.site_rate(), "work near it is down to the site's own rate")
	assert_not_null(layer.field(), "the overlay follows the EMP")
	assert_eq(layer.value_at(at), PowerLayer.cover_text(PowerLayer.Cover.DARK, buildings.site_rate()))

	var back: bool = await run_until(func() -> bool: return buildings.build_rate_at(at) > buildings.site_rate(), 5.0)
	assert_true(back, "it helps again when the EMP wears off")
