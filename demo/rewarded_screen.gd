extends "fullscreen_screen.gd"

const DEMO_AD_UNIT := "demo-rewarded-yandex"

var _loader := YandexRewardedAdLoader.new()
var _ad: YandexRewardedAd


func _ready() -> void:
	super()
	_loader.ad_loaded.connect(_on_ad_loaded)
	_loader.ad_failed_to_load.connect(_on_load_failed)


func _load_ad() -> Error:
	_dispose_ad()
	return _loader.load_ad(_request(DEMO_AD_UNIT))


func _on_ad_loaded(ad: YandexRewardedAd) -> void:
	_ad = ad
	_ad.ad_shown.connect(_on_shown)
	_ad.ad_failed_to_show.connect(_on_show_failed)
	_ad.ad_dismissed.connect(_on_dismissed)
	_ad.ad_clicked.connect(_on_clicked)
	_ad.ad_impression.connect(_on_impression)
	_ad.ad_rewarded.connect(_on_rewarded)
	_on_loaded()


func _show_ad() -> Error:
	return _ad.show()


func _dispose_ad() -> void:
	if _ad != null:
		_ad.ad_shown.disconnect(_on_shown)
		_ad.ad_failed_to_show.disconnect(_on_show_failed)
		_ad.ad_dismissed.disconnect(_on_dismissed)
		_ad.ad_clicked.disconnect(_on_clicked)
		_ad.ad_impression.disconnect(_on_impression)
		_ad.ad_rewarded.disconnect(_on_rewarded)
		_ad.dispose()
		_ad = null


func _exit_tree() -> void:
	_loader.ad_loaded.disconnect(_on_ad_loaded)
	_loader.ad_failed_to_load.disconnect(_on_load_failed)
	_loader.dispose()
	_dispose_ad()


func _on_rewarded(reward: YandexAdReward) -> void:
	_log("Did reward: %s %s" % [reward.amount, reward.type])


func _on_dismissed() -> void:
	# The SDK can send the actual reward after dismissal.
	_log("Did dismiss")
	_set_state(State.IDLE)
