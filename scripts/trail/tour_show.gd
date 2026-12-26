class_name TourShow
extends CanvasLayer
## 路線導覽的播放:依真實時間換景、變暗銜接,顯示說明與操作按鈕。畫面由步道場景演出。

signal finished

const VIEWS := {"pov": CameraRig.View.POV, "follow": CameraRig.View.FOLLOW, "high": CameraRig.View.DRONE, "flight": CameraRig.View.FOLLOW}
## 換景時變暗與變亮各花的秒數。
const FADE := 0.5
## 換景時最多花幾毫秒補上附近的植物,其餘在播放中補。
const GROW := 500
## 角色每秒走幾公尺。
const PACE := 1.3
## 空拍機整趟壓縮到 Tour.FLIGHT 秒內,留下最後變暗的時間。
const FLIGHT_RATE := 62.0 / (Tour.FLIGHT - FADE)
## 一幀最多算這麼多秒;暫停視窗或搬動視窗後不會一次跳過好幾景。
const LONGEST := 1.0

var scenes: Array
var index := 0
var paused := false

var _stage: Node3D
var _time := 0.0
var _last := 0


func _ready() -> void:
	%PreviousButton.pressed.connect(step.bind(-1))
	%NextButton.pressed.connect(step.bind(1))
	%PauseButton.pressed.connect(toggle_pause)
	%EndButton.pressed.connect(finished.emit)


func begin(stage: Node3D, list: Array) -> void:
	_stage = stage
	scenes = list
	visible = true
	_show(0)
	_last = Time.get_ticks_msec()


## 以真實時鐘推進,載入造成的停頓也算在 3 分鐘內。
func tick() -> void:
	var now := Time.get_ticks_msec()
	advance(minf((now - _last) / 1000.0, LONGEST))
	_last = now


func advance(delta: float) -> void:
	var scene: Dictionary = scenes[index]
	if paused:   # 停在原地,可以拖曳環顧
		_stage._stepping = 0
		_stage.journey.pace = Journey.Pace.STOP
		_stage._update_view(0.0)
		return
	_time += delta
	if _time >= scene["seconds"]:
		if index == scenes.size() - 1:
			_stage.get_node("%Veil").color.a = 1.0
			_stage.set_process(false)
			finished.emit()
			return
		var over: float = _time - scene["seconds"]
		_show(index + 1)
		_time = over
		scene = scenes[index]
	_stage.perform(scene, _time / scene["seconds"], delta)
	_stage.get_node("%Veil").color.a = 1.0 - minf(1.0, minf(_time, scene["seconds"] - _time) / FADE)
	%Progress.value = (_before(index) + _time) / _before(scenes.size())


## 前面幾景共幾秒。
func _before(count: int) -> float:
	return scenes.slice(0, count).reduce(func(sum: float, scene: Dictionary) -> float: return sum + scene["seconds"], 0.0)


func step(by: int) -> void:
	_show(clampi(index + by, 0, scenes.size() - 1))
	_last = Time.get_ticks_msec()


func toggle_pause() -> void:
	paused = not paused
	%PauseButton.text = "繼續" if paused else "暫停"
	if not paused:
		_stage.get_node("%Camera").set_view(VIEWS[scenes[index]["view"]])


func _show(to: int) -> void:
	index = to
	_time = 0.0
	var scene: Dictionary = scenes[index]
	%SceneName.text = scene["name"]
	%SceneText.text = scene["text"]
	%SceneText.visible = not scene["text"].is_empty()
	%ScenePhoto.texture = Sights.photo(_stage.journey.route.id, scene["id"])
	%ScenePhoto.visible = %ScenePhoto.texture != null
	%PreviousButton.disabled = index == 0
	%NextButton.disabled = index == scenes.size() - 1
	_stage.stage(scene)
	%Progress.value = _before(index) / _before(scenes.size())


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("ui_cancel"):
		finished.emit()
	elif event.keycode == KEY_SPACE:
		toggle_pause()
	elif event.keycode == KEY_LEFT:
		step(-1)
	elif event.keycode == KEY_RIGHT:
		step(1)
	else:
		return
	get_viewport().set_input_as_handled()
