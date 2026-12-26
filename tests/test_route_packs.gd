extends GutTest
## 路線包的檢查、匯入與移除。先由真實路線打包,再各改壞一處。

const PACKER := preload("res://tools/pack_routes.gd")

var folder: String
var settings: String


func before_all() -> void:
	settings = Quality.path
	Quality.path = "user://test_packs_settings.cfg"
	folder = TripSave.folder.path_join("packs")
	DirAccess.make_dir_recursive_absolute(folder)


func after_each() -> void:
	for file in DirAccess.get_files_at(Mountains.imported) if DirAccess.dir_exists_absolute(Mountains.imported) else PackedStringArray():
		DirAccess.remove_absolute(Mountains.imported.path_join(file))
	TripSave.erase("test_route")
	Mountains.refresh()
	TripSetup._mountain = "yushan"


func after_all() -> void:
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(Quality.path)
	Quality.path = settings


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/yushan/route.json"))


## 改自玉山的路線包,沒有風光。change 可以改 {route, files, info}。
func _make(change := Callable(), version := 1) -> String:
	var source := RoutePack.open("res://data/yushan")
	var parts := {"route": _data(), "files": {}, "info": {"format": 1, "id": "test_route", "name": "測試路線", "version": version}}
	parts["route"].merge({"id": "test_route", "name": "測試路線"}, true)
	parts["files"] = {"terrain.bin": source.read("terrain.bin"), "sights.json": "[]".to_utf8_buffer(), "credits.json": source.read("credits.json")}
	if change.is_valid():
		change.call(parts)
	if not parts["files"].has("route.json"):
		parts["files"]["route.json"] = JSON.stringify(parts["route"]).to_utf8_buffer()
	var path := folder.path_join("made-%d.zip" % Time.get_ticks_usec())
	assert_eq(RoutePack.write(path, parts["info"], parts["files"]), OK)
	return path


func test_every_route_can_be_packed(id: String = use_parameters(["yushan", "qilai", "qilai_north", "daba", "hehuan", "hehuan_nw", "jiaming", "nanheng"])):
	var path := folder.path_join(id + ".zip")
	assert_eq(PACKER.pack("res://data/" + id, path), "")
	var pack := RoutePack.open(path)
	var source := RoutePack.open("res://data/" + id)
	assert_eq([pack.id, pack.name, pack.version], [source.id, source.name, source.version])
	assert_string_contains(pack.read("pack.json").get_string_from_utf8(), "\"version\": %d\n" % source.version, "寫成整數")
	assert_eq(pack.read("terrain.bin"), source.read("terrain.bin"))
	assert_eq(pack.route().shape(), source.route().shape())
	assert_eq(pack.photo(pack.sights()[0]["id"]), source.photo(source.sights()[0]["id"]))
	assert_string_contains(Mountains.check(path)["error"], "已附")


func test_imported_route_is_listed_and_removed():
	var path := _make()
	var found := Mountains.check(path)
	assert_eq(found["error"], "")
	assert_null(found["old"])
	assert_true(Mountains.install(found["pack"]))
	assert_eq(Mountains.ids(), ["yushan", "qilai", "qilai_north", "daba", "hehuan", "hehuan_nw", "jiaming", "nanheng", "test_route"])
	assert_eq(Mountains.route("test_route").name, "測試路線")
	assert_not_null(Mountains.terrain("test_route"))
	assert_false(Mountains.remove("yushan"), "隨附的不能移除")
	assert_true(Mountains.remove("test_route"))
	assert_eq(Mountains.ids(), ["yushan", "qilai", "qilai_north", "daba", "hehuan", "hehuan_nw", "jiaming", "nanheng"])


func test_newer_import_replaces_bundled_and_older_does_not():
	var rename := func(p: Dictionary) -> void:
		p["info"].merge({"id": "qilai", "name": "奇萊新版"}, true)
		p["route"].merge({"id": "qilai", "name": "奇萊新版"}, true)
	assert_ne(Mountains.check(_make(rename, 1))["error"], "")
	var found := Mountains.check(_make(rename, RoutePack.open("res://data/qilai").version + 1))
	assert_eq(found["error"], "")
	Mountains.install(found["pack"])
	assert_eq(Mountains.title("qilai"), "奇萊新版")
	Mountains.remove("qilai")
	assert_eq(Mountains.title("qilai"), "奇萊南華", "移除後回到隨附的")


func test_files_that_are_not_packs():
	var text := folder.path_join("text.zip")
	var file := FileAccess.open(text, FileAccess.WRITE)
	file.store_string("不是壓縮檔")
	file.close()
	assert_eq(Mountains.check(text)["error"], RoutePack.NOT_A_PACK)
	assert_eq(Mountains.check(folder.path_join("missing.zip"))["error"], RoutePack.NOT_A_PACK)
	assert_eq(Mountains.check("res://project.godot")["error"], RoutePack.NOT_A_PACK)
	assert_eq(Mountains.check(_make(func(p): p["info"]["id"] = "../evil"))["error"], RoutePack.NOT_A_PACK)
	assert_eq(Mountains.check(_make(func(p): p["info"]["format"] = RoutePack.FORMAT + 1))["error"], RoutePack.NEEDS_UPDATE)


func test_damaged_file_is_named():
	var path := _make()
	var pack := RoutePack.open(path)
	var files := {}
	for file: String in RoutePack.FILES:
		files[file] = pack.read(file)
	files["terrain.bin"][5000] ^= 1
	var zip := ZIPPacker.new()   # 沿用原本的雜湊
	var broken := folder.path_join("broken.zip")
	zip.open(broken)
	files["pack.json"] = pack.read("pack.json")
	for file: String in files:
		zip.start_file(file)
		zip.write_file(files[file])
		zip.close_file()
	zip.close()
	assert_eq(Mountains.check(broken)["error"], RoutePack.INCOMPLETE % "terrain.bin")
	assert_eq(Mountains.check(_make(func(p): p["files"].erase("credits.json")))["error"], RoutePack.INCOMPLETE % "credits.json")


## 各種改壞的方式,見 _break()。
const BROKEN := ["missing km", "unknown place", "unknown kind", "no goal", "gap", "outside", "no time", "bad sight", "no photo", "clash", "credits", "terrain", "branch line", "long name"]


func _break(p: Dictionary, how: String) -> void:
	var route: Dictionary = p["route"]
	match how:
		"missing km": route["places"][2].erase("km")
		"unknown place": route["segments"][0]["to"] = "nowhere"
		"unknown kind": route["buildings"][0]["kind"] = "castle"
		"no goal": for place in route["places"]: place["goal"] = false
		"gap": route["segments"].remove_at(3)
		"outside": route["segments"][0]["points"][0][0] = -50.0
		"no time": route["segments"][0]["minutes"] = 0
		"bad sight", "no photo", "clash":
			var sight := {"id": "stars" if how == "clash" else "test_sight", "name": "a", "kind": "b", "line": "main", "text": "c", "from": 0.0, "to": 1.0}
			if how == "bad sight":
				sight["time"] = "never"
			if how != "no photo":
				p["files"]["photos/%s.jpg" % sight["id"]] = RoutePack.open("res://data/yushan").photo("stars")
			p["files"]["sights.json"] = JSON.stringify([sight]).to_utf8_buffer()
		"credits": p["files"]["credits.json"] = '[{"name": "a", "author": "b", "source": "c"}]'.to_utf8_buffer()
		"terrain": p["files"]["terrain.bin"] = p["files"]["terrain.bin"].slice(0, 3000)
		"long name":
			route["name"] = "很".repeat(17)
			p["info"]["name"] = route["name"]
		"branch line": route["branches"][0]["line"] = "nothing"


func test_broken_content_is_refused(how: String = use_parameters(BROKEN)):
	var expected := {"missing km": "places 第 3 項 的 km", "unknown place": "nowhere", "unknown kind": "更新遊戲", "no goal": "目標",
			"gap": "不相連", "outside": "超出地形", "no time": "路段", "bad sight": "test_sight", "no photo": "沒有照片", "clash": "玉山主峰線",
			"credits": "license", "terrain": "terrain.bin", "branch line": "branches", "long name": "名稱"}
	var found := Mountains.check(_make(_break.bind(how)))
	assert_string_contains(found["error"], expected[how])


func test_trip_save_is_dropped_when_segments_change():
	Mountains.install(Mountains.check(_make())["pack"])
	TripSave.write("test_route", {"km": "1.0K"})
	Mountains.remove("test_route")
	Mountains.install(Mountains.check(_make(Callable(), 2))["pack"])
	assert_eq(TripSave.read("test_route").get("km"), "1.0K", "路段沒變就接得上")
	Mountains.install(Mountains.check(_make(func(p): p["route"]["segments"].pop_back(); p["route"]["segments"].append(_data()["segments"][-1].merged({"line": "main"}, true)), 3))["pack"])
	assert_eq(TripSave.read("test_route"), {})


func test_save_without_shape_still_works():
	TripSave.write("yushan", {"km": "1.0K"})
	var path := TripSave._file("yushan", false)
	var data: Dictionary = str_to_var(FileAccess.get_file_as_string(path))
	assert_true(data.erase("shape"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(var_to_str(data))
	file.close()
	assert_eq(TripSave.read("yushan").get("km"), "1.0K")
	TripSave.erase("yushan")


func _page(name: String) -> Control:
	var page: Control = load("res://scenes/%s.tscn" % name).instantiate()
	add_child_autofree(page)
	return page


func test_import_replace_and_remove_on_the_page():
	var page := _page("explore")
	var picker: RoutePicker = page.get_node("%RoutePicker")
	get_window().files_dropped.emit(PackedStringArray([_make()]))
	assert_null(picker.dialog)
	assert_eq(TripSetup.mountain, "test_route")
	assert_true(picker.button("test_route").button_pressed)
	assert_eq(page.get_node("%Map").route.id, "test_route")
	picker.import_files([folder.path_join("missing.zip"), _make(Callable(), 2)])
	assert_string_contains(picker.dialog.find_child("Text", true, false).text, RoutePack.NOT_A_PACK)
	picker.dialog.close(false)
	assert_string_contains(picker.dialog.find_child("Text", true, false).text, "第 1 版換成「測試路線」第 2 版")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), Glyphs.texts_in(page)), "")
	picker.dialog.close(false)
	assert_eq(Mountains.pack("test_route").version, 1, "取消就不換")
	picker.import_files([_make(Callable(), 2)])
	picker.dialog.close(true)
	assert_eq(Mountains.pack("test_route").version, 2)
	assert_null(picker.button("yushan").get_parent().get_node_or_null("Remove"), "隨附的沒有移除")
	picker.button("test_route").get_parent().get_node("Remove").pressed.emit()
	assert_true(Mountains.has("test_route"), "先確認")
	picker.dialog.close(true)
	assert_false(Mountains.has("test_route"))
	assert_eq(TripSetup.mountain, "yushan")
	assert_eq(page.get_node("%Map").route.id, "yushan")


func test_pages_without_any_route():
	Mountains._packs = {}
	Mountains._ready = true
	Mountains.changes += 1
	assert_eq(TripSetup.mountain, "")
	for name: String in ["prepare", "explore"]:
		var page := _page(name)
		assert_true(page.get_node("%GoButton").disabled, name)
		assert_string_contains(Glyphs.texts_in(page), "還沒有路線")
		assert_false(page.get_node("%RouteTools/Import").disabled)
	_page("journal_page")
	Mountains.refresh()
	assert_eq(Mountains.ids().size(), 8)


func test_credits_include_imported_route():
	var entry := '[{"name": "獨家來源", "author": "b", "source": "c", "license": "d"}]'
	Mountains.install(Mountains.check(_make(func(p): p["files"]["credits.json"] = entry.to_utf8_buffer()))["pack"])
	var entries := Credits.all_entries().map(func(e: Dictionary) -> String: return e["name"])
	assert_has(entries, "獨家來源")
	assert_eq(entries.count("步道與地標"), 1, "相同的來源只列一次")
