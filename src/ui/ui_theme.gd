class_name UiTheme
extends RefCounted

## UiTheme: Централизованный помощник применения единой пиксельной темы Bremen-4 (Issue #66)

const THEME_PATH: String = "res://data/resources/ui/bremen_theme.tres"
const PIXEL_FONT_PATH: String = "res://assets/fonts/ark-pixel-10px-proportional-latin.ttf"

static var _cached_theme: Theme = null


static func clear_cache() -> void:
	_cached_theme = null


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	if ResourceLoader.exists(THEME_PATH):
		var loaded: Theme = ResourceLoader.load(THEME_PATH) as Theme
		if loaded != null:
			_cached_theme = loaded
			return _cached_theme
	return null


static func apply_theme(ctrl: Control) -> void:
	if ctrl == null:
		return
	var t: Theme = get_theme()
	if t != null:
		ctrl.theme = t


static func apply_panel(panel: PanelContainer, variation: StringName = &"") -> void:
	if panel == null:
		return
	panel.theme_type_variation = variation
	if panel.has_theme_stylebox_override(&"panel"):
		panel.remove_theme_stylebox_override(&"panel")


static func apply_button(
	btn: Button,
	variant: StringName = &"default",
	font_col: Color = Color(-1.0, -1.0, -1.0, -1.0),
	clip_overflow: bool = false
) -> void:
	if btn == null:
		return
	btn.clip_text = clip_overflow
	btn.text_overrun_behavior = (
		TextServer.OVERRUN_TRIM_ELLIPSIS
		if clip_overflow
		else TextServer.OVERRUN_NO_TRIMMING
	)
	btn.focus_mode = Control.FOCUS_ALL

	var style_type: StringName = &"Button"
	if variant == &"fusion":
		btn.theme_type_variation = &"FusionButton"
		style_type = &"FusionButton"
	elif variant == &"back" or variant == &"danger":
		btn.theme_type_variation = &"DangerButton"
		style_type = &"DangerButton"
	else:
		btn.theme_type_variation = &""

	var t: Theme = get_theme()
	if t != null and t.has_stylebox(&"focus", style_type):
		btn.add_theme_stylebox_override(&"focus", t.get_stylebox(&"focus", style_type))

	if font_col.a >= 0.0:
		btn.add_theme_color_override(&"font_color", font_col)
	elif btn.has_theme_color_override(&"font_color"):
		btn.remove_theme_color_override(&"font_color")
