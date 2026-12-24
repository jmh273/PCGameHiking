extends GutTest
## 以踏步控制前進。

var game: Node3D
var journey: Journey
var steps: StepInput


func before_all() -> void:
	TripSetup._mountain = "yushan"
	Journal.use("user://test_step_journal.json", "user://test_step_photos")
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	journey = game.journey
	steps = game.get_node("%Steps")
	steps.set_process(false)


func after_all() -> void:
	game.free()
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func before_each() -> void:
	steps.wait(10.0)
	game.expedition.state = HikerState.new()
	game.expedition.weather.hours.fill(Weather.Kind.CLEAR)
	journey.start_at("main", 0.0)
	game._cruising = false
	game._spent = false
	game._stepping = 0
	game._held = 0.0
	game.jump_to(0.0)


func _step(cadence: float) -> void:
	steps.receive(JSON.stringify({"cadence": cadence, "heart": 110}))


func _run(seconds: float) -> float:
	var before := journey.distance
	for i in int(seconds / 0.1):
		game._process(0.1)
	return absf(journey.distance - before)


func test_walks_while_stepping_and_stops_after():
	_step(100)
	assert_gt(_run(8.0), 5.0, "超過 5 秒也不會變成自動前進")
	assert_false(game._cruising)
	_step(0)
	assert_eq(_run(1.0), 0.0)
	assert_eq(journey.pace, Journey.Pace.STOP)


func test_faster_steps_go_farther():
	_step(70)
	var slow := _run(2.0)
	_step(130)
	assert_almost_eq(_run(2.0) / slow, 130.0 / 70.0, 0.1)
	_step(500)
	assert_eq(steps.pace(), StepInput.FASTEST)


func test_lost_link_stops_and_tells_the_player():
	_step(100)
	assert_string_contains(game.get_node("%Hud").get_node("%Notice").text, "已連線")
	_run(1.0)
	steps.wait(3.1)
	assert_eq(_run(1.0), 0.0)
	assert_eq(game.get_node("%Hud").get_node("%Notice").text, "手錶斷線")


func test_fork_waits_for_a_choice_then_steps_go_on():
	var fork: float = journey.place_distances()["front_fork"]
	game.jump_to(fork - 5.0)
	_step(100)
	_run(5.0)
	assert_eq(journey.choosing, "front_fork", "繼續踏步也不會自己走過岔路")
	var way: Dictionary = journey.options().filter(func(o: Dictionary) -> bool: return o["line"] == "front")[0]
	game.expedition.choose(way)
	game._walk_the_way()
	assert_gt(_run(2.0), 0.5)
	assert_eq(journey.line, "front")
	_step(0)
	assert_eq(_run(1.0), 0.0, "停止踏步,選路後的自動前進也停")


func test_without_a_watch_cruising_is_unchanged():
	game._cruise()
	assert_gt(_run(1.0), 0.0)
	assert_true(game._cruising)


func test_ignores_broken_messages():
	for text: String in ["", "abc", "[1]", "{}", "{\"cadence\":\"fast\"}"]:
		steps.receive(text)
	assert_false(steps.connected)


## 真的經過本機網路收一筆。
func test_receives_from_this_computer():
	var other := StepInput.new()
	add_child_autofree(other)
	other.listen(47990)
	var sender := PacketPeerUDP.new()
	sender.set_dest_address("127.0.0.1", 47990)
	sender.put_packet("{\"cadence\": 96, \"heart\": 0}".to_utf8_buffer())
	await wait_seconds(0.3)
	assert_true(other.connected)
	assert_eq(other.cadence, 96.0)
