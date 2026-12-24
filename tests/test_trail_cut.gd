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


func test_shown_distance_is_a_tenth_or_whole_and_never_goes_back():
	for line: Dictionary in route.lines:
		var trail := Journey.new(route, route.line_plan(line["id"]))
		var cut := TrailCut.new(trail)
		var cuts := 0
		var screen := 0.0
		var seconds := 0.0
		var at := 1.0
		while at <= trail.total_length:
			var step := cut.shown(at) - cut.shown(at - 1.0)
			assert_gt(step, 0.0)
			if cut.piece(at) != cut.piece(at - 1.0):
				cuts += 1
			else:
				screen += step
				seconds += step / (1.3 if step > 0.5 else 0.9)
				if absf(step - 0.1) > 0.001 and absf(step - 1.0) > 0.001 and cut.time_rate(at) == cut.time_rate(at - 1.0):
					fail_test("%s %.0f m 處一步走了 %.3f m" % [line["name"], at, step])
			at += 1.0
		gut.p("%s:畫面上 %.0f m,略過 %d 次,約 %.0f 分鐘" % [line["name"], screen, cuts, seconds / 60.0])
		assert_lt(cuts, 45)


## 橋、岩壁、鐵鍊、鋼棚,以及路面種類改變的地方都走得到。
func test_changes_along_the_way_are_never_skipped():
	var checked := 0
	for feature: Dictionary in route.features:
		var trail := Journey.new(route, route.line_plan(feature["line"]))
		var cut := TrailCut.new(trail)
		for i in 21:
			var at := lerpf(trail._distance_of_km(feature["from"]), trail._distance_of_km(feature["to"]), i / 20.0)
			checked += 1
			if absf(cut.shown(at) - at) > 0.01:
				fail_test("%s %.2fK 的 %s 被略過" % [feature["line"], feature["from"], feature["kind"]])
				break
	assert_gt(checked, 400)
	for i in range(1, route.sections.size()):
		var section: Dictionary = route.sections[i]
		if section["line"] != route.sections[i - 1]["line"] or section["surface"] == route.sections[i - 1]["surface"]:
			continue
		var trail := Journey.new(route, route.line_plan(section["line"]))
		var at := trail._distance_of_km(section["from"])
		assert_almost_eq(TrailCut.new(trail).shown(at), at, 0.01, "%s %.1fK 路面改變" % [section["line"], section["from"]])


func test_scree_below_the_north_fork_is_walked_whole():
	var trail := Journey.new(route, route.line_plan("north"))
	var cut := TrailCut.new(trail)
	var bottom: float = trail.place_distances()["batongguan_fork"]
	for at in int(bottom):
		if absf(cut.shown(at) - at) > 0.001:
			fail_test("%d m 處被略過" % at)
	assert_eq(cut.piece(1.0), cut.piece(bottom - 1.0))
	assert_almost_eq(cut.time_rate(bottom / 2.0), 0.15, 0.001)
	assert_eq(cut.time_rate(bottom + 5.0), 1.0)
	assert_ne(cut.piece(bottom), cut.piece(trail._distance_of_km(0.5)), "之後照常略過")
	assert_gt(trail.sample(0.0)["position"].y - trail.sample(bottom)["position"].y, 130.0)


func test_picked_spot_is_shown_where_it_is():
	var trail := Journey.new(route, route.line_plan("main"))
	var plain := TrailCut.new(trail)
	var at := 0.0
	while absf(plain.shown(at) - at) < 100.0:   # 平常會併到里程樁旁的地方
		at += 10.0
	assert_almost_eq(TrailCut.new(trail, at).shown(at), at, 0.01)


func test_distance_to_the_next_cut():
	var trail := Journey.new(route, route.line_plan("main"))
	var cut := TrailCut.new(trail)
	assert_gt(cut.to_cut(0.0), 5.0)
	var least := INF
	for at in int(trail.total_length):
		least = minf(least, cut.to_cut(at))
	assert_lt(least, 0.1)
