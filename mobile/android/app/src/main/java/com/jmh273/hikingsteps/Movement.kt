package com.jmh273.hikingsteps

import kotlin.math.sqrt

/** 由加速度判斷身體有沒有在動:最近一小段時間的晃動量。與手機在口袋裡的方向無關。 */
class Movement {
    private val recent = ArrayDeque<Pair<Long, Double>>()

    fun onSample(at: Long, x: Float, y: Float, z: Float) {
        recent.addLast(at to sqrt((x * x + y * y + z * z).toDouble()))
        while (at - recent.first().first > LONGEST) recent.removeFirst()
    }

    /** window:看最近多少毫秒,由 [Cadence.patience] 決定。 */
    fun moving(window: Long): Boolean {
        val end = recent.lastOrNull()?.first ?: return false
        val sizes = recent.filter { end - it.first <= window }.map { it.second }
        val mean = sizes.average()
        return sqrt(sizes.sumOf { (it - mean) * (it - mean) } / sizes.size) > SHAKE
    }

    companion object {
        const val LONGEST = 1900L
        /** m/s²。實測口袋裡踏步為 3.6 到 7.9,站著在 0.6 以下。 */
        const val SHAKE = 1.0
    }
}
