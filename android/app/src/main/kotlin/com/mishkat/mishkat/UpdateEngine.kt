package com.mishkat.mishkat

import android.content.Context
import java.util.concurrent.atomic.AtomicBoolean

/// المنسّق الوحيد لفحص/تنزيل التحديث. كل المسارات (فتح التطبيق، المهمة
/// الدورية، زر «تحديث التطبيق»، موافقة بيانات الهاتف) بتعدّي من هنا عشان:
///  - `checkInFlight` واحد يمنع أي فحصين متزامنين،
///  - الفحص التلقائي مخنوق مرة كل ١٢ ساعة (والفحص اليدوي بيتخطى الخنق)،
///  - قرار «فيه تحديث/لا» وقرار التنزيل (Wi‑Fi vs بيانات الهاتف) في مكان واحد.
object UpdateEngine {
    private val checkInFlight: AtomicBoolean get() = UpdateState.checkInFlight

    /// فحص تلقائي في الخلفية (عند الفتح). يرجع false لو مش مستحق أو فيه فحص شغّال.
    fun requestCheck(ctx: Context, trigger: String): Boolean {
        val app = ctx.applicationContext
        val now = System.currentTimeMillis()
        if (!UpdatePolicy.isCheckDue(UpdateState.lastCheckMs(app), now, force = false)) return false
        if (!checkInFlight.compareAndSet(false, true)) return false
        UpdateState.setLastCheck(app, now)
        try {
            Thread({
                try {
                    runCheck(app, trigger)
                } catch (e: Exception) {
                    failCheck(app, trigger, e)
                } finally {
                    checkInFlight.set(false)
                }
            }, "mishkat-update-check").start()
        } catch (_: Throwable) {
            checkInFlight.set(false)
            return false
        }
        return true
    }

    /// فحص متزامن (يتنادى من خيط خلفي) ويرجّع true لو فيه إصدار أحدث.
    /// الفحص اليدوي [force] = true يتخطى خنق الـ١٢ ساعة.
    fun runCheckBlocking(ctx: Context, trigger: String, force: Boolean): Boolean {
        val app = ctx.applicationContext
        val now = System.currentTimeMillis()
        if (!UpdatePolicy.isCheckDue(UpdateState.lastCheckMs(app), now, force)) return false
        if (!checkInFlight.compareAndSet(false, true)) return false
        UpdateState.setLastCheck(app, now)
        return try {
            runCheck(app, trigger)
        } catch (e: Exception) {
            failCheck(app, trigger, e)
            false
        } finally {
            checkInFlight.set(false)
        }
    }

    private fun failCheck(app: Context, trigger: String, e: Exception) {
        UpdateState.setError(app, "check: ${e.javaClass.simpleName}")
        UpdateState.setResult(app, "فشل الفحص")
        NotificationScheduler.recordScheduleError(app, "updateCheck:$trigger", e)
    }

    private fun runCheck(app: Context, trigger: String): Boolean {
        UpdateInstaller.reconcile(app)
        val release = UpdateChecker.latestRelease(app)
        if (release == null) {
            UpdateState.setError(app, "check: لا يمكن الوصول إلى GitHub Releases")
            UpdateState.setResult(app, "فشل الفحص")
            return false
        }
        val installedName = InstalledVersion.versionName(app)
        val installedCode = InstalledVersion.versionCode(app)
        if (!UpdateChecker.isNewer(release, installedName, installedCode)) {
            UpdateState.setUpToDate(app, release.versionName, installedCode)
            UpdateState.setResult(app, "لا يوجد تحديث")
            return false
        }
        val key = release.key
        if (UpdateState.failedRelease(app) == key) {
            UpdateState.setError(app, "verify: النسخة دي فشلت قبل كده — هنستنى إصدار جديد")
            UpdateState.setResult(app, "تخطي نسخة فشل التحقق منها")
            return false
        }
        // نفس النسخة اللي جاية/جاهزة بالفعل: ما نلمسش حالتها ولا نعيد التنزيل.
        val currentStatus = UpdateState.status(app)
        if (UpdateState.release(app)?.key == key) {
            if (currentStatus == UpdateState.STATUS_READY) {
                UpdateState.setResult(app, "يوجد تحديث جاهز")
                return true
            }
            if (currentStatus == UpdateState.STATUS_DOWNLOADING) {
                UpdateState.setResult(app, "يوجد تحديث — جارٍ التنزيل")
                return true
            }
        }
        UpdateState.setAvailable(app, release, trigger)
        val result = when (UpdateInstaller.startDownload(app, release, allowMetered = false)) {
            UpdateInstaller.StartResult.STARTED -> {
                UpdateState.setResult(app, "يوجد تحديث — جارٍ التنزيل")
                true
            }
            UpdateInstaller.StartResult.NEEDS_METERED -> {
                UpdateState.setResult(app, "يوجد تحديث — ينتظر Wi-Fi أو موافقة بيانات الهاتف")
                true
            }
            UpdateInstaller.StartResult.READY -> {
                UpdateState.setResult(app, "يوجد تحديث جاهز")
                true
            }
            UpdateInstaller.StartResult.ALREADY -> {
                UpdateState.setResult(app, "يوجد تحديث")
                true
            }
            UpdateInstaller.StartResult.NOT_NEWER -> {
                UpdateState.setUpToDate(app, release.versionName, installedCode)
                UpdateState.setResult(app, "لا يوجد تحديث")
                false
            }
            UpdateInstaller.StartResult.FAILED -> {
                UpdateState.setResult(app, "فشل بدء التنزيل")
                false
            }
        }
        return result
    }

    /// موافقة صريحة على التنزيل عبر بيانات الهاتف (بعد عرض الحجم للمستخدم).
    fun allowMeteredDownload(ctx: Context): Boolean {
        val app = ctx.applicationContext
        if (!UpdateState.needsMeteredConsent(app)) return false
        val release = UpdateState.release(app) ?: return false
        return when (UpdateInstaller.startDownload(app, release, allowMetered = true)) {
            UpdateInstaller.StartResult.STARTED -> {
                UpdateState.setResult(app, "يوجد تحديث — جارٍ التنزيل على بيانات الهاتف")
                true
            }
            UpdateInstaller.StartResult.READY,
            UpdateInstaller.StartResult.ALREADY -> true
            UpdateInstaller.StartResult.NEEDS_METERED -> false
            UpdateInstaller.StartResult.NOT_NEWER -> false
            UpdateInstaller.StartResult.FAILED -> {
                UpdateState.setResult(app, "فشل بدء التنزيل")
                false
            }
        }
    }
}
