class_name YandexRewardedAdLoader
extends "res://addons/yandex_mobile_ads/internal/fullscreen_ad_loader.gd"

signal ad_loaded(ad: YandexRewardedAd)


func _format() -> String:
    return "rewarded"


func _deliver_loaded(ad_id: int) -> void:
    ad_loaded.emit(YandexRewardedAd.new(_native, ad_id))
