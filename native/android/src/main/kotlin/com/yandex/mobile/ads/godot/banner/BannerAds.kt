package com.yandex.mobile.ads.godot.banner

import android.app.Activity
import android.os.Handler
import android.view.View
import com.yandex.mobile.ads.banner.BannerAdView
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot

internal class BannerAds(
    private val godot: Godot,
    private val ui: Handler,
    private val viewFactory: (Activity) -> BannerAdView,
    private val deliver: (BannerEvent) -> Unit
) {

    var layout: BannerLayout? = null
        private set
    val activity: Activity?
        get() = godot.getActivity()

    private val lock = Any()
    // Owners enter the same registry before UI setup, including pending loads.
    private val entries = mutableMapOf<String, BannerAd>()
    private var active = true
    private var initialized = false

    fun initialized() {
        synchronized(lock) { initialized = true }
    }

    fun current(owner: BannerAd): Boolean = synchronized(lock) {
        active && entries[owner.id] === owner
    }

    fun load(
        id: String,
        generation: Long,
        request: Dictionary,
        mode: String,
        width: Double,
        height: Double,
        position: Int,
        visible: Boolean
    ): Int {
        val owner = BannerAd(id, generation, position, visible, this)
        return synchronized(lock) {
            if (!active) return@synchronized ERR_UNAVAILABLE
            if (!initialized) return@synchronized ERR_UNCONFIGURED
            val previous = entries.put(id, owner)
            if (!ui.post {
                    previous?.dispose()
                    owner.load(request, mode, width, height, viewFactory)
                }
            ) {
                if (previous == null) entries.remove(id) else entries[id] = previous
                return@synchronized ERR_UNAVAILABLE
            }
            OK
        }
    }

    fun dispose(id: String, generation: Long) {
        val owner = synchronized(lock) {
            entries[id]?.takeIf { it.generation == generation }?.also { entries.remove(id) }
        }
        ui.post { owner?.dispose() }
    }

    fun update(id: String, generation: Long, action: (BannerAd) -> Unit) {
        ui.post {
            val owner = synchronized(lock) {
                entries[id]?.takeIf { active && it.generation == generation }
            } ?: return@post
            action(owner)
            owner.apply()
        }
    }

    fun createRoot(activity: Activity): View {
        snapshot().forEach { it.fail("Native banner host was replaced") }
        layout?.release()
        return BannerLayout(activity) { snapshot().forEach { it.apply() } }.also { layout = it }
    }

    fun shutdown() {
        val owners = synchronized(lock) {
            active = false
            entries.values.toList().also { entries.clear() }
        }
        ui.post {
            owners.forEach { it.dispose() }
            layout?.release()
            layout = null
        }
    }

    fun event(
        owner: BannerAd,
        type: String,
        data: Dictionary = Dictionary(),
        terminal: Boolean = false
    ) {
        val event = synchronized(lock) {
            if (!active || entries[owner.id] !== owner) return
            if (terminal) entries.remove(owner.id)
            BannerEvent(id = owner.id, generation = owner.generation, type = type, data = data)
        }
        if (terminal) owner.dispose()
        deliver(event)
    }

    private fun snapshot(): List<BannerAd> = synchronized(lock) { entries.values.toList() }
}
