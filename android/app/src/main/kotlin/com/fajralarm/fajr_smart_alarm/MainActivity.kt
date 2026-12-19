package com.fajralarm.fajr_smart_alarm

import android.app.NotificationManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: android.content.Context): FlutterEngine =
        Renewal.acquire(context, true)

    override fun shouldDestroyEngineWithHost() = false

    override fun onDestroy() {
        super.onDestroy()
        Renewal.release(true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "fajr_smart_alarm/platform",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasStepCounter" -> {
                    val sensors = getSystemService(SENSOR_SERVICE) as? SensorManager
                    result.success(sensors?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null)
                }
                "canUseFullScreenIntent" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        val manager = getSystemService(NotificationManager::class.java)
                        result.success(manager.canUseFullScreenIntent())
                    } else {
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
