extends GutTest
## 路線導覽在步道場景中的播放。

var game: Node3D
var tour: TourShow
var settings := Quality.path


func before_all() -> void:
	Quality.path = "user://test_tour_settings.cfg"
	DirAccess.remove_absolute(Quality.path)
	Journal.use("user://test_tour_journal.json", "user://test_tour_photos")
	TripSetup._mountain = "yushan"
	for on_foot: bool in [true, false]:
		DirAccess.remove_absolute(TripSave._file("yushan", on_foot))
	TripSetup.touring = true
	var page: Control = load("res://scenes/explore.tscn").instantiate()
	add_child(page)
	page.prepare()
	page.free()
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	tour = game.get_node("%Tour")
	tour.finished.disconnect(game._end_tour)


func after_all() -> void:
	game.free()
	TripSetup.touring = false
	TripSetup.renew(1)
	DirAccess.remove_absolute(Quality.path)
	Quality.path = settings
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func before_each() -> void:
	tour.paused = false
	game.set_process(false)
	tour._show(0)


func test_plays_through_by_itself():
	watch_signals(tour)
	var camera: CameraRig = game.get_node("%Camera")
	var terrain: TerrainData = camera.terrain
	var views := {}
	var names := []
	var texts := ""
	var highest := 0.0
	var jump := 0.0
	var seconds := 0.0
	var before := Vector3.INF
	var last := -1
	while get_signal_emit_count(tour, "finished") == 0 and seconds < 200.0:
		tour.advance(0.1)
		seconds += 0.1
		var fresh := tour.index != last
		if fresh:
			last = tour.index
			names.append(tour.get_node("%SceneName").text)
			texts += Glyphs.texts_in(tour)
			assert_eq(game.journey.line, tour.scenes[last]["line"])
			assert_gt(game.get_node("%Veil").color.a, 0.5, "變暗時換景")
		elif before != Vector3.INF:
			jump = maxf(jump, camera.position.distance_to(before))
		before = camera.position
		views[camera.view] = true
		assert_gt(camera.position.y - terrain.height_at(camera.position.x, camera.position.z), 0.3, "%s 鏡頭不穿地" % tour.scenes[last]["id"])
		if game.get_node("%Drone").flying:
			highest = maxf(highest, camera.position.y - game.get_node("%Hiker").position.y)
	assert_signal_emit_count(tour, "finished", 1)
	assert_between(seconds, 150.0, 180.0)
	assert_eq(names.size(), tour.scenes.size(), "每一景都播到")
	assert_eq(views.size(), 3, "三種視角")
	assert_gt(highest, 25.0, "空拍機升空")
	assert_false(game.get_node("%Drone").flying, "結束前飛回手上")
	assert_lt(jump, 8.0, "一景當中鏡頭不跳動")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts), "")


func test_scene_shows_its_time_and_weather():
	var at: int = tour.scenes.find_custom(func(s: Dictionary) -> bool: return s["id"] == "stars")
	tour._show(at)
	assert_true(Weather.is_dark(game.journey.clock))
	assert_true(game.get_node("%Lamp").visible)
	assert_eq(tour.get_node("%SceneName").text, "滿天星斗")
	assert_not_null(tour.get_node("%ScenePhoto").texture)


func test_looks_at_the_target():
	var at: int = tour.scenes.find_custom(func(s: Dictionary) -> bool: return s["id"] == "first_main_peak")
	tour._show(at)
	for i in 50:
		tour.advance(0.1)
	var camera: Camera3D = game.get_node("%Camera")
	var way: Vector3 = (tour.scenes[at]["target"] - camera.position).slide(Vector3.UP).normalized()
	assert_gt((-camera.basis.z).slide(Vector3.UP).normalized().dot(way), 0.98)


func test_pause_and_step():
	tour.advance(2.0)
	tour.get_node("%PauseButton").pressed.emit()
	var at: float = game.journey.distance
	var camera: CameraRig = game.get_node("%Camera")
	var yaw := camera.yaw
	camera.look(Vector2(100, 0))
	for i in 200:
		tour.advance(0.1)
	assert_eq(tour.index, 0, "暫停時不換景")
	assert_eq(game.journey.distance, at)
	assert_ne(camera.yaw, yaw, "暫停時可以環顧")
	tour.get_node("%PauseButton").pressed.emit()
	assert_true(tour.get_node("%PreviousButton").disabled)
	tour.get_node("%NextButton").pressed.emit()
	assert_eq(tour.index, 1)
	tour.step(100)
	assert_eq(tour.index, tour.scenes.size() - 1)
	assert_true(game.get_node("%Drone").flying)
	tour.step(-1)
	assert_false(game.get_node("%Drone").flying, "跳離時收起空拍機")


func test_real_clock_drives_it():
	tour._last = Time.get_ticks_msec() - 400
	tour.tick()
	assert_almost_eq(tour._time, 0.4, 0.1)
	tour._last = Time.get_ticks_msec() - 60000
	tour.tick()
	assert_lt(tour._time, 1.6, "停頓很久也不會跳過整景")


func test_leaves_no_trace():
	assert_false(game.get_node("%Hud").visible)
	assert_eq(game.get_node("%Hud").process_mode, Node.PROCESS_MODE_DISABLED)
	game.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(TripSave.read("yushan", true), {}, "不改健身模式的位置")
	assert_eq(TripSave.read("yushan"), {})
	assert_eq(Journal.workouts().size(), 0)
	assert_false(Journal.has_seen(tour.scenes[0]["id"]))
	assert_eq(Preferences.read("view", -1), -1, "不改平常的視角")
	watch_signals(tour)
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	tour._unhandled_key_input(event)
	assert_signal_emitted(tour, "finished")
