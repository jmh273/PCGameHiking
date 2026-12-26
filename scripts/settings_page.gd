extends Control
## 設定頁。每項一列:名稱、選項、狀態;狀態只在有話要說時出現。

signal closed


func _ready() -> void:
	%BackButton.pressed.connect(closed.emit)
	visibility_changed.connect(_focus_back)
	_choices({"": %StepsOff, "watch": %StepsWatch, "phone": %StepsPhone}, _set_device)
	_choices({false: %QualityLow, true: %QualityHigh}, Quality.set_high)
	(%QualityHigh if Quality.is_high() else %QualityLow).set_pressed_no_signal(true)
	_show_steps()


## 幾選一的按鈕:{值: 按鈕},選中的反白,按下時以該值呼叫 action。
func _choices(buttons: Dictionary, action: Callable) -> void:
	var group := ButtonGroup.new()
	for value: Variant in buttons:
		buttons[value].button_group = group
		buttons[value].pressed.connect(action.bind(value))


func _process(_delta: float) -> void:
	_show_steps()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _focus_back() -> void:
	if is_visible_in_tree():
		%BackButton.grab_focus()


## 程式沒有執行起來時,再按一次會重試。
func _set_device(device: String) -> void:
	if device.is_empty():
		WatchLink.stop()
	elif device != WatchLink.device or not WatchLink.running():
		WatchLink.start(device)
	_show_steps()


func _show_steps() -> void:
	var chosen: Button = {"": %StepsOff, "watch": %StepsWatch, "phone": %StepsPhone}[WatchLink.device]
	for button: Button in [%StepsOff, %StepsWatch, %StepsPhone]:
		button.set_pressed_no_signal(button == chosen)
	%StepsState.text = _steps_state()
	%PhoneGuide.visible = WatchLink.device == "phone" and not %Steps.connected   # 連上了就不必再教下載


## 主選單用的一行狀態,例如「手錶已連線」;沒選裝置時為空的。
func device_state() -> String:
	var state := _steps_state()
	if state.is_empty() or state.begins_with("電腦"):
		return state
	return ("手機" if WatchLink.device == "phone" else "手錶") + state


func _steps_state() -> String:
	var steps: StepInput = %Steps
	if WatchLink.device.is_empty():
		return ""
	if not WatchLink.running():
		return "未啟動:連線程式無法執行,請重新解壓縮遊戲"
	if steps.connected:
		return "已連線"
	if steps.seeking and not steps.bluetooth:
		return "電腦的藍牙無法使用"
	if WatchLink.device == "phone":
		return "連線中:請在手機的「行山計步」按「開始」"
	if steps.seeking and steps.tries >= StepInput.HELP_AFTER:
		return "連線中:請在手錶上重新進入虛擬跑步,並關閉手機藍牙"
	return "連線中:請在手錶上開啟虛擬跑步"
