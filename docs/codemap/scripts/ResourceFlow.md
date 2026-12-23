# ResourceFlow

`game/resource_flow.gd` · extends `RefCounted`

Measures how fast each resource comes in and goes out, per source (RunState's resource_flowed: "Salvage", "Construction", ...), for the HUD: the rate per source, the net rate (velocity) and how fast the net rate itself changes (acceleration, the trend). Flows are summed over a sample period of game time; rates are smoothed across samples. Pure data, so it can be unit tested.

## Properties

- `sample_period: float = 1.0`: Game seconds per sample.
- `smoothing: float = 0.35`: How much a new sample moves the smoothed rates (1.0 = no smoothing).

## Methods

- `record(resource: int, source: String, amount: int) -> void`: Records *amount* of *resource* flowing in (positive) or out (negative) because of *source*.
- `advance(delta: float) -> void`: Advances game time; closes a sample every `sample_period`.
- `rate(resource: int, source: String) -> float`: Smoothed rate per second of *resource* from *source* (negative: a use).
- `sources(resource: int) -> Dictionary`: Every source of *resource* seen so far, with its smoothed rate per second.
- `made(resource: int) -> float`: Total coming in per second.
- `used(resource: int) -> float`: Total going out per second (a positive number).
- `net(resource: int) -> float`: Net change per second (velocity).
- `trend(resource: int) -> float`: How fast the net rate changes, per second (acceleration).

## Private methods

`_close_sample`

## Used by

[Main](Main.md)

## Tested by

[test_resource_flow](test_resource_flow.md)
