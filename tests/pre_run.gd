extends GutHookScript
## 測試不碰玩家的暫存與匯入的路線;同時執行的測試也各用各的資料夾。


func run() -> void:
	TripSave.folder = OS.get_temp_dir().path_join("PCGameHiking-test-%d" % OS.get_process_id())
	Mountains.imported = TripSave.folder.path_join("routes")
