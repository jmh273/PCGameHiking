package com.jmh273.hikingsteps

/**
 * 步頻(步/分)。每一步由系統計步器提供:準,但約每秒才通知一批,停下時也不會說。
 * 因此有沒有在動另外由 [Movement] 判斷,起步與停下才快。時刻一律用開機後的毫秒數。
 */
class Cadence {
    private val steps = ArrayDeque<Long>()

    var count = 0
        private set

    fun onStep(at: Long) {
        val last = steps.lastOrNull()
        if (last != null && at <= last) return
        if (last != null && at - last > LONGEST) steps.clear()   // 停過了,重新開始算
        steps.addLast(at)
        while (steps.size > KEEP) steps.removeFirst()
        count++
    }

    /** 連續 [ENOUGH] 步才算在走;停下就把先前的步清掉,再起步時不會用到舊的。 */
    fun at(now: Long, moving: Boolean): Int {
        if (!moving) steps.clear()
        if (steps.size < ENOUGH || now - steps.last() > SILENT) return 0
        return Math.round(60000 / pace()).toInt()
    }

    private fun pace() = (steps.last() - steps.first()).toDouble() / (steps.size - 1)

    /** 安靜多少毫秒才算停下:手機可能只感覺得到同側那隻腳,要等得到它下一次落地。 */
    fun patience(): Long =
        if (steps.size < ENOUGH) QUICK else (pace() * 2.4).toLong().coerceIn(QUICK, Movement.LONGEST)

    companion object {
        const val KEEP = 10
        const val ENOUGH = 3
        const val LONGEST = 1600L
        const val QUICK = 900L
        /** 還在晃動,但這麼久沒有新的一步:不是在踏步。 */
        const val SILENT = 3000L
    }
}
