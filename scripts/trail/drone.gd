class_name Drone
extends Node3D
## 山頂的空拍機:從手上升空,繞山頂一圈後飛回手上。航線只由時間決定。

enum Phase { HAND, RISE, ORBIT, RETURN }

## 各階段的秒數。
const LASTS := {Phase.HAND: 2.0, Phase.RISE: 6.0, Phase.ORBIT: 48.0, Phase.RETURN: 6.0}
const RADIUS := 70.0
const HEIGHT := 30.0
## 航線高於周圍最高地形的公尺數。
const CLEARANCE := 15.0
## 環繞時的俯角:下方看得到山頂,上方看得到天際線。
const ORBIT_PITCH := 0.14
const STEEPEST := 1.35
const LOWEST := 0.7

var flying := false
var phase := Phase.HAND

var _time := 0.0
var _climb := 0.0         ## 0 在手上,1 在環繞的高度
var _angle := 0.0
var _start := 0.0
var _height := HEIGHT
var _hand := Vector3.ZERO
var _center := Vector3.ZERO
var _front := Transform3D.IDENTITY
var _recalled := false
var _look := Vector2.ZERO
var _terrain: TerrainData
var _rotors: Array[Node3D] = []


func _ready() -> void:
	visible = false
	var dark := Color(0.09, 0.10, 0.11)
	_box(self, Vector3(0.11, 0.05, 0.19), Vector3.ZERO, Color(0.62, 0.64, 0.66))
	_box(self, Vector3(0.05, 0.045, 0.05), Vector3(0, -0.03, -0.10), dark)
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var tip := Vector3(side * 0.15, 0.02, end * 0.13)
			var arm := _box(self, Vector3(0.02, 0.018, tip.length()), tip / 2.0, dark)
			arm.basis = Basis.looking_at(tip)
			_box(self, Vector3(0.03, 0.05, 0.03), tip, dark)
			var rotor := _box(self, Vector3(0.19, 0.004, 0.016), tip + Vector3.UP * 0.03, dark)
			_rotors.append(rotor)


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.5
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node


## hand 為手掌位置,center 為角色腳下,facing 為角色面向。
func launch(hand: Vector3, center: Vector3, facing: Vector3, terrain: TerrainData) -> void:
	_hand = hand
	_center = center
	_terrain = terrain
	_start = atan2(facing.x, facing.z)
	_angle = _start
	_height = HEIGHT
	for i in 48:
		for ring in range(1, 8):
			var way := _way(TAU * i / 48.0) * RADIUS * ring / 7.0
			_height = maxf(_height, terrain.height_at(center.x + way.x, center.z + way.z) + CLEARANCE - center.y)
	var eye := _above_ground(hand + facing * 1.9 + facing.cross(Vector3.UP) * 0.7 + Vector3.UP * 0.25)
	_front = Transform3D(Basis.looking_at(hand - eye), eye)
	phase = Phase.HAND
	_time = 0.0
	_climb = 0.0
	_look = Vector2.ZERO
	_recalled = false
	flying = true
	visible = true
	_place()


## 飛回手上。剛起飛時會先升到一半再返回。
func recall() -> void:
	_recalled = true


func returning() -> bool:
	return flying and (_recalled or phase == Phase.RETURN)


func look(drag: Vector2) -> void:
	_look.x = wrapf(_look.x - drag.x * 0.005, -PI, PI)
	_look.y = clampf(_look.y + drag.y * 0.004, -0.9, 1.2)


func advance(delta: float) -> void:
	if not flying:
		return
	_time += delta
	var part := minf(_time / LASTS[phase], 1.0)
	match phase:
		Phase.HAND:
			_climb = 0.0
		Phase.RISE:
			_climb = part
		Phase.ORBIT:   # 起步與收尾放慢
			_angle = _start + TAU * (part - sin(TAU * part) / TAU * 0.8)
		Phase.RETURN:
			_climb = 1.0 - part
	if _recalled and phase in [Phase.RISE, Phase.ORBIT] and _climb >= 0.5:
		phase = Phase.RETURN
		_time = LASTS[phase] * (1.0 - _climb)
	elif part >= 1.0:
		if phase == Phase.RETURN:
			flying = false
			visible = false
			return
		phase = (phase + 1) as Phase
		_time = 0.0
	for i in _rotors.size():
		_rotors[i].rotation.y += delta * 47.0 * (1 if i % 2 else -1) * minf(1.0, _time + float(phase))
	_place()


## 角色托著空拍機的程度,0 到 1。
func held() -> float:
	if not flying:
		return 0.0
	if phase == Phase.HAND:
		return smoothstep(0.0, 0.6, _time)
	return 1.0 - smoothstep(0.0, 0.25, _climb)


## 目前的鏡頭。normal 為角色原本的鏡頭,降落時銜接回去。
func view(normal: Transform3D) -> Transform3D:
	var weight := smoothstep(0.05, 0.5, _climb)
	var pitch := lerpf(minf(atan2(position.y - _center.y - 1.0, _radius()), STEEPEST), ORBIT_PITCH, smoothstep(0.5, 1.0, _climb))
	pitch = clampf(pitch + _look.y * weight, -1.3, STEEPEST)
	var ahead := -_way(_angle).rotated(Vector3.UP, _look.x * weight)
	var own := Basis.looking_at(ahead * cos(pitch) - Vector3.UP * sin(pitch))
	var base := normal if phase == Phase.RETURN else _front
	var at := _above_ground(base.origin.lerp(position + Vector3.DOWN * 0.08, weight))
	return Transform3D(Basis(base.basis.get_rotation_quaternion().slerp(own.get_rotation_quaternion(), weight)), at)


## 鏡頭進到空拍機裡時不畫機身,免得擋住畫面。
func hide_near(camera: Vector3) -> void:
	visible = flying and camera.distance_to(position) > 1.0


func _radius() -> float:
	return lerpf(0.6, RADIUS, smoothstep(0.35, 1.0, _climb))


func _place() -> void:
	var route := _center + _way(_angle) * _radius()
	route.y = lerpf(_hand.y, _center.y + _height, smoothstep(0.0, 0.7, _climb))
	position = _hand.lerp(route, smoothstep(0.0, 0.2, _climb))
	rotation = Vector3(0, _angle, 0)


static func _way(angle: float) -> Vector3:
	return Vector3(sin(angle), 0, cos(angle))


func _above_ground(at: Vector3) -> Vector3:
	at.y = maxf(at.y, _terrain.height_at(at.x, at.z) + LOWEST)
	return at
