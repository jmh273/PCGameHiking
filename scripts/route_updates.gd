class_name RouteUpdates
extends Node
## 由 git 上的路線清單檢查更新,並下載路線包。只在玩家按下時連網。

const FORMAT := 1
const PROJECT := "jmh273/PCGameHiking"
const OFFLINE := "無法連上網路,請稍後再試"
const BROKEN := "下載沒有完成,請再試一次"
const BAD_LIST := "讀不到路線清單,請稍後再試"
const NO_SPACE := "無法存檔,請確認磁碟空間"
## 幾秒沒有收到資料就放棄。
const STALL := 30.0

## 測試時改到本機的伺服器。
static var list_url := "https://raw.githubusercontent.com/%s/main/routes.json" % PROJECT
## 只從這裡下載路線包。
static var files_url := "https://github.com/%s/releases/download/" % PROJECT
## 上次檢查到的清單;換畫面也留著。null 為還沒檢查過。
static var found: Variant = null

## 下載中的路線 id 與百分比。
var busy := ""
var percent := 0


## 重新讀清單。回傳錯誤訊息,成功時為空字串。
func check() -> String:
	var request := HTTPRequest.new()
	request.timeout = 20.0
	request.body_size_limit = 1024 * 1024
	add_child(request)
	var answer := [HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray()]
	if request.request(list_url) == OK:
		answer = await request.request_completed
	request.queue_free()
	if answer[0] != HTTPRequest.RESULT_SUCCESS:
		return OFFLINE
	var json := JSON.new()
	if answer[1] != 200 or json.parse(answer[3].get_string_from_utf8()) != OK or not json.data is Dictionary \
			or json.data.get("format") != FORMAT or not json.data.get("routes") is Array:
		return BAD_LIST
	found = json.data["routes"].filter(_is_usable)
	return ""


static func _is_usable(item: Variant) -> bool:
	if not item is Dictionary or not ["id", "name", "sha256", "url"].all(func(key: String) -> bool: return item.get(key) is String) \
			or not ["version", "needs", "size"].all(func(key: String) -> bool: return item.get(key) is float or item.get(key) is int):
		return false
	return RegEx.create_from_string(RoutePack.ID).search(item["id"]) != null and item["url"].begins_with(files_url) \
			and not ".." in item["url"] and item["size"] > 0 and item["size"] <= RoutePack.MOST_BYTES


## 比安裝的新,或還沒安裝的:{id: 清單中的一筆}。
static func waiting() -> Dictionary:
	var result := {}
	for item: Dictionary in found if found is Array else []:
		if not Mountains.has(item["id"]) or item["version"] > Mountains.pack(item["id"]).version:
			result[item["id"]] = item
	return result


## 下載並檢查一條路線:{pack, error}。還沒安裝。
func download(item: Dictionary) -> Dictionary:
	if item["needs"] > RoutePack.FORMAT:
		busy = ""
		return {"pack": null, "error": RoutePack.NEEDS_UPDATE}
	var folder := Mountains.imported + "-download"
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(item["id"] + ".zip")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	busy = item["id"]
	percent = 0
	var error := await _fetch(item, path)
	busy = ""
	var result := {"pack": null, "error": error}
	if error.is_empty():
		result = Mountains.check(path)
		var pack: RoutePack = result["pack"]
		if result["error"].is_empty() and (pack.id != item["id"] or pack.version != int(item["version"])):
			result["error"] = BAD_LIST
	if not result["error"].is_empty():
		discard(path)
	return result


## 刪掉下載的暫存檔。
static func discard(path: String) -> void:
	if path.begins_with(Mountains.imported + "-download") and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _fetch(item: Dictionary, path: String) -> String:
	var request := HTTPRequest.new()
	request.download_file = path
	request.download_chunk_size = 256 * 1024
	request.body_size_limit = int(item["size"])
	add_child(request)
	var answer := []
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void: answer.append_array([result, code]))
	if request.request(item["url"]) != OK:
		request.queue_free()
		return OFFLINE
	var got := 0
	var quiet := 0.0
	while answer.is_empty() and quiet < STALL:
		await get_tree().process_frame
		quiet += get_process_delta_time()
		if request.get_downloaded_bytes() != got:
			got = request.get_downloaded_bytes()
			quiet = 0.0
			percent = mini(99, int(got * 100.0 / item["size"]))
	got = request.get_downloaded_bytes()
	request.cancel_request()
	request.queue_free()
	if answer.is_empty():
		return BROKEN
	match answer[0]:
		HTTPRequest.RESULT_SUCCESS:
			pass
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return OFFLINE if got == 0 else BROKEN   # 途中斷線也會回報連不上
		HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
			return NO_SPACE
		_:
			return BROKEN
	return "" if answer[1] == 200 and FileAccess.get_sha256(path) == item["sha256"].to_lower() else BROKEN
