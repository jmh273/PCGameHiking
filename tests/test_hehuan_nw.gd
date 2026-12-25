extends GutTest
## 合歡北西峰:走法、起伏、拉繩與沒有山屋時的規則。與測繪、登山紀錄和實走照片的核對見 docs/hehuan_nw-check.md。

var route: RouteNetwork
var trail: Journey


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/hehuan_nw/route.json")
	trail = Journey.new(route, route.line_plan("main"))


func _trip(kind := Weather.Kind.CLEAR) -> Expedition:
	var weather := Weather.new(3)
	weather.hours.fill(kind)
	return Expedition.new(Journey.new(route, route.line_plan("main")), weather, Gear.load_file(), 3)


func _height(km: float) -> float:
	return trail.sample(trail._distance_of_km(km))["position"].y


func test_places_in_order():
	var last := -1.0
	for id: String in ["trailhead", "reflector_fork", "xiaoxi_fork", "north_peak", "pond_camp", "huagang_fork", "west_peak"]:
		var at: float = trail.place_distances()[id]
		assert_gt(at, last, id)
		last = at
	assert_eq(route.first_with("goal"), "west_peak")
	assert_almost_eq(float(route.place("north_peak")["elevation"]), 3422.0, 10.0)
	assert_almost_eq(float(route.place("west_peak")["elevation"]), 3145.0, 5.0)
	assert_almost_eq(trail.total_length, 6700.0, 60.0, "現場里程樁 6.7K")


## 回程比去程累:目標比中途的北峰低,一路又有好幾個山頭。
func test_ridge_goes_up_and_down():
	var tops := 0
	var climb := 0.0
	var last := _height(1.95)
	var low := last
	var rising := false
	for i in range(196, 671):
		var now := _height(i / 100.0)
		climb += maxf(0.0, now - last)
		if rising:
			if now < last - 0.01:
				rising = false
				tops += int(last - low > 10.0)
				low = now
		elif now > last + 0.01:
			rising = true
			low = last
		last = now
	gut.p("山頭 %d 個,北峰到西峰累積上升 %d 公尺" % [tops, climb])
	assert_between(tops, 4, 9)
	assert_between(climb, 230.0, 420.0)
	assert_gt(_height(1.95) - _height(3.7), 310.0, "北峰到最低的鞍部要下降三百多公尺")


## 進樹林後往西峰的陡下坡:四段岩壁都是往下。
func test_ropes_go_down_towards_the_west_peak():
	var rope: Dictionary = route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "rope")[0]
	assert_eq(rope["walls"].size(), 4)
	var last := rope["from"] as float
	for wall: Array in rope["walls"]:
		assert_gt(wall[0], last)
		assert_gt(wall[1], wall[0])
		last = wall[1]
		var from: float = trail._distance_of_km(wall[0])
		var to: float = trail._distance_of_km(wall[1])
		var drop: float = trail.sample(from)["position"].y - trail.sample(to)["position"].y
		assert_gt(drop / (to - from), 2.0, "超過 63 度")
		assert_between(drop, 3.0, 8.0)
		assert_true(route.roped("main", wall[0]))
	assert_lt(last, rope["to"] as float)


## 兩道拉繩的枕木陡坡,右側(北側)就是崩壁,左側是較緩的草坡。
func test_scarps_are_on_the_steep_side():
	var ground := TerrainData.from_bytes(FileAccess.get_file_as_bytes("res://data/hehuan_nw/terrain.bin"))
	var scarps := route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "scarp")
	assert_eq(scarps.size(), 2)
	for part: Dictionary in scarps:
		var drops := {1.0: 0.0, -1.0: 0.0}
		for i in 11:
			var at: float = trail._distance_of_km(lerpf(part["from"], part["to"], i / 10.0))
			for side: float in drops:
				var spot := TrailView.beside(trail, at, side * 40.0)
				drops[side] += (trail.sample(at)["position"].y - ground.height_at(spot.x, spot.z)) / 11.0
		assert_gt(drops[part["side"]], 18.0)
		assert_gt(drops[part["side"]], drops[-part["side"]] + 5.0)


func test_only_the_reflector_branch_is_open():
	assert_true(route.has_choice("reflector_fork"))
	for id: String in ["xiaoxi_fork", "huagang_fork"]:
		assert_false(route.has_choice(id), id)


## 沒有山屋:途中不能過夜,營地也一樣。
func test_no_hut_on_this_route():
	var trip := _trip()
	assert_eq(trip.hut, "")
	for id: String in ["trailhead", "north_peak", "pond_camp", "west_peak"]:
		trip.journey.distance = trip.journey.place_distances()[id]
		trip.journey.clock = 15 * 60.0
		assert_false(trip.near_hut(), id)
		assert_false(trip.can_sleep(), id)
	trip.sleep()
	assert_eq(trip.journey.clock, 15 * 60.0)


## 反射板繞一趟,再經過北峰走到西峰,原路下山後行程結束。
func test_walk_all_the_way_and_home():
	var trip := _trip()
	trip.exploring = true
	var walk := func() -> void:
		for i in 500:
			trip.set_pace(Journey.PLAYER_PACE)
			trip.advance(5.0)
			if trip.journey.pace == Journey.Pace.STOP:
				return
	walk.call()
	assert_eq(trip.journey.choosing, "reflector_fork")
	trip.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == "reflector")[0])
	walk.call()
	assert_eq(trip.journey.line, "reflector")
	trip.journey.turn_around()
	walk.call()
	trip.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == "west_peak")[0])
	walk.call()
	assert_eq(trip.peaks, ["north_peak", "west_peak"] as Array[String], "經過北峰就算登頂")
	assert_true(trip.at_summit())
	trip.exploring = false
	trip.retreat("trailhead")
	trip.state.stamina = 100.0
	for i in 400:
		trip.state.stamina = 100.0
		trip.state.water = 100.0
		trip.state.temperature = 37.0
		trip.set_pace(Journey.PLAYER_PACE)
		trip.advance(5.0)
		if trip.is_over():
			break
	assert_eq(trip.exit_id, "trailhead")
	assert_eq(trip.result()["title"], "登頂並下山")
	assert_eq(trip.result()["score"], 80)


func test_a_prepared_day_trip_is_winnable():
	var wins := 0
	for seed_value in 12:
		wins += int(Strategies.run(route, Strategies.ALL["單日穩走"], seed_value)["outcome"] == "summit")
	gut.p("單日穩走 %d / 12" % wins)
	assert_gt(wins, 4)


## 山頂的步道不切進地裡:左右 10 公尺內的地面最多高出一公尺半。
func test_north_peak_is_not_in_a_trench():
	var terrain := Mountains.terrain("hehuan_nw")
	var trail := Journey.new(route, route.line_plan("main"))
	var top := trail._distance_of_km(1.95)
	var here: Vector3 = trail.sample(top)["position"]
	var side := (trail.sample(top + 1.0)["position"] - trail.sample(top - 1.0)["position"] as Vector3).slide(Vector3.UP).normalized().cross(Vector3.UP)
	for away: float in [-10.0, -6.0, 6.0, 10.0]:
		var spot := here + side * away
		assert_lt(terrain.height_at(spot.x, spot.z) - here.y, 1.5, str(away))
