extends GutTest

var page: Control


func before_each() -> void:
	TripSetup._mountain = "yushan"
	TripSetup._last = {}
	page = load("res://scenes/prepare.tscn").instantiate()
	add_child_autofree(page)


func test_shows_forecast_items_and_weight():
	assert_eq(page.get_node("%Forecast").get_child_count(), 8)
	assert_eq(page.get_node("%Items").get_child_count(), 12 * 6)
	assert_eq(page.get_node("%Weight").text, "4.4 / 8.0 公斤")


func test_adding_water_updates_weight():
	page.row("water")["plus"].pressed.emit()
	assert_eq(page.get_node("%Weight").text, "5.4 / 8.0 公斤")
	assert_eq(page.row("water")["count"].text, "3")


func test_overweight_items_cannot_be_added():
	for i in 2:
		page.change("water", 1)
	page.change("stove", 1)
	assert_eq(page.get_node("%Weight").text, "7.3 / 8.0 公斤")
	assert_true(page.row("sleeping_bag")["plus"].disabled)
	assert_false(page.row("blanket")["plus"].disabled)


func test_every_character_is_in_bundled_font():
	var font: Font = load("res://assets/fonts/NotoSansTC.ttf")
	assert_eq(Glyphs.missing(font, Glyphs.texts_in(page)), "")


func test_saved_trip_is_offered_per_route():
	assert_false(page.get_node("%Saved").visible)
	TripSave.write("yushan", {"seed": 5, "clock": "第 2 天 06:10", "km": "8.5K", "trip": {}, "hud": {}})
	page._show_saved()
	assert_true(page.get_node("%Saved").visible)
	assert_eq(page.get_node("%SavedAt").text, "第 2 天 06:10\n8.5K")
	TripSetup._mountain = "daba"
	page._show_saved()
	assert_false(page.get_node("%Saved").visible, "大霸沒有暫存")
	TripSetup._mountain = "yushan"
	page._show_saved()
	page.get_node("%GoButton").pressed.emit()
	assert_true(page.get_node("%Replace").visible, "先確認才取代")
	assert_ne(TripSave.read("yushan"), {})
	page.get_node("%KeepButton").pressed.emit()
	assert_true(page.get_node("%Saved").visible)
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), Glyphs.texts_in(page)), "")
	TripSave.erase("yushan")


## 路線比清單顯示的多時,開頁就看得到上次選的那一條。
func test_chosen_route_is_in_view():
	var last: String = Mountains.ids()[-1]
	TripSetup._mountain = last
	var other: Control = load("res://scenes/prepare.tscn").instantiate()
	add_child_autofree(other)
	await wait_process_frames(4)
	var picker: RoutePicker = other.get_node("%RoutePicker")
	assert_true(picker._scroll.get_global_rect().encloses(picker.button(last).get_global_rect()))
	TripSetup._mountain = "yushan"


func test_route_choice_is_remembered():
	var settings := Quality.path
	Quality.path = "user://test_prepare_settings.cfg"
	var picker: RoutePicker = page.get_node("%RoutePicker")
	assert_eq(picker.titles(), ["玉山主峰線", "奇萊南華", "奇萊主北", "大霸群峰", "合歡群峰", "合歡北西峰", "嘉明湖", "南橫三星"])
	assert_true(picker.button("yushan").button_pressed)
	picker.button("qilai").button_pressed = true
	picker.button("qilai").pressed.emit()
	assert_false(picker.button("yushan").button_pressed)
	TripSetup._mountain = ""   # 等於重新啟動
	assert_eq(TripSetup.mountain, "qilai")
	Preferences.write("mountain", "no_such_route")
	TripSetup._mountain = ""
	assert_eq(TripSetup.mountain, "yushan", "認不得的路線改用預設")
	DirAccess.remove_absolute(Quality.path)
	Quality.path = settings
	TripSetup._mountain = "yushan"
