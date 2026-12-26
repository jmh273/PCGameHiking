class_name Vitality
extends RefCounted
## 元氣:0 到 100。爬坡與風雨會消耗,休息、吃東西、登頂與看風光會提升。數值是遊戲設計值。

const START := 80.0
## 低於此值會走得較慢,並提醒休息。
const LOW := 25.0
## 元氣用完後,這麼多分鐘內沒有坐下休息就要待援。
const LAST := 90.0

## 每分鐘的消耗。
const WALK := 0.05
const CLIMB := 0.04
## 連續爬坡這麼多分鐘後,爬坡的消耗變成兩倍。
const TIRING := 120.0
const RAIN := 0.06
## 風速超過 10 m/s 的部分,每 1 m/s 的消耗。
const WIND := 0.012
## 每分鐘的恢復:坐著、坐在風雨中、站著。
const SEATED := 0.6
const EXPOSED := 0.15
const STANDING := 0.1

const MEAL := 12.0
const SNACK := 6.0
const PEAK := 15.0
const GOAL := 25.0
const SIGHT := 3.0
const SLEEP := 50.0

## 暫存時要留下的數值。
const SAVED := ["value", "climbed", "empty"]

var value := START
## 連續爬坡的分鐘數,坐下休息後重新計算。
var climbed := 0.0
## 元氣用完後過了幾分鐘。
var empty := 0.0


## around 同 HikerState.tick;coat 為穿著雨衣。
func tick(around: Dictionary, coat: bool) -> void:
	var weather: float = (RAIN if around["rain"] else 0.0) + maxf(0.0, around["wind"] - 10.0) * WIND
	if around.get("resting", false):
		climbed = 0.0
		add(EXPOSED if weather > 0.0 else SEATED)
		return
	weather *= 0.5 if coat else 1.0
	if around["pace"] == Journey.Pace.STOP:
		add(-weather if weather > 0.0 else STANDING)
	else:
		if around["climbing"]:
			climbed += 1.0
		else:
			climbed = maxf(0.0, climbed - 1.0)
		add(-WALK - weather - (CLIMB * (1.0 + minf(1.0, climbed / TIRING)) if around["climbing"] else 0.0))
	empty = empty + 1.0 if value <= 0.0 else 0.0


func add(amount: float) -> void:
	value = clampf(value + amount, 0.0, 100.0)
	if value > 0.0:
		empty = 0.0


func sleep() -> void:
	climbed = 0.0
	add(SLEEP)


func spent() -> bool:
	return empty >= LAST


## 元氣低時的減速倍率。
func slowdown() -> float:
	return 1.0 + maxf(0.0, LOW - value) / LOW * 0.2


func snapshot() -> Dictionary:
	var data := {}
	for id: String in SAVED:
		data[id] = get(id)
	return data


## 舊的暫存沒有元氣,維持出發時的值。
func restore(data: Dictionary) -> void:
	for id: String in data:
		set(id, data[id])
