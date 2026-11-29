extends SceneTree

## build_ui_theme.gd: Генерация единого ресурса Theme (res://data/resources/ui/bremen_theme.tres) (Issue #66)

const OUTPUT_PATH: String = "res://data/resources/ui/bremen_theme.tres"
const PIXEL_FONT_PATH: String = "res://assets/fonts/ark-pixel-10px-proportional-latin.ttf"
const FALLBACK_FONT_PATH: String = "res://assets/fonts/Xolonium-Regular.ttf"
const UI_SPRITE_DIR: String = "res://assets/sprites/ui/"


func _init() -> void:
	var theme: Theme = _build_theme()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/resources/ui"))
	var err: Error = ResourceSaver.save(theme, OUTPUT_PATH)
	if err != OK:
		push_error("Failed to save theme to " + OUTPUT_PATH + " error=" + str(err))
		quit(1)
		return
	print("Saved unified pixel UI theme: ", OUTPUT_PATH)
	quit(0)


func _load_tex(file_name: String) -> Texture2D:
	var tex: Texture2D = ResourceLoader.load(UI_SPRITE_DIR + file_name) as Texture2D
	assert(tex != null, "Missing UI sprite texture: " + UI_SPRITE_DIR + file_name)
	return tex


func _make_9slice(
	file_name: String,
	tex_l: float,
	tex_t: float,
	tex_r: float,
	tex_b: float,
	pad_l: float,
	pad_t: float,
	pad_r: float,
	pad_b: float,
	expand_all: float = 0.0
) -> StyleBoxTexture:
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = _load_tex(file_name)
	sb.texture_margin_left = tex_l
	sb.texture_margin_top = tex_t
	sb.texture_margin_right = tex_r
	sb.texture_margin_bottom = tex_b
	sb.content_margin_left = pad_l
	sb.content_margin_top = pad_t
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	if expand_all > 0.0:
		sb.expand_margin_left = expand_all
		sb.expand_margin_top = expand_all
		sb.expand_margin_right = expand_all
		sb.expand_margin_bottom = expand_all
	return sb


func _build_theme() -> Theme:
	var theme: Theme = Theme.new()

	var base_font: FontFile = ResourceLoader.load(PIXEL_FONT_PATH) as FontFile
	assert(base_font != null, "Missing pixel font: " + PIXEL_FONT_PATH)
	var pixel_font: FontVariation = FontVariation.new()
	pixel_font.base_font = base_font
	var fallback_font: FontFile = ResourceLoader.load(FALLBACK_FONT_PATH) as FontFile
	if fallback_font != null:
		var fbs: Array[Font] = [fallback_font]
		pixel_font.fallbacks = fbs
	theme.default_font = pixel_font
	theme.default_font_size = 10

	# --- PanelContainer + Variations ---
	var panel_main: StyleBoxTexture = _make_9slice("ui_panel_main.png", 7.0, 7.0, 7.0, 7.0, 5.0, 4.0, 5.0, 4.0)
	var panel_compact: StyleBoxTexture = _make_9slice("ui_panel_main.png", 7.0, 7.0, 7.0, 7.0, 5.0, 2.0, 5.0, 2.0)
	var panel_accent: StyleBoxTexture = _make_9slice("ui_panel_accent.png", 7.0, 7.0, 7.0, 7.0, 6.0, 4.0, 6.0, 4.0)
	var panel_violet: StyleBoxTexture = _make_9slice("ui_panel_violet.png", 7.0, 7.0, 7.0, 7.0, 6.0, 5.0, 6.0, 5.0)
	var panel_inset: StyleBoxTexture = _make_9slice("ui_panel_inset.png", 4.0, 4.0, 4.0, 4.0, 3.0, 3.0, 3.0, 3.0)
	var panel_card_active: StyleBoxTexture = _make_9slice("ui_panel_accent.png", 7.0, 7.0, 7.0, 7.0, 3.0, 3.0, 3.0, 3.0)

	theme.set_stylebox("panel", "PanelContainer", panel_main)
	for var_spec: Array in [
		["PanelCompact", panel_compact],
		["PanelAccent", panel_accent],
		["PanelViolet", panel_violet],
		["PanelInset", panel_inset],
		["PanelCard", panel_inset],
		["PanelCardActive", panel_card_active]
	]:
		var var_name: String = String(var_spec[0])
		var var_sb: StyleBox = var_spec[1] as StyleBox
		theme.set_type_variation(StringName(var_name), &"PanelContainer")
		theme.set_stylebox("panel", var_name, var_sb)

	# --- Button + Variations ---
	var btn_disabled: StyleBoxTexture = _make_9slice("ui_btn_disabled.png", 6.0, 5.0, 6.0, 5.0, 6.0, 2.0, 6.0, 2.0)
	_apply_button_set(
		theme,
		"Button",
		"ui_btn",
		btn_disabled,
		Color(0.88, 0.94, 1.0, 1.0),
		Color(1.0, 1.0, 0.65, 1.0),
		Color(1.0, 0.96, 0.4, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.45, 0.48, 0.54, 0.72)
	)

	theme.set_type_variation(&"FusionButton", &"Button")
	_apply_button_set(
		theme,
		"FusionButton",
		"ui_btn_fusion",
		btn_disabled,
		Color(1.0, 0.92, 0.45, 1.0),
		Color(1.0, 1.0, 0.72, 1.0),
		Color(1.0, 1.0, 0.8, 1.0),
		Color(1.0, 1.0, 0.92, 1.0),
		Color(0.45, 0.48, 0.54, 0.72)
	)

	theme.set_type_variation(&"DangerButton", &"Button")
	_apply_button_set(
		theme,
		"DangerButton",
		"ui_btn_danger",
		btn_disabled,
		Color(0.98, 0.78, 0.84, 1.0),
		Color(1.0, 0.88, 0.92, 1.0),
		Color(1.0, 0.95, 0.75, 1.0),
		Color(1.0, 0.95, 0.98, 1.0),
		Color(0.45, 0.48, 0.54, 0.72)
	)

	# --- Label & RichTextLabel ---
	theme.set_color("font_color", "Label", Color(0.92, 0.95, 1.0, 1.0))
	theme.set_font_size("font_size", "Label", 10)
	theme.set_color("default_color", "RichTextLabel", Color(0.92, 0.95, 1.0, 1.0))
	theme.set_font_size("normal_font_size", "RichTextLabel", 10)
	theme.set_font_size("font_size", "Button", 10)
	theme.set_font_size("font_size", "FusionButton", 10)
	theme.set_font_size("font_size", "DangerButton", 10)
	theme.set_font_size("font_size", "CheckButton", 10)

	# --- ProgressBar ---
	theme.set_stylebox("background", "ProgressBar", _make_9slice("ui_progress_bg.png", 3.0, 3.0, 3.0, 3.0, 2.0, 1.0, 2.0, 1.0))
	theme.set_stylebox("fill", "ProgressBar", _make_9slice("ui_progress_fill.png", 2.0, 2.0, 2.0, 2.0, 0.0, 0.0, 0.0, 0.0))
	theme.set_color("font_color", "ProgressBar", Color(0.95, 0.98, 1.0, 1.0))
	theme.set_font_size("font_size", "ProgressBar", 10)

	# --- HSlider ---
	theme.set_stylebox("slider", "HSlider", _make_9slice("ui_slider_bg.png", 2.0, 2.0, 2.0, 2.0, 0.0, 2.0, 0.0, 2.0))
	var sl_area: StyleBoxTexture = _make_9slice("ui_progress_fill.png", 2.0, 2.0, 2.0, 2.0, 0.0, 2.0, 0.0, 2.0)
	theme.set_stylebox("grabber_area", "HSlider", sl_area)
	theme.set_stylebox("grabber_area_highlight", "HSlider", sl_area)
	theme.set_icon("grabber", "HSlider", _load_tex("ui_slider_grabber.png"))
	theme.set_icon("grabber_highlight", "HSlider", _load_tex("ui_slider_grabber_hl.png"))

	# --- CheckButton ---
	var chk_on: Texture2D = _load_tex("ui_check_on.png")
	var chk_off: Texture2D = _load_tex("ui_check_off.png")
	theme.set_icon("checked", "CheckButton", chk_on)
	theme.set_icon("unchecked", "CheckButton", chk_off)
	theme.set_icon("checked_disabled", "CheckButton", chk_off)
	theme.set_icon("unchecked_disabled", "CheckButton", chk_off)
	var chk_norm: StyleBoxEmpty = StyleBoxEmpty.new()
	chk_norm.content_margin_left = 4.0
	chk_norm.content_margin_top = 1.0
	chk_norm.content_margin_right = 4.0
	chk_norm.content_margin_bottom = 1.0
	theme.set_stylebox("normal", "CheckButton", chk_norm)
	theme.set_stylebox("hover", "CheckButton", _make_9slice("ui_panel_inset.png", 4.0, 4.0, 4.0, 4.0, 4.0, 1.0, 4.0, 1.0))
	theme.set_stylebox("pressed", "CheckButton", _make_9slice("ui_panel_inset.png", 4.0, 4.0, 4.0, 4.0, 4.0, 1.0, 4.0, 1.0))
	theme.set_stylebox("focus", "CheckButton", _make_9slice("ui_btn_focus.png", 6.0, 5.0, 6.0, 5.0, 4.0, 1.0, 4.0, 1.0, 1.0))
	theme.set_stylebox("disabled", "CheckButton", chk_norm)
	theme.set_color("font_color", "CheckButton", Color(0.9, 0.94, 1.0, 1.0))
	theme.set_color("font_focus_color", "CheckButton", Color(1.0, 0.96, 0.45, 1.0))
	theme.set_color("font_hover_color", "CheckButton", Color(0.55, 0.98, 1.0, 1.0))
	theme.set_color("font_pressed_color", "CheckButton", Color(0.55, 1.0, 0.72, 1.0))

	# --- ScrollBars ---
	var sc_bg: StyleBoxTexture = _make_9slice("ui_scroll_bg.png", 2.0, 2.0, 2.0, 2.0, 0.0, 0.0, 0.0, 0.0)
	var sc_gr: StyleBoxTexture = _make_9slice("ui_scroll_grabber.png", 2.0, 2.0, 2.0, 2.0, 0.0, 0.0, 0.0, 0.0)
	for sb_type: String in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", sb_type, sc_bg)
		theme.set_stylebox("scroll_focus", sb_type, sc_bg)
		theme.set_stylebox("grabber", sb_type, sc_gr)
		theme.set_stylebox("grabber_highlight", sb_type, sc_gr)
		theme.set_stylebox("grabber_pressed", sb_type, sc_gr)

	return theme


func _apply_button_set(
	theme: Theme,
	type_name: String,
	sprite_prefix: String,
	disabled_sb: StyleBoxTexture,
	col_normal: Color,
	col_hover: Color,
	col_focus: Color,
	col_pressed: Color,
	col_disabled: Color
) -> void:
	theme.set_stylebox("normal", type_name, _make_9slice(sprite_prefix + "_normal.png", 6.0, 5.0, 6.0, 5.0, 6.0, 2.0, 6.0, 2.0))
	theme.set_stylebox("hover", type_name, _make_9slice(sprite_prefix + "_hover.png", 6.0, 5.0, 6.0, 5.0, 6.0, 2.0, 6.0, 2.0))
	theme.set_stylebox("focus", type_name, _make_9slice(sprite_prefix + "_focus.png", 6.0, 5.0, 6.0, 5.0, 6.0, 2.0, 6.0, 2.0, 1.0))
	theme.set_stylebox("pressed", type_name, _make_9slice(sprite_prefix + "_pressed.png", 6.0, 5.0, 6.0, 5.0, 6.0, 2.0, 6.0, 2.0))
	theme.set_stylebox("disabled", type_name, disabled_sb)

	theme.set_color("font_color", type_name, col_normal)
	theme.set_color("font_hover_color", type_name, col_hover)
	theme.set_color("font_focus_color", type_name, col_focus)
	theme.set_color("font_pressed_color", type_name, col_pressed)
	theme.set_color("font_disabled_color", type_name, col_disabled)
