package com.example.vivero_ia

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import kotlin.math.atan2
import kotlin.math.sqrt

class MainActivity : FlutterActivity() {
    private val channelName = "app.agrovision/device_tilt"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var sensorManager: SensorManager? = null
                private var listener: SensorEventListener? = null
                private var smoothPitch = 50.0
                private var smoothRoll = 0.0

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val mgr = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                    sensorManager = mgr
                    val accel = mgr?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                    if (accel == null) {
                        events?.success(mapOf("available" to false))
                        return
                    }

                    listener = object : SensorEventListener {
                        override fun onSensorChanged(event: SensorEvent) {
                            val gx = event.values[0].toDouble()
                            val gy = event.values[1].toDouble()
                            val gz = event.values[2].toDouble()

                            // Pitch de captura: 0° = móvil vertical apuntando al frente;
                            // 90° = móvil horizontal apuntando cenitalmente hacia abajo.
                            val normHorizontal = sqrt(gx * gx + gy * gy).coerceAtLeast(0.001)
                            val rawPitch = Math.toDegrees(atan2(kotlin.math.abs(gz), normHorizontal))
                                .coerceIn(0.0, 90.0)

                            // Roll lateral del horizonte: 0° = nivelado horizontalmente
                            val rawRoll = Math.toDegrees(atan2(gx, gy.coerceAtLeast(0.1)))
                                .coerceIn(-60.0, 60.0)

                            // Filtro paso-bajo exponencial para UI fluida sin vibraciones
                            smoothPitch = smoothPitch * 0.78 + rawPitch * 0.22
                            smoothRoll = smoothRoll * 0.78 + rawRoll * 0.22

                            events?.success(
                                mapOf(
                                    "available" to true,
                                    "pitch" to smoothPitch,
                                    "roll" to smoothRoll
                                )
                            )
                        }

                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                    }

                    mgr.registerListener(listener, accel, SensorManager.SENSOR_DELAY_UI)
                }

                override fun onCancel(arguments: Any?) {
                    listener?.let { sensorManager?.unregisterListener(it) }
                    listener = null
                }
            })
    }
}
