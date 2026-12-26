extends GutTest
## 奇萊南華的地形、路線與里程。高程與實測的比對見 docs/qilai-gps-check.md。

var route: RouteNetwork
var terrain: TerrainData
var trails := {}


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/qilai/route.json")
	terrain = TerrainData.load_file("res://data/qilai/terrain.bin")
	for line: Dictionary in route.lines:
		trails[line["id"]] = Journey.new(route, route.line_plan(line["id"]))


func _end(line: String) -> Vector3:
	return trails[line].sample(trails[line].total_length)["position"]


func _highest_near(at: Vector3) -> float:
	var top := 0.0
	for dx in range(-40, 41, 10):
		for dz in range(-40, 41, 10):
			top = maxf(top, terrain.height_at(at.x + dx, at.z + dz))
	return top


func test_main_line_goes_from_yuntian_temple_to_south_peak():
	assert_eq(route.places_with("start").map(func(p): return p["name"]), ["雲天宮登山口"])
	assert_eq(route.places_with("exit").map(func(p): return p["name"]), ["雲天宮登山口"])
	assert_eq(route.places_with("goal").map(func(p): return p["name"]), ["奇萊南峰"])
	assert_eq(route.places_with("hut").map(func(p): return p["name"]), ["天池山莊"])
	var last := -1.0
	for id: String in ["trailhead", "old_road", "yunhai", "tianchi", "tianchi_fork", "south_peak"]:
		var at: float = trails["main"].place_distances()[id]
		assert_gt(at, last, id)
		last = at


## 舊的屯原登山口(OSM 24.05056, 121.21521)附近沒有任何可走的路。
func test_the_collapsed_road_is_closed():
	var closed := Vector2(2990.0, 4364.0)
	var gap := INF
	for trail: Journey in trails.values():
		for at in range(0, int(trail.total_length), 10):
			var here: Vector3 = trail.sample(at)["position"]
			gap = minf(gap, Vector2(here.x, here.z).distance_to(closed))
	assert_gt(gap, 300.0)
	assert_true(route.branches.any(func(b: Dictionary) -> bool: return b["at"] == "old_road" and b["name"] == "屯原登山口" and not b["open"]))
	assert_false(route.has_choice("old_road"))


func test_known_elevations():
	assert_almost_eq(_highest_near(_end("main")), 3358.0, 10.0, "奇萊南峰")
	assert_almost_eq(_highest_near(_end("nanhua")), 3184.0, 10.0, "南華山")


## 10K 里程樁,OSM 24.04931, 121.26415 換算;雲天宮的 0K 接上原步道的里程。
func test_mileage_matches_the_old_road_markers():
	var marker := Vector2(7964.0, 4500.0)
	var trail: Journey = trails["main"]
	var best := {"gap": INF, "km": 0.0}
	var last := -1.0
	for at in range(0, int(trail.total_length), 5):
		var here := trail.sample(at)
		if here["km"] <= last:
			fail_test("里程在 %d m 處沒有增加" % at)
			return
		last = here["km"]
		var gap := Vector2(here["position"].x, here["position"].z).distance_to(marker)
		if gap < best["gap"]:
			best = {"gap": gap, "km": here["km"]}
	assert_lt(best["gap"], 15.0)
	assert_almost_eq(best["km"], 10.0, 0.02)


func test_side_lines_leave_from_their_forks():
	for item: Array in [["nanhua", "tianchi_fork", 1.5], ["guangbei", "tianchi", 2.7]]:
		var trail: Journey = trails[item[0]]
		var main: Journey = trails["main"]
		assert_lt(trail.sample(0.0)["position"].distance_to(main.sample(main.place_distances()[item[1]])["position"]), 0.5, item[1])
		assert_almost_eq(trail.sample(trail.total_length)["km"], item[2], 0.001)


func test_grade_surface_and_ground():
	for line: String in trails:
		var trail: Journey = trails[line]
		var grade := 0.0
		var cover := -INF
		for at in range(0, int(trail.total_length) - 10, 5):
			var a: Vector3 = trail.sample(at)["position"]
			var b: Vector3 = trail.sample(at + 10.0)["position"]
			grade = maxf(grade, absf(b.y - a.y) / 10.0)
			cover = maxf(cover, terrain.height_at(a.x, a.z) - a.y)
		assert_lt(grade, 0.65, line)
		assert_lt(cover, 0.0, line)
		for i in int(trail.sample(trail.total_length)["km"] * 10.0) + 1:
			assert_true(route.surface_at(line, i / 10.0) in ["forest", "grass", "rubble"], "%s %.1fK" % [line, i / 10.0])


func test_suspension_bridges_are_straight_over_a_gully():
	var spans := route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "suspension")
	assert_eq(spans.size(), 4)
	for span: Dictionary in spans:
		var trail: Journey = trails[span["line"]]
		var a := trail._distance_of_km(span["from"])
		var b := trail._distance_of_km(span["to"])
		var middle: Vector3 = trail.sample((a + b) / 2.0)["position"]
		var level: float = (trail.sample(a)["position"].y + trail.sample(b)["position"].y) / 2.0
		assert_almost_eq(middle.y, level, 0.3, "%.2fK" % span["from"])
		assert_gt(middle.y - terrain.height_at(middle.x, middle.z), 3.0, "%.2fK 橋下是溪溝" % span["from"])


func test_buildings_do_not_block_the_trail():
	var half := {"tianchi": Vector2(9.5, 3.5), "depot": Vector2(6.0, 2.8), "temple": Vector2(4.5, 3.75), "monument": Vector2(1.65, 1.65)}
	assert_eq(route.buildings.size(), 4)
	for building: Dictionary in route.buildings:
		var place := Transform3D(Basis.looking_at(Vector3(building["facing"][0], 0, building["facing"][1])), Vector3(building["x"], 0, building["z"]))
		var middle: float = {"tianchi": 3.2, "depot": 1.4, "temple": 1.6, "monument": 0.0}[building["kind"]]
		var gap := INF
		for trail: Journey in trails.values():
			for at in range(0, int(trail.total_length) + 1, 2):
				var local: Vector3 = place.affine_inverse() * (trail.sample(at)["position"] * Vector3(1, 0, 1))
				gap = minf(gap, Vector2(maxf(absf(local.x) - half[building["kind"]].x, 0.0), maxf(absf(local.z - middle) - half[building["kind"]].y, 0.0)).length())
		assert_gt(gap, 1.2, building["at"])


## 天池在天池岔路旁,步道西側;形狀取自 OSM,約 35 × 17 公尺。
func test_tianchi_pond_lies_below_the_trail():
	var ponds := route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "lake")
	assert_eq(ponds.size(), 1)
	if ponds.is_empty():
		return
	var pond: Dictionary = ponds[0]
	assert_true(pond["muddy"])
	var box := Rect2(Vector2(pond["ring"][0][0], pond["ring"][0][1]), Vector2.ZERO)
	for point: Array in pond["ring"]:
		box = box.expand(Vector2(point[0], point[1]))
	assert_between(box.size.x, 11.0, 20.0)
	assert_between(box.size.y, 28.0, 38.0)
	var level: float = pond["level"]
	var center := box.get_center()
	assert_lt(terrain.height_at(center.x, center.y), level - 0.8, "中央有水")
	for point: Array in pond["ring"]:
		var edge := Vector2(point[0], point[1])
		var bank := edge + (edge - center).normalized() * 3.0
		assert_gt(terrain.height_at(bank.x, bank.y), level, "四周的岸都高過水面")
	var closest := INF
	for i in int(trails["main"].total_length):
		var at: Vector3 = trails["main"].sample(i)["position"]
		var gap := INF
		for point: Array in pond["ring"]:
			gap = minf(gap, Vector2(at.x, at.z).distance_to(Vector2(point[0], point[1])))
		closest = minf(closest, gap)
		if gap < 15.0:
			assert_gt(at.y, level + 0.4)
	assert_between(closest, 4.0, 14.0, "走過池邊,但不踩進水裡")
