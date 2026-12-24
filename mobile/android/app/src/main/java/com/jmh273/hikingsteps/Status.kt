package com.jmh273.hikingsteps

/** 服務寫、畫面讀的目前狀態。只在主執行緒存取。 */
object Status {
    var running = false
    var linked = false
    /** 不能用的原因(字串資源);正常時為 0。 */
    var problem = 0
    var cadence = 0
    var count = 0
}
