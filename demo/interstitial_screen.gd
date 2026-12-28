extends "fullscreen_screen.gd"

const DEMO_AD_UNIT := "demo-interstitial-yandex"

var _loader := YandexInterstitialAdLoader.new()
var _ad: YandexInterstitialAd


func _ready() -> void:
	super()
	_loader.ad_loaded.connect(_on_ad_loaded)
	_loader.ad_failed_to_load.connect(_on_load_failed)


func _load_ad() -> Error:
	return _loader.load_ad(_request(DEMO_AD_UNIT))


func _on_ad_loaded(ad: YandexInterstitialAd) -> void:
	_ad = ad
	_ad.ad_shown.connect(_on_shown)
	_ad.ad_failed_to_show.connect(_on_show_failed)
	_ad.ad_dismissed.connect(_on_dismissed)
	_ad.ad_clicked.connect(_on_clicked)
	_ad.ad_impression.connect(_on_impression)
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
		_ad.dispose()
		_ad = null


func _exit_tree() -> void:
	_loader.ad_loaded.disconnect(_on_ad_loaded)
	_loader.ad_failed_to_load.disconnect(_on_load_failed)
	_loader.dispose()
	_dispose_ad()
