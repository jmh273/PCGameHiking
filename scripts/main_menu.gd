extends Node


func _ready() -> void:
	%Version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	%StartButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/prepare.tscn"))
	%CreditsButton.pressed.connect(_show_credits.bind(true))
	%QualityButton.text = Quality.label()
	%QualityButton.pressed.connect(_switch_quality)
	%QuitButton.pressed.connect(get_tree().quit)
	%CreditsPage.closed.connect(_show_credits.bind(false))
	%StartButton.grab_focus()


func _switch_quality() -> void:
	Quality.set_high(not Quality.is_high())
	%QualityButton.text = Quality.label()


func _show_credits(shown: bool) -> void:
	%CreditsPage.visible = shown
	%Menu.visible = not shown
	if not shown:
		%CreditsButton.grab_focus()
