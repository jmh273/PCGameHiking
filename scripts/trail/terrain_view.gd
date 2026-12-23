class_name TerrainView
extends Node3D
## 把 TerrainData 變成分塊網格。頂點與 TerrainData.height_at 使用相同的三角形。

const CHUNK := 48

var data: TerrainData
var _material := ShaderMaterial.new()


func build(terrain: TerrainData) -> void:
	data = terrain
	_material.shader = preload("res://scripts/trail/terrain.gdshader")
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
	for key: Vector2i in fine:
		var first := vertices.size()
		var start: int = data.fine_cells[key]
		for z in stride:
			for x in stride:
				vertices.append(Vector3(key.x * data.cell + x * step, data.fine_heights[start + z * stride + x],
						key.y * data.cell + z * step))
		for z in data.subdivisions:
			for x in data.subdivisions:
				_quad(indices, first + z * stride + x, stride)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)


static func _quad(indices: PackedInt32Array, a: int, stride: int) -> void:
	indices.append_array([a, a + 1, a + stride + 1, a, a + stride + 1, a + stride])
