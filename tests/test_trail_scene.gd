extends GutTest

var game: Node3D
var hud: CanvasLayer
var journey: Journey


func before_all() -> void:
	TripSetup._last = {}
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	hud = game.get_node("%Hud")
	journey = game.journey


func after_all() -> void:
	game.free()


func before_each() -> void:
	journey.heading = 1
	journey.clock = 480.0
	game.expedition.state = HikerState.new()
	hud.show_all = false
	hud.set_pace(Journey.Pace.STOP)
	game.jump_to(0.0)
	hud.refresh(10.0)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	get_viewport().push_input(event)


func test_starts_at_trailhead_facing_summit():
	assert_eq(hud.get_node("%Clock").text, "08:00")
	assert_eq(hud.get_node("%Elevation").text, "2606 m")
	var hiker: Node3D = game.get_node("%Hiker")
	assert_gt((-hiker.basis.z).dot(game.get_node("%Trail").direction_at(0.0)), 0.99)


func test_mesh_matches_height_data():
	var terrain: TerrainData = game.get_node("%Terrain").data
	var checked := 0
	var worst := 0.0
	for chunk: MeshInstance3D in game.get_node("%Terrain").get_children():
		var arrays: Array = chunk.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		# 只看有被三角形使用的頂點;細分區與一般格子的交界也必須等高,才不會有裂縫。
		for k in range(0, indices.size(), 7):
			var i := indices[k]
			worst = maxf(worst, absf(vertices[i].y - terrain.height_at(vertices[i].x, vertices[i].z)))
			checked += 1
	assert_gt(checked, 1000)
	assert_lt(worst, 0.2)


func test_camera_stays_above_ground_everywhere():
	var camera: CameraRig = game.get_node("%Camera")
	var terrain: TerrainData = game.get_node("%Terrain").data
	var lowest := INF
	for yaw: float in [0.0, 1.6, PI, -1.6]:
		camera.yaw = yaw
		for pitch: float in [-0.5, 0.28]:
			camera.pitch = pitch
			var at := 0.0
			while at <= journey.total_length:
				game.jump_to(at)
				lowest = minf(lowest, camera.position.y - terrain.height_at(camera.position.x, camera.position.z))
				at += 50.0
	camera.yaw = 0.0
	camera.pitch = 0.28
	assert_gt(lowest, 0.4)


func test_look_around_keeps_hiker_still():
	var before: Transform3D = game.get_node("%Hiker").transform
	var camera_before: Vector3 = game.get_node("%Camera").position
	game.get_node("%Camera").look(Vector2(200, 0))
	game._update_view(0.0)
	assert_eq(game.get_node("%Hiker").transform, before)
	assert_gt(game.get_node("%Camera").position.distance_to(camera_before), 1.0)
	game.get_node("%Camera").yaw = 0.0


func test_every_fork_has_a_sign_matching_route():
	var texts := []
	for label: Label3D in get_tree().get_nodes_in_group("sign_labels"):
		texts.append(label.text)
	assert_eq(texts.size(), journey.route.places_with("fork").size() * 2)
	for branch: Dictionary in journey.route.branches:
		assert_eq(texts.filter(func(t): return branch["name"] + "(未開放)" in t).size(), 2, branch["name"])
	var front := texts.filter(func(t): return "玉山前峰" in t)
	for part in ["玉山主峰 8.2K", "塔塔加登山口 2.7K"]:
		assert_string_contains(front[0], part)


func test_arrow_directions():
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.FORWARD), "↑")
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.RIGHT), "→")
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.LEFT), "←")
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.BACK), "↓")


func test_pace_buttons_and_keys():
	hud.get_node("%FastButton").pressed.emit()
	assert_eq(journey.pace, Journey.Pace.FAST)
	_key(KEY_SPACE)
	assert_eq(journey.pace, Journey.Pace.STOP)
	_key(KEY_SPACE)
	assert_eq(journey.pace, Journey.Pace.FAST)
	_key(KEY_1)
	assert_eq(journey.pace, Journey.Pace.SLOW)
	assert_true(hud.get_node("%SlowButton").button_pressed)
	_key(KEY_R)
	assert_eq(journey.heading, -1)


func test_cannot_walk_past_the_end():
	game.jump_to(journey.total_length)
	hud.set_pace(Journey.Pace.NORMAL)
	assert_eq(journey.pace, Journey.Pace.STOP)
	assert_true(hud.get_node("%NormalButton").disabled)
	hud.turn_around()
	assert_false(hud.get_node("%NormalButton").disabled)


func test_place_name_within_60_meters_only():
	var at: float = journey.place_distances()["menglu"]
	for offset: float in [-59.0, 59.0]:
		game.jump_to(at + offset)
		hud.refresh(1.0)
		assert_eq(hud.get_node("%PlaceName").text, "孟祿亭")
		assert_eq(hud.get_node("%PlaceKm").text, "1.7K")
		assert_eq(hud.get_node("%PlaceTitle").modulate.a, 1.0)
	game.jump_to(at + 61.0)
	hud.refresh(1.0)
	assert_eq(hud.shown_place, "")
	assert_eq(hud.get_node("%PlaceTitle").modulate.a, 0.0)


func test_route_bar_hover_shows_name():
	var bar: RouteBar = hud.get_node("%RouteBar")
	bar.hover(bar.x_of(journey.place_distances()["paiyun"]))
	assert_true(bar.get_node("%HoverName").visible)
	assert_eq(bar.get_node("%HoverName").text, "排雲山莊 8.5K")
	bar.hover(bar.x_of(journey.total_length * 0.3))
	assert_false(bar.get_node("%HoverName").visible)


func test_pause_and_leave_confirmation():
	watch_signals(hud)
	_key(KEY_ESCAPE)
	assert_true(get_tree().paused)
	assert_true(hud.get_node("%PauseRows").visible)
	hud.get_node("%LeaveButton").pressed.emit()
	assert_true(hud.get_node("%ConfirmRows").visible)
	assert_signal_not_emitted(hud, "leave_confirmed")
	hud.get_node("%StayButton").pressed.emit()
	hud.get_node("%ResumeButton").pressed.emit()
	assert_false(get_tree().paused)
	assert_false(hud.get_node("%PausePanel").visible)


func test_condition_hidden_until_tab_or_danger():
	assert_false(hud.get_node("%Condition").visible)
	_key(KEY_TAB)
	assert_true(hud.get_node("%Condition").visible)
	assert_string_contains(Glyphs.texts_in(hud.get_node("%Condition")), "高山症")
	_key(KEY_TAB)
	assert_false(hud.get_node("%Condition").visible)
	game.expedition.state.temperature = 35.2
	hud.refresh(0.0)
	assert_true(hud.get_node("%Condition").visible)
	assert_true(hud._rows["temperature"][0].visible)
	assert_eq(hud._rows["temperature"][2].text, "35.2°C 失溫")
	assert_false(hud._rows["stamina"][0].visible)


func test_weather_and_clothes():
	assert_eq(hud.get_node("%WeatherName").text, Weather.NAMES[game.expedition.current_weather()])
	hud.get_node("%JacketButton").button_pressed = true
	assert_true(game.expedition.gear.worn["jacket"])
	hud.get_node("%JacketButton").button_pressed = false
	assert_false(game.expedition.gear.worn["jacket"])
	game.expedition.gear.counts["raincoat"] = 0
	hud.refresh(0.0)
	assert_true(hud.get_node("%RaincoatButton").disabled)
	game.expedition.gear.counts["raincoat"] = 1


func test_sleep_button_at_hut_only():
	assert_false(hud.get_node("%Hut").visible)
	game.jump_to(journey.place_distances()["paiyun"])
	journey.clock = 720.0
	hud.refresh(0.0)
	assert_true(hud.get_node("%Hut").visible)
	assert_true(hud.get_node("%SleepButton").disabled)
	assert_string_contains(hud.get_node("%SleepButton").text, "14:00")
	journey.clock = 900.0
	hud.refresh(0.0)
	hud.get_node("%SleepButton").pressed.emit()
	assert_eq(hud.get_node("%Clock").text, "第 2 天 05:00")
	assert_string_contains(hud.get_node("%HutForecast").text, "今日預報")


func test_exhausted_disables_pace():
	game.expedition.state.exhausted = true
	hud.refresh(0.0)
	assert_true(hud.get_node("%NormalButton").disabled)


func test_rescue_panel():
	game.expedition.rescued.emit("失溫")
	assert_true(hud.get_node("%RescuePanel").visible)
	assert_string_contains(hud.get_node("%RescueText").text, "失溫\n08:00 0.0K")
	hud.get_node("%RescuePanel").visible = false
