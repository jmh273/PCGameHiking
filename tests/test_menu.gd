extends GutTest

const MENU := preload("res://scenes/main_menu.tscn")
const CREDITS := preload("res://scenes/credits_page.tscn")


func _add(scene: PackedScene) -> Node:
	var node := scene.instantiate()
	add_child_autofree(node)
	return node


func test_menu_shows_title_version_and_buttons():
	var menu := _add(MENU)
	assert_eq(menu.get_node("%Title").text, "行山")
	assert_eq(menu.get_node("%Version").text,
			"v" + ProjectSettings.get_setting("application/config/version"))
	assert_eq(menu.get_node("%StartButton").text, "登山模式")
	assert_eq(menu.get_node("%ExploreButton").text, "探索模式")
	assert_eq(menu.get_node("%CreditsButton").text, "資料來源")
	assert_eq(menu.get_node("%QuitButton").text, "離開")


func test_watch_button_starts_and_stops_the_link():
	var menu := _add(MENU)
	menu.set_process(false)
	var steps: StepInput = menu.get_node("%Steps")
	steps.set_process(false)
	var button: Button = menu.get_node("%WatchButton")
	var hint: Label = menu.get_node("%WatchHint")
	var texts := button.text
	assert_eq(button.text, "手錶 關")
	assert_eq(hint.text, "")
	WatchLink.command = ["cmd.exe", "/c", "set /p x="]   # 和連線程式一樣,標準輸入關閉就結束
	button.pressed.emit()
	assert_true(WatchLink.running())
	for case: Array in [
			["", "手錶 連線中", "請在手錶上開啟虛擬跑步"],
			['{"linked":false,"cadence":0,"tries":1,"bluetooth":false}', "手錶 連線中", "電腦的藍牙無法使用"],
			['{"linked":false,"cadence":0,"tries":5,"bluetooth":true}', "手錶 連線中", "請在手錶上重新進入虛擬跑步,並關閉手機藍牙"],
			['{"linked":true,"cadence":0,"heart":80}', "手錶 已連線", ""]]:
		steps.receive(case[0])
		menu._show_watch()
		assert_eq(button.text, case[1])
		assert_eq(hint.text, case[2])
		texts += button.text + hint.text
		assert_gt(hint.get_global_rect().position.x, button.get_global_rect().end.x, "提示在按鈕右側,不壓到字")
	button.pressed.emit()
	assert_eq(button.text, "手錶 關")
	for i in 50:
		if not WatchLink.running():
			break
		await wait_seconds(0.1)
	assert_false(WatchLink.running(), "關掉後程式自己結束")
	WatchLink.command = ["cmd.exe", "/c", "exit"]
	button.pressed.emit()
	await wait_seconds(1.0)
	menu._show_watch()
	assert_eq(button.text, "手錶 未啟動")
	texts += button.text + hint.text
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts), "")
	WatchLink.stop()
	WatchLink.command = []


func test_version_format():
	var pattern := RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+$")
	assert_not_null(pattern.search(ProjectSettings.get_setting("application/config/version")))


func test_credits_button_opens_page_and_back_returns():
	var menu := _add(MENU)
	menu.get_node("%CreditsButton").pressed.emit()
	assert_true(menu.get_node("%CreditsPage").visible)
	assert_false(menu.get_node("%Menu").visible)
	menu.get_node("%CreditsPage").get_node("%BackButton").pressed.emit()
	assert_false(menu.get_node("%CreditsPage").visible)
	assert_true(menu.get_node("%Menu").visible)


func test_escape_returns_to_menu():
	var menu := _add(MENU)
	menu.get_node("%CreditsButton").pressed.emit()
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	get_viewport().push_input(event)
	assert_true(menu.get_node("%Menu").visible)


func test_credits_page_lists_every_entry_and_warning():
	var page := _add(CREDITS)
	var text := Glyphs.texts_in(page)
	assert_string_contains(text, "不可作為實際登山導航")
	for entry: Dictionary in Credits.load_entries():
		for key in ["name", "author", "license"]:
			assert_string_contains(text, entry[key])


func test_new_entry_appears_on_page():
	var page := _add(CREDITS)
	var before: int = page.get_node("%List").get_child_count()
	var entries := Credits.load_entries()
	entries.append({"name": "山屋模型", "author": "某人", "source": "x", "license": "CC0", "files": []})
	page.show_entries(entries)
	assert_eq(page.get_node("%List").get_child_count(), before + 1)
	assert_string_contains(Glyphs.texts_in(page), "山屋模型")


func test_every_character_is_in_bundled_font():
	var font: Font = load("res://assets/fonts/NotoSansTC.ttf")
	var text := Glyphs.texts_in(_add(MENU))
	assert_string_contains(text, "資料來源")
	assert_eq(Glyphs.missing(font, text), "")


func test_missing_glyph_is_detected():
	var font: Font = load("res://assets/fonts/NotoSansTC.ttf")
	assert_eq(Glyphs.missing(font, "山\u0e01"), "\u0e01")
	assert_false(font.allow_system_fallback, "不可用系統字型遞補")


func test_quality_choice_is_remembered():
	var original := Quality.path
	Quality.path = "user://test_settings.cfg"
	Quality._high = 1
	var menu := _add(MENU)
	assert_eq(menu.get_node("%QualityButton").text, "畫質 高")
	menu.get_node("%QualityButton").pressed.emit()
	assert_eq(menu.get_node("%QualityButton").text, "畫質 低")
	Quality._high = -1   # 等於重新啟動
	assert_false(Quality.is_high())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Quality.path))
	Quality.path = original
	Quality._high = -1
