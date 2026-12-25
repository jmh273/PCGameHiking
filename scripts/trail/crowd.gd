class_name Crowd
extends Node3D
## 其他登山客:在玩家附近沿步道上下山,或在休息地點停留。只影響畫面。

## 附近同時行走的人數上限。約兩百人分散在全線與一整天,多數路段沒有別人(見 docs/yushan-sights.md)。
const MOST := 2
## 少於上限時,隔幾秒才會再遇到下一個人。
const WAIT := [30.0, 60.0]
## 出現與消失的距離(畫面上的公尺)。
const NEAR := 38.0
const FAR := 60.0
const SIDE := 0.55
const JACKETS := [Color(0.05, 0.16, 0.36), Color(0.55, 0.20, 0.03), Color(0.06, 0.26, 0.14), Color(0.42, 0.05, 0.20),
		Color(0.55, 0.42, 0.04), Color(0.20, 0.08, 0.30), Color(0.03, 0.30, 0.34), Color(0.30, 0.31, 0.32)]
const TROUSERS := [Color(0.12, 0.13, 0.14), Color(0.20, 0.17, 0.12), Color(0.07, 0.09, 0.15), Color(0.22, 0.23, 0.22)]
const PACKS := [Color(0.40, 0.07, 0.03), Color(0.05, 0.20, 0.12), Color(0.08, 0.08, 0.09), Color(0.45, 0.28, 0.03), Color(0.05, 0.12, 0.30)]
const HATS := [Color(0.42, 0.36, 0.24), Color(0.10, 0.11, 0.12), Color(0.35, 0.06, 0.05), Color(0.12, 0.20, 0.30)]
## 建物內站的位置(建物座標,正面為 -Z)與面向。
const SPOTS := {
	"pavilion": [[Vector3(-0.7, 0.12, 0.3), 0.6]],
	"pavilion_deck": [[Vector3(-2.2, 0.25, -1.6), -0.7]],
	"tianchi": [[Vector3(-3.6, 0.24, -2.6), 0.4], [Vector3(-2.7, 0.24, -3.0), 2.2]],
	"lodge": [[Vector3(-3.2, 0.2, -2.9), 0.5], [Vector3(-2.3, 0.2, -3.2), 2.0]],
}

## [{node, trail, at, way, factor, speed}]
var walkers: Array[Dictionary] = []
var resting: Array[Node3D] = []

var _view: TrailView
var _random := RandomNumberGenerator.new()
var _high := true
var _wait := 0.0


func build(view: TrailView, works: TrailWorks) -> void:
	_view = view
	_high = Quality.is_high()
	_random.seed = 5
	for kind: String in SPOTS:
		if not works.has_node(kind):
			continue
		var building: Node3D = works.get_node(kind)
		for spot: Array in SPOTS[kind]:
			_rest(building.transform * Transform3D(Basis(Vector3.UP, spot[1]), spot[0]))
	var main: Journey = view.trails[RouteNetwork.MAIN]
	for spot: Array in [[5.0, -0.6, 0.4]]:   # 主峰石碑前,讓出中間的路
		_rest(Transform3D(Basis(Vector3.UP, spot[2]), TrailView.beside(main, main.total_length - spot[0], spot[1])))


## 角色跳到別處時重新安排附近的人。here 為畫面上的沿線位置。
func gather(trail: Journey, here: float, clock: float, weather: int) -> void:
	for walker in walkers:
		walker["node"].queue_free()
	walkers.clear()
	_wait = _random.randf_range(WAIT[0], WAIT[1])
	for i in _random.randi_range(0, _wanted(trail, clock, weather)):
		_add(trail, here + _random.randf_range(4.0, NEAR) * (1 if _random.randf() < 0.7 else -1), 1 if _random.randf() < 0.5 else -1)
	_show_resting(clock)


func move(trail: Journey, here: float, clock: float, weather: int, camera: Vector3, delta: float) -> void:
	var at: Vector3 = trail.sample(here)["position"]
	for walker in walkers.duplicate():
		walker["at"] += walker["way"] * walker["speed"] * delta
		var limit: float = walker["trail"].total_length
		if walker["at"] <= 0.0 or walker["at"] >= limit or walker["node"].position.distance_to(at) > FAR:
			walker["node"].queue_free()
			walkers.erase(walker)
			continue
		_place(walker)
		walker["node"].visible = walker["node"].position.distance_to(camera) > 2.2
	_wait -= delta
	if _wait <= 0.0 and walkers.size() < _wanted(trail, clock, weather):
		_wait = _random.randf_range(WAIT[0], WAIT[1])
		_add(trail, here + _random.randf_range(NEAR, NEAR + 12.0) * (1 if _random.randf() < 0.7 else -1), 1 if _random.randf() < 0.5 else -1)
	_show_resting(clock)


func _wanted(trail: Journey, clock: float, weather: int) -> int:
	if not _is_day(clock):
		return 0
	var share := 1.0 if trail.line == RouteNetwork.MAIN else 0.5
	if weather == Weather.Kind.RAIN or weather == Weather.Kind.GALE:
		share *= 0.4
	return ceili(MOST * share)


static func _is_day(clock: float) -> bool:
	var hour := fmod(clock / 60.0, 24.0)
	return hour >= 5.0 and hour < 18.0


func _show_resting(clock: float) -> void:
	for node in resting:
		node.visible = _is_day(clock)


func _add(trail: Journey, at: float, way: int) -> void:
	if at < 1.0 or at > trail.total_length - 1.0:
		return
	for other in walkers:   # 同方向的人不要疊在一起
		if other["trail"] == trail and other["way"] == way and absf(other["at"] - at) < 2.5:
			return
	var walker := {"node": _person(), "trail": trail, "at": at, "way": way, "factor": _random.randf_range(0.8, 1.2)}
	walkers.append(walker)
	_place(walker)


## 靠自己的右側走。
func _place(walker: Dictionary) -> void:
	var trail: Journey = walker["trail"]
	var node: Hiker = walker["node"]
	var step := clampi(trail._starts.bsearch(walker["at"], false) - 1, 0, trail.plan.size() - 1)
	var index: int = trail.plan[step]["index"]
	walker["speed"] = trail.route.segment_length(index) / trail.route.minutes(index, walker["way"] > 0) \
			* TrailCut.SCREEN_PACE * walker["factor"]
	node.position = TrailView.beside(trail, walker["at"], SIDE * walker["way"])
	node.basis = Basis.looking_at(TrailView.direction(trail, walker["at"]) * walker["way"])
	node.stride(walker["at"] * walker["way"], true)
	var climbing := _view.climbing(trail, walker["at"])
	if climbing > 0.0:
		if climbing > 0.5:
			var way := TrailView.direction(trail, walker["at"])
			node.basis = Basis.looking_at(way if trail.sample(walker["at"] + 1.5)["position"].y > node.position.y else -way)
		node.climb(climbing, node.position.y)


func _rest(at: Transform3D) -> void:
	var node := _person()
	node.transform = at
	node.stride(0.0, false)
	resting.append(node)


func _person() -> Hiker:
	var node := Hiker.new()
	add_child(node)
	node.scale = Vector3.ONE * _random.randf_range(0.93, 1.05)
	node.dress({"jacket": _pick(JACKETS), "trousers": _pick(TROUSERS), "pack": _pick(PACKS), "hat": _pick(HATS)}, _random.randf() < 0.6)
	for part: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = 90.0
		if not _high:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _pick(colors: Array) -> Color:
	return colors[_random.randi() % colors.size()]
