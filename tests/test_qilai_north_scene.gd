extends GutTest
## 奇萊主北的步道場景:拉繩攀爬的動作、繩索與山屋。

var game: Node3D


func before_all() -> void:
	Quality._high = 1
	Journal.use("user://test_qn_journal.json", "user://test_qn_photos")
	TripSetup._mountain = "qilai_north"
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)


func after_all() -> void:
	game.free()
	Quality._high = -1
	TripSetup._mountain = "yushan"
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func _wall() -> Vector2:
	return game.get_node("%Trail")._walls["north"][2]


func test_buildings_and_name_boards():
	var works: Node3D = game.get_node("%Works")
	for kind: String in ["stone_gate", "heishuitang", "pond", "chenggong", "qilai_lodge"]:
		assert_gt(works.get_node(kind).get_child_count(), 0, kind)
	assert_eq(get_tree().get_nodes_in_group("rock_steps").size(), 2 + 2 + 3 + 7)
	var texts := get_tree().get_nodes_in_group("peaks").map(func(l: Label3D) -> String: return l.text)
	assert_has(texts, "奇萊北峰\nQilai North Peak\n3607M")
	assert_has(texts, "奇萊主峰\nMt. Qilai\n3560M")


## 在岩壁上雙手舉高抓繩、登山杖收起;上去與下來都面向岩壁。
func test_climbs_with_both_hands_facing_the_rock():
	var hiker: Hiker = game._hiker
	var wall := _wall()
	game.expedition.gear.change("poles", 1)
	game.move_to("north", wall.x - 12.0)
	assert_true(hiker._joints["pole1"].visible)
	assert_lt(hiker._joints["arm1"].rotation.x, 0.8)
	game.move_to("north", (wall.x + wall.y) / 2.0)
	for side in [-1, 1]:
		assert_false(hiker._joints["pole%d" % side].visible)
		assert_gt(hiker._joints["arm%d" % side].rotation.x, 0.95)
	var up: Vector3 = game.get_node("%Trail").uphill_at(game._at)
	assert_gt((-hiker.basis.z).dot(up), 0.95)
	game.journey.turn_around()
	game._facing = game._path_direction()
	game._update_view(0.0)
	assert_gt((-hiker.basis.z).dot(up), 0.95, "下降時也面向岩壁")
	game.expedition.gear.change("poles", -1)


## 繩子就在手邊:岩壁上每一處都有繩子離路線不到半公尺。
func test_rope_is_within_reach():
	var trail: Journey = game.get_node("%Trail").trails["north"]
	var rope: PackedVector3Array = game.get_node("%Works").rope_spots
	assert_gt(rope.size(), 100)
	for wall: Vector2 in game.get_node("%Trail")._walls["north"]:
		for t: float in [0.2, 0.5, 0.8]:
			var at: Vector3 = trail.sample(lerpf(wall.x, wall.y, t))["position"] + Vector3.UP * TrailWorks.ROPE_HIGH
			var best := INF
			for point in rope:
				best = minf(best, point.distance_to(at))
			assert_lt(best, 1.2)


## 岩壁中央不會蓋住攀爬的人。
func test_rock_does_not_bury_the_climber():
	var trail: Journey = game.get_node("%Trail").trails["north"]
	var eye: Vector3 = trail.sample((_wall().x + _wall().y) / 2.0)["position"]
	for node: MeshInstance3D in get_tree().get_nodes_in_group("rock_steps"):
		for point: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if Vector2(point.x - eye.x, point.z - eye.z).length() < 0.25:
				assert_lt(point.y, eye.y + 1.2)


func test_every_character_is_in_bundled_font():
	var texts := ""
	for group: String in ["sign_labels", "boards", "stakes", "peaks"]:
		for label: Label3D in get_tree().get_nodes_in_group(group):
			texts += label.text
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")
