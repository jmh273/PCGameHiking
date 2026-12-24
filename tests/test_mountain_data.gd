extends GutTest

const FOLDER := "res://data/yushan/"

var route: RouteNetwork
var terrain: TerrainData
var journey: Journey


func before_all() -> void:
	route = RouteNetwork.load_file(FOLDER + "route.json")
	terrain = TerrainData.load_file(FOLDER + "terrain.bin")
	journey = Journey.new(route, route.line_plan("main"))


func _highest_near(x: float, z: float) -> float:
	var top := 0.0
	for dx in range(-40, 41, 10):
		for dz in range(-40, 41, 10):
			top = maxf(top, terrain.height_at(x + dx, z + dz))
	return top


func test_known_elevations():
	# 玉山西峰不在主線上;座標由 OSM 120.9337289, 23.4718712 換算。
	assert_almost_eq(_highest_near(7772.0, 5744.0), 3518.0, 10.0, "玉山西峰(森林)")
	var top: Vector3 = journey.sample(journey.total_length)["position"]
	assert_almost_eq(_highest_near(top.x, top.z), 3952.0, 10.0, "玉山主峰")
	# 山莊在陡坡上,只看所在位置;OSM 120.94973, 23.46660。
	assert_almost_eq(terrain.height_at(9405.0, 6324.0), 3402.0, 10.0, "排雲山莊")


func test_route_has_start_goal_exit_and_410_minutes():
	assert_eq(route.places_with("start").map(func(p): return p["name"]), ["塔塔加登山口"])
	assert_eq(route.places_with("exit").map(func(p): return p["name"]), ["塔塔加登山口"])
	assert_eq(route.places_with("goal").map(func(p): return p["name"]), ["玉山主峰"])
	var total := 0.0
	for step in journey.plan:
		total += route.minutes(step["index"], step["forward"])
	assert_almost_eq(total, 410.0, 0.001)


func test_mileage_increases_and_matches_marker():
	var last := -1.0
	var nearest := {"gap": INF, "km": 0.0}
	# 4K 里程樁,OSM 120.9250148, 23.4701631。
	var marker := Vector2(6882.0, 5932.0)
	var at := 0.0
	while at <= journey.total_length:
		var here := journey.sample(at)
		if here["km"] < last:
			fail_test("里程在 %.0f m 處減少" % at)
		last = here["km"]
		var gap := Vector2(here["position"].x, here["position"].z).distance_to(marker)
		if gap < nearest["gap"]:
			nearest = {"gap": gap, "km": here["km"]}
		at += 5.0
	assert_almost_eq(journey.sample(journey.total_length)["km"], 10.9, 0.001)
	assert_lt(nearest["gap"], 15.0)
	assert_almost_eq(nearest["km"], 4.0, 0.02)


func test_trail_grade_and_surface_above_terrain():
	for line: Dictionary in route.lines:
		var trail := Journey.new(route, route.line_plan(line["id"]))
		var worst_grade := 0.0
		var worst_cover := -INF
		var place := 0.0
		var at := 0.0
		while at <= trail.total_length - 10.0:
			var a: Vector3 = trail.sample(at)["position"]
			var b: Vector3 = trail.sample(at + 10.0)["position"]
			worst_grade = maxf(worst_grade, absf(b.y - a.y) / 10.0)
			var cover := terrain.height_at(a.x, a.z) - a.y
			if cover > worst_cover:
				worst_cover = cover
				place = at
			at += 5.0
		assert_lt(worst_grade, 0.9 if line["id"] == "front" else 0.65, line["name"])
		assert_lt(worst_cover, 0.0, "%s:地形在 %.0f m 處高於路面" % [line["name"], place])


func test_side_lines_join_the_fork_and_reach_the_peak():
	for item: Array in [["front", "front_fork", 0.8, 3239.0], ["west", "paiyun", 2.2, 3518.0], ["north", "north_fork", 1.9, 3858.0]]:
		var trail := Journey.new(route, route.line_plan(item[0]))
		var start: Vector3 = trail.sample(0.0)["position"]
		assert_lt(start.distance_to(journey.sample(journey.place_distances()[item[1]])["position"]), 0.5, item[1])
		var last := -1.0
		for at in range(0, int(trail.total_length), 5):
			var km: float = trail.sample(at)["km"]
			assert_true(km > last)
			last = km
		var top := trail.sample(trail.total_length)
		assert_almost_eq(top["km"], item[2], 0.001)
		assert_almost_eq(_highest_near(top["position"].x, top["position"].z), item[3], 12.0, item[0])


## 三條公開 GPS 軌跡在岔路後 200 公尺各降 117 到 121 公尺,見 docs/yushan-gps-check.md。
func test_descent_from_the_north_fork_matches_gps():
	var trail := Journey.new(route, route.line_plan("north"))
	assert_almost_eq(trail.sample(0.0)["position"].y - trail.sample(200.0)["position"].y, 120.0, 8.0)


func test_shrine_is_a_short_marked_estimate_from_the_west_peak():
	var line: Dictionary = route.lines.filter(func(l: Dictionary) -> bool: return l["id"] == "shrine")[0]
	assert_true(line.get("approximate", false), "路徑為推估")
	var west := Journey.new(route, route.line_plan("west"))
	var trail := Journey.new(route, route.line_plan("shrine"))
	assert_lt(trail.sample(0.0)["position"].distance_to(west.sample(west.total_length)["position"]), 0.5)
	assert_between(trail.total_length, 100.0, 150.0)
	var shrine: Dictionary = route.buildings.filter(func(b: Dictionary) -> bool: return b["kind"] == "shrine")[0]
	var end: Vector3 = trail.sample(trail.total_length)["position"]
	assert_between(Vector2(end.x - shrine["x"], end.z - shrine["z"]).length(), 3.5, 8.0, "停在祠前")
	var way := (end - (trail.sample(trail.total_length - 3.0)["position"] as Vector3)).slide(Vector3.UP).normalized()
	assert_gt(way.dot(Vector3(shrine["x"] - end.x, 0, shrine["z"] - end.z).normalized()), 0.9, "面向小祠")


func test_unverified_places_are_marked():
	var approximate := route.places.filter(func(p): return p["approximate"]).map(func(p): return p["name"])
	assert_eq(approximate, ["大峭壁", "圓柏與碎石坡", "風口"])


func test_every_part_has_a_surface():
	for line: Dictionary in route.lines:
		var trail := Journey.new(route, route.line_plan(line["id"]))
		for i in int(trail.sample(trail.total_length)["km"] * 10.0) + 1:
			assert_true(route.surface_at(line["id"], i / 10.0) in ["forest", "rubble", "scree", "rock"], "%s %.1fK" % [line["name"], i / 10.0])


func test_pavilion_stands_on_level_ground():
	var pad: Dictionary = route.buildings.filter(func(b): return b["at"] == "menglu")[0]
	var low := INF
	var high := -INF
	for x in range(-2, 3):
		for z in range(-2, 3):
			var height := terrain.height_at(pad["x"] + x, pad["z"] + z)
			low = minf(low, height)
			high = maxf(high, height)
	assert_lt(high - low, 0.6)
