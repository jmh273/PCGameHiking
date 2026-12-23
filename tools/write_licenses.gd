extends SceneTree
## 把 Godot 與內含元件的授權文字寫到指定資料夾:-- <輸出資料夾>


func _init() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var text := "Godot Engine\n\n" + Engine.get_license_text() + "\n\n"
	for component: Dictionary in Engine.get_copyright_info():
		text += "== %s ==\n" % component["name"]
		for part: Dictionary in component["parts"]:
			text += "Copyright: %s\nLicense: %s\n" % ["; ".join(part["copyright"]), part["license"]]
		text += "\n"
	var licenses := Engine.get_license_info()
	for title: String in licenses:
		text += "== License: %s ==\n%s\n\n" % [title, licenses[title]]
	var file := FileAccess.open(folder.path_join("Godot-LICENSES.txt"), FileAccess.WRITE)
	file.store_string(text)
	file.close()
	quit()
