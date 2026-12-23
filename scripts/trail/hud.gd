extends CanvasLayer
## 時間、海拔、路線條、步調按鈕、場景名稱與暫停選單。

signal leave_confirmed

const NEAR := 60.0
const FADE := 0.4

var journey: Journey
var shown_place := ""

var _places := {}
var _pace_buttons := {}
var _resume_pace := Journey.Pace.NORMAL


func setup(trip: Journey) -> void:
	journey = trip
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
	refresh(0.0)


func set_pace(pace: int) -> void:
	if pace != Journey.Pace.STOP:
		_resume_pace = pace
		if journey.at_end():
			pace = Journey.Pace.STOP
	journey.pace = pace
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
	if not event.is_pressed() or event.is_echo() or not journey:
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
	elif event.keycode == KEY_R:
		turn_around()
	else:
		return
	get_viewport().set_input_as_handled()


func refresh(delta: float) -> void:
	var here := journey.current()
	var minutes := int(journey.clock)
	%Clock.text = "%02d:%02d" % [minutes / 60 % 24, minutes % 60]
	%Elevation.text = "%d m" % roundi(here["position"].y)
	for pace: int in _pace_buttons:
		_pace_buttons[pace].set_pressed_no_signal(pace == journey.pace)
	var blocked := journey.at_end()
	for pace: int in [Journey.Pace.SLOW, Journey.Pace.NORMAL, Journey.Pace.FAST]:
		_pace_buttons[pace].disabled = blocked
	%RouteBar.queue_redraw()
	_update_place_name(delta)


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
