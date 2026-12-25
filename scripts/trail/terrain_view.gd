class_name TerrainView
extends Node3D
## 把 TerrainData 變成分塊網格。頂點與 TerrainData.height_at 使用相同的三角形。

const CHUNK := 48

var data: TerrainData
## 地形與步道共用的材質。
var material := ShaderMaterial.new()
## 雜訊貼圖,天空的雲也使用。
var noise: ImageTexture


func build(terrain: TerrainData) -> void:
	data = terrain
	_prepare_material()
	await get_tree().process_frame
	for row in range(0, data.rows - 1, CHUNK):
		for column in range(0, data.columns - 1, CHUNK):
			_build_chunk(column, row)
		await get_tree().process_frame


func _build_chunk(column: int, row: int) -> void:
	var width := mini(CHUNK, data.columns - 1 - column)
	var depth := mini(CHUNK, data.rows - 1 - row)
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for z in depth + 1:
		for x in width + 1:
			vertices.append(Vector3((column + x) * data.cell, data.heights[(row + z) * data.columns + column + x],
					(row + z) * data.cell))
	var fine := []
	for z in depth:
		for x in width:
			var key := Vector2i(column + x, row + z)
			if data.fine_cells.has(key):
				fine.append(key)
			else:
				_quad(indices, z * (width + 1) + x, width + 1)
	var step := data.cell / data.subdivisions
	var stride := data.subdivisions + 1
	var fine_vertices := PackedVector3Array()
	var fine_indices := PackedInt32Array()
	for key: Vector2i in fine:
		var first := fine_vertices.size()
		var start: int = data.fine_cells[key]
		for z in stride:
			for x in stride:
				fine_vertices.append(Vector3(key.x * data.cell + x * step, data.fine_heights[start + z * stride + x],
						key.y * data.cell + z * step))
		for z in data.subdivisions:
			for x in data.subdivisions:
				_quad(fine_indices, first + z * stride + x, stride)
	var flat := PackedVector3Array()
	flat.resize(vertices.size())
	flat.fill(Vector3.UP)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(vertices, flat, indices))
	mesh.surface_set_material(0, material)
	if fine:   # 修路的陡坡不在法線圖上,細地形自帶平滑法線
		var tool := SurfaceTool.new()
		tool.create_from_arrays(_arrays(fine_vertices, null, fine_indices))
		tool.generate_normals()
		tool.commit(mesh)
		mesh.surface_set_material(1, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)


static func _arrays(vertices: PackedVector3Array, normals: Variant, indices: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func _prepare_material() -> void:
	material.shader = preload("res://scripts/trail/terrain.gdshader")
	for id in ["forest", "grass", "rock", "scree", "path"]:
		material.set_shader_parameter(id + "_map", load("res://assets/nature/%s.jpg" % id))
		if id != "grass":
			material.set_shader_parameter(id + "_normal", load("res://assets/nature/%s_normal.jpg" % id))
	var source := FastNoiseLite.new()
	source.seed = 3
	source.frequency = 0.012
	source.fractal_octaves = 5
	var picture := source.get_seamless_image(512, 512)
	picture.generate_mipmaps()
	noise = ImageTexture.create_from_image(picture)
	material.set_shader_parameter("noise_map", noise)
	material.set_shader_parameter("slope_map", _slope_map())
	material.set_shader_parameter("map_size", Vector2(data.columns, data.rows))
	if data.tunnel.size() >= 2:
		material.set_shader_parameter("tunnel_from", data.tunnel[0])
		material.set_shader_parameter("tunnel_to", data.tunnel[1])
		material.set_shader_parameter("tunnel_half", TerrainData.BORE)
		material.set_shader_parameter("tunnel_crown", TerrainData.CROWN)
		material.set_shader_parameter("tunnel_mouth", TerrainData.MOUTH)


## 每個高程點的法線,畫面上內插後就不會看到一片片三角面。
func _slope_map() -> ImageTexture:
	var bytes := PackedByteArray()
	bytes.resize(data.columns * data.rows * 3)
	var at := 0
	for row in data.rows:
		var up := maxi(row - 1, 0) * data.columns
		var down := mini(row + 1, data.rows - 1) * data.columns
		var here := row * data.columns
		for column in data.columns:
			var normal := Vector3(data.heights[here + maxi(column - 1, 0)] - data.heights[here + mini(column + 1, data.columns - 1)],
					data.cell * 2.0, data.heights[up + column] - data.heights[down + column]).normalized()
			bytes[at] = int(normal.x * 127.0 + 128.0)
			bytes[at + 1] = int(normal.y * 127.0 + 128.0)
			bytes[at + 2] = int(normal.z * 127.0 + 128.0)
			at += 3
	return ImageTexture.create_from_image(Image.create_from_data(data.columns, data.rows, false, Image.FORMAT_RGB8, bytes))


static func _quad(indices: PackedInt32Array, a: int, stride: int) -> void:
	indices.append_array([a, a + 1, a + stride + 1, a, a + stride + 1, a + stride])
