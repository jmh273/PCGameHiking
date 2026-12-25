class_name Hiker
extends Node3D
## 登山者。模型的每個部位以關節為原點,四肢依走過的距離擺動。

const COLORS := {
	"jacket": Color(0.36, 0.055, 0.04), "trousers": Color(0.12, 0.13, 0.14), "skin": Color(0.62, 0.40, 0.28),
	"hair": Color(0.03, 0.025, 0.02), "hat": Color(0.42, 0.36, 0.24), "pack": Color(0.06, 0.15, 0.23),
	"strap": Color(0.035, 0.04, 0.045), "mat": Color(0.16, 0.19, 0.12), "boots": Color(0.17, 0.10, 0.06),
	"sole": Color(0.03, 0.03, 0.03), "pole": Color(0.45, 0.46, 0.48),
}
const RAINCOAT := Color(0.75, 0.52, 0.05)
const HIP := Vector3(0.095, 0.90, 0)
const SHOULDER := Vector3(0.20, 1.39, 0)
## 走一步(左右各一)的距離,公尺。
const STRIDE := 1.5
## 拉繩時雙手各抓一次上升的高度,公尺。
const PULL := 0.9

var _body := Node3D.new()
var _joints := {}
var _materials := {}


func _ready() -> void:
	add_child(_body)
	var parts: Node = load("res://assets/hiker/hiker.glb").instantiate()
	var meshes := {}
	for node: MeshInstance3D in parts.find_children("*", "MeshInstance3D"):
		meshes[str(node.name)] = node.mesh
	parts.free()
	_attach("Body", meshes["Body"], _body, Vector3.ZERO)
	_attach("Pack", meshes["Pack"], _body, Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var mirror := Vector3(side, 1, 1)
		var thigh := _attach("thigh%d" % side, meshes["Thigh"], self, HIP * mirror)
		_attach("shin%d" % side, meshes["Shin"], thigh, Vector3(0, -0.43, -0.01))
		var arm := _attach("arm%d" % side, meshes["Arm"], _body, SHOULDER * mirror)
		var forearm := _attach("forearm%d" % side, meshes["Forearm"], arm, Vector3(0, -0.28, 0))
		_attach("pole%d" % side, meshes["Pole"], forearm, Vector3(0, -0.27, -0.03))


func wear(raincoat: bool, poles: bool) -> void:
	_materials["jacket"].albedo_color = RAINCOAT if raincoat else COLORS["jacket"]
	_materials["jacket"].roughness = 0.45 if raincoat else 0.9
	for side in [-1, 1]:
		_joints["pole%d" % side].visible = poles


## 其他登山客的衣著:部位 → 顏色。
func dress(colors: Dictionary, poles: bool) -> void:
	for id: String in colors:
		_materials[id].albedo_color = colors[id]
	for side in [-1, 1]:
		_joints["pole%d" % side].visible = poles


func stride(distance: float, moving: bool) -> void:
	var phase := distance / STRIDE * TAU
	var amount := 1.0 if moving else 0.0
	for side: int in [-1, 1]:
		var swing := sin(phase) * side * amount
		var lift := maxf(0.0, cos(phase) * side) * amount
		_joints["thigh%d" % side].rotation.x = swing * 0.42 + lift * 0.28
		_joints["shin%d" % side].rotation.x = -0.06 - lift * 0.85
		_joints["arm%d" % side].rotation = Vector3(-swing * 0.35 + 0.18, 0, side * 0.12)
		_joints["forearm%d" % side].rotation.x = 0.75
		_joints["pole%d" % side].rotation.x = -0.93 + swing * 0.2
	_body.position.y = absf(cos(phase)) * 0.025 * amount - 0.015
	_body.rotation = Vector3(-0.09 * amount - 0.03, sin(phase) * 0.05 * amount, 0)


## 拉繩攀爬,amount 為 0 到 1,height 為目前高度。雙手輪流往上抓繩,腳交替踩岩面;登山杖收起來。
## 每次 stride 與 wear 之後呼叫。
func climb(amount: float, height: float) -> void:
	if amount <= 0.0:
		return
	var phase := height / PULL * TAU
	for side: int in [-1, 1]:
		var reach := sin(phase) * side * 0.5 + 0.5          # 1 為往上伸到最高
		var step := sin(phase + PI) * side * 0.5 + 0.5      # 手腳交錯
		var arm: Vector3 = _joints["arm%d" % side].rotation
		_joints["arm%d" % side].rotation = arm.lerp(Vector3(lerpf(1.0, 2.15, reach), 0, side * -0.16), amount)
		_joints["forearm%d" % side].rotation.x = lerpf(_joints["forearm%d" % side].rotation.x, lerpf(1.25, 0.45, reach), amount)
		_joints["thigh%d" % side].rotation.x = lerpf(_joints["thigh%d" % side].rotation.x, lerpf(0.15, 1.15, step), amount)
		_joints["shin%d" % side].rotation.x = lerpf(_joints["shin%d" % side].rotation.x, lerpf(-0.15, -1.2, step), amount)
		_joints["pole%d" % side].visible = false
	_body.rotation = _body.rotation.lerp(Vector3(0.10, sin(phase) * 0.07, sin(phase) * 0.03), amount)
	_body.position.y = lerpf(_body.position.y, 0.0, amount)


## 伸手托住空拍機,amount 為 0 到 1。每次 stride 與 wear 之後呼叫。
func hold(amount: float) -> void:
	if amount <= 0.0:
		return
	_joints["arm1"].rotation = _joints["arm1"].rotation.lerp(Vector3(1.25, 0, -0.05), amount)
	_joints["forearm1"].rotation.x = lerpf(_joints["forearm1"].rotation.x, 0.35, amount)
	_joints["pole1"].visible = false


## 坐下,amount 為 0 到 1。每次 stride 之後呼叫;背包卸在身旁的長椅上。
func sit(amount: float) -> void:
	for side: int in [-1, 1]:
		_joints["thigh%d" % side].rotation.x = lerpf(_joints["thigh%d" % side].rotation.x, 1.5, amount)
		_joints["shin%d" % side].rotation.x = lerpf(_joints["shin%d" % side].rotation.x, -1.5, amount)
		_joints["arm%d" % side].rotation.x = lerpf(_joints["arm%d" % side].rotation.x, 0.45, amount)
		if amount > 0.0:
			_joints["pole%d" % side].visible = false
	_joints["Pack"].position = Vector3(0.62, -0.32, -0.12) * amount


## 右手掌上方的位置。
func hand() -> Vector3:
	return _joints["forearm1"].global_transform * Vector3(0, -0.30, -0.03) + Vector3.UP * 0.10


## 把身體放到指定的可見圖層。
func set_layer(layer: int) -> void:
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 1 << (layer - 1)


func _attach(id: String, mesh: Mesh, parent: Node3D, at: Vector3) -> Node3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	for i in mesh.get_surface_count():
		node.set_surface_override_material(i, _material(mesh.surface_get_material(i).resource_name))
	parent.add_child(node)
	_joints[id] = node
	return node


func _material(id: String) -> StandardMaterial3D:
	if not _materials.has(id):
		var material := StandardMaterial3D.new()
		material.albedo_color = COLORS[id]
		material.roughness = 0.4 if id == "pole" else 0.9
		material.metallic = 0.7 if id == "pole" else 0.0
		if id in ["jacket", "trousers", "pack", "hat"]:
			material.rim_enabled = true
			material.rim = 0.25
			material.rim_tint = 0.6
		_materials[id] = material
	return _materials[id]
