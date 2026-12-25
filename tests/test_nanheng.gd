extends GutTest
## 南橫三星:走法、出口與地形。與測繪、登山紀錄和實走照片的核對見 docs/nanheng-check.md。

var route: RouteNetwork
var trails := {}


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/nanheng/route.json")
	for line: Dictionary in route.lines:
		trails[line["id"]] = Journey.new(route, route.line_plan(line["id"]))


func _trip(kind := Weather.Kind.CLEAR) -> Expedition:
	var weather := Weather.new(3)
	weather.hours.fill(kind)
	return Expedition.new(Journey.new(route, route.line_plan("main")), weather, Gear.load_file(), 3)


## 一直走到停下或過了 hours 小時。
func _walk(trip: Expedition, hours: float) -> void:
	var until := trip.journey.clock + hours * 60.0
	while trip.journey.clock < until and not trip.is_over():
		trip.set_pace(Journey.PLAYER_PACE)
		if trip.journey.pace == Journey.Pace.STOP:
			return
		trip.advance(5.0)
		if trip.journey.pace == Journey.Pace.STOP:
			return


func test_places_in_order():
	for line: Array in [["main", ["trailhead", "jinjing", "taguan_fork", "tunnel_west", "yakou", "ling_ridge", "guanshanling"]],
			["kuha", ["jinjing", "kuha_hut", "guan_fork", "kuhanuoxin"]], ["taguan", ["taguan_fork", "daguan_post", "taguan"]]]:
		var last := -1.0
		for id: String in line[1]:
			var at: float = trails[line[0]].place_distances()[id]
			assert_gt(at, last, id)
			last = at
	assert_eq(route.places_with("hut").map(func(p: Dictionary) -> String: return p["name"]), ["庫哈諾辛山屋"])
	assert_eq(route.places_with("exit").map(func(p: Dictionary) -> String: return p["id"]), ["trailhead", "jinjing", "taguan_fork", "yakou"])
	assert_eq(route.first_with("goal"), "guanshanling")


## 三座山頂與沿線的高程和實測相差不到 12 公尺。
func test_heights_match_the_survey():
	for known: Array in [["kuhanuoxin", 3115, 12], ["taguan", 3222, 12], ["guanshanling", 3176, 12], ["yakou", 2722, 18], ["kuha_hut", 3011, 15],
			["taguan_fork", 2580, 10], ["daguan_post", 2683, 10]]:
		assert_almost_eq(float(route.place(known[0])["elevation"]), float(known[1]), float(known[2]), known[0])


## 過了 3026 高地要先下到鞍部,再上庫哈諾辛山。
func test_kuhanuoxin_drops_into_a_saddle():
	var trail: Journey = trails["kuha"]
	var lowest := INF
	for i in 100:
		lowest = minf(lowest, trail.sample(lerpf(trail.place_distances()["guan_fork"], trail.total_length, i / 100.0))["position"].y)
	assert_between(lowest, 2890.0, 2930.0)


## 公路是柏油,坡度平緩;隧道裡幾乎水平。
func test_road_is_paved_and_gentle():
	var trail: Journey = trails["main"]
	var end: float = trail.place_distances()["yakou"]
	var at := 10.0
	var steepest := 0.0
	while at < end - 10.0:
		var here := trail.sample(at)
		assert_eq(route.surface_at("main", here["km"]), "highway") if int(at) % 500 == 10 else null
		steepest = maxf(steepest, absf(trail.sample(at + 10.0)["position"].y - trail.sample(at - 10.0)["position"].y) / 20.0)
		at += 10.0
	assert_lt(steepest, 0.17)
	var bore := [trail.sample(trail._distance_of_km(8.41)), trail.sample(trail._distance_of_km(8.98))]
	assert_lt(absf(bore[1]["position"].y - bore[0]["position"].y) / 570.0, 0.03)
	assert_almost_eq(route.shown_km("main", 9.5), 0.5, 0.001, "步道段的里程由埡口重新起算")


func test_ropes_are_steep_enough():
	var ropes := route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "rope")
	assert_eq(ropes.size(), 8)
	for rope: Dictionary in ropes:
		var trail: Journey = trails[rope["line"]]
		for wall: Array in rope["walls"]:
			var from: float = trail._distance_of_km(wall[0])
			var to: float = trail._distance_of_km(wall[1])
			var high: float = trail.sample(to)["position"].y - trail.sample(from)["position"].y
			assert_gt(high / (to - from), 1.8, "%s %.2f" % [rope["line"], wall[0]])
			assert_between(high, 1.0, 9.0, "%s %.2f" % [rope["line"], wall[0]])


## 一趟走完三座山,從埡口離開;路上的登山口也都能結束行程。
func test_all_three_peaks_then_out_at_yakou():
	var trip := _trip()
	trip.state.sensitivity = 0.5
	for target: String in ["kuhanuoxin", "taguan", "guanshanling", "yakou"]:
		if target == "yakou":
			trip.retreat(target)
		else:
			trip.journey.go_to(target)
		for i in 40:
			trip.state.stamina = 100.0
			trip.state.temperature = 37.0
			trip.state.water = 100.0
			trip.state.energy = 100.0
			trip.state.sickness = 0.0
			trip.set_pace(Journey.PLAYER_PACE)
			trip.advance(20.0)
			if trip.is_over() or trip.journey.going_to.is_empty():
				break
	assert_eq(trip.peaks, ["kuhanuoxin", "taguan", "guanshanling"] as Array[String])
	assert_eq(trip.exit_id, "yakou")
	assert_eq(trip.result()["title"], "登頂並下山")
	assert_eq(trip.result()["score"], 40 + 30 + 10 + 10)
	for exit: String in ["trailhead", "jinjing", "taguan_fork"]:
		var other := _trip()
		other.journey.start_at("main", other.journey.place_distances()["taguan_fork"] - 900.0)
		other.retreat(exit)
		_walk(other, 6.0)
		assert_eq(other.exit_id, exit)


func test_forks_offer_the_side_peaks():
	var trip := _trip()
	_walk(trip, 2.0)
	assert_eq(trip.journey.choosing, "jinjing")
	assert_has(trip.journey.options().map(func(o: Dictionary) -> String: return o["target"]), "kuhanuoxin")
	trip.journey.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == "guanshanling")[0])
	_walk(trip, 4.0)
	assert_eq(trip.journey.choosing, "taguan_fork")
	assert_false(route.has_choice("guan_fork"), "關山只有路牌")


func test_can_sleep_at_the_hut():
	var trip := _trip()
	trip.journey.start_at("kuha", trails["kuha"].place_distances()["kuha_hut"])
	trip.journey.clock = 16.0 * 60.0
	assert_true(trip.can_sleep())
	trip.sleep()
	assert_eq(fmod(trip.journey.clock, 1440.0), float(Expedition.WAKE_UP))


func test_pack_is_valid():
	assert_eq(RoutePack.open("res://data/nanheng").problem(), "")
