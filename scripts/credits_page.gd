extends Control

signal closed


func _ready() -> void:
	%BackButton.pressed.connect(closed.emit)
	visibility_changed.connect(_focus_back)
	show_entries(Credits.load_entries())


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func show_entries(entries: Array) -> void:
	for child in %List.get_children():
		child.free()
	for entry: Dictionary in entries:
		var label := Label.new()
		label.text = "%s\n%s\n%s\n%s" % [entry["name"], entry["author"], entry["license"], entry["source"]]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		%List.add_child(label)


func _focus_back() -> void:
	if is_visible_in_tree():
		%BackButton.grab_focus()
