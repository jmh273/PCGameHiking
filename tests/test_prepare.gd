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


func test_route_choice_is_remembered():
	var settings := Quality.path
	Quality.path = "user://test_prepare_settings.cfg"
	var picker: RoutePicker = page.get_node("%RoutePicker")
	assert_eq(picker.get_children().map(func(b: Button) -> String: return b.text), ["玉山主峰線", "奇萊南華", "大霸群峰"])
	assert_true(picker.get_node("yushan").button_pressed)
	picker.get_node("qilai").button_pressed = true
	picker.get_node("qilai").pressed.emit()
	assert_false(picker.get_node("yushan").button_pressed)
	TripSetup._mountain = ""   # 等於重新啟動
	assert_eq(TripSetup.mountain, "qilai")
	Preferences.write("mountain", "no_such_route")
	TripSetup._mountain = ""
	assert_eq(TripSetup.mountain, "yushan", "認不得的路線改用預設")
	DirAccess.remove_absolute(Quality.path)
	Quality.path = settings
	TripSetup._mountain = "yushan"
