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
	%WatchButton.pressed.connect(_switch_watch)
	_show_watch()
	%QuitButton.pressed.connect(get_tree().quit)
	%CreditsPage.closed.connect(_show_page.bind(%CreditsPage, false, %CreditsButton))
	%StartButton.grab_focus()


func _process(_delta: float) -> void:
	_show_watch()


func _switch_watch() -> void:
	if WatchLink.wanted:
		WatchLink.stop()
	else:
		WatchLink.start()
	_show_watch()


## 按鈕寫目前狀態,右邊只在需要玩家處理時出現文字。
func _show_watch() -> void:
	var steps: StepInput = %Steps
	var state := "關"
	var hint := ""
	if WatchLink.wanted and not WatchLink.running():
		state = "未啟動"
		hint = "連線程式無法執行,請重新解壓縮遊戲"
	elif WatchLink.wanted and steps.connected:
		state = "已連線"
	elif WatchLink.wanted:
		state = "連線中"
		hint = "請在手錶上開啟虛擬跑步"
		if steps.seeking and not steps.bluetooth:
			hint = "電腦的藍牙無法使用"
		elif steps.seeking and steps.tries >= StepInput.HELP_AFTER:
			hint = "請在手錶上重新進入虛擬跑步,並關閉手機藍牙"
	%WatchButton.text = "手錶 " + state
	%WatchHint.text = hint


func _switch_quality() -> void:
	Quality.set_high(not Quality.is_high())
	%QualityButton.text = Quality.label()


func _show_page(page: Control, shown: bool, button: Button) -> void:
	page.visible = shown
	%Menu.visible = not shown
	if not shown:
		button.grab_focus()
