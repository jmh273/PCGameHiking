extends GutTest
## 大霸群峰走一趟:停在哪裡、怎麼計分、三天兩夜排不排得下。

var route: RouteNetwork


func before_all() -> void:
	route = RouteNetwork.load_file("res://data/daba/route.json")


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
	_walk(trip)


func test_all_four_peaks_then_home():
	var trip := _trip()
	_walk(trip)
	assert_eq(trip.journey.choosing, "jiali_fork")
	_choose(trip, "jiali")
	trip.journey.turn_around()
	_walk(trip)
	_choose(trip, "daba")
	assert_eq(trip.journey.choosing, "yize_fork")
	_choose(trip, "yize")
	trip.journey.turn_around()
	_walk(trip)
	_choose(trip, "daba")
	assert_eq(trip.peaks, ["jiali", "yize", "daba"] as Array[String])
	assert_eq(trip.journey.choosing, "daba", "霸基可以再走去小霸")
	_choose(trip, "xiaoba")
	assert_eq(trip.peaks, ["jiali", "yize", "daba", "xiaoba"] as Array[String])
	trip.exploring = false
	trip.exit_id = "trailhead"
	assert_eq(trip.result()["parts"], [["平安下山", 40], ["加利山", 10], ["伊澤山", 10], ["大霸霸基", 30], ["小霸尖山", 10]])
	assert_eq(trip.result()["title"], "抵達大霸霸基並下山", "霸頂不能上去,不說登頂")
	var texts := trip.log.entries.map(func(e: Dictionary) -> String: return e["text"])
	assert_has(texts, "抵達大霸霸基")
	assert_false(texts.any(func(t: String) -> bool: return "登上大霸" in t))


## 清晨出發,山莊開放後、天黑前到得了;第二天可以來回霸基。
func test_three_days_two_nights_fit():
	var trip := _trip()
	var main := trip.journey
	var up := main.cost_to("jiujiu")["minutes"] as float
	assert_between(up / 60.0, 8.5, 10.5)
	main.distance = main.place_distances()["jiujiu"]
	var summit := main.cost_to("daba")["minutes"] as float
	main.distance = main.place_distances()["daba"]
	main.heading = -1
	assert_lt((summit + float(main.cost_to("jiujiu")["minutes"])) / 60.0, 10.0)


func test_sleeps_at_jiujiu_twice():
	var trip := _trip()
	for day in 2:
		trip.journey.distance = trip.journey.place_distances()["jiujiu"]
		trip.journey.clock = (day * 24 + 15) * 60.0
		assert_true(trip.can_sleep(), "第 %d 晚" % (day + 1))
		trip.sleep()
	assert_eq(trip.log.entries.filter(func(e: Dictionary) -> bool: return e["text"] == "在九九山莊過夜").size(), 2)


func test_retreat_from_xiaoba_reaches_guanwu():
	var trip := _trip()
	trip.journey.start_at("xiaoba", 500.0)
	trip.retreat("trailhead")
	_walk(trip)
	assert_eq(trip.journey.line, "main")
	assert_eq(trip.journey.distance, 0.0)


## 裝備齊全、住兩晚的走法多半走得完;想單日來回則不行。
func test_a_prepared_two_night_trip_is_winnable():
	var wins := {"四峰全走": 0, "單日穩走": 0}
	for name: String in wins:
		for seed_value in 12:
			wins[name] += int(Strategies.run(route, Strategies.ALL[name], seed_value)["outcome"] == "summit")
	assert_gt(wins["四峰全走"], 5)
	assert_eq(wins["單日穩走"], 0)
