extends GutTest
## 奇萊南華走一趟:停在哪裡、怎麼計分、在哪過夜。

var route: RouteNetwork


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/qilai/route.json")


func _trip() -> Expedition:
	var weather := Weather.new(3)
	weather.hours.fill(Weather.Kind.CLEAR)
	var trip := Expedition.new(Journey.new(route, route.line_plan("main")), weather, Gear.load_file(), 3, true)
	trip.journey.nonstop = false   # 只借用不耗體力,岔路照登山模式停下
	return trip


func _walk(trip: Expedition) -> void:
	for i in 400:
		trip.set_pace(Journey.PLAYER_PACE)
		trip.advance(5.0)
		if trip.journey.pace == Journey.Pace.STOP:
			return


func _choose(trip: Expedition, target: String) -> void:
	trip.choose(trip.journey.options().filter(func(o: Dictionary) -> bool: return o["target"] == target)[0])


func test_walks_past_the_closed_road_and_stops_at_the_hut():
	var trip := _trip()
	_walk(trip)
	assert_eq(trip.journey.choosing, "tianchi")
	var targets := trip.journey.options().map(func(o: Dictionary) -> String: return o["target"])
	targets.sort()
	assert_eq(targets, ["guangbei", "south_peak", "trailhead"])


func test_guangbei_then_both_peaks_then_home():
	var trip := _trip()
	_walk(trip)
	_choose(trip, "guangbei")
	_walk(trip)
	assert_eq(trip.journey.destination(), "guangbei")
	assert_eq(trip.peaks, [] as Array[String], "光被八表不是山頭")
	trip.journey.turn_around()
	_walk(trip)
	_choose(trip, "south_peak")
	_walk(trip)
	assert_eq(trip.journey.choosing, "tianchi_fork")
	_choose(trip, "nanhua")
	_walk(trip)
	trip.journey.turn_around()
	_walk(trip)
	_choose(trip, "south_peak")
	_walk(trip)
	assert_eq(trip.peaks, ["nanhua", "south_peak"] as Array[String])
	trip.exploring = false
	trip.exit_id = "trailhead"
	assert_eq(trip.result()["parts"], [["平安下山", 40], ["南華山", 10], ["奇萊南峰", 30]])
	assert_eq(trip.result()["title"], "登頂並下山")


func test_sleeps_at_tianchi():
	var trip := _trip()
	trip.journey.distance = trip.journey.place_distances()["tianchi"]
	trip.journey.clock = 15 * 60.0
	assert_true(trip.can_sleep())
	trip.sleep()
	assert_has(trip.log.entries.map(func(e: Dictionary) -> String: return e["text"]), "在天池山莊過夜")


func test_retreat_from_a_side_line_reaches_the_exit():
	var trip := _trip()
	trip.journey.start_at("guangbei", 2000.0)
	assert_eq(trip.exits().map(func(e: Dictionary) -> String: return e["place"]["id"]), ["trailhead"])
	trip.retreat("trailhead")
	_walk(trip)
	assert_eq(trip.journey.line, "main")
	assert_eq(trip.journey.distance, 0.0)
