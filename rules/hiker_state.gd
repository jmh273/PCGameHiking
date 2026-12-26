class_name HikerState
extends RefCounted
## 登山者的狀態,每個遊戲分鐘更新一次。數值是遊戲設計值,不是醫學或登山建議。

const EFFORT := {Journey.Pace.STOP: 0.0, Journey.Pace.SLOW: 0.62, Journey.Pace.NORMAL: 1.0, Journey.Pace.FAST: 1.35}
const HEAT := {Journey.Pace.STOP: 0.0, Journey.Pace.SLOW: 9.0, Journey.Pace.NORMAL: 13.0, Journey.Pace.FAST: 19.0}
const COLD_BELOW := 14.0
const SWEAT_ABOVE := 33.0
const DOWNHILL := 0.6
## 每分鐘的基本變化量。
const DRAIN := 0.19
## 拉繩攀爬時體力消耗的倍率。
const ROPED := 1.3
const REST := 0.25
## 坐著休息時,體力恢復的倍率。
const SEATED := 1.6
const SICKNESS := 0.19
const CHILL := 0.0045
## 一份行動糧補充的熱量。
const FOOD := 45.0
const LOW_STAMINA := 25.0
const LOW_WATER := 25.0
const LOW_ENERGY := 20.0
const LOW_TEMPERATURE := 35.5
const HIGH_SICKNESS := 55.0
const RESUME_STAMINA := 10.0

## 暫存時要留下的數值;體質由種子決定,不在內。
const SAVED := ["stamina", "temperature", "water", "energy", "sickness", "wetness", "exhausted"]

var stamina := 100.0
var temperature := 37.0
var water := 100.0
var energy := 100.0
var sickness := 0.0
var wetness := 0.0
## 本次體質:高山症增加的倍率,玩家不知道。
var sensitivity := 1.0
var exhausted := false
## 空字串為正常;否則是待援的原因。
var rescue := ""


## around:pace、climbing、elevation、temperature、wind、rain、fog、resting(坐著休息,可省略)。
func tick(around: Dictionary, gear: Gear) -> void:
	var pace: int = around["pace"]
	var moving := pace != Journey.Pace.STOP
	var slope := 1.0 if around["climbing"] else DOWNHILL
	var effort: float = EFFORT[pace] * slope * (1.0 + 0.05 * gear.weight())
	_consume(effort, gear)
	_update_temperature(around, moving, slope, gear)
	_update_stamina(around, moving, effort, gear)
	_update_sickness(around, moving, gear)
	if temperature < 33.0:
		rescue = "失溫"
	elif sickness >= 100.0:
		rescue = "嚴重高山症"


func _consume(effort: float, gear: Gear) -> void:
	water = maxf(0.0, water - 0.04 - 0.17 * effort)
	energy = maxf(0.0, energy - 0.04 - 0.13 * effort)
	if water < 30.0 and gear.has("water"):
		gear.change("water", -1)
		water += 70.0
	if energy < 30.0 and gear.has("food"):
		gear.change("food", -1)
		energy += FOOD


func _update_temperature(around: Dictionary, moving: bool, slope: float, gear: Gear) -> void:
	var coat: bool = gear.worn["raincoat"]
	if around["rain"]:
		wetness += 0.007 if coat else 0.025
	elif not around["fog"]:
		wetness -= 0.004
	if wetness > 0.6 and not moving and gear.has("dry_clothes"):
		gear.change("dry_clothes", -1)
		wetness = 0.0
	var feels: float = around["temperature"] + 10.0 + HEAT[around["pace"]] * slope
	feels += 10.0 if gear.worn["jacket"] else 0.0
	feels += 3.0 if gear.has("hat_gloves") else 0.0
	feels -= around["wind"] * 0.9 * (0.5 if coat else 1.0)
	if feels > SWEAT_ABOVE:
		var sweat := (feels - SWEAT_ABOVE) / 10.0
		wetness += 0.006 * sweat
		water = maxf(0.0, water - 0.08 * sweat)
	wetness = clampf(wetness, 0.0, 1.0)
	feels -= wetness * 14.0
	var change := clampf((feels - COLD_BELOW) * CHILL, -0.1, 0.02)
	if change < 0.0 and not moving and temperature < 35.0 and gear.has("blanket"):
		change *= 0.4
	if not moving and gear.has("stove"):
		change += 0.02
	temperature = minf(37.0, temperature + change)


func _update_stamina(around: Dictionary, moving: bool, effort: float, gear: Gear) -> void:
	if moving:
		var drain := DRAIN * effort
		if around.get("roped", false):   # 手腳並用,登山杖收起來
			drain *= ROPED
		elif gear.has("poles"):
			drain *= 0.88
		if water < LOW_WATER:
			drain *= 1.6
		if energy < LOW_ENERGY:
			drain *= 1.6
		if temperature < LOW_TEMPERATURE:
			drain *= 1.4
		drain *= 1.0 + maxf(0.0, around["wind"] - 8.0) * 0.02
		stamina -= drain
	else:
		stamina += (REST * 0.4 if water < LOW_WATER or energy < LOW_ENERGY else REST) * (SEATED if around.get("resting", false) else 1.0)
	stamina = clampf(stamina, 0.0, 100.0)
	if stamina <= 0.0:
		exhausted = true
	elif stamina >= RESUME_STAMINA:
		exhausted = false


func _update_sickness(around: Dictionary, moving: bool, gear: Gear) -> void:
	if moving and not around["climbing"]:
		sickness = maxf(0.0, sickness - 0.12)
		return
	var rate: float = maxf(0.0, around["elevation"] - 2500.0) / 1000.0 * SICKNESS * sensitivity
	rate *= 0.3 if not moving else {Journey.Pace.SLOW: 0.6, Journey.Pace.NORMAL: 1.0, Journey.Pace.FAST: 1.1}[around["pace"]]
	if water < LOW_WATER:
		rate *= 1.5
	if gear.has("altitude_medicine"):
		rate *= 0.65
	sickness = minf(100.0, sickness + rate)


func snapshot() -> Dictionary:
	var data := {}
	for id: String in SAVED:
		data[id] = get(id)
	return data


func restore(data: Dictionary) -> void:
	for id: String in SAVED:
		set(id, data[id])


func sleep(gear: Gear) -> void:
	stamina = minf(100.0, stamina + (65.0 if gear.has("sleeping_bag") else 40.0))
	temperature = 37.0
	wetness = 0.0
	water = 100.0
	energy = minf(100.0, energy + 50.0)
	sickness = maxf(0.0, sickness - 25.0)
	exhausted = false


## 狀態造成的減速倍率。
func slowdown() -> float:
	var factor := 1.0
	if stamina < LOW_STAMINA:
		factor += (LOW_STAMINA - stamina) / LOW_STAMINA * 0.4
	if sickness > HIGH_SICKNESS:
		factor += (sickness - HIGH_SICKNESS) / 100.0
	return factor


## 需要立刻讓玩家知道的項目:{狀態 id: 原因}。
func dangers() -> Dictionary:
	var result := {}
	if stamina < LOW_STAMINA:
		result["stamina"] = "需要休息" if exhausted else "體力不足"
	if temperature < LOW_TEMPERATURE:
		result["temperature"] = "失溫,衣物潮濕" if wetness > 0.4 else "失溫"
	if water < LOW_WATER:
		result["water"] = "水分不足"
	if energy < LOW_ENERGY:
		result["energy"] = "熱量不足"
	if sickness > HIGH_SICKNESS:
		result["sickness"] = "高山症,下山可減輕"
	return result
