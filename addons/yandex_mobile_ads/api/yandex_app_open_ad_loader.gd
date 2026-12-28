class_name YandexAppOpenAdLoader
extends "res://addons/yandex_mobile_ads/internal/fullscreen_ad_loader.gd"

signal ad_loaded(ad: YandexAppOpenAd)


func _format() -> String:
    return "app_open"


func _deliver_loaded(ad_id: int) -> void:
    ad_loaded.emit(YandexAppOpenAd.new(_native, ad_id))
