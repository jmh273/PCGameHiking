extends GutTest
## 合歡群峰:沿台 14 甲線串起南峰、主峰、東峰、尖山與石門山。與測繪、登山紀錄和實走照片的核對見 docs/hehuan-check.md。

const FIVE := {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "poles": 1, "headlamp": 1, "water": 2, "food": 2, "altitude_medicine": 1},
		"sleep": true, "turn_back": true, "peaks": ["south_peak", "main_peak", "east_peak"]}

var route: RouteNetwork
var trails := {}


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/hehuan/route.json")
	for line: Dictionary in route.lines:
		trails[line["id"]] = Journey.new(route, route.line_plan(line["id"]))


func _trip(kind := Weather.Kind.CLEAR) -> Expedition:
	var weather := Weather.new(3)
	weather.hours.fill(kind)
	return Expedition.new(Journey.new(route, route.line_plan("main")), weather, Gear.load_file(), 3)


func _walk(trip: Expedition) -> void:
	for i in 500:
		if trip.is_over():
			return
		trip.set_pace(Journey.PLAYER_PACE)
		trip.advance(5.0)
		if trip.journey.pace == Journey.Pace.STOP:
			return


func test_places_in_order():
	var last := -1.0
	for id: String in ["kunyang", "south_fork", "kunyang_rest", "main_fork", "wuling", "songxue_fork", "jian", "shimen_start", "shimen"]:
		var at: float = trails["main"].place_distances()[id]
		assert_gt(at, last, id)
		last = at
	last = -1.0
	for id: String in ["songxue", "lift", "east_peak"]:
		var at: float = trails["east"].place_distances()[id]
		assert_gt(at, last, id)
		last = at
	assert_eq(route.first_with("goal"), "shimen")
	assert_eq(route.places_with("hut").map(func(p: Dictionary) -> String: return p["name"]), ["松雪樓"])


func test_elevations_match_the_signs():
	var signs := {"kunyang": 3070.0, "south_peak": 3220.0, "wuling": 3275.0, "main_peak": 3417.0, "east_peak": 3421.0, "jian": 3217.0, "shimen": 3237.0}
	for id: String in signs:
		assert_almost_eq(float(route.place(id)["elevation"]), signs[id], 10.0, id)
	assert_almost_eq(float(route.place("songxue")["elevation"]), 3150.0, 30.0, "地形資料比牌子上的 3150 低")


## 昆陽在公路 29.0K 附近,所以步道里程加 29 就是公路里程牌。武嶺是整段公路的最高點。
func test_the_road_matches_its_kilometre_posts():
	assert_almost_eq(float(route.place("wuling")["km"]) + 29.0, 31.4, 0.15)
	var trail: Journey = trails["main"]
	var top := -INF
	var top_km := 0.0
	for i in int(trail._distance_of_km(3.8)):
		var here := trail.sample(i)
		if here["position"].y > top:
			top = here["position"].y
			top_km = here["km"]
	assert_almost_eq(top_km, float(route.place("wuling")["km"]), 0.15)
	assert_almost_eq(top, 3275.0, 8.0)
	assert_eq(route.surface_at("main", 1.0), "asphalt")
	assert_eq(route.surface_at("summit", 1.0), "concrete")


## 尖山南側陡,要拉繩;北側是木階梯。
func test_the_horn_is_climbed_by_rope_from_the_south():
	var rope: Array = route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "rope")
	assert_eq(rope.size(), 1)
	assert_eq(rope[0]["walls"].size(), 2)
	assert_true(route.roped("main", (rope[0]["from"] + rope[0]["to"]) / 2.0))
	var trail: Journey = trails["main"]
	var top: float = trail.sample(trail.place_distances()["jian"])["position"].y
	assert_gt(top - trail.sample(trail._distance_of_km(3.8))["position"].y, 65.0, "從公路爬上來")
	assert_gt(top - trail.sample(trail.place_distances()["shimen_start"])["position"].y, 55.0, "再下到石門山登山口")


func test_songxue_lodge_can_be_slept_in():
	var trip := _trip()
	trip.journey.start_at("east", trails["east"].place_distances()["songxue"])
	trip.journey.clock = 15 * 60.0
	assert_eq(trip.hut, "songxue")
	assert_true(trip.can_sleep())
	trip.journey.start_at("main", trails["main"].place_distances()["wuling"])
	assert_false(trip.near_hut())


## 從昆陽走到石門山,五座山頂都去,再走回登山口;行程能正常結束。
func test_five_peaks_then_out():
	var trip := _trip()
	var branches := {"south_fork": "south_peak", "main_fork": "main_peak", "songxue_fork": "east_peak"}
	for id: String in branches:
		_walk(trip)
		assert_eq(trip.journey.choosing, id)
		trip.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == branches[id])[0])
		_walk(trip)
		assert_has(trip.peaks, branches[id])
		trip.journey.turn_around()
		_walk(trip)
		assert_eq(trip.journey.choosing, id)
		trip.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == "shimen")[0])
	_walk(trip)
	assert_eq(trip.peaks, ["south_peak", "main_peak", "east_peak", "jian", "shimen"] as Array[String])
	assert_false(trip.is_over())
	trip.retreat("shimen_start")
	_walk(trip)
	assert_eq(trip.exit_id, "shimen_start", "石門山登山口就在公路旁")
	assert_true(trip.is_over())
	assert_eq(trip.result()["title"], "登頂並下山")


## 沿公路有好幾個地方可以結束,離哪裡近就從哪裡走。
func test_road_exits():
	var trip := _trip()
	trip.journey.start_at("main", trails["main"]._distance_of_km(2.6))
	var ids := trip.exits().map(func(e: Dictionary) -> String: return e["place"]["id"])
	for id: String in ["kunyang", "wuling", "songxue_fork", "shimen_start"]:
		assert_has(ids, id)
	trip.retreat("wuling")
	_walk(trip)
	assert_eq(trip.exit_id, "wuling")


func test_a_prepared_trip_is_winnable():
	var wins := 0
	for seed_value in 12:
		wins += int(Strategies.run(route, FIVE, seed_value)["outcome"] == "summit")
	assert_gt(wins, 6)
	gut.p("五座山頂 %d / 12" % wins)
