extends CanvasLayer
## 時間、海拔、天氣、狀態、路線條、步調與衣物按鈕、場景名稱、過夜、暫停與待援。

signal leave_confirmed

const NEAR := 60.0
const FADE := 0.4
const DANGER := Color(0.72, 0.22, 0.10)
const CONDITIONS := {"stamina": "體力", "temperature": "體溫", "water": "水分", "energy": "熱量", "sickness": "高山症"}

var expedition: Expedition
var journey: Journey
var show_all := false
var shown_place := ""

var _places := {}
var _pace_buttons := {}
var _resume_pace := Journey.Pace.NORMAL
var _rows := {}


func setup(trip: Expedition) -> void:
	expedition = trip
	journey = trip.journey
	_places = journey.place_distances()
	%RouteBar.setup(journey)
	_pace_buttons = {Journey.Pace.STOP: %StopButton, Journey.Pace.SLOW: %SlowButton,
			Journey.Pace.NORMAL: %NormalButton, Journey.Pace.FAST: %FastButton}
	for pace: int in _pace_buttons:
		_pace_buttons[pace].pressed.connect(set_pace.bind(pace))
	%TurnButton.pressed.connect(turn_around)
	%ResumeButton.pressed.connect(pause.bind(false))
	%LeaveButton.pressed.connect(_ask_leave.bind(true))
	%StayButton.pressed.connect(_ask_leave.bind(false))
	%ConfirmButton.pressed.connect(leave_confirmed.emit)
	%JacketButton.toggled.connect(_wear.bind("jacket"))
	%RaincoatButton.toggled.connect(_wear.bind("raincoat"))
	%SleepButton.pressed.connect(_sleep)
	%RescueButton.pressed.connect(leave_confirmed.emit)
	expedition.rescued.connect(_show_rescue)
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


func _wear(on: bool, id: String) -> void:
	expedition.wear(id, on)
	refresh(0.0)


func _sleep() -> void:
	expedition.sleep()
	var day := int(journey.clock / Expedition.DAY)
	if day < expedition.weather.forecast.size():
		var kinds: Array = expedition.weather.forecast[day]
		%HutForecast.text = "今日預報 上午%s 下午%s" % [Weather.NAMES[kinds[0]], Weather.NAMES[kinds[1]]]
		%HutForecast.visible = true
	refresh(0.0)


func _show_rescue(reason: String) -> void:
	%RescueText.text = "%s\n%s %.1fK" % [reason, clock_text(), journey.current()["km"]]
	%RescuePanel.visible = true
	%RescueButton.grab_focus()
	refresh(0.0)


func clock_text() -> String:
	var minutes := int(journey.clock)
	var day := minutes / Expedition.DAY
	var text := "%02d:%02d" % [minutes / 60 % 24, minutes % 60]
	return text if day == 0 else "第 %d 天 %s" % [day + 1, text]


func set_pace(pace: int) -> void:
	if pace != Journey.Pace.STOP:
		_resume_pace = pace
	expedition.set_pace(pace)
	refresh(0.0)


func turn_around() -> void:
	journey.turn_around()
	refresh(0.0)


func pause(paused: bool) -> void:
	get_tree().paused = paused
	%PausePanel.visible = paused
	_ask_leave(false)


func _ask_leave(asking: bool) -> void:
	%PauseRows.visible = not asking
	%ConfirmRows.visible = asking
	if %PausePanel.visible:
		(%StayButton if asking else %ResumeButton).grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not journey or expedition.is_over():
		return
	if event.is_action("ui_cancel"):
		pause(not get_tree().paused)
	elif get_tree().paused:
		return
	elif event.keycode == KEY_SPACE:
		set_pace(_resume_pace if journey.pace == Journey.Pace.STOP else Journey.Pace.STOP)
	elif event.keycode == KEY_1:
		set_pace(Journey.Pace.SLOW)
	elif event.keycode == KEY_2:
		set_pace(Journey.Pace.NORMAL)
	elif event.keycode == KEY_3:
		set_pace(Journey.Pace.FAST)
	elif event.keycode == KEY_TAB:
		show_all = not show_all
		refresh(0.0)
	elif event.keycode == KEY_R:
		turn_around()
	else:
		return
	get_viewport().set_input_as_handled()


func refresh(delta: float) -> void:
	var here := journey.current()
	%Clock.text = clock_text()
	%WeatherName.text = Weather.NAMES[expedition.current_weather()]
	%Elevation.text = "%d m" % roundi(here["position"].y)
	for pace: int in _pace_buttons:
		_pace_buttons[pace].set_pressed_no_signal(pace == journey.pace)
	var blocked := journey.at_end() or expedition.state.exhausted or expedition.is_over()
	for pace: int in [Journey.Pace.SLOW, Journey.Pace.NORMAL, Journey.Pace.FAST]:
		_pace_buttons[pace].disabled = blocked
	for id: String in ["jacket", "raincoat"]:
		var button: Button = %JacketButton if id == "jacket" else %RaincoatButton
		button.disabled = not expedition.gear.has(id)
		button.set_pressed_no_signal(expedition.gear.worn[id])
	%Hut.visible = expedition.near_hut()
	%SleepButton.disabled = not expedition.can_sleep()
	%SleepButton.text = "過夜" if expedition.hut_is_open() else "過夜(14:00 開放)"
	_update_condition()
	%RouteBar.queue_redraw()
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


func _update_place_name(delta: float) -> void:
	var closest := NEAR
	var found := {}
	for place: Dictionary in journey.route.places:
		var gap := absf(_places[place["id"]] - journey.distance)
		if gap <= closest:
			closest = gap
			found = place
	shown_place = found.get("id", "")
	if not found.is_empty():
		%PlaceName.text = found["name"]
		%PlaceKm.text = "%.1fK" % found["km"]
	var target := 0.0 if found.is_empty() else 1.0
	%PlaceTitle.modulate.a = move_toward(%PlaceTitle.modulate.a, target, delta / FADE)
