package com.jmh273.hikingsteps

import java.util.UUID

/** 藍牙標準的跑步感測器(Running Speed and Cadence)格式。電腦端是 tools/watch_link.py,兩邊要一起改。 */
object RunningSensor {
    /** 廣播用:電腦靠它認出是這個 App,不會和手錶搞混。 */
    val APP: UUID = UUID.fromString("7c1e4a52-6d0b-4a8e-9a35-1f0c5e8b2d47")
    val SERVICE: UUID = UUID.fromString("00001814-0000-1000-8000-00805f9b34fb")
    val MEASUREMENT: UUID = UUID.fromString("00002a53-0000-1000-8000-00805f9b34fb")
    val FEATURE: UUID = UUID.fromString("00002a54-0000-1000-8000-00805f9b34fb")
    val SUBSCRIBE: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    private const val STRIDE = 0.7

    /** 旗標、速度(1/256 m/s,小端序)、步頻。步頻和 Garmin 一樣送單腳步數,電腦端會加倍。 */
    fun packet(cadence: Int): ByteArray {
        val speed = Math.round(cadence * STRIDE / 60 * 256).toInt()
        return byteArrayOf(0, speed.toByte(), (speed shr 8).toByte(), (cadence / 2).coerceAtMost(255).toByte())
    }
}
