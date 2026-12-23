class_name Scenery
extends Node3D
## 沿線的樹、草、灌木與石頭。位置由固定種子決定,只影響畫面。
## 遠樹載入時一次種好;近處的樹、草與石頭隨角色移動逐塊產生與回收。

const NATURE := "res://assets/nature/"
const FAR_CHUNK := 160.0
const TREE_CHUNK := 40.0
const PLANT_CHUNK := 12.0
const FRAME_BUDGET := 3
const FOREST_REACH := 620.0
## 近樹與遠樹的切換距離。
const SWAP := 75.0
const PLANT_REACH := {true: 46.0, false: 26.0}
const PLANT_DENSITY := {true: 5.0, false: 1.6}

var terrain: TerrainData
## 角色位置,由步道場景更新。
var focus := Vector3.ZERO

var _high := true
var _noise := FastNoiseLite.new()
var _near_path := {}      ## 4 m 格 → 步道取樣點
var _path_field := {}     ## 20 m 格 → 離步道約幾格
var _clear: Array[Vector3] = []
var _trees := {}          ## 近樹分塊 → 每棵的 [位置, 縮放, 角度, 樹種]
var _live_trees := {}
var _live_plants := {}
var _tree_meshes: Array[Mesh] = []
var _far_meshes: Array[Mesh] = []
var _plants := {}
var _rocks: Array[Mesh] = []


## clear:標示的位置,周圍不種會擋住文字的植物。
func build(data: TerrainData, points: PackedVector3Array, clear: Array[Vector3]) -> void:
	terrain = data
	_clear = clear
	_high = Quality.is_high()
	_noise.seed = 11
	_noise.frequency = 1.0 / 150.0
	_noise.fractal_octaves = 3
	_prepare_meshes()
	_index_path(points)
	await get_tree().process_frame
	await _plant_forest()


## 每幀最多花 FRAME_BUDGET 補上角色附近的植物。
func _process(_delta: float) -> void:
	grow(FRAME_BUDGET)


## 依 focus 更新近處的樹與草,milliseconds 為這次最多花的時間。
func grow(milliseconds: int) -> void:
	if not terrain:
		return
	var until := Time.get_ticks_msec() + milliseconds
	_refresh(_live_plants, PLANT_CHUNK, PLANT_REACH[_high], _make_plants, until)
	if _high:
		_refresh(_live_trees, TREE_CHUNK, SWAP + TREE_CHUNK, _make_trees, until)


func path_distance(x: float, z: float) -> float:
	var key := Vector2i(floori(x / 4.0), floori(z / 4.0))
	var best := 81.0
	for i in range(-2, 3):
		for k in range(-2, 3):
			for point: Vector2 in _near_path.get(key + Vector2i(i, k), []):
				best = minf(best, point.distance_squared_to(Vector2(x, z)))
	return sqrt(best)


## 0 到 1:這裡像不像森林。與地表著色器各自取樣,只求大致相符。
func woodland(x: float, z: float, height: float) -> float:
	var patch := _noise.get_noise_2d(x, z)
	return smoothstep(-0.25, 0.1, patch) * (1.0 - smoothstep(3330.0, 3540.0, height + patch * 160.0))


func _refresh(live: Dictionary, size: float, reach: float, maker: Callable, until: int) -> void:
	var center := Vector2(focus.x, focus.z) / size
	var span := ceili(reach / size)
	var home := Vector2i(floori(center.x), floori(center.y))
	for key: Vector2i in live.keys():
		if (Vector2(key) + Vector2(0.5, 0.5)).distance_to(center) * size > reach + size * 1.5:
			live[key].queue_free()
			live.erase(key)
	var missing := []
	for i in range(-span, span + 1):
		for k in range(-span, span + 1):
			var key := home + Vector2i(i, k)
			var far := (Vector2(key) + Vector2(0.5, 0.5)).distance_to(center) * size
			if far < reach + size * 0.7 and not live.has(key):
				missing.append([far, key])
	missing.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for entry: Array in missing:
		if Time.get_ticks_msec() >= until:
			return
		var node := Node3D.new()
		add_child(node)
		live[entry[1]] = node
		maker.call(entry[1], node)


func _index_path(points: PackedVector3Array) -> void:
	var edge := []
	for point in points:
		var key := Vector2i(floori(point.x / 4.0), floori(point.z / 4.0))
		if not _near_path.has(key):
			_near_path[key] = []
		_near_path[key].append(Vector2(point.x, point.z))
		var cell := Vector2i(int(point.x / 20.0), int(point.z / 20.0))
		if not _path_field.has(cell):
			_path_field[cell] = 0
			edge.append(cell)
	for ring in range(1, int(FOREST_REACH / 20.0)):
		var next := []
		for cell: Vector2i in edge:
			for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not _path_field.has(cell + way):
					_path_field[cell + way] = ring
					next.append(cell + way)
		edge = next


func _plant_forest() -> void:
	var random := RandomNumberGenerator.new()
	var far := {}
	var limit := terrain.size() - Vector2(25, 25)
	var done := 0
	for cell: Vector2i in _path_field:
		done += 1
		if done % 9000 == 0:
			await get_tree().process_frame
		var corner := Vector2(cell) * 20.0
		if corner.x < 5.0 or corner.y < 5.0 or corner.x > limit.x or corner.y > limit.y:
			continue
		var height := terrain.height_at(corner.x + 10.0, corner.y + 10.0)
		var wood := woodland(corner.x + 10.0, corner.y + 10.0, height)
		if wood < 0.03:
			continue
		random.seed = hash(cell)
		var ring: int = _path_field[cell]
		for i in (9 if ring < 8 else 6):
			if random.randf() > wood:
				continue
			var x := corner.x + random.randf() * 20.0
			var z := corner.y + random.randf() * 20.0
			var y := terrain.height_at(x, z)
			if absf(terrain.height_at(x + 4.0, z) - y) + absf(terrain.height_at(x, z + 4.0) - y) > 7.0:
				continue
			if ring < 2 and path_distance(x, z) < 4.2 or _near_sign(x, z, 9.0):
				continue
			# 越高越矮。
			var size := random.randf_range(0.55, 1.1) * lerpf(1.0, 0.45, smoothstep(3000.0, 3480.0, y))
			var tree := [Vector3(x, y - 0.3, z), size, random.randf() * TAU, random.randi() % 2]
			var close := _high and ring < 9
			var chunk := Vector2i(floori(x / TREE_CHUNK), floori(z / TREE_CHUNK))
			if close:
				_append(_trees, chunk, tree)
			else:
				_append(far, Vector3i(floori(x / FAR_CHUNK), floori(z / FAR_CHUNK), tree[3]), tree)
	for key: Vector3i in far:
		_far_trees(far[key], key.z, 0.0)
	for key: Vector2i in _trees:
		for kind in 2:
			_far_trees(_trees[key].filter(func(t: Array) -> bool: return t[3] == kind), kind, SWAP)


func _append(store: Dictionary, key: Variant, value: Array) -> void:
	if not store.has(key):
		store[key] = []
	store[key].append(value)


func _far_trees(trees: Array, kind: int, begin: float) -> void:
	var node := _multi(_far_meshes[kind], trees.map(func(t: Array) -> Transform3D: return _placed(t)), self)
	if node:
		node.visibility_range_begin = begin
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_trees(key: Vector2i, parent: Node3D) -> void:
	for kind in 2:
		var picked: Array = _trees.get(key, []).filter(func(t: Array) -> bool: return t[3] == kind)
		var node := _multi(_tree_meshes[kind], picked.map(func(t: Array) -> Transform3D: return _placed(t)), parent)
		if node:
			node.visibility_range_end = SWAP


static func _placed(tree: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, tree[2]).scaled(Vector3.ONE * tree[1]), tree[0])


func _make_plants(key: Vector2i, parent: Node3D) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash(key) + 5
	var found := {}
	for i in int(PLANT_CHUNK * PLANT_CHUNK * PLANT_DENSITY[_high]):
		var x := (key.x + random.randf()) * PLANT_CHUNK
		var z := (key.y + random.randf()) * PLANT_CHUNK
		var roll := random.randf()
		var turn := random.randf() * TAU
		var big := random.randf()
		var away := path_distance(x, z)
		if away < 0.95:
			continue
		var y := terrain.height_at(x, z)
		var slope := absf(terrain.height_at(x + 1.0, z) - y) + absf(terrain.height_at(x, z + 1.0) - y)
		var wood := woodland(x, z, y)
		var bare := smoothstep(3450.0, 3750.0, y)
		var kind := ""
		var size := 1.0
		if roll < 0.006 + bare * 0.05 + minf(slope, 2.0) * 0.01:
			kind = "rock_%d" % (random.randi() % _rocks.size())
			size = lerpf(0.08, 0.55, big * big * big) * (1.0 if away > 2.4 else 0.4)
		elif slope > 1.7:
			continue
		elif roll < 0.022 + bare * 0.045:
			if away > 2.0 and y < 3830.0 and not _near_sign(x, z, 3.5):
				kind = "shrub"
				size = lerpf(0.5, 1.0, big)
		elif roll < 0.022 + wood * 0.035:
			kind = "fern"
			size = lerpf(0.6, 1.1, big)
		elif roll > lerpf(0.10, 0.985, maxf(bare, wood * 0.5)):
			kind = "grass_1" if roll * 97.0 - floorf(roll * 97.0) < 0.25 + bare else "grass_0"
			size = lerpf(0.55, 1.35, big * big) * (1.0 if away > 1.8 else 0.55)
		if kind:
			var basis := Basis(Vector3.UP, turn)
			if kind.begins_with("rock"):
				basis = basis * Basis(Vector3.RIGHT, big * 0.5)
			_append(found, kind, [Transform3D(basis.scaled(Vector3.ONE * size), Vector3(x, y - 0.04 * size, z))])
	for kind: String in found:
		var mesh: Mesh = _rocks[int(kind[-1])] if kind.begins_with("rock") else _plants[kind]
		var node := _multi(mesh, found[kind].map(func(e: Array) -> Transform3D: return e[0]), parent)
		if kind.begins_with("grass") or not _high:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _near_sign(x: float, z: float, reach: float) -> bool:
	for spot in _clear:
		if Vector2(spot.x - x, spot.z - z).length_squared() < reach * reach:
			return true
	return false


func _multi(mesh: Mesh, places: Array, parent: Node3D) -> MultiMeshInstance3D:
	if places.is_empty():
		return null
	var origin: Vector3 = places[0].origin
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, Transform3D(places[i].basis, places[i].origin - origin))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.position = origin
	parent.add_child(node)
	return node


func _prepare_meshes() -> void:
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = load(NATURE + "bark.png")
	bark.albedo_color = Color(0.8, 0.78, 0.75)
	bark.roughness = 1.0
	var needles := _foliage("branches.png", Color(0.80, 0.90, 0.80), 0.5)
	for kind in 2:
		_tree_meshes.append(_tree(kind, bark, needles))
		_far_meshes.append(_cards(_foliage("tree_%d.png" % kind, Color(0.68, 0.80, 0.66), 0.4), [19.2, 14.1][kind] / 2.0, [19.2, 14.1][kind], 2, 0.4))
	_plants["grass_0"] = _cards(_foliage("grass_0.png", Color(0.95, 1.0, 0.80), 0.35), 0.8, 0.4, 4, 1.0, 0.24)
	_plants["grass_1"] = _cards(_foliage("grass_1.png", Color(0.72, 0.68, 0.50), 0.4), 0.8, 0.4, 4, 1.0, 0.24)
	_plants["fern"] = _cards(_foliage("fern.png", Color(0.75, 0.85, 0.75), 0.4), 1.2, 0.6, 4, 0.5, 0.2)
	for id in ["grass_0", "grass_1", "fern"]:
		_plants[id].surface_get_material(0).set_shader_parameter("fade_above", 1.0)
	_plants["shrub"] = _cards(_foliage("shrub.png", Color(0.66, 0.74, 0.60), 0.5), 3.0, 1.5, 4, 0.4, 0.16)
	for file in ["rock_moss_set_01", "rock_moss_set_02"]:
		var stone := StandardMaterial3D.new()
		stone.albedo_texture = load(NATURE + file + ".png")
		stone.albedo_color = Color(0.50, 0.58, 0.72)
		stone.roughness = 1.0
		var scene: Node = load(NATURE + file + ".glb").instantiate()
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D"):
			var mesh: Mesh = node.mesh.duplicate()
			mesh.surface_set_material(0, stone)
			_rocks.append(mesh)
		scene.free()


func _foliage(file: String, tint: Color, cut: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/trail/foliage.gdshader")
	material.set_shader_parameter("picture", load(NATURE + file))
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("cut", cut)
	return material


## 幾片直立貼片交叉。法線朝上並略向外,受光才會和地面一致。
## spread 讓貼片錯開中心並外傾,從上方看才是一叢而不是星形。
static func _cards(material: Material, width: float, height: float, count: int, sway: float, spread := 0.0) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var side := Vector3(width / 2.0, 0, 0).rotated(Vector3.UP, PI * i / count)
		var push := Vector3(0, 0, spread * width).rotated(Vector3.UP, PI * i / count) * (1.0 if i % 2 else -1.0)
		for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 0), Vector2(-1, 0)]:
			tool.set_color(Color(lerpf(0.55, 1.05, corner.y), 0, 0, corner.y * sway))
			tool.set_uv(Vector2(corner.x * 0.5 + 0.5, 1.0 - corner.y))
			tool.set_normal((Vector3.UP + side.normalized() * corner.x * 0.5).normalized())
			tool.add_vertex(side * corner.x + Vector3.UP * height * corner.y + push * (0.6 + corner.y))
	tool.set_material(material)
	return tool.commit()


## 樹幹加上一圈圈枝條貼片,輪廓比照遠景的整棵樹。
static func _tree(kind: int, bark: Material, needles: Material) -> Mesh:
	var random := RandomNumberGenerator.new()
	random.seed = 40 + kind
	var height: float = [19.0, 14.0][kind]
	var trunk := SurfaceTool.new()
	trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 8
	for ring in 6:
		for side in SIDES:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var t := (ring + corner.y) / 6.0
				var angle := TAU * (side + corner.x) / SIDES
				var out := Vector3(cos(angle), 0, sin(angle))
				trunk.set_normal(out)
				trunk.set_uv(Vector2((side + corner.x) / float(SIDES) * 2.0, -t * height / 1.6))
				trunk.add_vertex(out * height * 0.0125 * (pow(1.0 - t, 0.8) + 0.5 * exp(-t * 30.0)) + Vector3.UP * t * height)
	trunk.set_material(bark)
	var mesh := trunk.commit()
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 210
	for i in count:
		var t := lerpf(0.30, 0.985, pow(i / float(count), 0.85))
		var reach := height * 0.165 * pow(1.0 - (t - 0.30) / 0.72, 0.75) * smoothstep(0.24, 0.42, t) * random.randf_range(0.75, 1.15) + 0.35
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * 2.39996 + random.randf_range(-0.3, 0.3))
		var side := out.cross(Vector3.UP).rotated(out, random.randf_range(-0.6, 0.6))
		var root := Vector3.UP * t * height
		var middle := root + out * reach * 0.55 + Vector3.UP * reach * lerpf(-0.10, 0.18, t)
		var tip := root + out * reach + Vector3.UP * reach * lerpf(-0.42, 0.12, t)
		var cell := Vector2(random.randi() % 2, random.randi() % 2) * 0.5
		var rows := [[root, 0.0, 0.42], [middle, 0.55, 0.75], [tip, 1.0, 1.1]]
		for k in 2:
			for pick: Vector2i in [Vector2i(k, 0), Vector2i(k + 1, 0), Vector2i(k + 1, 1), Vector2i(k, 0), Vector2i(k + 1, 1), Vector2i(k, 1)]:
				var row: Array = rows[pick.x]
				leaves.set_color(Color(row[2], 0, 0, row[1] * 0.7))
				leaves.set_uv(cell + Vector2(clampf(row[1], 0.01, 0.99), clampf(pick.y, 0.01, 0.99)) * 0.5)
				leaves.set_normal((out * (0.3 + row[1]) + Vector3.UP * 0.9).normalized())
				leaves.add_vertex(row[0] + side * reach * 0.36 * (pick.y * 2.0 - 1.0))
	leaves.set_material(needles)
	return leaves.commit(mesh)
