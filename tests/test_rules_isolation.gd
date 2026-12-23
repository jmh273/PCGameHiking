extends GutTest
## rules/ 不得依賴場景或畫面,才能單獨測試與批次模擬。只看原始碼文字,不含動態組出的名稱。

const FORBIDDEN := "\\b(Node|Node2D|Node3D|Control|Camera3D|MeshInstance3D|SceneTree|PackedScene|Input|RenderingServer|Engine)\\b|get_tree|get_node|res://(scenes|scripts)|\\.tscn"


static func problems(source: String) -> Array[String]:
	var pattern := RegEx.create_from_string(FORBIDDEN)
	var found: Array[String] = []
	for line in source.split("\n"):
		var code := line.get_slice("#", 0)
		if pattern.search(code):
			found.append(code.strip_edges())
	return found


func test_rules_do_not_use_scenes():
	var files := Array(DirAccess.get_files_at("res://rules")).filter(func(f): return f.ends_with(".gd"))
	assert_has(files, "journey.gd", "掃描必須看得到已知的檔案")
	for file: String in files:
		assert_eq(problems(FileAccess.get_file_as_string("res://rules/" + file)), [] as Array[String], file)


func test_scan_detects_scene_use():
	assert_eq(problems("extends Node3D\nvar a := 1 # Node\n"), ["extends Node3D"] as Array[String])
