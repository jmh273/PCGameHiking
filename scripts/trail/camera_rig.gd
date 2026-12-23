class_name CameraRig
extends Camera3D
## 繞著角色轉的鏡頭:平常在後上方,拖曳滑鼠可環顧。

const DISTANCE := 7.5
const HEAD := Vector3(0, 1.5, 0)
const CLEARANCE := 0.7

var terrain: TerrainData
## 相對於前進方向的水平角與俯角(弧度)。
var yaw := 0.0
var pitch := 0.28


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		look(event.relative)


func look(drag: Vector2) -> void:
	yaw = wrapf(yaw - drag.x * 0.005, -PI, PI)
	pitch = clampf(pitch + drag.y * 0.004, -0.5, 1.3)


func follow(target: Vector3, facing: Vector3) -> void:
	var focus := target + HEAD
	var back := -facing.rotated(Vector3.UP, yaw)
	var offset := back * cos(pitch) + Vector3.UP * sin(pitch)
	# 往外逐步檢查,遇到地形就抬高,角色才不會被山坡擋住。
	var lift := 0.0
	for i in range(1, 11):
		var t := i / 10.0
		var point := focus + offset * DISTANCE * t
		lift = maxf(lift, (terrain.height_at(point.x, point.z) + CLEARANCE * t - point.y) / t)
	position = focus + offset * DISTANCE + Vector3.UP * lift
	look_at(focus)
