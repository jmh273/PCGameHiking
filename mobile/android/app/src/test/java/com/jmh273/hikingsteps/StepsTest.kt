package com.jmh273.hikingsteps

import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StepsTest {
    private fun walk(cadence: Cadence, from: Long, every: Long, steps: Int): Long {
        repeat(steps) { cadence.onStep(from + it * every) }
        return from + (steps - 1) * every
    }

    @Test
    fun `步頻由步與步的間隔算出`() {
        val cadence = Cadence()
        val last = walk(cadence, 1000, 500, 10)
        assertEquals(120, cadence.at(last, true))
        assertEquals("系統計步器晚一兩秒才通知,這段時間不會掉下來", 120, cadence.at(last + 1800, true))
        assertEquals(10, cadence.count)
    }

    @Test
    fun `身體停下就歸零,再起步不用舊的步`() {
        val cadence = Cadence()
        val last = walk(cadence, 1000, 500, 10)
        assertEquals(0, cadence.at(last + 100, false))
        cadence.onStep(last + 600)
        assertEquals(0, cadence.at(last + 600, true))
        assertEquals(11, cadence.count)
    }

    @Test
    fun `有晃動但沒有踏步時歸零`() {
        val cadence = Cadence()
        assertEquals(0, cadence.at(500, true))
        val last = walk(cadence, 1000, 500, 10)
        assertEquals(0, cadence.at(last + 3100, true))
    }

    @Test
    fun `零星的步不算在走`() {
        val cadence = Cadence()
        walk(cadence, 1000, 500, 2)
        assertEquals(0, cadence.at(1500, true))
        cadence.onStep(9000)
        assertEquals("隔很久的一步重新開始算", 0, cadence.at(9000, true))
    }

    @Test
    fun `晚到或重複的步不會算錯`() {
        val cadence = Cadence()
        val last = walk(cadence, 1000, 500, 6)
        cadence.onStep(last)
        cadence.onStep(last - 100)
        assertEquals(120, cadence.at(last, true))
    }

    /** 手機只感覺得到同側那隻腳落地:每兩步一個尖峰。 */
    private fun size(ms: Long, perMinute: Int): Float {
        val phase = ms / 1000.0 % (120.0 / perMinute)
        return (9.81 + 8 * exp(-((phase - 0.15) / 0.06).let { it * it }) - 1.0).toFloat()
    }

    @Test
    fun `踏步時一直算在動,踏得慢也不誤停,停下後很快歸零`() {
        for (perMinute in listOf(80, 120, 180)) {
            val movement = Movement()
            val cadence = Cadence()
            walk(cadence, 0, 60_000L / perMinute, 10)
            val window = cadence.patience()
            for (ms in 0L..10_000L step 20) {
                val size = size(ms, perMinute)
                movement.onSample(ms, size * 0.6f, 0f, -size * 0.8f)
                if (ms > 2000) assertTrue("每分鐘 $perMinute 步,第 $ms 毫秒", movement.moving(window))
            }
            val quiet = if (perMinute >= 120) 1300L else 1900L
            for (ms in 10_020L..10_020L + quiet step 20) movement.onSample(ms, 0f, 9.81f, 0f)
            assertFalse("每分鐘 $perMinute 步", movement.moving(window))
        }
    }

    @Test
    fun `站著不動與輕微搖晃不算在動`() {
        val movement = Movement()
        assertFalse(movement.moving(Cadence.QUICK))
        for (i in 0L until 1500L) {
            movement.onSample(i * 20, 0f, (9.81 + 0.6 * sin(2 * PI * 0.4 * i / 50.0)).toFloat(), 0f)
            assertFalse(movement.moving(Cadence.QUICK))
        }
    }

    /** 同一筆範例也在 tools/watch_link.py 的 --check 裡解讀。 */
    @Test
    fun `封包格式和電腦端約定的相同`() {
        assertArrayEquals(byteArrayOf(0x00, 0x66, 0x01, 0x3c), RunningSensor.packet(120))
        assertArrayEquals(byteArrayOf(0, 0, 0, 0), RunningSensor.packet(0))
    }
}
