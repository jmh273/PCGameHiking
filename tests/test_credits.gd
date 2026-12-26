extends GutTest

## 自製、不需登記的檔案。
const OWN_FILES := ["assets/credits.json", "assets/theme.tres", "assets/icon/icon.svg", "data/gear.json", "data/tours.json", "assets/hiker/hiker.glb",
		"assets/menu.jpg", "assets/phone-qr.png"]
## 每條路線自製的檔案。
const OWN_NAMES := ["pack.json", "sights.json", "credits.json", ".gdignore"]


func _asset_files(dir: String) -> Array:
	var found := []
	for file in DirAccess.get_files_at("res://" + dir):
		var path := dir.path_join(file)
		if file.get_extension() not in ["import", "uid"] and path not in OWN_FILES and not (dir.begins_with("data/") and file in OWN_NAMES):
			found.append(path)
	for sub in DirAccess.get_directories_at("res://" + dir):
		found.append_array(_asset_files(dir.path_join(sub)))
	return found


func test_all_shipped_assets_are_registered():
	var files := _asset_files("assets") + _asset_files("data")
	var entries := Credits.load_entries()
	for id: String in Mountains.ids():
		entries.append_array(Mountains.pack(id).credits())
	for known in ["assets/fonts/NotoSansTC.ttf", "data/yushan/route.json", "data/daba/photos/macaque.jpg"]:
		assert_has(files, known, "掃描必須看得到已知存在的檔案")
	assert_eq(Credits.find_problems(entries, files), [] as Array[String])


func test_unregistered_file_is_named():
	var problems := Credits.find_problems([], ["models/hut.glb"])
	assert_eq(problems, ["未登記的素材:models/hut.glb"] as Array[String])


func test_missing_license_and_source_are_named():
	var entry := {"name": "山屋", "author": "某人", "source": "", "files": []}
	var problems := Credits.find_problems([entry], [])
	assert_eq(problems, ["山屋 缺少 source", "山屋 缺少 license"] as Array[String])
