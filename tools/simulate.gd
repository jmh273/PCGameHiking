extends SceneTree
## 批次模擬:godot --headless --path . -s res://tools/simulate.gd -- [每套策略的局數] [路線 id]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() > 0 else 200
	var start := Time.get_ticks_msec()
	var results := Strategies.run_all(count, args[1] if args.size() > 1 else Mountains.DEFAULT)
	print("策略          登頂平安  平安撤退  失溫  高山症  逾時  平均分  平均時數")
	for name: String in results:
		var r: Array = results[name]
		var tally := {}
		var hours := 0.0
		var score := 0.0
		for one: Dictionary in r:
			tally[one["outcome"]] = tally.get(one["outcome"], 0) + 1
			hours += one["hours"]
			score += one["score"]
		print("%-12s %6d %8d %6d %6d %6d %6.0f %8.1f" % [name, tally.get("summit", 0), tally.get("retreat", 0),
				tally.get("失溫", 0), tally.get("嚴重高山症", 0), tally.get("timeout", 0), score / r.size(), hours / r.size()])
	print("各策略獨占最佳的局數:", Strategies.wins(results))
	print("%d 局,%d ms" % [count * results.size(), Time.get_ticks_msec() - start])
	quit()
