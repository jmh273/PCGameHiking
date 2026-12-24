class_name WatchLink
extends RefCounted
## 啟動與結束踏步裝置(手錶或手機)的連線程式。打包版用 watch/watch_link.exe,開發時用 uv 執行 tools/watch_link.py。
## 程式的標準輸入接在這裡:一關閉(包含遊戲結束或當掉),它就先斷開手錶再自己結束。

## 測試時換成別的程式。
static var command := PackedStringArray()
## 玩家選的裝置:"watch"、"phone";空的代表關。
static var device := ""
static var _pipe := {}


static func start(which: String) -> void:
	stop()
	device = which
	var words := command if not command.is_empty() else _default()
	_pipe = OS.execute_with_pipe(words[0], words.slice(1))


static func stop() -> void:
	device = ""
	if _pipe.has("stdio"):
		(_pipe["stdio"] as FileAccess).close()
		(_pipe["stderr"] as FileAccess).close()
		_pipe.erase("stdio")


static func running() -> bool:
	return _pipe.has("pid") and OS.is_process_running(_pipe["pid"])


static func _default() -> PackedStringArray:
	var options := PackedStringArray(["--phone"] if device == "phone" else [])
	if OS.has_feature("editor"):
		return PackedStringArray(["uv", "run", "-q", ProjectSettings.globalize_path("res://tools/watch_link.py"), "--game"]) + options
	return PackedStringArray([OS.get_executable_path().get_base_dir().path_join("watch/watch_link.exe"), "--game"]) + options
