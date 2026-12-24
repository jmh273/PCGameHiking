extends Node


func _ready() -> void:
	%Version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	%StartButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/prepare.tscn"))
	%ExploreButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/explore.tscn"))
	%CreditsButton.pressed.connect(_show_page.bind(%CreditsPage, true, %CreditsButton))
	%JournalButton.pressed.connect(_show_page.bind(%JournalPage, true, %JournalButton))
	%JournalPage.closed.connect(_show_page.bind(%JournalPage, false, %JournalButton))
	%SettingsButton.pressed.connect(_show_page.bind(%SettingsPage, true, %SettingsButton))
	%SettingsPage.closed.connect(_show_page.bind(%SettingsPage, false, %SettingsButton))
	%QuitButton.pressed.connect(get_tree().quit)
	%CreditsPage.closed.connect(_show_page.bind(%CreditsPage, false, %CreditsButton))
	%StartButton.grab_focus()


func _show_page(page: Control, shown: bool, button: Button) -> void:
	page.visible = shown
	%Menu.visible = not shown
	if not shown:
		button.grab_focus()
