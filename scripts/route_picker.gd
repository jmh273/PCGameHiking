class_name RoutePicker
extends VBoxContainer
## 選要走的路線:每條一顆按鈕,選中的反白。選擇存在 TripSetup.mountain。

signal changed

var _group := ButtonGroup.new()


func _ready() -> void:
	for id: String in Mountains.ALL:
		var button := Button.new()
		button.name = id
		button.text = Mountains.ALL[id]
		button.toggle_mode = true
		button.button_group = _group
		button.theme_type_variation = "StepButton"
		button.custom_minimum_size.y = 46
		button.button_pressed = id == TripSetup.mountain
		button.pressed.connect(_choose.bind(id))
		add_child(button)


func _choose(id: String) -> void:
	if id != TripSetup.mountain:
		TripSetup.mountain = id
		changed.emit()


## 途中不能換路線。
func lock() -> void:
	for button: Button in get_children():
		button.disabled = true
