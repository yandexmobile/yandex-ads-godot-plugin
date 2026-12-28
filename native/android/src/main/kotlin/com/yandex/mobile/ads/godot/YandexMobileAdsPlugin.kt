package com.yandex.mobile.ads.godot

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import com.yandex.mobile.ads.common.InitializationListener
import com.yandex.mobile.ads.common.YandexAds
import com.yandex.mobile.ads.godot.banner.BannerBridge
import com.yandex.mobile.ads.godot.fullscreen.FullscreenAds
import com.yandex.mobile.ads.godot.fullscreen.FullscreenSdk
import java.lang.Long as JavaLong
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

class YandexMobileAdsPlugin(godot: Godot) : GodotPlugin(godot) {

    private val banners = BannerBridge(godot) {
        emitSignal(BANNER_SIGNAL, it.id, it.generation, it.type, it.data)
    }
    private val mainHandler = Handler(Looper.getMainLooper())
    private val lifecycleLock = Any()
    private var active = true

    @Volatile
    private var initialized = false
    private val fullscreen = FullscreenAds(
        handler = mainHandler,
        activity = { activity },
        sdkLoaderFactory = FullscreenSdk::createLoader,
    ) { event ->
        emitSignal(FULLSCREEN_SIGNAL, event.loaderId, event.adId, event.name, event.data)
    }

    override fun getPluginName(): String = PLUGIN_NAME

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo(COMPLETION_SIGNAL),
        SignalInfo(BANNER_SIGNAL, String::class.java, JavaLong::class.java, String::class.java, Dictionary::class.java),
        SignalInfo(
            FULLSCREEN_SIGNAL,
            JavaLong::class.java,
            JavaLong::class.java,
            String::class.java,
            Dictionary::class.java,
        ),
    )

    @UsedByGodot
    @JvmName("is_initialized")
    fun isInitialized(): Boolean = initialized

    @UsedByGodot
    @JvmName("fullscreen_create_loader")
    fun fullscreenCreateLoader(format: String): Long = fullscreen.createLoader(format)

    @UsedByGodot
    @JvmName("fullscreen_load")
    fun fullscreenLoad(loaderId: Long, requestId: Long, request: Dictionary): Int =
        fullscreen.load(loaderId, requestId, request)

    @UsedByGodot
    @JvmName("fullscreen_cancel_loading")
    fun fullscreenCancelLoading(loaderId: Long) = fullscreen.cancelLoading(loaderId)

    @UsedByGodot
    @JvmName("fullscreen_destroy_loader")
    fun fullscreenDestroyLoader(loaderId: Long) = fullscreen.destroyLoader(loaderId)

    @UsedByGodot
    @JvmName("fullscreen_show")
    fun fullscreenShow(adId: Long): Int = fullscreen.show(adId)

    @UsedByGodot
    @JvmName("fullscreen_destroy_ad")
    fun fullscreenDestroyAd(adId: Long) = fullscreen.destroyAd(adId)

    @UsedByGodot
    fun initialize(): Int {
        val appContext = activity?.applicationContext ?: return ERR_UNAVAILABLE
        synchronized(lifecycleLock) {
            if (!active) return ERR_UNAVAILABLE
            if (!mainHandler.post {
                synchronized(lifecycleLock) {
                    if (!active) return@post
                }
                try {
                    YandexAds.initialize(appContext, InitializationListener {
                        synchronized(lifecycleLock) {
                            if (!active) return@InitializationListener
                            initialized = true
                            mainHandler.post {
                                if (synchronized(lifecycleLock) { active }) {
                                    banners.initialized()
                                    emitSignal(COMPLETION_SIGNAL)
                                }
                            }
                        }
                    })
                } catch (error: RuntimeException) {
                    Log.e(PLUGIN_NAME, "SDK initialization dispatch failed", error)
                }
            }) return ERR_UNAVAILABLE
        }
        return OK
    }

    @UsedByGodot
    @JvmName("set_user_consent")
    fun setUserConsent(value: Boolean): Int = enqueueSetting { YandexAds.setUserConsent(value) }

    @UsedByGodot
    @JvmName("set_location_tracking")
    fun setLocationTracking(enabled: Boolean): Int = enqueueSetting { YandexAds.setLocationTracking(enabled) }

    @UsedByGodot
    @JvmName("set_age_restricted")
    fun setAgeRestricted(restricted: Boolean): Int = enqueueSetting { YandexAds.setAgeRestricted(restricted) }

    @UsedByGodot
    @JvmName("enable_logging")
    fun enableLogging(): Int = enqueueSetting { YandexAds.enableLogging(true) }

    @UsedByGodot
    @JvmName("enable_debug_error_indicator")
    fun enableDebugErrorIndicator(): Int = enqueueSetting { YandexAds.enableDebugErrorIndicator(true) }

    @UsedByGodot
    @JvmName("show_debug_panel")
    fun showDebugPanel(): Int {
        val current = activity ?: return ERR_UNAVAILABLE
        if (current.isFinishing || current.isDestroyed) return ERR_UNAVAILABLE
        synchronized(lifecycleLock) {
            if (!active) return ERR_UNAVAILABLE
            if (!mainHandler.post {
                val executionActivity = activity
                synchronized(lifecycleLock) {
                    if (!active) return@post
                }
                if (executionActivity == null || executionActivity.isFinishing || executionActivity.isDestroyed) {
                    Log.w(PLUGIN_NAME, "Debug panel skipped: host Activity is unavailable")
                    return@post
                }
                try {
                    YandexAds.showDebugPanel(executionActivity)
                } catch (error: RuntimeException) {
                    Log.e(PLUGIN_NAME, "Debug panel dispatch failed", error)
                }
            }) return ERR_UNAVAILABLE
        }
        return OK
    }

    @UsedByGodot
    @JvmName("set_automatic_audio_session_management")
    fun setAutomaticAudioSessionManagement(@Suppress("UNUSED_PARAMETER") enabled: Boolean): Int = ERR_UNAVAILABLE

    private fun enqueueSetting(action: () -> Unit): Int {
        synchronized(lifecycleLock) {
            if (!active) return ERR_UNAVAILABLE
            if (!mainHandler.post {
                synchronized(lifecycleLock) {
                    if (!active) return@post
                }
                try {
                    action()
                } catch (error: RuntimeException) {
                    Log.e(PLUGIN_NAME, "SDK setting dispatch failed", error)
                }
            }) return ERR_UNAVAILABLE
        }
        return OK
    }

    override fun onMainCreate(activity: Activity?): View? = activity?.let { banners.createRoot(it) }

    @UsedByGodot
    @JvmName("banner_load")
    fun bannerLoad(
        id: String,
        generation: Long,
        request: Dictionary,
        size: Dictionary,
        position: Int,
        visible: Boolean
    ): Int = banners.load(id, generation, request, size, position, visible)

    @UsedByGodot
    @JvmName("banner_set_position")
    fun bannerSetPosition(id: String, generation: Long, position: Int) = banners.setPosition(id, generation, position)

    @UsedByGodot
    @JvmName("banner_set_visible")
    fun bannerSetVisible(id: String, generation: Long, visible: Boolean) = banners.setVisible(id, generation, visible)

    @UsedByGodot
    @JvmName("banner_dispose")
    fun bannerDispose(id: String, generation: Long) = banners.dispose(id, generation)

    override fun onGodotTerminating() {
        synchronized(lifecycleLock) {
            active = false
            fullscreen.invalidate()
        }
        banners.shutdown()
    }

    private companion object {

        const val PLUGIN_NAME = "YandexMobileAds"
        const val BANNER_SIGNAL = "banner_event"
        const val COMPLETION_SIGNAL = "initialization_completed"
        const val FULLSCREEN_SIGNAL = "fullscreen_event"
        const val OK = 0
        const val ERR_UNAVAILABLE = 2
    }
}
