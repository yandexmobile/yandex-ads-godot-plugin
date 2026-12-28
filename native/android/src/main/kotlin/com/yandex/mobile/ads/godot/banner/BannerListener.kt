package com.yandex.mobile.ads.godot.banner

import com.yandex.mobile.ads.banner.BannerAdEventListener
import com.yandex.mobile.ads.common.AdRequestError
import com.yandex.mobile.ads.common.ImpressionData

internal class BannerListener(private val owner: BannerAd) : BannerAdEventListener {

    override fun onAdLoaded() = owner.loaded()

    override fun onAdFailedToLoad(error: AdRequestError) = owner.failed(error)

    override fun onAdClicked() = owner.clicked()

    override fun onImpression(impressionData: ImpressionData?) = owner.impression(impressionData)
}
