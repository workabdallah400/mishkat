package com.mishkat.mishkat

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/// قناة `mishkat/updater` — واجهة Dart للفحص/التنزيل/التثبيت.
///
///   status            → خريطة الحالة الكاملة (status/lastDownloaded/sizeBytes/
///                        needsMeteredConsent/latestVersionName/scheduled…)
///   checkNow          → فحص يدوي فوري (يتخطى خنق الـ١٢ ساعة)، ويرجع true لو
///                        طلع إصدار أحدث
///   downloadOnMetered → موافقة صريحة على تنزيل النسخة الحالية عبر بيانات الهاتف
///   installNow        → يفتح مثبّت النظام للنسخة النازلة (أو شاشة إذن التطبيقات
///                        غير المعروفة)، ويعيد true لو الشاشة اتفتحت
///
/// كل المعالجات تشتغل في خيط خلفي والردّ يرجع على الـmain thread. الفحص كله
/// بيمرّ على UpdateEngine عشان العلم الواحد والخنق الموحّد.
object UpdateBridge {
    const val CHANNEL = "mishkat/updater"

    private var channel: MethodChannel? = null

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        val app: Context = activity.applicationContext
        val main = Handler(Looper.getMainLooper())
        channel = MethodChannel(messenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                val reply: (Any?) -> Unit = { value -> main.post { result.success(value) } }
                when (call.method) {
                    "status" -> Thread({
                        // مواءمة مع DownloadManager الأول: البث ممكن ما يوصلش
                        // لو التطبيق كان مقفول وقت اكتمال التنزيل.
                        UpdateInstaller.reconcile(app)
                        reply(UpdateState.snapshot(app))
                    }, "mishkat-update-status").start()

                    "checkNow" -> Thread({
                        val newer = try {
                            UpdateEngine.runCheckBlocking(app, "dart", force = true)
                        } catch (e: Exception) {
                            NotificationScheduler.recordScheduleError(app, "updateCheckBridge", e)
                            false
                        }
                        reply(newer)
                    }, "mishkat-update-check").start()

                    "downloadOnMetered" -> Thread({
                        val started = try {
                            UpdateEngine.allowMeteredDownload(app)
                        } catch (e: Exception) {
                            NotificationScheduler.recordScheduleError(app, "updateMeteredBridge", e)
                            false
                        }
                        reply(started)
                    }, "mishkat-update-metered").start()

                    "installNow" -> Thread({
                        val name = UpdateState.apkName(app) ?: ""
                        val opened = try {
                            UpdateInstaller.install(app, name)
                        } catch (e: Exception) {
                            NotificationScheduler.recordScheduleError(app, "updateInstallBridge", e)
                            false
                        }
                        reply(opened)
                    }, "mishkat-update-install").start()

                    else -> main.post { result.notImplemented() }
                }
            }
        }
    }

    fun detach() {
        try {
            channel?.setMethodCallHandler(null)
        } catch (_: Exception) {
        }
        channel = null
    }
}
