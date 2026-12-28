class_name YandexAdReward
extends RefCounted

var amount: int
var type: String


func _init(p_amount: int, p_type: String) -> void:
    amount = p_amount
    type = p_type
