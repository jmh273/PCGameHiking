class_name Gear
extends RefCounted
## 裝備清單、數量與穿著狀態。水與行動糧用掉後重量隨之減少。

const PATH := "res://data/gear.json"

var limit: float
var items: Array
var counts := {}
var worn := {"raincoat": false, "jacket": false}


static func load_file(path := PATH) -> Gear:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is not Dictionary:
		return null
	var gear := Gear.new()
	gear.limit = data["limit"]
	gear.items = data["items"]
	for item: Dictionary in gear.items:
		gear.counts[item["id"]] = 0
	return gear


func item(id: String) -> Dictionary:
	for entry: Dictionary in items:
		if entry["id"] == id:
			return entry
	return {}


func weight() -> float:
	var total := 0.0
	for entry: Dictionary in items:
		total += entry["kg"] * counts[entry["id"]]
	return total


func can_add(id: String) -> bool:
	var entry := item(id)
	return counts[id] < entry["max"] and weight() + entry["kg"] <= limit + 0.001


func change(id: String, amount: int) -> void:
	if amount > 0 and not can_add(id):
		return
	counts[id] = maxi(0, counts[id] + amount)


func has(id: String) -> bool:
	return counts[id] > 0


func wear(id: String, on: bool) -> void:
	worn[id] = on and has(id)
