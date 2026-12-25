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
	steps.met = false
	steps.taken = 0.0
	game.expedition.state = HikerState.new()
	game.expedition.weather.hours.fill(Weather.Kind.CLEAR)
	journey.start_at("main", 0.0)
	game._cruising = false
	game._spent = false
	game._stepping = 0
	game._held = 0.0
	game._picking = false
	game._fork_wait = 0.0
	game._drifting = false
	game.jump_to(0.0)


func _step(cadence: float) -> void:
	steps.receive(JSON.stringify({"cadence": cadence, "heart": 110}))


## 手錶每 0.1 秒重送一次目前的步頻,所以不會逾時。
func _run(seconds: float) -> float:
	var before := journey.distance
	for i in roundi(seconds / 0.1):
		steps.wait(0.1)
		if steps.connected:
			steps._silence = 0.0
		game._process(0.1)
	return absf(journey.distance - before)


func test_walks_while_stepping_and_stops_after():
	_step(120)
	assert_gt(_run(8.0), 5.0, "超過 5 秒也不會變成自動前進")
	assert_false(game._cruising)
	_step(0)
	_run(1.5)
	assert_eq(_run(1.0), 0.0)
	assert_eq(journey.pace, Journey.Pace.STOP)


func test_faster_steps_go_farther():
	_step(120)
	_run(1.0)
	var usual := _run(2.0)
	_step(144)
	_run(1.0)
	assert_almost_eq(_run(2.0) / usual, 1.44, 0.1)
	_step(168)
	_run(1.0)
	assert_almost_eq(_run(2.0) / usual, 1.96, 0.1)
	_step(500)
	_run(1.0)
	assert_eq(steps.pace(), StepInput.FASTEST)


## 試玩時錄到:穩定踏步中,手錶偶爾只報一半或漏報一筆。
func test_brief_dropouts_only_slow_down():
	_step(126)
	_run(2.0)
	for dip: float in [63, 0]:
		_step(dip)
		for i in 10:
			assert_gt(_run(0.1), 0.0, "步頻 %d 的第 %d 格仍在走" % [dip, i])
		_step(140)
		_run(1.5)
	assert_almost_eq(steps.pace(), 1.36, 0.01)


func test_stepping_resumes_by_itself_after_exhaustion():
	_step(120)
	_run(1.0)
	game.expedition.state.stamina = 0.0
	game.expedition.state.exhausted = true
	_run(1.0)
	assert_eq(_run(0.5), 0.0)
	game.expedition.state.stamina = 60.0
	game.expedition.state.exhausted = false
	assert_gt(_run(1.0), 0.0, "不必先停下腳步再踏")


func test_watch_data_is_shown_apart_from_the_trail():
	var hud: CanvasLayer = game.get_node("%Hud")
	steps.taken = 0.0
	hud.refresh(0.0)
	assert_false(hud.get_node("%Watch").visible, "沒用手錶時不顯示")
	_step(120)
	_run(2.0)
	assert_eq(hud.get_node("%Cadence").text, "步頻 120")
	assert_eq(hud.get_node("%Tempo").text, "配速 11'54\"")
	steps.taken = 2000.0
	hud.refresh(0.0)
	assert_eq(hud.get_node("%Walked").text, "距離 1.40 km")
	assert_eq(hud.get_node("%Heart").text, "心率 110")
	assert_eq(hud.get_node("%Km").text, "%.1fK" % journey.current()["km"], "步道里程在另一塊")
	assert_false(hud.get_node("Status").is_ancestor_of(hud.get_node("%Walked")))
	assert_true(hud.get_node("%Watch").visible)
	_step(0)
	hud.refresh(0.0)
	assert_eq(hud.get_node("%Tempo").text, "")
	assert_true(hud.get_node("%Watch").visible, "停下時距離仍看得到")


func test_lost_link_stops_and_tells_the_player():
	_step(120)
	assert_string_contains(game.get_node("%Hud").get_node("%Notice").text, "已連線")
	_run(1.0)
	steps.wait(3.1)
	assert_eq(_run(1.0), 0.0)
	assert_eq(game.get_node("%Hud").get_node("%Notice").text, "手錶連線程式已關閉")


func test_fork_waits_for_a_choice_then_steps_go_on():
	var fork: float = journey.place_distances()["front_fork"]
	game.jump_to(fork - 5.0)
	_step(120)
	_run(5.0)
	assert_eq(journey.choosing, "front_fork", "繼續踏步也不會自己走過岔路")
	var way: Dictionary = journey.options().filter(func(o: Dictionary) -> bool: return o["line"] == "front")[0]
	game.expedition.choose(way)
	game._walk_the_way()
	assert_gt(_run(2.0), 0.5)
	assert_eq(journey.line, "front")
	_step(0)
	_run(1.5)
	assert_eq(_run(1.0), 0.0, "停止踏步,選路後的自動前進也停")


func _arrive_at_fork() -> void:
	game.jump_to(journey.place_distances()["front_fork"] - 3.0)
	_step(120)
	for i in 60:
		_run(0.1)
		if not journey.choosing.is_empty():
			return


func test_keeps_to_the_main_line_when_nothing_is_chosen():
	_arrive_at_fork()
	assert_eq(_run(game.FORK_WAIT - 1.0), 0.0, "先讓玩家選")
	assert_string_contains(game.get_node("%Hud").get_node("%Notice").text, "秒後沿主線前進")
	assert_gt(_run(3.0), 0.3)
	assert_eq(journey.line, "main")
	assert_eq(journey.heading, 1)


func test_standing_still_at_a_fork_never_walks_on():
	_arrive_at_fork()
	_step(0)
	assert_eq(_run(game.FORK_WAIT * 2.0), 0.0)
	assert_eq(journey.choosing, "front_fork")


func test_cruising_also_goes_on_after_the_wait():
	game.jump_to(journey.place_distances()["front_fork"] - 3.0)
	game._cruise()
	for i in 60:
		_run(0.1)
		if not journey.choosing.is_empty():
			break
	assert_eq(_run(game.FORK_WAIT - 1.0), 0.0)
	assert_gt(_run(3.0), 0.3)
	assert_true(game._cruising)


func test_turning_at_a_fork_picks_that_way():
	_arrive_at_fork()
	var way: Dictionary = journey.options().filter(func(o: Dictionary) -> bool: return o["line"] == "front")[0]
	for i in 100:
		if game._facing.dot(journey.way_of(way)) > 0.95:
			break
		game.steer(1, 1, 0.1)
	assert_gt(_run(3.0), 0.3)
	assert_eq(journey.line, "front")


## 踏步中按著 A 或 D 轉過身,就往回走,不必按「掉頭」。
func test_turning_around_while_stepping_walks_back():
	game.jump_to(1000.0)
	_step(120)
	_run(1.0)
	for i in 18:
		game.steer(1, 1, 0.1)
	var before := journey.distance
	_run(2.0)
	assert_eq(journey.heading, -1)
	assert_lt(journey.distance, before)


func test_side_trail_offer_disappears_after_a_while():
	var hud: CanvasLayer = game.get_node("%Hud")
	game.jump_to(journey.place_distances()["front_fork"] + 50.0)
	hud._offer = ""
	hud.refresh(0.1)
	assert_true(hud.get_node("%Ways").visible)
	hud.refresh(hud.OFFER_LASTS)
	hud.refresh(0.1)
	assert_false(hud.get_node("%Ways").visible)


func test_without_a_watch_cruising_is_unchanged():
	game._cruise()
	assert_gt(_run(1.0), 0.0)
	assert_true(game._cruising)


func test_shows_reconnecting_until_the_watch_is_back():
	var hud: CanvasLayer = game.get_node("%Hud")
	_step(120)
	_run(1.0)
	steps.receive("{\"linked\": false, \"cadence\": 0, \"heart\": 0, \"tries\": 0}")
	assert_eq(_run(0.5), 0.0, "斷線就停下")
	assert_eq(hud.get_node("%Trouble").text, "手錶斷線,重新連線中")
	assert_true(hud.get_node("%Trouble").is_visible_in_tree())
	assert_false(hud.get_node("%Cadence").visible)
	assert_true(hud.get_node("%Walked").visible, "已走的距離留著")
	steps.receive("{\"linked\": false, \"cadence\": 0, \"tries\": 5}")
	hud.refresh(0.1)
	assert_eq(hud.get_node("%Trouble").text, "手錶斷線,重新連線中(第 5 次)\n請在手錶上重新進入虛擬跑步")
	_step(120)
	assert_gt(_run(1.0), 0.0)
	assert_false(hud.get_node("%Trouble").visible)
	assert_true(hud.get_node("%Cadence").visible)


func test_every_link_message_is_in_the_bundled_font():
	steps.met = true
	var texts := steps.trouble()
	steps.seeking = true
	steps.tries = 9
	texts += steps.trouble()
	steps.met = false
	texts += steps.trouble()
	steps.bluetooth = false
	texts += steps.trouble()
	steps.bluetooth = true
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")


func test_ignores_broken_messages():
	for text: String in ["", "abc", "[1]", "{}", "{\"cadence\":\"fast\"}"]:
		steps.receive(text)
	assert_false(steps.connected)


## 有節奏地點按前進鍵:每一下算一步,gap 為兩下的間隔。
func _tap(tempo: KeyTempo, gap: float, times: int) -> bool:
	var walked := true
	for i in times:
		for k in roundi(gap / 0.02):
			walked = tempo.update(k < 5, 0.02) and walked
	return walked


func test_tapping_sets_the_cadence():
	var tempo := KeyTempo.new()
	_tap(tempo, 0.5, 4)
	assert_almost_eq(tempo.cadence, 120.0, 3.0)
	assert_almost_eq(tempo.pace(), 1.0, 0.06)
	assert_true(_tap(tempo, 0.34, 8), "兩下之間不停頓")
	assert_almost_eq(tempo.cadence, 176.0, 4.0)
	assert_gt(tempo.pace(), 2.0)
	_tap(tempo, 0.8, 8)
	assert_lt(tempo.pace(), 0.6, "點得慢就走得慢")
	for i in 70:
		tempo.update(false, 0.02)
	assert_false(tempo.update(false, 0.02), "不點就停下")
	assert_eq(tempo.cadence, 0.0)


func test_holding_keeps_the_tapped_cadence():
	var tempo := KeyTempo.new()
	for i in 200:
		tempo.update(true, 0.02)
	assert_eq(tempo.pace(), 1.0, "直接按住是平常的速度")
	tempo = KeyTempo.new()
	_tap(tempo, 0.4, 5)
	for i in 200:
		assert_true(tempo.update(true, 0.02))
	assert_almost_eq(tempo.cadence, 150.0, 4.0)
	assert_false(tempo.tapping)
	tempo.update(false, 0.02, true)
	assert_almost_eq(tempo.cadence, 150.0, 4.0, "自動前進時維持")
	tempo.update(false, 0.02)
	assert_eq(tempo.cadence, 0.0)


func _key(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_UP
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## 真的按方向鍵上:快速點按比按住走得遠,畫面顯示步頻,而且不會變成自動前進。
func test_tapping_the_arrow_key_walks_faster():
	_key(true)
	_run(1.0)
	var usual := _run(3.0)
	_key(false)
	_run(2.0)
	var tap := func(times: int) -> float:
		var before := journey.distance
		for i in times:
			_key(true)
			_run(0.1)
			_key(false)
			_run(0.2)
		return journey.distance - before
	tap.call(10)
	assert_gt(tap.call(10) / usual, 2.0)
	assert_false(game._cruising, "點超過 5 秒也不會自動前進")
	var label: Label = game.get_node("%Hud").get_node("%KeyCadence")
	assert_true(label.visible)
	assert_eq(label.text, "步頻 200")
	_run(1.5)
	assert_eq(_run(1.0), 0.0)
	assert_false(label.visible)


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
