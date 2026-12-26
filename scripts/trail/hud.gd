extends CanvasLayer
## 時間、海拔、天氣、狀態、路線條、右側的按鈕、場景名稱、岔路與撤退、過夜、涼亭休息、沿途風光、辨山、拍照、暫停與結算。

signal leave_confirmed
## 掉頭後,行進方向由介面改變。
signal turned
signal view_chosen(view: int)
## 選好要去的方向,由步道場景帶著走。
signal walk_called
signal drone_called
signal rest_called
## 在途中的地圖上選了別的地點。
signal place_picked(line: String, distance: float)
## 開關前方路線。
signal guide_toggled(on: bool)

const NEAR := 60.0
const FADE := 0.4
const SIDE := 24.0
## 短訊息停留的秒數。
const NOTICE := 2.5
## 元氣一次增加這麼多以上才顯示數字。
const GAIN := 2.0
## 風光卡片停留的秒數,以及到下一張之間的間隔。
const CARD_LASTS := 12.0
const CARD_GAP := 3.0
## 風光卡片的照片高度;下方換成高度圖時改矮,才不會頂到左上角的時間。
const PHOTO_HEIGHT := 164.0
const PHOTO_LOW := 56.0
const EXPLORE := preload("res://scenes/explore.tscn")
const DANGER := Color(0.72, 0.22, 0.10)
const FLIGHT := {Weather.Kind.FOG: "霧太濃", Weather.Kind.RAIN: "下雨", Weather.Kind.GALE: "風太大"}
const CONDITIONS := {"stamina": "體力", "temperature": "體溫", "water": "水分", "energy": "熱量", "sickness": "高山症"}

## 岔路附近的支線提示顯示幾秒。
const OFFER_LASTS := 8.0

var expedition: Expedition
var journey: Journey
var show_all := false
var drone: Drone
## 手錶的步頻;沒連過手錶時不顯示。
var steps: StepInput
## 用前進鍵點出的步頻。
var tempo: KeyTempo
var rest: RestStop
## 健身模式的運動紀錄。
var workout := Workout.new()
var shown_place := ""

var _view_buttons := {}
var _view: int = CameraRig.View.FOLLOW
var _rows := {}
var _shown_ways := ""
## 正在提示的支線,以及還要顯示幾秒。
var _offer := ""
var _offer_left := 0.0
var _sights: Sightings
## 這一趟新加進日誌的數量。
var _found := 0
## 健身紀錄已經存進日誌。
var _recorded := false
var _card_left := 0.0
var _card_wait := 0.0
var _map: Control
var _notice_left := 0.0
## 還沒走過,一直提示怎麼前進。
var _hinting := false
## 在山屋過夜後拿到當天的預報。
var _forecast_known := false
## 上次顯示的元氣,以及變化數字還要顯示幾秒。
var _vitality := -1.0
var _gain_left := 0.0


func setup(trip: Expedition, sights: Sightings, terrain: TerrainData, flyer: Drone, rest_stop: RestStop) -> void:
	drone = flyer
	rest = rest_stop
	_sights = sights
	expedition = trip
	journey = trip.journey
	%RouteBar.setup(journey)
	%RouteBar.pickable = trip.exploring
	%RouteBar.picked.connect(_pick_on_bar)
	%RouteChart.setup(journey)
	%RouteChart.pickable = trip.exploring
	%RouteChart.picked.connect(_pick_on_chart)
	%ChartButton.toggled.connect(_show_chart)
	%ChartButton.set_pressed_no_signal(Preferences.read("chart", false))
	_fit_bottom()
	%PeakNames.setup(terrain, journey.route.peaks)
	%TurnButton.pressed.connect(turn_around)
	%ResumeButton.pressed.connect(pause.bind(false))
	%LeaveButton.pressed.connect(_finish)
	%LeaveButton.text = "結束運動" if trip.exploring else "儲存並回主選單"
	%ExitButton.pressed.connect(_finish)
	%ExitButton.text = "結束運動" if trip.exploring else "儲存離開"
	%JacketButton.toggled.connect(_wear.bind("jacket"))
	%RaincoatButton.toggled.connect(_wear.bind("raincoat"))
	%SleepButton.pressed.connect(_sleep.bind(false))
	%EarlyButton.pressed.connect(_sleep.bind(true))
	%RestButton.pressed.connect(take_rest)
	%EatButton.pressed.connect(_eat)
	%MapButton.pressed.connect(open_map)
	%CardButton.pressed.connect(close_card)
	%PeaksButton.toggled.connect(_show_peaks)
	%PhotoButton.pressed.connect(take_photo)
	%GuideButton.toggled.connect(_show_guide)
	%GuideButton.set_pressed_no_signal(Preferences.read("guide", false))
	guide_toggled.emit(%GuideButton.button_pressed)
	%SummaryButton.pressed.connect(leave_confirmed.emit)
	_view_buttons = {CameraRig.View.POV: %PovButton, CameraRig.View.FOLLOW: %FollowButton, CameraRig.View.DRONE: %HighButton}
	for view: int in _view_buttons:
		_view_buttons[view].pressed.connect(choose_view.bind(view))
	%DroneButton.pressed.connect(call_drone)
	_view = Preferences.read("view", CameraRig.View.FOLLOW)
	if not _view_buttons.has(_view):
		_view = CameraRig.View.FOLLOW
	view_chosen.emit(_view)
	%RetreatButton.toggled.connect(_ask_retreat)
	expedition.finished.connect(_show_summary)
	for id: String in CONDITIONS:
		_rows[id] = _condition_row(CONDITIONS[id])
	notify_player("按住 W 前進,點下方路線可換位置" if trip.exploring else "按住 W 前進")
	_notice_left = INF
	_hinting = true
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


## 空拍機在飛,或角色正在休息;這時不能走動。
func busy() -> bool:
	return drone.flying or rest.active


func choose_view(view: int) -> void:
	if not drone.flying:
		_view = view
		Preferences.write("view", view)
		view_chosen.emit(view)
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
		%RetreatButton.set_pressed_no_signal(false)
		expedition.set_pace(Journey.Pace.STOP)
		drone_called.emit()
	refresh(0.0)


## 空拍機不能飛的原因;可以飛時為空字串。
func grounded_reason() -> String:
	return "天黑" if Weather.is_dark(journey.clock) else FLIGHT.get(expedition.current_weather(), "")


## 走到附近的休息點坐下,或起來走回步道。
func take_rest() -> void:
	if rest.active:
		rest.leave()
	elif not expedition.rest_place().is_empty() and not busy() and not expedition.is_over():
		%RetreatButton.set_pressed_no_signal(false)
		expedition.set_pace(Journey.Pace.STOP)
		rest_called.emit()
	refresh(0.0)


func _eat() -> void:
	expedition.eat()
	refresh(0.0)


## 健身模式:打開地圖改選地點,期間暫停。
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


## 健身模式:點路線條直接換到這條線上的另一處。
func _pick_on_bar(distance: float) -> void:
	if not busy():
		_jump(journey.line, distance)


## 健身模式:高度圖上的支線也能直接點。
func _pick_on_chart(line: String, distance: float) -> void:
	if not busy():
		_jump(line, distance)


func _show_chart(on: bool) -> void:
	Preferences.write("chart", on)
	refresh(0.0)


## 下方換成路線條或高度圖,其他面板跟著讓開。
func _fit_bottom() -> void:
	var tall: bool = %ChartButton.button_pressed
	%RouteChart.visible = tall
	%RouteBar.visible = not tall
	%CardPhoto.custom_minimum_size.y = PHOTO_LOW if tall else PHOTO_HEIGHT
	# 手錶面板佔掉右上角時,右側按鈕會排到底;高度圖讓到按鈕左邊。
	var beside: bool = tall and %Watch.visible
	$Bottom.add_theme_constant_override("margin_right", 234 if beside else 24)
	var clear := int(_bottom_height()) + 18
	$Tools.add_theme_constant_override("margin_bottom", 24 if beside else clear)
	$Side.add_theme_constant_override("margin_bottom", clear)
	%Notice.offset_bottom = -_bottom_height() - 56.0
	%Notice.offset_top = %Notice.offset_bottom - 32.0


## 下方面板的上緣離畫面下緣的距離。
func _bottom_height() -> float:
	return 24.0 + %BarPanel.get_combined_minimum_size().y


func _move_to(line: String, distance: float) -> void:
	close_map()
	_jump(line, distance)


func _jump(line: String, distance: float) -> void:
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
		_forecast_known = true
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
	expedition.enjoy(sight["id"])
	var first := Journal.see(sight["id"])
	_found += int(first)
	%CardPhoto.texture = Sights.photo(journey.route.id, sight["id"])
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


func _show_guide(on: bool) -> void:
	Preferences.write("guide", on)
	guide_toggled.emit(on)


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
	guide_toggled.emit(false)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	visible = true
	guide_toggled.emit(%GuideButton.button_pressed)
	%PhotoButton.disabled = false
	notify_player("已拍下照片" if Journal.add_photo(image) else "照片沒有存成功,請確認磁碟空間")


func notify_player(text: String) -> void:
	%Notice.text = text
	%Notice.modulate.a = 1.0
	_notice_left = NOTICE
	_hinting = false


## 離開;健身模式先顯示運動紀錄,走不到一分鐘就直接離開。
func _finish() -> void:
	if not expedition.exploring or not workout.worth_keeping():
		leave_confirmed.emit()
		return
	record_workout()
	get_tree().paused = true
	%PausePanel.visible = false
	close_card()
	var done := workout.summary()
	var rows := [["運動時間", "%d 分" % done["minutes"]]]
	if done["steps"] > 0:
		rows.append_array([["步數", "%d 步" % done["steps"]], ["踏步距離", "%.2f km" % (done["steps"] * StepInput.STRIDE / 1000.0)],
				["平均步頻", str(done["cadence"])]])
	if done["heart"] > 0:
		rows.append(["平均心率", str(done["heart"])])
	rows.append_array([["步道距離", "%.1f km" % (done["distance"] / 1000.0)], ["步道爬升", "%d m" % done["climbed"]]])
	%SummaryTitle.text = "運動紀錄"
	%SummaryReason.visible = false
	%SummaryScore.visible = false
	%SummaryFound.text = "新發現 %d 處風光" % _found
	%SummaryFound.visible = _found > 0
	%Timeline.get_parent().visible = false
	for child in %SummaryParts.get_children():
		child.free()
	for row: Array in rows:
		_add_text(%SummaryParts, row[0])
		_add_text(%SummaryParts, row[1])
	%Summary.visible = true
	%SummaryButton.grab_focus()


## 存進日誌,只存一次。
func record_workout() -> void:
	if _recorded or not expedition.exploring or not workout.worth_keeping():
		return
	_recorded = true
	Journal.add_workout(Mountains.title(journey.route.id), workout.summary())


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
	if not _still_offered(detours, at_fork):
		detours = []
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


## 岔路附近的支線只提示一段時間;離開岔路後重新計時。要再選時走回岔路。
func _still_offered(detours: Array, at_fork: bool) -> bool:
	var ids := "+".join(detours.map(func(way: Dictionary) -> String: return way["place"]["id"]))
	if at_fork or ids != _offer:
		_offer = ids
		_offer_left = OFFER_LASTS
	return _offer_left > 0.0


## 一個方向:名稱、里程與預估時間(minutes 為正常步調,換算成玩家的步調)。支線以醒目的顏色標示。
func _add_way(place: Dictionary, km: float, minutes: float, action: Callable, side := false) -> void:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = "%s  %.1fK  %s" % [place["name"], km, duration(minutes * Journey.PACE_FACTOR[Journey.PLAYER_PACE])]
	button.pressed.connect(action)
	if side:
		button.text = ("登上" if place.get("peak", false) else "前往") + button.text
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
	_walk()


func _detour(place_id: String) -> void:
	expedition.detour(place_id)
	_walk()


func _walk() -> void:
	walk_called.emit()
	refresh(0.0)


func _ask_retreat(_on: bool) -> void:
	_shown_ways = ""
	refresh(0.0)


func _retreat(place_id: String) -> void:
	%RetreatButton.set_pressed_no_signal(false)
	expedition.retreat(place_id)
	_walk()


func clock_text(clock := journey.clock) -> String:
	var minutes := int(clock)
	var day := minutes / Expedition.DAY
	var text := "%02d:%02d" % [minutes / 60 % 24, minutes % 60]
	return text if day == 0 else "第 %d 天 %s" % [day + 1, text]


func turn_around() -> void:
	if busy():
		return
	journey.turn_around()
	turned.emit()
	refresh(0.0)


func pause(paused: bool) -> void:
	get_tree().paused = paused
	%PausePanel.visible = paused
	if paused:
		%ResumeButton.grab_focus()


## 暫存用:這一趟看過的風光與新發現的數量。
func snapshot() -> Dictionary:
	return {"seen": Array(_sights.seen), "found": _found}


func restore(data: Dictionary) -> void:
	_sights.seen.assign(data["seen"])
	_found = data["found"]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not journey or expedition.is_over() or _recorded:
		return
	if _map:
		if not event.is_action("ui_cancel"):
			return
		close_map()
	elif event.is_action("ui_cancel"):
		pause(not get_tree().paused)
	elif get_tree().paused:
		return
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
	elif event.keycode == KEY_L:
		%GuideButton.button_pressed = not %GuideButton.button_pressed
	elif event.keycode == KEY_H:
		%ChartButton.button_pressed = not %ChartButton.button_pressed
	elif event.keycode == KEY_P:
		take_photo()
	elif event.keycode == KEY_C:
		choose_view((_view + 1) % _view_buttons.size())
	elif event.keycode == KEY_F:
		call_drone()
	else:
		return
	get_viewport().set_input_as_handled()


## 右上角:手錶的數據。左上角則是步道上的時間、海拔、里程與天氣。
func _show_steps() -> void:
	%Watch.visible = steps != null and (steps.connected or steps.taken > 0.0 or not steps.trouble().is_empty())
	# 右側按鈕讓到手錶面板的下方。
	$Tools.add_theme_constant_override("margin_top", 24 + (int(%Watch.size.y) + 10 if %Watch.visible else 0))
	if not %Watch.visible:
		return
	%Trouble.text = steps.trouble()
	%Trouble.visible = not %Trouble.text.is_empty()
	%Cadence.visible = steps.connected
	%Heart.visible = steps.connected and not steps.phone   # 手機沒有心率
	%Tempo.visible = steps.connected
	%Heart.text = "心率 %d" % steps.heart if steps.heart > 0 else ""
	%Cadence.text = "步頻 %d" % roundi(steps.cadence)
	%Tempo.text = "配速 " + steps.tempo() if not steps.tempo().is_empty() else ""
	%Walked.text = "距離 %.2f km" % steps.kilometers()


func refresh(delta: float) -> void:
	_offer_left -= delta
	var here := journey.current()
	%Clock.text = clock_text()
	%WeatherName.text = Weather.NAMES[expedition.current_weather()]
	%Elevation.text = "%d m" % roundi(here["position"].y)
	%Km.text = "%.1fK" % journey.route.shown_km(journey.line, here["km"])
	_show_steps()
	_fit_bottom()
	var tapped := tempo != null and tempo.cadence > 0.0
	%KeyCadence.visible = tapped
	if tapped:
		%KeyCadence.text = "步頻 %d" % roundi(tempo.cadence)
	%TurnButton.disabled = busy()
	for view: int in _view_buttons:
		_view_buttons[view].set_pressed_no_signal(view == _view)
		_view_buttons[view].disabled = drone.flying
	%MapButton.disabled = not expedition.exploring or busy()
	_update_rest()
	_update_vitality(delta)
	%DroneButton.text = "降落" if drone.flying else "起飛"
	%DroneButton.disabled = expedition.is_over() or drone.returning() or not drone.flying and not expedition.at_summit()
	for id: String in ["jacket", "raincoat"]:
		var button: Button = %JacketButton if id == "jacket" else %RaincoatButton
		button.disabled = not expedition.gear.has(id)
		button.set_pressed_no_signal(expedition.gear.worn[id])
	for part: Control in [%SleepButton, %EarlyButton]:
		part.visible = expedition.near_hut()
	%HutForecast.visible = _forecast_known and expedition.near_hut()
	%SleepButton.disabled = not expedition.can_sleep()
	%SleepButton.text = "過夜到 05:00" if expedition.hut_is_open() else "過夜(14:00 開放)"
	%EarlyButton.disabled = not expedition.can_wake_early()
	_update_condition()
	_update_ways()
	_update_sight(delta)
	%PeakNames.hidden_by_weather = not _hidden_reason().is_empty()
	%PeakNames.look(delta)
	if _hinting and journey.pace != Journey.Pace.STOP:
		_hinting = false
		_notice_left = 0.0
	_notice_left -= delta
	%Notice.modulate.a = move_toward(%Notice.modulate.a, 1.0 if _notice_left > 0.0 else 0.0, delta / FADE)
	%RouteBar.follow()
	%RouteChart.follow()
	_update_place_name(delta)


## 休息、吃東西;兩者只在能休息的地方出現。
func _update_rest() -> void:
	var place := expedition.rest_place()
	%RestButton.visible = rest.active or not place.is_empty() and not expedition.is_over()
	%RestButton.text = "起來繼續走" if rest.active else "坐下休息"
	%EatButton.visible = rest.active
	%EatButton.disabled = not expedition.can_eat()
	%EatButton.text = "吃東西" if expedition.exploring else "吃行動糧(剩 %d)" % expedition.gear.counts["food"]


## 左上角的元氣:一次增加一截時顯示增加多少,偏低時說明該做什麼。
func _update_vitality(delta: float) -> void:
	var now := expedition.vitality.value
	var gain := now - _vitality
	if _vitality >= 0.0 and gain >= GAIN:
		%VitalityNote.text = "+%d" % roundi(gain)
		_gain_left = NOTICE
	_vitality = now
	_gain_left -= delta
	var low := now < Vitality.LOW and not rest.active   # 已經坐下就不必再提醒
	%Vitality.value = now
	%VitalityValue.text = str(roundi(now))
	%VitalityNote.visible = _gain_left > 0.0 or low
	if _gain_left <= 0.0 and low:
		%VitalityNote.text = "找地方坐下休息"
		if now <= 0.0 and not expedition.exploring:
			%VitalityNote.text = "再 %d 分鐘不休息就要待援" % ceili(Vitality.LAST - expedition.vitality.empty)
	for part: Label in [%VitalityValue, %VitalityNote]:
		if low and _gain_left <= 0.0:
			part.add_theme_color_override("font_color", DANGER)
		else:
			part.remove_theme_color_override("font_color")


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
	# 文字換行後高度會變;底部固定在路線條上方。
	%Card.reset_size()
	%Card.position.y = get_viewport().get_visible_rect().size.y - _bottom_height() - 20.0 - %Card.size.y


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
		%PlaceKm.text = "%.1fK" % journey.route.shown_km(journey.line, found["km"])
	var target := 0.0 if found.is_empty() or drone.flying else 1.0
	%PlaceTitle.modulate.a = move_toward(%PlaceTitle.modulate.a, target, delta / FADE)
