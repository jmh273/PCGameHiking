extends Node
## 打包版檢查用:以 `-- --smoke=<輸出檔>` 啟動時,走正常主場景並把結果寫成 JSON,最後按下「離開」結束。
## 加上 `--shots=<資料夾>` 會另存兩個畫面的截圖(需要視窗模式)。

const FRAMES := 5


func _ready() -> void:
	var output := _argument("--smoke=")
	if output.is_empty():
		queue_free()
		return
	_run.call_deferred(output, _argument("--shots="))


func _argument(prefix: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return ""


func _run(output: String, shots: String) -> void:
	await _settle()
	var menu := get_tree().current_scene
	var version: String = menu.get_node("%Version").text.trim_prefix("v")
	await _shot(shots, "menu")
	menu.get_node("%CreditsButton").pressed.emit()
	await _settle()
	await _shot(shots, "credits")
	var page: Control = menu.get_node("%CreditsPage")
	var font: Font = page.get_theme_default_font()
	var report := {
		"version": version,
		"scene": menu.scene_file_path,
		"credits_visible": page.is_visible_in_tree(),
		"credits_count": page.get_node("%List").get_child_count(),
		"font": font.get_font_name(),
		"missing_glyphs": Glyphs.missing(font, Glyphs.texts_in(menu)),
		"user_dir": OS.get_user_data_dir(),
		"files": _files("res://"),
		"renderer": RenderingServer.get_current_rendering_method(),
	}
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	menu.get_node("%QuitButton").pressed.emit()


## 執行檔內含的所有檔案,供檢查是否混入測試或開發工具。
func _files(folder: String) -> Array:
	var found := []
	for file in DirAccess.get_files_at(folder):
		found.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_files(folder.path_join(sub)))
	return found


func _settle() -> void:
	for i in FRAMES:
		await get_tree().process_frame


func _shot(folder: String, title: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(title + ".png"))
