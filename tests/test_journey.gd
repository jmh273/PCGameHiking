extends GutTest


func _point(x: float, z: float, km: float) -> Array:
	return [x, 100.0, z, km]


## 正三角形的環狀路線 a → b → c → a。
func _loop() -> RouteNetwork:
	var corners := [Vector2(0, 0), Vector2(1000, 0), Vector2(500, 800)]
	var segments := []
	for i in 3:
		var p: Vector2 = corners[i]
		var q: Vector2 = corners[(i + 1) % 3]
		segments.append({"from": "abc"[i], "to": "abc"[(i + 1) % 3], "minutes": 20.0, "minutes_back": 10.0,
				"points": [_point(p.x, p.y, i), _point(q.x, q.y, i + 1)]})
	var places := []
	for i in 3:
		places.append({"id": "abc"[i], "name": "abc"[i], "km": i, "start": i == 0, "exit": i == 0, "goal": i == 1})
	return RouteNetwork.from_data({"id": "loop", "name": "環", "places": places, "segments": segments})


## 岔路停下另外在 test_route_choice 測,這裡關閉支線。
func _yushan() -> Journey:
	var route := RouteNetwork.load_file("res://data/yushan/route.json")
	route.branches = []
	return Journey.new(route, route.line_plan("main"))


func _arrival(journey: Journey, step: float) -> float:
	watch_signals(journey)
	for i in int(2000.0 / step):
		journey.advance(step)
		if journey.pace == Journey.Pace.STOP:
			break
	assert_signal_emit_count(journey, "arrived", 1)
	return journey.clock


func test_starts_stopped_at_trailhead():
	var journey := _yushan()
	assert_eq(journey.pace, Journey.Pace.STOP)
	assert_eq(journey.current()["km"], 0.0)


func test_normal_pace_takes_410_minutes_for_any_step():
	for step: float in [0.1, 5.0]:
		var journey := _yushan()
		journey.pace = Journey.Pace.NORMAL
		assert_almost_eq(_arrival(journey, step) - 480.0, 410.0, step, "步進 %s" % step)
		assert_eq(journey.distance, journey.total_length)


func test_position_does_not_depend_on_step():
	var fine := _yushan()
	var coarse := _yushan()
	for journey: Journey in [fine, coarse]:
		journey.pace = Journey.Pace.FAST
	for i in 2000:
		fine.advance(0.1)
	for i in 40:
		coarse.advance(5.0)
	assert_almost_eq(fine.distance, coarse.distance, 0.5)
	assert_almost_eq(fine.clock, coarse.clock, 0.01)


func test_pace_order():
	var moved := {}
	for pace: int in [Journey.Pace.SLOW, Journey.Pace.NORMAL, Journey.Pace.FAST]:
		var journey := _yushan()
		journey.pace = pace
		journey.advance(30.0)
		moved[pace] = journey.distance
	assert_lt(moved[Journey.Pace.SLOW], moved[Journey.Pace.NORMAL])
	assert_lt(moved[Journey.Pace.NORMAL], moved[Journey.Pace.FAST])


func test_stop_keeps_position_but_time_passes():
	var journey := _yushan()
	journey.pace = Journey.Pace.NORMAL
	journey.advance(30.0)
	var at := journey.distance
	journey.pace = Journey.Pace.STOP
	journey.advance(15.0)
	assert_eq(journey.distance, at)
	assert_almost_eq(journey.clock, 525.0, 0.001)


func test_turn_around_uses_return_time():
	var journey := _yushan()
	journey.distance = journey.place_distances()["white_forest"]
	assert_almost_eq(journey.current()["km"], 5.0, 0.01)
	journey.pace = Journey.Pace.NORMAL
	journey.turn_around()
	journey.advance(5.0)
	assert_lt(journey.current()["km"], 5.0)
	assert_almost_eq(_yushan_return_minutes(), 410.0 * 0.65, 0.01)


func _yushan_return_minutes() -> float:
	var journey := _yushan()
	journey.distance = journey.total_length
	journey.pace = Journey.Pace.NORMAL
	journey.turn_around()
	var before := journey.clock
	watch_signals(journey)
	var minutes := 0.0
	while journey.pace != Journey.Pace.STOP:
		journey.advance(0.01)
		minutes = journey.clock - before
	assert_signal_emitted_with_parameters(journey, "arrived", ["trailhead"])
	return minutes


func test_loop_returns_to_start_in_one_direction():
	var route := _loop()
	var plan := [{"index": 0, "forward": true}, {"index": 1, "forward": true}, {"index": 2, "forward": true}]
	var journey := Journey.new(route, plan)
	journey.pace = Journey.Pace.NORMAL
	assert_almost_eq(_arrival(journey, 0.5) - 480.0, 60.0, 0.5)
	assert_almost_eq(journey.current()["position"].x, 0.0, 0.01)
	assert_signal_emitted_with_parameters(journey, "arrived", ["a"])


func test_plan_prefers_faster_direction():
	# a → c:順走 40 分,反走最後一段只要 10 分。
	assert_eq(_loop().plan_between("a", "c"), [{"index": 2, "forward": false}])


func test_slowdown_stretches_time():
	var journey := _yushan()
	journey.slowdown = 1.5
	journey.pace = Journey.Pace.NORMAL
	assert_almost_eq(_arrival(journey, 1.0) - 480.0, 615.0, 1.0)


func test_start_at_any_point_of_any_line():
	var route := RouteNetwork.load_file("res://data/yushan/route.json")
	var journey := Journey.new(route, route.line_plan("main"))
	journey.start_at("north", 700.0)
	assert_eq([journey.line, journey.distance, journey.heading, journey.choosing], ["north", 700.0, 1, ""])
	journey.pace = Journey.Pace.NORMAL
	journey.advance(5.0)
	assert_gt(journey.distance, 700.0)
	journey.start_at("main", 1e9)
	assert_eq(journey.distance, journey.total_length)
	assert_false(journey.at_end(), "面向回程,可以直接走")
	journey.start_at("main", journey.place_distances()["front_fork"])
	assert_eq(journey.choosing, "front_fork")
	assert_eq(journey.options().size(), 3)


func test_way_ahead_follows_heading_and_retreat():
	var route_map := RouteNetwork.load_file("res://data/yushan/route.json")
	var trip := Journey.new(route_map, route_map.line_plan("main"))
	trip.distance = trip.place_distances()["paiyun"] + 50.0
	var all := trip.ahead(trip.distance, INF)
	assert_lt(all[0].distance_to(trip.current()["position"]), 0.01)
	assert_lt(all[-1].distance_to(trip.sample(trip.total_length)["position"]), 0.01)
	for i in range(1, all.size()):
		if all[i].distance_to(all[i - 1]) > 25.0:
			fail_test("第 %d 點跳太遠" % i)
	trip.turn_around()
	assert_lt(trip.ahead(trip.distance, INF)[-1].distance_to(trip.sample(0.0)["position"]), 0.01)
	var near := trip.ahead(trip.distance, 100.0)
	assert_lt(near[-1].distance_to(near[0]), 110.0)
	trip._follow(route_map.line_plan("north"))
	trip.heading = 1
	trip.distance = 900.0
	trip.go_to("trailhead")
	var down := trip.ahead(trip.distance, INF)
	assert_lt(down[0].distance_to(trip.current()["position"]), 0.01)
	var start: Dictionary = Journey.new(route_map, route_map.line_plan("main")).sample(0.0)
	assert_lt(down[-1].distance_to(start["position"]), 0.01, "撤退時標到登山口")
