extends GutTest
## 奇萊主北:走法、拉繩攀爬的規則與地形。與測繪、登山紀錄和實走照片的核對見 docs/qilai-north-check.md。

var route: RouteNetwork
var trails := {}


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/qilai_north/route.json")
	for line: Dictionary in route.lines:
		trails[line["id"]] = Journey.new(route, route.line_plan(line["id"]))


func _trip(kind := Weather.Kind.CLEAR) -> Expedition:
	var weather := Weather.new(3)
	weather.hours.fill(kind)
	return Expedition.new(Journey.new(route, route.line_plan("main")), weather, Gear.load_file(), 3)


func test_places_in_order():
	var last := -1.0
	for id: String in ["trailhead", "xiaoqilai", "heishuitang", "chenggong", "lower_fork", "ridge_fork", "qilai_hut", "karuolou_fork", "main_peak"]:
		var at: float = trails["main"].place_distances()[id]
		assert_gt(at, last, id)
		last = at
	assert_eq(route.places_with("hut").map(func(p: Dictionary) -> String: return p["name"]), ["成功山屋", "奇萊山屋"])
	assert_eq(route.first_with("goal"), "main_peak")
	assert_almost_eq(float(route.place("main_peak")["elevation"]), 3560.0, 10.0)
	assert_almost_eq(float(route.place("north_peak")["elevation"]), 3607.0, 10.0)
	assert_almost_eq(float(route.place("heishuitang")["elevation"]), 2720.0, 15.0, "全線最低處")


## 北峰最後兩百多公尺是連續拉繩的陡坡:一階階近垂直的岩壁,中間有落腳處。
func test_north_peak_needs_the_rope():
	var rope: Dictionary = route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "rope" and f["line"] == "north")[0]
	assert_eq(rope["walls"].size(), 7)
	var trail: Journey = trails["north"]
	for wall: Array in rope["walls"]:
		var from: float = trail._distance_of_km(wall[0])
		var to: float = trail._distance_of_km(wall[1])
		var high: float = trail.sample(to)["position"].y - trail.sample(from)["position"].y
		assert_gt(high / (to - from), 2.0, "超過 63 度")
		assert_between(high, 5.0, 12.0)
		assert_true(route.roped("north", wall[0]))
	assert_false(route.roped("north", 1.0), "三岔路後先走平緩稜線")
	var last := 0.0
	for at in range(int(trail._distance_of_km(rope["from"])), int(trail.total_length)):
		var y: float = trail.sample(at)["position"].y
		assert_gte(y, last - 0.05, "%d m 一路往上" % at)
		last = y


func test_ropes_also_cross_the_gullies_in_the_photos():
	for km: float in [5.15, 5.87, 6.15]:
		assert_true(route.roped("main", km), "%.2fK" % km)


## 拉繩比同一坡度的步道累,登山杖幫不上忙;雨天岩面濕滑,走得更慢。
func test_climbing_costs_more():
	var around := {"pace": Journey.PLAYER_PACE, "climbing": true, "elevation": 3500.0, "temperature": 10.0, "wind": 0.0, "rain": false, "fog": false, "resting": false}
	var left := {}
	for roped: bool in [false, true]:
		var state := HikerState.new()
		for i in 30:
			state.tick(around.merged({"roped": roped}), Gear.load_file())
		left[roped] = 100.0 - state.stamina
	assert_almost_eq(left[true] / left[false], HikerState.ROPED, 0.02)
	var slow := {}
	for kind: int in [Weather.Kind.CLEAR, Weather.Kind.RAIN]:
		var trip := _trip(kind)
		trip.journey.start_at("north", trails["north"]._distance_of_km(1.3))
		trip.advance(1.0)
		slow[kind] = trip.journey.slowdown
	assert_gt(slow[Weather.Kind.RAIN] / slow[Weather.Kind.CLEAR], 1.3)


func test_both_huts_can_be_slept_in():
	var trip := _trip()
	for id: String in ["chenggong", "qilai_hut"]:
		trip.journey.distance = trip.journey.place_distances()[id]
		trip.journey.clock = 15 * 60.0
		assert_eq(trip.hut, id)
		assert_true(trip.can_sleep(), id)
	trip.journey.distance = trip.journey.place_distances()["xiaoqilai"]
	assert_false(trip.near_hut())


func test_the_closed_shortcut_cannot_be_walked():
	for id: String in ["lower_fork", "north_fork", "karuolou_fork"]:
		assert_false(route.has_choice(id), id)
	assert_true(route.has_choice("ridge_fork"))


## 走完兩座山頂:回程從黑水塘到小奇萊要再爬約四百公尺。
func test_both_peaks_then_home():
	var trip := _trip()
	trip.exploring = true
	var walk := func() -> void:
		for i in 500:
			trip.set_pace(Journey.PLAYER_PACE)
			trip.advance(5.0)
			if trip.journey.pace == Journey.Pace.STOP:
				return
	walk.call()
	assert_eq(trip.journey.choosing, "ridge_fork")
	trip.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == "north_peak")[0])
	walk.call()
	trip.journey.turn_around()
	walk.call()
	trip.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == "main_peak")[0])
	walk.call()
	assert_eq(trip.peaks, ["north_peak", "main_peak"] as Array[String])
	trip.exploring = false
	trip.exit_id = "trailhead"
	assert_eq(trip.result()["title"], "登頂並下山")
	assert_gt(trails["main"].sample(trails["main"].place_distances()["xiaoqilai"])["position"].y - trails["main"].sample(trails["main"].place_distances()["heishuitang"])["position"].y, 380.0)


func test_a_prepared_trip_is_winnable():
	var wins := 0
	for seed_value in 12:
		wins += int(Strategies.run(route, Strategies.ALL["主北兩峰"], seed_value)["outcome"] == "summit")
	assert_gt(wins, 4)
	gut.p("主北兩峰 %d / 12" % wins)
