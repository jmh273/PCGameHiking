class_name NanhengWorks
extends RefCounted
## 南橫三星的招牌景物:大關山隧道、便橋與明隧道、木棧階梯、護網、山屋、巨木、登山口與埡口。
## 造型依公開照片與實走照片簡化,位置來自路線資料。建物座標的 -Z 朝步道。

const ROPE_POST := 1.0
## 隧道的半寬、牆高與拱頂高(公尺);地形著色器與鏡頭用同一組數字(TerrainData)。
const HALF := 3.0
const WALL := 3.1

var works: TrailWorks
var terrain: TerrainData
## 供測試核對:木階、護網與隧道環的位置。
var planks := PackedVector3Array()
var net_spots := PackedVector3Array()
var cloud: MeshInstance3D

var _random := RandomNumberGenerator.new()


func _init(parent: TrailWorks) -> void:
	works = parent
	terrain = parent.terrain
	_random.seed = 20
	var paint := works._materials
	paint["teal"] = TrailWorks._plain(Color(0.03, 0.26, 0.20), 0.7)
	paint["map"] = TrailWorks._plain(Color(0.62, 0.68, 0.60), 0.8)
	paint["concrete"] = TrailWorks._plain(Color(0.30, 0.31, 0.30), 0.95)
	paint["bore"] = TrailWorks._plain(Color(0.19, 0.18, 0.16), 0.95)
	paint["bore"].cull_mode = BaseMaterial3D.CULL_DISABLED
	paint["bore"].shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # 洞裡照不到太陽,兩側牆一樣亮
	paint["bore_walk"] = TrailWorks._plain(Color(0.28, 0.28, 0.27), 0.95)
	paint["bore_walk"].shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint["lamp"] = TrailWorks._plain(Color(1.0, 0.86, 0.6), 0.5)
	paint["lamp"].emission_enabled = true
	paint["lamp"].emission = Color(1.0, 0.78, 0.45)
	paint["lamp"].emission_energy_multiplier = 2.5
	paint["brown_tile"] = TrailWorks._plain(Color(0.27, 0.155, 0.085), 0.8)
	paint["tile_line"] = TrailWorks._plain(Color(0.17, 0.10, 0.06), 0.9)
	paint["nh_asphalt"] = TrailWorks._plain(Color(0.085, 0.087, 0.09), 0.9)
	paint["gravel"] = TrailWorks.stone_material(Color(0.50, 0.61, 0.74), 0.9)
	paint["fresh"] = TrailWorks.stone_material(TrailWorks.FRESH_SLATE * 1.25, 0.35)
	paint["trunk"] = works._wood(Color(0.62, 0.60, 0.56), 0.45)
	paint["trunk"].cull_mode = BaseMaterial3D.CULL_DISABLED
	paint["red_bark"] = works._wood(Color(0.62, 0.20, 0.12), 0.5)
	paint["red_rot"] = works._wood(Color(0.60, 0.13, 0.075), 0.7)
	for name: String in ["red_bark", "red_rot"]:
		paint[name].cull_mode = BaseMaterial3D.CULL_DISABLED
	paint["nh_roof"] = TrailWorks._plain(Color(0.47, 0.095, 0.06), 0.6)
	paint["hut_post"] = TrailWorks._plain(Color(0.50, 0.15, 0.05), 0.75)
	paint["barrel"] = TrailWorks._plain(Color(0.02, 0.13, 0.50), 0.4)
	paint["black"] = TrailWorks._plain(Color(0.03, 0.03, 0.032), 0.6)
	paint["blue_sign"] = TrailWorks._plain(Color(0.03, 0.09, 0.42), 0.6)
	paint["cone"] = TrailWorks._plain(Color(0.80, 0.16, 0.03), 0.7)
	paint["bottle"] = TrailWorks._plain(Color(0.03, 0.10, 0.05), 0.15)
	paint["needles"] = null


func feature(data: Dictionary, trail: Journey, from: float, to: float) -> void:
	match data["kind"]:
		"tunnel": _tunnel(trail, from, to)
		"steel_bridge": _steel_bridge(trail, from, to)
		"rock_shed": _rock_shed(trail, from, to)
		"plank_steps": _plank_steps(trail, from, to, data.get("rope", []))
		"net_nanheng": _net(trail, from, to, data["side"])
		"cloud_sea": _cloud_sea(data)


## 長在原地、底下沒有整平的景物:以細地形的高度為準。
const NATURAL := ["giant_hemlock", "fallen_giant", "u_tree", "octopus_tree", "red_snag", "log_stools", "slate_crag"]

## 往走上來的人轉過去的程度:0 為正對步道,走近時才看得到正面。
const TURNED := {"u_tree": 1.0, "jinjing_board": 0.6, "taguan_wall": 0.4, "daguan_post": 0.6, "red_snag": 0.5, "control_booth": 0.8, "ling_stone": 1.4}


func _turn_to_walkers(node: Node3D, amount: float) -> void:
	if amount == 0.0:
		return
	var best := INF
	var way := Vector3.ZERO
	for trail: Journey in works._view.trails.values():
		var at := 0.0
		while at < trail.total_length:
			var gap: float = (trail.sample(at)["position"] as Vector3).distance_to(node.position)
			if gap < best:
				best = gap
				way = TrailView.direction(trail, at)
			at += maxf(gap * 0.5, 1.0)
	node.basis = Basis.looking_at((-node.basis.z - way * amount).normalized())


func building(kind: String, node: Node3D) -> void:
	if kind in NATURAL:
		node.position.y = terrain.height_at(node.position.x, node.position.z)
	_turn_to_walkers(node, TURNED.get(kind, 0.0))
	match kind:
		"jinjing_board": _jinjing_board(node)
		"giant_hemlock": _giant_hemlock(node)
		"fallen_giant": _fallen_giant(node)
		"u_tree": _u_tree(node)
		"kuha_hut": _kuha_hut(node)
		"taguan_wall": _taguan_wall(node)
		"octopus_tree": _octopus_tree(node)
		"red_snag": _red_snag(node)
		"daguan_post": _daguan_post(node)
		"log_stools": _log_stools(node)
		"control_booth": _control_booth(node)
		"yakou_lot": _yakou_lot(node)
		"slate_crag": _slate_crag(node)
		"ling_stone": _ling_stone(node)


# ---- 公路 ----

## 大關山隧道:平直的管體,兩端是方形門樓。山體的洞口由地形著色器裁掉。
func _tunnel(trail: Journey, from: float, to: float) -> void:
	var a: Vector3 = trail.sample(from)["position"]
	var b: Vector3 = trail.sample(to)["position"]
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var ring: Array[Vector2] = [Vector2(-HALF, -0.3), Vector2(-HALF, WALL)]
	for i in range(1, 8):
		var turn := PI * i / 8.0
		ring.append(Vector2(-cos(turn) * HALF, WALL + sin(turn) * (TerrainData.CROWN - 0.15 - WALL)))
	ring.append_array([Vector2(HALF, WALL), Vector2(HALF, -0.3)])
	var length := a.distance_to(b)
	var count := ceili(length / 60.0)
	for piece in count:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		var near := a + way * length * piece / count
		var far := a + way * length * (piece + 1) / count
		for i in ring.size() - 1:
			var corners := [near + side * ring[i].x + Vector3.UP * ring[i].y, near + side * ring[i + 1].x + Vector3.UP * ring[i + 1].y,
					far + side * ring[i + 1].x + Vector3.UP * ring[i + 1].y, far + side * ring[i].x + Vector3.UP * ring[i].y]
			for k: int in [0, 1, 2, 0, 2, 3]:
				tool.add_vertex(corners[k])
		for end: Array in [[near, piece == 0], [far, piece == count - 1]]:   # 拱頂和方形洞口之間的角落
			if end[1]:
				for i in range(1, ring.size() - 2):
					var top := TerrainData.CROWN + 0.1
					var fill := [ring[i], ring[i + 1], Vector2(ring[i + 1].x * 1.06, top), Vector2(ring[i].x * 1.06, top)]
					for k: int in [0, 1, 2, 0, 2, 3]:
						tool.add_vertex(end[0] + side * fill[k].x + Vector3.UP * fill[k].y)
		tool.generate_normals()
		var tube := MeshInstance3D.new()
		tube.mesh = tool.commit()
		tube.material_override = works._materials["bore"]
		tube.visibility_range_end = 900.0
		tube.add_to_group("tunnel_tube")
		works.add_child(tube)
		for edge: float in [-1.0, 1.0]:   # 路旁的水泥步道
			works._mesh(works, TrailWorks._beam_box(Vector3(1.0, 0.5, near.distance_to(far))), Transform3D(Basis.looking_at(way), (near + far) / 2.0 + side * edge * (HALF - 0.45) - Vector3.UP * 0.1), "bore_walk", 900.0)
			works._mesh(works, TrailWorks._beam_box(Vector3(0.06, 1.0, near.distance_to(far))), Transform3D(Basis.looking_at(way), (near + far) / 2.0 + side * edge * (HALF - 0.04) + Vector3.UP * 0.75), "bore_walk", 900.0)
	for i in int(length / 15.0):
		var lamp := TrailWorks._beam_box(Vector3(0.18, 0.12, 1.3))
		var at := a + way * (7.5 + i * 15.0) + Vector3.UP * (WALL + 0.55) + side * (HALF - 0.55) * (1.0 if i % 2 else -1.0)
		works._mesh(works, lamp, Transform3D(Basis.looking_at(way), at), "lamp", 200.0)
	_portal(a, -way, 7.2, "concrete")
	_portal(b, way, 9.4, "brown_tile")


## 隧道的門樓。out 為走出隧道的方向。
func _portal(at: Vector3, out: Vector3, height: float, skin: String) -> void:
	var node := Node3D.new()
	node.add_to_group("portals")
	works.add_child(node)
	node.transform = Transform3D(Basis.looking_at(out), at + out * 0.2)
	var crown := TerrainData.CROWN - 0.2
	for side: float in [-1.0, 1.0]:
		works._box(node, Vector3(1.6, height + 2.0, 1.5), Vector3(side * (HALF + 0.75), height / 2.0 - 1.0, 0), skin)
		# 門樓兩側的砌石擋土牆,往外漸低
		for i in 3:
			works._box(node, Vector3(2.6, 6.0 - i * 1.3, 0.9), Vector3(side * (HALF + 2.8 + i * 2.5), 1.0 - i * 0.65, 0.5 + i * 0.5), "masonry")
	works._box(node, Vector3(HALF * 2.0 + 0.1, height - crown, 1.5), Vector3(0, (height + crown) / 2.0, 0), skin)
	if skin == "brown_tile":   # 一條條的面磚
		for i in int(height / 0.42):
			var y := 0.3 + i * 0.42
			for side: float in ([-1.0, 1.0] if y < crown else [0.0]):
				works._box(node, Vector3(1.62 if side else HALF * 2.0 + 3.12, 0.03, 0.02), Vector3(side * (HALF + 0.75), y, -0.76), "tile_line")
	works._box(node, Vector3(HALF * 2.0 + 3.4, 0.25, 1.8), Vector3(0, height, 0), "concrete")
	works._plate(node, "大 關 山 隧 道", Vector3(0, crown + (height - crown) * 0.42, -0.8), 128, Color(0.72, 0.62, 0.42))
	works._box(node, Vector3(2.2, 0.36, 0.06), Vector3(0, crown + 0.35, -0.8), "black")
	works._plate(node, "限高 4.2 公尺", Vector3(0, crown + 0.35, -0.85), 40, Color(0.9, 0.75, 0.2))


## 進涇橋:原橋被沖毀後的鋼製便橋,兩側是一格格交叉的桁架。
func _steel_bridge(trail: Journey, from: float, to: float) -> void:
	var a: Vector3 = trail.sample(from)["position"]
	var b: Vector3 = trail.sample(to)["position"]
	var length := a.distance_to(b)
	var way := (b - a).normalized()
	var deck := Node3D.new()
	deck.add_to_group("steel_bridges")
	works.add_child(deck)
	deck.transform = Transform3D(Basis.looking_at(way), a)
	works._box(deck, Vector3(5.0, 0.22, length + 2.4), Vector3(0, -0.115, -length / 2.0), "nh_asphalt")
	for i in ceili(length / 3.0):
		works._box(deck, Vector3(5.8, 0.35, 0.25), Vector3(0, -0.4, -(i + 0.5) * 3.0), "steel")
	var right := deck.basis.x
	var cells := roundi(length / 3.0)
	for side: float in [-2.75, 2.75]:
		var foot := a + right * side
		for h: float in [0.0, 0.85, 1.7]:
			works._beam(foot + Vector3.UP * h - way, foot + Vector3.UP * h + way * (length + 1.0), 0.06, "pale")
		for i in cells + 1:
			var post := foot + way * length * i / cells
			works._beam(post - Vector3.UP * 0.3, post + Vector3.UP * 1.7, 0.05, "pale")
			if i < cells:
				var next := foot + way * length * (i + 1) / cells
				works._beam(post, next + Vector3.UP * 1.7, 0.035, "pale")
				works._beam(post + Vector3.UP * 1.7, next, 0.035, "pale")
	var sign_at := TrailView.beside(trail, from - 3.0, -2.9)
	var board := Node3D.new()
	works.add_child(board)
	board.transform = Transform3D(Basis.looking_at(-way), sign_at)
	works._box(board, Vector3(0.3, 1.5, 0.3), Vector3(0, 0.3, 0), "concrete")
	works._plate(board, "進\n涇\n橋", Vector3(0, 0.62, -0.17), 40, Color(0.55, 0.06, 0.04))


## 明隧道:靠山側是牆,臨谷側一排柱子,上面是往外斜的厚頂板。
func _rock_shed(trail: Journey, from: float, to: float) -> void:
	var inner := works.uphill(trail, (from + to) / 2.0)
	var node := Node3D.new()
	node.add_to_group("rock_sheds")
	works.add_child(node)
	var count := 5
	for i in count + 1:
		var at := lerpf(from, to, i / float(count))
		var foot := TrailView.beside(trail, at, -inner * 2.75)
		works._mesh(node, TrailWorks._beam_box(Vector3(0.55, 6.0, 0.55)), Transform3D(Basis.looking_at(TrailView.direction(trail, at)), foot + Vector3.UP * 1.5), "concrete")
		if i == count:
			break
		var middle := lerpf(from, to, (i + 0.5) / count)
		var way := TrailView.direction(trail, middle)
		var step := (to - from) / count
		var center: Vector3 = trail.sample(middle)["position"]
		var facing := Basis.looking_at(way)
		var out := way.cross(Vector3.UP) * inner
		works._mesh(node, TrailWorks._beam_box(Vector3(0.5, 6.5, step + 0.4)), Transform3D(facing, center + out * 3.0 + Vector3.UP * 1.8), "concrete")
		works._mesh(node, TrailWorks._beam_box(Vector3(7.4, 0.55, step + 0.5)), Transform3D(facing * Basis(Vector3.BACK, inner * 0.10), center + out * 0.3 + Vector3.UP * 4.75), "concrete")
		works._mesh(node, TrailWorks._beam_box(Vector3(0.4, 0.8, step + 0.4)), Transform3D(facing, center - out * 2.75 + Vector3.UP * 0.2), "concrete")


## 隧道西口的管制哨:白色浪板小屋,貼著藍底白字的牌子。
func _control_booth(node: Node3D) -> void:
	works._box(node, Vector3(2.6, 3.4, 2.0), Vector3(0, 0.9, 0), "white")
	for i in 14:
		works._box(node, Vector3(0.03, 3.3, 0.02), Vector3(-1.25 + i * 0.192, 0.9, -1.01), "pale")
	works._box(node, Vector3(3.2, 0.14, 2.7), Vector3(0, 2.66, -0.1), "pale")
	for x: float in [-0.65, 0.65]:
		works._box(node, Vector3(1.1, 0.95, 0.04), Vector3(x, 1.65, -1.02), "white")
		works._box(node, Vector3(0.98, 0.83, 0.05), Vector3(x, 1.65, -1.03), "glass")
	works._box(node, Vector3(2.2, 0.42, 0.04), Vector3(0, 0.85, -1.04), "blue_sign")
	works._plate(node, "大關山隧道管制哨", Vector3(0, 0.85, -1.07), 40, Color(0.95, 0.95, 0.95))
	for i in 3:
		works._box(node, Vector3(0.12, 0.12, 0.04), Vector3(1.22, 0.7 + i * 0.3, -1.03), "signal")
	_cone(node, Vector3(-1.7, 0, -1.2))
	_cone(node, Vector3(1.8, 0, -1.4))


func _cone(node: Node3D, at: Vector3) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.15
	cone.height = 0.7
	cone.radial_segments = 10
	works._mesh(node, cone, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.37), "cone", 160.0)
	works._mesh(node, TrailWorks._beam_box(Vector3(0.36, 0.05, 0.36)), Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.03), "cone", 160.0)
	var band := CylinderMesh.new()
	band.top_radius = 0.078
	band.bottom_radius = 0.105
	band.height = 0.16
	band.radial_segments = 10
	works._mesh(node, band, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.42), "white", 160.0)


## 埡口停車場:隧道東口外的碎石空地,停著登山客的車,外側是護欄與大石。node 的 -Z 朝隧道口,+X 為靠山側。
func _yakou_lot(node: Node3D) -> void:
	works._mesh(node, TrailWorks._beam_box(Vector3(30.0, 0.5, 24.0)), Transform3D(Basis.IDENTITY, Vector3(0, -0.24, 0)), "gravel")
	works._box(node, Vector3(6.0, 0.5, 24.0), Vector3(6.0, -0.225, 0), "nh_asphalt")
	for x: float in [3.2, 8.8]:
		works._mesh(node, TrailWorks._beam_box(Vector3(0.14, 0.02, 24.0)), Transform3D(Basis.IDENTITY, Vector3(x, 0.03, 0)), "white", 300.0)
	var paints := ["black", "crimson", "sheet", "white"]
	for i in 4:   # 靠山側停著一排車
		_car(node, Transform3D(Basis(Vector3.UP, 0.06 * (i % 2)), Vector3(11.0, 0.0, -5.6 + i * 5.0)), paints[i], i != 1)
	# 臨谷側:水泥樁上兩道鋼管的護欄
	for i in 9:
		works._box(node, Vector3(0.25, 0.95, 0.25), Vector3(-13.6, 0.4, -11.0 + i * 2.75), "concrete")
	for h: float in [0.45, 0.8]:
		works._mesh(node, TrailWorks._beam_box(Vector3(0.09, 0.12, 22.5)), Transform3D(Basis.IDENTITY, Vector3(-13.6, h, 0)), "sheet", 500.0)
	for spot: Vector3 in [Vector3(-11.6, 0.25, -6.5), Vector3(-11.2, 0.3, -2.8), Vector3(-11.8, 0.2, 3.6)]:
		var rock := TrailWorks.shard(int(spot.z * 10.0) + 90, 0.9, 0.5, 2.2)
		works._mesh(node, rock, Transform3D(Basis(Vector3.UP, spot.z), spot), "sandstone")
	for i in 5:
		_cone(node, Vector3(2.6, 0.0, -8.0 + i * 3.6))
	for x: float in [-9.6, -7.4]:
		works._box(node, Vector3(0.1, 2.3, 0.1), Vector3(x, 1.1, 10.5), "teal")
	works._box(node, Vector3(2.4, 0.75, 0.08), Vector3(-8.5, 2.0, 10.44), "blue_sign")
	works._plate(node, "埡口\n海拔2722公尺", Vector3(-8.5, 2.0, 10.38), 40, Color(0.95, 0.95, 0.95))
	_yakou_stone(node, Transform3D(Basis(Vector3.UP, -0.35), Vector3(-5.2, 0.0, -9.6)))


## 大家排隊合照的灰石,刻著埡口與 2722m,正面朝公路。
func _yakou_stone(node: Node3D, at: Transform3D) -> void:
	var outline := [Vector2(0.56, 0.0), Vector2(0.6, 0.34), Vector2(0.5, 0.78), Vector2(0.27, 1.14), Vector2(-0.12, 1.32), Vector2(-0.38, 1.02), Vector2(-0.52, 0.55), Vector2(-0.55, 0.0)]
	works._mesh(node, TrailView.standing_stone(outline, 0.16, 0.6), at, "slate", 200.0)
	for line: Array in [["埡", 74, 0.98, 0.0], ["口", 60, 0.63, 0.0], ["2722m", 40, 0.32, 0.03]]:
		var words := works._view._label(line[0], line[1], 0.0046)
		words.modulate = Color(0.96, 0.96, 0.96)
		words.outline_size = 0
		words.transform = at * Transform3D(Basis(Vector3.UP, PI), Vector3(line[3], line[2], -0.175))
		words.add_to_group("boards")
		node.add_child(words)


## 廂型車或休旅車,車頭朝 -Z。
func _car(node: Node3D, at: Transform3D, paint: String, van: bool) -> void:
	var long := 4.6 if van else 4.1
	var tall := 1.15 if van else 0.75
	works._mesh(node, TrailWorks._beam_box(Vector3(1.75, 0.72, long)), at * Transform3D(Basis.IDENTITY, Vector3(0, 0.72, 0)), paint)
	works._mesh(node, TrailWorks._beam_box(Vector3(1.62, tall, long * 0.74)), at * Transform3D(Basis.IDENTITY, Vector3(0, 1.06 + tall / 2.0, long * 0.11)), paint)
	works._mesh(node, TrailWorks._beam_box(Vector3(1.66, tall * 0.55, long * 0.68)), at * Transform3D(Basis.IDENTITY, Vector3(0, 1.12 + tall * 0.42, long * 0.11)), "glass")
	works._mesh(node, TrailWorks._beam_box(Vector3(1.46, tall * 0.78, 0.06)), at * Transform3D(Basis(Vector3.RIGHT, 0.42), Vector3(0, 1.10 + tall * 0.42, -long * 0.28)), "glass")
	for x: float in [-0.82, 0.82]:
		for z: float in [-long * 0.31, long * 0.31]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.33
			wheel.bottom_radius = 0.33
			wheel.height = 0.22
			wheel.radial_segments = 14
			works._mesh(node, wheel, at * Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(x, 0.33, z)), "black", 260.0)
	for x: float in [-0.62, 0.62]:
		works._mesh(node, TrailWorks._beam_box(Vector3(0.32, 0.16, 0.05)), at * Transform3D(Basis.IDENTITY, Vector3(x, 0.86, -long / 2.0)), "white", 160.0)
		works._mesh(node, TrailWorks._beam_box(Vector3(0.26, 0.22, 0.05)), at * Transform3D(Basis.IDENTITY, Vector3(x, 0.86, long / 2.0)), "signal", 160.0)


## 埡口東側的雲海:一大片翻動的雲面,與山坡相接處漸漸淡掉。只在晴天出現。
func _cloud_sea(data: Dictionary) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * float(data["reach"]) * 2.0
	plane.subdivide_width = 120
	plane.subdivide_depth = 120
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/trail/cloud_sea.gdshader")
	material.set_shader_parameter("noise_map", works._view.material.get_shader_parameter("noise_map"))
	material.set_shader_parameter("center", Vector2(data["at"][0], data["at"][1]))
	material.set_shader_parameter("reach", float(data["reach"]))
	cloud = MeshInstance3D.new()
	cloud.mesh = plane
	cloud.material_override = material
	cloud.position = Vector3(data["at"][0], data["level"], data["at"][1])
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.extra_cull_margin = 200.0
	cloud.add_to_group("cloud_sea")
	works.add_child(cloud)


# ---- 步道 ----

## 庫哈諾辛的木棧階梯:一片片橫木架在兩道枕木上,rope 列出有繩索欄杆的里程 [起, 迄]。
func _plank_steps(trail: Journey, from: float, to: float, rope: Array) -> void:
	var places := []
	var at := from
	while at < to:
		var here: Vector3 = trail.sample(at)["position"]
		var grade := absf(trail.sample(at + 0.6)["position"].y - trail.sample(at - 0.6)["position"].y) / 1.2
		if works._view.climbing(trail, at) <= 0.0:
			var tilt := Basis.looking_at(TrailView.direction(trail, at)).rotated(Vector3.UP, _random.randf_range(-0.05, 0.05))
			places.append(Transform3D(tilt.scaled_local(Vector3(_random.randf_range(0.92, 1.06), 1.0, _random.randf_range(0.85, 1.15))), here + Vector3.UP * _random.randf_range(0.015, 0.04)))
			planks.append(places[-1].origin)
		at += clampf(0.17 / maxf(grade, 0.01), 0.27, 0.42)
	for piece in ceili(places.size() / 160.0):   # 分批,遠處的不畫
		works._multi(TrailWorks._beam_box(Vector3(1.2, 0.09, 0.2)), places.slice(piece * 160, (piece + 1) * 160), works._materials["wood"], 110.0)
	for side: float in [-0.56, 0.56]:
		var last := Vector3.INF
		at = from
		while at < to:
			var point := TrailView.beside(trail, at, side) - Vector3.UP * 0.05
			if last != Vector3.INF and works._view.climbing(trail, at) <= 0.0:
				works._beam(last, point, 0.055, "log")
			last = point
			at += 3.0
	for part: Array in rope:
		_rope_rail(trail, trail._distance_of_km(part[0]), trail._distance_of_km(part[1]))


## 階梯下坡側的繩索欄杆:一根根圓木樁,上下兩道粗白繩。
func _rope_rail(trail: Journey, from: float, to: float) -> void:
	var side := -works.uphill(trail, (from + to) / 2.0)
	var count := ceili((to - from) / 2.8)
	var last := Vector3.INF
	for i in count + 1:
		var foot := TrailView.beside(trail, lerpf(from, to, i / float(count)), side * 0.86)
		works._beam(foot - Vector3.UP * 0.6, foot + Vector3.UP * ROPE_POST, 0.075, "trunk")
		works._beam(foot + Vector3.UP * ROPE_POST, foot + Vector3.UP * (ROPE_POST + 0.03), 0.085, "sheet")
		if last != Vector3.INF:
			for h: float in [0.86, 0.45]:
				var middle := (last + foot) / 2.0 + Vector3.UP * (h - 0.07)
				works._beam(last + Vector3.UP * h, middle, 0.022, "rope")
				works._beam(middle, foot + Vector3.UP * h, 0.022, "rope")
		last = foot


## 塔關山「注意斷崖」處的護網:粗繩編成的菱形網,掛在崖側。
func _net(trail: Journey, from: float, to: float, side: float) -> void:
	const CELL := 0.42
	const ROWS := 4
	var columns := int((to - from) / CELL)
	var corner := func(i: int, k: int) -> Vector3:
		var at := lerpf(from, to, i / float(columns))
		var sag := 0.12 * sin(i * 0.7) * (k / float(ROWS))
		return TrailView.beside(trail, at, side * (1.02 + sag)) + Vector3.UP * (0.05 + k * 1.55 / ROWS)
	for i in columns:
		for k in ROWS:
			if (i + k) % 2 == 0:
				works._beam(corner.call(i, k), corner.call(i + 1, k + 1), 0.014, "rope")
			else:
				works._beam(corner.call(i, k + 1), corner.call(i + 1, k), 0.014, "rope")
		works._beam(corner.call(i, ROWS), corner.call(i + 1, ROWS), 0.024, "rope")
		net_spots.append(corner.call(i, ROWS))
		if i % 8 == 0:
			var foot: Vector3 = corner.call(i, 0)
			works._beam(foot - Vector3.UP * 1.2, corner.call(i, ROWS) + Vector3.UP * 0.1, 0.04, "steel")
	# 岩面上盤著的粗根
	for i in 7:
		var at := lerpf(from + 2.0, to - 2.0, i / 6.0)
		var a := TrailView.beside(trail, at, -side * 1.5)
		var b := TrailView.beside(trail, at + 1.6, side * 0.45)
		_limb(works, PackedVector3Array([a + Vector3.UP * 0.25, (a + b) / 2.0 + Vector3.UP * 0.12, b - Vector3.UP * 0.05]), [0.14, 0.10, 0.05], "trunk")


# ---- 登山口 ----

## 國家公園的青綠色雙聯地圖牌,正面朝 -Z。
func _map_board(node: Node3D, at: Vector3, title: String) -> void:
	for x: float in [-1.15, 0.25, 1.15]:
		works._box(node, Vector3(0.1, 3.0, 0.1), at + Vector3(x, 1.1, 0), "teal")
	for h: float in [1.0, 2.5]:
		works._box(node, Vector3(2.4, 0.1, 0.09), at + Vector3(0, h, 0), "teal")
	for panel: Array in [[1.3, -0.45], [0.8, 0.7]]:
		works._box(node, Vector3(panel[0], 1.4, 0.05), at + Vector3(panel[1], 1.75, 0), "map")
	# 牌底畫著山的剪影
	var peak := PrismMesh.new()
	peak.size = Vector3(1.2, 0.42, 0.02)
	works._mesh(node, peak, Transform3D(Basis.IDENTITY, at + Vector3(-0.45, 1.27, -0.035)), "copper", 120.0)
	works._box(node, Vector3(1.3, 0.24, 0.02), at + Vector3(-0.45, 2.33, -0.035), "door")
	works._plate(node, title, at + Vector3(-0.45, 2.33, -0.06), 26, Color(0.95, 0.95, 0.9))
	works._plate(node, "入山前請先\n辦理入山入園", at + Vector3(0.7, 1.95, -0.045), 17, Color(0.05, 0.07, 0.06))


## 進涇橋登山口:地圖牌後面是一大片傾斜的光滑岩盤,左側堆著碎石。
func _jinjing_board(node: Node3D) -> void:
	_map_board(node, Vector3(0, 0, -0.6), "庫哈諾辛山登山口")
	for slab: Array in [[Vector3(3.6, 3.2, 6.5), 6.5, 9.5, 11], [Vector3(6.0, 5.4, 9.0), 6.0, 10.0, 12], [Vector3(0.5, 2.4, 6.8), 4.2, 7.0, 13], [Vector3(1.5, 7.6, 11.5), 6.8, 9.0, 14]]:
		var plate := TrailWorks.shard(slab[3], slab[1], 0.55, slab[2])
		var at := works._on_ground(node, slab[0])
		at.y = maxf(at.y, 0.0) * 0.55 + slab[0].y * 0.45
		works._mesh(node, plate, Transform3D(Basis(Vector3.BACK, 0.30) * Basis(Vector3.RIGHT, -0.78), at), "fresh", 600.0)
	var places := []
	for i in 90:   # 牌子左邊的碎石堆
		var spot := Vector3(-2.6 - _random.randf() * 4.2, 0, 0.3 + _random.randf() * 3.8)
		spot = works._on_ground(node, spot)
		spot.y += (1.0 - absf(spot.x + 4.6) / 2.4) * 0.8 * _random.randf()
		var turn := Basis(Vector3.UP, _random.randf() * TAU) * Basis(Vector3.RIGHT, _random.randf_range(-0.5, 0.5))
		places.append(node.transform * Transform3D(turn.scaled_local(Vector3.ONE * _random.randf_range(0.5, 1.7)), spot))
	works._multi(TrailWorks.shard(31, 0.26, 0.09, 0.42), places, works._materials["fresh"], 260.0)


## 塔關山登山口:路旁彎弧的砌石矮牆,牆上立著地圖牌,右手邊是往上的石階。
func _taguan_wall(node: Node3D) -> void:
	for i in 7:
		var t := i / 6.0 * 2.0 - 1.0
		var block := TrailWorks._beam_box(Vector3(1.02, 2.4, 0.7))
		works._mesh(node, block, Transform3D(Basis(Vector3.UP, -t * 0.55), Vector3(t * 2.7, 0.25, 0.1 + t * t * 0.95)), "masonry")
		works._mesh(node, TrailWorks._beam_box(Vector3(1.04, 0.12, 0.8)), Transform3D(Basis(Vector3.UP, -t * 0.55), Vector3(t * 2.7, 1.5, 0.1 + t * t * 0.95)), "granite")
	works._box(node, Vector3(4.6, 1.5, 2.4), Vector3(0, 0.62, 1.7), "moss")
	_map_board(node, Vector3(0.3, 1.45, 1.0), "塔關山登山口")
	# 牆邊的小菱形警示牌
	works._box(node, Vector3(0.07, 1.1, 0.07), Vector3(3.4, 1.4, 1.6), "log")
	works._mesh(node, TrailWorks._beam_box(Vector3(0.34, 0.34, 0.04)), Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3(3.4, 2.0, 1.55)), "signal", 120.0)


# ---- 巨木 ----

## 順著 points 的一段樹幹或樹根,radii 為各點的半徑。
func _limb(parent: Node3D, points: PackedVector3Array, radii: Array, material: String, sides := 10, reach := 400.0) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var smooth := []
	for i in points.size() - 1:   # 中間補點,彎處才圓
		for k in 4:
			var t := k / 4.0
			smooth.append([points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, points.size() - 1)], t), lerpf(radii[i], radii[i + 1], t)])
	smooth.append([points[-1], radii[-1]])
	var across := (points[1] - points[0]).normalized().cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var rings := []
	for i in smooth.size():
		var way: Vector3 = (smooth[mini(i + 1, smooth.size() - 1)][0] - smooth[maxi(i - 1, 0)][0]).normalized()
		across = (across - way * across.dot(way)).normalized()
		var other := way.cross(across)
		var ring := []
		for k in sides:
			var angle := TAU * k / sides
			ring.append(smooth[i][0] + (across * cos(angle) + other * sin(angle)) * smooth[i][1] * (1.0 + 0.10 * sin(k * 2.4 + i * 0.5)))
		rings.append(ring)
	for i in rings.size() - 1:
		for k in sides:
			var n := (k + 1) % sides
			for point: Vector3 in [rings[i][k], rings[i + 1][n], rings[i][n], rings[i][k], rings[i + 1][k], rings[i + 1][n]]:
				tool.add_vertex(point)
	for k in range(1, sides - 1):   # 斷面
		for point: Vector3 in [rings[-1][0], rings[-1][k + 1], rings[-1][k]]:
			tool.add_vertex(point)
	tool.index()
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = works._materials[material]
	node.visibility_range_end = reach
	parent.add_child(node)
	return node


## 一叢叢針葉,spots 為 [位置, 大小]。
func _crown(parent: Node3D, spots: Array) -> void:
	if not works._materials["needles"]:
		var foliage := ShaderMaterial.new()
		foliage.shader = preload("res://scripts/trail/foliage.gdshader")
		foliage.set_shader_parameter("picture", load(TrailWorks.NATURE + "branches.png"))
		foliage.set_shader_parameter("tint", Color(0.80, 0.90, 0.80))
		foliage.set_shader_parameter("cut", 0.5)
		works._materials["needles"] = foliage
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spot: Array in spots:
		for i in 16:
			var reach: float = spot[1] * _random.randf_range(0.7, 1.15)
			var out := Vector3.RIGHT.rotated(Vector3.UP, i * 2.39996 + _random.randf_range(-0.3, 0.3))
			var side := out.cross(Vector3.UP).rotated(out, _random.randf_range(-0.6, 0.6))
			var root: Vector3 = spot[0] + Vector3.UP * _random.randf_range(-0.35, 0.35) * float(spot[1])
			var rows := [[root, 0.0, 0.5], [root + out * reach * 0.55 + Vector3.UP * reach * 0.10, 0.55, 0.8], [root + out * reach + Vector3.UP * reach * 0.02, 1.0, 1.1]]
			var cell := Vector2(_random.randi() % 2, _random.randi() % 2) * 0.5
			for k in 2:
				for pick: Vector2i in [Vector2i(k, 0), Vector2i(k + 1, 0), Vector2i(k + 1, 1), Vector2i(k, 0), Vector2i(k + 1, 1), Vector2i(k, 1)]:
					var row: Array = rows[pick.x]
					leaves.set_color(Color(row[2], 0, 0, row[1] * 0.5))
					leaves.set_uv(cell + Vector2(clampf(row[1], 0.01, 0.99), clampf(pick.y, 0.01, 0.99)) * 0.5)
					leaves.set_normal((out * (0.3 + row[1]) + Vector3.UP * 0.9).normalized())
					leaves.add_vertex(row[0] + side * reach * 0.4 * (pick.y * 2.0 - 1.0))
	works._mesh(parent, leaves.commit(), Transform3D.IDENTITY, "needles", 400.0)


## 往四周伸進土裡的板根。
func _roots(node: Node3D, count: int, thick: float, reach: float, material := "trunk") -> void:
	for i in count:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + _random.randf_range(-0.25, 0.25)) / count)
		var length := reach * _random.randf_range(0.7, 1.2)
		var tip := works._on_ground(node, out * length)
		_limb(node, PackedVector3Array([out * thick * 0.5 + Vector3.UP * thick * 1.5, out * thick * 1.5 + Vector3.UP * thick * 0.45 + Vector3.UP * tip.y * 0.3, tip - Vector3.UP * 0.05]), [thick * 0.55, thick * 0.32, thick * 0.1], material, 7, 160.0)


## 步道旁的鐵杉巨木:樹幹底部粗得像一面牆,樹根抱著一塊大石頭。
func _giant_hemlock(node: Node3D) -> void:
	_limb(node, PackedVector3Array([Vector3(0, -1.6, 0), Vector3(0, 0.6, 0.1), Vector3(-0.1, 3.2, 0.3), Vector3(-0.3, 9.0, 0.7), Vector3(-0.4, 17.0, 0.9), Vector3(-0.3, 27.0, 1.0)]),
			[2.0, 1.65, 1.15, 0.9, 0.62, 0.12], "trunk", 16)
	_roots(node, 8, 1.0, 4.2)
	var rock := works._on_ground(node, Vector3(-0.6, 0, -2.5))
	works._mesh(node, TrailWorks.shard(71, 1.05, 0.62, 1.7), Transform3D(Basis(Vector3.UP, 0.4), rock + Vector3.UP * 0.35), "moss")
	var spots := []
	for i in 13:
		var y := 12.5 + i * 1.15
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * lerpf(3.4, 0.8, i / 12.0)
		_limb(node, PackedVector3Array([Vector3(-0.35, y - 0.5, 0.8), Vector3(-0.35, y, 0.8) + out * 0.6, Vector3(-0.35, y + 0.2, 0.8) + out]), [0.2, 0.13, 0.05], "trunk", 6)
		spots.append([Vector3(-0.35, y + 0.2, 0.8) + out, lerpf(3.0, 1.6, i / 12.0)])
	_crown(node, spots)


## 0.6K 的倒木:一整棵巨木橫在階梯旁,斷口露出紅色的木心。
func _fallen_giant(node: Node3D) -> void:
	var points := PackedVector3Array()
	for x: float in [-9.0, -4.5, 0.0, 4.5, 8.5]:
		points.append(works._on_ground(node, Vector3(x, 0, 0.05 * x)) + Vector3.UP * 0.55)
	for i in range(1, points.size() - 1):   # 樹幹是直的,架在高處
		points[i].y = maxf(points[i].y, lerpf(points[0].y, points[-1].y, i / 4.0))
	_limb(node, points, [0.88, 0.84, 0.78, 0.70, 0.60], "trunk", 14)
	var butt := points[0]
	for i in 9:   # 翻起的樹根
		var turn := TAU * i / 9.0
		var out := Vector3(0, cos(turn), sin(turn))
		_limb(node, PackedVector3Array([butt, butt + out * 0.9 - Vector3.RIGHT * 0.4, butt + out * _random.randf_range(1.4, 2.3) - Vector3.RIGHT * _random.randf_range(0.3, 1.0)]), [0.34, 0.2, 0.05], "red_rot", 6, 160.0)
	var shed := works._on_ground(node, Vector3(3.2, 0, -1.25))
	_limb(node, PackedVector3Array([shed + Vector3(-1.5, 0.12, 0.2), shed + Vector3(0, 0.2, 0), shed + Vector3(1.7, 0.15, 0.1)]), [0.25, 0.3, 0.18], "red_rot", 8, 160.0)
	for i in 10:
		var chip := works._on_ground(node, Vector3(_random.randf_range(-3.0, 5.0), 0, _random.randf_range(-1.5, -0.95)))
		works._mesh(node, TrailWorks._beam_box(Vector3(0.09, 0.05, _random.randf_range(0.3, 0.8))), Transform3D(Basis(Vector3.UP, _random.randf() * TAU), chip + Vector3.UP * 0.04), "red_rot", 70.0)


## 彎成 U 字的樹:倒下後兩端又往上長,底部的樹皮被摸得又紅又亮。
func _u_tree(node: Node3D) -> void:
	var ground := works._on_ground(node, Vector3.ZERO).y
	var shape := PackedVector3Array([Vector3(-2.9, 11.0, 0.9), Vector3(-2.4, 5.0, 0.5), Vector3(-1.75, 2.2, 0.15), Vector3(-0.95, 0.95, 0), Vector3(0.0, 0.62, 0), Vector3(0.95, 0.95, 0.1), Vector3(1.4, 2.4, 0.25), Vector3(1.45, 5.5, 0.5), Vector3(1.2, 12.0, 0.8)])
	for i in shape.size():
		shape[i].y += ground
	_limb(node, shape, [0.10, 0.30, 0.38, 0.43, 0.46, 0.44, 0.36, 0.28, 0.08], "trunk", 12)
	var bend := shape.slice(3, 7)
	_limb(node, bend, [0.44, 0.485, 0.465, 0.375], "red_bark", 12)
	works._mesh(node, TrailWorks.shard(75, 1.2, 0.4, 2.0), Transform3D(Basis.IDENTITY, works._on_ground(node, Vector3(2.2, 0, 0.7)) + Vector3.UP * 0.25), "moss")
	_limb(node, PackedVector3Array([works._on_ground(node, Vector3(1.0, 0, 0.9)) + Vector3.UP * 0.5, works._on_ground(node, Vector3(3.4, 0, 1.2)) + Vector3.UP * 0.45, works._on_ground(node, Vector3(6.0, 0, 1.0)) + Vector3.UP * 0.35]), [0.4, 0.42, 0.36], "moss", 10)
	var spots := []
	for i in 5:
		spots.append([shape[1].lerp(shape[0], 0.35 + i * 0.16), 1.9 - i * 0.2])
		spots.append([shape[7].lerp(shape[8], 0.35 + i * 0.16), 1.9 - i * 0.2])
	_crown(node, spots)


## 塔關山步道的「章魚樹」:一根粗幹在半空分出好幾根往上舉的大枝。
func _octopus_tree(node: Node3D) -> void:
	_limb(node, PackedVector3Array([Vector3(0, -1.2, 0), Vector3(0, 0.6, 0), Vector3(0, 2.8, 0), Vector3(0.1, 5.4, 0)]), [1.7, 1.3, 1.05, 1.0], "trunk", 16)
	_roots(node, 9, 0.8, 3.6)
	var spots := []
	for i in 9:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 9.0 + _random.randf_range(-0.15, 0.15))
		var wide := _random.randf_range(2.0, 3.4)
		var tall := _random.randf_range(11.0, 16.5)
		var limb := PackedVector3Array([Vector3(0, 4.3, 0) + out * 0.4, Vector3(0, 5.8, 0) + out * wide * 0.7, Vector3(0, 8.2, 0) + out * wide, Vector3(0, tall, 0) + out * wide * 1.15])
		_limb(node, limb, [0.5, 0.42, 0.33, 0.07], "trunk" if i % 3 else "granite", 9)
		if i % 3:   # 有幾枝已經枯白,沒有葉子
			spots.append([limb[2].lerp(limb[3], 0.45), 2.2])
			spots.append([limb[3] - Vector3.UP * 0.8, 1.9])
			spots.append([limb[2] + out * 0.8, 1.7])
	_crown(node, spots)


## 0.6K 的紅色枯木:只剩五公尺高的樹樁,木心紅得像燒過,腳下樹根爬滿地。
func _red_snag(node: Node3D) -> void:
	_limb(node, PackedVector3Array([Vector3(0, -0.8, 0), Vector3(0, 0.8, 0), Vector3(-0.1, 2.8, 0), Vector3(-0.2, 4.7, 0.05)]), [1.0, 0.68, 0.55, 0.42], "red_rot", 9)
	for i in 6:   # 裂開的頂端
		var turn := TAU * i / 6.0
		var foot := Vector3(-0.2 + cos(turn) * 0.28, 4.3, sin(turn) * 0.28)
		_limb(node, PackedVector3Array([foot, foot + Vector3(cos(turn) * 0.05, _random.randf_range(0.4, 1.0), sin(turn) * 0.05), foot + Vector3(cos(turn) * 0.1, _random.randf_range(1.0, 1.7), sin(turn) * 0.1)]), [0.16, 0.10, 0.01], "red_rot", 5)
	_limb(node, PackedVector3Array([Vector3(1.0, -0.5, 0.3), Vector3(0.75, 1.5, 0.2), Vector3(0.95, 5.0, 0.3), Vector3(1.3, 11.0, 0.5)]), [0.42, 0.34, 0.26, 0.06], "trunk", 9)
	_crown(node, [[Vector3(1.2, 9.0, 0.45), 2.4], [Vector3(1.3, 10.6, 0.5), 1.8], [Vector3(1.05, 7.2, 0.4), 2.2]])
	_roots(node, 11, 0.62, 3.4)
	works._mesh(node, TrailWorks.shard(77, 0.8, 0.35, 1.5), Transform3D(Basis.IDENTITY, works._on_ground(node, Vector3(-0.5, 0, -2.0)) + Vector3.UP * 0.12), "moss")


## 塔關山 0.9K 的休息處:八個鋸平的圓木椅。
func _log_stools(node: Node3D) -> void:
	for i in 8:
		var turn := TAU * i / 8.0
		var at := works._on_ground(node, Vector3(cos(turn) * 1.7, 0, sin(turn) * 1.3))
		var stool := CylinderMesh.new()
		stool.top_radius = 0.22
		stool.bottom_radius = 0.24
		stool.height = 0.7
		stool.radial_segments = 12
		works._mesh(node, stool, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.12), "log", 160.0)


## 大關山駐在所遺址:黑綠色解說牌,後面留著一段駁坎,地上散著酒瓶。
func _daguan_post(node: Node3D) -> void:
	for x: float in [-0.95, 0.95]:
		works._mesh(node, TrailWorks._beam_box(Vector3(0.13, 1.7, 0.13)), Transform3D(Basis(Vector3.BACK, -x * 0.12), Vector3(x, 0.55, -1.4)), "teal", 160.0)
	works._mesh(node, TrailWorks._beam_box(Vector3(1.9, 0.85, 0.06)), Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, 1.05, -1.4)), "door", 160.0)
	works._mesh(node, TrailWorks._beam_box(Vector3(0.95, 0.75, 0.02)), Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(-0.42, 1.05, -1.45)), "granite", 160.0)
	works._plate(node, "大關山駐在所", Vector3(0.0, 1.62, -1.44), 30, Color(0.95, 0.95, 0.88))
	works._box(node, Vector3(1.9, 0.22, 0.05), Vector3(0, 1.62, -1.40), "door")
	for i in 26:   # 駁坎
		var x := -6.5 + i * 0.5
		var tall := 0.95 * (1.0 - smoothstep(4.0, 7.0, absf(x))) + _random.randf_range(0.1, 0.35)
		var at := works._on_ground(node, Vector3(x, 0, 3.4 + sin(x * 0.4) * 0.3))
		works._mesh(node, TrailWorks._beam_box(Vector3(0.52, tall + 0.6, 0.6)), Transform3D(Basis(Vector3.UP, _random.randf_range(-0.12, 0.12)), at + Vector3.UP * (tall / 2.0 - 0.3)), "masonry", 260.0)
	for i in 14:
		var bottle := CylinderMesh.new()
		bottle.top_radius = 0.018 if i % 3 else 0.045
		bottle.bottom_radius = 0.048
		bottle.height = 0.27
		bottle.radial_segments = 8
		var at := works._on_ground(node, Vector3(_random.randf_range(0.4, 2.2), 0, _random.randf_range(-0.6, 0.5)))
		var lie := Basis(Vector3.UP, _random.randf() * TAU) * Basis(Vector3.RIGHT, PI / 2.0 if i % 2 else 0.1)
		works._mesh(node, bottle, Transform3D(lie, at + Vector3.UP * (0.05 if i % 2 else 0.13)), "bottle", 60.0)


# ---- 山屋與山頂 ----

## 庫哈諾辛山屋(又稱 3026 山屋):紅褐木牆、紅底夾白的低斜浪板頂,前面是有桌椅的敞開門廊,門廊左邊立著藍色大桶。
func _kuha_hut(node: Node3D) -> void:
	works._box(node, Vector3(10.6, 1.4, 8.0), Vector3(0, -0.62, 0.8), "concrete")
	works._box(node, Vector3(9.4, 2.5, 4.4), Vector3(0, 1.3, 2.5), "redwood")
	for i in 30:
		works._box(node, Vector3(0.03, 2.45, 0.02), Vector3(-4.6 + i * 0.317, 1.3, 0.29), "door")
	for x: float in [-3.1, -0.9, 3.3]:
		works._box(node, Vector3(1.15, 0.85, 0.05), Vector3(x, 1.55, 0.27), "hut_post")
		works._box(node, Vector3(1.0, 0.7, 0.06), Vector3(x, 1.55, 0.26), "glass")
	works._box(node, Vector3(0.95, 1.95, 0.06), Vector3(1.3, 1.03, 0.26), "hut_post")
	works._plate(node, "庫哈諾辛山屋", Vector3(1.3, 2.27, 0.2), 34, Color(0.92, 0.88, 0.78))
	for x: float in [-4.7, -1.6, 1.6, 4.7]:
		works._box(node, Vector3(0.2, 2.5, 0.2), Vector3(x, 1.25, -2.2), "hut_post")
	works._box(node, Vector3(9.9, 0.2, 0.16), Vector3(0, 2.45, -2.2), "hut_post")
	# 前後兩片低斜的浪板頂,紅板之間夾著透光的白板
	for i in 19:
		var x := -5.13 + i * 0.57
		var skin := "white" if i % 5 == 2 or i % 5 == 3 else "nh_roof"
		for slope: Array in [[-0.13, 4.6, Vector3(x, 2.9, -0.75)], [0.18, 4.1, Vector3(x, 2.85, 3.5)]]:
			works._mesh(node, TrailWorks._beam_box(Vector3(0.56, 0.06, slope[1])), Transform3D(Basis(Vector3.RIGHT, slope[0]), slope[2]), skin, 900.0)
			works._mesh(node, TrailWorks._beam_box(Vector3(0.05, 0.10, slope[1])), Transform3D(Basis(Vector3.RIGHT, slope[0]), slope[2] + Vector3(0.28, 0.01, 0)), skin, 160.0)
	works._box(node, Vector3(11.0, 0.24, 0.14), Vector3(0, 2.6, -3.06), "white")   # 白色簷溝
	var gable := PrismMesh.new()
	gable.size = Vector3(5.4, 0.75, 9.3)
	works._mesh(node, gable, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 2.86, 2.0)), "redwood")
	# 門廊的長桌與板凳
	for x: float in [-2.6, 2.4]:
		works._box(node, Vector3(2.4, 0.08, 0.8), Vector3(x, 0.78, -1.0), "wood")
		for z: float in [-1.75, -0.25]:
			works._box(node, Vector3(2.4, 0.08, 0.32), Vector3(x, 0.45, z), "wood")
		for k: float in [-0.9, 0.9]:
			works._box(node, Vector3(0.12, 0.72, 1.7), Vector3(x + k, 0.36, -1.0), "log")
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.36
	barrel.bottom_radius = 0.34
	barrel.height = 1.05
	barrel.radial_segments = 16
	works._mesh(node, barrel, Transform3D(Basis.IDENTITY, Vector3(5.25, 0.56, -2.55)), "barrel")
	var lid := CylinderMesh.new()
	lid.top_radius = 0.33
	lid.bottom_radius = 0.38
	lid.height = 0.1
	lid.radial_segments = 16
	works._mesh(node, lid, Transform3D(Basis.IDENTITY, Vector3(5.25, 1.13, -2.55)), "black")
	# 旁邊疊著的淺綠浪板、水塔、天線與太陽能板
	for i in 5:
		works._mesh(node, TrailWorks._beam_box(Vector3(1.0, 0.05, 2.6)), Transform3D(Basis(Vector3.UP, 0.15 + i * 0.02), works._on_ground(node, Vector3(7.4, 0, 0.6)) + Vector3.UP * (0.12 + i * 0.07)), "mint", 200.0)
	for i in 3:
		var tank := CylinderMesh.new()
		tank.top_radius = 0.6
		tank.bottom_radius = 0.6
		tank.height = 1.7
		works._mesh(node, tank, Transform3D(Basis.IDENTITY, works._on_ground(node, Vector3(-6.4, 0, 1.0 + i * 1.4)) + Vector3.UP * 0.8), "zinc")
	for mast: Vector3 in [Vector3(1.2, 7.2, 3.6), Vector3(4.2, 5.6, 4.2)]:
		works._mesh_beam(node, Vector3(mast.x, 2.6, mast.z), mast, 0.035, "steel")
	for x: float in [-3.6, -1.9]:
		works._mesh(node, TrailWorks._beam_box(Vector3(1.6, 0.05, 1.1)), Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(x, 3.45, 2.6)), "solar")


## 關山嶺山稜線上的板岩巨塊:一片片同方向斜插的厚石板。
func _slate_crag(node: Node3D) -> void:
	for i in 8:
		var spot := works._on_ground(node, Vector3(-3.0 + i * 0.9, 0, 0.6 + (i % 3) * 0.9))
		var size := lerpf(0.7, 1.35, _random.randf())
		var lean := Basis(Vector3.UP, _random.randf_range(-0.15, 0.15)) * Basis(Vector3.BACK, 0.62) * Basis(Vector3.RIGHT, -0.25)
		works._mesh(node, TrailWorks.shard(140 + i, 1.7 * size, 0.38 * size, 3.6 * size), Transform3D(lean, spot + Vector3.UP * (0.45 + (i % 4) * 0.3)), "fresh", 500.0)
	var places := []
	for i in 70:
		var at := works._on_ground(node, Vector3(_random.randf_range(-5.0, 5.5), 0, _random.randf_range(-0.6, 4.0)))
		places.append(node.transform * Transform3D((Basis(Vector3.UP, _random.randf() * TAU) * Basis(Vector3.RIGHT, _random.randf_range(-0.5, 0.5))).scaled_local(Vector3.ONE * _random.randf_range(0.5, 1.8)), at + Vector3.UP * 0.05))
	works._multi(TrailWorks.shard(33, 0.22, 0.05, 0.4), places, works._materials["fresh"], 160.0)


## 關山嶺山頂的石牌:刻著山名的圓石板靠在三角點旁,後面是方形的舊水泥框。
func _ling_stone(node: Node3D) -> void:
	var outline := [Vector2(0.36, 0.02), Vector2(0.45, 0.32), Vector2(0.36, 0.62), Vector2(0.1, 0.76), Vector2(-0.22, 0.72), Vector2(-0.44, 0.45), Vector2(-0.4, 0.12), Vector2(-0.16, 0.0)]
	var lean := Transform3D(Basis(Vector3.RIGHT, 0.32), works._on_ground(node, Vector3.ZERO) + Vector3.UP * 0.02)
	works._mesh(node, TrailView.standing_stone(outline, 0.045, 0.38), lean, "stele", 160.0)
	var words := works._view._label("關山\n嶺山", 44, 0.0046)
	words.modulate = Color(0.05, 0.05, 0.05)
	words.outline_size = 0
	words.transform = lean * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.38, -0.056))
	words.add_to_group("boards")
	node.add_child(words)
	var frame := works._on_ground(node, Vector3(-0.95, 0, 0.55))
	for side: float in [-0.42, 0.42]:
		works._box(node, Vector3(0.95, 0.3, 0.12), frame + Vector3(0, 0.05, side), "concrete")
		works._box(node, Vector3(0.12, 0.3, 0.95), frame + Vector3(side, 0.05, 0), "concrete")
