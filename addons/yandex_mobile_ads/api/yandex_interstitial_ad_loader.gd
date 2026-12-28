class_name YandexInterstitialAdLoader
extends "res://addons/yandex_mobile_ads/internal/fullscreen_ad_loader.gd"

signal ad_loaded(ad: YandexInterstitialAd)


func _format() -> String:
    return "interstitial"


func _deliver_loaded(ad_id: int) -> void:
    ad_loaded.emit(YandexInterstitialAd.new(_native, ad_id))
