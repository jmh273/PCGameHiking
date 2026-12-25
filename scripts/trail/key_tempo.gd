class_name KeyTempo
extends RefCounted
## 用前進鍵模擬步頻:有節奏地點按時,每一下算一步,點得越快走得越快。
## 點出節奏後按住,就維持那個步頻;直接按住則是平常的速度。

## 兩下隔超過這麼多秒,就不算同一段節奏。
const LONGEST := 1.2
## 按住超過這麼多秒算按住,不是點按。
const HOLD := 0.5
## 點了幾下才算有節奏,以及取最近幾個間隔平均。
const ENOUGH := 3
const RECENT := 4
## 停止點按後,過了幾個間隔才停下。
const PATIENCE := 1.7

## 步/分;0 為沒有用點按決定步頻。
var cadence := 0.0
## 正在點按,而不是按住。
var tapping := false

var _was_down := false
var _down := 0.0        ## 這次已按住幾秒
var _since := INF       ## 離上一次按下幾秒
var _gaps: Array[float] = []


## 回傳這一幀要不要前進。keep:自動前進中,放開按鍵也維持步頻。
func update(down: bool, delta: float, keep := false) -> bool:
	_since += delta
	if down and not _was_down:
		if _since <= LONGEST:
			_gaps.append(_since)
			if _gaps.size() > RECENT:
				_gaps.pop_front()
		else:
			_gaps.clear()
		_since = 0.0
		_down = 0.0
		if _gaps.size() >= ENOUGH - 1:
			cadence = 60.0 * _gaps.size() / _gaps.reduce(func(sum: float, gap: float) -> float: return sum + gap)
			tapping = true
	elif down:
		_down += delta
	_was_down = down
	if down and _down >= HOLD:   # 由點按改為按住
		tapping = false
		_gaps.clear()
	elif tapping and _since > minf(60.0 / cadence * PATIENCE, LONGEST):
		tapping = false
	if not down and not tapping and not keep and (_since > LONGEST or _down >= HOLD):
		cadence = 0.0
	return down or tapping


## 相對於平常速度的倍率。
func pace() -> float:
	return StepInput.pace_of(cadence) if cadence > 0.0 else 1.0
