extends GutTest
## 南橫三星的步道場景:隧道、便橋、木階、山屋與沿線的招牌景物。

var game: Node3D
var works: TrailWorks
var trails: Dictionary


func before_all() -> void:
	Quality._high = 1
	Journal.use("user://test_nh_journal.json", "user://test_nh_photos")
	TripSetup._mountain = "nanheng"
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	works = game.get_node("%Works")
	trails = game.get_node("%Trail").trails


func after_all() -> void:
	game.free()
	Quality._high = -1
	TripSetup._mountain = "yushan"
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func _at(line: String, km: float) -> Vector3:
	return trails[line].sample(trails[line]._distance_of_km(km))["position"]


## 地標的所有頂點(世界座標)。
func _points(root: Node3D) -> PackedVector3Array:
	var found := PackedVector3Array()
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			for point: Vector3 in node.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				found.append(node.global_transform * point)
	return found


func test_every_landmark_is_built_and_named():
	for kind: String in ["jinjing_board", "giant_hemlock", "fallen_giant", "u_tree", "kuha_hut", "taguan_wall", "octopus_tree", "red_snag",
			"daguan_post", "log_stools", "control_booth", "yakou_lot", "slate_crag", "ling_stone"]:
		assert_gt(works.get_node(kind).get_child_count(), 1, kind)
	assert_eq(get_tree().get_nodes_in_group("portals").size(), 2)
	assert_eq(get_tree().get_nodes_in_group("steel_bridges").size(), 1)
	assert_eq(get_tree().get_nodes_in_group("rock_sheds").size(), 1)
	var boards := get_tree().get_nodes_in_group("boards").map(func(l: Label3D) -> String: return l.text)
	for text: String in ["大 關 山 隧 道", "庫哈諾辛山屋", "塔關山登山口", "庫哈諾辛山登山口", "大關山駐在所", "大關山隧道管制哨"]:
		assert_has(boards, text)
	var peaks := get_tree().get_nodes_in_group("peaks").map(func(l: Label3D) -> String: return l.text)
	for text: String in ["庫哈諾辛山\n3115", "塔關山\n3222", "關山嶺山\n3176"]:
		assert_has(peaks, text)


## 地標不擋路:步道上 2 公尺高、兩側 0.5 公尺內沒有東西;也不會整個埋在土裡或浮在半空。
func test_landmarks_leave_the_path_free_and_stand_on_the_ground():
	for building: Dictionary in game.journey.route.buildings:
		var node: Node3D = works.get_node(building["kind"])
		var points := _points(node)
		assert_gt(points.size(), 20, building["kind"])
		var lowest := INF
		var highest := -INF
		for point in points:
			var ground: float = works.terrain.height_at(point.x, point.z)
			lowest = minf(lowest, point.y - ground)
			highest = maxf(highest, point.y - ground)
		assert_lt(lowest, 0.15, "%s 浮在半空" % building["kind"])
		assert_gt(highest, 0.35, "%s 埋在土裡" % building["kind"])
		for trail: Journey in trails.values():
			var at := 0.0
			while at < trail.total_length:
				var here: Vector3 = trail.sample(at)["position"]
				at += 0.5
				if Vector2(here.x - node.position.x, here.z - node.position.z).length() > 24.0:
					at += 8.0
					continue
				for point in points:
					if absf(point.x - here.x) < 0.5 and absf(point.z - here.z) < 0.5 and point.y > here.y + 0.25 and point.y < here.y + 2.0 \
							and Vector2(point.x - here.x, point.z - here.z).length() < 0.5:
						fail_test("%s 擋住 %s 的 %.2fK" % [building["kind"], trail.line, trail.sample(at)["km"]])
						return


## 樹幹的法線朝外,受光才正確。
func test_trunks_are_lit_from_outside():
	for kind: String in ["giant_hemlock", "octopus_tree"]:
		var trunk: MeshInstance3D = works.get_node(kind).get_child(0)
		var arrays := trunk.mesh.surface_get_arrays(0)
		var outward := 0
		var count := 0
		for i in arrays[Mesh.ARRAY_VERTEX].size():
			var point: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
			if point.y > 1.0 and point.y < 2.5:
				count += 1
				outward += int(Vector2(arrays[Mesh.ARRAY_NORMAL][i].x, arrays[Mesh.ARRAY_NORMAL][i].z).dot(Vector2(point.x, point.z)) > 0.0)
		assert_gt(outward, count * 9 / 10, kind)


## 隧道:管體包住路面,山體留在上方;洞口沒有山坡擋住;里程照真實長度,畫面只走兩端。
func test_tunnel_goes_through_the_mountain():
	var terrain: TerrainData = works.terrain
	assert_eq(terrain.tunnel.size(), 2)
	assert_almost_eq(terrain.tunnel[0].distance_to(terrain.tunnel[1]), 600.0, 20.0)
	assert_gt(get_tree().get_nodes_in_group("tunnel_tube").size(), 5)
	for km: float in [8.41, 8.5, 8.7, 8.9, 8.975]:
		var here := _at("main", km)
		assert_true(terrain.in_tunnel(here), "%.2fK" % km)
		assert_gt(terrain.height_at(here.x, here.z), here.y + TerrainData.CROWN, "%.2fK 上方是山" % km)
		assert_almost_eq(terrain.ground_below(here), here.y, 0.3)
	for km: float in [8.38, 9.0, 9.05]:
		var here := _at("main", km)
		assert_false(terrain.in_tunnel(here))
		assert_almost_eq(terrain.height_at(here.x, here.z), here.y, 0.8)
	var cut := TrailCut.new(trails["main"])
	var inside: float = trails["main"]._distance_of_km(8.42)
	assert_eq(cut.time_rate(inside), 1.0, "隧道裡照常略過中段")


## 鏡頭跟進隧道:不會被抬到山上,三種視角都看得到角色。
func test_camera_stays_in_the_tunnel():
	var camera: CameraRig = game.get_node("%Camera")
	for view: int in [CameraRig.View.POV, CameraRig.View.FOLLOW, CameraRig.View.DRONE]:
		camera.set_view(view)
		for km: float in [8.402, 8.43, 8.97]:
			game.move_to("main", trails["main"]._distance_of_km(km))
			var here: Vector3 = game.journey.sample(game._at)["position"]
			assert_lt(camera.position.y - here.y, TerrainData.CROWN, "%d %.2fK" % [view, km])
			assert_lt(camera.position.distance_to(here), 9.5)
	camera.set_view(CameraRig.View.FOLLOW)
	game.move_to("main", trails["main"]._distance_of_km(8.45))
	assert_true(game.get_node("%Weather").covered)
	game.move_to("main", trails["main"]._distance_of_km(9.0))
	assert_false(game.get_node("%Weather").covered)


## 木階貼著步道,每一階都踩得到。
func test_plank_steps_follow_the_trail():
	var planks: PackedVector3Array = works.nanheng.planks
	assert_gt(planks.size(), 2500)
	var trail: Journey = trails["kuha"]
	var worst := 0.0
	for i in range(0, planks.size(), 25):
		var best := INF
		for other: Journey in [trail, trails["taguan"]]:
			var at := 0.0
			while at < other.total_length:
				var here: Vector3 = other.sample(at)["position"]
				var gap := Vector2(here.x - planks[i].x, here.z - planks[i].z).length()
				if gap < 0.5:
					best = minf(best, gap + absf(here.y - planks[i].y))
				at += 0.4 if gap < 12.0 else gap * 0.7
		worst = maxf(worst, best)
	assert_lt(worst, 0.6)


## 護網掛在步道邊,伸手扶得到,不蓋在路上。
func test_net_hangs_beside_the_cliff_path():
	assert_gt(works.nanheng.net_spots.size(), 60)
	for spot in works.nanheng.net_spots:
		var best := INF
		var at: float = trails["taguan"]._distance_of_km(1.6)
		while at < trails["taguan"]._distance_of_km(1.72):
			var here: Vector3 = trails["taguan"].sample(at)["position"]
			best = minf(best, Vector2(here.x - spot.x, here.z - spot.z).length())
			at += 0.25
		assert_between(best, 0.7, 1.5)


## 雲海只在晴天出現,而且低於埡口。
func test_cloud_sea_only_in_clear_weather():
	var cloud: MeshInstance3D = works.nanheng.cloud
	assert_lt(cloud.position.y + 130.0, _at("main", 9.0).y)
	for kind: int in [Weather.Kind.CLEAR, Weather.Kind.FOG, Weather.Kind.RAIN]:
		game.expedition.weather.hours.fill(kind)
		game._update_view(0.0)
		assert_eq(cloud.visible, kind == Weather.Kind.CLEAR)
	game.expedition.weather.hours.fill(Weather.Kind.CLEAR)


func test_every_character_is_in_bundled_font():
	var texts := ""
	for group: String in ["sign_labels", "boards", "stakes", "peaks"]:
		for label: Label3D in get_tree().get_nodes_in_group(group):
			texts += label.text
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")
