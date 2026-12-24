package com.jmh273.hikingsteps

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.ParcelUuid
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import java.io.BufferedWriter
import java.io.File

/** 在前景服務裡計步,並當藍牙跑步感測器把步頻送給電腦。權限由 MainActivity 先要到才會啟動。 */
@SuppressLint("MissingPermission")
class StepService : Service(), SensorEventListener {
    private val main = Handler(Looper.getMainLooper())
    private val cadence = Cadence()
    private val movement = Movement()
    private var sensors: SensorManager? = null
    private var awake: PowerManager.WakeLock? = null
    private var server: BluetoothGattServer? = null
    private var advertiser: BluetoothLeAdvertiser? = null
    private var measurement: BluetoothGattCharacteristic? = null
    private val listeners = mutableSetOf<BluetoothDevice>()
    private var record: BufferedWriter? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (Status.running) return START_NOT_STICKY
        startForeground(1, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        Status.running = true
        Status.problem = 0
        awake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "hikingsteps:steps").apply { acquire(LONGEST_TRIP) }
        // 只有測試版留下這一次的原始讀數,供調整計步。每次開始都重寫。
        if (BuildConfig.DEBUG) record = runCatching { File(getExternalFilesDir(null), "trial.csv").bufferedWriter() }.getOrNull()
        startSensors()
        startBluetooth()
        main.post(tick)
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        sensors?.unregisterListener(this)
        advertiser?.stopAdvertising(advertising)
        server?.close()
        runCatching { record?.close() }
        awake?.let { if (it.isHeld) it.release() }
        Status.running = false
        Status.linked = false
        Status.cadence = 0
        super.onDestroy()
    }

    private fun startSensors() {
        val manager = getSystemService(SensorManager::class.java)
        sensors = manager
        val steps = manager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR)
        if (steps == null || !manager.registerListener(this, steps, SensorManager.SENSOR_DELAY_FASTEST, 0)) {
            Status.problem = R.string.steps_no_detector
        }
        val accelerometer = manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        if (accelerometer == null || !manager.registerListener(this, accelerometer, SAMPLE_MICROS, 0)) {
            Status.problem = R.string.steps_no_accelerometer
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onSensorChanged(event: SensorEvent) {
        val at = event.timestamp / 1_000_000
        val now = SystemClock.elapsedRealtime()
        if (event.sensor.type == Sensor.TYPE_STEP_DETECTOR) {
            cadence.onStep(at)
            note("$at,$now,system")
            return
        }
        val (x, y, z) = event.values
        note("$at,$now,raw,$x,$y,$z")
        movement.onSample(at, x, y, z)
    }

    private fun note(line: String) {
        runCatching { record?.appendLine(line) }
    }

    private val tick = object : Runnable {
        override fun run() {
            val now = SystemClock.elapsedRealtime()
            val before = Status.cadence
            Status.cadence = cadence.at(now, movement.moving(cadence.patience()))
            Status.count = cadence.count
            if (Status.cadence != before) note("$now,$now,sent,${Status.cadence}")
            Status.linked = listeners.isNotEmpty()
            send(Status.cadence)
            main.postDelayed(this, SEND_EVERY)
        }
    }

    /** 停著時也一直送 0,電腦才分得出是停下還是斷線。 */
    private fun send(cadence: Int) {
        val target = measurement ?: return
        val packet = RunningSensor.packet(cadence)
        for (device in listeners) {
            if (Build.VERSION.SDK_INT >= 33) {
                server?.notifyCharacteristicChanged(device, target, false, packet)
            } else {
                @Suppress("DEPRECATION")
                target.value = packet
                @Suppress("DEPRECATION")
                server?.notifyCharacteristicChanged(device, target, false)
            }
        }
    }

    private fun startBluetooth() {
        val manager = getSystemService(BluetoothManager::class.java)
        val adapter = manager.adapter
        if (adapter == null || !adapter.isEnabled) {
            Status.problem = R.string.steps_bluetooth_off
            return
        }
        advertiser = adapter.bluetoothLeAdvertiser
        if (advertiser == null) {
            Status.problem = R.string.steps_unsupported
            return
        }
        val steps = BluetoothGattCharacteristic(
            RunningSensor.MEASUREMENT, BluetoothGattCharacteristic.PROPERTY_NOTIFY, 0
        )
        steps.addDescriptor(
            BluetoothGattDescriptor(
                RunningSensor.SUBSCRIBE,
                BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE
            )
        )
        measurement = steps
        val service = BluetoothGattService(RunningSensor.SERVICE, BluetoothGattService.SERVICE_TYPE_PRIMARY)
        service.addCharacteristic(steps)
        service.addCharacteristic(
            BluetoothGattCharacteristic(
                RunningSensor.FEATURE, BluetoothGattCharacteristic.PROPERTY_READ, BluetoothGattCharacteristic.PERMISSION_READ
            )
        )
        server = manager.openGattServer(this, answers)
        if (server?.addService(service) != true) Status.problem = R.string.steps_bluetooth_failed
    }

    private val advertising = object : AdvertiseCallback() {
        override fun onStartFailure(errorCode: Int) {
            Log.w("HikingSteps", "advertise failed: $errorCode")
            main.post { Status.problem = if (errorCode == ADVERTISE_FAILED_FEATURE_UNSUPPORTED) R.string.steps_unsupported else R.string.steps_bluetooth_failed }
        }
    }

    /** 藍牙的回呼在別的執行緒,一律回到主執行緒處理。 */
    private val answers = object : BluetoothGattServerCallback() {
        override fun onServiceAdded(status: Int, service: BluetoothGattService) {
            main.post {   // 服務加好才廣播,電腦連進來時才看得到
                advertiser?.startAdvertising(
                    AdvertiseSettings.Builder()
                        .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
                        .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
                        .setConnectable(true).build(),
                    AdvertiseData.Builder().addServiceUuid(ParcelUuid(RunningSensor.APP)).build(),
                    advertising
                )
            }
        }

        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, state: Int) {
            if (state == BluetoothProfile.STATE_DISCONNECTED) main.post { listeners.remove(device) }
        }

        override fun onDescriptorWriteRequest(
            device: BluetoothDevice, requestId: Int, descriptor: BluetoothGattDescriptor,
            preparedWrite: Boolean, responseNeeded: Boolean, offset: Int, value: ByteArray
        ) {
            val on = value.isNotEmpty() && value[0].toInt() and 1 == 1
            main.post { if (on) listeners.add(device) else listeners.remove(device) }
            if (responseNeeded) server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value)
        }

        override fun onDescriptorReadRequest(
            device: BluetoothDevice, requestId: Int, offset: Int, descriptor: BluetoothGattDescriptor
        ) {
            server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, byteArrayOf(0, 0))
        }

        override fun onCharacteristicReadRequest(
            device: BluetoothDevice, requestId: Int, offset: Int, characteristic: BluetoothGattCharacteristic
        ) {
            server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, byteArrayOf(0, 0))
        }
    }

    private fun notification(): Notification {
        val channel = NotificationChannel(CHANNEL, getString(R.string.steps_running), NotificationManager.IMPORTANCE_LOW)
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1, Intent(this, StepService::class.java).setAction(STOP), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.steps_notification)
            .setContentTitle(getString(R.string.steps_running))
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(null, getString(R.string.steps_stop), stop).build())
            .build()
    }

    companion object {
        const val STOP = "stop"
        private const val CHANNEL = "steps"
        private const val SAMPLE_MICROS = 20_000
        private const val SEND_EVERY = 250L
        private const val LONGEST_TRIP = 4 * 60 * 60 * 1000L
    }
}
