class_name YandexRewardedAd
extends "res://addons/yandex_mobile_ads/internal/fullscreen_ad.gd"

signal ad_rewarded(reward: YandexAdReward)


func _on_format_event(event: String, data: Dictionary) -> void:
    if event == "rewarded":
        ad_rewarded.emit(YandexAdReward.new(data.get("amount", 0), data.get("type", "")))
