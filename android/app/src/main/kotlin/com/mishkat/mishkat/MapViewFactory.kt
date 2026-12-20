package com.mishkat.mishkat

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.view.View
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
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
///
/// إشارة خطأ جديدة لفريق Dart: على قناة `mishkat/map_<viewId>` بيتبعت
/// `mapError` بخريطة {code: Int, description: String?, url: String?,
/// mainFrame: Boolean} عند فشل تحميل الصفحة (mainFrame=true، وبيتعرض
/// بديل عربي واضح بزر إعادة محاولة) أو أول فشل بلاطة/مورد فرعي في
/// كل تحميل (mainFrame=false — غالبًا أوفلاين). Dart يقدر يعرض بانر
/// «الخريطة مش متاحة» بدل الفراغ الصامت.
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
    private var pendingViewportJson: String? = null
    private var loaded = false
    private var disposed = false
    private var subresourceErrorSent = false
    private val channel = MethodChannel(messenger, "mishkat/map_$viewId")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setData" -> {
                    val json = buildJson(call.arguments as? Map<*, *>)
                    pendingJson = json
                    if (loaded && !disposed) {
                        webView.evaluateJavascript(
                            "if(window.setData){window.setData($json);}",
                            null,
                        )
                    }
                    result.success(true)
                }
                "setViewport" -> {
                    val json = buildViewportJson(call.arguments as? List<*>)
                    pendingViewportJson = json
                    if (loaded && !disposed) {
                        webView.evaluateJavascript(
                            "if(window.setViewport){window.setViewport($json);}",
                            null,
                        )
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
                if (disposed) return
                // صفحة البديل عند الخطأ مش هي الخريطة: ما نعلّمهاش جاهزة.
                if (url != null && !url.startsWith("file:///android_asset/")) return
                loaded = true
                view?.evaluateJavascript("window.MISHKAT_NATIVE=true;", null)
                if (pendingJson.isNotEmpty()) {
                    view?.evaluateJavascript(
                        "if(window.setData){window.setData($pendingJson);}",
                        null,
                    )
                }
                pendingViewportJson?.let { json ->
                    view?.evaluateJavascript(
                        "if(window.setViewport){window.setViewport($json);}",
                        null,
                    )
                }
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?,
            ) {
                val mainFrame = request?.isForMainFrame == true
                if (mainFrame) {
                    loaded = false
                    notifyMapError(
                        error?.errorCode ?: -1,
                        error?.description?.toString(),
                        request?.url?.toString(),
                        true,
                    )
                    showMapFallback(view)
                } else if (!subresourceErrorSent) {
                    // بلاطة/مورد فشل (غالبًا أوفلاين): نبلّغ مرة واحدة
                    // في التحميل بدل سيل أخطاء، والخريطة نفسها شغالة.
                    subresourceErrorSent = true
                    notifyMapError(
                        error?.errorCode ?: -1,
                        error?.description?.toString(),
                        request?.url?.toString(),
                        false,
                    )
                }
            }

            override fun onReceivedHttpError(
                view: WebView?,
                request: WebResourceRequest?,
                errorResponse: WebResourceResponse?,
            ) {
                if (request?.isForMainFrame == true) {
                    loaded = false
                    notifyMapError(
                        errorResponse?.statusCode ?: -1,
                        errorResponse?.reasonPhrase,
                        request.url?.toString(),
                        true,
                    )
                    showMapFallback(view)
                }
            } 

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?,
            ): Boolean {
                val uri = request?.url ?: return false
                if (uri.scheme == "mishkat" && uri.host == "retry") {
                    loaded = false
                    subresourceErrorSent = false
                    view?.loadUrl("file:///android_asset/flutter_assets/assets/map/map.html")
                    return true
                }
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

    private fun notifyMapError(
        code: Int,
        description: String?,
        url: String?,
        mainFrame: Boolean,
    ) {
        if (disposed) return
        try {
            channel.invokeMethod(
                "mapError",
                hashMapOf<String, Any?>(
                    "code" to code,
                    "description" to description,
                    "url" to url,
                    "mainFrame" to mainFrame,
                ),
            )
        } catch (_: Exception) {
        }
    }

    /// بديل واضح بدل فراغ صامت لو صفحة الخريطة نفسها فشلت.
    private fun showMapFallback(view: WebView?) {
        if (disposed || view == null) return
        try {
            view.loadDataWithBaseURL(
                null,
                "<html dir='rtl' lang='ar'><body style='margin:0;background:#0A1420;" +
                    "color:#F6EFE2;font-family:sans-serif;display:flex;" +
                    "align-items:center;justify-content:center;height:100vh;" +
                    "text-align:center'><div><p>الخريطة مش متاحة دلوقتي.</p>" +
                    "<p style='color:#9FB3C8;font-size:13px'>" +
                    "اتأكد من الاتصال وحاول تاني.</p>" +
                    "<a href='mishkat://retry' style='color:#E8B45A'>" +
                    "إعادة المحاولة</a></div></body></html>",
                "text/html",
                "UTF-8",
                null,
            )
        } catch (_: Exception) {
        }
    }

    override fun dispose() {
        disposed = true
        loaded = false
        try {
            channel.setMethodCallHandler(null)
        } catch (_: Exception) {
        }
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
