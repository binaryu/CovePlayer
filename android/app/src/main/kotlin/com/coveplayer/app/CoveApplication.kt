package com.coveplayer.app

import android.app.Application
import android.os.Build
import android.os.Process
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.time.Instant
import kotlin.system.exitProcess

class CoveApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            runCatching { writeCrashReport(throwable) }
            if (previous != null) {
                previous.uncaughtException(thread, throwable)
            } else {
                Process.killProcess(Process.myPid())
                exitProcess(10)
            }
        }
    }

    private fun writeCrashReport(throwable: Throwable) {
        val occurredAt = System.currentTimeMillis()
        val id = "${occurredAt}000-androidUncaught"
        val report = JSONObject()
            .put("schemaVersion", 1)
            .put("id", id)
            .put("occurredAt", Instant.ofEpochMilli(occurredAt).toString())
            .put("source", "androidUncaught")
            .put("fatal", true)
            .put("exceptionType", safeTechnicalValue(throwable.javaClass.name, "AndroidException"))
            .put("message", "Unhandled Android exception")
            .put("stackTrace", safeStackTrace(throwable))
            .put("appVersion", appVersion())
            .put("platform", "android")
            .put("platformVersion", safeTechnicalValue("${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})", "Android"))
            .put("deviceModel", safeTechnicalValue("${Build.MANUFACTURER} ${Build.MODEL}", "Android device"))
            .put("breadcrumbs", JSONArray())

        val directory = File(filesDir, "crash_reports")
        check(directory.exists() || directory.mkdirs())
        val target = File(directory, "report-$id.json")
        val temporary = File(directory, "report-$id.json.tmp")
        FileOutputStream(temporary).use { output ->
            output.write(report.toString().toByteArray(Charsets.UTF_8))
            output.fd.sync()
        }
        check(temporary.renameTo(target))
        directory.listFiles()
            ?.filter { it.isFile && it.name.endsWith(".json") }
            ?.sortedByDescending { it.lastModified() }
            ?.drop(8)
            ?.forEach { runCatching { it.delete() } }
    }

    @Suppress("DEPRECATION")
    private fun appVersion(): String = runCatching {
        val packageInfo = packageManager.getPackageInfo(packageName, 0)
        safeTechnicalValue(packageInfo.versionName, "Unknown")
    }.getOrDefault("Unknown")

    private fun safeTechnicalValue(value: String?, fallback: String): String {
        val sanitized = value
            ?.trim()
            ?.replace(Regex("[^0-9A-Za-z ._+()/-]"), "")
            ?.take(120)
            .orEmpty()
        return sanitized.ifEmpty { fallback }
    }

    private fun safeStackTrace(throwable: Throwable): String {
        val lines = mutableListOf<String>()
        var current: Throwable? = throwable
        var causes = 0
        while (current != null && causes < 4 && lines.size < 180) {
            if (causes > 0) {
                lines += "Caused by: ${safeTechnicalValue(current.javaClass.name, "AndroidException")}"
            }
            current.stackTrace.take(80).forEach { frame ->
                if (lines.size >= 180) return@forEach
                val fileName = frame.fileName
                    ?.substringAfterLast('/')
                    ?.substringAfterLast('\\')
                    ?.let { safeTechnicalValue(it, "Unknown") }
                    ?: "Unknown"
                val className = safeTechnicalValue(frame.className, "UnknownClass")
                val methodName = safeTechnicalValue(frame.methodName, "unknownMethod")
                lines += "$className.$methodName($fileName:${frame.lineNumber})"
            }
            current = current.cause
            causes += 1
        }
        return lines.joinToString("\n").take(16_000)
    }
}
