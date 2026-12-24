extends GutTest
## 暫存再繼續後,接下來的行程要和沒有中斷時完全相同。

const SEED := 12


func after_each() -> void:
	for id: String in Mountains.ALL:
		TripSave.erase(id)


func _trip(mountain: String) -> Expedition:
	var route := RouteNetwork.load_file(Mountains.file(mountain, "route.json"))
	var gear := Gear.load_file()
	for id: String in TripSetup.DEFAULT:
		gear.change(id, TripSetup.DEFAULT[id])
	return Expedition.new(Journey.new(route, route.line_plan(RouteNetwork.MAIN)), Weather.new(SEED), gear, SEED)


func _walk(trip: Expedition, minutes: int) -> void:
	for i in minutes:
		if trip.journey.choosing:
			trip.choose(trip.journey.options()[0])
		trip.set_pace(Journey.PLAYER_PACE)
		trip.advance(1.3)


## 存成文字會差最後一位小數,比到百萬分之一。
func _rounded(value: Variant) -> Variant:
	if value is float:
		return snappedf(value, 1e-6)
	if value is Array:
		return value.map(_rounded)
	if value is Dictionary:
		var result := {}
		for key: String in value:
			result[key] = _rounded(value[key])
		return result
	return value


func _through_file(mountain: String, trip: Expedition) -> Expedition:
	assert_true(TripSave.write(mountain, {"trip": trip.snapshot()}))
	var again := _trip(mountain)
	again.restore(TripSave.read(mountain)["trip"])
	return again


func test_resumed_trip_goes_on_exactly_the_same(mountain: String = use_parameters(Mountains.ALL.keys())):
	var trip := _trip(mountain)
	trip.wear("jacket", true)
	_walk(trip, 170)
	assert_false(trip.is_over())
	var again := _through_file(mountain, trip)
	assert_eq(_rounded(again.snapshot()), _rounded(trip.snapshot()))
	_walk(trip, 200)
	_walk(again, 200)
	assert_gt(trip.journey.clock, 700.0, "真的有往下走")
	assert_eq(_rounded(again.snapshot()), _rounded(trip.snapshot()))
	assert_eq(again.state.rescue, trip.state.rescue)


func test_retreat_and_side_line_survive():
	var trip := _trip("yushan")
	trip.journey.start_at("north", 300.0)
	trip.retreat("trailhead")
	var again := _through_file("yushan", trip)
	assert_eq(again.journey.line, "north")
	assert_eq(again.journey.going_to, "trailhead")
	assert_eq(again.journey.heading, trip.journey.heading)
	assert_eq(again.journey.course, trip.journey.course)


func test_waiting_at_a_fork_survives():
	var trip := _trip("yushan")
	trip.journey.start_at("main", trip.journey.place_distances()["front_fork"])
	assert_eq(trip.journey.choosing, "front_fork")
	assert_eq(_through_file("yushan", trip).journey.choosing, "front_fork")


func test_each_route_has_its_own_save():
	TripSave.write("yushan", {"km": "1.0K"})
	TripSave.write("daba", {"km": "12.0K"})
	assert_eq(TripSave.read("yushan")["km"], "1.0K")
	assert_eq(TripSave.read("daba")["km"], "12.0K")
	assert_eq(TripSave.read("qilai"), {})
	TripSave.erase("yushan")
	assert_eq(TripSave.read("yushan"), {})
	assert_eq(TripSave.read("daba")["km"], "12.0K")


func test_unreadable_save_is_ignored():
	for text: String in ["", "not a save", "{\"version\": 99}"]:
		DirAccess.make_dir_recursive_absolute(TripSave.folder)
		var file := FileAccess.open(TripSave._file("yushan", false), FileAccess.WRITE)
		file.store_string(text)
		file.close()
		assert_eq(TripSave.read("yushan"), {}, text)


## 由場景暫存、重新載入場景後接續;走完就清掉。
func test_scene_resumes_and_finishing_clears_the_save():
	TripSetup._mountain = "yushan"
	TripSetup._last = {}
	TripSetup.renew(SEED)
	Journal.use("user://test_save_journal.json", "user://test_save_photos")
	var game := await _open()
	game.expedition.set_pace(Journey.PLAYER_PACE)
	game.expedition.advance(60.0)
	game.get_node("%Hud")._found = 3
	var walked: float = game.journey.distance
	game.save_trip()
	await _close(game)
	TripSetup.resume(TripSave.read("yushan"))
	game = await _open()
	assert_gt(walked, 500.0)
	assert_eq(game.journey.distance, walked)
	assert_eq(game.get_node("%Hud")._found, 3)
	assert_ne(TripSave.read("yushan"), {}, "繼續後暫存仍在,當機也不會遺失")
	game.journey.heading = -1
	game.expedition.set_pace(Journey.PLAYER_PACE)
	game.expedition.advance(600.0)
	assert_true(game.expedition.is_over())
	game.save_trip()
	assert_eq(TripSave.read("yushan"), {}, "走完就沒有暫存")
	await _close(game)
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)
	TripSetup.renew(1)


func _close(game: Node3D) -> void:
	game.queue_free()
	await wait_process_frames(2)


func _open() -> Node3D:
	var game: Node3D = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	return game
