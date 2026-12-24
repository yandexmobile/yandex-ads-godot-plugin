extends RefCounted

const BACKGROUND := Color("#f2f2f2")
const HEADER := Color("#b4b1b1")
const TEXT := Color("#212121")
const GREEN := Color("#2e8b57")
const DISABLED := Color("#919191")


static func border(color: Color, padding: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = BACKGROUND
	box.border_color = color
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16
	theme.set_color("font_color", "Label", TEXT)
	for type in [&"Button", &"OptionButton", &"CheckButton"]:
		for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
			theme.set_color(state, type, TEXT)
		theme.set_color("font_disabled_color", type, DISABLED)
	for state in [&"normal", &"hover", &"pressed", &"disabled"]:
		theme.set_stylebox(state, "Button", StyleBoxEmpty.new())
		theme.set_stylebox(state, "OptionButton", border(TEXT))
	theme.set_stylebox("normal", "LineEdit", border(TEXT))
	theme.set_constant("minimum_character_width", "LineEdit", 2)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", DISABLED)
	for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		theme.set_color(state, "AdAction", GREEN)
	theme.set_type_variation("AdAction", "Button")
	theme.set_color("font_disabled_color", "AdAction", DISABLED)
	theme.set_font_size("font_size", "AdAction", 14)
	for state in [&"normal", &"hover", &"pressed"]:
		theme.set_stylebox(state, "AdAction", border(GREEN, 4))
	theme.set_stylebox("disabled", "AdAction", border(DISABLED, 4))
	theme.set_type_variation(&"AndroidDebugAction", &"Button")
	theme.set_font_size(&"font_size", &"AndroidDebugAction", 14)
	for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		theme.set_color(state, &"AndroidDebugAction", Color.WHITE)
	theme.set_color(&"font_disabled_color", &"AndroidDebugAction", BACKGROUND)
	for state in [&"normal", &"hover", &"pressed", &"disabled"]:
		var fill := Color.BLACK if state == &"normal" else Color("#404040")
		var action := StyleBoxFlat.new()
		action.bg_color = fill
		action.set_corner_radius_all(2)
		action.content_margin_left = 8
		action.content_margin_right = 8
		action.content_margin_top = 6
		action.content_margin_bottom = 6
		theme.set_stylebox(state, &"AndroidDebugAction", action)
	return theme
