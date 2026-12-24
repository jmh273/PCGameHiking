package com.jmh273.hikingsteps

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** 開始/停止、連線狀態與目前的步頻。 */
class MainActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var state: TextView
    private lateinit var steps: TextView
    private lateinit var toggle: Button
    private var refused = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val gap = (20 * resources.displayMetrics.density).toInt()
        val rows = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(gap, gap, gap, gap)
        }
        fun add(view: View) = rows.addView(
            view, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                .apply { bottomMargin = gap }
        )
        state = TextView(this).apply { textSize = 20f; minLines = 2 }
        steps = TextView(this).apply { textSize = 28f }
        toggle = Button(this).apply { textSize = 22f; minHeight = gap * 4; setOnClickListener { press() } }
        add(state)
        add(steps)
        add(toggle)
        add(TextView(this).apply { text = "v${BuildConfig.VERSION_NAME}"; gravity = Gravity.END })
        setContentView(ScrollView(this).apply { fitsSystemWindows = true; addView(rows) })
    }

    override fun onResume() {
        super.onResume()
        if (missing().isEmpty()) refused = false
        main.post(refresh)
    }

    override fun onPause() {
        main.removeCallbacks(refresh)
        super.onPause()
    }

    private val refresh = object : Runnable {
        override fun run() {
            state.text = when {
                refused -> getString(R.string.steps_refused)
                Status.problem != 0 -> getString(Status.problem)
                !Status.running -> ""
                Status.linked -> getString(R.string.steps_linked)
                else -> getString(R.string.steps_waiting)
            }
            steps.text = getString(R.string.steps_cadence, Status.cadence, Status.count)
            toggle.setText(if (Status.running) R.string.steps_stop else if (refused) R.string.steps_open_settings else R.string.steps_start)
            main.postDelayed(this, 200)
        }
    }

    private fun needed(): List<String> = buildList {
        add(Manifest.permission.ACTIVITY_RECOGNITION)
        if (Build.VERSION.SDK_INT >= 31) {
            add(Manifest.permission.BLUETOOTH_ADVERTISE)
            add(Manifest.permission.BLUETOOTH_CONNECT)
        }
    }

    private fun missing() = needed().filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }

    private fun press() {
        if (Status.running) {
            stopService(Intent(this, StepService::class.java))
            return
        }
        if (missing().isEmpty()) {
            start()
            return
        }
        if (refused) {   // 拒絕過就不會再跳出詢問,只能到系統設定開
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
            return
        }
        val ask = missing().toMutableList()
        if (Build.VERSION.SDK_INT >= 33) ask += Manifest.permission.POST_NOTIFICATIONS   // 不給也能用
        requestPermissions(ask.toTypedArray(), 1)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (missing().isEmpty()) start() else refused = true
    }

    private fun start() {
        refused = false
        startForegroundService(Intent(this, StepService::class.java))
    }
}
