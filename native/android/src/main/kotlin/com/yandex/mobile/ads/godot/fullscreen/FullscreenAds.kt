package com.yandex.mobile.ads.godot.fullscreen

import android.app.Activity
import android.content.Context
import android.os.Handler
import com.yandex.mobile.ads.common.AdError
import com.yandex.mobile.ads.common.AdRequestError
import com.yandex.mobile.ads.common.ImpressionData
import com.yandex.mobile.ads.godot.common.AdRequestMapper
import com.yandex.mobile.ads.rewarded.Reward
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import org.godotengine.godot.Dictionary

/**
 * Native registry of fullscreen loaders and loaded ads, shared by all fullscreen formats.
 *
 * Godot calls arrive on its render thread and only read the maps or add a new loader; entry state and every SDK
 * call live on [handler] (the main thread). A loaded ad stays registered until its terminal SDK callback or an
 * explicit destroy, independently of the GDScript wrapper lifetime, so a show survives a released wrapper.
 */
internal class FullscreenAds(
    private val handler: Handler,
    private val activity: () -> Activity?,
    private val sdkLoaderFactory: (FullscreenFormat, Context) -> FullscreenSdkLoader,
    private val emitter: (FullscreenEvent) -> Unit,
) {

    private class LoaderEntry(val format: FullscreenFormat) {

        var sdkLoader: FullscreenSdkLoader? = null
        var latestRequestId = 0L
    }

    private class AdEntry(val sdkAd: FullscreenSdkAd, val adUnitId: String) {

        var isPresenting = false
        var isDestroyed = false
    }

    private val nextId = AtomicLong()
    private val loaders = ConcurrentHashMap<Long, LoaderEntry>()
    private val ads = ConcurrentHashMap<Long, AdEntry>()

    @Volatile
    private var isActive = true

    fun createLoader(formatName: String): Long {
        val format = FullscreenFormat.fromWireName(formatName) ?: return 0L
        if (isActive.not()) return 0L
        val id = nextId.incrementAndGet()
        loaders[id] = LoaderEntry(format)
        return id
    }

    fun load(loaderId: Long, requestId: Long, request: Dictionary): Int {
        if (isActive.not() || loaders.containsKey(loaderId).not()) return ERR_UNCONFIGURED
        return dispatch { performLoad(loaderId, requestId, request) }
    }

    fun cancelLoading(loaderId: Long) {
        dispatch {
            val entry = loaders[loaderId] ?: return@dispatch
            entry.latestRequestId = 0L
            entry.sdkLoader?.cancelLoading()
        }
    }

    fun destroyLoader(loaderId: Long) {
        dispatch { loaders.remove(loaderId)?.sdkLoader?.cancelLoading() }
    }

    fun show(adId: Long): Int {
        if (isActive.not() || ads.containsKey(adId).not()) return ERR_UNCONFIGURED
        return dispatch { performShow(adId) }
    }

    fun destroyAd(adId: Long) {
        dispatch {
            val entry = ads[adId] ?: return@dispatch
            if (entry.isPresenting) {
                entry.isDestroyed = true
            } else {
                ads.remove(adId)
                entry.sdkAd.setListener(null)
            }
        }
    }

    fun invalidate() {
        isActive = false
        dispatch {
            loaders.values.forEach { it.sdkLoader?.cancelLoading() }
            loaders.clear()
            ads.values.filter { it.isPresenting.not() }.forEach { it.sdkAd.setListener(null) }
            ads.clear()
        }
    }

    private fun performLoad(loaderId: Long, requestId: Long, request: Dictionary) {
        if (isActive.not()) return
        val entry = loaders[loaderId] ?: return
        entry.latestRequestId = requestId
        val adUnitId = (request["ad_unit_id"] as? String).orEmpty()
        try {
            val context = activity()?.applicationContext
            if (context == null) {
                val data = FullscreenEvent.pluginError(
                    description = HOST_UNAVAILABLE,
                    code = ERR_UNAVAILABLE,
                    adUnitId = adUnitId,
                )
                emitLoaderEvent(loaderId, requestId, "load_failed", data)
                return
            }
            val sdkLoader = entry.sdkLoader ?: sdkLoaderFactory(entry.format, context).also { entry.sdkLoader = it }
            sdkLoader.load(AdRequestMapper.build(request), object : FullscreenLoadListener {

                override fun onAdLoaded(ad: FullscreenSdkAd) {
                    if (isCurrent(loaderId, entry, requestId).not()) return
                    val adId = nextId.incrementAndGet()
                    ads[adId] = AdEntry(ad, adUnitId)
                    ad.setListener(AdEvents(adId))
                    val data = Dictionary().apply { put(REQUEST_ID, requestId) }
                    emitter(FullscreenEvent(loaderId = loaderId, adId = adId, name = "loaded", data = data))
                }

                override fun onAdFailedToLoad(error: AdRequestError) {
                    if (isCurrent(loaderId, entry, requestId).not()) return
                    val data = FullscreenEvent.nativeError(
                        description = error.description,
                        code = error.code,
                        adUnitId = adUnitId,
                    )
                    emitLoaderEvent(loaderId, requestId, "load_failed", data)
                }
            })
        } catch (error: RuntimeException) {
            val description = error.message ?: "Fullscreen ad load failed"
            val data = FullscreenEvent.pluginError(
                description = description,
                code = FAILED,
                adUnitId = adUnitId,
            )
            emitLoaderEvent(loaderId, requestId, "load_failed", data)
        }
    }

    private fun isCurrent(loaderId: Long, entry: LoaderEntry, requestId: Long): Boolean =
        isActive && loaders[loaderId] === entry && entry.latestRequestId == requestId

    private fun performShow(adId: Long) {
        if (isActive.not()) return
        val entry = ads[adId]
        if (entry == null) {
            val error = FullscreenEvent.pluginError(
                description = AD_UNAVAILABLE,
                code = ERR_UNCONFIGURED,
                adUnitId = "",
            )
            emitAdEvent(adId, "show_failed", error)
            return
        }
        if (entry.isPresenting) return
        val host = activity()
        if (host == null || host.isFinishing || host.isDestroyed) {
            val error = FullscreenEvent.pluginError(
                description = HOST_UNAVAILABLE,
                code = ERR_UNAVAILABLE,
                adUnitId = entry.adUnitId,
                isRetryable = true,
            )
            emitAdEvent(adId, "show_failed", error)
            return
        }
        entry.isPresenting = true
        try {
            entry.sdkAd.show(host)
        } catch (error: RuntimeException) {
            finish(adId)
            val description = error.message ?: "Fullscreen ad show failed"
            val error = FullscreenEvent.pluginError(
                description = description,
                code = FAILED,
                adUnitId = entry.adUnitId,
            )
            emitAdEvent(adId, "show_failed", error)
        }
    }

    private fun finish(adId: Long) {
        val entry = ads.remove(adId) ?: return
        if (entry.isDestroyed) entry.sdkAd.setListener(null)
    }

    private fun dispatch(action: () -> Unit): Int = if (handler.post(action)) OK else ERR_UNAVAILABLE

    private fun emitLoaderEvent(loaderId: Long, requestId: Long, name: String, data: Dictionary) {
        data[REQUEST_ID] = requestId
        if (isActive) emitter(FullscreenEvent(loaderId = loaderId, adId = 0L, name = name, data = data))
    }

    private fun emitAdEvent(adId: Long, name: String, data: Dictionary = Dictionary()) {
        if (isActive) emitter(FullscreenEvent(loaderId = 0L, adId = adId, name = name, data = data))
    }

    private inner class AdEvents(private val adId: Long) : FullscreenAdListener {

        override fun onAdShown() = emitAdEvent(adId, "shown")

        override fun onAdFailedToShow(error: AdError) {
            val adUnitId = ads[adId]?.adUnitId.orEmpty()
            finish(adId)
            val data = FullscreenEvent.nativeError(
                description = error.description,
                code = null,
                adUnitId = adUnitId,
            )
            emitAdEvent(adId, "show_failed", data)
        }

        override fun onAdDismissed() {
            finish(adId)
            emitAdEvent(adId, "dismissed")
        }

        override fun onAdClicked() = emitAdEvent(adId, "clicked")

        override fun onAdImpression(impressionData: ImpressionData?) {
            emitAdEvent(adId, "impression", Dictionary().apply { put("raw_data", impressionData?.rawData) })
        }

        override fun onRewarded(reward: Reward) {
            val data = Dictionary().apply {
                put("amount", reward.amount.toLong())
                put("type", reward.type)
            }
            emitAdEvent(adId, "rewarded", data)
        }
    }

    private companion object {

        const val OK = 0
        const val FAILED = 1
        const val ERR_UNAVAILABLE = 2
        const val ERR_UNCONFIGURED = 3
        const val HOST_UNAVAILABLE = "Host Activity is unavailable"
        const val AD_UNAVAILABLE = "Fullscreen ad is no longer available"
        const val REQUEST_ID = "request_id"
    }
}
