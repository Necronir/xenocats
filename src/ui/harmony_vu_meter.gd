class_name HarmonyVuMeter
extends Control

## HarmonyVuMeter: Анимированный VU-метр / эквалайзер для шкалы ГАРМОНИЯ (Issue #66)

var max_value: float = 100.0
var value: float = 0.0:
	set(v):
		value = clampf(v, 0.0, maxf(1.0, max_value))
		if _value_label != null:
			_value_label.text = str(int(round(value))) + "%"
		queue_redraw()

var band_count: int = 10
var anim_time: float = 0.0
var band_levels: PackedFloat32Array = PackedFloat32Array()
var peak_levels: PackedFloat32Array = PackedFloat32Array()

var _value_label: Label = null


func _init() -> void:
	custom_minimum_size = Vector2(108, 18)
	band_levels.resize(band_count)
	peak_levels.resize(band_count)
	for i: int in range(band_count):
		band_levels[i] = 0.0
		peak_levels[i] = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_INHERIT
	if custom_minimum_size.x < 104.0 or custom_minimum_size.y < 16.0:
		custom_minimum_size = Vector2(108, 18)

	_value_label = Label.new()
	_value_label.name = "HarmonyValueLabel"
	_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value_label.anchor_left = 1.0
	_value_label.anchor_right = 1.0
	_value_label.anchor_top = 0.0
	_value_label.anchor_bottom = 1.0
	_value_label.offset_left = -34.0
	_value_label.offset_right = -2.0
	_value_label.offset_top = 0.0
	_value_label.offset_bottom = 0.0
	_value_label.add_theme_font_size_override("font_size", 10)
	_value_label.add_theme_color_override("font_color", Color(0.55, 0.96, 1.0, 1.0))
	_value_label.text = str(int(round(value))) + "%"
	add_child(_value_label)


func get_lit_band_count() -> int:
	var ratio: float = clampf(value / maxf(1.0, max_value), 0.0, 1.0)
	if ratio <= 0.0:
		return 0
	return clampi(int(ceil(ratio * float(band_count))), 1, band_count)


func _process(delta: float) -> void:
	anim_time += delta
	if band_levels.size() != band_count:
		band_levels.resize(band_count)
		peak_levels.resize(band_count)

	var ratio: float = clampf(value / maxf(1.0, max_value), 0.0, 1.0)
	var lit_bands: int = get_lit_band_count()
	var tempo: float = 5.5 + ratio * 6.5

	for i: int in range(band_count):
		var target_lvl: float = 0.0
		if i < lit_bands and ratio > 0.0:
			var wave_a: float = 0.5 + 0.5 * sin(anim_time * tempo + float(i) * 0.85)
			var wave_b: float = 0.5 + 0.5 * cos(anim_time * (tempo * 1.45) - float(i) * 1.35)
			var harmonic: float = 0.45 + 0.55 * (wave_a * 0.65 + wave_b * 0.35)
			target_lvl = clampf(maxf(0.22, ratio * harmonic), 0.0, 1.0)
		band_levels[i] = target_lvl
		peak_levels[i] = maxf(target_lvl, maxf(0.0, peak_levels[i] - delta * 0.85))

	if _value_label != null:
		if ratio >= 0.999:
			var pulse_c: float = 0.78 + 0.22 * sin(anim_time * 10.0)
			_value_label.add_theme_color_override("font_color", Color(1.0, 0.92 * pulse_c + 0.08, 0.35, 1.0))
		elif ratio >= 0.5:
			_value_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.38, 1.0))
		else:
			_value_label.add_theme_color_override("font_color", Color(0.45, 0.95, 1.0, 1.0))

	queue_redraw()


func _draw() -> void:
	var w: int = maxi(48, int(round(size.x)))
	var h: int = maxi(14, int(round(size.y)))
	var meter_w: int = maxi(28, w - 36)
	var ratio: float = clampf(value / maxf(1.0, max_value), 0.0, 1.0)

	# Dark VFD housing
	draw_rect(Rect2(0, 0, meter_w, h), Color(0.03, 0.05, 0.09, 0.96), true)
	var border_col: Color = Color(0.28, 0.68, 0.88, 0.95)
	if ratio >= 0.999:
		var pulse_b: float = 0.75 + 0.25 * sin(anim_time * 10.0)
		border_col = Color(1.0, 0.88 * pulse_b, 0.3, 1.0)
	elif ratio >= 0.5:
		border_col = Color(0.95, 0.76, 0.28, 0.98)
	draw_rect(Rect2(0, 0, meter_w, h), border_col, false, 1.0)

	var inner_x: int = 2
	var inner_y: int = 2
	var inner_w: int = maxi(10, meter_w - 4)
	var inner_h: int = maxi(10, h - 4)
	var led_rows: int = 5
	var lit_bands: int = get_lit_band_count()

	var col_step: float = float(inner_w) / float(maxi(1, band_count))
	var col_w: int = maxi(2, int(floor(col_step)) - 1)
	var row_step: float = float(inner_h) / float(led_rows)
	var led_h: int = maxi(1, int(floor(row_step)) - 1)

	for i: int in range(band_count):
		var bx: int = inner_x + int(floor(float(i) * col_step))
		if bx + col_w > inner_x + inner_w:
			col_w = maxi(1, inner_x + inner_w - bx)

		var lvl: float = band_levels[i] if i < band_levels.size() else 0.0
		var peak: float = peak_levels[i] if i < peak_levels.size() else 0.0
		var active_rows: int = 0
		if i < lit_bands and ratio > 0.0:
			active_rows = clampi(int(ceil(lvl * float(led_rows))), 1, led_rows)
		var peak_row: int = clampi(int(floor(peak * float(led_rows - 1))), 0, led_rows - 1)

		for r: int in range(led_rows):
			var by: int = inner_y + inner_h - 1 - int(floor(float(r + 1) * row_step)) + 1
			if by < inner_y:
				by = inner_y
			var is_lit: bool = (r < active_rows)
			var is_peak: bool = (peak > 0.05 and r == peak_row)

			var led_col: Color = Color(0.1, 0.14, 0.2, 0.9)
			if is_lit or is_peak:
				if r <= 1:
					led_col = Color(0.28, 0.92, 0.85, 1.0)
				elif r <= 2:
					led_col = Color(0.45, 0.96, 0.45, 1.0)
				elif r == 3:
					led_col = Color(1.0, 0.84, 0.25, 1.0)
				else:
					led_col = Color(1.0, 0.38, 0.32, 1.0)
				if is_peak and not is_lit:
					led_col = Color(1.0, 0.96, 0.72, 0.95)

			draw_rect(Rect2(bx, by, col_w, led_h), led_col, true)
