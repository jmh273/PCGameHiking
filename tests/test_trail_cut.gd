extends GutTest
## 畫面上走 1 公尺等於里程 10 公尺,定點不被略過。

var route: RouteNetwork


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/yushan/route.json")


func test_places_and_stakes_are_shown_where_they_are():
	for line: Dictionary in route.lines:
		var trail := Journey.new(route, route.line_plan(line["id"]))
		var cut := TrailCut.new(trail)
		for at: float in trail.place_distances().values():
			assert_almost_eq(cut.shown(at), at, 0.01)
		for km in [0.5, 1.5]:
			var stake := trail._distance_of_km(km)
			if stake >= 0.0:
				assert_almost_eq(cut.shown(stake), stake, 0.01)


func test_shown_distance_is_a_tenth_and_never_goes_back():
	var trail := Journey.new(route, route.line_plan("main"))
	var cut := TrailCut.new(trail)
	var walked := 0.0
	var cuts := 0
	var at := 1.0
	while at <= trail.total_length:
		var step := cut.shown(at) - cut.shown(at - 1.0)
		assert_gt(step, 0.0)
		if cut.piece(at) != cut.piece(at - 1.0):
			cuts += 1
		else:
			walked += step
			if absf(step - 0.1) > 0.001:
				fail_test("%.0f m 處一步走了 %.3f m" % [at, step])
		at += 1.0
	assert_almost_eq(walked, trail.total_length / 10.0, 15.0)
	assert_between(cuts, 20, 45)


func test_distance_to_the_next_cut():
	var trail := Journey.new(route, route.line_plan("main"))
	var cut := TrailCut.new(trail)
	assert_gt(cut.to_cut(0.0), 5.0)
	var least := INF
	for at in int(trail.total_length):
		least = minf(least, cut.to_cut(at))
	assert_lt(least, 0.1)
