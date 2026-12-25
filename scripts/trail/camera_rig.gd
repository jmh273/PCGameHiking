class_name CameraRig
extends Camera3D
## 跟著角色的鏡頭,有三種視角,拖曳滑鼠可環顧。空拍機飛行時,拖曳改為轉動空拍機的鏡頭。

enum View { POV, FOLLOW, DRONE }

const DISTANCE := {View.FOLLOW: 7.5, View.DRONE: 45.0}
const PITCH := {View.POV: 0.05, View.FOLLOW: 0.28, View.DRONE: 0.85}
const PITCH_LIMITS := {View.POV: Vector2(-1.2, 1.2), View.FOLLOW: Vector2(-0.5, 1.3), View.DRONE: Vector2(0.15, 1.5)}
const HEAD := Vector3(0, 1.5, 0)
const EYES := Vector3(0, 1.62, 0)
const CLEARANCE := 0.7
## 下坡時抬高的程度:身後的坡有多陡,跟隨視角就多抬高幾成;POV 則往下看幾成。
const SLOPE_LIFT := 0.8
const SLOPE_LOOK := 0.5
const SLOPE_REACH := 6.0
## 角色身體所在的可見圖層;POV 不顯示這一層,影子與頭燈仍保留。
const BODY_LAYER := 10

var terrain: TerrainData
var drone: Drone
var view := View.FOLLOW
## 相對於前進方向的水平角與俯角(弧度)。
var yaw := 0.0
var pitch := 0.28


func set_view(chosen: int) -> void:
	view = chosen as View
	yaw = 0.0
	pitch = PITCH[view]
	show_body(view != View.POV)


func show_body(on: bool) -> void:
	set_cull_mask_value(BODY_LAYER, on)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		look(event.relative)


func look(drag: Vector2) -> void:
	if drone and drone.flying:
		drone.look(drag)
		return
	yaw = wrapf(yaw - drag.x * 0.005, -PI, PI)
	pitch = clampf(pitch + drag.y * 0.004, PITCH_LIMITS[view].x, PITCH_LIMITS[view].y)


## 由 from 往 way 走,地面升高的角度;沒有升高時為 0。
func _rise(from: Vector3, way: Vector3) -> float:
	return maxf(0.0, atan2(terrain.height_at(from.x + way.x, from.z + way.z) - from.y, way.length()))


## 由 from 往 way 走,地面下降的角度;沒有下降時為 0。
func _fall(from: Vector3, way: Vector3) -> float:
	return maxf(0.0, atan2(from.y - terrain.height_at(from.x + way.x, from.z + way.z), way.length()))


func follow(target: Vector3, facing: Vector3) -> void:
	var ahead := facing.rotated(Vector3.UP, yaw)
	if view == View.POV:
		position = target + EYES
		position.y = maxf(position.y, terrain.ground_below(position) + CLEARANCE)
		var down := pitch + _fall(target, ahead * SLOPE_REACH) * SLOPE_LOOK
		basis = Basis.looking_at(ahead * cos(down) - Vector3.UP * sin(down))
		return
	var focus := target + HEAD
	var tilt := pitch
	var seen: View = View.FOLLOW if terrain.in_tunnel(target) else view   # 隧道裡沒有高處可看
	if seen != view:
		tilt = clampf(tilt, 0.0, PITCH[View.FOLLOW])
	if view == View.FOLLOW and not terrain.in_tunnel(target, 8.0):
		tilt = minf(pitch + _rise(target, -ahead * SLOPE_REACH) * SLOPE_LIFT, PITCH_LIMITS[view].y)
	var offset := -ahead * cos(tilt) + Vector3.UP * sin(tilt)
	var distance: float = DISTANCE[seen]
	# 往外逐步檢查,遇到地形就抬高,角色才不會被山坡擋住。
	var lift := 0.0
	for i in range(1, 11):
		var t := i / 10.0
		var point := focus + offset * distance * t
		lift = maxf(lift, (terrain.ground_below(point) + CLEARANCE * t - point.y) / t)
	position = focus + offset * distance + Vector3.UP * lift
	look_at(focus)
