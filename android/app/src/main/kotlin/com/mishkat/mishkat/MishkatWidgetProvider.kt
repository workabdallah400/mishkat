package com.mishkat.mishkat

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

/// ودجت الشاشة الرئيسية: يعرض الآية الحالية وموعد الصلاة القادمة.
class MishkatWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            updateOne(context, appWidgetManager, id)
        }
    }

    companion object {
        fun updateAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, MishkatWidgetProvider::class.java))
            for (id in ids) {
                updateOne(context, mgr, id)
            }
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
            val nextPrayer = NotificationScheduler.nextPrayerTime(context)
            val prayerLabel = if (nextPrayer != null) {
                val fmt = SimpleDateFormat("h:mm a", Locale("ar", "EG"))
                "الصلاة القادمة: ${fmt.format(Date(nextPrayer))}"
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
