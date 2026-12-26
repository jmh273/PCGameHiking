extends GutTest

const PATH := "user://test_journal.json"
const PHOTOS := "user://test_photos"


func before_each() -> void:
	_clean()
	Journal.use(PATH, PHOTOS)


func after_all() -> void:
	_clean()
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func _clean() -> void:
	for file in DirAccess.get_files_at("user://"):
		if file.begins_with("test_journal.json"):
			DirAccess.remove_absolute("user://" + file)
	for file in DirAccess.get_files_at(PHOTOS) if DirAccess.dir_exists_absolute(PHOTOS) else PackedStringArray():
		DirAccess.remove_absolute(PHOTOS.path_join(file))
	DirAccess.remove_absolute(PHOTOS)


func _restart() -> void:
	Journal.use(PATH, PHOTOS)


func test_sights_and_trips_survive_a_restart():
	assert_true(Journal.see("stars"))
	assert_false(Journal.see("stars"))
	Journal.add_trip("撤退", 40, [], 1)
	Journal.add_trip("登頂並下山", 70, ["玉山主峰"], 3)
	_restart()
	assert_true(Journal.has_seen("stars"))
	assert_eq(Journal.times_seen("stars"), 2)
	assert_false(Journal.has_seen("sunrise"))
	assert_eq(Journal.trips().map(func(t): return t["title"]), ["登頂並下山", "撤退"], "最近的在前")


func test_broken_journal_is_kept_aside():
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{壞掉")
	file.close()
	assert_true(Journal.see("stars"))
	_restart()
	assert_true(Journal.has_seen("stars"))
	var kept := Array(DirAccess.get_files_at("user://")).filter(func(f): return f.begins_with("test_journal.json") and f.ends_with(".bad"))
	assert_eq(kept.size(), 1)
	assert_eq(FileAccess.get_file_as_string("user://" + kept[0]), "{壞掉")


func test_photos():
	assert_false(Journal.add_photo(null))
	assert_eq(Journal.photos(), [])
	var image := Image.create(32, 18, false, Image.FORMAT_RGB8)
	assert_true(Journal.add_photo(image))
	assert_true(Journal.add_photo(image))
	assert_eq(Journal.photos().size(), 2)


func test_page_hides_what_has_not_been_seen():
	Journal.see("stars")
	Journal.add_trip("登頂並下山", 70, ["玉山主峰"], 1)
	Journal.add_photo(Image.create(32, 18, false, Image.FORMAT_RGB8))
	var page: Control = load("res://scenes/journal_page.tscn").instantiate()
	add_child_autofree(page)
	var text := Glyphs.texts_in(page)
	assert_string_contains(text, "滿天星斗")
	assert_false("主峰日出" in text)
	assert_string_contains(text, "日出、晴")
	assert_string_contains(text, "登頂並下山")
	for id: String in Mountains.ids():
		assert_string_contains(text, Mountains.title(id))
	var total := 0
	for id: String in Mountains.ids():
		total += Mountains.sights(id).size()
	assert_string_ends_with(page.get_node("%SightsTab").text, " 1/%d" % total)
	assert_string_contains(page.get_node("%SightsTab").text, "1/")
	page.show_tab("photos")
	assert_true(page.get_node("%Photos").is_visible_in_tree())
	assert_false(page.get_node("%Sights").is_visible_in_tree())
	assert_eq(page.get_node("%PhotoGrid").get_child_count(), 1)
	page.open_photo(Journal.photos()[0])
	assert_true(page.get_node("%BigPhoto").visible)
	var closed := [0]
	page.closed.connect(func(): closed[0] += 1)
	for i in 2:
		var event := InputEventAction.new()
		event.action = "ui_cancel"
		event.pressed = true
		get_viewport().push_input(event)
		assert_eq(closed[0], i, "第一次關掉大圖,第二次才離開")


func test_workouts_are_listed_newest_first():
	assert_eq(Journal.workouts(), [])
	var work := Workout.new()
	work.tick(120.0, 500.0, 2600.0)
	Journal.add_workout("玉山主峰線", work.summary())
	work.tick(60.0, 200.0, 2700.0, 120.0, 131)
	Journal.add_workout("嘉明湖", work.summary())
	_restart()
	assert_eq(Journal.workouts().map(func(w): return w["route"]), ["嘉明湖", "玉山主峰線"])
	var page: Control = load("res://scenes/journal_page.tscn").instantiate()
	add_child_autofree(page)
	var texts: Array = page.get_node("%WorkoutList").get_children().map(func(l: Label) -> String: return l.text)
	assert_eq(texts.slice(1, 8), ["嘉明湖", "3 分", "步道 0.7 km", "爬升 100 m", "120 步", "步頻 120", "心率 131"])
	assert_eq(texts.slice(9, 16), ["玉山主峰線", "2 分", "步道 0.5 km", "爬升 0 m", "", "", ""], "沒量到的留空")


func test_menu_opens_journal_and_escape_returns():
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child_autofree(menu)
	assert_eq(menu.get_node("%JournalButton").text, "登山日誌")
	menu.get_node("%JournalButton").pressed.emit()
	assert_true(menu.get_node("%JournalPage").visible)
	assert_false(menu.get_node("%Menu").visible)
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	get_viewport().push_input(event)
	assert_false(menu.get_node("%JournalPage").visible)
	assert_true(menu.get_node("%Menu").visible)
