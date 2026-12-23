extends MeshInstance3D
## 主選單背景的示意山形(程式產生,不是真實地形)。

const SIZE := 40
const STEP := 0.5


func _ready() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 3952
	noise.frequency = 0.09
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for x in SIZE:
		for z in SIZE:
			var a := _point(noise, x, z)
			var b := _point(noise, x + 1, z)
			var c := _point(noise, x + 1, z + 1)
			var d := _point(noise, x, z + 1)
			for corner: Vector3 in [a, b, c, a, c, d]:
				tool.set_color(_color((a.y + b.y + c.y + d.y) / 4.0))
				tool.add_vertex(corner)
	tool.generate_normals()
	mesh = tool.commit()


func _point(noise: FastNoiseLite, x: int, z: int) -> Vector3:
	var pos := Vector2(x - SIZE / 2.0, z - SIZE / 2.0) * STEP
	var ridge := absf(noise.get_noise_2d(x, z))
	var peak := maxf(0.0, 1.0 - pos.length() / 9.5)
	return Vector3(pos.x, pow(peak, 1.5) * 7.0 - ridge * 4.5 * peak, pos.y)


func _color(height: float) -> Color:
	if height > 3.8:
		return Color(0.93, 0.95, 0.96)
	if height > 2.2:
		return Color(0.52, 0.53, 0.5)
	return Color(0.21, 0.36, 0.31)
