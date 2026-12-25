extends Control
## 行前準備:兩天預報、裝備與總重同時可見。

const DAYS := ["第 1 天", "第 2 天"]
const HALVES := ["上午", "下午"]

var _rows := {}
## 選到的路線未完成的行程;沒有時為空的。
var _saved := {}


func _ready() -> void:
	TripSetup.renew(randi())
	%BackButton.pressed.connect(_back)
	%GoButton.pressed.connect(_ask)
	%ContinueButton.pressed.connect(_continue)
	%ReplaceButton.pressed.connect(_go)
	%KeepButton.pressed.connect(_show_saved)
	%RoutePicker.changed.connect(_show_saved)
	_show_saved()
	for day in Weather.DAYS:
		for half in 2:
			_add_label(%Forecast, DAYS[day] + HALVES[half])
			_add_label(%Forecast, Weather.NAMES[TripSetup.weather.forecast[day][half]])
	if not TripSetup.gear:
		%Weight.text = "找不到裝備資料,請重新解壓縮遊戲"
		%GoButton.disabled = true
		return
	for item: Dictionary in TripSetup.gear.items:
		_add_item(item)
	_refresh()
	(%GoButton if _saved.is_empty() else %ContinueButton).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func change(id: String, amount: int) -> void:
	TripSetup.gear.change(id, amount)
	_refresh()


func _add_item(item: Dictionary) -> void:
	var id: String = item["id"]
	var name_label := _add_label(%Items, item["name"])
	name_label.custom_minimum_size.x = 130
	var note := _add_label(%Items, item["note"])
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.add_theme_font_size_override("font_size", 17)
	_add_label(%Items, "%.1f 公斤" % item["kg"])
	var minus := _add_button("−", change.bind(id, -1))
	var count := _add_label(%Items, "0")
	count.custom_minimum_size.x = 24
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := _add_button("+", change.bind(id, 1))
	_rows[id] = {"minus": minus, "count": count, "plus": plus}


func _add_label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _add_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = "StepButton"
	button.pressed.connect(action)
	%Items.add_child(button)
	return button


func row(id: String) -> Dictionary:
	return _rows[id]


func _refresh() -> void:
	var gear := TripSetup.gear
	for id: String in _rows:
		_rows[id]["count"].text = str(gear.counts[id])
		_rows[id]["minus"].disabled = gear.counts[id] == 0
		_rows[id]["plus"].disabled = not gear.can_add(id)
	%Weight.text = "%.1f / %.1f 公斤" % [gear.weight(), gear.limit]


## 每條路線各有一份暫存,換路線時跟著換。
func _show_saved() -> void:
	_saved = TripSave.read(TripSetup.mountain)
	%Saved.visible = not _saved.is_empty()
	%GoButton.disabled = TripSetup.mountain.is_empty() or not TripSetup.gear
	%Buttons.visible = true
	%Replace.visible = false
	if not _saved.is_empty():
		%SavedAt.text = "%s\n%s" % [_saved["clock"], _saved["km"]]


## 重新出發會蓋掉這條路線的暫存,先確認。
func _ask() -> void:
	if _saved.is_empty():
		_go()
		return
	%Saved.visible = false
	%Buttons.visible = false
	%Replace.visible = true
	%KeepButton.grab_focus()


func _continue() -> void:
	TripSetup.resume(_saved)
	get_tree().change_scene_to_file("res://scenes/trail_game.tscn")


func _go() -> void:
	TripSave.erase(TripSetup.mountain)
	TripSetup.remember()
	get_tree().change_scene_to_file("res://scenes/trail_game.tscn")


func _back() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
