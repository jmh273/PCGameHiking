class_name TrailView
extends Node3D
## 路面、岔路指標牌與場景標記。

const HALF_WIDTH := 0.8
const STEP := 2.5
const SIGN_FONT_SIZE := 48
const SIGN_PIXEL := 0.0048
const ARROWS := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]

var journey: Journey
var terrain: TerrainData


func build(trip: Journey, data: TerrainData) -> void:
	journey = trip
	terrain = data
	_build_path()
	var places := journey.place_distances()
	for place: Dictionary in journey.route.places:
		if place["fork"]:
			_build_sign(place, places[place["id"]])
		else:
			_build_marker(places[place["id"]])


## 沿行程的水平方向(朝終點)。
func direction_at(distance: float) -> Vector3:
	var a: Vector3 = journey.sample(distance - 1.5)["position"]
	var b: Vector3 = journey.sample(distance + 1.5)["position"]
	return (b - a).slide(Vector3.UP).normalized()


func _build_path() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := []
	var count := int(journey.total_length / STEP)
	for i in count + 1:
		var distance := journey.total_length * i / count
		var center: Vector3 = journey.sample(distance)["position"]
		var side := direction_at(distance).cross(Vector3.UP) * HALF_WIDTH
		var left := center - side
		var right := center + side
		# 路面兩側往下接到地形,避免髮夾彎處懸空。
		var row := [_ground(left), left, right, _ground(right)]
		if i > 0:
			for k in 3:
				for corner: Vector3 in [previous[k], row[k], row[k + 1], previous[k], row[k + 1], previous[k + 1]]:
					tool.add_vertex(corner)
		previous = row
	tool.generate_normals()
	_add_mesh(tool.commit(), Color(0.58, 0.50, 0.38), Transform3D.IDENTITY, true)


func _ground(point: Vector3) -> Vector3:
	return Vector3(point.x, minf(point.y, terrain.height_at(point.x, point.z)) - 0.3, point.z)


func _build_marker(distance: float) -> void:
	var stone := CylinderMesh.new()
	stone.top_radius = 0.14
	stone.bottom_radius = 0.2
	stone.height = 1.0
	_add_mesh(stone, Color(0.75, 0.73, 0.68), Transform3D(Basis.IDENTITY, _beside(distance) + Vector3.UP * 0.4))


func _build_sign(place: Dictionary, distance: float) -> void:
	var forward := direction_at(distance)
	var base := _beside(distance)
	var lines := sign_lines(place, forward)
	var font := ThemeDB.get_project_theme().default_font
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, SIGN_FONT_SIZE).x)
	width *= SIGN_PIXEL
	var board := BoxMesh.new()
	board.size = Vector3(width + 0.3, SIGN_FONT_SIZE * 1.5 * SIGN_PIXEL * lines.size() + 0.16, 0.08)
	base += forward.cross(Vector3.UP) * (board.size.x / 2.0 - 0.7)
	var center := base + Vector3.UP * (2.6 - board.size.y / 2.0)
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 4.6, 0.06)
	# 牌子可能伸出路面外,柱子往下多留 2 m 才不會懸空。
	_add_mesh(post, Color(0.32, 0.22, 0.14), Transform3D(Basis.looking_at(forward), base + Vector3.UP * 0.2))
	_add_mesh(board, Color(0.42, 0.29, 0.18), Transform3D(Basis.looking_at(forward), center))
	for facing: Vector3 in [forward, -forward]:
		var label := Label3D.new()
		label.text = "\n".join(sign_lines(place, facing))
		label.font = font
		label.font_size = SIGN_FONT_SIZE
		label.pixel_size = SIGN_PIXEL
		label.double_sided = false
		label.outline_size = 0
		label.modulate = Color(1, 0.97, 0.88)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.offset = Vector2(-width / 2.0 / SIGN_PIXEL, 0)
		# 文字朝向走近的人:人往 facing 走,看到的是牌子朝 -facing 的那一面。
		label.transform = Transform3D(Basis.looking_at(facing), center - facing * 0.06)
		label.add_to_group("sign_labels")
		add_child(label)


## 朝 facing 前進時看到的內容。
func sign_lines(place: Dictionary, facing: Vector3) -> PackedStringArray:
	var here: float = journey.place_distances()[place["id"]]
	var along := direction_at(here)
	var ends := journey.route.places.filter(func(p: Dictionary) -> bool: return p["goal"] or p["exit"])
	var lines := PackedStringArray()
	ends.reverse()
	for target: Dictionary in ends:
		if target["id"] == place["id"]:
			continue
		var way := along if target["km"] > place["km"] else -along
		lines.append("%s %s %.1fK" % [arrow(facing, way), target["name"], absf(target["km"] - place["km"])])
	for branch: Dictionary in journey.route.branches:
		if branch["at"] == place["id"]:
			var way := Vector3(branch["direction"][0], 0, branch["direction"][1])
			lines.append("%s %s%s" % [arrow(facing, way), branch["name"], "" if branch["open"] else "(未開放)"])
	return lines


static func arrow(facing: Vector3, way: Vector3) -> String:
	var angle := -facing.signed_angle_to(way, Vector3.UP)
	return ARROWS[posmod(roundi(angle / (PI / 4.0)), 8)]


func _beside(distance: float) -> Vector3:
	var center: Vector3 = journey.sample(distance)["position"]
	return center + direction_at(distance).cross(Vector3.UP) * 1.9


func _add_mesh(mesh: Mesh, color: Color, at: Transform3D, two_sided := false) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	if two_sided:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.transform = at
	add_child(instance)
