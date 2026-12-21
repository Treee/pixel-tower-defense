extends GutTest
## ResourceFlow: rates per source, net rate (velocity) and its trend (acceleration).


func _flow() -> ResourceFlow:
	var flow: ResourceFlow = ResourceFlow.new()
	flow.smoothing = 1.0 # No smoothing: each sample is the rate.
	return flow


func test_rates_per_source_and_net() -> void:
	var flow: ResourceFlow = _flow()
	flow.record(ResourceCatalog.RUBBLE, "Salvage", 6)
	flow.record(ResourceCatalog.RUBBLE, "Salvage", 4)
	flow.record(ResourceCatalog.RUBBLE, "Making build power", -3)
	flow.advance(1.0)
	assert_almost_eq(flow.rate(ResourceCatalog.RUBBLE, "Salvage"), 10.0, 0.001)
	assert_almost_eq(flow.made(ResourceCatalog.RUBBLE), 10.0, 0.001)
	assert_almost_eq(flow.used(ResourceCatalog.RUBBLE), 3.0, 0.001)
	assert_almost_eq(flow.net(ResourceCatalog.RUBBLE), 7.0, 0.001)


func test_trend_is_the_change_of_the_net_rate() -> void:
	var flow: ResourceFlow = _flow()
	flow.record(ResourceCatalog.ORE, "Transmitters", 2)
	flow.advance(1.0)
	flow.record(ResourceCatalog.ORE, "Transmitters", 5)
	flow.advance(1.0)
	assert_almost_eq(flow.trend(ResourceCatalog.ORE), 3.0, 0.001)
	flow.advance(1.0) # Nothing came in: the rate fell to 0.
	assert_almost_eq(flow.trend(ResourceCatalog.ORE), -5.0, 0.001)


func test_nothing_counts_until_a_sample_closes() -> void:
	var flow: ResourceFlow = _flow()
	flow.record(ResourceCatalog.POWER, "Construction", -4)
	flow.advance(0.5)
	assert_eq(flow.net(ResourceCatalog.POWER), 0.0)
	flow.advance(0.5)
	assert_almost_eq(flow.net(ResourceCatalog.POWER), -4.0, 0.001)
