extends GutTest
## 路線導覽的腳本。

const ROUTES := ["yushan", "qilai", "qilai_north", "daba", "hehuan", "hehuan_nw", "jiaming", "nanheng"]


func _total(scenes: Array) -> float:
	return scenes.reduce(func(sum: float, s: Dictionary) -> float: return sum + s["seconds"], 0.0)


func _views(scenes: Array) -> Array:
	var found := {}
	for scene: Dictionary in scenes:
		found[scene["view"]] = true
	var names := found.keys()
	names.sort()
	return names


func test_every_route_fits_and_uses_every_view():
	assert_eq(Mountains.ids().filter(func(id): return id not in ROUTES), [], "新路線也要編排導覽")
	for id: String in ROUTES:
		var route := Mountains.route(id)
		var sights := Mountains.sights(id)
		var picks := Tour.load_picks(id)
		var known := sights.map(func(s: Dictionary) -> String: return s["id"])
		for pick: Dictionary in picks:
			assert_has(known, pick["sight"], id)
			assert_true(pick.get("look", "") is Array or not pick.has("look") or not route.place(pick["look"]).is_empty(), "%s %s" % [id, pick])
		for list: Array in [picks, []]:   # 編排的與自動挑選的
			var scenes := Tour.scenes(route, sights, list)
			assert_between(scenes.size(), 12, 14, id)
			assert_lt(_total(scenes), 180.0, id)
			assert_gt(_total(scenes), 150.0, id)
			assert_eq(_views(scenes), ["flight", "follow", "high", "pov"], id)
			assert_eq(scenes[-1]["view"], "flight", id)
			for scene: Dictionary in scenes:
				var sight: Dictionary = sights[known.find(scene["id"])] if scene["id"] in known else {}
				assert_true(Sightings._is_time(sight, scene["clock"]), "時段 " + scene["id"])
				assert_true(Sightings._is_weather(sight, scene["weather"]), "天氣 " + scene["id"])
				assert_true(scene["seconds"] >= 9.0, "來得及讀完")
				assert_false(sight.has("chance"), "不一定出現的不放進導覽 " + scene["id"])


func test_route_without_sights_uses_places():
	var route := Mountains.route("yushan")
	var scenes := Tour.scenes(route, [], [])
	assert_eq(_views(scenes), ["flight", "follow", "high", "pov"])
	assert_eq(scenes[-1]["name"], "玉山主峰")
	assert_lt(_total(scenes), 180.0)


func test_many_scenes_are_shortened():
	var picks := []
	for i in 30:
		picks.append({"sight": "stars", "view": "pov"})
	picks.append({"sight": "summit_view", "view": "flight"})
	assert_lt(_total(Tour.scenes(Mountains.route("yushan"), Mountains.sights("yushan"), picks)), 180.0)
