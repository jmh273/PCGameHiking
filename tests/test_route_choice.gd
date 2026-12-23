extends GutTest
## 岔路、支線、撤退與結算。

var route: RouteNetwork


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/yushan/route.json")


func _yushan() -> Journey:
	return Journey.new(route, route.line_plan("main"))


## 走到停下為止。
func _walk(journey: Journey) -> void:
	journey.pace = Journey.Pace.NORMAL
	for i in 3000:
		journey.advance(1.0)
		if journey.pace == Journey.Pace.STOP:
			return
	fail_test("一直沒有停下")


func _option(journey: Journey, target: String) -> Dictionary:
	return journey.options().filter(func(o): return o["target"] == target)[0]


func _trip(kind := Weather.Kind.CLEAR) -> Expedition:
	var weather := Weather.new(5)
	weather.hours.fill(kind)
	var gear := Gear.load_file()
	for id: String in ["raincoat", "jacket", "headlamp", "water", "food", "food", "water"]:
		gear.change(id, 1)
	return Expedition.new(_yushan(), weather, gear, 5)


## 縱走:出口 a ─ b ─ c 出口,b 有一條支線到山頂 p。
func _traverse() -> Journey:
	var places := []
	for item: Array in [["a", 0.0, "main"], ["b", 1.0, "main"], ["c", 4.0, "main"], ["p", 1.0, "side"]]:
		places.append({"id": item[0], "name": item[0], "km": item[1], "line": item[2], "exit": item[0] in ["a", "c"], "peak": item[0] == "p"})
	var segments := [
		{"from": "a", "to": "b", "minutes": 20.0, "minutes_back": 20.0, "points": [[0, 0, 0, 0.0], [1000, 0, 0, 1.0]]},
		{"from": "b", "to": "c", "minutes": 60.0, "minutes_back": 60.0, "points": [[1000, 0, 0, 1.0], [4000, 0, 0, 4.0]]},
		{"from": "b", "to": "p", "line": "side", "minutes": 30.0, "minutes_back": 10.0, "points": [[1000, 0, 0, 0.0], [1000, 0, 1000, 1.0]]},
	]
	var network := RouteNetwork.from_data({"id": "t", "name": "縱走", "places": places, "segments": segments,
			"lines": [{"id": "main", "name": "主線"}, {"id": "side", "name": "支線"}],
			"branches": [{"at": "b", "name": "p", "line": "side", "open": true, "direction": [0, 1]}]})
	return Journey.new(network, network.line_plan("main"))


func test_stops_at_fork_with_every_open_way():
	var journey := _yushan()
	_walk(journey)
	assert_eq(journey.choosing, "front_fork")
	assert_eq(journey.options().map(func(o): return o["target"]), ["summit", "trailhead", "front_peak"])
	var front := _option(journey, "front_peak")
	assert_almost_eq(front["minutes"], 80.0, 0.01)
	assert_almost_eq(_option(journey, "summit")["minutes"], 325.0, 0.01)


func test_closed_fork_does_not_stop():
	var journey := _yushan()
	journey.distance = journey.place_distances()["south_fork"] - 5.0
	journey.pace = Journey.Pace.NORMAL
	journey.advance(5.0)
	assert_eq(journey.pace, Journey.Pace.NORMAL)
	assert_gt(journey.distance, journey.place_distances()["south_fork"])


func test_ignoring_the_choice_continues():
	var journey := _yushan()
	_walk(journey)
	_walk(journey)
	assert_eq(journey.choosing, "paiyun")
	assert_eq(journey.line, "main")


func test_side_trail_and_back():
	var journey := _yushan()
	_walk(journey)
	journey.choose(_option(journey, "front_peak"))
	assert_eq(journey.line, "front")
	assert_eq(journey.current()["km"], 0.0)
	assert_false(journey.place_distances().has("menglu"))
	var before := journey.clock
	_walk(journey)
	assert_true(journey.at_end())
	assert_almost_eq(journey.clock - before, 80.0, 1.0)
	assert_almost_eq(journey.current()["km"], 0.8, 0.001)
	journey.turn_around()
	_walk(journey)
	assert_eq(journey.choosing, "front_fork")
	assert_true(journey.at_end(), "支線走到底,必須選方向")
	journey.choose(_option(journey, "summit"))
	assert_eq(journey.line, "main")
	assert_almost_eq(journey.current()["km"], 2.7, 0.01)
	assert_eq(journey.heading, 1)


func test_retreat_from_side_trail_never_stops():
	var journey := _yushan()
	journey.distance = journey.place_distances()["north_fork"] - 1.0
	_walk(journey)
	journey.choose(_option(journey, "north_peak"))
	journey.pace = Journey.Pace.NORMAL
	journey.advance(40.0)
	watch_signals(journey)
	var expected: float = journey.cost_to("trailhead")["minutes"]
	var before := journey.clock
	journey.go_to("trailhead")
	assert_eq(journey.heading, -1)
	_walk(journey)
	assert_signal_emitted_with_parameters(journey, "arrived", ["trailhead"])
	assert_eq(journey.current()["km"], 0.0)
	assert_almost_eq(journey.clock - before, expected, 1.0)


func test_turning_around_cancels_retreat():
	var journey := _yushan()
	journey.distance = journey.place_distances()["great_cliff"]
	journey.go_to("trailhead")
	journey.turn_around()
	_walk(journey)
	assert_eq(journey.choosing, "paiyun")


func test_retreat_can_go_forward_to_another_exit():
	var journey := _traverse()
	journey.distance = 3000.0
	assert_almost_eq(journey.cost_to("a")["distance"], 3000.0, 0.1)
	assert_almost_eq(journey.cost_to("c")["minutes"], 20.0, 0.01)
	watch_signals(journey)
	journey.go_to("c")
	assert_eq(journey.heading, 1)
	_walk(journey)
	assert_signal_emitted_with_parameters(journey, "arrived", ["c"])


func test_retreat_from_side_to_far_exit():
	var journey := _traverse()
	_walk(journey)
	journey.choose(_option(journey, "p"))
	_walk(journey)
	journey.go_to("c")
	_walk(journey)
	assert_almost_eq(journey.current()["position"].x, 4000.0, 0.01)


func test_ends_only_at_exit():
	var trip := _trip()
	watch_signals(trip)
	trip.journey.distance = trip.journey.total_length - 5.0
	trip.set_pace(Journey.Pace.NORMAL)
	trip.advance(10.0)
	assert_eq(trip.peaks, ["summit"] as Array[String])
	assert_false(trip.is_over())
	trip.journey.turn_around()
	trip.journey.distance = 5.0
	trip.set_pace(Journey.Pace.NORMAL)
	trip.advance(10.0)
	assert_signal_emit_count(trip, "finished", 1)
	assert_eq(trip.result()["title"], "登頂並下山")
	assert_eq(trip.result()["score"], 70)
	var clock := trip.journey.clock
	trip.advance(5.0)
	assert_eq(trip.journey.clock, clock)


func test_front_peak_only_is_a_retreat_with_score():
	var trip := _trip()
	trip.journey.distance = trip.journey.place_distances()["front_fork"] - 1.0
	trip.set_pace(Journey.Pace.NORMAL)
	trip.advance(5.0)
	trip.choose(_option(trip.journey, "front_peak"))
	trip.journey.distance = trip.journey.total_length - 1.0
	trip.set_pace(Journey.Pace.NORMAL)
	trip.advance(5.0)
	trip.retreat("trailhead")
	for i in 60:
		trip.set_pace(Journey.Pace.NORMAL)
		trip.advance(10.0)
	var result := trip.result()
	assert_eq(result["title"], "撤退")
	assert_eq(result["score"], 50)
	assert_eq(result["parts"], [["平安下山", 40], ["玉山前峰", 10]])


func test_rescue_scores_zero_but_lists_peaks():
	var trip := _trip()
	trip.peaks.append("summit")
	trip.state.temperature = 32.0
	trip.advance(2.0)
	assert_eq(trip.result()["title"], "待援")
	assert_eq(trip.result()["reason"], "失溫")
	assert_eq(trip.result()["score"], 0)
	assert_eq(trip.result()["parts"], [["玉山主峰", 0]])
	assert_eq(trip.log.entries[-1]["text"], "失溫,待援")


func _fog_at_1320() -> Expedition:
	var trip := _trip()
	trip.journey.distance = trip.journey.place_distances()["great_cliff"]
	trip.journey.clock = 799.0
	trip._next_tick = 800.0
	trip.weather.hours[13] = Weather.Kind.FOG
	trip.log._weather = Weather.Kind.CLEAR
	trip.set_pace(Journey.Pace.NORMAL)
	return trip


func _entry(trip: Expedition, word: String) -> Dictionary:
	for entry: Dictionary in trip.log.entries:
		if word in entry["text"]:
			return entry
	return {}


func test_log_marks_going_on_in_fog():
	var trip := _fog_at_1320()
	trip.advance(20.0)
	assert_eq(_entry(trip, "起霧"), {"clock": 800.0, "text": "起霧,仍繼續上攻", "risky": true})


func test_log_notes_turning_back_in_fog():
	var trip := _fog_at_1320()
	trip.advance(5.0)
	trip.retreat("trailhead")
	trip.advance(15.0)
	assert_eq(_entry(trip, "起霧"), {"clock": 800.0, "text": "起霧,往回走", "risky": false})
	assert_eq(_entry(trip, "撤退")["text"], "決定撤退")


func test_ridge_wind_depends_on_elevation_only():
	var trip := _trip(Weather.Kind.GALE)
	var main_wind: float = trip.weather.wind(720.0, 3700.0)
	trip.journey.distance = trip.journey.place_distances()["north_fork"] - 1.0
	trip.set_pace(Journey.Pace.NORMAL)
	trip.advance(5.0)
	trip.choose(_option(trip.journey, "north_peak"))
	trip.journey.distance = 300.0
	var around := trip.surroundings()
	assert_almost_eq(around["wind"], trip.weather.wind(trip.journey.clock, around["elevation"]), 0.001)
	assert_gt(around["wind"], 15.0 * 1.5)
	assert_gt(main_wind, 15.0 * 1.5)
