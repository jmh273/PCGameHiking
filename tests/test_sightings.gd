extends GutTest
## 風光資料、出現條件與看得到的山頭。

var route: RouteNetwork
var terrain: TerrainData
var sights: Array


func before_each() -> void:
	_open("yushan")


func _open(mountain: String) -> void:
	if route and route.id == mountain:
		return
	route = RouteNetwork.load_file(Mountains.file(mountain, "route.json"))
	terrain = TerrainData.load_file(Mountains.file(mountain, "terrain.bin"))
	sights = Sightings.load_file(Mountains.file(mountain, "sights.json"))


func _ids(trip: Sightings, line: String, km: float, hour: float, weather: int) -> Array:
	return trip.near(line, km, hour * 60.0, weather).map(func(s: Dictionary) -> String: return s["id"])


func _names_from(line: String, km: float) -> Array:
	var trail := Journey.new(route, route.line_plan(line))
	var eye: Vector3 = trail.sample(trail._distance_of_km(km))["position"] + Vector3.UP * 1.7
	return PeakFinder.visible_from(terrain, eye, route.peaks).map(func(p: Dictionary) -> String: return p["name"])


func test_every_sight_is_complete_and_on_its_line(mountain: String = use_parameters(Mountains.ALL.keys())):
	_open(mountain)
	assert_gt(sights.size(), {"yushan": 40, "qilai": 18, "daba": 20}[mountain])
	var ids := {}
	var length := {}
	for line: Dictionary in route.lines:
		var trail := Journey.new(route, route.line_plan(line["id"]))
		length[line["id"]] = trail.sample(trail.total_length)["km"]
	var font: Font = load("res://assets/fonts/NotoSansTC.ttf")
	for sight: Dictionary in sights:
		assert_false(ids.has(sight["id"]), sight["id"])
		ids[sight["id"]] = true
		assert_true(sight["from"] >= 0.0 and sight["from"] < sight["to"] and sight["to"] <= length[sight["line"]] + 0.001, sight["id"])
		assert_between(sight["text"].length(), 20, 60, sight["id"])
		assert_false(sight["refs"].is_empty(), sight["id"])
		assert_true(not sight.has("time") or Sightings.TIMES.has(sight["time"]), sight["id"])
		assert_eq(Glyphs.missing(font, sight["name"] + sight["kind"] + sight["text"] + Sightings.hint(sight)), "", sight["id"])


func test_ids_are_unique_across_routes():
	var ids := {}
	for mountain: String in Mountains.ALL:
		for sight: Dictionary in Sightings.load_file(Mountains.file(mountain, "sights.json")):
			assert_false(ids.has(sight["id"]), "日誌以 id 記錄,不可重複:" + sight["id"])
			ids[sight["id"]] = true


func test_every_line_has_sights(mountain: String = use_parameters(Mountains.ALL.keys())):
	_open(mountain)
	for line: Dictionary in route.lines:
		assert_gt(sights.filter(func(s: Dictionary) -> bool: return s["line"] == line["id"]).size(), 1, line["id"])


## 描述說看得到的山頭,在範圍的起點、中間與終點至少兩處真的看得到。
func test_described_peaks_are_really_visible(mountain: String = use_parameters(Mountains.ALL.keys())):
	_open(mountain)
	var checked := 0
	for sight: Dictionary in sights:
		for peak: String in sight.get("sees", []):
			var count := 0
			for t: float in [0.0, 0.5, 1.0]:
				count += int(peak in _names_from(sight["line"], lerpf(sight["from"], sight["to"], t)))
			assert_gt(count, 1, "%s 看不到 %s" % [sight["id"], peak])
			checked += 1
	assert_gt(checked, {"yushan": 8, "qilai": 0, "daba": 8}[mountain])


func test_ridges_block_peaks():
	assert_eq(_names_from("main", 1.7), [], "孟祿亭在山谷裡")
	assert_eq(_names_from("main", 10.9).size(), 5, "主峰頂看得到其他五座")


func test_weather_and_time_decide_what_appears():
	var trip := Sightings.new(sights, 1)
	assert_has(_ids(trip, "main", 5.0, 10.0, Weather.Kind.CLEAR), "first_main_peak")
	assert_does_not_have(_ids(trip, "main", 5.0, 10.0, Weather.Kind.FOG), "first_main_peak")
	assert_has(_ids(trip, "main", 5.0, 10.0, Weather.Kind.FOG), "mist_forest")
	assert_has(_ids(trip, "main", 10.9, 6.0, Weather.Kind.CLEAR), "sunrise")
	assert_does_not_have(_ids(trip, "main", 10.9, 9.0, Weather.Kind.CLEAR), "sunrise")
	assert_has(_ids(trip, "main", 9.0, 23.0, Weather.Kind.CLEAR), "stars", "跨過午夜前")
	assert_has(_ids(trip, "main", 9.0, 27.0, Weather.Kind.CLEAR), "stars", "跨過午夜後")
	assert_does_not_have(_ids(trip, "west", 1.0, 10.0, Weather.Kind.CLEAR), "stars")


func test_seen_sights_do_not_return_and_animals_depend_on_seed():
	var trip := Sightings.new(sights, 1)
	trip.seen.append("white_forest")
	assert_does_not_have(_ids(trip, "main", 5.0, 10.0, Weather.Kind.CLEAR), "white_forest")
	var met := 0
	for seed_value in 200:
		var here := _ids(Sightings.new(sights, seed_value), "main", 2.0, 22.0, Weather.Kind.CLEAR)
		assert_eq(here, _ids(Sightings.new(sights, seed_value), "main", 2.0, 22.0, Weather.Kind.CLEAR))
		met += int("sambar" in here)
	assert_between(met, 90, 150, "設定為六成")


func test_hint():
	assert_eq(Sightings.hint({"from": 5.0, "to": 5.6, "time": "dawn", "weather": ["clear", "gale"]}), "5.0K–5.6K  清晨、晴或強風")
	assert_eq(Sightings.hint({"from": 1.0, "to": 2.0}), "1.0K–2.0K")


func test_every_sight_has_a_photo(mountain: String = use_parameters(Mountains.ALL.keys())):
	_open(mountain)
	for sight: Dictionary in sights:
		var photo := Sights.photo(sight["id"])
		assert_not_null(photo, sight["id"])
		if photo:
			assert_eq(photo.get_size(), Vector2(712, 400), sight["id"])
	assert_null(Sights.photo("no_such_sight"))
