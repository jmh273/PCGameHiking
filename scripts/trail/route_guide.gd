class_name RouteGuide
extends MeshInstance3D
## 前方路線:在步道上方標出接下來要走的路。越遠畫得越寬,被地形擋住的部分以淡色顯示。

const REACH := 4000.0
const COLOR := Color(0.98, 0.72, 0.20)
const LIFT := 0.22
## 走了幾公尺才重畫。
const EVERY := 2.0
## 不畫在腳下。
const START := 1.5

## 目前畫出的路。
var points := PackedVector3Array()

var _shown := []


func _ready() -> void:
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hidden_part := _paint(0.28)
	hidden_part.no_depth_test = true
	var paint := _paint(1.0)
	paint.next_pass = hidden_part
	material_override = paint


static func _paint(alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(COLOR, alpha)
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


## at 為畫面上的沿線位置。
func follow(journey: Journey, at: float) -> void:
	if not visible:
		return
	var state := [journey.line, journey.heading, journey.going_to, journey.course.size(), snappedf(at, EVERY)]
	if state == _shown:
		return
	_shown = state
	points = journey.ahead(at, REACH)
	mesh = _ribbon()


func _ribbon() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var gone := 0.0
	for i in points.size():
		if i > 0:
			gone += points[i].distance_to(points[i - 1])
		if gone < START:
			continue
		var way := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var side := way.cross(Vector3.UP).normalized() * (0.12 + gone * 0.0025)
		var center := points[i] + Vector3.UP * (LIFT + gone * 0.002)
		vertices.append(center - side)
		vertices.append(center + side)
	var ribbon := ArrayMesh.new()
	if vertices.size() >= 4:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return ribbon
