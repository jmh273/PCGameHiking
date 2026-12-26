extends GutTest

var game: Node3D
var hud: CanvasLayer
var journey: Journey
var settings := Quality.path


func before_all() -> void:
	TripSetup._mountain = "yushan"
	Journal.use("user://test_scene_journal.json", "user://test_scene_photos")
	Quality.path = "user://test_scene_settings.cfg"
	DirAccess.remove_absolute(Quality.path)
	TripSetup._last = {}
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	hud = game.get_node("%Hud")
	journey = game.journey


## 登山口:石碑正面朝向走來的人,不擋路;石板順著步道的高低鋪。
func test_trailhead_plaza_has_the_stone():
	var plaza: Node3D = game.get_node("%Works").get_node("plaza")
	var trail: Journey = game.get_node("%Trail").trails["main"]
	var stone: Vector3 = plaza.get_node("Stone").global_position
	var gap := INF
	for at in 15:
		gap = minf(gap, Vector2(stone.x, stone.z).distance_to(Vector2(trail.sample(at)["position"].x, trail.sample(at)["position"].z)))
	assert_between(gap, 1.8, 3.5)
	assert_gt((-plaza.global_basis.z).dot(-TrailView.direction(trail, 3.0)), 0.95)
	var texts := get_tree().get_nodes_in_group("boards").map(func(l: Label3D) -> String: return l.text)
	assert_has(texts, "玉\n山\n登\n山\n口")
	assert_does_not_have(texts, "塔塔加登山口", "石碑前不再立地名牌")


## 高山灌叢:北峰稜線與主峰下方兩側是濃密的低矮圓柏,主峰旁的碎石坡則幾乎沒有。
func test_high_ridges_are_covered_with_juniper():
	var scenery: Scenery = game.get_node("%Scenery")
	var trails: Dictionary = game.get_node("%Trail").trails
	var bushes := func(line: String, km: float) -> int:
		var at: Vector3 = trails[line].sample(trails[line]._distance_of_km(km))["position"]
		scenery.focus = at
		scenery.grow(20000)
		var count := 0
		for chunk: Node3D in scenery._live_plants.values():
			for node: MultiMeshInstance3D in chunk.get_children():
				if node.get_meta("kind") == "juniper":
					for i in node.multimesh.instance_count:
						count += int((node.position + node.multimesh.get_instance_transform(i).origin).distance_to(at) < 15.0)
		return count
	for place: Array in [["north", 0.63], ["north", 1.54], ["main", 10.14]]:
		assert_gt(bushes.call(place[0], place[1]), 60, "%s %.2fK" % place)
	assert_lt(bushes.call("north", 0.08), 5, "碎石坡")
	assert_lt(bushes.call("main", 10.85), 5, "主峰頂")


func after_all() -> void:
	game.free()
	DirAccess.remove_absolute(Quality.path)
	Quality.path = settings
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func before_each() -> void:
	game.get_node("%Drone").flying = false
	game.get_node("%Drone").visible = false
	game._stepping = 0
	game._held = 0.0
	game._cruising = false
	game._spent = false
	hud.choose_view(CameraRig.View.FOLLOW)
	journey._follow(journey.route.line_plan("main"))
	journey.heading = 1
	journey.going_to = ""
	journey.course = []
	journey.choosing = ""
	game.expedition.exit_id = ""
	journey.clock = 480.0
	game.expedition.state = HikerState.new()
	hud.show_all = false
	hud._sights.seen.clear()
	hud._card_wait = 0.0
	game._rest.cancel()
	game.expedition.get_up()
	game.expedition.exploring = false
	hud.get_node("%Card").visible = false
	hud.get_node("%PeaksButton").button_pressed = false
	game.expedition.weather.hours.fill(Weather.Kind.CLEAR)
	game.expedition.set_pace(Journey.Pace.STOP)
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
	var fine := 0
	var worst := 0.0
	for chunk: MeshInstance3D in game.get_node("%Terrain").get_children():
		for surface in chunk.mesh.get_surface_count():   # 第二面是修路的細地形
			var arrays: Array = chunk.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			# 只看有被三角形使用的頂點;細分區與一般格子的交界也必須等高,才不會有裂縫。
			for k in range(0, indices.size(), 7):
				var i := indices[k]
				worst = maxf(worst, absf(vertices[i].y - terrain.height_at(vertices[i].x, vertices[i].z)))
				checked += 1
				fine += surface
	assert_gt(fine, 1000)
	assert_gt(checked, 1000)
	assert_lt(worst, 0.2)


func test_camera_stays_above_ground_everywhere():
	var camera: CameraRig = game.get_node("%Camera")
	var terrain: TerrainData = game.get_node("%Terrain").data
	var lowest := INF
	for look: Array in [[CameraRig.View.FOLLOW, -0.5], [CameraRig.View.FOLLOW, 0.28], [CameraRig.View.DRONE, 0.15], [CameraRig.View.DRONE, 0.85], [CameraRig.View.POV, 0.05]]:
		camera.set_view(look[0])
		camera.pitch = look[1]
		for yaw: float in [0.0, 1.6, PI, -1.6]:
			camera.yaw = yaw
			var at := 0.0
			while at <= journey.total_length:
				game.jump_to(at)
				lowest = minf(lowest, camera.position.y - terrain.height_at(camera.position.x, camera.position.z))
				at += 50.0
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
		if not branch["open"]:
			assert_gt(texts.filter(func(t): return branch["name"] + "(未開放)" in t).size(), 1, branch["name"])
	for wanted: Array in [["玉山前峰 0.8K", "玉山主峰 8.2K", "塔塔加登山口 2.7K"], ["玉山西峰 2.2K", "玉山主峰 2.4K"], ["玉山北峰 1.9K", "玉山主峰 0.2K", "八通關(未開放)"]]:
		assert_eq(texts.filter(func(t): return wanted.all(func(part): return part in t)).size(), 2, wanted[0])


func test_buildings_stakes_and_cliffs_exist():
	var works: Node3D = game.get_node("%Works")
	for kind in ["pavilion", "pavilion_deck", "lodge", "station", "shrine"]:
		assert_gt(works.get_node(kind).get_child_count(), 5, kind)
	var stakes := get_tree().get_nodes_in_group("stakes").map(func(l): return l.text)
	for km in ["0.5K", "4.0K", "10.0K"]:
		assert_true(km in stakes, km)
	assert_gt(get_tree().get_nodes_in_group("cliffs").size(), 4)
	assert_eq(get_tree().get_nodes_in_group("peaks").size(), 4)


func test_station_stands_beside_the_path_and_is_seen_from_the_fork():
	var station: Node3D = game.get_node("%Works").get_node("station")
	var trail: Journey = game.get_node("%Trail").trails["north"]
	var farthest := 0.0
	for part: Node in station.get_children():
		if part is MeshInstance3D:
			farthest = maxf(farthest, part.visibility_range_end)
	assert_gt(farthest, station.position.distance_to(trail.sample(0.0)["position"]))
	var gap := INF
	for at in range(int(trail.total_length) - 300, int(trail.total_length)):
		var local: Vector3 = station.transform.affine_inverse() * (trail.sample(at)["position"] as Vector3)
		for part: Node in station.get_children():
			if part is MeshInstance3D and part.material_override != game.get_node("%Works")._materials["cliff"]:
				var box: AABB = part.transform * part.mesh.get_aabb()
				gap = minf(gap, Vector2(local.x, local.z).distance_to(Vector2(clampf(local.x, box.position.x, box.end.x), clampf(local.z, box.position.z, box.end.z))))
	assert_between(gap, 1.0, 8.0, "在步道旁,不擋路")


## 由鏡頭到角色的視線不被地形擋住。
func test_hiker_is_in_sight_on_the_way_down():
	var camera: CameraRig = game.get_node("%Camera")
	var terrain: TerrainData = game.get_node("%Terrain").data
	journey._follow(journey.route.line_plan("north"))
	for at in range(2, 200, 3):
		game.jump_to(at)
		var body: Vector3 = game.get_node("%Hiker").position + Vector3.UP * 1.2
		for i in range(1, 20):
			var point := body.lerp(camera.position, i / 20.0)
			if point.y < terrain.height_at(point.x, point.z):
				fail_test("%d m 處看不到角色" % at)
				return
	assert_true(true)


func test_walking_down_the_scree_never_darkens_and_keeps_a_natural_speed():
	journey._follow(journey.route.line_plan("north"))
	game.jump_to(1.0)
	game.expedition.set_pace(Journey.PLAYER_PACE)
	var hiker: Node3D = game.get_node("%Hiker")
	var bottom: float = journey.place_distances()["batongguan_fork"]
	var seconds := 0.0
	while journey.distance < bottom - 1.0 and seconds < 400.0:
		var before := hiker.position
		game.expedition.advance(0.1 * game.TIME_SCALE / 60.0 * game._time_rate())
		game._update_view(0.1)
		seconds += 0.1
		if game.get_node("%Veil").color.a > 0.0 or hiker.position.distance_to(before) > 0.2:
			fail_test("%.0f m 處變暗或走太快" % journey.distance)
			return
	assert_between(seconds, 90.0, 240.0)


func test_route_guide_marks_the_way_ahead_only():
	var guide: RouteGuide = game.get_node("%Guide")
	var button: Button = hud.get_node("%GuideButton")
	assert_false(guide.visible, "預設關")
	game.jump_to(journey.place_distances()["paiyun"] + 100.0)
	_key(KEY_L)
	assert_true(button.button_pressed)
	assert_true(guide.visible)
	assert_true(Preferences.read("guide", false), "下次沿用")
	var top: Vector3 = journey.sample(journey.total_length)["position"]
	assert_lt(guide.points[-1].distance_to(top), 0.5)
	assert_gt(guide.mesh.get_surface_count(), 0)
	hud.turn_around()
	game._update_view(0.0)
	assert_gt(guide.points[-1].distance_to(top), 1000.0, "掉頭後改標另一邊")
	button.button_pressed = false
	assert_false(guide.visible)


func test_west_peak_offers_the_shrine_and_the_way_back():
	journey._follow(journey.route.line_plan("west"))
	game.expedition.peaks.clear()
	game.jump_to(journey.total_length - 100.0)
	hud.refresh(0.0)
	assert_eq(_ways().size(), 1)
	assert_string_starts_with(_ways()[0], "前往山神祠")
	game._cruise()
	_steer(0, 0, 15.0)
	assert_eq(journey.choosing, "west_peak", "在山頂停下")
	assert_has(game.expedition.peaks, "west_peak")
	hud.refresh(0.0)
	assert_eq(_ways().size(), 2)
	assert_false(hud.get_node("%DroneButton").disabled, "山頂仍可起飛")
	var way: int = _ways().find_custom(func(t: String) -> bool: return t.contains("山神祠"))
	hud.get_node("%WayRows").get_child(way).pressed.emit()
	assert_eq(journey.line, "shrine")
	for i in 200:
		game.expedition.state = HikerState.new()
		_steer(0, 0, 1.0)
		if journey.at_end():
			break
	assert_true(journey.at_end(), "一路走到祠前")
	hud._retreat("trailhead")
	for i in 3000:
		game.expedition.state = HikerState.new()
		game.expedition.advance(1.0)
		if not game.expedition.exit_id.is_empty():
			break
	assert_eq(game.expedition.exit_id, "trailhead", "能一路撤退下山")
	hud.get_node("%Summary").visible = false


func test_arrow_directions():
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.FORWARD), "↑")
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.RIGHT), "→")
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.LEFT), "←")
	assert_eq(TrailView.arrow(Vector3.FORWARD, Vector3.BACK), "↓")


func test_starts_with_a_hint_that_goes_away_after_walking():
	var notice: Label = hud.get_node("%Notice")
	hud.notify_player("按住 W 前進")
	hud._notice_left = INF
	hud._hinting = true
	hud.refresh(60.0)
	assert_eq(notice.modulate.a, 1.0, "還沒走之前一直在")
	_steer(1, 0, 0.1)
	hud.refresh(1.0)
	assert_eq(notice.modulate.a, 0.0)


func test_turn_key():
	_key(KEY_R)
	assert_eq(journey.heading, -1)


func test_cannot_walk_past_the_end():
	game.jump_to(journey.total_length)
	_steer(1, 0, 1.0)
	assert_eq(journey.pace, Journey.Pace.STOP)
	assert_eq(journey.distance, journey.total_length)
	hud.turn_around()
	_steer(0, 0, 0.1)
	_steer(1, 0, 1.0)
	assert_lt(journey.distance, journey.total_length)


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


func test_pause_and_leave():
	assert_eq(hud.get_node("%LeaveButton").text, "儲存並回主選單")
	_key(KEY_ESCAPE)
	assert_true(get_tree().paused)
	assert_true(hud.get_node("%PauseRows").visible)
	hud.get_node("%ResumeButton").pressed.emit()
	assert_false(get_tree().paused)
	assert_false(hud.get_node("%PausePanel").visible)


## 不必知道 Esc,畫面上就有儲存並離開的按鈕;存檔能接著走。
func test_save_and_leave_button_is_on_screen():
	var button: Button = hud.get_node("%ExitButton")
	assert_true(button.is_visible_in_tree())
	assert_eq(button.text, "儲存離開")
	assert_true(hud.get_viewport().get_visible_rect().encloses(button.get_global_rect()))
	assert_false(button.get_global_rect().intersects(hud.get_node("%RouteBar").get_global_rect()), "不壓到下方的路線條")
	hud.leave_confirmed.disconnect(game._leave)
	hud.leave_confirmed.connect(game.save_trip)
	journey.distance = 1234.0
	button.pressed.emit()
	assert_almost_eq(TripSave.read("yushan")["trip"]["journey"]["distance"], 1234.0, 0.01)
	TripSave.erase("yushan")
	hud.leave_confirmed.disconnect(game.save_trip)
	hud.leave_confirmed.connect(game._leave)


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
	assert_false(hud.get_node("%SleepButton").visible)
	game.jump_to(journey.place_distances()["paiyun"])
	journey.clock = 720.0
	hud.refresh(0.0)
	assert_true(hud.get_node("%SleepButton").visible)
	assert_true(hud.get_node("%SleepButton").disabled)
	assert_string_contains(hud.get_node("%SleepButton").text, "14:00")
	journey.clock = 900.0
	hud.refresh(0.0)
	hud.get_node("%SleepButton").pressed.emit()
	assert_eq(hud.get_node("%Clock").text, "第 2 天 05:00")
	assert_string_contains(hud.get_node("%HutForecast").text, "今日預報")


func test_exhausted_hiker_cannot_walk_until_recovered():
	game.expedition.state.stamina = 0.0
	game.expedition.state.exhausted = true
	_steer(1, 0, 0.5)
	assert_eq(journey.distance, 0.0)
	hud.refresh(0.0)
	assert_eq(hud._rows["stamina"][2].text, "需要休息")
	game.expedition.state = HikerState.new()
	_steer(0, 0, 0.1)
	_steer(1, 0, 0.5)
	assert_gt(journey.distance, 0.0)


func _to_front_fork() -> void:
	game.jump_to(journey.place_distances()["front_fork"] - 1.0)
	game.expedition.set_pace(Journey.Pace.NORMAL)
	game.expedition.advance(3.0)
	hud.refresh(0.0)


func _ways() -> Array:
	return hud.get_node("%WayRows").get_children().map(func(b): return b.text)


func test_fork_choices_and_side_trail_bar():
	assert_false(hud.get_node("%Ways").visible)
	_to_front_fork()
	assert_true(hud.get_node("%Ways").visible)
	assert_eq(_ways().size(), 3)
	assert_string_starts_with(_ways()[0], "玉山主峰  8.2K")
	assert_string_starts_with(_ways()[1], "塔塔加登山口  2.7K")
	assert_string_starts_with(_ways()[2], "登上玉山前峰  0.8K  1 小時")
	hud.get_node("%WayRows").get_child(2).pressed.emit()
	assert_eq(journey.line, "front")
	assert_false(hud.get_node("%Ways").visible)
	assert_eq(hud.get_node("%LineName").text, "前峰支線")
	var bar: RouteBar = hud.get_node("%RouteBar")
	assert_eq(bar._symbols.map(func(s): return s["place"]["id"]), ["front_fork", "vajra_rock", "front_peak"])
	bar.hover(bar.x_of(journey.total_length))
	assert_eq(bar.get_node("%HoverName").text, "玉山前峰 0.8K")


func test_retreat_lists_exits_then_goes_straight_down():
	assert_true(hud.get_node("%RetreatButton").disabled, "還在登山口")
	game.jump_to(journey.place_distances()["white_forest"])
	hud.refresh(0.0)
	hud.get_node("%RetreatButton").button_pressed = true
	assert_eq(_ways().size(), 1)
	assert_string_starts_with(_ways()[0], "塔塔加登山口  5.0K")
	hud.get_node("%WayRows").get_child(0).pressed.emit()
	assert_false(hud.get_node("%Ways").visible)
	assert_eq(journey.heading, -1)
	var there := journey.distance
	_steer(0, 0, 1.0)
	assert_lt(journey.distance, there, "選好方向就自己走")


func test_side_trail_is_offered_before_and_after_the_fork():
	var fork: float = journey.place_distances()["front_fork"]
	for offset: float in [-120.0, 120.0]:
		journey._follow(journey.route.line_plan("main"))
		journey.going_to = ""
		game.jump_to(fork + offset)
		game.expedition.set_pace(Journey.Pace.NORMAL)
		hud.refresh(0.0)
		assert_eq(_ways().size(), 1)
		assert_string_starts_with(_ways()[0], "登上玉山前峰")
		hud.get_node("%WayRows").get_child(0).pressed.emit()
		for i in 400:
			game.expedition.state = HikerState.new()
			game.expedition.advance(1.0)
		assert_eq(journey.line, "front")
		assert_true(journey.at_end(), "一路走到山頂")
		assert_has(game.expedition.peaks, "front_peak")
	journey._follow(journey.route.line_plan("main"))
	game.jump_to(fork + 200.0)
	hud.refresh(0.0)
	assert_false(hud.get_node("%Ways").visible)


func test_keys_walk_up_to_the_front_peak():
	game.jump_to(journey.place_distances()["front_fork"] - 100.0)
	hud.refresh(0.0)
	hud.get_node("%WayRows").get_child(0).pressed.emit()
	for i in 900:
		game.expedition.state = HikerState.new()
		_steer(1, 0, 1.0)
		if journey.line == "front" and journey.at_end():
			break
	assert_eq(journey.line, "front")
	assert_true(journey.at_end())


func _rest_for(seconds: float) -> void:
	for i in int(seconds * 20.0):
		game._rest_a_while(0.05)
		game._update_view(0.05)


func test_walks_into_each_pavilion_sits_and_comes_back():
	var button: Button = hud.get_node("%RestButton")
	var hiker: Node3D = game.get_node("%Hiker")
	var terrain: TerrainData = game.get_node("%Terrain").data
	assert_false(button.visible)
	for building: Dictionary in journey.route.buildings.filter(func(b): return b["kind"].begins_with("pavilion")):
		game.jump_to(journey.place_distances()[building["at"]] - 20.0)
		game.expedition.set_pace(Journey.Pace.NORMAL)
		hud.refresh(0.0)
		assert_true(button.visible)
		_key(KEY_E)
		assert_eq(journey.pace, Journey.Pace.STOP)
		assert_true(hud.get_node("%TurnButton").disabled)
		var lowest := INF
		for i in 60:
			_rest_for(0.5)
			if game._rest.sitting == 0.0:
				lowest = minf(lowest, hiker.position.y - terrain.height_at(hiker.position.x, hiker.position.z))
		assert_gt(lowest, -0.15, "不會陷進地面")
		assert_true(game._rest.seated)
		assert_true(game.expedition.resting)
		assert_almost_eq(journey.distance, journey.place_distances()[building["at"]], 0.01)
		var pavilion: Node3D = game.get_node("%Works").get_node(building["kind"])
		assert_lt((pavilion.position - hiker.position).slide(Vector3.UP).length(), 3.6, "在亭子裡")
		var there := journey.distance
		_steer(1, 0, 0.05)
		_steer(0, 0, 0.05)
		_rest_for(20.0)
		assert_false(game._rest.active)
		assert_false(game.expedition.resting)
		assert_eq(journey.distance, there)
		assert_lt((hiker.position - journey.sample(there)["position"]).length(), 0.3)


## 山屋、景點與山頂也走得過去坐下,再走回步道。
func test_walks_to_the_benches_and_comes_back():
	var works: Node3D = game.get_node("%Works")
	var hiker: Node3D = game.get_node("%Hiker")
	var terrain: TerrainData = game.get_node("%Terrain").data
	for id: String in ["paiyun", "summit"]:
		var spot: Dictionary = works._benches[id]
		assert_lt(spot["trouble"], 50.0, id)
		game.jump_to(journey.place_distances()[id] - 15.0)
		game.expedition.set_pace(Journey.Pace.STOP)
		hud.refresh(0.0)
		assert_eq(hud.get_node("%RestButton").text, "坐下休息")
		assert_false(hud.get_node("%EatButton").visible)
		hud.get_node("%RestButton").pressed.emit()
		var lowest := INF
		for i in 80:
			_rest_for(0.5)
			if game._rest.sitting == 0.0:
				lowest = minf(lowest, hiker.position.y - terrain.height_at(hiker.position.x, hiker.position.z))
		assert_gt(lowest, -0.2, "不會陷進地面")
		assert_true(game._rest.seated, id)
		assert_lt((hiker.position - spot["at"]).slide(Vector3.UP).length(), 0.1)
		assert_eq(game.expedition.sheltered, id == "paiyun")
		hud.refresh(0.0)
		assert_true(hud.get_node("%EatButton").visible)
		assert_eq(hud.get_node("%RestButton").text, "起來繼續走")
		_key(KEY_E)
		_rest_for(25.0)
		assert_false(game._rest.active)
		assert_false(game.expedition.resting)


func test_vitality_is_always_shown_and_explains_itself():
	var vitality: Vitality = game.expedition.vitality
	var note: Label = hud.get_node("%VitalityNote")
	vitality.value = 60.0
	hud._vitality = 60.0
	hud._gain_left = 0.0
	hud.refresh(0.0)
	assert_eq(hud.get_node("%VitalityValue").text, "60")
	assert_false(note.visible, "正常時只有數字")
	vitality.add(Vitality.GOAL)
	hud.refresh(0.0)
	assert_eq(note.text, "+25")
	hud.refresh(3.0)
	assert_false(note.visible)
	vitality.value = 10.0
	hud.refresh(0.0)
	assert_eq(note.text, "找地方坐下休息")
	vitality.value = 0.0
	vitality.empty = 30.0
	hud.refresh(0.0)
	assert_string_contains(note.text, "60 分鐘")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), "元氣坐下休息起來繼續走吃行動糧剩找地方再分鐘不就要待援耗盡"), "")
	vitality.add(Vitality.START)
	for tall: bool in [false, true]:   # 三行說明的卡片不可碰到左上角
		hud.get_node("%ChartButton").button_pressed = tall
		hud.get_node("%CardText").text = "一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十一二三四五六"
		hud.get_node("%Card").visible = true
		hud._card_left = 5.0
		for i in 4:
			hud.refresh(0.0)
			await wait_process_frames(1)
		assert_false(hud.get_node("%Card").get_global_rect().intersects(hud.get_node("Status").get_global_rect()), "高度圖 %s" % tall)
	hud.get_node("%ChartButton").button_pressed = false
	hud.close_card()


func test_sights_appear_with_photo_while_walking():
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.path, Journal.photo_folder)
	game.jump_to(journey.place_distances()["white_forest"])
	game.expedition.set_pace(Journey.Pace.FAST)
	hud.get_node("%Card").visible = false
	hud._sights.seen.clear()
	hud._card_wait = 0.0
	var before: int = game.expedition.result()["score"]
	var names := []
	for i in 200:
		var shown: bool = hud.get_node("%Card").visible
		hud._update_sight(0.5)
		if hud.get_node("%Card").visible and not shown:
			names.append(hud.get_node("%CardName").text)
			assert_not_null(hud.get_node("%CardPhoto").texture, names[-1])
			assert_gt(hud.get_node("%CardText").text.length(), 20)
			assert_true(hud.get_node("%CardNew").visible)
	assert_has(names, "初見主峰", "主峰在東邊看得到")
	assert_gt(names.size(), 1, "一張接一張")
	assert_false(hud.get_node("%Card").visible, "自己收起來")
	assert_eq(journey.pace, Journey.Pace.FAST, "不停下腳步")
	assert_eq(game.expedition.result()["score"], before)
	assert_true(Journal.has_seen("first_main_peak"))
	hud._sights.seen.clear()
	hud._card_wait = 0.0
	hud._update_sight(0.0)
	assert_false(hud.get_node("%CardNew").visible, "看過的不算新發現")
	hud.get_node("%CardButton").pressed.emit()
	assert_false(hud.get_node("%Card").visible)


func test_map_moves_to_another_place_while_exploring():
	var button: Button = hud.get_node("%MapButton")
	hud.refresh(0.0)
	assert_true(button.disabled, "登山模式不能換地點")
	game.expedition.exploring = true
	_to_front_fork()
	assert_eq(journey.choosing, "front_fork")
	assert_false(button.disabled)
	_key(KEY_G)
	assert_true(get_tree().paused)
	assert_eq(hud._map.get_node("%Map").chosen["line"], "main")
	_key(KEY_ESCAPE)
	assert_false(get_tree().paused)
	assert_eq(journey.choosing, "front_fork", "返回不改變位置")
	button.pressed.emit()
	hud._map.get_node("%Map").choose("north", 700.0)
	hud._map._go()
	assert_false(get_tree().paused)
	assert_null(hud._map)
	assert_eq(journey.line, "north")
	assert_almost_eq(journey.distance, 700.0, 0.1)
	assert_eq(journey.pace, Journey.Pace.STOP)
	assert_eq(journey.choosing, "")
	assert_lt((game.get_node("%Hiker").position - journey.sample(game.cut.shown(700.0))["position"]).length(), 0.5)
	assert_eq(hud.get_node("%LineName").text, "北峰支線")


func test_no_auto_stop_or_speed_buttons():
	for id in ["ControlButton", "StopButton", "SlowButton", "NormalButton", "FastButton"]:
		assert_null(hud.get_node_or_null("%" + id), id)


func test_holding_forward_for_five_seconds_keeps_walking_until_a_key():
	game.jump_to(300.0)
	_steer(1, 0, 4.8)
	_steer(0, 0, 0.5)
	assert_eq(journey.pace, Journey.Pace.STOP, "不到五秒,放開就停")
	_steer(1, 0, 4.8)
	assert_false(game._cruising, "重新計時")
	_steer(1, 0, 0.4)
	assert_true(game._cruising)
	assert_eq(hud.get_node("%Notice").text, "自動前進中,按方向鍵接手")
	var there := journey.distance
	_steer(1, 0, 1.0)
	assert_true(game._cruising, "還沒放開不算接手")
	_steer(0, 0, 3.0)
	assert_eq(journey.pace, Journey.Pace.FAST)
	assert_gt(journey.distance, there + 10.0, "放開後繼續走")
	for keys: Array in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		game._cruise()
		_steer(0, 0, 0.5)
		assert_true(game._cruising)
		_steer(keys[0], keys[1], 0.1)
		assert_false(game._cruising, "按鍵接手 %s" % [keys])
		_steer(0, 0, 0.1)
		assert_eq(journey.pace, Journey.Pace.STOP)


func test_auto_walk_stops_at_fork_and_for_the_pavilion():
	game.jump_to(journey.place_distances()["front_fork"] - 20.0)
	game._cruise()
	for i in 100:
		_steer(0, 0, 0.1)
		if not journey.choosing.is_empty():
			break
	assert_eq(journey.choosing, "front_fork")
	assert_false(game._cruising)
	game.jump_to(journey.place_distances()["menglu"] - 20.0)
	journey.choosing = ""
	hud.refresh(0.0)
	game._cruise()
	_steer(0, 0, 0.1)
	hud.take_rest()
	_steer(0, 0, 0.1)
	assert_true(game._rest.active, "不會自己走出來")
	assert_false(game._cruising)


func test_turning_around_while_walking_by_itself():
	game.jump_to(500.0)
	game._cruise()
	_steer(0, 0, 0.5)
	hud.turn_around()
	_steer(0, 0, 3.0)
	assert_true(game._cruising)
	assert_lt(journey.distance, 500.0)
	assert_gt(game._facing.dot(game._path_direction()), 0.9)


func test_way_times_use_the_walking_pace():
	_to_front_fork()
	var cost := journey.cost_to("trailhead")
	var row: String = _ways().filter(func(t): return t.begins_with("塔塔加"))[0]
	assert_string_ends_with(row, "K  " + hud.duration(cost["minutes"] * journey.slowdown * 0.8))


func test_peak_names_from_the_summit():
	var names: PeakNames = hud.get_node("%PeakNames")
	journey.clock = 600.0
	game.jump_to(journey.total_length)
	hud.get_node("%PeaksButton").button_pressed = true
	assert_eq(names.found.size(), 5)
	for item: Dictionary in names.labels():
		assert_between(item["at"].x, 0.0, names.size.x)
		assert_between(item["at"].y, 0.0, names.size.y)
	game.expedition.weather.hours.fill(Weather.Kind.FOG)
	hud.get_node("%PeaksButton").button_pressed = false
	hud.get_node("%PeaksButton").button_pressed = true
	assert_eq(names.found, [])
	assert_eq(hud.get_node("%Notice").text, "雲霧遮住了山頭")
	assert_eq(hud.get_node("%Notice").modulate.a, 1.0)


func test_early_start_button():
	game.jump_to(journey.place_distances()["paiyun"])
	journey.clock = 1500.0
	hud.refresh(0.0)
	assert_false(hud.get_node("%SleepButton").disabled)
	assert_true(hud.get_node("%EarlyButton").disabled, "只剩一個半小時")
	journey.clock = 900.0
	hud.refresh(0.0)
	hud.get_node("%EarlyButton").pressed.emit()
	assert_eq(hud.get_node("%Clock").text, "第 2 天 02:30")


func test_duration_text():
	assert_eq(hud.duration(2.0), "5 分")
	assert_eq(hud.duration(60.0), "1 小時")
	assert_eq(hud.duration(82.0), "1 小時 20 分")


func test_summary():
	game.expedition.log.add(800.0, "起霧,仍繼續上攻", true)
	game.expedition.state.rescue = "失溫"
	game.expedition.finished.emit()
	assert_true(hud.get_node("%Summary").visible)
	assert_eq(hud.get_node("%SummaryTitle").text, "待援")
	assert_eq(Journal.trips()[0]["title"], "待援")
	assert_eq(hud.get_node("%SummaryReason").text, "失溫")
	assert_eq(hud.get_node("%SummaryScore").text, "0 分")
	var texts := hud.get_node("%Timeline").get_children().map(func(l): return l.text)
	assert_true("13:20" in texts and "起霧,仍繼續上攻" in texts)
	hud.get_node("%Summary").visible = false


func test_hiker_walks_at_a_natural_speed():
	var hiker: Node3D = game.get_node("%Hiker")
	var fastest := 0.0
	var moved := 0.0
	for heading: int in [1, -1]:
		journey.heading = heading
		for i in 60:
			game.jump_to(journey.total_length * (i + 0.5) / 60.0)
			journey.heading = heading
			journey.pace = Journey.Pace.NORMAL
			var before := hiker.position
			var piece: int = game.cut.piece(journey.distance) if "cut" in game else 0
			for frame in 20:   # 現實 1 秒
				journey.advance(game.TIME_SCALE / 60.0 * 0.05 * game._time_rate())
				game._update_view(0.0)
			if "cut" in game and game.cut.piece(journey.distance) != piece:
				continue
			fastest = maxf(fastest, hiker.position.distance_to(before))
			moved += hiker.position.distance_to(before)
	assert_lt(fastest, 2.2)
	assert_gt(moved / 120.0, 0.4)


func test_screen_darkens_only_at_a_cut():
	var veil: ColorRect = game.get_node("%Veil")
	var at := 0.0
	while game.cut.to_cut(at) > 0.05:
		at += 0.5
	for way: Array in [[1, Journey.Pace.NORMAL], [-1, Journey.Pace.FAST]]:
		game.jump_to(at - 100.0 * way[0])
		journey.heading = way[0]
		journey.pace = way[1]
		game._update_view(1.0)
		assert_eq(veil.color.a, 0.0)
		var dark_at_cut := false
		for i in 1200:
			var piece: int = game.cut.piece(journey.distance)
			journey.advance(game.TIME_SCALE / 60.0 / 60.0)
			game._update_view(1.0 / 60.0)
			if game.cut.piece(journey.distance) != piece:
				dark_at_cut = veil.color.a > 0.95
		assert_true(dark_at_cut, "方向 %d" % way[0])
		assert_eq(veil.color.a, 0.0)
	game.jump_to(at)
	journey.pace = Journey.Pace.STOP
	game._update_view(1.0)
	assert_eq(veil.color.a, 0.0, "停下時不變暗")


func test_views_change_only_the_camera():
	var camera: CameraRig = game.get_node("%Camera")
	var hiker: Node3D = game.get_node("%Hiker")
	game.jump_to(500.0)
	var before := hiker.transform
	hud.get_node("%PovButton").pressed.emit()
	game._update_view(0.0)
	assert_almost_eq(camera.position.y - hiker.position.y, 1.62, 0.05)
	assert_false(camera.get_cull_mask_value(CameraRig.BODY_LAYER), "看不到自己")
	assert_gt((-camera.basis.z).dot(-hiker.basis.z), 0.98, "看向前方")
	hud.get_node("%HighButton").pressed.emit()
	game._update_view(0.0)
	assert_gt(camera.position.y - hiker.position.y, 25.0)
	assert_true(camera.get_cull_mask_value(CameraRig.BODY_LAYER))
	assert_gt((-camera.basis.z).dot((hiker.position + Vector3.UP * 1.5 - camera.position).normalized()), 0.999, "角色在畫面中央")
	assert_true(hud.get_node("%HighButton").button_pressed)
	assert_eq(hiker.transform, before)
	assert_eq(Preferences.read("view", -1), CameraRig.View.DRONE, "下次沿用")
	_key(KEY_C)
	assert_eq(camera.view, CameraRig.View.POV)


## 以鍵盤走 seconds 秒。
func _steer(forward: int, turn: int, seconds: float) -> void:
	for i in int(seconds * 20.0):
		game.steer(forward, turn, 0.05)
		game.expedition.advance(game.TIME_SCALE / 60.0 * 0.05)
		game._update_view(0.05)


func test_keys_walk_turn_and_step_back():
	game.jump_to(500.0)
	_steer(1, 0, 2.0)
	assert_eq(journey.pace, Journey.Pace.FAST)
	var there := journey.distance
	assert_gt(there, 505.0)
	_steer(0, 0, 1.0)
	assert_eq(journey.distance, there, "放開就停")
	var facing: Vector3 = game._facing
	_steer(-1, 0, 1.0)
	assert_lt(journey.distance, there, "後退")
	assert_gt(game._facing.dot(facing), 0.9, "後退時面向不變")
	_steer(0, 1, PI / game.TURN_SPEED)
	assert_lt(game._facing.dot(facing), -0.9, "轉身")
	there = journey.distance
	_steer(1, 0, 1.0)
	assert_lt(journey.distance, there, "轉身後前進就是往回走")


func test_right_key_turns_right():
	game.jump_to(500.0)
	var right: Vector3 = game._facing.cross(Vector3.UP)
	_steer(0, 1, 0.3)
	assert_gt(game._facing.dot(right), 0.3)


func test_holding_forward_stops_at_fork_then_follows_facing():
	game.jump_to(journey.place_distances()["front_fork"] - 3.0)
	_steer(1, 0, 6.0)
	assert_eq(journey.choosing, "front_fork", "按住不放不會穿過岔路")
	_steer(0, 0, 0.1)
	var side: Dictionary = journey.options().filter(func(o): return o["line"] == "front")[0]
	var turns := 0
	while game._facing.dot(journey.way_of(side)) < 0.95 and turns < 200:
		_steer(0, 1, 0.05)
		turns += 1
	_steer(1, 0, 0.5)
	assert_eq(journey.line, "front")
	assert_eq(journey.heading, 1)


func test_holding_forward_never_turns_back_by_itself():
	var worst := INF
	for heading: int in [1, -1]:
		game.jump_to(5.0 if heading > 0 else journey.total_length - 5.0)
		journey.heading = heading
		game._facing = game._path_direction()
		for i in 60000:
			if not journey.choosing.is_empty() or journey.at_end():
				game.steer(0, 0, 0.05)
				if journey.at_end():
					break
			game.steer(1, 0, 0.05)
			game.expedition.state = HikerState.new()
			journey.advance(game.TIME_SCALE / 60.0 * 0.05)
			game._locate()
			game._facing = game._facing.slerp(game._way_ahead(), 1.0 - exp(-0.05 * 3.0)).normalized()
			worst = minf(worst, game._facing.dot(game._path_direction()))
			if journey.heading != heading or journey.line != "main":
				break
		assert_eq(journey.heading, heading)
		assert_true(journey.at_end(), "走完整條主線,停在 %.0f" % journey.distance)
	gut.p("面向與步道方向最大的落差(cos):%.2f" % worst)


func test_drone_flies_only_from_summits():
	var button: Button = hud.get_node("%DroneButton")
	game.jump_to(journey.place_distances()["paiyun"])
	hud.refresh(0.0)
	assert_true(button.disabled)
	assert_true(button.visible)
	game.jump_to(journey.total_length)
	hud.refresh(0.0)
	assert_false(button.disabled)
	game.expedition.weather.hours.fill(Weather.Kind.FOG)
	button.pressed.emit()
	assert_false(game.get_node("%Drone").flying)
	assert_eq(hud.get_node("%Notice").text, "霧太濃,不能起飛")


func test_drone_circles_every_summit_above_ground():
	var drone: Drone = game.get_node("%Drone")
	var camera: CameraRig = game.get_node("%Camera")
	var terrain: TerrainData = game.get_node("%Terrain").data
	for line: String in ["main", "front", "west", "north"]:
		journey._follow(journey.route.line_plan(line))
		game.jump_to(journey.total_length)
		hud.refresh(0.0)
		var normal := camera.transform
		var hand_height: float = game.get_node("%Hiker").position.y
		_key(KEY_F)
		assert_true(drone.flying, line)
		assert_between(drone.position.y - hand_height, 0.9, 1.9, "從手上起飛")
		var headings := {}
		var lowest := INF
		var highest := 0.0
		var jump := 0.0
		var before := Vector3.INF
		for i in 700:
			game._fly(0.1)
			game._update_view(0.0)
			if not drone.flying:
				break
			lowest = minf(lowest, camera.position.y - terrain.height_at(camera.position.x, camera.position.z))
			highest = maxf(highest, camera.position.y - hand_height)
			if before != Vector3.INF:
				jump = maxf(jump, camera.position.distance_to(before))
			before = camera.position
			if drone.phase == Drone.Phase.ORBIT:
				headings[int(rad_to_deg(atan2(-camera.basis.z.x, -camera.basis.z.z)) + 180.0) / 30] = true
				assert_lt(drone.view(normal).basis.z.y, 0.25)
		assert_false(drone.flying, "自己飛回來")
		assert_eq(headings.size(), 12, "看過四面八方")
		assert_gt(highest, 25.0)
		assert_gt(lowest, 0.6)
		assert_lt(jump, 5.0, "鏡頭不跳動")
		assert_lt(camera.position.distance_to(normal.origin), 0.1, "恢復原本的視角")


func test_flight_holds_the_hiker_and_ends_early():
	var drone: Drone = game.get_node("%Drone")
	game.jump_to(journey.total_length)
	journey.heading = -1
	hud.refresh(0.0)
	hud.call_drone()
	hud.turn_around()
	assert_eq(journey.heading, -1)
	game.steer(1, 0, 0.1)
	assert_eq(journey.pace, Journey.Pace.STOP)
	for i in 120:
		game._fly(0.1)
	assert_eq(drone.phase, Drone.Phase.ORBIT)
	assert_eq(hud.get_node("%DroneButton").text, "降落")
	hud.get_node("%DroneButton").pressed.emit()
	for i in 65:
		game._fly(0.1)
	assert_false(drone.flying)
	hud.refresh(0.0)
	hud.call_drone()
	assert_true(drone.flying, "可以再放一次")
	for i in 120:
		game._fly(0.1)
	assert_false(drone.returning())
	game.expedition.weather.hours.fill(Weather.Kind.GALE)
	game._fly(0.1)
	assert_true(drone.returning())
	assert_eq(hud.get_node("%Notice").text, "風太大,空拍機返回")


func test_buttons_on_the_right_do_not_overlap():
	var window := get_window().size
	get_window().size = Vector2i(1280, 720)
	_to_front_fork()
	await wait_process_frames(3)
	var screen: Vector2 = hud.get_node("%PeakNames").size
	var groups: Rect2 = hud.get_node("%Groups").get_global_rect()
	var ways: Rect2 = hud.get_node("%Ways").get_global_rect()
	var bar: Rect2 = hud.get_node("Bottom/Rows/BarPanel").get_global_rect()
	gut.p("畫面 %s 按鈕 %s 岔路 %s 路線條 %s" % [screen, groups, ways, bar])
	get_window().size = window
	assert_eq(screen, Vector2(1280, 720))
	assert_gt(groups.position.x, screen.x * 0.8)
	assert_true(Rect2(Vector2.ZERO, screen).encloses(groups))
	assert_true(groups.encloses(hud.get_node("%GuideButton").get_global_rect()))
	assert_false(groups.intersects(bar))
	assert_false(ways.intersects(groups))
	assert_false(ways.intersects(bar))


func _hold(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## 由系統的按鍵事件一路走到移動,不直接呼叫 steer。
func test_real_key_events_move_the_hiker():
	for pair: Array in [[KEY_W, 1], [KEY_UP, 1], [KEY_S, -1], [KEY_DOWN, -1]]:
		journey.heading = 1
		game.jump_to(500.0)
		_hold(pair[0], true)
		for i in 10:
			game._process(0.05)
		_hold(pair[0], false)
		game._process(0.05)
		assert_gt((journey.distance - 500.0) * pair[1], 1.0, OS.get_keycode_string(pair[0]))
		assert_eq(journey.pace, Journey.Pace.STOP, "放開就停")
	for pair: Array in [[KEY_D, 1.0], [KEY_RIGHT, 1.0], [KEY_A, -1.0], [KEY_LEFT, -1.0]]:
		journey.heading = 1
		game.jump_to(500.0)
		var right: Vector3 = game._facing.cross(Vector3.UP)
		_hold(pair[0], true)
		for i in 5:
			game._process(0.05)
		_hold(pair[0], false)
		game._process(0.05)
		assert_gt(game._facing.dot(right) * pair[1], 0.2, OS.get_keycode_string(pair[0]))
		assert_eq(journey.distance, 500.0)


func test_card_stays_above_the_route_bar():
	hud._show_sight(hud._sights.all[0])
	await wait_process_frames(3)
	hud.refresh(0.0)
	var card: Rect2 = hud.get_node("%Card").get_global_rect()
	assert_lte(card.end.y, hud.get_node("%RouteBar").get_global_rect().position.y)
	hud.close_card()


func test_height_chart_replaces_the_bar_and_nothing_overlaps():
	var chart: RouteChart = hud.get_node("%RouteChart")
	var bar: RouteBar = hud.get_node("%RouteBar")
	var button: Button = hud.get_node("%ChartButton")
	assert_true(bar.visible)
	assert_false(chart.visible)
	var at := button.get_global_rect()
	_key(KEY_H)
	await wait_process_frames(3)
	hud.refresh(0.0)
	assert_true(chart.visible)
	assert_false(bar.visible)
	assert_true(Preferences.read("chart", false), "下次還是高度圖")
	assert_gt(chart.size.y, 100.0)
	assert_eq(button.get_global_rect(), at, "切換鈕不移動")
	for watching: bool in [false, true]:
		hud.get_node("%Watch").visible = watching
		if watching:   # 手錶面板佔掉右上角
			hud.get_node("%Tools").add_theme_constant_override("margin_top", 34 + int(hud.get_node("%Watch").size.y))
		hud._fit_bottom()
		await wait_process_frames(3)
		var panel: Rect2 = hud.get_node("%BarPanel").get_global_rect()
		var tools: Rect2 = hud.get_node("%Groups").get_global_rect()
		assert_false(panel.intersects(tools), "右側按鈕 %s 面板 %s" % [tools, panel])
		assert_true(hud.get_viewport().get_visible_rect().encloses(tools), str(tools))
	hud.get_node("%Watch").visible = false
	var status: Rect2 = hud.get_node("Status").get_global_rect()
	for sight: Dictionary in hud._sights.all:
		hud._show_sight(sight)
		hud.refresh(0.0)
		await wait_process_frames(1)
		hud.refresh(0.0)
		var card: Rect2 = hud.get_node("%Card").get_global_rect()
		assert_false(card.intersects(status), sight["name"])
		assert_lte(card.end.y, hud.get_node("%BarPanel").get_global_rect().position.y, sight["name"])
	hud.close_card()
	button.button_pressed = false
	assert_true(bar.visible)


func test_height_chart_shows_side_lines_and_position():
	var chart: RouteChart = hud.get_node("%RouteChart")
	hud.get_node("%ChartButton").button_pressed = true
	await wait_process_frames(3)
	assert_eq(chart._curves.size(), journey.route.lines.size())
	var spots := chart.profile.spots.filter(func(s: Dictionary) -> bool: return s["place"]["id"] == "north_peak")
	chart.hover(chart.point_of(spots[0]["line"], spots[0]["distance"]))
	assert_string_starts_with(chart.get_node("%ChartName").text, "玉山北峰  1.9K  38")
	assert_eq(chart.at(Vector2(chart.size.x * 0.5, 2.0)), {}, "登山模式不能點選位置")
	_to_front_fork()
	hud.get_node("%WayRows").get_child(2).pressed.emit()
	assert_eq(chart._shown[0], "front", "走進支線,位置跟著到支線上")
	hud.get_node("%ChartButton").button_pressed = false
