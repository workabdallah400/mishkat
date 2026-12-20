package com.mishkat.mishkat

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.LocationManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/// بث اتجاه البوصلة للقبلة — منقول من MainActivity مع التقسيم.
///
/// شكل البيانات المبعوتة على `mishkat/compass` (ص١١) — خريطة:
///   heading: Double — الاتجاه بالدرجات (٠=شمال، ٩٠=شرق)، مصحّح
///     للشمال الحقيقي لو الانحراف المغناطيسي متاح، وإلا مغناطيسي.
///   magneticHeading: Double — الاتجاه المغناطيسي الخام دايمًا.
///   accuracy: Int — حالة دقة الحساس الفعلية (SensorManager:
///     ‎-1 لا اتصال، ٠ غير موثوقة، ١ منخفضة، ٢ متوسطة، ٣ عالية).
///   headingAccuracyDeg: Double? — تقدير خطأ الاتجاه بالدرجات من
///     مستشعر الدوران لو متاح، وإلا null.
///   declination: Double? — الانحراف المغناطيسي بالدرجات (موجب=شرق)
///     من نموذج GeomagneticField في النظام حسب آخر موقع معروف،
///     وإلا null (مفيش إذن/موقع — ما بنخترعش قيمة).
///   declinationApplied: Boolean — هل heading مصحّح فعلًا؟
/// شاشة القبلة في Dart لازم تقرا الخريطة دي (مع قبول رقم قديم كبديل).
object CompassBridge {
    fun attach(activity: MainActivity, messenger: BinaryMessenger) {
        EventChannel(messenger, "mishkat/compass")
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var listener: SensorEventListener? = null

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val sm = activity.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
                    val sensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
                    if (sensor == null) {
                        events?.error("NO_SENSOR", "مستشعر البوصلة غير متاح", null)
                        return
                    }
                    val l = object : SensorEventListener {
                        private val rot = FloatArray(9)
                        private val ori = FloatArray(3)
                        private var accuracy = SensorManager.SENSOR_STATUS_UNRELIABLE
                        private var declination: Double? = declinationDeg(activity)
                        private var declinationAtMs = System.currentTimeMillis()

                        override fun onSensorChanged(event: SensorEvent) {
                            accuracy = event.accuracy
                            SensorManager.getRotationMatrixFromVector(rot, event.values)
                            SensorManager.getOrientation(rot, ori)
                            val magnetic =
                                (Math.toDegrees(ori[0].toDouble()) + 360.0) % 360.0
                            val now = System.currentTimeMillis()
                            if (now - declinationAtMs > 60_000L) {
                                declinationAtMs = now
                                declination = declinationDeg(activity)
                            }
                            val decl = declination
                            val heading = if (decl != null) {
                                (magnetic + decl + 360.0) % 360.0
                            } else {
                                magnetic
                            }
                            val headingAccuracy = if (
                                event.values.size >= 5 && event.values[4] >= 0f
                            ) {
                                Math.toDegrees(event.values[4].toDouble())
                            } else {
                                null
                            }
                            events?.success(
                                hashMapOf<String, Any?>(
                                    "heading" to heading,
                                    "magneticHeading" to magnetic,
                                    "accuracy" to accuracy,
                                    "headingAccuracyDeg" to headingAccuracy,
                                    "declination" to decl,
                                    "declinationApplied" to (decl != null),
                                ),
                            )
                        }

                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                            this.accuracy = accuracy
                        }
                    }
                    listener = l
                    sm.registerListener(l, sensor, SensorManager.SENSOR_DELAY_UI)
                }

                override fun onCancel(arguments: Any?) {
                    val sm = activity.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                    listener?.let { sm?.unregisterListener(it) }
                    listener = null
                }
            })
    }

    /// الانحراف المغناطيسي من نموذج النظام (GeomagneticField) حسب آخر
    /// موقع معروف — من غير طلب موقع جديد ومن غير تخزين. لو مفيش إذن
    /// أو موقع حديث كفاية نرجّع null بدل ما نخترع قيمة.
    private fun declinationDeg(context: Context): Double? {
        return try {
            val granted = context.checkSelfPermission(
                Manifest.permission.ACCESS_FINE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED ||
                context.checkSelfPermission(
                    Manifest.permission.ACCESS_COARSE_LOCATION,
                ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return null
            val lm = context.getSystemService(Context.LOCATION_SERVICE)
                as? LocationManager ?: return null
            val now = System.currentTimeMillis()
            var best: android.location.Location? = null
            for (provider in listOf(
                LocationManager.GPS_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.PASSIVE_PROVIDER,
            )) {
                val loc = try {
                    lm.getLastKnownLocation(provider)
                } catch (_: Exception) {
                    null
                } ?: continue
                // الانحراف بيتغيّر ببطء مع المكان، لكن موقع أقدم من
                // ٣٠ يوم ممكن يكون من بلد تانية بعد سفر.
                if (now - loc.time > 30L * 24L * 60L * 60L * 1000L) continue
                if (best == null || loc.time > best!!.time) best = loc
            }
            val loc = best ?: return null
            GeomagneticField(
                loc.latitude.toFloat(),
                loc.longitude.toFloat(),
                loc.altitude.toFloat(),
                now,
            ).declination.toDouble()
        } catch (_: Exception) {
            null
        }
    }
}