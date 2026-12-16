package com.mishkat.mishkat

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// قناة «mishkat/store»: حفظ الإعدادات ومشاركة النسخة الاحتياطية وصورة الآية.
/// منقولة من MainActivity مع التقسيم — بدون أي حزمة خارجية.
object StoreBridge {
    fun attach(activity: MainActivity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "mishkat/store")
            .setMethodCallHandler { call, result ->
                with(activity) {
                    when (call.method) {
                        "load" -> result.success(SettingsStore.loadEnvelope(this))
                        "save" -> {
                            val json = call.argument<String>("json") ?: ""
                            val saved = json.isNotEmpty() &&
                                SettingsStore.save(this, json)
                            if (saved) MishkatWidgetProvider.updateAll(this)
                            // false = اترفض/اتحوّل للاسترجاع (وضع حماية) —
                            // Dart لازم يعرف بدل ما يفترض النجاح.
                            result.success(saved)
                        }
                        "saveProtected" -> {
                            val json = call.argument<String>("json") ?: ""
                            result.success(
                                json.isNotEmpty() &&
                                    SettingsStore.saveProtected(this, json),
                            )
                        }
                        "clearProtection" ->
                            result.success(SettingsStore.clearProtection(this))
                        "shareBackup" -> {
                            val json = call.argument<String>("json")
                            if (json.isNullOrEmpty()) {
                                result.success(false)
                                return@setMethodCallHandler
                            }
                            try {
                                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = "text/plain"
                                    putExtra(Intent.EXTRA_SUBJECT, "نسخة احتياطية — مِشكاة")
                                    putExtra(Intent.EXTRA_TEXT, json)
                                }
                                startActivity(
                                    Intent.createChooser(sendIntent, "حفظ النسخة الاحتياطية"),
                                )
                                // true = قائمة المشاركة اتفتحت بس؛ اختيار
                                // الوجهة والحفظ الفعلي عند المستخدم بعد كده.
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                        "shareText" -> {
                            val text = call.argument<String>("text") ?: ""
                            val subject = call.argument<String>("subject")
                                ?.takeIf { it.isNotBlank() } ?: "مشاركة"
                            if (text.isBlank()) {
                                result.success(false)
                                return@setMethodCallHandler
                            }
                            try {
                                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = "text/plain"
                                    putExtra(Intent.EXTRA_SUBJECT, subject)
                                    putExtra(Intent.EXTRA_TEXT, text)
                                }
                                startActivity(Intent.createChooser(sendIntent, subject))
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                        "shareImage" -> {
                            val bytes = call.argument<ByteArray>("bytes")
                            val text = call.argument<String>("text") ?: ""
                            if (bytes == null || bytes.isEmpty()) {
                                result.success(false)
                                return@setMethodCallHandler
                            }
                            try {
                                val dir = File(cacheDir, "shared").apply { mkdirs() }
                                val file = File(dir, "mishkat_ayah.png")
                                file.writeBytes(bytes)
                                val uri = FileProvider.getUriForFile(
                                    this,
                                    "$packageName.fileprovider",
                                    file,
                                )
                                val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = "image/png"
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    if (text.isNotEmpty()) {
                                        putExtra(Intent.EXTRA_TEXT, text)
                                    }
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivity(
                                    Intent.createChooser(shareIntent, "مشاركة الآية"),
                                )
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                        else -> result.notImplemented()
                    }
                }
            }
    }
}