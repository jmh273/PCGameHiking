extends Node3D
## 步道場景:把行程規則、3D 畫面與介面接起來。

signal playable

const TIME_SCALE := TrailCut.TIME_SCALE
## 略過一段路時,淡出與淡入各花的秒數。
const FADE := 0.4
const FOLDER := "res://data/yushan/"

var expedition: Expedition
var journey: Journey
var is_playable := false
## 目前這條線的距離換算。
var cut: TrailCut

var _facing := Vector3.FORWARD
var _cuts := {}           ## 線 id → TrailCut
var _piece := 0
var _at := 0.0            ## 畫面上的沿線位置
@onready var _camera: CameraRig = %Camera
@onready var _hiker: Hiker = %Hiker


func _ready() -> void:
	set_process(false)
	%Hud.visible = false
	%Hud.leave_confirmed.connect(_leave)
	var route := RouteNetwork.load_file(FOLDER + "route.json")
	var terrain := TerrainData.load_file(FOLDER + "terrain.bin")
	if not TripSetup.gear:
		TripSetup.renew(0)
	if not route or not terrain or not TripSetup.gear:
		%LoadingText.text = "找不到遊戲資料,請重新解壓縮遊戲"
		return
	journey = Journey.new(route, route.line_plan(RouteNetwork.MAIN))
	expedition = Expedition.new(journey, TripSetup.weather, TripSetup.gear, TripSetup.seed_value)
	await get_tree().process_frame
	await %Terrain.build(terrain)
	%Trail.build(journey, terrain, %Terrain.material)
	await get_tree().process_frame
	%Works.build(%Trail)
	await get_tree().process_frame
	%Scenery.roughness = %Trail.roughness()
	var white := Vector2.INF
	for building: Dictionary in route.buildings:
		if building["at"] == "white_forest":
			white = Vector2(building["x"], building["z"])
	await %Scenery.build(terrain, %Trail.path_points(1.5), %Trail.marker_spots(), %Works.pads(), white)
	for line: String in %Trail.trails:
		_cuts[line] = TrailCut.new(%Trail.trails[line])
	_locate()
	%Crowd.build(%Trail, %Works)
	_gather()
	_camera.terrain = terrain
	_facing = _path_direction()
	%Weather.environment = %Environment.environment
	%Weather.sun = %Sun
	%Weather.lamp = %Lamp
	%Weather.ground = %Terrain.material
	_apply_quality()
	%Hud.setup(expedition, Sightings.new(Sightings.load_file(FOLDER + "sights.json"), TripSetup.seed_value), terrain)
	%Hud.visible = true
	%Loading.visible = false
	_update_view(0.0)
	%Scenery.grow(5000)
	is_playable = true
	set_process(true)
	playable.emit()


func _process(delta: float) -> void:
	expedition.advance(delta * TIME_SCALE / 60.0)
	_update_view(delta)
	%Hud.refresh(delta)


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
		_facing = _path_direction()
		%Scenery.focus = journey.sample(_at)["position"]
		%Scenery.grow(120)   # 趁全黑時補上附近的植物與登山客
		_gather()
	else:
		_shade(delta, absf(_at - before))
	_facing = _facing.slerp(_path_direction(), 1.0 - exp(-delta * 3.0)).normalized() \
			if _facing.dot(_path_direction()) > -0.99 else _path_direction()
	var at: Vector3 = journey.sample(_at)["position"]
	_hiker.position = at
	_hiker.basis = Basis.looking_at(_facing)
	_hiker.stride(_at, journey.pace != Journey.Pace.STOP)
	_hiker.wear(expedition.gear.worn["raincoat"], expedition.gear.has("poles"))
	_camera.follow(at, _facing)
	%Crowd.move(%Trail.trails[journey.line], _at, journey.clock, expedition.current_weather(), _camera.position, delta)
	%Scenery.focus = at
	%Weather.show_weather(expedition.current_weather(), journey.clock, at, expedition.gear.has("headlamp"), delta)


func _leave() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
