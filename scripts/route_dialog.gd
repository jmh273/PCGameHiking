class_name RouteDialog
extends CanvasLayer
## 蓋在畫面上的確認框。yes 為空時只有「返回」。

signal answered(agreed: bool)

var _page: Control
var _before: Control


static func ask(page: Control, text: String, yes := "") -> RouteDialog:
	var dialog := RouteDialog.new()
	dialog.layer = 50
	dialog._page = page
	dialog._before = page.get_viewport().gui_get_focus_owner()
	page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED   # 按鍵不會動到底下的按鈕
	page.add_child(dialog)
	dialog._build(text, yes)
	return dialog


func _build(text: String, yes: String) -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.13, 0.25, 0.23, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 24)
	panel.add_child(rows)
	var label := Label.new()
	label.name = "Text"
	label.text = text
	label.custom_minimum_size.x = 420
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	rows.add_child(buttons)
	if not yes.is_empty():
		_add_button(buttons, "Yes", yes, true)
	_add_button(buttons, "No", "取消" if not yes.is_empty() else "返回", false).grab_focus()


func _add_button(parent: Node, id: String, text: String, agreed: bool) -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.pressed.connect(close.bind(agreed))
	parent.add_child(button)
	return button


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close(false)


func close(agreed: bool) -> void:
	if is_queued_for_deletion():
		return
	_page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_before) and _before.is_inside_tree():
		_before.grab_focus()
	queue_free()
	answered.emit(agreed)
