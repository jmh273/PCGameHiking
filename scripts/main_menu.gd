extends Node


func _ready() -> void:
	%Version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	%StartButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/prepare.tscn"))
	%ExploreButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/explore.tscn"))
	%CreditsButton.pressed.connect(_show_page.bind(%CreditsPage, true, %CreditsButton))
	%JournalButton.pressed.connect(_show_page.bind(%JournalPage, true, %JournalButton))
	%JournalPage.closed.connect(_show_page.bind(%JournalPage, false, %JournalButton))
	%QualityButton.text = Quality.label()
	%QualityButton.pressed.connect(_switch_quality)
	%QuitButton.pressed.connect(get_tree().quit)
	%CreditsPage.closed.connect(_show_page.bind(%CreditsPage, false, %CreditsButton))
	%StartButton.grab_focus()


func _switch_quality() -> void:
	Quality.set_high(not Quality.is_high())
	%QualityButton.text = Quality.label()


func _show_page(page: Control, shown: bool, button: Button) -> void:
	page.visible = shown
	%Menu.visible = not shown
	if not shown:
		button.grab_focus()
