extends GutHookScript
## 測試不碰玩家的暫存與匯入的路線;同時執行的測試也各用各的資料夾。
## 名稱加上時間:系統會重複使用程序編號,只用編號可能讀到以前測試留下的存檔。


func run() -> void:
	TripSave.folder = OS.get_temp_dir().path_join("PCGameHiking-test-%d-%d" % [OS.get_process_id(), int(Time.get_unix_time_from_system())])
	Mountains.imported = TripSave.folder.path_join("routes")
