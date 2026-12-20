package com.mishkat.mishkat

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/// ودجت الشاشة الرئيسية: يعرض الآية الحالية واسم وموعد الصلاة القادمة.
/// التحديث: دوري من updatePeriodMillis في XML الودجت، وكمان منبّه
/// غير دقيق بنجدوله هنا لوقت الصلاة القادمة (+دقيقة) أو بعد ٣٠ دقيقة
/// أيهما أقرب — فالاسم ما يفضلش قديم بعد عبور وقت صلاة (ص١٥)،
/// من غير أي سطر مانيفست إضافي (الـreceiver مسجّل أصلًا).
class MishkatWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            updateOne(context, appWidgetManager, id)
        }
        scheduleNextRefresh(context)
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        scheduleNextRefresh(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        try {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            am?.cancel(refreshPendingIntent(context))
        } catch (_: Exception) {
        }
    } 

    companion object {
        fun updateAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, MishkatWidgetProvider::class.java))
            for (id in ids) {
                updateOne(context, mgr, id)
            }
            if (ids.isNotEmpty()) scheduleNextRefresh(context)
        }

        private fun refreshPendingIntent(context: Context): PendingIntent {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, MishkatWidgetProvider::class.java),
            )
            val intent = Intent(context, MishkatWidgetProvider::class.java).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            }
            return PendingIntent.getBroadcast(
                context,
                710010,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        /// منبّه تحديث غير دقيق: عند الصلاة القادمة + دقيقة، أو بعد
        /// ٣٠ دقيقة كحد أقصى. set() العادية ما تحتاجش إذن منبّه دقيق.
        fun scheduleNextRefresh(context: Context) {
            try {
                val now = System.currentTimeMillis()
                val nextPrayer = nextPrayer(context)?.second
                var trigger = now + 30 * 60_000L
                if (nextPrayer != null && nextPrayer + 60_000L < trigger) {
                    trigger = nextPrayer + 60_000L
                }
                if (trigger < now + 60_000L) trigger = now + 60_000L
                val am = context.getSystemService(Context.ALARM_SERVICE)
                    as? AlarmManager ?: return
                am.set(AlarmManager.RTC, trigger, refreshPendingIntent(context))
            } catch (_: Exception) {
            }
        }

        /// اسم ووقت الصلاة القادمة من نفس الجدولة المخزّنة اللي بيقراها
        /// NotificationScheduler (العنوان «حان وقت الفجر» مثلًا).
        private fun nextPrayer(context: Context): Pair<String?, Long>? {
            val stored = context.getSharedPreferences(
                "mishkat_notifications",
                Context.MODE_PRIVATE,
            ).getString("prayers", null)
            val now = System.currentTimeMillis()
            var bestName: String? = null
            var bestTime: Long? = null
            if (stored != null) {
                try {
                    val arr = org.json.JSONArray(stored)
                    for (i in 0 until arr.length()) {
                        val o = arr.getJSONObject(i)
                        val time = o.getLong("timeMillis")
                        if (time > now && (bestTime == null || time < bestTime!!)) {
                            bestTime = time
                            bestName = o.optString("title")
                                .removePrefix("حان وقت ")
                                .trim()
                                .ifEmpty { null }
                        }
                    }
                } catch (_: Exception) {
                }
            }
            val time = bestTime ?: NotificationScheduler.nextPrayerTime(context)
                ?: return null
            return bestName to time
        } 

        private fun updateOne(context: Context, mgr: AppWidgetManager, id: Int) {
            val views = RemoteViews(context.packageName, R.layout.mishkat_widget)
            val index = AyahRepository.currentIndex(context)
            val entry = try {
                AyahRepository.at(context, index)
            } catch (_: Exception) {
                null
            }
            views.setTextViewText(
                R.id.widget_ayah,
                entry?.text ?: "﴿ وَمَا تَوْفِيقِي إِلَّا بِاللَّهِ ﴾",
            )
            views.setTextViewText(
                R.id.widget_ref,
                entry?.reference ?: "مِشكاة",
            )
            val next = nextPrayer(context)
            val prayerLabel = if (next != null) {
                val fmt = SimpleDateFormat("h:mm a", Locale("ar", "EG"))
                val name = next.first
                if (name != null) {
                    "الصلاة القادمة: $name · ${fmt.format(Date(next.second))}"
                } else {
                    "الصلاة القادمة: ${fmt.format(Date(next.second))}"
                }
            } else {
                "مِشكاة · نورك اليومي"
            } 
            views.setTextViewText(R.id.widget_prayer, prayerLabel)

            val pi = PendingIntent.getActivity(
                context,
                id,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pi)
            mgr.updateAppWidget(id, views)
        }
    }
}
