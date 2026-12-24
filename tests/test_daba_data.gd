extends GutTest
## 大霸群峰的地形、路線與里程。與公開軌跡的比對見 docs/daba-gps-check.md。

const LINES := {"jiali": ["jiali_fork", 1.0], "yize": ["yize_fork", 0.3], "xiaoba": ["daba", 0.8]}

var route: RouteNetwork
var terrain: TerrainData
var trails := {}


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/daba/route.json")
	terrain = TerrainData.load_file("res://data/daba/terrain.bin")
	for line: Dictionary in route.lines:
		trails[line["id"]] = Journey.new(route, route.line_plan(line["id"]))


func _names(key: String) -> Array:
	return route.places_with(key).map(func(p: Dictionary) -> String: return p["name"])


func _highest_near(at: Vector3) -> float:
	var top := 0.0
	for dx in range(-40, 41, 10):
		for dz in range(-40, 41, 10):
			top = maxf(top, terrain.height_at(at.x + dx, at.z + dz))
	return top


func test_starts_at_guanwu_and_goes_to_the_foot_of_dabajian():
	assert_eq(_names("start"), ["觀霧"])
	assert_eq(_names("exit"), ["觀霧"])
	assert_eq(_names("hut"), ["九九山莊"])
	assert_eq(_names("goal"), ["大霸尖山"])
	assert_eq(_names("peak"), ["加利山", "伊澤山", "小霸尖山"], "加上大霸共四座百岳")
	var last := -1.0
	for id: String in ["trailhead", "picnic", "falls", "madara", "jiujiu", "jiali_fork", "yize_fork", "zhongba", "zhongba_flat", "daba"]:
		var at: float = trails["main"].place_distances()[id]
		assert_gt(at, last, id)
		last = at


## 霸頂禁止攀登:路線只到岩塔腳下,所有步道都離峰頂有一段距離與高度。
func test_no_trail_climbs_the_tower():
	var tower: Dictionary = route.peaks.filter(func(p: Dictionary) -> bool: return p["name"] == "大霸尖山")[0]
	for line: String in trails:
		for at in range(0, int(trails[line].total_length), 5):
			var here: Vector3 = trails[line].sample(at)["position"]
			if Vector2(here.x - tower["x"], here.z - tower["z"]).length() < 150.0:
				assert_lt(here.y, tower["y"] - 80.0, "%s %d m" % [line, at])


func test_known_elevations():
	var tower: Dictionary = route.peaks.filter(func(p: Dictionary) -> bool: return p["name"] == "大霸尖山")[0]
	assert_almost_eq(_highest_near(Vector3(tower["x"], 0, tower["z"])), 3492.0, 12.0, "大霸尖山")
	for item: Array in [["jiali", 3112.0], ["yize", 3297.0], ["xiaoba", 3418.0]]:
		assert_almost_eq(_highest_near(trails[item[0]].sample(trails[item[0]].total_length)["position"]), item[1], 10.0, item[0])
	var jiujiu: Vector3 = trails["main"].sample(trails["main"].place_distances()["jiujiu"])["position"]
	assert_almost_eq(jiujiu.y, 2699.0, 20.0, "九九山莊")


## 林道與步道各自從 0 起算;畫面上的里程與現場的里程樁相同。
func test_mileage_restarts_at_the_trailhead():
	var main: Journey = trails["main"]
	var shown := func(id: String) -> float: return route.shown_km("main", main.sample(main.place_distances()[id])["km"])
	assert_almost_eq(shown.call("picnic"), 9.9, 0.01)
	assert_almost_eq(shown.call("madara"), 0.0, 0.01)
	assert_almost_eq(shown.call("jiujiu"), 4.1, 0.01)
	assert_almost_eq(shown.call("daba"), 11.0, 0.01)
	var last := -1.0
	for at in range(0, int(main.total_length), 5):
		var km: float = main.sample(at)["km"]
		if km <= last:
			fail_test("里程在 %d m 處沒有增加" % at)
			return
		last = km


func test_side_lines_leave_from_their_forks():
	for line: String in LINES:
		var trail: Journey = trails[line]
		var main: Journey = trails["main"]
		assert_lt(trail.sample(0.0)["position"].distance_to(main.sample(main.place_distances()[LINES[line][0]])["position"]), 0.5, line)
		assert_almost_eq(trail.sample(trail.total_length)["km"], LINES[line][1], 0.001)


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
		assert_lt(grade, 0.85 if line == "xiaoba" else 0.65, line)
		assert_lt(cover, 0.0, line)
		for i in int(trail.sample(trail.total_length)["km"] * 10.0) + 1:
			var surface := route.surface_at(line, i / 10.0)
			assert_true(surface in (["road"] if line == "main" and i <= 190 else ["forest", "grass", "rubble"]), "%s %.1fK %s" % [line, i / 10.0, surface])


## 林道開在陡坡上:一側是山壁,另一側是懸崖,包括官方地形留白的 0–4K。
func test_the_forest_road_runs_between_a_wall_and_a_drop():
	var main: Journey = trails["main"]
	for part: Vector2 in [Vector2(0.3, 4.0), Vector2(4.0, 10.0), Vector2(10.0, 18.7)]:
		var walls := 0
		var drops := 0
		var count := 0
		var at := main._distance_of_km(part.x)
		while at < main._distance_of_km(part.y):
			var here: Vector3 = main.sample(at)["position"]
			var sides := []
			for away: float in [-9.0, 9.0]:
				var beside := TrailView.beside(main, at, away)
				sides.append(terrain.height_at(beside.x, beside.z) - here.y)
			walls += int(sides.max() > 4.0)
			drops += int(sides.min() < -8.0)
			count += 1
			at += 20.0
		assert_gt(walls / float(count), 0.8, "%s 山壁" % part)
		assert_gt(drops / float(count), 0.8, "%s 懸崖" % part)


## 林道平緩,全程大致沿著等高線。
func test_the_forest_road_is_gentle():
	var main: Journey = trails["main"]
	var grade := 0.0
	for at in range(0, int(main._distance_of_km(18.9)) - 200, 50):
		grade = maxf(grade, absf(main.sample(at + 200.0)["position"].y - main.sample(at)["position"].y) / 200.0)
	assert_lt(grade, 0.16)


func test_buildings_do_not_block_the_trail():
	assert_eq(route.buildings.map(func(b: Dictionary) -> String: return b["kind"]), ["jiujiu", "zhongba", "rack", "panels"])
	var boxes := {"jiujiu": Rect2(-9.0, -15.2, 18.6, 44.0), "zhongba": Rect2(-4.0, -2.7, 8.0, 6.5), "rack": Rect2(-0.8, -0.8, 1.6, 1.6), "panels": Rect2(-4.2, -1.0, 8.4, 5.5)}
	for building: Dictionary in route.buildings:
		var place := Transform3D(Basis.looking_at(Vector3(building["facing"][0], 0, building["facing"][1])), Vector3(building["x"], 0, building["z"])).affine_inverse()
		var box: Rect2 = boxes[building["kind"]].grow(1.0)
		for line: String in trails:
			for at in range(0, int(trails[line].total_length) + 1, 2):
				var local: Vector3 = place * (trails[line].sample(at)["position"] * Vector3(1, 0, 1))
				if box.has_point(Vector2(local.x, local.z)):
					fail_test("%s 壓到 %s 的 %d m" % [building["kind"], line, at])
					return


## 橋面是兩端之間的直線:步道要沿著橋走,不能偏到橋外。
func test_suspension_bridges_follow_the_trail(mountain: String = use_parameters(Mountains.ALL.keys())):
	var other := RouteNetwork.load_file(Mountains.file(mountain, "route.json"))
	for span: Dictionary in other.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "suspension"):
		var trail := Journey.new(other, other.line_plan(span["line"]))
		var a: Vector3 = trail.sample(trail._distance_of_km(span["from"]))["position"]
		var b: Vector3 = trail.sample(trail._distance_of_km(span["to"]))["position"]
		var off := 0.0
		for i in 21:
			var here: Vector3 = trail.sample(trail._distance_of_km(lerpf(span["from"], span["to"], i / 20.0)))["position"]
			off = maxf(off, Geometry3D.get_closest_point_to_segment(here, a, b).distance_to(here))
		assert_lt(off, 0.7, "%s %.2fK" % [mountain, span["from"]])
