class_name YandexBannerAdSize
extends Resource

## Requested size in Android dp / iOS points, independent of Godot viewport stretch.
enum Mode { STICKY, INLINE }
const _MAX_DIMENSION := 2147483647.0
@export var mode: Mode = Mode.STICKY
@export var width: float = 320.0
@export var max_height: float = 0.0


static func sticky(width: float) -> YandexBannerAdSize:
    var result := YandexBannerAdSize.new()
    result.width = width
    return result


static func inline(width: float, max_height: float) -> YandexBannerAdSize:
    var result := YandexBannerAdSize.new()
    result.mode = Mode.INLINE
    result.width = width
    result.max_height = max_height
    return result


func _is_valid() -> bool:
    return (
        mode in [Mode.STICKY, Mode.INLINE]
        and is_finite(width) and width >= 1 and width <= _MAX_DIMENSION
        and (
            mode == Mode.STICKY
            or (is_finite(max_height) and max_height >= 1 and max_height <= _MAX_DIMENSION)
        )
    )


func _mode_name() -> String:
    return "sticky" if mode == Mode.STICKY else "inline"
