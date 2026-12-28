package com.yandex.mobile.ads.godot.banner

import android.app.Activity
import android.graphics.Rect
import android.os.Build
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.view.WindowInsets
import android.widget.FrameLayout

internal class BannerLayout(
    private val activity: Activity,
    private var changed: () -> Unit
) : FrameLayout(activity) {

    private val layoutListener = ViewTreeObserver.OnGlobalLayoutListener { changed() }

    init {
        isClickable = false
        isFocusable = false
        layoutParams = LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        viewTreeObserver.addOnGlobalLayoutListener(layoutListener)
        setOnApplyWindowInsetsListener { _, insets ->
            changed()
            insets
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        requestApplyInsets()
        changed()
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        changed()
    }

    fun safeRect(): Rect {
        val decor = activity.window.decorView ?: return Rect()
        val origin = IntArray(2)
        val decorOrigin = IntArray(2)
        getLocationInWindow(origin)
        decor.getLocationInWindow(decorOrigin)
        val safe = Rect(decorOrigin[0], decorOrigin[1], decorOrigin[0] + decor.width, decorOrigin[1] + decor.height)
        decor.rootWindowInsets?.let { insets ->
            if (Build.VERSION.SDK_INT >= 30) {
                val edges = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                safe.left += edges.left
                safe.top += edges.top
                safe.right -= edges.right
                safe.bottom -= edges.bottom
            } else {
                @Suppress("DEPRECATION")
                run {
                    safe.left += insets.systemWindowInsetLeft
                    safe.top += insets.systemWindowInsetTop
                    safe.right -= insets.systemWindowInsetRight
                    safe.bottom -= insets.systemWindowInsetBottom
                    if (Build.VERSION.SDK_INT >= 28) {
                        insets.displayCutout?.let { cutout ->
                            safe.left = maxOf(safe.left, decorOrigin[0] + cutout.safeInsetLeft)
                            safe.top = maxOf(safe.top, decorOrigin[1] + cutout.safeInsetTop)
                            safe.right = minOf(safe.right, decorOrigin[0] + decor.width - cutout.safeInsetRight)
                            safe.bottom = minOf(safe.bottom, decorOrigin[1] + decor.height - cutout.safeInsetBottom)
                        }
                    }
                }
            }
        }
        safe.offset(-origin[0], -origin[1])
        if (!safe.intersect(0, 0, width, height)) safe.setEmpty()
        return safe
    }

    fun release() {
        changed = {}
        if (viewTreeObserver.isAlive) viewTreeObserver.removeOnGlobalLayoutListener(layoutListener)
        setOnApplyWindowInsetsListener(null)
        (parent as? ViewGroup)?.removeView(this)
    }
}
