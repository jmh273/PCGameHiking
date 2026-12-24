extends CanvasLayer
## 時間、海拔、天氣、狀態、路線條、右側的按鈕、場景名稱、岔路與撤退、過夜、涼亭休息、沿途風光、辨山、拍照、暫停與結算。

signal leave_confirmed
## 掉頭、選岔路或撤退後,行進方向由介面改變。
signal turned
signal view_chosen(view: int)
signal control_chosen(keyboard: bool)
signal drone_called
signal rest_called
## 在途中的地圖上選了別的地點。
signal place_picked(line: String, distance: float)

const NEAR := 60.0
const FADE := 0.4
const SIDE := 24.0
## 短訊息停留的秒數。
const NOTICE := 2.5
## 風光卡片停留的秒數,以及到下一張之間的間隔。
const CARD_LASTS := 12.0
const CARD_GAP := 3.0
const EXPLORE := preload("res://scenes/explore.tscn")
const DANGER := Color(0.72, 0.22, 0.10)
const FLIGHT := {Weather.Kind.FOG: "霧太濃", Weather.Kind.RAIN: "下雨", Weather.Kind.GALE: "風太大"}
const CONDITIONS := {"stamina": "體力", "temperature": "體溫", "water": "水分", "energy": "熱量", "sickness": "高山症"}

var expedition: Expedition
var journey: Journey
var show_all := false
## 鍵盤控制:步調按鈕只選速度,由步道場景依按鍵移動。
var keyboard := false
var drone: Drone
var rest: RestStop
var shown_place := ""

var _pace_buttons := {}
var _view_buttons := {}
var _view: int = CameraRig.View.FOLLOW
var _resume_pace := Journey.Pace.NORMAL
var _rows := {}
var _shown_ways := ""
var _sights: Sightings
## 這一趟新加進日誌的數量。
var _found := 0
## 離開涼亭後要恢復行走。
var _walk_on := false
var _card_left := 0.0
var _card_wait := 0.0
var _map: Control
var _notice_left := 0.0


func setup(trip: Expedition, sights: Sightings, terrain: TerrainData, flyer: Drone, rest_stop: RestStop) -> void:
	drone = flyer
	rest = rest_stop
	_sights = sights
	expedition = trip
	journey = trip.journey
	%RouteBar.setup(journey)
	%PeakNames.setup(terrain, journey.route.peaks)
	_pace_buttons = {Journey.Pace.STOP: %StopButton, Journey.Pace.SLOW: %SlowButton,
			Journey.Pace.NORMAL: %NormalButton, Journey.Pace.FAST: %FastButton}
	for pace: int in _pace_buttons:
		_pace_buttons[pace].pressed.connect(set_pace.bind(pace))
	%TurnButton.pressed.connect(turn_around)
	%ResumeButton.pressed.connect(pause.bind(false))
	%LeaveButton.pressed.connect(_leave)
	%StayButton.pressed.connect(_ask_leave.bind(false))
	%ConfirmButton.pressed.connect(leave_confirmed.emit)
	%JacketButton.toggled.connect(_wear.bind("jacket"))
	%RaincoatButton.toggled.connect(_wear.bind("raincoat"))
	%SleepButton.pressed.connect(_sleep.bind(false))
	%EarlyButton.pressed.connect(_sleep.bind(true))
	%RestButton.pressed.connect(take_rest)
	%MapButton.pressed.connect(open_map)
	%CardButton.pressed.connect(close_card)
	%PeaksButton.toggled.connect(_show_peaks)
	%PhotoButton.pressed.connect(take_photo)
	%SummaryButton.pressed.connect(leave_confirmed.emit)
	_view_buttons = {CameraRig.View.POV: %PovButton, CameraRig.View.FOLLOW: %FollowButton, CameraRig.View.DRONE: %HighButton}
	for view: int in _view_buttons:
		_view_buttons[view].pressed.connect(choose_view.bind(view))
	%ControlButton.pressed.connect(func() -> void: choose_control(not keyboard))
	%DroneButton.pressed.connect(call_drone)
	keyboard = Preferences.read("keyboard", false)
	_view = Preferences.read("view", CameraRig.View.FOLLOW)
	if not _view_buttons.has(_view):
		_view = CameraRig.View.FOLLOW
	view_chosen.emit(_view)
	control_chosen.emit(keyboard)
	%RetreatButton.toggled.connect(_ask_retreat)
	expedition.finished.connect(_show_summary)
	for id: String in CONDITIONS:
		_rows[id] = _condition_row(CONDITIONS[id])
	refresh(0.0)


func _condition_row(title: String) -> Array:
	var label := Label.new()
	label.text = title
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(130, 16)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var note := Label.new()
	for part: Control in [label, bar, note]:
		%ConditionRows.add_child(part)
	return [label, bar, note]


## 空拍機在飛,或角色正在涼亭裡;這時不能走動。
func busy() -> bool:
	return drone.flying or rest.active


func choose_view(view: int) -> void:
	if not drone.flying:
		_view = view
		Preferences.write("view", view)
		view_chosen.emit(view)
	refresh(0.0)


func choose_control(keys: bool) -> void:
	if not busy():
		keyboard = keys
		_walk_on = false
		expedition.set_pace(Journey.Pace.STOP)
		Preferences.write("keyboard", keys)
		control_chosen.emit(keys)
	refresh(0.0)


## 放出空拍機,或叫它回來。
func call_drone() -> void:
	if %DroneButton.disabled:
		return
	if drone.flying:
		drone.recall()
	elif not grounded_reason().is_empty():
		notify_player(grounded_reason() + ",不能起飛")
	else:
		_walk_on = false
		%RetreatButton.set_pressed_no_signal(false)
		expedition.set_pace(Journey.Pace.STOP)
		drone_called.emit()
	refresh(0.0)


## 空拍機不能飛的原因;可以飛時為空字串。
func grounded_reason() -> String:
	return "天黑" if Weather.is_dark(journey.clock) else FLIGHT.get(expedition.current_weather(), "")


## 鍵盤控制時選的速度。
func speed() -> int:
	return _resume_pace


## 走進附近的涼亭坐下,或起來走回步道。
func take_rest() -> void:
	_walk_on = false
	if rest.active:
		rest.leave()
	elif not expedition.pavilion().is_empty() and not busy() and not expedition.is_over():
		%RetreatButton.set_pressed_no_signal(false)
		expedition.set_pace(Journey.Pace.STOP)
		rest_called.emit()
	refresh(0.0)


## 已經走回步道。
func rest_over() -> void:
	if _walk_on:
		set_pace(_resume_pace)


## 探索模式:打開地圖改選地點,期間暫停。
func open_map() -> void:
	if %MapButton.disabled or _map:
		return
	get_tree().paused = true
	_map = EXPLORE.instantiate()
	_map.inside = true
	_map.start = {"line": journey.line, "distance": journey.distance}
	_map.picked.connect(_move_to)
	_map.closed.connect(close_map)
	add_child(_map)


func close_map() -> void:
	get_tree().paused = false
	_map.queue_free()
	_map = null


func _move_to(line: String, distance: float) -> void:
	close_map()
	_walk_on = false
	_sights.seen.clear()
	close_card()
	_card_wait = 0.0
	_shown_ways = ""
	place_picked.emit(line, distance)


func _wear(on: bool, id: String) -> void:
	expedition.wear(id, on)
	refresh(0.0)


func _sleep(early: bool) -> void:
	close_card()
	expedition.sleep(early)
	var day := int(journey.clock / Expedition.DAY)
	if day < expedition.weather.forecast.size() and not expedition.exploring:
		var kinds: Array = expedition.weather.forecast[day]
		%HutForecast.text = "今日預報 上午%s 下午%s" % [Weather.NAMES[kinds[0]], Weather.NAMES[kinds[1]]]
		%HutForecast.visible = true
	refresh(0.0)


## 走進風光的範圍就顯示,一次一張;飛行時不擋住畫面。
func _update_sight(delta: float) -> void:
	if %Card.visible:
		_card_left -= delta
		if _card_left <= 0.0 or drone.flying:
			close_card()
		return
	_card_wait -= delta
	if _card_wait > 0.0 or expedition.is_over() or drone.flying:
		return
	var here := _sights.near(journey.line, journey.current()["km"], journey.clock, expedition.current_weather())
	if here.is_empty():
		return
	var fresh := here.filter(func(sight: Dictionary) -> bool: return not Journal.has_seen(sight["id"]))
	_show_sight(here[0] if fresh.is_empty() else fresh[0])   # 日誌裡還沒有的優先


## 顯示一處風光,並記進日誌。
func _show_sight(sight: Dictionary) -> void:
	_sights.seen.append(sight["id"])
	var first := Journal.see(sight["id"])
	_found += int(first)
	%CardPhoto.texture = Sights.photo(sight["id"])
	%CardName.text = sight["name"]
	%CardNew.visible = first
	%CardText.text = sight["text"]
	%Card.visible = true
	%Card.reset_size()
	_card_left = CARD_LASTS


func close_card() -> void:
	%Card.visible = false
	_card_wait = CARD_GAP


func _show_peaks(on: bool) -> void:
	%PeakNames.visible = on
	refresh(0.0)
	if on and not _hidden_reason().is_empty():
		notify_player(_hidden_reason())
	elif on and %PeakNames.found.is_empty():
		notify_player("這裡看不到山頭")


## 看不到遠山的原因;看得到時為空字串。
func _hidden_reason() -> String:
	if Weather.is_dark(journey.clock):
		return "天黑,看不到山頭"
	if expedition.current_weather() in [Weather.Kind.FOG, Weather.Kind.RAIN]:
		return "雲霧遮住了山頭"
	return ""


## 拍下不含介面的畫面。
func take_photo() -> void:
	if %PhotoButton.disabled:
		return
	%PhotoButton.disabled = true
	visible = false
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	visible = true
	%PhotoButton.disabled = false
	notify_player("已拍下照片" if Journal.add_photo(image) else "照片沒有存成功,請確認磁碟空間")


func notify_player(text: String) -> void:
	%Notice.text = text
	%Notice.modulate.a = 1.0
	_notice_left = NOTICE


func _show_summary() -> void:
	close_card()
	var result := expedition.result()
	Journal.add_trip(result["title"], result["score"], expedition.peaks.map(
			func(id: String) -> String: return journey.route.place(id)["name"]), _found)
	%SummaryFound.text = "新發現 %d 處風光" % _found
	%SummaryFound.visible = _found > 0
	%SummaryTitle.text = result["title"]
	%SummaryReason.text = result["reason"]
	%SummaryReason.visible = not result["reason"].is_empty()
	%SummaryScore.text = "%d 分" % result["score"]
	for box: Node in [%SummaryParts, %Timeline]:
		for child in box.get_children():
			child.free()
	for part: Array in result["parts"]:
		_add_text(%SummaryParts, part[0])
		_add_text(%SummaryParts, "+%d" % part[1])
	for entry: Dictionary in expedition.log.entries:
		for text: String in [clock_text(entry["clock"]), entry["text"]]:
			var label := _add_text(%Timeline, text)
			if entry["risky"]:
				label.add_theme_color_override("font_color", DANGER)
	%Summary.visible = true
	%SummaryButton.grab_focus()
	refresh(0.0)


func _add_text(box: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	box.add_child(label)
	return label


## 岔路選項與出口清單共用同一個位置。
func _update_ways() -> void:
	var retreating: bool = %RetreatButton.button_pressed
	var at_fork := not journey.choosing.is_empty()
	var wanted := ""
	if not expedition.is_over() and not busy():
		wanted = "exits" if retreating else journey.choosing
	%RetreatButton.disabled = expedition.is_over() or journey.route.place(_here()).get("exit", false) or expedition.exploring or busy()
	var detours := expedition.detours() if wanted.is_empty() and not expedition.is_over() and not busy() else []
	for way: Dictionary in detours:
		wanted += "+" + way["place"]["id"]
	%Ways.visible = not wanted.is_empty()
	# 時間估計每 5 分鐘更新一次。
	var version := "%s %d" % [wanted, int(journey.clock / 5.0)]
	if version == _shown_ways:
		return
	_shown_ways = version
	for child in %WayRows.get_children():   # 可能正在處理其中一個按鈕的點擊,不能立刻釋放
		%WayRows.remove_child(child)
		child.queue_free()
	if retreating:
		for way: Dictionary in expedition.exits():
			_add_way(way["place"], way["km"], way["minutes"], _retreat.bind(way["place"]["id"]))
	elif at_fork:
		for way: Dictionary in journey.options():
			_add_way(journey.route.place(way["target"]), way["km"], way["minutes"] * journey.slowdown, _choose.bind(way),
					way["line"] != journey.line and journey.route.place(way["target"]).get("peak", false))
	for way: Dictionary in detours:
		_add_way(way["place"], way["km"], way["minutes"], _detour.bind(way["place"]["id"]), true)


## 一個方向:名稱、里程與預估時間。支線以醒目的顏色標示。
func _add_way(place: Dictionary, km: float, minutes: float, action: Callable, side := false) -> void:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = "%s  %.1fK  %s" % [place["name"], km, duration(minutes)]
	button.pressed.connect(action)
	if side:
		button.text = "登上" + button.text
		button.add_theme_stylebox_override("normal", button.get_theme_stylebox("hover", "Button"))
	%WayRows.add_child(button)


## 取整到 5 分鐘。
static func duration(minutes: float) -> String:
	var rounded := maxi(5, roundi(minutes / 5.0) * 5)
	if rounded < 60:
		return "%d 分" % rounded
	return "%d 小時" % (rounded / 60) if rounded % 60 == 0 else "%d 小時 %d 分" % [rounded / 60, rounded % 60]


## 剛好站在哪個地點;不在任何地點時為空字串。
func _here() -> String:
	var places := journey.place_distances()
	for id: String in places:
		if absf(places[id] - journey.distance) < 0.5:
			return id
	return ""


func _choose(option: Dictionary) -> void:
	expedition.choose(option)
	turned.emit()
	set_pace(_resume_pace)


func _detour(place_id: String) -> void:
	expedition.detour(place_id)
	turned.emit()
	set_pace(_resume_pace)


func _ask_retreat(_on: bool) -> void:
	_shown_ways = ""
	refresh(0.0)


func _retreat(place_id: String) -> void:
	%RetreatButton.set_pressed_no_signal(false)
	expedition.retreat(place_id)
	turned.emit()
	set_pace(_resume_pace)


func clock_text(clock := journey.clock) -> String:
	var minutes := int(clock)
	var day := minutes / Expedition.DAY
	var text := "%02d:%02d" % [minutes / 60 % 24, minutes % 60]
	return text if day == 0 else "第 %d 天 %s" % [day + 1, text]


func set_pace(pace: int) -> void:
	if drone.flying:
		refresh(0.0)
		return
	if pace != Journey.Pace.STOP:
		_resume_pace = pace
	_walk_on = false
	if rest.active:
		if pace != Journey.Pace.STOP:   # 先走回步道再繼續
			_walk_on = not keyboard
			rest.leave()
		refresh(0.0)
		return
	if not keyboard:
		expedition.set_pace(pace)
	refresh(0.0)


func turn_around() -> void:
	if busy():
		return
	journey.turn_around()
	turned.emit()
	refresh(0.0)


func pause(paused: bool) -> void:
	get_tree().paused = paused
	%PausePanel.visible = paused
	_ask_leave(false)


## 登山模式的行程不會保留,先確認;探索模式直接離開。
func _leave() -> void:
	if expedition.exploring:
		leave_confirmed.emit()
	else:
		_ask_leave(true)


func _ask_leave(asking: bool) -> void:
	%PauseRows.visible = not asking
	%ConfirmRows.visible = asking
	if %PausePanel.visible:
		(%StayButton if asking else %ResumeButton).grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not journey or expedition.is_over():
		return
	if _map:
		if not event.is_action("ui_cancel"):
			return
		close_map()
	elif event.is_action("ui_cancel"):
		pause(not get_tree().paused)
	elif get_tree().paused:
		return
	elif event.keycode == KEY_SPACE:
		if not keyboard:
			set_pace(_resume_pace if journey.pace == Journey.Pace.STOP else Journey.Pace.STOP)
	elif event.keycode == KEY_1:
		set_pace(Journey.Pace.SLOW)
	elif event.keycode == KEY_2:
		set_pace(Journey.Pace.NORMAL)
	elif event.keycode == KEY_3:
		set_pace(Journey.Pace.FAST)
	elif event.keycode == KEY_TAB:
		show_all = not show_all and not expedition.exploring
		refresh(0.0)
	elif event.keycode == KEY_R:
		turn_around()
	elif event.keycode == KEY_E:
		take_rest()
	elif event.keycode == KEY_G:
		open_map()
	elif event.keycode == KEY_V:
		%PeaksButton.button_pressed = not %PeaksButton.button_pressed
	elif event.keycode == KEY_P:
		take_photo()
	elif event.keycode == KEY_C:
		choose_view((_view + 1) % _view_buttons.size())
	elif event.keycode == KEY_M:
		choose_control(not keyboard)
	elif event.keycode == KEY_F:
		call_drone()
	else:
		return
	get_viewport().set_input_as_handled()


func refresh(delta: float) -> void:
	var here := journey.current()
	%Clock.text = clock_text()
	%WeatherName.text = Weather.NAMES[expedition.current_weather()]
	%Elevation.text = "%d m" % roundi(here["position"].y)
	for pace: int in _pace_buttons:
		_pace_buttons[pace].set_pressed_no_signal(pace == (_resume_pace if keyboard else journey.pace))
	var blocked := journey.at_end() and journey.going_to.is_empty() or expedition.state.exhausted or expedition.is_over()
	if keyboard:   # 只是選速度,停在盡頭也能先選
		blocked = expedition.state.exhausted or expedition.is_over()
	%StopButton.disabled = keyboard or drone.flying
	%TurnButton.disabled = busy()
	for view: int in _view_buttons:
		_view_buttons[view].set_pressed_no_signal(view == _view)
		_view_buttons[view].disabled = drone.flying
	%ControlButton.text = "鍵盤" if keyboard else "自動"
	%ControlButton.disabled = busy()
	%MapButton.disabled = not expedition.exploring or busy()
	%RestButton.visible = rest.active or not expedition.pavilion().is_empty() and not expedition.is_over()
	%RestButton.text = "離開涼亭" if rest.active else "進涼亭休息"
	%DroneButton.text = "降落" if drone.flying else "起飛"
	%DroneButton.disabled = expedition.is_over() or drone.returning() or not drone.flying and not expedition.at_summit()
	for pace: int in [Journey.Pace.SLOW, Journey.Pace.NORMAL, Journey.Pace.FAST]:
		_pace_buttons[pace].disabled = blocked or drone.flying
	for id: String in ["jacket", "raincoat"]:
		var button: Button = %JacketButton if id == "jacket" else %RaincoatButton
		button.disabled = not expedition.gear.has(id)
		button.set_pressed_no_signal(expedition.gear.worn[id])
	%Hut.visible = expedition.near_hut()
	%SleepButton.disabled = not expedition.can_sleep()
	%SleepButton.text = "過夜到 05:00" if expedition.hut_is_open() else "過夜(14:00 開放)"
	%EarlyButton.disabled = not expedition.can_wake_early()
	_update_condition()
	_update_ways()
	_update_sight(delta)
	%PeakNames.hidden_by_weather = not _hidden_reason().is_empty()
	%PeakNames.look(delta)
	_notice_left -= delta
	%Notice.modulate.a = move_toward(%Notice.modulate.a, 1.0 if _notice_left > 0.0 else 0.0, delta / FADE)
	%RouteBar.follow()
	_update_place_name(delta)


func _update_condition() -> void:
	var state := expedition.state
	var dangers := state.dangers()
	var notes := {"stamina": "", "temperature": "%.1f°C" % state.temperature, "sickness": "",
			"water": "剩 %d 公升" % expedition.gear.counts["water"], "energy": "剩 %d 份" % expedition.gear.counts["food"]}
	var levels := {"stamina": state.stamina, "temperature": (state.temperature - 33.0) * 25.0,
			"water": state.water, "energy": state.energy, "sickness": state.sickness}
	for id: String in _rows:
		var danger: bool = dangers.has(id)
		for part: Control in _rows[id]:
			part.visible = show_all or danger
			part.modulate = Color.WHITE
		_rows[id][1].value = levels[id]
		var text: String = notes[id]
		if danger:
			text = (text + " " + dangers[id]).strip_edges()
			_rows[id][2].add_theme_color_override("font_color", DANGER)
		else:
			_rows[id][2].remove_theme_color_override("font_color")
		_rows[id][2].text = text
	%Condition.visible = show_all or not dangers.is_empty()
	%Condition.reset_size()
	# 描述卡在狀態面板下方;狀態出現時往右讓開。
	%Card.position.x = SIDE + (%Condition.size.x + 16.0 if %Condition.visible else 0.0)


func _update_place_name(delta: float) -> void:
	var closest := NEAR
	var found := {}
	var places := journey.place_distances()
	for id: String in places:
		var place := journey.route.place(id)
		var gap := absf(places[id] - journey.distance)
		if gap <= closest:
			closest = gap
			found = place
	shown_place = found.get("id", "")
	if not found.is_empty():
		%PlaceName.text = found["name"]
		%PlaceKm.text = "%.1fK" % found["km"]
	var target := 0.0 if found.is_empty() or drone.flying else 1.0
	%PlaceTitle.modulate.a = move_toward(%PlaceTitle.modulate.a, target, delta / FADE)
