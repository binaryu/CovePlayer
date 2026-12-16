package com.coveplayer.app

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class ForwardRuntime(private val context: Context, messenger: BinaryMessenger, name: String) {
    private val channel = MethodChannel(messenger, name)
    private val handler = Handler(Looper.getMainLooper())
    private val host by lazy { context.assets.open("forward.js").bufferedReader().use { it.readText() } }
    private var running: Job? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "run") return@setMethodCallHandler result.notImplemented()
            if (running != null) return@setMethodCallHandler result.error("busy", "组件正在执行", null)
            try {
                val job = Job(result)
                running = job
                job.start(call.arguments as String)
            } catch (error: Exception) {
                running?.finish(null, "无法初始化系统 WebView") ?: result.error("webview", "系统 WebView 不可用", null)
            }
        }
    }

    fun dispose() {
        running?.finish(null, "组件运行已中断")
        channel.setMethodCallHandler(null)
    }

    private inner class Job(val result: MethodChannel.Result) {
        val view = WebView(context)
        val timeout = Runnable { finish(null, "组件运行超时") }
        var requests = 0

        @SuppressLint("SetJavaScriptEnabled")
        fun start(input: String) {
            view.settings.apply {
                allowFileAccess = false
                allowContentAccess = false
                blockNetworkLoads = true
                javaScriptEnabled = true
            }
            view.addJavascriptInterface(this, "CoveBridge")
            view.webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true
                override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                    finish(null, "组件运行进程已退出")
                    return true
                }
                override fun onPageFinished(view: WebView, url: String) {
                    if (running === this@Job) view.evaluateJavascript("($host)(${JSONObject.quote(input)})", null)
                }
            }
            handler.postDelayed(timeout, 25000)
            view.loadData("<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; script-src 'unsafe-eval'\">", "text/html", "utf-8")
        }

        @JavascriptInterface
        fun send(id: Int, payload: String) {
            handler.post {
                if (running !== this) return@post
                if (payload.length > 2097152 || ++requests > 41) return@post finish(null, "组件超过请求或数据限制")
                if (id == 0) return@post finish(payload, null)
                channel.invokeMethod("request", payload, object : MethodChannel.Result {
                    fun reply(ok: Boolean, value: String) {
                        if (running === this@Job) view.evaluateJavascript("window.coveReply($id,$ok,${JSONObject.quote(value)})", null)
                    }
                    override fun success(result: Any?) = reply(true, result as String)
                    override fun error(code: String, message: String?, details: Any?) = reply(false, message ?: "请求失败")
                    override fun notImplemented() = reply(false, "接口不可用")
                })
            }
        }

        fun finish(value: String?, error: String?) {
            if (running !== this) return
            running = null
            handler.removeCallbacks(timeout)
            view.destroy()
            if (error != null) result.error("widget", error, null) else result.success(value)
        }
    }
}
