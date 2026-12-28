package com.yandex.mobile.ads.godot.fullscreen

import android.app.Activity
import android.content.Context
import com.yandex.mobile.ads.appopenad.AppOpenAd
import com.yandex.mobile.ads.appopenad.AppOpenAdEventListener
import com.yandex.mobile.ads.appopenad.AppOpenAdLoadListener
import com.yandex.mobile.ads.appopenad.AppOpenAdLoader
import com.yandex.mobile.ads.common.AdError
import com.yandex.mobile.ads.common.AdRequest
import com.yandex.mobile.ads.common.AdRequestError
import com.yandex.mobile.ads.common.ImpressionData
import com.yandex.mobile.ads.interstitial.InterstitialAd
import com.yandex.mobile.ads.interstitial.InterstitialAdEventListener
import com.yandex.mobile.ads.interstitial.InterstitialAdLoadListener
import com.yandex.mobile.ads.interstitial.InterstitialAdLoader
import com.yandex.mobile.ads.rewarded.Reward
import com.yandex.mobile.ads.rewarded.RewardedAd
import com.yandex.mobile.ads.rewarded.RewardedAdEventListener
import com.yandex.mobile.ads.rewarded.RewardedAdLoadListener
import com.yandex.mobile.ads.rewarded.RewardedAdLoader

internal enum class FullscreenFormat(val wireName: String) {
    INTERSTITIAL("interstitial"),
    REWARDED("rewarded"),
    APP_OPEN("app_open"),
    ;

    companion object {

        fun fromWireName(name: String): FullscreenFormat? = entries.firstOrNull { it.wireName == name }
    }
}

internal interface FullscreenAdListener {

    fun onAdShown()

    fun onAdFailedToShow(error: AdError)

    fun onAdDismissed()

    fun onAdClicked()

    fun onAdImpression(impressionData: ImpressionData?)

    fun onRewarded(reward: Reward)
}

internal interface FullscreenSdkAd {

    fun setListener(listener: FullscreenAdListener?)

    fun show(activity: Activity)
}

internal interface FullscreenLoadListener {

    fun onAdLoaded(ad: FullscreenSdkAd)

    fun onAdFailedToLoad(error: AdRequestError)
}

internal interface FullscreenSdkLoader {

    fun load(request: AdRequest, listener: FullscreenLoadListener)

    fun cancelLoading()
}

internal object FullscreenSdk {

    fun createLoader(format: FullscreenFormat, context: Context): FullscreenSdkLoader = when (format) {
        FullscreenFormat.INTERSTITIAL -> InterstitialSdkLoader(InterstitialAdLoader(context))
        FullscreenFormat.REWARDED -> RewardedSdkLoader(RewardedAdLoader(context))
        FullscreenFormat.APP_OPEN -> AppOpenSdkLoader(AppOpenAdLoader(context))
    }
}

private class InterstitialSdkLoader(private val loader: InterstitialAdLoader) : FullscreenSdkLoader {

    override fun load(request: AdRequest, listener: FullscreenLoadListener) {
        loader.loadAd(request, object : InterstitialAdLoadListener {

            override fun onAdLoaded(ad: InterstitialAd) = listener.onAdLoaded(InterstitialSdkAd(ad))

            override fun onAdFailedToLoad(error: AdRequestError) = listener.onAdFailedToLoad(error)
        })
    }

    override fun cancelLoading() = loader.cancelLoading()
}

private class InterstitialSdkAd(private val ad: InterstitialAd) : FullscreenSdkAd {

    override fun setListener(listener: FullscreenAdListener?) {
        ad.setAdEventListener(listener?.let(::InterstitialEvents))
    }

    override fun show(activity: Activity) = ad.show(activity)
}

private class InterstitialEvents(private val target: FullscreenAdListener) : InterstitialAdEventListener {

    override fun onAdShown() = target.onAdShown()

    override fun onAdFailedToShow(adError: AdError) = target.onAdFailedToShow(adError)

    override fun onAdDismissed() = target.onAdDismissed()

    override fun onAdClicked() = target.onAdClicked()

    override fun onAdImpression(impressionData: ImpressionData?) = target.onAdImpression(impressionData)
}

private class RewardedSdkLoader(private val loader: RewardedAdLoader) : FullscreenSdkLoader {

    override fun load(request: AdRequest, listener: FullscreenLoadListener) {
        loader.loadAd(request, object : RewardedAdLoadListener {

            override fun onAdLoaded(ad: RewardedAd) = listener.onAdLoaded(RewardedSdkAd(ad))

            override fun onAdFailedToLoad(error: AdRequestError) = listener.onAdFailedToLoad(error)
        })
    }

    override fun cancelLoading() = loader.cancelLoading()
}

private class RewardedSdkAd(private val ad: RewardedAd) : FullscreenSdkAd {

    override fun setListener(listener: FullscreenAdListener?) {
        ad.setAdEventListener(listener?.let(::RewardedEvents))
    }

    override fun show(activity: Activity) = ad.show(activity)
}

private class RewardedEvents(private val target: FullscreenAdListener) : RewardedAdEventListener {

    override fun onAdShown() = target.onAdShown()

    override fun onAdFailedToShow(adError: AdError) = target.onAdFailedToShow(adError)

    override fun onAdDismissed() = target.onAdDismissed()

    override fun onAdClicked() = target.onAdClicked()

    override fun onAdImpression(impressionData: ImpressionData?) = target.onAdImpression(impressionData)

    override fun onRewarded(reward: Reward) = target.onRewarded(reward)
}

private class AppOpenSdkLoader(private val loader: AppOpenAdLoader) : FullscreenSdkLoader {

    override fun load(request: AdRequest, listener: FullscreenLoadListener) {
        loader.loadAd(request, object : AppOpenAdLoadListener {

            override fun onAdLoaded(ad: AppOpenAd) = listener.onAdLoaded(AppOpenSdkAd(ad))

            override fun onAdFailedToLoad(error: AdRequestError) = listener.onAdFailedToLoad(error)
        })
    }

    override fun cancelLoading() = loader.cancelLoading()
}

private class AppOpenSdkAd(private val ad: AppOpenAd) : FullscreenSdkAd {

    override fun setListener(listener: FullscreenAdListener?) {
        ad.setAdEventListener(listener?.let(::AppOpenEvents))
    }

    override fun show(activity: Activity) = ad.show(activity)
}

private class AppOpenEvents(private val target: FullscreenAdListener) : AppOpenAdEventListener {

    override fun onAdShown() = target.onAdShown()

    override fun onAdFailedToShow(adError: AdError) = target.onAdFailedToShow(adError)

    override fun onAdDismissed() = target.onAdDismissed()

    override fun onAdClicked() = target.onAdClicked()

    override fun onAdImpression(impressionData: ImpressionData?) = target.onAdImpression(impressionData)
}
