class_name Hiker
extends Node3D
## 以簡單幾何體組成的登山者;legs 依走過的距離擺動。

var _legs: Array[Node3D] = []


func _ready() -> void:
	_box(Vector3(0.42, 0.62, 0.26), Vector3(0, 1.12, 0), Color(0.80, 0.27, 0.18), self)
	_box(Vector3(0.36, 0.56, 0.24), Vector3(0, 1.16, 0.25), Color(0.16, 0.30, 0.42), self)
	_box(Vector3(0.24, 0.26, 0.24), Vector3(0, 1.58, 0), Color(0.86, 0.67, 0.52), self)
	_box(Vector3(0.36, 0.07, 0.38), Vector3(0, 1.73, 0), Color(0.80, 0.70, 0.48), self)
	for x: float in [-0.11, 0.11]:
		var hip := Node3D.new()
		hip.position = Vector3(x, 0.82, 0)
		add_child(hip)
		_box(Vector3(0.16, 0.82, 0.18), Vector3(0, -0.41, 0), Color(0.22, 0.23, 0.24), hip)
		_legs.append(hip)


func stride(distance: float, moving: bool) -> void:
	var swing := sin(distance * 1.2) * 0.5 if moving else 0.0
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing


func _box(size: Vector3, at: Vector3, color: Color, parent: Node3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
