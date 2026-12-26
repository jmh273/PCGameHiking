class_name TripSave
extends RefCounted
## 每條路線各一份暫存:登山模式未完成的行程,以及健身模式最後的位置。

const VERSION := 1

## 測試與打包版檢查用另一個資料夾,不碰玩家的暫存。
static var folder := "user://saves"


static func _file(mountain: String, exploring: bool) -> String:
	return folder.path_join(mountain + ("-explore" if exploring else "") + ".save")


static func write(mountain: String, data: Dictionary, exploring := false) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	var path := _file(mountain, exploring)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		push_warning("暫存無法寫入:%s" % path)
		return false
	file.store_string(var_to_str(data.merged({"version": VERSION, "shape": Mountains.shape(mountain)})))
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK


## 沒有暫存、讀不懂、版本不同,或路線已換成路段不同的版本時為空的。
static func read(mountain: String, exploring := false) -> Dictionary:
	var path := _file(mountain, exploring)
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = str_to_var(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("version") != VERSION:
		return {}
	return data if exploring or data.get("shape", Mountains.shape(mountain)) == Mountains.shape(mountain) else {}


static func erase(mountain: String) -> void:
	if FileAccess.file_exists(_file(mountain, false)):
		DirAccess.remove_absolute(_file(mountain, false))
