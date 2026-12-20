package com.mishkat.mishkat

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/// قناة «mishkat/location»: الأذونات والموقع الحالي وفتح الخرائط.
/// الموقع لا يُخزَّن ولا يُرسَل — يُستخدم لحساب أقرب مسجد/محافظة فقط.
object LocationBridge {
    /// كل طلبات الإذن المنتظرة — طلب متزامن تاني ما يكتبش فوق الأول
    /// فيعلّق الـFuture بتاعه للأبد (ص١٢). الكل بيكمل بنفس النتيجة.
    private val pendingResults = mutableListOf<MethodChannel.Result>()

    fun attach(activity: MainActivity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "mishkat/location")
            .setMethodCallHandler { call, result ->
                with(activity) {
                    when (call.method) {
                        "granted" -> result.success(hasLocationPermission())

                        "requestPermission" -> {
                            if (hasLocationPermission()) {
                                result.success(true)
                            } else {
                                val first = pendingResults.isEmpty()
                                pendingResults.add(result)
                                if (first) {
                                    try {
                                        ActivityCompat.requestPermissions(
                                            activity,
                                            arrayOf(
                                                Manifest.permission.ACCESS_FINE_LOCATION,
                                                Manifest.permission.ACCESS_COARSE_LOCATION,
                                            ),
                                            1002,
                                        )
                                    } catch (_: Exception) {
                                        val waiting = pendingResults.toList()
                                        pendingResults.clear()
                                        waiting.forEach { it.success(false) }
                                    }
                                }
                            }
                        }

                        "current" -> currentLocation(result)

                        "servicesEnabled" -> {
                            val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                            val enabled = if (Build.VERSION.SDK_INT >= 28) {
                                lm?.isLocationEnabled ?: false
                            } else {
                                @Suppress("DEPRECATION")
                                (lm?.isProviderEnabled(LocationManager.GPS_PROVIDER) ?: false) ||
                                    @Suppress("DEPRECATION")
                                    (lm?.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ?: false)
                            }
                            result.success(enabled)
                        }

                        "openLocationSettings" -> {
                            // بديل لرومات ما تعرفش صفحة الموقع (ص١٣):
                            // صفحة التطبيق العامة في الإعدادات.
                            val opened = try {
                                startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                                true
                            } catch (_: Exception) {
                                try {
                                    startActivity(
                                        Intent(
                                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                            Uri.parse("package:$packageName"),
                                        ),
                                    )
                                    true
                                } catch (_: Exception) {
                                    false
                                }
                            }
                            result.success(opened)
                        }

                        "openMaps" -> {
                            val lat = call.argument<Double>("lat")
                            val lon = call.argument<Double>("lon")
                            val label = call.argument<String>("label") ?: "مسجد"
                            if (lat == null || lon == null) {
                                result.success(false)
                                return@setMethodCallHandler
                            }
                            val uri = Uri.parse("geo:$lat,$lon?q=$lat,$lon(${Uri.encode(label)})")
                            val opened = try {
                                startActivity(Intent(Intent.ACTION_VIEW, uri))
                                true
                            } catch (_: Exception) {
                                // بديل أبسط من غير اسم: geo خام.
                                try {
                                    startActivity(
                                        Intent(
                                            Intent.ACTION_VIEW,
                                            Uri.parse("geo:$lat,$lon"),
                                        ),
                                    )
                                    true
                                } catch (_: Exception) {
                                    false
                                }
                            }
                            result.success(opened)
                        }

                        else -> result.notImplemented()
                    }
                }
            }
    }

    fun onPermissionResult(
        activity: MainActivity,
        requestCode: Int,
        grantResults: IntArray,
    ) {
        if (requestCode != 1002) return
        val waiting = pendingResults.toList()
        pendingResults.clear()
        val granted = activity.hasLocationPermission()
        waiting.forEach { it.success(granted) }
    }
}

private fun MainActivity.hasLocationPermission(): Boolean =
    checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
        PackageManager.PERMISSION_GRANTED ||
        checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
        PackageManager.PERMISSION_GRANTED

/// دقة صفر (أو غايبة) معناها «غير معروفة» مش ممتازة — بنعاملها
/// كأسوأ دقة في أي مقارنة، وما نبعتهاش لـDart كأنها صفر متر.
private fun effectiveAccuracy(loc: Location): Float =
    if (loc.hasAccuracy() && loc.accuracy > 0f) loc.accuracy else 10_000f

/// اختيار أفضل قراءة معروفة: الأحدث والأدق، مش الأحدث بس.
private fun MainActivity.bestLastKnown(lm: LocationManager): Location? {
    val now = System.currentTimeMillis()
    var best: Location? = null
    var bestScore = Double.MAX_VALUE
    for (provider in listOf(
        LocationManager.GPS_PROVIDER,
        LocationManager.NETWORK_PROVIDER,
        LocationManager.PASSIVE_PROVIDER,
    )) {
        val loc = try {
            lm.getLastKnownLocation(provider)
        } catch (_: SecurityException) {
            null
        } catch (_: Exception) {
            null
        } ?: continue
        val ageSec = ((now - loc.time).coerceAtLeast(0L)) / 1000.0
        // كل ثانية قدم بتزود الجزاء، والدقة بالمتر بتزود الجزاء.
        val score = ageSec * 4.0 + effectiveAccuracy(loc)
        if (score < bestScore) {
            bestScore = score
            best = loc
        }
    }
    return best
}

private fun locationMap(loc: Location): Map<String, Double?> = mapOf(
    "lat" to loc.latitude,
    "lon" to loc.longitude,
    // null = الدقة غير معروفة (كانت صفر/غايبة)، مش صفر متر.
    "accuracy" to if (loc.hasAccuracy() && loc.accuracy > 0f) {
        loc.accuracy.toDouble()
    } else {
        null
    },
)

/// يرجّع آخر موقع فورًا لو حديث، وإلا يطلب قراءة جديدة (GPS/شبكة) بمهلة ١٠ ثوانٍ.
private fun MainActivity.currentLocation(result: MethodChannel.Result) {
    if (!hasLocationPermission()) {
        result.success(null)
        return
    }
    val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
    if (lm == null) {
        result.success(null)
        return
    }
    val last = bestLastKnown(lm)
    // قراءة حديثة ودقيقة كفاية → نرجّعها فورًا.
    if (last != null &&
        System.currentTimeMillis() - last.time < 20_000L &&
        effectiveAccuracy(last) <= 120f
    ) {
        result.success(locationMap(last))
        return
    }
    if (Build.VERSION.SDK_INT < 30) {
        val fresh = last?.takeIf {
            System.currentTimeMillis() - it.time < 10 * 60_000L
        }
        result.success(fresh?.let { locationMap(it) })
        return
    }

    val done = AtomicBoolean(false)
    val handler = Handler(Looper.getMainLooper())
    // نستخدم آخر قراءة كبداية فقط لو حديثة (أقل من ١٠ دقائق)، وإلا ننتظر قراءة جديدة.
    val now = System.currentTimeMillis()
    var best: Location? = last?.takeIf { now - it.time < 10 * 60_000L }
    fun finish(loc: Location?) {
        if (done.compareAndSet(false, true)) {
            handler.removeCallbacksAndMessages(null)
            result.success(loc?.let { locationMap(it) })
        }
    }
    // مهلة ١٠ ثوانٍ: نختار أدق قراءة وصلت، مش أول قراءة.
    handler.postDelayed({ finish(best) }, 10_000L)

    val onFix: (Location?) -> Unit = { loc ->
        if (loc != null && !done.get()) {
            val current = best
            if (current == null ||
                effectiveAccuracy(loc) < effectiveAccuracy(current) ||
                (effectiveAccuracy(loc) <= effectiveAccuracy(current) &&
                    loc.time > current.time)
            ) {
                best = loc
            }
            // دقة جيدة معروفة (GPS) → ما نستناش باقي المهلة.
            if (effectiveAccuracy(loc) <= 40f) finish(loc)
        }
    }
    val consumer = java.util.function.Consumer<Location> { onFix(it) }

    val providers = buildList {
        if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            add(LocationManager.GPS_PROVIDER)
        }
        if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
            add(LocationManager.NETWORK_PROVIDER)
        }
        if (lm.isProviderEnabled(LocationManager.PASSIVE_PROVIDER)) {
            add(LocationManager.PASSIVE_PROVIDER)
        }
    }
    if (providers.isEmpty()) {
        finish(best)
        return
    }
    for (provider in providers) {
        try {
            lm.getCurrentLocation(provider, null, mainExecutor, consumer)
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }
    }
}