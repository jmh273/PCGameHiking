class_name Credits
## 素材登記檔(assets/credits.json)的讀取與檢查。資料來源頁只以這份資料產生。

const PATH := "res://assets/credits.json"
const REQUIRED := RoutePack.CREDIT


static func load_entries(path := PATH) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Array else []


## 主程式與所有已安裝路線的來源,相同的只列一次。
static func all_entries() -> Array:
	var entries := load_entries()
	for id: String in Mountains.ids():
		entries.append_array(Mountains.pack(id).credits())
	var listed := {}
	return entries.filter(func(entry: Dictionary) -> bool:
		var key := "%s\n%s" % [entry["name"], entry["source"]]
		var fresh := not listed.has(key)
		listed[key] = true
		return fresh)


## 回傳問題清單;files 是 實際存在、需要登記的檔案(相對於專案根目錄)。
static func find_problems(entries: Array, files: Array) -> Array[String]:
	var problems: Array[String] = []
	var listed := {}
	for entry: Dictionary in entries:
		for key: String in REQUIRED:
			if str(entry.get(key, "")).strip_edges().is_empty():
				problems.append("%s 缺少 %s" % [entry.get("name", "(未命名)"), key])
		for file: String in entry.get("files", []):
			listed[file] = true
			if file not in files:
				problems.append("登記的檔案不存在:%s" % file)
	for file: String in files:
		if not listed.has(file):
			problems.append("未登記的素材:%s" % file)
	return problems
