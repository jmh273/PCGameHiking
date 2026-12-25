class_name StepInput
extends Node
## 由手錶或手機取得步頻。tools/watch_link.py 每 0.1 秒送一筆 JSON 到本機:
## 連著時 {"linked": true, "cadence", "heart"},還在找手錶時 {"linked": false, "tries", "bluetooth"}。

## 連上(true)或斷線(false)。
signal link_changed(on: bool)

const PORT := 47806
## 超過這麼多秒沒收到就算斷線。
const TIMEOUT := 3.0
## 找了這麼多次還連不上,就請玩家重開手錶的配對畫面。
const HELP_AFTER := 5
## 這個步頻(步/分)等於平常的走路速度。
const USUAL := 120.0
const SLOWEST := 0.5
const FASTEST := 2.5

## 踏一步算幾公尺;原地踏步沒有真的前進,距離與配速由步數估計。
const STRIDE := 0.7
## 速度跟上步頻的快慢(每秒)。手錶偶爾會漏報一兩秒,慢慢減速才不會走走停停。
const SPEED_UP := 3.0
const SLOW_DOWN := 0.8

var connected := false
## 資料來自手機,不是手錶。
var phone := false
## 連線程式正在找手錶,以及找了幾次。
var seeking := false
var tries := 0
## 電腦的藍牙能不能用。
var bluetooth := true
## 這一趟曾經連上過。
var met := false
## 這一趟踏的步數。
var taken := 0.0
var cadence := 0.0
var heart := 0

var _socket := PacketPeerUDP.new()
var _silence := 0.0
var _flow := 0.0


func _ready() -> void:
	listen(PORT)


## 只收本機送來的訊息。
func listen(port: int) -> void:
	_socket.close()
	if _socket.bind(port, "127.0.0.1") != OK:
		print("步頻:連接埠 %d 已被占用(可能開了兩個遊戲),這次收不到手錶" % port)


func _process(delta: float) -> void:
	wait(delta)
	while _socket.get_available_packet_count() > 0:
		receive(_socket.get_packet().get_string_from_utf8())


func receive(text: String) -> void:
	var json := JSON.new()
	if json.parse(text) != OK or json.data is not Dictionary or json.data.get("cadence") is not float:
		return
	var from: String = str(json.data.get("from", "watch"))
	if not WatchLink.device.is_empty() and from != WatchLink.device:   # 剛換裝置,前一支程式還沒結束
		return
	phone = from == "phone"
	_silence = 0.0
	seeking = json.data.get("linked", true) == false
	if seeking:
		tries = int(json.data.get("tries", 0))
		bluetooth = json.data.get("bluetooth", true) != false
		_lose()
		return
	cadence = maxf(0.0, json.data["cadence"])
	var beats: Variant = json.data.get("heart")
	heart = int(beats) if beats is float else 0
	if not connected:
		connected = true
		met = true
		link_changed.emit(true)


func wait(seconds: float) -> void:
	_silence += seconds
	taken += cadence / 60.0 * seconds
	var goal := pace_of(cadence)
	_flow = move_toward(_flow, goal, (SPEED_UP if goal > _flow else SLOW_DOWN) * seconds)
	if _silence > TIMEOUT:   # 連線程式關閉了
		seeking = false
		_lose()


## 步頻換算成速度倍率。取平方,步頻提高時才明顯變快:150 為 1.6 倍,180 為 2.3 倍。
static func pace_of(steps_a_minute: float) -> float:
	return clampf(pow(steps_a_minute / USUAL, 2.0), SLOWEST, FASTEST) if steps_a_minute > 0.0 else 0.0


func _lose() -> void:
	if connected:
		connected = false
		cadence = 0.0
		_flow = 0.0
		heart = 0
		link_changed.emit(false)


func device_name() -> String:
	return "手機" if phone else "手錶"


## 連不上時請玩家做的事。
func advice() -> String:
	return "請在手機的「行山計步」按「開始」" if phone else "請在手錶上重新進入虛擬跑步"


## 沒連著時要告訴玩家的話;連著或沒用過時為空的。
func trouble() -> String:
	if connected or not seeking and not met:
		return ""
	if not seeking:
		return device_name() + "連線程式已關閉"
	if not bluetooth:
		return "電腦的藍牙無法使用"
	var text := device_name() + ("斷線,重新連線中" if met else "連線中")
	if tries > 0:
		text += "(第 %d 次)" % tries
	return text + ("\n" + advice() if tries >= HELP_AFTER else "")


func walking() -> bool:
	return connected and _flow > 0.0


## 相對於平常速度的倍率。
func pace() -> float:
	return _flow


## 估計走了幾公里。
func kilometers() -> float:
	return taken * STRIDE / 1000.0


## 配速,例如 11'54";沒在踏步時為空的。
func tempo() -> String:
	if cadence <= 0.0:
		return ""
	var seconds := roundi(60000.0 / (cadence * STRIDE))
	return "%d'%02d\"" % [seconds / 60, seconds % 60]
