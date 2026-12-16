package com.coveplayer.app

import android.net.Uri
import android.content.Context
import android.util.Log
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.okhttp.OkHttpDataSource
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Credentials
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.ProxySelector
import java.net.SocketAddress
import java.net.URI
import java.security.SecureRandom
import java.security.cert.X509Certificate
import javax.net.ssl.SSLContext
import javax.net.ssl.X509TrustManager

/**
 * CacheDataSource asks its upstream only when a cached span is missing. This
 * source deliberately has no transport implementation, so an offline cache
 * miss cannot issue an HTTP request.
 */
internal class OfflineCacheOnlyDataSourceFactory : DataSource.Factory {
    override fun createDataSource(): DataSource = OfflineCacheOnlyDataSource()
}

private class OfflineCacheOnlyDataSource : BaseDataSource(false) {
    override fun open(dataSpec: DataSpec): Long {
        transferInitializing(dataSpec)
        throw OfflineCacheMissException()
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
        throw OfflineCacheMissException()

    override fun getUri(): Uri? = null

    override fun close() = Unit
}

private class OfflineCacheMissException : IOException("Offline media is incomplete.")

internal class CoveMediaProxyRoute private constructor(
    val mode: String,
    private val host: String,
    private val port: Int,
    private val username: String,
    private val password: String,
    private val bypassLan: Boolean,
    private val domains: List<String>,
) {
    companion object {
        fun fromMap(raw: Map<*, *>?): CoveMediaProxyRoute {
            val mode = raw?.get("mode") as? String ?: "direct"
            require(mode in setOf("direct", "system", "http", "socks5"))
            val host = raw?.get("host") as? String ?: ""
            val port = (raw?.get("port") as? Number)?.toInt() ?: 0
            if (mode == "http") require(host.isNotBlank() && port in 1..65535)
            val domains = (raw?.get("proxyDomains") as? List<*>)
                ?.map { it as? String ?: throw IllegalArgumentException("Invalid proxy domain") }
                ?: emptyList()
            return CoveMediaProxyRoute(
                mode,
                host,
                port,
                raw?.get("username") as? String ?: "",
                raw?.get("password") as? String ?: "",
                raw?.get("bypassLan") == true,
                domains,
            )
        }
    }

    fun configure(builder: OkHttpClient.Builder): OkHttpClient.Builder {
        if (mode == "system") return builder
        if (mode != "http") return builder.proxy(Proxy.NO_PROXY)
        val address = InetSocketAddress.createUnresolved(host, port)
        val proxy = Proxy(Proxy.Type.HTTP, address)
        builder.proxySelector(object : ProxySelector() {
            override fun select(uri: URI): List<Proxy> {
                val destination = uri.host?.lowercase() ?: return listOf(Proxy.NO_PROXY)
                if (destination == "localhost" || destination == "127.0.0.1" ||
                    destination == "::1") return listOf(Proxy.NO_PROXY)
                if (bypassLan && isLan(destination)) return listOf(Proxy.NO_PROXY)
                if (domains.isNotEmpty() && domains.none {
                    destination == it.lowercase() || destination.endsWith(".${it.lowercase()}")
                }) return listOf(Proxy.NO_PROXY)
                return listOf(proxy)
            }

            override fun connectFailed(uri: URI, sa: SocketAddress, ioe: IOException) = Unit
        })
        if (username.isNotEmpty()) {
            builder.proxyAuthenticator { _, response ->
                if (response.request.header("Proxy-Authorization") != null) null
                else response.request.newBuilder()
                    .header("Proxy-Authorization", Credentials.basic(username, password))
                    .build()
            }
        }
        return builder
    }

    private fun isLan(host: String): Boolean {
        if (host == "localhost" || host.endsWith(".local") ||
            !host.contains('.') && !host.contains(':')) return true
        val parts = host.split('.').map { it.toIntOrNull() }
        if (parts.size == 4 && parts.all { it != null && it in 0..255 }) {
            val first = parts[0]!!
            val second = parts[1]!!
            return first == 10 || first == 127 || first == 192 && second == 168 ||
                first == 172 && second in 16..31 || first == 169 && second == 254
        }
        return host == "::1" || host.startsWith("fc") || host.startsWith("fd") ||
            host.startsWith("fe8") || host.startsWith("fe9") ||
            host.startsWith("fea") || host.startsWith("feb")
    }
}

/** Applies negotiated headers only to the primary media URI. */
internal class PrimaryMediaHeadersDataSourceFactory(
    private val primaryUrl: String,
    private val headers: Map<String, String>,
    ignoreInvalidCertificates: Boolean,
    mediaProxyRoute: CoveMediaProxyRoute,
    http2Enabled: Boolean,
) : DataSource.Factory {
    private val httpFactory: HttpDataSource.Factory = if (
        ignoreInvalidCertificates || mediaProxyRoute.mode != "system" || http2Enabled
    ) {
        val base = if (ignoreInvalidCertificates) insecureHttpClient() else OkHttpClient()
        val builder = mediaProxyRoute.configure(base.newBuilder())
        if (!http2Enabled) builder.protocols(listOf(Protocol.HTTP_1_1))
        OkHttpDataSource.Factory(builder.followSslRedirects(true).build())
            .setUserAgent(CoveNetworkPolicy.USER_AGENT)
    } else {
        // Some STRM/Emby gateways expose the authenticated HTTPS endpoint but
        // redirect the actual file to an HTTP object-store URL. Media3 rejects
        // this cross-protocol redirect by default, leaving playback at 307.
        DefaultHttpDataSource.Factory()
            .setUserAgent(CoveNetworkPolicy.USER_AGENT)
            .setAllowCrossProtocolRedirects(true)
    }

    override fun createDataSource(): DataSource =
        PrimaryMediaHeadersDataSource(
            delegate = httpFactory.createDataSource(),
            primaryUrl = primaryUrl,
            headers = headers,
        )
}

internal object CoveMediaHttp2 {
    fun enabled(context: Context): Boolean = context.getSharedPreferences("cove_rendering", Context.MODE_PRIVATE)
        .getBoolean("media_http2_enabled", false)

    fun factory(context: Context): HttpDataSource.Factory =
        if (enabled(context)) OkHttpDataSource.Factory(OkHttpClient())
            .setUserAgent(CoveNetworkPolicy.USER_AGENT)
        else DefaultHttpDataSource.Factory().setUserAgent(CoveNetworkPolicy.USER_AGENT)
}

private fun insecureHttpClient(): OkHttpClient {
    val trustManager = object : X509TrustManager {
        override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = Unit
        override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) = Unit
        override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
    }
    val sslContext = SSLContext.getInstance("TLS").apply {
        init(null, arrayOf(trustManager), SecureRandom())
    }
    return OkHttpClient.Builder()
        .sslSocketFactory(sslContext.socketFactory, trustManager)
        .hostnameVerifier { _, _ -> true }
        .build()
}

private class PrimaryMediaHeadersDataSource(
    private val delegate: DataSource,
    private val primaryUrl: String,
    private val headers: Map<String, String>,
) : DataSource {
    override fun addTransferListener(transferListener: TransferListener) {
        delegate.addTransferListener(transferListener)
    }

    override fun open(dataSpec: DataSpec): Long {
        val http = delegate as? HttpDataSource
        http?.clearAllRequestProperties()
        val isPrimary = dataSpec.uri.toString() == primaryUrl
        Log.i(
            TAG,
            "open uri=${diagnosticUri(dataSpec.uri)} position=${dataSpec.position} length=${dataSpec.length} " +
                "primary=$isPrimary headers=${if (isPrimary) headers.keys.joinToString(",") else "none"}",
        )
        if (http != null && isPrimary) {
            headers.forEach { (name, value) -> http.setRequestProperty(name, value) }
            http.setRequestProperty("User-Agent", CoveNetworkPolicy.USER_AGENT)
            // Media3 relies on byte ranges for seeking. A compressed response
            // can make the server's byte offsets meaningless and leave the
            // player advancing without producing a decodable video frame.
            http.setRequestProperty("Accept-Encoding", "identity")
        }
        return try {
            val length = delegate.open(dataSpec)
            Log.i(
                TAG,
                "response uri=${diagnosticUri(delegate.uri)} length=$length " +
                    "headers=${diagnosticResponseHeaders(delegate.responseHeaders)}",
            )
            length
        } catch (error: Throwable) {
            Log.e(
                TAG,
                "open_failed uri=${diagnosticUri(dataSpec.uri)} final=${diagnosticUri(delegate.uri)} " +
                    "errorType=${error::class.java.name} " +
                    "httpStatus=${(error as? HttpDataSource.InvalidResponseCodeException)?.responseCode}",
            )
            throw error
        }
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
        delegate.read(buffer, offset, length)

    override fun getUri() = delegate.uri

    override fun getResponseHeaders(): Map<String, List<String>> =
        delegate.responseHeaders

    override fun close() {
        (delegate as? HttpDataSource)?.clearAllRequestProperties()
        delegate.close()
    }
}

private const val TAG = "CoveMedia3Http"

internal fun diagnosticUri(uri: Uri?): String {
    if (uri == null) return "null"
    return "${uri.scheme ?: "unknown"}://[redacted]"
}

private fun diagnosticResponseHeaders(headers: Map<String, List<String>>): String =
    headers
        .filterKeys {
            it.equals("Content-Type", true) ||
                it.equals("Content-Encoding", true) ||
                it.equals("Content-Length", true) ||
                it.equals("Content-Range", true) ||
                it.equals("Accept-Ranges", true)
        }
        .entries
        .joinToString(";") { (name, values) -> "$name=${values.joinToString("|")}" }

internal class SubtitleSizeLimitDataSourceFactory(
    private val delegateFactory: DataSource.Factory,
    private val maximumSubtitleBytes: Long,
) : DataSource.Factory {
    override fun createDataSource(): DataSource = SubtitleSizeLimitDataSource(
        delegateFactory.createDataSource(),
        maximumSubtitleBytes,
    )
}

private class SubtitleSizeLimitDataSource(
    private val delegate: DataSource,
    private val maximumSubtitleBytes: Long,
) : DataSource {
    private var limitedSubtitle = false
    private var bytesRead = 0L

    override fun addTransferListener(transferListener: TransferListener) {
        delegate.addTransferListener(transferListener)
    }

    override fun open(dataSpec: DataSpec): Long {
        limitedSubtitle = isAssSubtitleUri(dataSpec.uri)
        bytesRead = 0L
        val length = delegate.open(dataSpec)
        if (limitedSubtitle && length > maximumSubtitleBytes) {
            runCatching { delegate.close() }
            throw SubtitleTooLargeException()
        }
        return length
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        val read = delegate.read(buffer, offset, length)
        if (limitedSubtitle && read > 0) {
            bytesRead += read
            if (bytesRead > maximumSubtitleBytes) {
                runCatching { delegate.close() }
                throw SubtitleTooLargeException()
            }
        }
        return read
    }

    override fun getUri() = delegate.uri

    override fun getResponseHeaders(): Map<String, List<String>> =
        delegate.responseHeaders

    override fun close() = delegate.close()
}

private fun isAssSubtitleUri(uri: Uri): Boolean {
    val extension = uri.path
        ?.substringAfterLast('.', "")
        ?.lowercase()
        ?: return false
    return extension == "ass" || extension == "ssa"
}

internal class SubtitleTooLargeException : IOException(
    "Subtitle exceeds the EXO ASS/SSA size limit.",
)

internal data class ExternalSubtitle(
    val url: String,
    val label: String,
    val codec: String?,
    val selectedByDefault: Boolean,
)
