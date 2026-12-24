class_name RestStop
extends RefCounted
## 走進涼亭坐下、再走回步道的過程。只決定角色的位置與姿勢。

const SPEED := 1.2
## 還在步道上時走快一點。
const TRAIL_SPEED := 1.8
## 坐下或站起來的秒數。
const SIT := 0.8

var active := false
## 已經坐好。
var seated := false
var position := Vector3.ZERO
var facing := Vector3.FORWARD
## 0 站著,1 坐著。
var sitting := 0.0
## 走過的距離,供腳步擺動。
var walked := 0.0
var moving := false

var _points := PackedVector3Array()
var _seat_facing := Vector3.FORWARD
var _next := 0
## 亭前步道那一點的順序。
var _gate := 1
var _leaving := false


## points:由目前位置沿步道到亭前(第 gate 點),再到座位的路徑;回程走到亭前為止。
func begin(points: PackedVector3Array, gate: int, seat_facing: Vector3, now: Vector3) -> void:
	_points = points
	_gate = gate
	_seat_facing = seat_facing
	position = points[0]
	facing = now
	sitting = 0.0
	_next = 1
	_leaving = false
	seated = false
	active = true


func leave() -> void:
	if active and not _leaving:
		_leaving = true
		seated = false
		if _next > _gate:   # 還沒走到亭前就先走到亭前
			_next -= 1


func cancel() -> void:
	active = false
	seated = false
	sitting = 0.0


func advance(delta: float) -> void:
	moving = false
	if not active:
		return
	if _leaving and sitting > 0.0:
		sitting = maxf(0.0, sitting - delta / SIT)
		return
	if not _leaving and _next >= _points.size():
		_turn(_seat_facing, delta)
		sitting = minf(1.0, sitting + delta / SIT)
		seated = sitting >= 1.0
		return
	var target := _points[_next]
	_turn((target - position).slide(Vector3.UP), delta)
	var step := minf((TRAIL_SPEED if _next <= _gate else SPEED) * delta, position.distance_to(target))
	position = position.move_toward(target, step)
	walked += step
	moving = true
	if position.distance_to(target) < 0.01:
		if _leaving and _next == _gate:
			active = false
			moving = false
		_next += -1 if _leaving and _next > _gate else 1


func _turn(way: Vector3, delta: float) -> void:
	if way.length() < 0.05:
		return
	facing = facing.rotated(Vector3.UP, facing.signed_angle_to(way, Vector3.UP) * (1.0 - exp(-delta * 6.0))).normalized()
