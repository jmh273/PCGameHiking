extends Node


func _ready() -> void:
	%Version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	TripSetup.touring = false
	%StartButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/prepare.tscn"))
	%ExploreButton.pressed.connect(get_tree().change_scene_to_file.bind("res://scenes/explore.tscn"))
	%TourButton.pressed.connect(_tour)
	%CreditsButton.pressed.connect(_show_page.bind(%CreditsPage, true, %CreditsButton))
	%JournalButton.pressed.connect(_show_page.bind(%JournalPage, true, %JournalButton))
	%JournalPage.closed.connect(_show_page.bind(%JournalPage, false, %JournalButton))
	%SettingsButton.pressed.connect(_show_page.bind(%SettingsPage, true, %SettingsButton))
	%SettingsPage.closed.connect(_show_page.bind(%SettingsPage, false, %SettingsButton))
	%QuitButton.pressed.connect(get_tree().quit)
	%CreditsPage.closed.connect(_show_page.bind(%CreditsPage, false, %CreditsButton))
	%StartButton.grab_focus()
	_show_device()


func _process(_delta: float) -> void:
	_show_device()


func _show_device() -> void:
	%DeviceState.text = %SettingsPage.device_state()
	%Device.visible = not %DeviceState.text.is_empty()


func _tour() -> void:
	TripSetup.touring = true
	get_tree().change_scene_to_file("res://scenes/explore.tscn")


func _show_page(page: Control, shown: bool, button: Button) -> void:
	page.visible = shown
	%Menu.visible = not shown
	if not shown:
		button.grab_focus()
