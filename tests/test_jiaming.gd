extends GutTest
## 嘉明湖:走法、湖盆地形與山頂的另一條下山路。與測繪、登山紀錄和實走照片的核對見 docs/jiaming-check.md。

var route: RouteNetwork
var terrain: TerrainData
var trails := {}


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/jiaming/route.json")
	terrain = TerrainData.load_file("res://data/jiaming/terrain.bin")
	for line: Dictionary in route.lines:
		trails[line["id"]] = Journey.new(route, route.line_plan(line["id"]))


func _lake() -> Dictionary:
	return route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "lake")[0]


func _center(ring: Array) -> Vector2:
	var sum := Vector2.ZERO
	for point: Array in ring:
		sum += Vector2(point[0], point[1])
	return sum / ring.size()


func _trip() -> Expedition:
	var weather := Weather.new(3)
	weather.hours.fill(Weather.Kind.CLEAR)
	return Expedition.new(Journey.new(route, route.line_plan("main")), weather, Gear.load_file(), 3)


func _option(journey: Journey, target: String) -> Dictionary:
	return journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == target)[0]


func test_places_in_order():
	var last := -1.0
	for id: String in ["trailhead", "viewdeck", "trail_gate", "xiangyang_hut", "black_fork", "famous_tree", "cliff", "xiangyang_fork",
			"jiaming_hut", "north_view", "welcome", "sancha_fork", "lake_fork", "lake"]:
		var at: float = trails["main"].place_distances()[id]
		assert_gt(at, last, id)
		last = at
	assert_eq(route.places_with("hut").map(func(p: Dictionary) -> String: return p["name"]), ["向陽山屋", "嘉明湖山屋"])
	assert_eq(route.first_with("goal"), "lake")
	for known: Array in [["xiangyang", 3603.0, 10.0], ["sancha", 3496.0, 5.0], ["xiangyang_hut", 2850.0, 15.0], ["jiaming_hut", 3350.0, 20.0], ["lake", 3310.0, 12.0], ["trailhead", 2330.0, 15.0]]:
		assert_almost_eq(float(route.place(known[0])["elevation"]), known[1], known[2], known[0])


## 湖是真的凹下去的水盆:水面以內的地形都在水下,湖岸露出水面,步道沿岸走但不踩水。
func test_lake_sits_in_its_basin():
	var lake := _lake()
	var center := _center(lake["ring"])
	var level: float = lake["level"]
	assert_lt(terrain.height_at(center.x, center.y), level - 3.0)
	for point: Array in lake["ring"]:
		var edge := Vector2(point[0], point[1])
		var out := (edge - center).normalized()
		var inner := edge - out * 6.0
		var beach := edge + out * 8.0
		assert_lt(terrain.height_at(inner.x, inner.y), level - 0.2)
		assert_between(terrain.height_at(beach.x, beach.y), level + 0.3, level + 6.0)
	var size := Vector2.ZERO
	for point: Array in lake["ring"]:
		size = size.max((Vector2(point[0], point[1]) - center).abs() * 2.0)
	assert_between(size.x, 65.0, 95.0)
	assert_between(size.y, 105.0, 135.0)
	var closest := INF
	var trail: Journey = trails["main"]
	for i in int(trail.total_length):
		var at: Vector3 = trail.sample(i)["position"]
		var gap := INF
		for point: Array in lake["ring"]:
			gap = minf(gap, Vector2(at.x, at.z).distance_to(Vector2(point[0], point[1])))
		closest = minf(closest, gap)
		if gap < 40.0:
			assert_gt(at.y, level + 0.4)
	assert_lt(closest, 14.0, "走得到水邊")


## 稜線上的岔路看不到湖(草坡擋住),往下轉過 12.92K 之後整個湖面都在眼前。
func test_lake_appears_on_the_way_down():
	var lake := _lake()
	var center := _center(lake["ring"])
	for from: Array in [["main", 12.94], ["main", 12.98], ["main", 13.02], ["main", 12.72]]:
		var trail: Journey = trails[from[0]]
		var eye: Vector3 = trail.sample(trail._distance_of_km(from[1]))["position"] + Vector3.UP * 1.6
		var seen := 0
		for i in range(0, 72, 6):
			var spot := center + (Vector2(lake["ring"][i][0], lake["ring"][i][1]) - center) * 0.8
			var goal := Vector3(spot.x, lake["level"], spot.y)
			var clear := true
			for k in range(1, 60):
				var here := eye.lerp(goal, k / 60.0)
				clear = clear and terrain.height_at(here.x, here.z) < here.y + 0.05
			seen += int(clear)
		if from[1] < 12.8:
			assert_eq(seen, 0, "岔路還看不到")
		else:
			assert_gt(seen, 9, "%s %.2fK 看得到 %d/12" % [from[0], from[1], seen])


## 上三叉山後由東坡下到湖邊:路線接得起來,兩座山與湖都算到。
func test_over_sancha_and_down_to_the_lake():
	var trip := _trip()
	var journey := trip.journey
	journey.go_to("sancha_fork")
	journey.pace = Journey.Pace.FAST
	trip.advance(1200.0)
	journey.start_at("main", journey.place_distances()["sancha_fork"])
	assert_eq(journey.choosing, "sancha_fork")
	trip.choose(_option(journey, "sancha"))
	journey.pace = Journey.Pace.FAST
	journey.advance(60.0)
	assert_eq(journey.choosing, "sancha")
	assert_has(trip.peaks, "sancha")
	assert_eq(trip.detours(), [], "山頂只有下山的路,不列出自己")
	trip.choose(_option(journey, "lake_fork"))
	journey.pace = Journey.Pace.FAST
	journey.advance(60.0)
	assert_eq(journey.choosing, "lake_fork")
	trip.choose(_option(journey, "lake"))
	journey.pace = Journey.Pace.FAST
	journey.advance(60.0)
	assert_has(trip.peaks, "lake")


func test_whole_trip_ends_at_the_trailhead():
	var trip := _trip()
	trip.exploring = true   # 只看走不走得通,不算體力
	var journey := trip.journey
	journey.go_to("lake")
	journey.pace = Journey.Pace.FAST
	journey.advance(3000.0)
	assert_eq(trip.peaks, ["lake"])
	trip.exploring = false
	journey.go_to("trailhead")
	journey.pace = Journey.Pace.FAST
	journey.advance(3000.0)
	assert_eq(trip.exit_id, "trailhead")
	assert_eq(trip.result()["title"], "抵達嘉明湖並下山")
	assert_eq(trip.result()["score"], 70)


## 三天兩夜的常見走法,一天的路不超過大家實際花的時間。
func test_times_match_published_plans():
	var up := func(from: String, to: String) -> float: return route.measure(route.plan_between(from, to))["minutes"]
	assert_between(up.call("trailhead", "xiangyang_hut"), 120.0, 180.0, "林業署:2 至 3 小時")
	assert_between(up.call("xiangyang_hut", "jiaming_hut"), 180.0, 270.0)
	assert_between(up.call("jiaming_hut", "lake"), 150.0, 220.0)
	assert_between(up.call("jiaming_hut", "trailhead"), 230.0, 320.0, "約 4 至 5 小時")


## 大崩壁就在步道西側:一步之外急降,而且標成裸露的坡面。
func test_great_cliff_drops_beside_the_trail():
	var trail: Journey = trails["main"]
	var falls := 0
	for km: float in [6.4, 6.45, 6.5, 6.55, 6.6, 6.65, 6.7]:
		var at: Vector3 = trail.sample(trail._distance_of_km(km))["position"]
		falls += int(at.y - terrain.height_at(at.x - 150.0, at.z) > 60.0)
	assert_gt(falls, 4)
	var map := GroundMap.new(terrain)
	for area: Dictionary in route.screes:
		map.add_area(area["ring"], area["pale"])
	var bare := 0
	for x in range(100, 1300, 50):
		var spot := Vector2(trail.sample(trail._distance_of_km(6.55))["position"].x - x, trail.sample(trail._distance_of_km(6.55))["position"].z)
		bare += int(map.at(spot.x, spot.y) > 0.5 and map.at(spot.x, spot.y, GroundMap.PALE) > 0.5)
	assert_gt(bare, 10, "往西一大片都是裸露的碎石")
	assert_lt(map.at(trail.sample(trail._distance_of_km(11.3))["position"].x, trail.sample(trail._distance_of_km(11.3))["position"].z), 0.1, "草坡不是崩壁")


func test_new_checks_reject_broken_data():
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/jiaming/route.json"))
	assert_eq(RoutePack._route_problem(data), "")
	var broken := data.duplicate(true)
	broken["screes"][0]["ring"] = [[1, 2]]
	assert_eq(RoutePack._route_problem(broken), "screes")
	broken = data.duplicate(true)
	for feature: Dictionary in broken["features"]:
		if feature["kind"] == "lake":
			feature.erase("level")
	assert_eq(RoutePack._route_problem(broken), "features 的 lake")
