extends Node

const DEVICE_HINT := "到「設定」連接手錶或手機,原地踏步就能前進"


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
	%Device.grow_horizontal = Control.GROW_DIRECTION_END   # 寫在場景檔會在匯出時遺失,打包版就往左長、蓋住「設定」
	%StartButton.grab_focus()
	_show_device()


func _process(_delta: float) -> void:
	_show_device()


## 「設定」旁的一行:選了踏步裝置時為連線狀態,沒選時引導玩家去設定。
func _show_device() -> void:
	var state: String = %SettingsPage.device_state()
	%DeviceState.text = DEVICE_HINT if state.is_empty() else state


func _tour() -> void:
	TripSetup.touring = true
	get_tree().change_scene_to_file("res://scenes/explore.tscn")


func _show_page(page: Control, shown: bool, button: Button) -> void:
	page.visible = shown
	%Menu.visible = not shown
	if not shown:
		button.grab_focus()
