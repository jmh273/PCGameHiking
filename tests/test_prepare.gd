extends GutTest

var page: Control


func before_each() -> void:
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
