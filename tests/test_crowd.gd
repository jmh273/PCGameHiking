extends GutTest
## 其他登山客:只看人數、位置與速度。

var game: Node3D
var crowd: Node3D


func before_all() -> void:
	TripSetup._mountain = "yushan"
	TripSetup._last = {}
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	crowd = game.get_node("%Crowd")


func after_all() -> void:
	game.free()


func _arrive(place: String, clock: float, weather := Weather.Kind.CLEAR) -> void:
	game.expedition.weather.hours.fill(weather)
	game.journey.clock = clock
	game.jump_to(game.journey.place_distances()[place])


func test_people_by_day_and_none_at_night():
	_arrive("front_fork", 600.0)
	var sunny: int = crowd.walkers.size()
	assert_between(sunny, 0, 2)
	_arrive("front_fork", 600.0, Weather.Kind.RAIN)
	assert_between(crowd.walkers.size(), 0, 1)
	_arrive("front_fork", 1380.0)
	assert_eq(crowd.walkers.size(), 0)


func test_walkers_go_both_ways_at_a_natural_speed_without_touching_the_player():
	var ways := {}
	var colors := {}
	var hiker: Node3D = game.get_node("%Hiker")
	var nearest := INF
	var fastest := 0.0
	var farthest_off_path := 0.0
	var most := 0
	var alone := false
	for place in ["menglu", "white_forest", "juniper"]:
		_arrive(place, 600.0)
		game.journey.pace = Journey.Pace.NORMAL
		for i in 400:
			var before := {}
			for walker: Dictionary in crowd.walkers:
				before[walker["node"]] = walker["node"].position
			game.journey.advance(game.TIME_SCALE / 60.0 * 0.1)
			var piece: int = game._piece
			most = maxi(most, crowd.walkers.size())
			alone = alone or crowd.walkers.is_empty()
			game._update_view(0.1)
			for walker: Dictionary in crowd.walkers:
				var node: Hiker = walker["node"]
				ways[walker["way"]] = true
				colors[node._materials["jacket"].albedo_color] = true
				nearest = minf(nearest, node.position.distance_to(hiker.position))
				farthest_off_path = maxf(farthest_off_path, game.get_node("%Scenery").path_distance(node.position.x, node.position.z))
				if before.has(node) and piece == game._piece:
					fastest = maxf(fastest, node.position.distance_to(before[node]) / 0.1)
	assert_eq(ways.size(), 2)
	assert_gt(colors.size(), 1)
	assert_eq(most, 2)
	assert_true(alone, "也有獨自一人的路段")
	assert_gt(nearest, 0.45)
	assert_lt(fastest, 2.6)
	assert_lt(farthest_off_path, 1.2)


func test_people_rest_at_landmarks_by_day():
	for place in ["menglu", "white_forest", "paiyun", "summit"]:
		_arrive(place, 600.0)
		var at: Vector3 = game.get_node("%Hiker").position
		var near: Array = crowd.resting.filter(func(n: Node3D) -> bool: return n.is_visible_in_tree() and n.global_position.distance_to(at) < 25.0)
		assert_between(near.size(), 1, 2, place)
	_arrive("menglu", 1380.0)
	assert_false(crowd.resting.any(func(n: Node3D) -> bool: return n.is_visible_in_tree()))
