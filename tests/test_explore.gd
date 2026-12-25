extends GutTest

var page: Control
var map: TrailMap


func before_each() -> void:
	TripSetup._mountain = "yushan"
	page = load("res://scenes/explore.tscn").instantiate()
	DirAccess.remove_absolute(TripSave._file("yushan", true))
	add_child_autofree(page)
	map = page.get_node("%Map")
	await wait_process_frames(2)


func after_all() -> void:
	TripSetup.renew(1)


func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = at
	map._gui_input(event)


func test_every_trail_can_be_picked():
	for line: String in ["main", "front", "west", "north"]:
		var trail: Journey = map._trails[line]
		var at: Vector2 = map._spot(line, trail.total_length * 0.5)["at"]
		assert_true(Rect2(Vector2.ZERO, map.size).has_point(map.on_screen(at)), line)
		_click(map.on_screen(at))
		assert_eq(map.chosen["line"], line)
		assert_almost_eq(map.chosen["distance"], trail.total_length * 0.5, 150.0)


func test_snaps_to_places_and_ignores_far_clicks():
	var hut: Dictionary = map._places.filter(func(p): return p["place"]["id"] == "paiyun")[0]
	_click(map.on_screen(hut["at"]) + Vector2(3, 3))
	assert_eq(page.get_node("%PlaceName").text, "排雲山莊")
	assert_eq(page.get_node("%Km").text, "8.5K")
	assert_string_ends_with(page.get_node("%Elevation").text, " m")
	_click(Vector2(5, 5))
	assert_eq(page.get_node("%PlaceName").text, "排雲山莊", "點在軌跡外不改變")


func test_switching_route_changes_the_map():
	var settings := Quality.path
	Quality.path = "user://test_explore_route.cfg"
	map.choose("north", 700.0)
	page.prepare()
	var picture := map._picture
	page.get_node("%RoutePicker").button("qilai").pressed.emit()
	assert_eq(map.route.id, "qilai")
	assert_ne(map._picture, picture)
	assert_eq(page.get_node("%PlaceName").text, "雲天宮登山口", "不沿用在玉山選的位置")
	map.choose("guangbei", 1e9)
	assert_eq(page.get_node("%PlaceName").text, "光被八表")
	page.get_node("%RoutePicker").button("yushan").pressed.emit()
	assert_eq(map._trails.keys(), ["main", "front", "west", "north", "shrine"])
	assert_eq(map.chosen["line"], "north", "回到玉山上次的位置")
	assert_almost_eq(map.chosen["distance"], 700.0, 0.01)
	DirAccess.remove_absolute(Quality.path)
	Quality.path = settings


func test_route_is_locked_during_a_trip():
	var inside: Control = load("res://scenes/explore.tscn").instantiate()
	inside.inside = true
	add_child_autofree(inside)
	var picker: RoutePicker = inside.get_node("%RoutePicker")
	assert_eq(picker.titles().size(), 8)
	assert_true(picker._buttons.values().all(func(b: Button) -> bool: return b.disabled))
	assert_true(picker.owner.get_node("%RouteTools/Import").disabled)


func test_go_passes_the_start_with_clear_weather():
	map.choose("north", 700.0)
	page.prepare()
	assert_eq(TripSetup.start, {"line": "north", "distance": 700.0})
	assert_eq(TripSetup.weather.hours.max(), Weather.Kind.CLEAR)
	TripSetup.renew(1)
	assert_eq(TripSetup.start, {}, "登山模式不沿用探索的起點")


func test_every_character_is_in_bundled_font():
	var font: Font = load("res://assets/fonts/NotoSansTC.ttf")
	assert_eq(Glyphs.missing(font, Glyphs.texts_in(page)), "")


func test_explore_scene_starts_there_and_never_ends():
	var settings := Quality.path
	Quality.path = "user://test_explore_settings.cfg"
	Journal.use("user://test_explore_journal.json", "user://test_explore_photos")
	map.choose("north", 700.0)
	page.prepare()
	var game: Node3D = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	var hud: CanvasLayer = game.get_node("%Hud")
	assert_eq(game.journey.line, "north")
	assert_almost_eq(game.journey.distance, 700.0, 0.1)
	assert_eq(hud.get_node("%LineName").text, "北峰支線")
	assert_true(hud.get_node("%RetreatButton").disabled)
	var bar: RouteBar = hud.get_node("%RouteBar")
	hud._map = null
	game.move_to("main", 0.0)
	await wait_process_frames(2)   # 等版面排好
	var target: float = game.journey.total_length * 0.37
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = Vector2(bar.x_of(target), bar.size.y / 2.0)
		bar._gui_input(event)
	assert_almost_eq(game.journey.distance, target, 1.0, "點路線條換到該處")
	assert_almost_eq(game._at, game.journey.distance, 0.01, "看到的就是選的地方,不併到里程樁旁")
	hud.get_node("%ChartButton").button_pressed = true
	await wait_process_frames(3)
	var chart: RouteChart = hud.get_node("%RouteChart")
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = chart.point_of("west", 1200.0)
		chart._gui_input(event)
	assert_eq(game.journey.line, "west", "高度圖上的支線也能直接點")
	assert_almost_eq(game.journey.distance, 1200.0, 15.0)
	hud.get_node("%ChartButton").button_pressed = false
	game.move_to("main", target)
	game.save_trip()
	assert_almost_eq(TripSave.read("yushan", true)["distance"], target, 1.0, "離開後記得位置")
	assert_eq(TripSave.read("yushan"), {}, "探索不影響登山模式的暫存")
	game.journey.start_at("main", 30.0)
	game.journey.heading = -1
	game.expedition.set_pace(Journey.Pace.NORMAL)
	game.expedition.advance(20.0)
	assert_eq(game.journey.distance, 0.0)
	assert_false(hud.get_node("%Summary").visible)
	hud.leave_confirmed.disconnect(game._leave)
	watch_signals(hud)
	assert_eq(hud.get_node("%ExitButton").text, "回主選單")
	hud.get_node("%LeaveButton").pressed.emit()
	assert_signal_emitted(hud, "leave_confirmed", "不必確認")
	game.queue_free()
	await wait_process_frames(2)
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)
	Quality.path = settings
