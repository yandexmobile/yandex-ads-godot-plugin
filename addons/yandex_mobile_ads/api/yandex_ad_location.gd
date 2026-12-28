class_name YandexAdLocation
extends RefCounted

var latitude: float
var longitude: float
var accuracy: float


func _init(p_latitude: float, p_longitude: float, p_accuracy: float) -> void:
	latitude = p_latitude
	longitude = p_longitude
	accuracy = p_accuracy

