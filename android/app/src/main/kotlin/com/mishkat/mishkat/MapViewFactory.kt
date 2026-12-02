package com.mishkat.mishkat

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.view.View
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONArray
import org.json.JSONObject

/// خريطة أونلاين داخل WebView — بدون أي حزمة خارجية.
/// الصفحة والأصول (Leaflet) محفوظة داخل التطبيق؛ الاتصال الوحيد هو بلاطات الخريطة.
class MapViewFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        MapPlatformView(context, args as? Map<*, *>, messenger, viewId)
}

class MapPlatformView(
    context: Context,
    private val params: Map<*, *>?,
    messenger: BinaryMessenger,
    viewId: Int,
) : PlatformView {
    private val webView: WebView = WebView(context)
    private var pendingJson: String = buildJson(params)
    private var loaded = false
    private val channel = MethodChannel(messenger, "mishkat/map_$viewId")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setData" -> {
                    val json = buildJson(call.arguments as? Map<*, *>)
                    if (loaded) {
                        webView.evaluateJavascript("window.setData($json);", null)
                    } else {
                        pendingJson = json
                    }
                    result.success(true)
                }
                "setViewport" -> {
                    val json = buildViewportJson(call.arguments as? List<*>)
                    if (loaded) {
                        webView.evaluateJavascript("window.setViewport($json);", null)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        @SuppressLint("SetJavaScriptEnabled")
        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = false
            allowFileAccess = false
            @Suppress("DEPRECATION")
            allowFileAccessFromFileURLs = false
            @Suppress("DEPRECATION")
            allowUniversalAccessFromFileURLs = false
            allowContentAccess = false
            setSupportZoom(false)
            builtInZoomControls = false
            displayZoomControls = false
            mediaPlaybackRequiresUserGesture = true
            userAgentString = "$userAgentString Mishkat/1.0"
        }
        webView.setBackgroundColor(Color.parseColor("#0A1420"))
        webView.isVerticalScrollBarEnabled = false
        webView.isHorizontalScrollBarEnabled = false
        webView.setOnLongClickListener { true }
        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                loaded = true
                view?.evaluateJavascript("window.MISHKAT_NATIVE=true;", null)
                if (pendingJson.isNotEmpty()) {
                    view?.evaluateJavascript("window.setData($pendingJson);", null)
                }
            }

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?,
            ): Boolean {
                val uri = request?.url ?: return false
                // الخريطة تبلّغ عن الحدود المعروضة عشان نبعت لها مساجد المنطقة.
                if (uri.scheme == "mishkat" && uri.host == "bounds") {
                    val args = hashMapOf<String, Any?>(
                        "n" to uri.getQueryParameter("n")?.toDoubleOrNull(),
                        "s" to uri.getQueryParameter("s")?.toDoubleOrNull(),
                        "e" to uri.getQueryParameter("e")?.toDoubleOrNull(),
                        "w" to uri.getQueryParameter("w")?.toDoubleOrNull(),
                        "z" to uri.getQueryParameter("z")?.toIntOrNull(),
                    )
                    channel.invokeMethod("viewport", args)
                    return true
                }
                // نسمح بالصفحة المحلية فقط — أي رابط خارجي يتقفل.
                return !(uri.scheme == "file" && uri.path?.startsWith("/android_asset/") == true)
            }
        }
        webView.loadUrl("file:///android_asset/flutter_assets/assets/map/map.html")
    }

    override fun getView(): View = webView

    override fun dispose() {
        try {
            webView.loadUrl("about:blank")
            webView.destroy()
        } catch (_: Exception) {
        }
    }

    private fun buildJson(map: Map<*, *>?): String {
        val root = JSONObject()
        val lat = (map?.get("lat") as? Number)?.toDouble()
        val lon = (map?.get("lon") as? Number)?.toDouble()
        val hasYou = map?.get("hasYou") as? Boolean ?: (lat != null && lon != null)
        root.put("lat", lat ?: 30.0444)
        root.put("lon", lon ?: 31.2357)
        root.put("hasYou", hasYou)
        root.put("zoom", (map?.get("zoom") as? Number)?.toInt() ?: 15)

        val mosques = JSONArray()
        val list = map?.get("mosques") as? List<*>
        list?.forEach { item ->
            val m = item as? Map<*, *> ?: return@forEach
            val obj = JSONObject()
            obj.put("n", m["n"] as? String ?: "مسجد")
            obj.put("la", (m["la"] as? Number)?.toDouble() ?: 0.0)
            obj.put("lo", (m["lo"] as? Number)?.toDouble() ?: 0.0)
            obj.put("d", m["d"] as? String ?: "")
            obj.put("sel", m["sel"] as? Boolean ?: false)
            mosques.put(obj)
        }
        root.put("mosques", mosques)
        return root.toString()
    }

    private fun buildViewportJson(list: List<*>?): String {
        val arr = JSONArray()
        list?.forEach { item ->
            val m = item as? Map<*, *> ?: return@forEach
            val obj = JSONObject()
            obj.put("n", m["n"] as? String ?: "مسجد")
            obj.put("la", (m["la"] as? Number)?.toDouble() ?: 0.0)
            obj.put("lo", (m["lo"] as? Number)?.toDouble() ?: 0.0)
            obj.put("a", m["a"] as? String ?: "")
            arr.put(obj)
        }
        return arr.toString()
    }
}
