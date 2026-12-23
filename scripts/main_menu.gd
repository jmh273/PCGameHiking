extends Node3D


func _ready() -> void:
	%Version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	%StartButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/trail_game.tscn"))
	%CreditsButton.pressed.connect(_show_credits.bind(true))
	%QuitButton.pressed.connect(get_tree().quit)
	%CreditsPage.closed.connect(_show_credits.bind(false))
	%StartButton.grab_focus()


func _show_credits(shown: bool) -> void:
	%CreditsPage.visible = shown
	%Menu.visible = not shown
	if not shown:
		%CreditsButton.grab_focus()
