class_name Mountains
extends RefCounted
## 已安裝的路線。隨附的在執行檔旁的 routes/(開發時為 res://data/<id>/),匯入的在使用者資料夾。

const DEFAULT := "yushan"

## 測試與打包版檢查用另一個資料夾,不碰玩家匯入的路線。
static var imported := "user://routes"
## 路線有增減時加一,讓快取知道要重讀。
static var changes := 0

static var _packs := {}
static var _shapes := {}
static var _shipped := {}   ## 隨附的路線
static var _ready := false


static func refresh() -> void:
	_ready = false
	changes += 1


static func _all_packs() -> Dictionary:
	if _ready:
		return _packs
	_ready = true
	_shapes = {}
	var found := {}
	for path in _bundled():
		_keep_newest(found, RoutePack.open(path))
	_shipped = found.duplicate()
	for path in _zips(imported):
		var pack := RoutePack.open(path)
		if pack:
			pack.imported = true
			_keep_newest(found, pack)
	var sorted := found.values()
	sorted.sort_custom(func(a: RoutePack, b: RoutePack) -> bool: return a.order < b.order if a.order != b.order else a.id < b.id)
	_packs = {}
	for pack: RoutePack in sorted:
		_packs[pack.id] = pack
	return _packs


static func _bundled() -> Array:
	var paths := Array(DirAccess.get_directories_at("res://data")).map(func(id: String) -> String: return "res://data/" + id) \
			.filter(func(path: String) -> bool: return FileAccess.file_exists(path + "/pack.json"))
	return paths + _zips(OS.get_executable_path().get_base_dir().path_join("routes"))


static func _zips(folder: String) -> Array:
	if not DirAccess.dir_exists_absolute(folder):
		return []
	return Array(DirAccess.get_files_at(folder)).filter(func(file: String) -> bool: return file.get_extension() == "zip") \
			.map(func(file: String) -> String: return folder.path_join(file))


## 版本相同時留下先找到的(隨附的)。
static func _keep_newest(found: Dictionary, pack: RoutePack) -> void:
	if pack and (not found.has(pack.id) or pack.version > found[pack.id].version):
		found[pack.id] = pack


static func ids() -> Array:
	return _all_packs().keys()


static func has(id: String) -> bool:
	return _all_packs().has(id)


## 遊戲隨附的那一份;沒有時為 null。
static func shipped(id: String) -> RoutePack:
	_all_packs()
	return _shipped.get(id)


## 沒有這條路線時為 null。
static func pack(id: String) -> RoutePack:
	return _all_packs().get(id)


static func title(id: String) -> String:
	return pack(id).name if has(id) else ""


## 沒選過或選的不在時用的路線;一條都沒有時為空字串。
static func fallback() -> String:
	if has(DEFAULT) or ids().is_empty():
		return DEFAULT if has(DEFAULT) else ""
	return ids()[0]


static func route(id: String) -> RouteNetwork:
	return pack(id).route() if has(id) else null


static func terrain(id: String) -> TerrainData:
	return pack(id).terrain() if has(id) else null


static func sights(id: String) -> Array:
	return pack(id).sights() if has(id) else []


## 路段結構的摘要;不同時,舊的行程暫存接不上。
static func shape(id: String) -> int:
	if not has(id):
		return 0
	if not _shapes.has(id):
		var network := route(id)
		_shapes[id] = network.shape() if network else 0
	return _shapes[id]


## 檢查要匯入的檔案:{pack, error, old}。old 是會被取代的路線,沒有時為 null。
static func check(path: String) -> Dictionary:
	var result := {"pack": null, "error": "", "old": null}
	var pack := RoutePack.open(path) if path.get_extension() == "zip" else null
	if not pack:
		result["error"] = RoutePack.why_not(path) if path.get_extension() == "zip" else RoutePack.NOT_A_PACK
		return result
	result["pack"] = pack
	var old: RoutePack = _all_packs().get(pack.id)
	if old and not old.imported and pack.version <= old.version:
		result["error"] = "遊戲已附這條路線的相同或較新版本"
		return result
	result["error"] = pack.problem()
	if result["error"].is_empty():
		result["error"] = _clash(pack)
	result["old"] = old
	return result


## 日誌以風光 id 記錄,和其他路線重複會混在一起。
static func _clash(pack: RoutePack) -> String:
	var mine := pack.sights().map(func(sight: Dictionary) -> String: return sight["id"])
	for id: String in ids():
		if id != pack.id and sights(id).any(func(sight: Dictionary) -> bool: return sight["id"] in mine):
			return "風光的編號和「%s」重複,無法匯入" % title(id)
	return ""


## 安裝檢查過的路線包,回傳是否成功。
static func install(pack: RoutePack) -> bool:
	DirAccess.make_dir_recursive_absolute(imported)
	var to := imported.path_join(pack.id + ".zip")
	var done := DirAccess.copy_absolute(pack.path, to + ".tmp") == OK and DirAccess.rename_absolute(to + ".tmp", to) == OK
	if not done and FileAccess.file_exists(to + ".tmp"):
		DirAccess.remove_absolute(to + ".tmp")
	refresh()
	return done


## 移除匯入的路線;暫存與日誌留著。
static func remove(id: String) -> bool:
	var old := pack(id)
	if not old or not old.imported:
		return false
	var done := DirAccess.remove_absolute(old.path) == OK
	refresh()
	return done
