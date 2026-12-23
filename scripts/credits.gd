class_name Credits
## 素材登記檔(assets/credits.json)的讀取與檢查。資料來源頁只以這份資料產生。

const PATH := "res://assets/credits.json"
const REQUIRED := ["name", "author", "source", "license"]


static func load_entries(path := PATH) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Array else []


## 回傳問題清單;files 是 assets/ 下實際存在、需要登記的檔案(相對路徑)。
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
