package com.coveplayer.app

import android.content.Context
import android.os.SystemClock
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.NoOpCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import java.io.File
import java.io.IOException

/** Keeps ordinary streaming data separate from the durable offline-download cache. */
@UnstableApi
internal class Media3StreamingCache {
    private var cache: SimpleCache? = null
    private var maximumBytes = 0L
    private var databaseProvider: StandaloneDatabaseProvider? = null
    private val usageLock = Object()
    private var activeSources = 0
    private var sourceGeneration = 0L

    fun track(
        factory: DataSource.Factory,
        onClosed: (() -> Unit)? = null,
        isClearing: () -> Boolean,
    ): DataSource.Factory {
        val generation = synchronized(usageLock) { sourceGeneration }
        return DataSource.Factory {
            val delegate = factory.createDataSource()
            object : DataSource by delegate {
                private var registered = false

                override fun open(dataSpec: DataSpec): Long {
                    synchronized(usageLock) {
                        if (isClearing() || generation != sourceGeneration) {
                            throw IOException("Streaming cache is being cleared")
                        }
                        check(!registered) { "Data source is already open" }
                        registered = true
                        activeSources++
                    }
                    try {
                        return delegate.open(dataSpec)
                    } catch (error: Throwable) {
                        try {
                            delegate.close()
                        } catch (closeError: Throwable) {
                            error.addSuppressed(closeError)
                        } finally {
                            releaseRegistration()
                        }
                        throw error
                    }
                }

                override fun close() {
                    try {
                        delegate.close()
                        if (registered) onClosed?.invoke()
                    } finally {
                        releaseRegistration()
                    }
                }

                private fun releaseRegistration() {
                    synchronized(usageLock) {
                        if (registered) {
                            registered = false
                            activeSources--
                            usageLock.notifyAll()
                        }
                    }
                }
            }
        }
    }

    fun invalidateSources() {
        synchronized(usageLock) { sourceGeneration++ }
    }

    private fun awaitIdle() {
        synchronized(usageLock) {
            val deadline = SystemClock.elapsedRealtime() + 10_000L
            while (activeSources > 0) {
                val remaining = deadline - SystemClock.elapsedRealtime()
                if (remaining <= 0) throw IOException("Streaming cache is still in use")
                try {
                    usageLock.wait(remaining)
                } catch (error: InterruptedException) {
                    Thread.currentThread().interrupt()
                    throw IOException("Streaming cache cleanup was interrupted", error)
                }
            }
        }
    }

    @Synchronized
    fun get(context: Context, requestedMaximumBytes: Long): Cache? {
        val maximum = requestedMaximumBytes.coerceAtLeast(0L)
        if (maximum == 0L) {
            closeIfIdle()
            return null
        }
        if (cache != null && maximumBytes == maximum) return cache

        if (!closeIfIdle()) return null
        val directory = File(context.cacheDir, "media3-streaming")
        val provider = StandaloneDatabaseProvider(context.applicationContext)
        databaseProvider = provider
        cache = SimpleCache(
            directory,
            LeastRecentlyUsedCacheEvictor(maximum),
            provider,
        )
        maximumBytes = maximum
        return cache
    }

    @Synchronized
    fun current(): Cache? = cache

    @Synchronized
    fun clear(context: Context) {
        awaitIdle()
        val directory = File(context.cacheDir, "media3-streaming")
        val existing = cache
        if (existing == null && !directory.exists()) return
        val temporary = if (existing == null) {
            SimpleCache(
                directory,
                NoOpCacheEvictor(),
                StandaloneDatabaseProvider(context.applicationContext),
            )
        } else {
            null
        }
        val current = existing ?: checkNotNull(temporary)
        try {
            current.checkInitialization()
            current.keys.toList().forEach { key -> current.removeResource(key) }
            if (current.keys.any { key -> current.getCachedSpans(key).isNotEmpty() }) {
                throw IOException("Streaming cache entries remain after clearing")
            }
            directory.walkTopDown()
                .onFail { _, error -> throw IOException("Could not inspect the streaming cache", error) }
                .filter { it.isFile && it.name.endsWith(".exo") }
                .forEach { file ->
                    if (!file.delete() && file.exists()) {
                        throw IOException("Could not remove a streaming cache file")
                    }
                }
        } finally {
            if (existing != null) {
                cache = null
                databaseProvider = null
                maximumBytes = 0L
            }
            current.release()
        }
    }

    private fun closeIfIdle(): Boolean = synchronized(usageLock) {
        sourceGeneration++
        if (activeSources > 0) return@synchronized false
        cache?.release()
        cache = null
        databaseProvider = null
        maximumBytes = 0L
        true
    }
}
