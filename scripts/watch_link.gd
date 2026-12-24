class_name WatchLink
extends RefCounted
## 啟動與結束手錶連線程式。打包版用 watch/watch_link.exe,開發時用 uv 執行 tools/watch_link.py。
## 程式的標準輸入接在這裡:一關閉(包含遊戲結束或當掉),它就先斷開手錶再自己結束。

## 測試時換成別的程式。
static var command := PackedStringArray()
## 玩家打開了手錶連線。
static var wanted := false
static var _pipe := {}


static func start() -> void:
	wanted = true
	var words := command if not command.is_empty() else _default()
	_pipe = OS.execute_with_pipe(words[0], words.slice(1))


static func stop() -> void:
	wanted = false
	if _pipe.has("stdio"):
		(_pipe["stdio"] as FileAccess).close()
		(_pipe["stderr"] as FileAccess).close()
		_pipe.erase("stdio")


static func running() -> bool:
	return _pipe.has("pid") and OS.is_process_running(_pipe["pid"])


static func _default() -> PackedStringArray:
	if OS.has_feature("editor"):
		return ["uv", "run", "-q", ProjectSettings.globalize_path("res://tools/watch_link.py"), "--game"]
	return [OS.get_executable_path().get_base_dir().path_join("watch/watch_link.exe"), "--game"]
