class_name QTEController
extends Control

## QTEController: Тайминг-шкала атаки в стиле Paper Mario (ADR-001 Section 1 & 2.4)

signal qte_completed(multiplier: float, label_text: String, bonus_sync: int)

var _active: bool = false
var _cursor_pos: float = 0.0
var _cursor_dir: float = 1.0
var _speed: float = 1.55
var _elapsed: float = 0.0
var _resolved: bool = false

var _title_label: Label = null
var _hint_label: Label = null
var _bar_area: Control = null
var _strike_btn: Button = null
var _perfect_glow_sprite: Sprite2D = null
var _vfx_overlay: Control = null

var _pulse_time: float = 0.0
var _qte_session_id: int = 0
var _cursor_trail: Array[Dictionary] = []
var _crit_shockwaves: Array[Dictionary] = []
var _crit_notes: Array[Dictionary] = []
var _crit_sparks: Array[Dictionary] = []
var _crit_flash_alpha: float = 0.0
var _last_burst_origin: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

const PERFECT_MIN: float = 0.72
const PERFECT_MAX: float = 0.84
const GOOD_MIN: float = 0.54
const GOOD_MAX: float = 0.92
const TRAIL_LIFETIME: float = 0.14
const MAX_TRAIL_SAMPLES: int = 10
const CRIT_BURST_DURATION: float = 0.32

func _ready() -> void:
	_rng.randomize()
	custom_minimum_size = Vector2(280, 92)
	size = Vector2(280, 92)
	visible = false

	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.14, 0.96)
	style.border_color = Color(0.3, 0.85, 1.0, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.text = "ТАЙМИНГ АТАКИ (QTE)"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 10)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.4))
	vbox.add_child(_title_label)

	_bar_area = Control.new()
	_bar_area.custom_minimum_size = Vector2(240, 24)
	_bar_area.draw.connect(_on_bar_draw)
	_bar_area.resized.connect(_sync_perfect_glow)
	vbox.add_child(_bar_area)

	_perfect_glow_sprite = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEAM_TEX_PATH,
		Color(0.25, 0.98, 1.0, 0.42),
		Vector2.ZERO,
		Vector2(0.8, 0.8),
		"PerfectZoneGlow"
	)
	_perfect_glow_sprite.process_mode = Node.PROCESS_MODE_PAUSABLE
	_perfect_glow_sprite.z_index = 1
	_bar_area.add_child(_perfect_glow_sprite)

	var bottom_row: HBoxContainer = HBoxContainer.new()
	bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(bottom_row)

	_hint_label = Label.new()
	_hint_label.text = "Нажмите [ПРОБЕЛ / A / ТАЧ] для удара!"
	_hint_label.add_theme_font_size_override("font_size", 10)
	bottom_row.add_child(_hint_label)

	_strike_btn = Button.new()
	_strike_btn.text = "УДАР! [ТАЧ/A]"
	_strike_btn.add_theme_font_size_override("font_size", 10)
	_strike_btn.pressed.connect(trigger_strike)
	bottom_row.add_child(_strike_btn)

	_vfx_overlay = Control.new()
	_vfx_overlay.name = "QTEVFXOverlay"
	_vfx_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vfx_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vfx_overlay.clip_contents = false
	_vfx_overlay.z_index = 4
	_vfx_overlay.process_mode = Node.PROCESS_MODE_PAUSABLE
	_vfx_overlay.draw.connect(_on_vfx_overlay_draw)
	add_child(_vfx_overlay)

	_sync_perfect_glow()

func start_qte(skill_name: String, speed_scale: float = 1.0) -> void:
	_qte_session_id += 1
	_title_label.text = "QTE: " + skill_name
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.4))
	_cursor_pos = 0.0
	_cursor_dir = 1.0
	_speed = 1.45 * speed_scale
	_elapsed = 0.0
	_pulse_time = 0.0
	_cursor_trail.clear()
	_crit_shockwaves.clear()
	_crit_notes.clear()
	_crit_sparks.clear()
	_crit_flash_alpha = 0.0
	_resolved = false
	_active = true
	visible = true
	if _strike_btn != null:
		_strike_btn.grab_focus()
	_sync_perfect_glow()
	_bar_area.queue_redraw()
	if _vfx_overlay != null:
		_vfx_overlay.queue_redraw()

func cancel_qte() -> void:
	_qte_session_id += 1
	_active = false
	_resolved = true
	visible = false
	_cursor_trail.clear()
	_crit_shockwaves.clear()
	_crit_notes.clear()
	_crit_sparks.clear()
	_crit_flash_alpha = 0.0

func _process(delta: float) -> void:
	if not visible:
		return
	_pulse_time += delta

	if _active and not _resolved:
		_elapsed += delta
		_cursor_pos += _cursor_dir * _speed * delta
		if _cursor_pos >= 1.0:
			_cursor_pos = 1.0
			_cursor_dir = -1.0
		elif _cursor_pos <= 0.0:
			_cursor_pos = 0.0
			_cursor_dir = 1.0

		for i: int in range(_cursor_trail.size() - 1, -1, -1):
			var sample: Dictionary = _cursor_trail[i]
			var age: float = float(sample.get("age", 0.0)) + delta
			if age >= TRAIL_LIFETIME:
				_cursor_trail.remove_at(i)
			else:
				sample["age"] = age
		_cursor_trail.append({"pos": _cursor_pos, "age": 0.0})
		while _cursor_trail.size() > MAX_TRAIL_SAMPLES:
			_cursor_trail.pop_front()

		_sync_perfect_glow()
		_bar_area.queue_redraw()

		if _elapsed >= 3.2:
			trigger_strike()
	else:
		for i: int in range(_cursor_trail.size() - 1, -1, -1):
			var sample: Dictionary = _cursor_trail[i]
			var age: float = float(sample.get("age", 0.0)) + delta
			if age >= TRAIL_LIFETIME:
				_cursor_trail.remove_at(i)
			else:
				sample["age"] = age

		for i: int in range(_crit_shockwaves.size() - 1, -1, -1):
			var sw: Dictionary = _crit_shockwaves[i]
			var age_sw: float = float(sw.get("age", 0.0)) + delta
			sw["age"] = age_sw
			var delay_sw: float = float(sw.get("delay", 0.0))
			var dur_sw: float = maxf(0.01, float(sw.get("duration", 0.28)))
			if age_sw >= delay_sw + dur_sw:
				_crit_shockwaves.remove_at(i)
			elif age_sw >= delay_sw:
				var t_sw: float = clampf((age_sw - delay_sw) / dur_sw, 0.0, 1.0)
				var ease_sw: float = 1.0 - pow(1.0 - t_sw, 2.0)
				sw["radius"] = lerpf(float(sw.get("start_r", 4.0)), float(sw.get("end_r", 48.0)), ease_sw)

		for i: int in range(_crit_notes.size() - 1, -1, -1):
			var nt: Dictionary = _crit_notes[i]
			var life_n: float = float(nt.get("life", 0.0)) + delta
			var max_n: float = maxf(0.01, float(nt.get("max_life", CRIT_BURST_DURATION)))
			if life_n >= max_n:
				_crit_notes.remove_at(i)
				continue
			nt["life"] = life_n
			var vel_n: Vector2 = nt.get("vel", Vector2.ZERO) as Vector2
			vel_n.y += 105.0 * delta
			nt["vel"] = vel_n
			nt["pos"] = (nt.get("pos", Vector2.ZERO) as Vector2) + vel_n * delta
			nt["rot"] = float(nt.get("rot", 0.0)) + float(nt.get("rot_spd", 0.0)) * delta

		for i: int in range(_crit_sparks.size() - 1, -1, -1):
			var sp: Dictionary = _crit_sparks[i]
			var life_s: float = float(sp.get("life", 0.0)) + delta
			var max_s: float = maxf(0.01, float(sp.get("max_life", 0.24)))
			if life_s >= max_s:
				_crit_sparks.remove_at(i)
				continue
			sp["life"] = life_s
			var vel_s: Vector2 = sp.get("vel", Vector2.ZERO) as Vector2
			vel_s *= clampf(1.0 - delta * 2.5, 0.2, 1.0)
			sp["vel"] = vel_s
			sp["pos"] = (sp.get("pos", Vector2.ZERO) as Vector2) + vel_s * delta

		_crit_flash_alpha = maxf(0.0, _crit_flash_alpha - delta * 4.5)
		_sync_perfect_glow()
		_bar_area.queue_redraw()
		if _vfx_overlay != null:
			_vfx_overlay.queue_redraw()


func _sync_perfect_glow() -> void:
	if _perfect_glow_sprite == null or not is_instance_valid(_perfect_glow_sprite) or _bar_area == null:
		return
	var w: float = _bar_area.size.x
	var h: float = _bar_area.size.y
	if w <= 10.0:
		w = 240.0
	if h <= 4.0:
		h = 24.0
	var track_w: float = w - 16.0
	var px: float = 8.0 + track_w * ((PERFECT_MIN + PERFECT_MAX) * 0.5)
	var pw: float = track_w * (PERFECT_MAX - PERFECT_MIN)
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 8.5)
	var in_perfect: bool = _cursor_pos >= PERFECT_MIN and _cursor_pos <= PERFECT_MAX
	var alpha: float = clampf(0.24 + 0.26 * pulse + (0.12 if in_perfect else 0.0), 0.18, 0.58)
	_perfect_glow_sprite.position = Vector2(px, h * 0.5)
	_perfect_glow_sprite.scale = Vector2(maxf(0.4, pw / 36.0) * (0.95 + 0.12 * pulse), 0.72 + 0.22 * pulse)
	_perfect_glow_sprite.modulate = Color(0.25, 0.98, 1.0, alpha)

func _input(event: InputEvent) -> void:
	if not _active or _resolved:
		return
	if event.is_action_pressed(&"pause"):
		return
	if event is InputEventJoypadButton:
		var joy_pause_btn: int = (event as InputEventJoypadButton).button_index
		if joy_pause_btn in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]:
			return

	var is_strike: bool = false
	if event.is_action_pressed(&"qte_strike") or event.is_action_pressed(&"ui_accept"):
		is_strike = true
	elif event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and (k.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_Z]):
			is_strike = true
	elif event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed and jb.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_RIGHT_SHOULDER]:
			is_strike = true
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			if _hits_external_button(st.position):
				return
			is_strike = true
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _hits_external_button(mb.position):
				return
			is_strike = true

	if is_strike:
		get_viewport().set_input_as_handled()
		trigger_strike()

func _hits_external_button(screen_pos: Vector2) -> bool:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	return _node_tree_has_hit_button(parent_node, screen_pos)

func _node_tree_has_hit_button(root_node: Node, screen_pos: Vector2) -> bool:
	if root_node == self:
		return false
	if root_node is BaseButton:
		var btn: BaseButton = root_node as BaseButton
		if btn.is_visible_in_tree() and not btn.disabled and btn.get_global_rect().has_point(screen_pos):
			return true
	for child: Node in root_node.get_children():
		if _node_tree_has_hit_button(child, screen_pos):
			return true
	return false






func trigger_strike() -> void:
	if not _active or _resolved:
		return
	_resolved = true
	_active = false
	var session_id: int = _qte_session_id

	var mult: float = 0.8
	var label_str: String = "СЛАБО (x0.8)"
	var bonus_sync: int = 0

	if _cursor_pos >= PERFECT_MIN and _cursor_pos <= PERFECT_MAX:
		mult = 1.5
		label_str = "КРИТ-СИНХРО! (x1.5)"
		bonus_sync = 12
		_title_label.add_theme_color_override("font_color", Color(0.35, 1.0, 1.0))
		_spawn_crit_sync_vfx()
		AudioManager.play_sfx("qte_perfect")
	elif _cursor_pos >= GOOD_MIN and _cursor_pos <= GOOD_MAX:
		mult = 1.15
		label_str = "ТОЧНО! (x1.15)"
		bonus_sync = 5
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
		AudioManager.play_sfx("qte_good")
	else:
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.42))
		AudioManager.play_sfx("qte_miss")

	_title_label.text = label_str
	_bar_area.queue_redraw()
	if _vfx_overlay != null:
		_vfx_overlay.queue_redraw()

	await get_tree().create_timer(0.32, false).timeout
	if not is_inside_tree() or session_id != _qte_session_id:
		return
	visible = false
	qte_completed.emit(mult, label_str, bonus_sync)


func _spawn_crit_sync_vfx() -> void:
	var w: float = _bar_area.size.x if (_bar_area != null and _bar_area.size.x > 10.0) else 240.0
	var h: float = _bar_area.size.y if (_bar_area != null and _bar_area.size.y > 4.0) else 24.0
	var track_w: float = w - 16.0
	var cx: float = 8.0 + track_w * _cursor_pos
	var cy: float = h * 0.5
	var origin: Vector2 = Vector2(20.0 + cx, 42.0)
	if _bar_area != null and _vfx_overlay != null and _bar_area.size.x > 10.0:
		origin = (_bar_area.global_position - _vfx_overlay.global_position) + Vector2(cx, cy)

	_last_burst_origin = origin
	_crit_flash_alpha = 1.0
	_crit_shockwaves.clear()
	_crit_notes.clear()
	_crit_sparks.clear()

	_crit_shockwaves.append({
		"pos": origin,
		"radius": 4.0,
		"start_r": 4.0,
		"end_r": 54.0,
		"age": 0.0,
		"delay": 0.0,
		"duration": 0.30,
		"color": Color(0.35, 1.0, 1.0, 0.95),
		"width": 3.0
	})
	_crit_shockwaves.append({
		"pos": origin,
		"radius": 3.0,
		"start_r": 3.0,
		"end_r": 40.0,
		"age": 0.0,
		"delay": 0.04,
		"duration": 0.26,
		"color": Color(1.0, 0.90, 0.32, 0.92),
		"width": 2.2
	})

	var note_colors: Array[Color] = [
		Color(0.35, 0.98, 1.0, 1.0),
		Color(1.0, 0.88, 0.30, 1.0),
		Color(0.45, 1.0, 0.62, 1.0),
		Color(1.0, 0.42, 0.52, 1.0)
	]
	var note_count: int = 8
	for i: int in range(note_count):
		var ang: float = float(i) * (TAU / float(note_count)) + _rng.randf_range(-0.22, 0.22)
		var spd: float = _rng.randf_range(75.0, 135.0)
		var vel: Vector2 = Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, -24.0)
		var tex: Texture2D = CombatVFX.get_note_texture(i % 2)
		_crit_notes.append({
			"pos": origin,
			"vel": vel,
			"rot": _rng.randf_range(-0.3, 0.3),
			"rot_spd": _rng.randf_range(-2.6, 2.6),
			"scale": _rng.randf_range(0.85, 1.15),
			"life": 0.0,
			"max_life": CRIT_BURST_DURATION,
			"color": note_colors[i % note_colors.size()],
			"tex": tex
		})

	for s_i: int in range(10):
		var s_ang: float = float(s_i) * (TAU / 10.0) + _rng.randf_range(-0.2, 0.2)
		var s_spd: float = _rng.randf_range(55.0, 145.0)
		_crit_sparks.append({
			"pos": origin,
			"vel": Vector2(cos(s_ang), sin(s_ang)) * s_spd,
			"life": 0.0,
			"max_life": _rng.randf_range(0.16, 0.28),
			"color": Color(1.0, 0.96, 0.55, 1.0) if (s_i % 2 == 0) else Color(0.35, 1.0, 1.0, 1.0),
			"size": 2.0
		})


func _on_bar_draw() -> void:
	var w: float = _bar_area.size.x
	var h: float = _bar_area.size.y
	if w <= 10.0:
		w = 240.0
		h = 24.0
	var track_w: float = w - 16.0
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 8.5)

	# Фон полосы + делители шкалы
	_bar_area.draw_rect(Rect2(8, 4, track_w, h - 8), Color(0.11, 0.14, 0.20, 1.0), true)
	for tick_i: int in range(1, 10):
		var tx: float = 8.0 + track_w * (float(tick_i) * 0.1)
		_bar_area.draw_line(Vector2(tx, 6.0), Vector2(tx, h - 6.0), Color(0.45, 0.60, 0.78, 0.14), 1.0)

	# Зона GOOD
	var good_x: float = 8.0 + track_w * GOOD_MIN
	var good_w: float = track_w * (GOOD_MAX - GOOD_MIN)
	_bar_area.draw_rect(Rect2(good_x, 4, good_w, h - 8), Color(0.85, 0.65, 0.15, 0.85), true)
	_bar_area.draw_line(Vector2(good_x, 4.0), Vector2(good_x, h - 4.0), Color(1.0, 0.82, 0.30, 0.9), 1.0)
	_bar_area.draw_line(Vector2(good_x + good_w, 4.0), Vector2(good_x + good_w, h - 4.0), Color(1.0, 0.82, 0.30, 0.9), 1.0)

	# Зона PERFECT (Крит) с пульсирующим свечением и чёткими границами
	var perf_x: float = 8.0 + track_w * PERFECT_MIN
	var perf_w: float = track_w * (PERFECT_MAX - PERFECT_MIN)
	var halo_alpha: float = 0.14 + 0.14 * pulse
	_bar_area.draw_rect(Rect2(perf_x - 2.0, 2.0, perf_w + 4.0, h - 4.0), Color(0.25, 0.98, 1.0, halo_alpha), true)
	var perf_fill: Color = Color(0.18, 0.90, 0.94, 1.0).lerp(Color(0.55, 1.0, 1.0, 1.0), pulse * 0.55)
	_bar_area.draw_rect(Rect2(perf_x, 4, perf_w, h - 8), perf_fill, true)
	_bar_area.draw_rect(Rect2(perf_x + 1.0, h * 0.5 - 2.0, maxf(2.0, perf_w - 2.0), 4.0), Color(0.85, 1.0, 1.0, 0.25 + 0.25 * pulse), true)
	var perf_border_col: Color = Color(0.78, 1.0, 1.0, 0.98)
	_bar_area.draw_line(Vector2(perf_x, 2.0), Vector2(perf_x, h - 2.0), perf_border_col, 1.0)
	_bar_area.draw_line(Vector2(perf_x + perf_w, 2.0), Vector2(perf_x + perf_w, h - 2.0), perf_border_col, 1.0)

	# Рамка шкалы
	_bar_area.draw_rect(Rect2(8, 4, track_w, h - 8), Color(0.75, 0.8, 0.9, 1.0), false, 1.0)

	# Шлейф за бегунком
	var trail_col: Color = Color(0.42, 0.92, 1.0, 1.0)
	if _cursor_pos >= PERFECT_MIN and _cursor_pos <= PERFECT_MAX:
		trail_col = Color(0.55, 1.0, 1.0, 1.0)
	elif _cursor_pos >= GOOD_MIN and _cursor_pos <= GOOD_MAX:
		trail_col = Color(1.0, 0.86, 0.32, 1.0)

	var t_count: int = _cursor_trail.size()
	if t_count >= 2:
		for idx: int in range(t_count - 1):
			var s0: Dictionary = _cursor_trail[idx]
			var s1: Dictionary = _cursor_trail[idx + 1]
			var x0: float = 8.0 + track_w * float(s0.get("pos", _cursor_pos))
			var x1: float = 8.0 + track_w * float(s1.get("pos", _cursor_pos))
			var life_frac: float = 1.0 - clampf(float(s0.get("age", 0.0)) / TRAIL_LIFETIME, 0.0, 1.0)
			var seg_alpha: float = life_frac * 0.45
			var seg_w: float = lerpf(1.5, 4.5, life_frac)
			_bar_area.draw_line(Vector2(x0, h * 0.5), Vector2(x1, h * 0.5), Color(trail_col.r, trail_col.g, trail_col.b, seg_alpha), seg_w)

	for s_idx: int in range(t_count):
		var smp: Dictionary = _cursor_trail[s_idx]
		var life_f: float = 1.0 - clampf(float(smp.get("age", 0.0)) / TRAIL_LIFETIME, 0.0, 1.0)
		if life_f <= 0.02:
			continue
		var sx: float = 8.0 + track_w * float(smp.get("pos", _cursor_pos))
		var gh_h: float = (h - 6.0) * (0.45 + 0.55 * life_f)
		var gh_y: float = (h - gh_h) * 0.5
		_bar_area.draw_rect(Rect2(sx - 1.0, gh_y, 2.0, gh_h), Color(trail_col.r, trail_col.g, trail_col.b, life_f * 0.42), true)

	# Бегунок
	var cx: float = 8.0 + track_w * _cursor_pos
	_bar_area.draw_rect(Rect2(cx - 3.0, 0.0, 6.0, h), Color(0.05, 0.08, 0.14, 0.85), true)
	_bar_area.draw_rect(Rect2(cx - 2.0, 1.0, 4.0, h - 2.0), Color(1.0, 1.0, 1.0, 1.0), true)


func _on_vfx_overlay_draw() -> void:
	if _vfx_overlay == null:
		return

	if _crit_flash_alpha > 0.0:
		var glow_tex: Texture2D = ShaderLibrary.get_glow_texture(ShaderLibrary.GLOW_ORB_TEX_PATH)
		if glow_tex != null:
			var g_size: Vector2 = glow_tex.get_size() * (0.75 + 0.45 * (1.0 - _crit_flash_alpha))
			_vfx_overlay.draw_texture_rect(
				glow_tex,
				Rect2(_last_burst_origin - g_size * 0.5, g_size),
				false,
				Color(0.55, 1.0, 1.0, _crit_flash_alpha * 0.65)
			)
		var star_len: float = 10.0 * _crit_flash_alpha
		var star_col: Color = Color(1.0, 0.98, 0.72, _crit_flash_alpha)
		_vfx_overlay.draw_line(_last_burst_origin - Vector2(star_len, 0.0), _last_burst_origin + Vector2(star_len, 0.0), star_col, 2.0)
		_vfx_overlay.draw_line(_last_burst_origin - Vector2(0.0, star_len), _last_burst_origin + Vector2(0.0, star_len), star_col, 2.0)

	for sw: Dictionary in _crit_shockwaves:
		var age_sw: float = float(sw.get("age", 0.0))
		var delay_sw: float = float(sw.get("delay", 0.0))
		if age_sw < delay_sw:
			continue
		var dur_sw: float = maxf(0.01, float(sw.get("duration", 0.28)))
		var t_sw: float = clampf((age_sw - delay_sw) / dur_sw, 0.0, 1.0)
		var sw_col: Color = sw.get("color", Color.CYAN) as Color
		sw_col.a *= (1.0 - t_sw)
		var r_sw: float = float(sw.get("radius", 6.0))
		var w_sw: float = maxf(1.0, float(sw.get("width", 2.5)) * (1.0 - t_sw * 0.55))
		_vfx_overlay.draw_arc(sw.get("pos", Vector2.ZERO) as Vector2, r_sw, 0.0, TAU, 28, sw_col, w_sw)

	for sp: Dictionary in _crit_sparks:
		var life_f: float = 1.0 - clampf(float(sp.get("life", 0.0)) / maxf(0.01, float(sp.get("max_life", 0.2))), 0.0, 1.0)
		var sp_col: Color = sp.get("color", Color.WHITE) as Color
		sp_col.a *= life_f
		var sp_pos: Vector2 = sp.get("pos", Vector2.ZERO) as Vector2
		var sp_sz: float = float(sp.get("size", 2.0))
		_vfx_overlay.draw_rect(Rect2(sp_pos - Vector2(sp_sz * 0.5, sp_sz * 0.5), Vector2(sp_sz, sp_sz)), sp_col, true)

	if not _crit_notes.is_empty():
		for nt: Dictionary in _crit_notes:
			var n_tex: Texture2D = nt.get("tex", null) as Texture2D
			if n_tex == null:
				continue
			var life_f: float = 1.0 - clampf(float(nt.get("life", 0.0)) / maxf(0.01, float(nt.get("max_life", CRIT_BURST_DURATION))), 0.0, 1.0)
			var n_col: Color = nt.get("color", Color.WHITE) as Color
			n_col.a *= life_f
			var n_pos: Vector2 = nt.get("pos", Vector2.ZERO) as Vector2
			var n_rot: float = float(nt.get("rot", 0.0))
			var n_sc: float = float(nt.get("scale", 1.0))
			_vfx_overlay.draw_set_transform(n_pos, n_rot, Vector2.ONE * n_sc)
			_vfx_overlay.draw_texture(n_tex, -n_tex.get_size() * 0.5, n_col)
		_vfx_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

