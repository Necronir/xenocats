class_name SegmentedHpBar
extends Control

## SegmentedHpBar: Сегментированный индикатор HP детали меха в стиле Front Mission (Issue #66)

var segment_count: int = 8
var current_hp: int = 0
var max_hp: int = 100
var base_color: Color = Color(0.3, 0.85, 0.95, 1.0)
var is_broken: bool = false
var _pulse_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_INHERIT
	if custom_minimum_size.y < 5.0:
		custom_minimum_size.y = 5.0


func set_hp(cur: int, mx: int, fill_color: Color = Color(-1.0, -1.0, -1.0, -1.0)) -> void:
	max_hp = maxi(1, mx)
	current_hp = clampi(cur, 0, max_hp)
	is_broken = (current_hp <= 0)
	if fill_color.a >= 0.0:
		base_color = fill_color
	queue_redraw()


func get_hp_ratio() -> float:
	if max_hp <= 0:
		return 0.0
	return clampf(float(current_hp) / float(max_hp), 0.0, 1.0)


func get_filled_segments() -> int:
	if current_hp <= 0 or segment_count <= 0:
		return 0
	return clampi(int(ceil(get_hp_ratio() * float(segment_count))), 1, segment_count)


func _process(delta: float) -> void:
	if not is_broken and current_hp > 0 and get_hp_ratio() <= 0.25:
		_pulse_time += delta
		queue_redraw()


func _draw() -> void:
	var w: int = maxi(8, int(round(size.x)))
	var h: int = maxi(5, int(round(size.y)))
	var count: int = maxi(1, segment_count)

	# Dark recessed housing + pixel border
	draw_rect(Rect2(0, 0, w, h), Color(0.04, 0.06, 0.1, 0.95), true)
	var frame_col: Color = Color(0.85, 0.28, 0.3, 0.95) if is_broken else Color(0.28, 0.52, 0.7, 0.9)
	draw_rect(Rect2(0, 0, w, h), frame_col, false, 1.0)

	var inner_x: int = 2
	var inner_y: int = 1
	var inner_w: int = maxi(4, w - 4)
	var inner_h: int = maxi(3, h - 2)

	var ratio: float = get_hp_ratio()
	var exact_fill: float = ratio * float(count)
	var active_col: Color = base_color
	if is_broken:
		active_col = Color(0.35, 0.12, 0.14, 0.9)
	elif ratio <= 0.25:
		var pulse: float = 0.65 + 0.35 * sin(_pulse_time * 9.0)
		active_col = Color(1.0 * pulse + 0.2, 0.22, 0.24, 1.0)
	elif ratio <= 0.5:
		active_col = Color(0.98, 0.76, 0.22, 1.0)

	var total_gaps: int = count - 1
	var seg_w_f: float = float(maxi(count, inner_w - total_gaps)) / float(count)

	for i: int in range(count):
		var sx: int = inner_x + int(round(float(i) * (seg_w_f + 1.0)))
		var next_sx: int = inner_x + int(round(float(i + 1) * (seg_w_f + 1.0))) - 1
		if i == count - 1:
			next_sx = inner_x + inner_w
		var sw: int = maxi(1, next_sx - sx)
		if sx >= inner_x + inner_w:
			break
		if sx + sw > inner_x + inner_w:
			sw = inner_x + inner_w - sx

		if is_broken:
			draw_rect(Rect2(sx, inner_y, sw, inner_h), Color(0.22, 0.08, 0.1, 0.9), true)
			if i == count / 2 and inner_h >= 3:
				draw_rect(Rect2(sx, inner_y + inner_h / 2, sw, 1), Color(0.95, 0.35, 0.35, 0.9), true)
			continue

		draw_rect(Rect2(sx, inner_y, sw, inner_h), Color(0.11, 0.14, 0.2, 0.95), true)

		var seg_fill: float = clampf(exact_fill - float(i), 0.0, 1.0)
		if seg_fill > 0.0:
			var fw: int = maxi(1, int(round(float(sw) * seg_fill)))
			draw_rect(Rect2(sx, inner_y, fw, inner_h), active_col, true)
			if inner_h >= 3:
				var hi_col: Color = Color(minf(1.0, active_col.r + 0.28), minf(1.0, active_col.g + 0.28), minf(1.0, active_col.b + 0.28), 0.85)
				draw_rect(Rect2(sx, inner_y, fw, 1), hi_col, true)
