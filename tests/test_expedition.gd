extends GutTest

var route: RouteNetwork


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/yushan/route.json")


func _gear(items := {}) -> Gear:
	var gear := Gear.load_file()
	for id: String in items:
		for i in items[id]:
			gear.change(id, 1)
	return gear


## 整段行程固定同一種天氣。
func _trip(items := {}, kind := Weather.Kind.CLEAR, seed_value := 5) -> Expedition:
	var weather := Weather.new(seed_value)
	weather.hours.fill(kind)
	return Expedition.new(Journey.new(route, route.line_plan("main")), weather, _gear(items), seed_value)


func _walk_to_hut(trip: Expedition, pace: int) -> void:
	for i in 2000:
		if trip.near_hut() or trip.is_over():
			return
		trip.set_pace(pace)
		trip.advance(1.0)


func _around(changes := {}) -> Dictionary:
	var around := {"pace": Journey.Pace.NORMAL, "climbing": true, "elevation": 3000.0, "temperature": 8.0,
			"wind": 3.0, "rain": false, "fog": false}
	around.merge(changes, true)
	return around


func _after(items: Dictionary, minutes: int, around: Dictionary, worn := [], start := {}) -> HikerState:
	var state := HikerState.new()
	for key: String in start:
		state.set(key, start[key])
	var gear := _gear(items)
	for id: String in worn:
		gear.wear(id, true)
	for i in minutes:
		state.tick(around, gear)
	return state


func test_result_does_not_depend_on_step():
	var trips := []
	for step: float in [0.05, 7.0]:
		var trip := _trip({"water": 1, "food": 1, "raincoat": 1}, Weather.Kind.RAIN)
		trip.set_pace(Journey.Pace.NORMAL)
		for i in roundi(210.0 / step):
			trip.advance(step)
		trips.append(trip)
	for key in ["stamina", "temperature", "water", "energy", "sickness", "wetness"]:
		assert_almost_eq(trips[0].state.get(key), trips[1].state.get(key), 0.01, key)
	assert_almost_eq(trips[0].journey.distance, trips[1].journey.distance, 0.5)


func test_fast_arrives_earlier_but_costs_more():
	var slow := _trip({"water": 2, "food": 2})
	var fast := _trip({"water": 2, "food": 2})
	_walk_to_hut(slow, Journey.Pace.SLOW)
	_walk_to_hut(fast, Journey.Pace.FAST)
	assert_lt(fast.journey.clock, slow.journey.clock)
	assert_lt(fast.state.stamina, slow.state.stamina)
	assert_gt(fast.state.sickness, slow.state.sickness)


func test_heavy_pack_is_slower_and_more_tiring():
	var light := _trip({"water": 1, "food": 2})
	var heavy := _trip({"water": 4, "food": 4, "sleeping_bag": 1, "stove": 1})
	assert_almost_eq(heavy.gear.weight(), 7.7, 0.01)
	_walk_to_hut(light, Journey.Pace.NORMAL)
	_walk_to_hut(heavy, Journey.Pace.NORMAL)
	assert_gt(heavy.journey.clock, light.journey.clock)
	assert_lt(heavy.state.stamina, light.state.stamina)


func test_wet_and_still_gets_cold_and_clothes_help():
	var rain := _around({"pace": Journey.Pace.STOP, "rain": true, "wind": 6.0, "temperature": 4.0})
	var bare := _after({}, 40, rain)
	var dressed := _after({"raincoat": 1, "jacket": 1}, 40, rain, ["raincoat", "jacket"])
	assert_lt(bare.temperature, 36.0)
	assert_gt(dressed.temperature, bare.temperature + 0.5)


func test_overdressed_sweats():
	var warm := _around({"pace": Journey.Pace.FAST, "temperature": 12.0})
	var jacket := _after({"jacket": 1}, 60, warm, ["jacket"])
	var plain := _after({"jacket": 1}, 60, warm)
	assert_gt(jacket.wetness, plain.wetness)
	assert_lt(jacket.water, plain.water)


func test_thirst_drains_stamina_and_warns():
	var dry := _after({}, 30, _around(), [], {"water": 10.0})
	var fine := _after({}, 30, _around())
	assert_lt(dry.stamina, fine.stamina)
	assert_eq(dry.dangers().get("water"), "水分不足")


func test_exhausted_hiker_must_rest_until_ten():
	var trip := _trip()
	trip.set_pace(Journey.Pace.NORMAL)
	trip.state.stamina = 0.1
	trip.advance(1.0)
	assert_eq(trip.journey.pace, Journey.Pace.STOP)
	trip.set_pace(Journey.Pace.NORMAL)
	assert_eq(trip.journey.pace, Journey.Pace.STOP)
	while trip.state.stamina < 10.0:
		trip.advance(1.0)
	trip.set_pace(Journey.Pace.NORMAL)
	assert_eq(trip.journey.pace, Journey.Pace.NORMAL)


func test_sickness_eases_when_descending():
	var up := _after({}, 60, _around({"elevation": 3500.0}))
	assert_gt(up.sickness, 5.0)
	var down := _after({}, 30, _around({"elevation": 3500.0, "climbing": false}), [], {"sickness": up.sickness})
	assert_lt(down.sickness, up.sickness)


func test_every_item_helps_somewhere():
	var gale := {"pace": Journey.Pace.STOP, "wind": 15.0, "temperature": 0.0}
	var storm := _around({"rain": true, "wind": 8.0, "temperature": 2.0})
	var cold := {"temperature": 34.5}
	# [裝備, 分鐘, 環境, 穿著, 起始狀態, 比較的狀態, 數值較高才好]
	for c: Array in [
		["raincoat", 40, storm, ["raincoat"], {}, "temperature", true],
		["jacket", 30, _around(gale), ["jacket"], {}, "temperature", true],
		["hat_gloves", 30, _around(gale), [], {}, "temperature", true],
		["dry_clothes", 30, _around({"pace": Journey.Pace.STOP}), [], {"wetness": 0.9}, "temperature", true],
		["poles", 60, _around(), [], {}, "stamina", true],
		["water", 120, _around(), [], {"water": 40.0}, "stamina", true],
		["food", 120, _around(), [], {"energy": 40.0}, "stamina", true],
		["stove", 30, _around({"pace": Journey.Pace.STOP}), [], cold, "temperature", true],
		["blanket", 15, _around(gale), [], cold, "temperature", true],
		["altitude_medicine", 60, _around(), [], {}, "sickness", false],
	]:
		var with := _after({c[0]: 1}, c[1], c[2], c[3], c[4])
		var without := _after({}, c[1], c[2], [], c[4])
		var gain: float = with.get(c[5]) - without.get(c[5])
		assert_gt(gain if c[6] else -gain, 0.05, c[0])
	var rested := HikerState.new()
	var plain := HikerState.new()
	for state: HikerState in [rested, plain]:
		state.stamina = 10.0
	rested.sleep(_gear({"sleeping_bag": 1}))
	plain.sleep(_gear())
	assert_gt(rested.stamina, plain.stamina, "sleeping_bag")
	var lit := _trip({"headlamp": 1})
	var dark := _trip()
	for trip: Expedition in [lit, dark]:
		trip.journey.clock = 1200.0
		trip._next_tick = 1201.0
		trip.set_pace(Journey.Pace.NORMAL)
		trip.advance(30.0)
	assert_gt(lit.journey.distance, dark.journey.distance, "headlamp")


func test_gale_slows_near_summit():
	var moved := []
	for kind: int in [Weather.Kind.CLEAR, Weather.Kind.GALE]:
		var trip := _trip({}, kind)
		trip.journey.distance = trip.journey.place_distances()["wind_gap"]
		var start := trip.journey.distance
		trip.set_pace(Journey.Pace.NORMAL)
		trip.advance(5.0)
		moved.append(trip.journey.distance - start)
	assert_lt(moved[1], moved[0])


func test_early_start_reaches_the_summit_for_sunrise():
	var arrivals := []
	for kg: Dictionary in [{"headlamp": 1, "water": 2}, {"headlamp": 1, "water": 2, "food": 2, "sleeping_bag": 1, "jacket": 1, "raincoat": 1, "hat_gloves": 1}]:
		var trip := _trip(kg)
		trip.weather.hours.fill(Weather.Kind.CLEAR)
		trip.journey.distance = trip.journey.place_distances()["paiyun"]
		trip.journey.clock = 15 * 60.0
		trip.sleep(true)
		assert_eq(trip.journey.clock, 1440.0 + 150.0)
		while "summit" not in trip.peaks and not trip.is_over():
			if not trip.journey.choosing.is_empty():
				trip.choose(trip.journey.options().filter(func(o): return o["target"] == "summit")[0])
			trip.set_pace(Journey.Pace.NORMAL)
			trip.advance(1.0)
		arrivals.append(fmod(trip.journey.clock, 1440.0) / 60.0)
	for hour: float in arrivals:
		assert_between(hour, 5.0, 7.0, "日出時段")


func test_early_start_needs_three_hours():
	var trip := _trip({})
	trip.journey.distance = trip.journey.place_distances()["paiyun"]
	trip.journey.clock = 1440.0 + 60.0
	assert_true(trip.can_sleep())
	assert_false(trip.can_wake_early())
	trip.sleep(true)
	assert_eq(trip.journey.clock, 1500.0)


func test_sleep_at_hut():
	var trip := _trip({"water": 1})
	trip.journey.distance = trip.journey.place_distances()["paiyun"]
	trip.journey.clock = 12 * 60.0
	assert_false(trip.can_sleep())
	trip.journey.clock = 15 * 60.0
	trip.state.stamina = 30.0
	trip.state.water = 40.0
	trip.sleep()
	assert_eq(trip.journey.clock, 1440.0 + 300.0)
	assert_eq(trip.state.stamina, 70.0)
	assert_eq(trip.state.water, 100.0)
	trip.journey.distance = 0.0
	trip.journey.clock = 1440.0 + 900.0
	assert_false(trip.can_sleep(), "不在山莊")


func test_rescue_when_too_cold():
	var trip := _trip()
	watch_signals(trip)
	trip.state.temperature = 33.01
	trip.state.wetness = 1.0
	trip.weather.hours.fill(Weather.Kind.GALE)
	trip.journey.distance = trip.journey.total_length - 50.0
	trip.advance(10.0)
	assert_true(trip.is_over())
	assert_signal_emit_count(trip, "finished", 1)
	assert_eq(trip.state.rescue, "失溫")
	var at := trip.journey.clock
	trip.advance(10.0)
	assert_eq(trip.journey.clock, at)


func test_gear_limit():
	var gear := _gear()
	var everything := 0.0
	for item: Dictionary in gear.items:
		everything += item["kg"] * item["max"]
	assert_eq(gear.items.size(), 12)
	assert_gt(everything, gear.limit)
	for item: Dictionary in gear.items:
		for i in 9:
			gear.change(item["id"], 1)
	assert_lte(gear.weight(), gear.limit + 0.001)


func test_cannot_wear_what_was_not_packed():
	var gear := _gear()
	gear.wear("raincoat", true)
	assert_false(gear.worn["raincoat"])


func test_no_strategy_is_always_best():
	# 完整版:tools/simulate.gd。這裡每套 25 局。
	var results := Strategies.run_all(25)
	var wins := Strategies.wins(results)
	for name: String in results:
		var summits: int = results[name].filter(func(r): return r["outcome"] == "summit").size()
		assert_lt(wins.get(name, 0), 25, name + " 永遠最好")
		if name != "重裝過夜":   # 成功率很高,25 局可能全勝,由完整版檢查
			assert_lt(summits, 25, name + " 全部成功")
	var rescued := 0
	for r: Dictionary in results["單日穩走"]:
		rescued += int(r["outcome"] == "失溫")
	assert_gt(rescued, 2, "單日往返應有失溫風險")


func test_fitness_costs_nothing_and_never_stops():
	for exploring: bool in [true, false]:
		var weather := Weather.new(5)
		weather.hours.fill(Weather.Kind.RAIN if exploring else Weather.Kind.CLEAR)
		var trip := Expedition.new(Journey.new(route, route.line_plan("main")), weather, _gear(), 5, exploring)
		var state := trip.state
		var before := [state.stamina, state.temperature, state.water, state.energy, state.sickness]
		trip.journey.distance = 300.0
		trip.journey.heading = -1
		trip.set_pace(Journey.Pace.NORMAL)
		trip.advance(2880.0)
		var after := [state.stamina, state.temperature, state.water, state.energy, state.sickness]
		assert_eq(after == before, exploring)
		assert_eq(trip.is_over(), not exploring)
		assert_eq(trip.journey.pace != Journey.Pace.STOP, exploring, "健身模式在登山口掉頭繼續走")
		assert_eq(trip.journey.distance > 0.0, exploring)


func _fitness(kind: Weather.Kind) -> Expedition:
	var weather := Weather.new(5)
	weather.hours.fill(kind)
	return Expedition.new(Journey.new(route, route.line_plan("main")), weather, _gear(), 5, true)


func test_fitness_weather_slows_only_a_little():
	var slowest := 0.0
	for kind: Weather.Kind in Weather.NAMES:
		for share: float in [0.1, 0.99]:
			var trip := _fitness(kind)
			trip.journey.distance = trip.journey.total_length * share
			trip.journey.clock = 23 * 60.0   # 入夜也不減速
			trip.set_pace(Journey.PLAYER_PACE)
			trip.advance(2.0)
			if kind in [Weather.Kind.CLEAR, Weather.Kind.FOG]:
				assert_eq(trip.journey.slowdown, 1.0)
			slowest = maxf(slowest, trip.journey.slowdown)
	assert_almost_eq(slowest, Expedition.FITNESS_SLOWEST, 0.001)


func test_fitness_goes_through_forks_and_back_from_branches():
	var trip := _fitness(Weather.Kind.CLEAR)
	var journey := trip.journey
	var fork: float = journey.place_distances()["front_fork"]
	journey.distance = fork - 5.0
	trip.set_pace(Journey.PLAYER_PACE)
	trip.advance(1.0)
	assert_eq([journey.line, journey.choosing, journey.heading], ["main", "", 1])
	assert_gt(journey.distance, fork, "沿主線走過岔路")
	trip.detour(trip.detours()[0]["place"]["id"])
	var lines := {}
	for i in 2000:
		trip.advance(1.0)
		lines[journey.line] = true
		assert_ne(journey.pace, Journey.Pace.STOP)
		if lines.has("front") and journey.line == "main":
			break
	assert_true(lines.has("front"), "走過支線")
	assert_has(trip.peaks, "front_peak")
	assert_eq([journey.line, journey.heading], ["main", 1], "回到主線往主峰走")


## 每條路線的每條線,由兩個方向一直走都不會停下或卡住。
func test_fitness_never_gets_stuck_on_any_route():
	for id: String in Mountains.ids():
		var network := Mountains.route(id)
		for info: Dictionary in network.lines:
			for heading: int in [1, -1]:
				var weather := Weather.new(5)
				var trip := Expedition.new(Journey.new(network, network.line_plan("main")), weather, _gear(), 5, true)
				trip.journey.start_at(info["id"], 100.0)
				trip.journey.heading = heading
				trip.set_pace(Journey.PLAYER_PACE)
				trip.advance(3000.0)
				var where := "%s %s %d" % [id, info["id"], heading]
				assert_ne(trip.journey.pace, Journey.Pace.STOP, where)
				assert_gt(trip.journey.walked, 20000.0, where)
				assert_false(trip.is_over(), where)


func test_summit_range():
	var trip := _trip()
	assert_false(trip.at_summit())
	trip.journey.distance = trip.journey.place_distances()["paiyun"]
	assert_false(trip.at_summit())
	trip.journey.distance = trip.journey.total_length - 50.0
	assert_true(trip.at_summit())


func test_pavilion_rest_shelters_and_restores_faster():
	var trip := _trip({}, Weather.Kind.RAIN)
	assert_eq(trip.pavilion(), {})
	trip.journey.distance = trip.journey.place_distances()["menglu"]
	assert_eq(trip.pavilion()["at"], "menglu")
	assert_true(trip.surroundings()["rain"])
	trip.sit_down()
	assert_false(trip.surroundings()["rain"])
	assert_eq(trip.surroundings()["wind"], 0.0)
	assert_string_contains(str(trip.log.entries), "孟祿亭")
	var stopped := {"pace": Journey.Pace.STOP}
	var standing := _after({}, 60, _around(stopped), [], {"stamina": 30.0}).stamina
	var seated := _after({}, 60, _around({"pace": Journey.Pace.STOP, "resting": true}), [], {"stamina": 30.0}).stamina
	assert_almost_eq(seated - 30.0, (standing - 30.0) * HikerState.SEATED, 0.1)
