extends Node3D
## 步道場景:把行程規則、3D 畫面與介面接起來。

signal playable

const TIME_SCALE := TrailCut.TIME_SCALE
## 略過一段路時,淡出與淡入各花的秒數。
const FADE := 0.4
## 鍵盤轉身的速度(弧度/秒)。
const TURN_SPEED := 1.8
## 按住前進這麼多秒後,放開也會繼續走。
const CRUISE_AFTER := 5.0
## 在岔路繼續踏步或按著前進,這麼多秒沒有選擇就沿主線走。
const FORK_WAIT := 8.0
## 在岔路轉過身後,繼續踏步這麼多秒就走上面向的那條路。
const TURNED_WAIT := 1.5
## 坐下時身體降低的公尺數。
const SEAT_DROP := 0.42
## 坐在涼亭裡時,時間加快的倍率;健身模式不加快。
const REST_SPEED := 5.0
## 每隔這麼多秒自動暫存,當機時最多少走這一段。
const SAVE_EVERY := 60.0

var expedition: Expedition
var journey: Journey
var is_playable := false
## 目前這條線的距離換算。
var cut: TrailCut

var _facing := Vector3.FORWARD
var _cuts := {}           ## 線 id → TrailCut
var _piece := 0
var _at := 0.0            ## 畫面上的沿線位置
## 正在走的方向:1 前進、-1 後退、0 停下。
var _stepping := 0
var _turning := false
## 連續按住前進的秒數。
var _held := 0.0
## 自動前進中,直到再按方向鍵或被停下。
var _cruising := false
## 用前進鍵點出的步頻。
var _tempo := KeyTempo.new()
## 自動前進開始後還沒放開前進鍵。
var _latched := false
## 被岔路、描述卡等停下後,要放開按鍵才能再走。
var _spent := false
## 停在岔路後轉過身,代表要自己選方向。
var _picking := false
var _fork_wait := 0.0
## 自動前進時走到岔路,等選擇的時間到了要接著走。
var _drifting := false
var _rest := RestStop.new()
## 涼亭正面的方向,休息時鏡頭由外面看進亭子。
var _rest_front := Vector3.FORWARD
## 鏡頭轉到亭子正面的程度,0 到 1。
var _rest_look := 0.0
## 這一幀是踏步在前進,不是按鍵。
var _stepped := false
var _unsaved := 0.0
@onready var _steps: StepInput = %Steps
@onready var _drone: Drone = %Drone
@onready var _camera: CameraRig = %Camera
@onready var _hiker: Hiker = %Hiker


func _ready() -> void:
	set_process(false)
	%Hud.visible = false
	%Hud.leave_confirmed.connect(_leave)
	%Tour.finished.connect(_end_tour)
	%Hud.turned.connect(_face_ahead)
	%Hud.view_chosen.connect(%Camera.set_view)
	%Hud.walk_called.connect(_walk_the_way)
	%Hud.drone_called.connect(_launch)
	%Hud.rest_called.connect(_enter_pavilion)
	%Hud.place_picked.connect(move_to)
	%Hud.guide_toggled.connect(_show_guide)
	_steps.link_changed.connect(_link_changed)
	var route := Mountains.route(TripSetup.mountain)
	var terrain := Mountains.terrain(TripSetup.mountain)
	if not TripSetup.gear:
		TripSetup.renew(0)
	if not route or not terrain or not TripSetup.gear:
		%LoadingText.text = "找不到遊戲資料,請重新解壓縮遊戲"
		return
	journey = Journey.new(route, route.line_plan(RouteNetwork.MAIN))
	var start := TripSetup.start
	if not start.is_empty():
		journey.start_at(start["line"], start["distance"])
	expedition = Expedition.new(journey, TripSetup.weather, TripSetup.gear, TripSetup.seed_value, not start.is_empty())
	if not TripSetup.saved.is_empty():
		expedition.restore(TripSetup.saved["trip"])
	expedition.finished.connect(TripSave.erase.bind(route.id))
	await get_tree().process_frame
	for feature: Dictionary in route.features:
		if feature["kind"] == "tunnel":
			var bored := Journey.new(route, route.line_plan(feature["line"]))
			for km: float in [feature["from"], feature["to"]]:
				terrain.tunnel.append(bored.sample(bored._distance_of_km(km))["position"])
	await %Terrain.build(terrain)
	%Trail.build(journey, terrain, %Terrain.material)
	await get_tree().process_frame
	%Works.build(%Trail)
	await get_tree().process_frame
	%Scenery.roughness = %Trail.roughness()
	%Scenery.widths = %Trail.extra_widths()
	%Scenery.treeline = route.treeline
	%Scenery.clearings = %Works.clearings()
	%Scenery.set_groves(%Works.groves())
	var ground: GroundMap = %Works.ground()
	%Scenery.ground = ground
	%Terrain.material.set_shader_parameter("ground_map", ground.texture())
	%Terrain.material.set_shader_parameter("ground_size", Vector2(ground.columns, ground.rows))
	%Terrain.material.set_shader_parameter("treeline", route.treeline)
	%Terrain.material.set_shader_parameter("strata", float(route.strata))
	var white := Vector2.INF
	for building: Dictionary in route.buildings:
		if building["at"] == "white_forest":
			white = Vector2(building["x"], building["z"])
	await %Scenery.build(terrain, %Trail.path_points(1.5), %Trail.marker_spots(), %Works.pads(), white)
	for line: String in %Trail.trails:
		_cuts[line] = TrailCut.continuous(%Trail.trails[line]) if TripSetup.touring else TrailCut.new(%Trail.trails[line])
	if expedition.exploring and not TripSetup.touring:
		_show_exactly(journey.distance)
	_locate()
	%Crowd.build(%Trail, %Works)
	_gather()
	_camera.terrain = terrain
	_camera.drone = _drone
	_hiker.set_layer(CameraRig.BODY_LAYER)
	_facing = _path_direction()
	%Weather.environment = %Environment.environment
	%Weather.sun = %Sun
	%Weather.lamp = %Lamp
	%Weather.ground = %Terrain.material
	_apply_quality()
	%Hud.steps = _steps
	%Hud.tempo = _tempo
	%Hud.setup(expedition, Sightings.new([] if TripSetup.touring else Mountains.sights(TripSetup.mountain), TripSetup.seed_value), terrain, _drone, _rest)
	if not TripSetup.saved.is_empty():
		%Hud.restore(TripSetup.saved["hud"])
	%Hud.visible = not TripSetup.touring
	%Loading.visible = false
	_update_view(0.0)
	%Scenery.grow(5000)
	if TripSetup.touring:
		%Hud.process_mode = PROCESS_MODE_DISABLED   # 不接按鍵
		%Tour.begin(self, Tour.scenes(route, Mountains.sights(route.id), Tour.load_picks(route.id)))
	is_playable = true
	set_process(true)
	if _steps.connected:   # 載入時就連上了
		_link_changed(true)
	playable.emit()


func _process(delta: float) -> void:
	if TripSetup.touring:
		%Tour.tick()
		return
	var ahead := int(_tempo.update(_axis(KEY_W, KEY_UP) == 1, delta, _cruising))
	steer(_with_steps(ahead - _axis(KEY_S, KEY_DOWN)), _axis(KEY_D, KEY_RIGHT) - _axis(KEY_A, KEY_LEFT), delta)
	_rest_a_while(delta)
	var walked := journey.walked
	expedition.advance(delta * TIME_SCALE / 60.0 * _time_rate())
	%Hud.workout.tick(delta, journey.walked - walked, journey.current()["position"].y,
			_steps.cadence, _steps.heart)
	if _drone.flying:
		_fly(delta)
	_update_view(delta)
	%Hud.refresh(delta)
	_unsaved += delta
	if _unsaved >= SAVE_EVERY:
		save_trip()


## 遊戲時間的倍率:坐在涼亭裡加快,走在整段走完的路段時放慢。
func _time_rate() -> float:
	if _rest.seated and not expedition.exploring:
		return REST_SPEED
	if journey.pace == Journey.Pace.STOP:
		return 1.0
	return (_cuts[journey.line] as TrailCut).time_rate(journey.distance) * (_steps.pace() if _stepped else _tempo.pace())


func _link_changed(on: bool) -> void:
	%Hud.notify_player(_steps.device_name() + "已連線,踏步前進" if on else _steps.trouble().get_slice("\n", 0))


## 沒按方向鍵時由踏步決定前進;停止踏步就停下,不會變成自動前進。
func _with_steps(forward: int) -> int:
	_stepped = forward == 0 and _steps.walking()
	if _stepped:
		_held = 0.0
		# 踏步沒有「放開按鍵」:體力恢復後直接繼續走,只有岔路與盡頭要等玩家。
		if _spent and journey.choosing.is_empty() and not journey.at_end() and not expedition.state.exhausted:
			_spent = false
		return 1
	if forward == 0 and _steps.connected:
		_cruising = false
	return forward


func _show_guide(on: bool) -> void:
	%Guide.visible = on
	%Guide.follow(journey, _at)


static func _axis(key: Key, other: Key) -> int:
	return int(Input.is_physical_key_pressed(key) or Input.is_physical_key_pressed(other))


## 一幀的按鍵:forward 為 1 前進、-1 後退;turn 為 1 右轉、-1 左轉。
func steer(forward: int, turn: int, delta: float) -> void:
	if forward != 0 and _rest.active:
		_rest.leave()
	if %Hud.busy() or expedition.is_over():
		forward = 0
		turn = 0
	if _stepping != 0 and journey.pace == Journey.Pace.STOP:
		_spent = true
		_drifting = _cruising
		_cruising = false
	_wait_at_fork(forward, turn, delta)
	if _cruising:
		_latched = _latched and forward > 0
		if turn != 0 or forward < 0 or forward > 0 and not _latched:
			_cruising = false
		else:
			forward = 1
	if forward == 0:
		_spent = false
	_turning = turn != 0
	_picking = not journey.choosing.is_empty() and (_picking or _turning)
	_facing = _facing.rotated(Vector3.UP, -turn * TURN_SPEED * delta)
	if forward == 0 or _spent:
		_stepping = 0
		_held = 0.0
		expedition.set_pace(Journey.Pace.STOP)
		return
	# 行進方向只在開始走或轉身時決定,髮夾彎才不會自己掉頭。
	if forward != _stepping or _turning:
		_aim(_facing * forward)
	_stepping = forward
	expedition.set_pace(Journey.PLAYER_PACE)
	_held = _held + delta if forward > 0 and not _cruising and not _tempo.tapping else 0.0
	if _held >= CRUISE_AFTER and turn == 0:
		_cruise()


## 停在岔路又還想往前走時倒數,時間到就沿主線走;已經轉身就走上面向的路。
func _wait_at_fork(forward: int, turn: int, delta: float) -> void:
	if journey.choosing.is_empty() or turn != 0 or forward < 0:
		_drifting = false
	var waiting := not journey.choosing.is_empty() and turn == 0 and (_drifting or forward > 0 and _spent) \
			and (_picking or journey.line == RouteNetwork.MAIN and not journey.at_end())
	if not waiting:
		_fork_wait = 0.0
		return
	var limit := TURNED_WAIT if _picking else FORK_WAIT
	var before := ceili(limit - _fork_wait)
	_fork_wait += delta
	var left := ceili(limit - _fork_wait)
	if left <= 0:
		_fork_wait = 0.0
		_spent = false
		if _drifting:
			_drifting = false
			_cruise()
	elif not _picking and (left != before or _fork_wait == delta):
		%Hud.notify_player("%d 秒後沿主線前進" % left)


## 開始自動前進;走不動時(體力耗盡、在盡頭)不動。
func _cruise() -> void:
	expedition.set_pace(Journey.PLAYER_PACE)
	if journey.pace == Journey.Pace.STOP:
		return
	_cruising = true
	_latched = true
	_held = 0.0
	_stepping = 1
	_spent = false
	_picking = false
	%Hud.notify_player("自動前進中,按方向鍵接手")


## 選了岔路、支線或撤退後,沿選好的方向自動前進。
func _walk_the_way() -> void:
	_cruising = false
	_cruise()
	if not _cruising:
		_face_ahead()


## 選最接近 way 的走法;在岔路轉過身時選岔路的方向,沒轉身就沿原路線走。
func _aim(way: Vector3) -> void:
	if _picking:
		_picking = false
		var options := journey.options()
		options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return journey.way_of(a).dot(way) > journey.way_of(b).dot(way))
		expedition.choose(options[0])
		return
	var heading := 1 if way.dot(%Trail.direction_at(_at)) >= 0.0 else -1
	if heading != journey.heading:
		journey.turn_around()


func _face_ahead() -> void:
	if not _cruising:   # 自動前進時由畫面慢慢轉過去
		_locate()
		_facing = _path_direction()


## center 為環繞的中心,平常就是角色腳下。
func _launch(center := _hiker.position) -> void:
	_hiker.stride(_at, false)
	_hiker.hold(1.0)
	_drone.launch(_hiker.hand(), center, _facing, _camera.terrain)


## 走到涼亭旁的步道,再走進亭子坐下。
func _enter_pavilion() -> void:
	var building := expedition.pavilion()
	var points := PackedVector3Array([_hiker.position])
	var from := _at
	journey.distance = journey.place_distances()[building["at"]]
	_locate()
	for i in range(1, int(absf(_at - from) / 2.0) + 1):   # 沿步道走,不直接切過山坡
		points.append(journey.sample(move_toward(from, _at, i * 2.0))["position"])
	points.append(journey.sample(_at)["position"])
	var gate := points.size() - 1
	var seat: Dictionary = %Works.seat(building["kind"])
	points.append_array(seat["points"])
	_rest_front = seat["front"]
	_rest.begin(points, gate, seat["facing"], _facing)


func _rest_a_while(delta: float) -> void:
	if not _rest.active:
		return
	_rest.advance(delta)
	if _rest.seated:
		expedition.sit_down()
	else:
		expedition.resting = false
	if not _rest.active:
		_facing = _rest.facing


## 健身模式途中換到另一個地點。
func move_to(line: String, distance: float) -> void:
	_rest.cancel()
	expedition.resting = false
	journey.start_at(line, distance)
	%Hud.workout.moved()
	_show_exactly(journey.distance)
	_stepping = 0
	_cruising = false
	jump_to(journey.distance)
	%Scenery.grow(3000)
	_update_view(0.0)
	%Hud.refresh(0.0)


## 導覽:切到某一景的位置、時刻、天氣與鏡頭。
func stage(scene: Dictionary) -> void:
	_drone.flying = false
	_drone.visible = false
	journey.start_at(scene["line"], scene["from"])
	journey.heading = 1
	journey.choosing = ""
	journey.clock = scene["clock"]
	expedition.weather.hours.fill(scene["weather"])
	_stepping = 0
	_camera.set_view(TourShow.VIEWS[scene["view"]])
	jump_to(scene["from"])
	perform(scene, 0.0, 0.0)
	%Scenery.grow(TourShow.GROW)
	if scene["view"] == Tour.FLY:
		_launch(scene["target"] if scene["target"] != null else _hiker.position)
		_drone.look(Vector2(0, deg_to_rad(scene["pitch"]) / 0.004))


## 導覽:演出這一景,part 為進度 0 到 1。
func perform(scene: Dictionary, part: float, delta: float) -> void:
	var walking: bool = delta > 0.0 and journey.distance < scene["to"]
	if walking:
		journey.distance = minf(scene["to"], journey.distance + TourShow.PACE * delta)
	_stepping = int(walking)
	journey.pace = Journey.PLAYER_PACE if walking else Journey.Pace.STOP
	_camera.yaw = deg_to_rad(lerpf(scene["yaw"].x, scene["yaw"].y, smoothstep(0.0, 1.0, part)))
	if not _drone.flying:
		_camera.pitch = deg_to_rad(scene["pitch"])
	if scene["target"] != null:
		var way: Vector3 = ((scene["target"] as Vector3) - _hiker.position).slide(Vector3.UP)
		_camera.yaw += _facing.signed_angle_to(way, Vector3.UP)
	if _drone.flying:
		_drone.advance(delta * TourShow.FLIGHT_RATE)
	_update_view(delta)


## 選到的位置照實際地點顯示,不併到最近的里程樁旁。
func _show_exactly(distance: float) -> void:
	_cuts[journey.line] = TrailCut.new(%Trail.trails[journey.line], distance)


## 登山模式記下整趟行程,健身模式只記位置。
func save_trip() -> void:
	_unsaved = 0.0
	if not is_playable or expedition.is_over() or TripSetup.touring:
		return
	var id := journey.route.id
	if expedition.exploring:
		TripSave.write(id, {"line": journey.line, "distance": journey.distance}, true)
		return
	TripSave.write(id, {"seed": TripSetup.seed_value, "trip": expedition.snapshot(), "hud": %Hud.snapshot(),
			"clock": %Hud.clock_text(), "km": %Hud.get_node("%Km").text})


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_trip()
		if is_playable:
			%Hud.record_workout()


func _fly(delta: float) -> void:
	var reason: String = %Hud.grounded_reason()
	if not _drone.returning() and (expedition.is_over() or not reason.is_empty()):
		_drone.recall()
		if not reason.is_empty():
			%Hud.notify_player(reason + ",空拍機返回")
	_drone.advance(delta)


func _apply_quality() -> void:
	var high := Quality.is_high()
	var sky: ShaderMaterial = %Environment.environment.sky.sky_material
	sky.set_shader_parameter("noise_map", %Terrain.noise)
	%Environment.environment.ssao_enabled = high
	%Environment.environment.glow_enabled = high
	%Sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_ORTHOGONAL
	%Sun.directional_shadow_max_distance = 140.0 if high else 40.0
	get_viewport().msaa_3d = Viewport.MSAA_4X if high else Viewport.MSAA_DISABLED


func jump_to(distance: float) -> void:
	journey.distance = distance
	_locate()
	%Veil.color.a = 0.0
	_gather()
	_facing = _path_direction()
	_update_view(0.0)


func _path_direction() -> Vector3:
	return %Trail.direction_at(_at) * journey.heading


## 走路時身體該朝的方向;後退時和行進方向相反。
func _way_ahead() -> Vector3:
	return _path_direction() * (-1.0 if _stepping < 0 else 1.0)


func _gather() -> void:
	%Crowd.gather(%Trail.trails[journey.line], _at, journey.clock, expedition.current_weather())


## 換算目前位置;剛略過一段路時回傳 true。
func _locate() -> bool:
	var before := cut
	cut = _cuts[journey.line]
	var piece := cut.piece(journey.distance)
	var skipped := cut == before and piece != _piece
	_piece = piece
	_at = cut.shown(journey.distance)
	return skipped


## 走近略過處時變暗,過了就亮回來。moved 為這一幀在畫面上走的距離。
func _shade(delta: float, moved: float) -> void:
	if delta <= 0.0:
		return
	var near := cut.to_cut(journey.distance, journey.heading) < moved / delta * FADE * 1.5
	%Veil.color.a = move_toward(%Veil.color.a, 1.0 if near and moved > 0.0 else 0.0, delta / FADE)


func _update_view(delta: float) -> void:
	var before := _at
	if _locate():
		_facing = _way_ahead()
		%Scenery.focus = journey.sample(_at)["position"]
		%Scenery.grow(120)   # 趁全黑時補上附近的植物與登山客
		_gather()
	else:
		_shade(delta, absf(_at - before))
	var way := _way_ahead()
	if _stepping != 0 and not _turning:   # 停著或轉身時,面向由玩家決定
		_facing = _facing.slerp(way, 1.0 - exp(-delta * 3.0)).normalized() if _facing.dot(way) > -0.99 else way
	var at: Vector3 = journey.sample(_at)["position"]
	var facing := _facing
	if _rest.active:
		at = _rest.position + Vector3.DOWN * SEAT_DROP * _rest.sitting
		facing = _rest.facing
	_hiker.position = at
	var climbing: float = 0.0 if _rest.active else %Trail.climbing(%Trail.trails[journey.line], _at)
	if climbing > 0.0:   # 上下都面向岩壁
		var wall: Vector3 = %Trail.uphill_at(_at)
		facing = wall if climbing >= 1.0 or facing.dot(wall) < -0.99 else facing.slerp(wall, climbing).normalized()
	_hiker.basis = Basis.looking_at(facing)
	if _rest.active:
		_hiker.stride(_rest.walked, _rest.moving)
	else:
		_hiker.stride(_at, journey.pace != Journey.Pace.STOP)
	_hiker.wear(expedition.gear.worn["raincoat"], expedition.gear.has("poles"))
	_hiker.climb(climbing, at.y)
	_hiker.hold(_drone.held())
	_hiker.sit(_rest.sitting if _rest.active else 0.0)
	if climbing > 0.0:
		facing = _facing
	_rest_look = move_toward(_rest_look, 1.0 if _rest.active else 0.0, delta / 2.0) if delta > 0.0 else float(_rest.active)
	if _camera.view != CameraRig.View.POV:
		facing = _facing.rotated(Vector3.UP, _facing.signed_angle_to(-_rest_front, Vector3.UP) * smoothstep(0.0, 1.0, _rest_look))
	_camera.follow(at, facing)
	_camera.show_body(_drone.flying or _camera.view != CameraRig.View.POV)
	if _drone.flying:
		_camera.transform = _drone.view(_camera.transform)
		_drone.hide_near(_camera.position)
	%Crowd.move(%Trail.trails[journey.line], _at, journey.clock, expedition.current_weather(), _camera.position, delta)
	%Scenery.focus = _drone.position if _drone.flying else at
	%Guide.follow(journey, _at)
	%Weather.covered = _camera.terrain.in_tunnel(at) and not _drone.flying
	if %Works.nanheng.cloud:
		%Works.nanheng.cloud.visible = expedition.current_weather() == Weather.Kind.CLEAR
	%Weather.show_weather(expedition.current_weather(), journey.clock, at, expedition.gear.has("headlamp"), delta)


func _leave() -> void:
	save_trip()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


## 導覽結束,回到選路線的頁面。
func _end_tour() -> void:
	get_tree().change_scene_to_file("res://scenes/explore.tscn")
