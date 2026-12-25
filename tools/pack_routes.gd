extends SceneTree
## 由 data/<id>/ 產生路線包:-- <輸出資料夾> [路線 id ...]。檢查不通過時結束碼為 1。
## 輸出 <id>.zip。


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var ids := args.slice(1) if args.size() > 1 else PackedStringArray(DirAccess.get_directories_at("res://data"))
	var made := 0
	for id in ids:
		if not FileAccess.file_exists("res://data/%s/pack.json" % id):
			continue
		var to := args[0].path_join(id + ".zip")
		var problem := pack("res://data/" + id, to)
		if not problem.is_empty():
			printerr("ERROR: %s: %s" % [id, problem])
			quit(1)
			return
		made += 1
	quit(0 if made > 0 else 1)


## 打包一個資料夾並重新檢查成品,回傳問題;沒問題時為空字串。
static func pack(folder: String, to: String) -> String:
	var source := RoutePack.open(folder)
	if not source:
		return "pack.json"
	var files := {}
	for name: String in RoutePack.FILES:
		files[name] = source.read(name)
	for sight: Dictionary in source.sights():
		files["photos/%s.jpg" % sight["id"]] = source.photo(sight["id"])
	if RoutePack.write(to, source.info, files) != OK:
		return "無法寫入 " + to
	var made := RoutePack.open(to)
	return made.problem() if made else "寫出的檔案讀不回來"
