extends GutTest
## 元氣:消耗、恢復、休息點與待援。


func _around(changes := {}) -> Dictionary:
	return {"pace": Journey.PLAYER_PACE, "climbing": true, "wind": 3.0, "rain": false, "resting": false}.merged(changes, true)


## 從 from 開始過 minutes 分鐘後的元氣。
func _after(minutes: int, changes := {}, coat := false, from := 60.0) -> float:
	var it := Vitality.new()
	it.value = from
	for i in minutes:
		it.tick(_around(changes), coat)
	return it.value


func _trip(kind := Weather.Kind.CLEAR, exploring := false) -> Expedition:
	var route := Mountains.route("yushan")
	var weather := Weather.new(1)
	weather.hours.fill(kind)
	var gear := Gear.load_file()
	gear.change("food", 1)
	gear.change("food", 1)
	return Expedition.new(Journey.new(route, route.line_plan(RouteNetwork.MAIN)), weather, gear, 1, exploring)


func _go(trip: Expedition, place: String) -> void:
	trip.journey.distance = trip.journey.place_distances()[place]


func test_climbing_and_bad_weather_tire():
	var flat := _after(60, {"climbing": false})
	var climb := _after(60)
	assert_lt(flat, 60.0)
	assert_lt(climb, flat)
	assert_lt(_after(60, {"rain": true}), climb)
	assert_lt(_after(60, {"wind": 20.0}), climb)
	assert_gt(_after(60, {"rain": true}, true), _after(60, {"rain": true}), "雨衣有用")
	assert_gt(_after(60) - _after(120), 60.0 - _after(60), "連續爬坡越來越累")


func test_rest_restores_and_shelter_matters():
	var stop := {"pace": Journey.Pace.STOP}
	var stand := _after(30, stop)
	var sit := _after(30, stop.merged({"resting": true}))
	assert_gt(stand, 60.0)
	assert_gt(sit, stand + 10.0)
	assert_lt(_after(30, stop.merged({"rain": true})), 60.0, "站在雨中不會恢復")
	var wet := _after(30, stop.merged({"rain": true, "resting": true}))
	assert_between(wet, 61.0, sit - 5.0, "露天坐在雨中恢復得慢")


func test_huts_and_sights_are_rest_places():
	var trip := _trip(Weather.Kind.RAIN)
	assert_eq(trip.rest_place(), {}, "登山口不休息")
	for case: Array in [["menglu", true], ["paiyun", true], ["great_cliff", null], ["wind_gap", null]]:
		_go(trip, case[0])
		var place := trip.rest_place()
		if case[1]:
			assert_eq(place["id"], case[0])
			trip.sit_down()
			assert_true(trip.sheltered)
			assert_false(trip.surroundings()["rain"])
			trip.get_up()
			assert_true(trip.surroundings()["rain"])
	for fork: String in ["front_fork", "south_fork"]:
		assert_false(Expedition.can_rest_at(trip.journey.route, trip.journey.route.place(fork)))
	_go(trip, "summit")
	trip.sit_down()
	assert_false(trip.sheltered, "山頂沒有遮蔽")
	assert_true(trip.surroundings()["rain"])


func test_eating_uses_food_once_per_rest():
	var trip := _trip()
	_go(trip, "paiyun")
	assert_false(trip.can_eat(), "要先坐下")
	trip.sit_down()
	var before := trip.vitality.value
	trip.eat()
	trip.eat()
	assert_almost_eq(trip.vitality.value, before + Vitality.MEAL, 0.01)
	assert_eq(trip.gear.counts["food"], 1)
	trip.get_up()
	trip.sit_down()
	assert_true(trip.can_eat())
	trip.gear.change("food", -1)
	assert_false(trip.can_eat(), "沒有行動糧")
	var walk := _trip(Weather.Kind.CLEAR, true)
	_go(walk, "paiyun")
	walk.sit_down()
	walk.eat()
	assert_eq(walk.gear.counts["food"], 2, "健身模式不消耗行動糧")
	assert_gt(walk.vitality.value, Vitality.START)


func test_peaks_and_sights_cheer_up_once():
	var trip := _trip()
	trip.vitality.value = 20.0
	trip.enjoy("a")
	trip.enjoy("a")
	assert_almost_eq(trip.vitality.value, 20.0 + Vitality.SIGHT, 0.01)
	trip._reached("summit")
	trip._reached("summit")
	assert_almost_eq(trip.vitality.value, 20.0 + Vitality.SIGHT + Vitality.GOAL, 0.01)


## 過 minutes 分鐘,期間不失溫,只看元氣。
func _warm(trip: Expedition, minutes: float) -> void:
	for i in int(minutes):
		trip.state.temperature = 37.0
		trip.advance(1.0)


func test_no_vitality_and_no_rest_ends_in_rescue():
	var trip := _trip(Weather.Kind.RAIN)
	_go(trip, "great_cliff")
	trip.journey.distance += 200.0
	trip.vitality.value = 0.0
	_warm(trip, Vitality.LAST - 10.0)
	assert_false(trip.is_over())
	assert_gt(trip.vitality.empty, 60.0)
	_go(trip, "paiyun")
	trip.sit_down()
	trip.advance(2.0)
	assert_eq(trip.vitality.empty, 0.0, "坐下休息就解除")
	trip.get_up()
	trip.vitality.value = 0.0
	_warm(trip, Vitality.LAST + 5.0)
	assert_true(trip.is_over())
	assert_eq(trip.result()["reason"], "元氣耗盡")
	assert_eq(trip.result()["title"], "待援")


func test_fitness_never_ends_or_slows():
	var trip := _trip(Weather.Kind.CLEAR, true)
	trip.vitality.value = 0.0
	trip.set_pace(Journey.PLAYER_PACE)
	var before := trip.journey.slowdown
	trip.advance(48 * 60.0)
	assert_eq(trip.vitality.value, 0.0)
	assert_false(trip.is_over())
	assert_eq(trip.journey.slowdown, before)


func test_old_saves_without_vitality_still_load():
	var trip := _trip()
	trip.vitality.value = 33.0
	var data := trip.snapshot()
	var same := _trip()
	same.restore(data)
	assert_almost_eq(same.vitality.value, 33.0, 0.01)
	data.erase("vitality")
	data.erase("enjoyed")
	var old := _trip()
	old.restore(data)
	assert_eq(old.vitality.value, Vitality.START)
