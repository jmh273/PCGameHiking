class_name Journal
extends RefCounted
## 登山日誌:看過的風光、完成的行程與照片,跨行程保留在使用者資料夾。

const DEFAULT_PATH := "user://journal.json"
const DEFAULT_PHOTOS := "user://photos"

static var path := DEFAULT_PATH
static var photo_folder := DEFAULT_PHOTOS
static var _data := {}


## 測試與打包版檢查用:改用別的位置,不碰玩家的日誌。
static func use(new_path: String, new_photos: String) -> void:
	path = new_path
	photo_folder = new_photos
	_data = {}


static func _load() -> Dictionary:
	if not _data.is_empty():
		return _data
	_data = {"sights": {}, "trips": []}
	if FileAccess.file_exists(path):
		var json := JSON.new()
		var saved: Variant = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
		if saved is Dictionary and saved.get("sights") is Dictionary and saved.get("trips") is Array:
			_data = saved
		else:   # 讀不到就另存,不覆蓋玩家的紀錄
			DirAccess.rename_absolute(path, "%s.%d.bad" % [path, int(Time.get_unix_time_from_system())])
	return _data


static func _save() -> void:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		push_warning("日誌無法寫入:%s" % path)
		return
	file.store_string(JSON.stringify(_data, "  "))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)


static func has_seen(id: String) -> bool:
	return _load()["sights"].has(id)


static func times_seen(id: String) -> int:
	return int(_load()["sights"].get(id, {}).get("times", 0))


## 記下看過的風光;第一次看到時回傳 true。
static func see(id: String) -> bool:
	var sights: Dictionary = _load()["sights"]
	var first := not sights.has(id)
	if first:
		sights[id] = {"first": Time.get_date_string_from_system(), "times": 0}
	sights[id]["times"] = int(sights[id]["times"]) + 1
	_save()
	return first


static func add_trip(title: String, score: int, peaks: Array, found: int) -> void:
	_load()["trips"].append({"date": Time.get_date_string_from_system(), "title": title, "score": score, "peaks": peaks, "found": found})
	_save()


## 健身紀錄,data 為 Workout.summary()。
static func add_workout(route: String, data: Dictionary) -> void:
	var list: Array = _load().get_or_add("workouts", [])
	list.append(data.merged({"date": Time.get_date_string_from_system(), "route": route}))
	_save()


## 最近的在前。
static func workouts() -> Array:
	var result: Array = _load().get("workouts", []).duplicate()
	result.reverse()
	return result


## 最近的在前。
static func trips() -> Array:
	var result: Array = _load()["trips"].duplicate()
	result.reverse()
	return result


## 存一張照片,成功時回傳 true。
static func add_photo(image: Image) -> bool:
	if not image or image.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(photo_folder)
	var name := Time.get_datetime_string_from_system().replace(":", "-").replace("T", " ")
	var file := photo_folder.path_join(name + ".jpg")
	var copy := 2
	while FileAccess.file_exists(file):
		file = photo_folder.path_join("%s (%d).jpg" % [name, copy])
		copy += 1
	return image.save_jpg(file, 0.92) == OK


## 照片檔的完整路徑,最近的在前。
static func photos() -> Array:
	if not DirAccess.dir_exists_absolute(photo_folder):
		return []
	var names := Array(DirAccess.get_files_at(photo_folder)).filter(func(n: String) -> bool: return n.ends_with(".jpg"))
	names.sort()
	names.reverse()
	return names.map(func(n: String) -> String: return photo_folder.path_join(n))
