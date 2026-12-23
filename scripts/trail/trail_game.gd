extends Node3D
## 步道場景:把行程規則、3D 畫面與介面接起來。

signal playable

## 現實 1 秒等於遊戲 20 秒。
const TIME_SCALE := 20.0
const FOLDER := "res://data/yushan/"

var expedition: Expedition
var journey: Journey
var is_playable := false

var _facing := Vector3.FORWARD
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
	journey = Journey.new(route, route.plan_between(route.places_with("start")[0]["id"], route.places_with("goal")[0]["id"]))
	expedition = Expedition.new(journey, TripSetup.weather, TripSetup.gear, TripSetup.seed_value)
	await get_tree().process_frame
	await %Terrain.build(terrain)
	%Trail.build(journey, terrain)
	_camera.terrain = terrain
	_facing = _path_direction()
	%Weather.environment = %Environment.environment
	%Weather.sun = %Sun
	%Weather.lamp = %Lamp
	%Hud.setup(expedition)
	%Hud.visible = true
	%Loading.visible = false
	_update_view(0.0)
	is_playable = true
	set_process(true)
	playable.emit()


func _process(delta: float) -> void:
	expedition.advance(delta * TIME_SCALE / 60.0)
	_update_view(delta)
	%Hud.refresh(delta)


func jump_to(distance: float) -> void:
	journey.distance = distance
	_facing = _path_direction()
	_update_view(0.0)


func _path_direction() -> Vector3:
	return %Trail.direction_at(journey.distance) * journey.heading


func _update_view(delta: float) -> void:
	_facing = _facing.slerp(_path_direction(), 1.0 - exp(-delta * 3.0)).normalized() \
			if _facing.dot(_path_direction()) > -0.99 else _path_direction()
	var at: Vector3 = journey.current()["position"]
	_hiker.position = at
	_hiker.basis = Basis.looking_at(_facing)
	_hiker.stride(journey.distance, journey.pace != Journey.Pace.STOP)
	_camera.follow(at, _facing)
	%Weather.show_weather(expedition.current_weather(), journey.clock, at, expedition.gear.has("headlamp"), delta)


func _leave() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
