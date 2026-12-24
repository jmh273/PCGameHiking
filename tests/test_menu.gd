extends GutTest

const MENU := preload("res://scenes/main_menu.tscn")
const SETTINGS := preload("res://scenes/settings_page.tscn")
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
	assert_eq(menu.get_node("%SettingsButton").text, "設定")
	assert_eq(menu.get_node("%QuitButton").text, "離開")


func test_step_device_is_chosen_on_the_settings_page():
	var page := _add(SETTINGS)
	page.set_process(false)
	var steps: StepInput = page.get_node("%Steps")
	steps.set_process(false)
	var on: Button = page.get_node("%StepsWatch")
	var off: Button = page.get_node("%StepsOff")
	var state: Label = page.get_node("%StepsState")
	var texts := ""
	assert_true(off.button_pressed)
	assert_eq(state.text, "")
	WatchLink.command = ["cmd.exe", "/c", "set /p x="]   # 和連線程式一樣,標準輸入關閉就結束
	on.pressed.emit()
	assert_true(WatchLink.running())
	assert_true(on.button_pressed)
	assert_false(off.button_pressed)
	for case: Array in [
			["", "連線中:請在手錶上開啟虛擬跑步"],
			['{"linked":false,"cadence":0,"tries":1,"bluetooth":false}', "電腦的藍牙無法使用"],
			['{"linked":false,"cadence":0,"tries":5,"bluetooth":true}', "連線中:請在手錶上重新進入虛擬跑步,並關閉手機藍牙"],
			['{"linked":true,"cadence":0,"heart":80}', "已連線"]]:
		steps.receive(case[0])
		page._show_steps()
		assert_eq(state.text, case[1])
		texts += state.text
	var pid: int = WatchLink._pipe["pid"]
	on.pressed.emit()
	assert_eq(WatchLink._pipe["pid"], pid, "已經開著時再按不會多開一個")
	var phone: Button = page.get_node("%StepsPhone")
	phone.pressed.emit()
	assert_true(phone.button_pressed)
	assert_false(on.button_pressed)
	assert_ne(WatchLink._pipe["pid"], pid, "換裝置要重新啟動")
	assert_eq(WatchLink._default()[-1], "--phone")
	steps.receive('{"linked":true,"cadence":100,"heart":80,"from":"watch"}')
	assert_almost_eq(steps.cadence, 0.0, 0.01, "前一支程式的訊息不算")
	steps.wait(StepInput.TIMEOUT + 1.0)
	page._show_steps()
	assert_eq(state.text, "連線中:請在手機的「行山計步」按「開始」")
	steps.receive('{"linked":true,"cadence":100,"heart":0,"from":"phone"}')
	page._show_steps()
	assert_eq(state.text, "已連線")
	texts += state.text + steps.advice()
	off.pressed.emit()
	assert_true(off.button_pressed)
	assert_eq(state.text, "")
	for i in 50:
		if not WatchLink.running():
			break
		await wait_seconds(0.1)
	assert_false(WatchLink.running(), "關掉後程式自己結束")
	WatchLink.command = ["cmd.exe", "/c", "exit"]
	on.pressed.emit()
	await wait_seconds(1.0)
	page._show_steps()
	assert_string_starts_with(state.text, "未啟動")
	texts += state.text + Glyphs.texts_in(page)
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts), "")
	WatchLink.stop()
	WatchLink.command = []


func test_settings_opens_and_returns():
	var menu := _add(MENU)
	menu.get_node("%SettingsButton").pressed.emit()
	assert_true(menu.get_node("%SettingsPage").visible)
	assert_false(menu.get_node("%Menu").visible)
	menu.get_node("%SettingsPage").get_node("%BackButton").pressed.emit()
	assert_false(menu.get_node("%SettingsPage").visible)
	assert_true(menu.get_node("%Menu").visible)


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
	var page := _add(SETTINGS)
	assert_true(page.get_node("%QualityHigh").button_pressed)
	page.get_node("%QualityLow").pressed.emit()
	Quality._high = -1   # 等於重新啟動
	assert_false(Quality.is_high())
	assert_true(_add(SETTINGS).get_node("%QualityLow").button_pressed)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Quality.path))
	Quality.path = original
	Quality._high = -1
