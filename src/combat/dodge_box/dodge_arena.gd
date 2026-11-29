class_name DodgeArena
extends Control

## DodgeArena: Мини-игра уворота в боксе в стиле Undertale (ADR-001 Section 2.4 & 2.5)
## Аватар имеет 3 независимых сегментных коллайдера:
##   Верхний -> Arms (Руки)
##   Центральный -> Body (Корпус)
##   Нижний -> Legs (Ноги)
## Поддерживает телеграфирование траекторий (Telegraphing) и модульные волны снарядов (Issue #10).

signal part_hit(slot: PartData.PartSlot, raw_damage: int)
signal dodge_finished(total_hits: int)
signal wave_started(wave_index: int, wave_count: int, pattern_id: StringName)

const BOX_W: float = 176.0
const BOX_H: float = 112.0
const BASE_AVATAR_SPEED: float = 96.0
const SAW_SPIN_SPEED: float = 14.0
const TRAIL_SAMPLE_INTERVAL: float = 0.022
const TRAIL_FADE_DURATION: float = 0.16
const MAX_FADING_TRAILS: int = 24
const GRAZE_MARGIN: float = 10.5
const GRAZE_COOLDOWN: float = 0.45
const BORDER_FLASH_DURATION: float = 0.28
const MAX_FX_SPARKS: int = 48
const MAX_FX_RINGS: int = 10
const SEGMENT_DAMAGED_THRESHOLD: float = 0.5

var _active: bool = false
var _time_left: float = 0.0
var _total_duration: float = 3.5
var _spawn_timer: float = 0.0
var _pattern_id: StringName = &"saw_sweep"
var _pattern_sequence: Array[StringName] = []
var _current_wave_index: int = 0
var _wave_duration: float = 3.5
var _wave_time_left: float = 3.5

var _defender_title: String = ""
var _base_damage: int = 12
var _speed_multiplier: float = 1.0
var _invuln_timer: float = 0.0
var _total_hits: int = 0
var _bg_anim_time: float = 0.0
var _border_flash_timer: float = 0.0
var _graze_flash_timer: float = 0.0
var _graze_count: int = 0

var _box_origin: Vector2 = Vector2.ZERO
var _avatar_root: Node2D = null
var _segment_sprites: Dictionary = {}
var _core_glow_sprite: Sprite2D = null
var _bullets_root: Node2D = null
var _fx_overlay: Node2D = null
var _status_label: Label = null
var _legend_label: Label = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Управление геймпадом и сенсорным экраном (Issue #45)
var _virtual_stick_active: bool = false
var _virtual_stick_touch_id: int = -1
var _virtual_stick_origin: Vector2 = Vector2.ZERO
var _virtual_stick_current: Vector2 = Vector2.ZERO
var _virtual_dir: Vector2 = Vector2.ZERO
var _dpad_dir: Vector2 = Vector2.ZERO
var _touch_drag_active: bool = false
var _touch_drag_id: int = -1
var _touch_drag_last_pos: Vector2 = Vector2.ZERO
var _pending_drag_delta: Vector2 = Vector2.ZERO
var _touch_controls_container: Control = null
var _touch_btn_left: Button = null
var _touch_btn_up: Button = null
var _touch_btn_down: Button = null
var _touch_btn_right: Button = null
var _is_mobile_or_touch: bool = false

# Набор активных снарядов: Array[Dictionary]
var _bullets: Array[Dictionary] = []

# Остаточные шлейфы (Fading Trails) и локальные VFX бокса
var _fading_trails: Array[Dictionary] = []
var _fx_sparks: Array[Dictionary] = []
var _fx_rings: Array[Dictionary] = []

# Состояния 3 сегментов аватара (ARMS / BODY / LEGS): 1.0 = целый, <= 0.5 = повреждён, <= 0.0 = сломан
var _segment_hp_ratios: Dictionary = {
	PartData.PartSlot.ARMS: 1.0,
	PartData.PartSlot.BODY: 1.0,
	PartData.PartSlot.LEGS: 1.0
}
var _segment_spark_timers: Dictionary = {
	PartData.PartSlot.ARMS: 0.0,
	PartData.PartSlot.BODY: 0.0,
	PartData.PartSlot.LEGS: 0.0
}

# Предупреждающие маркеры (Telegraphing): Array[Dictionary]
var _telegraphs: Array[Dictionary] = []

var _tex_top: Texture2D = null
var _tex_mid: Texture2D = null
var _tex_bot: Texture2D = null
var _tex_saw: Texture2D = null
var _tex_laser: Texture2D = null
var _tex_acid: Texture2D = null
var _tex_press: Texture2D = null
var _tex_hammer: Texture2D = null
var _tex_shard: Texture2D = null
var _tex_orb: Texture2D = null
var _tex_satellite_bomb: Texture2D = null
var _tex_pulse: Texture2D = null

func _ready() -> void:
	_rng.randomize()
	custom_minimum_size = Vector2(220, 172)
	size = Vector2(220, 172)
	visible = false

	_tex_top = load("res://assets/sprites/ui/dodge_top.png") as Texture2D
	_tex_mid = load("res://assets/sprites/ui/dodge_mid.png") as Texture2D
	_tex_bot = load("res://assets/sprites/ui/dodge_bot.png") as Texture2D
	_tex_saw = load("res://assets/sprites/ui/bullet_saw.png") as Texture2D
	_tex_laser = load("res://assets/sprites/ui/bullet_laser.png") as Texture2D
	_tex_acid = load("res://assets/sprites/ui/bullet_acid.png") as Texture2D
	_tex_press = load("res://assets/sprites/ui/bullet_press.png") as Texture2D
	_tex_hammer = load("res://assets/sprites/ui/bullet_hammer.png") as Texture2D
	_tex_shard = load("res://assets/sprites/ui/bullet_shard.png") as Texture2D
	_tex_orb = load("res://assets/sprites/ui/bullet_orb.png") as Texture2D
	_tex_satellite_bomb = load("res://assets/sprites/ui/bullet_satellite_bomb.png") as Texture2D
	_tex_pulse = load("res://assets/sprites/ui/bullet_pulse.png") as Texture2D

	_box_origin = Vector2((size.x - BOX_W) * 0.5, 20.0)

	_status_label = Label.new()
	_status_label.position = Vector2(0, 2)
	_status_label.size = Vector2(size.x, 18)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 10)
	_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	add_child(_status_label)

	_legend_label = Label.new()
	_legend_label.position = Vector2(0, _box_origin.y + BOX_H + 3.0)
	_legend_label.size = Vector2(size.x, 18)
	_legend_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legend_label.add_theme_font_size_override("font_size", 10)
	_legend_label.text = "[WASD/Стик/Тач] Верх:РУКИ | Центр:КОРПУС | Низ:НОГИ"
	_legend_label.add_theme_color_override("font_color", Color(0.78, 0.88, 0.98))
	add_child(_legend_label)

	_bullets_root = Node2D.new()
	add_child(_bullets_root)

	_build_segmented_avatar()

	_fx_overlay = Node2D.new()
	_fx_overlay.name = "DodgeFXOverlay"
	_fx_overlay.z_index = 4
	_fx_overlay.process_mode = Node.PROCESS_MODE_PAUSABLE
	_fx_overlay.draw.connect(_on_fx_overlay_draw)
	add_child(_fx_overlay)

	_detect_touch_mode()
	_build_touch_dpad()
	if SaveManager.settings != null and not SaveManager.settings.changed.is_connected(_detect_touch_mode):
		SaveManager.settings.changed.connect(_detect_touch_mode)

func _exit_tree() -> void:
	if SaveManager.settings != null and SaveManager.settings.changed.is_connected(_detect_touch_mode):
		SaveManager.settings.changed.disconnect(_detect_touch_mode)

func _build_segmented_avatar() -> void:
	_avatar_root = Node2D.new()
	add_child(_avatar_root)

	# 1. Верхний коллайдер -> ARMS (Руки)
	var top_area: Area2D = _create_segment_area(Vector2(0, -7), Vector2(16, 6), _tex_top, PartData.PartSlot.ARMS)
	_avatar_root.add_child(top_area)

	# 2. Центральный коллайдер -> BODY (Корпус)
	var mid_area: Area2D = _create_segment_area(Vector2(0, 0), Vector2(18, 8), _tex_mid, PartData.PartSlot.BODY)
	_avatar_root.add_child(mid_area)

	# 3. Нижний коллайдер -> LEGS (Ноги)
	var bot_area: Area2D = _create_segment_area(Vector2(0, 7), Vector2(14, 6), _tex_bot, PartData.PartSlot.LEGS)
	_avatar_root.add_child(bot_area)

func _create_segment_area(offset: Vector2, box_size: Vector2, tex: Texture2D, slot: PartData.PartSlot) -> Area2D:
	var area: Area2D = Area2D.new()
	area.position = offset
	area.collision_layer = 2
	area.collision_mask = 4

	var spr: Sprite2D = Sprite2D.new()
	spr.texture = tex
	area.add_child(spr)
	_segment_sprites[slot] = spr

	if slot == PartData.PartSlot.BODY:
		var core_glow: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
			ShaderLibrary.GLOW_SMALL_TEX_PATH,
			Color(0.32, 0.92, 1.0, 0.45),
			Vector2.ZERO,
			Vector2(0.95, 0.8),
			"CoreAdditiveGlow"
		)
		area.add_child(core_glow)
		_core_glow_sprite = core_glow

	var col: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = box_size
	col.shape = rect
	area.add_child(col)

	area.area_entered.connect(func(bullet_area: Area2D) -> void:
		_on_segment_hit(slot, bullet_area)
	)
	return area

func _build_touch_dpad() -> void:
	_touch_controls_container = HBoxContainer.new()
	_touch_controls_container.position = Vector2(0, _box_origin.y + BOX_H + 16.0)
	_touch_controls_container.size = Vector2(size.x, 20.0)
	_touch_controls_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_touch_controls_container.add_theme_constant_override("separation", 6)
	add_child(_touch_controls_container)

	_touch_btn_left = _create_dpad_button("◀", Vector2(-1.0, 0.0))
	_touch_btn_up = _create_dpad_button("▲", Vector2(0.0, -1.0))
	_touch_btn_down = _create_dpad_button("▼", Vector2(0.0, 1.0))
	_touch_btn_right = _create_dpad_button("▶", Vector2(1.0, 0.0))

	_touch_controls_container.add_child(_touch_btn_left)
	_touch_controls_container.add_child(_touch_btn_up)
	_touch_controls_container.add_child(_touch_btn_down)
	_touch_controls_container.add_child(_touch_btn_right)

	_update_touch_controls_visibility()

func _create_dpad_button(btn_text: String, move_dir: Vector2) -> Button:
	var btn: Button = Button.new()
	btn.text = btn_text
	btn.custom_minimum_size = Vector2(44, 18)
	btn.add_theme_font_size_override("font_size", 10)
	btn.focus_mode = Control.FOCUS_NONE

	var normal_sb: StyleBoxFlat = StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.08, 0.12, 0.22, 0.85)
	normal_sb.border_color = Color(0.35, 0.85, 1.0, 0.85)
	normal_sb.set_border_width_all(1)
	normal_sb.set_corner_radius_all(3)
	normal_sb.set_content_margin_all(2)
	btn.add_theme_stylebox_override("normal", normal_sb)

	var pressed_sb: StyleBoxFlat = StyleBoxFlat.new()
	pressed_sb.bg_color = Color(0.25, 0.55, 0.85, 0.95)
	pressed_sb.border_color = Color(1.0, 0.9, 0.35, 1.0)
	pressed_sb.set_border_width_all(1)
	pressed_sb.set_corner_radius_all(3)
	pressed_sb.set_content_margin_all(2)
	btn.add_theme_stylebox_override("pressed", pressed_sb)

	btn.button_down.connect(func() -> void:
		_dpad_dir += move_dir
	)
	btn.button_up.connect(func() -> void:
		_dpad_dir -= move_dir
		if _dpad_dir.length_squared() < 0.01:
			_dpad_dir = Vector2.ZERO
	)
	return btn

func _detect_touch_mode() -> void:
	if DisplayServer.is_touchscreen_available():
		_is_mobile_or_touch = true
	elif OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		_is_mobile_or_touch = true
	elif SaveManager.settings != null and SaveManager.settings.touch_controls_enabled:
		_is_mobile_or_touch = true
	_update_touch_controls_visibility()

func _update_touch_controls_visibility() -> void:
	if _touch_controls_container != null:
		var enabled_in_settings: bool = true
		if SaveManager.settings != null:
			enabled_in_settings = SaveManager.settings.touch_controls_enabled
		_touch_controls_container.visible = _is_mobile_or_touch and enabled_in_settings

func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return

	# 1. Screen touch (Mobile / Tablet)
	if event is InputEventScreenTouch:
		_is_mobile_or_touch = true
		_update_touch_controls_visibility()
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			var local_pos: Vector2 = (st.position - global_position)
			var box_rect: Rect2 = Rect2(_box_origin, Vector2(BOX_W, BOX_H))
			if box_rect.has_point(local_pos):
				_touch_drag_active = true
				_touch_drag_id = st.index
				_touch_drag_last_pos = st.position
			else:
				_virtual_stick_active = true
				_virtual_stick_touch_id = st.index
				_virtual_stick_origin = local_pos
				_virtual_stick_current = local_pos
				_virtual_dir = Vector2.ZERO
				queue_redraw()
		else:
			if st.index == _touch_drag_id:
				_touch_drag_active = false
				_touch_drag_id = -1
			if st.index == _virtual_stick_touch_id:
				_virtual_stick_active = false
				_virtual_stick_touch_id = -1
				_virtual_dir = Vector2.ZERO
				queue_redraw()

	# 2. Screen drag
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if _touch_drag_active and sd.index == _touch_drag_id:
			var delta_drag: Vector2 = sd.position - _touch_drag_last_pos
			_touch_drag_last_pos = sd.position
			_pending_drag_delta += delta_drag
		elif _virtual_stick_active and sd.index == _virtual_stick_touch_id:
			_virtual_stick_current = (sd.position - global_position)
			var diff: Vector2 = _virtual_stick_current - _virtual_stick_origin
			var dist: float = diff.length()
			if dist > 3.0:
				_virtual_dir = diff.normalized() * clampf((dist - 3.0) / 24.0, 0.0, 1.0)
			else:
				_virtual_dir = Vector2.ZERO
			if dist > 32.0:
				_virtual_stick_origin = _virtual_stick_current - diff.normalized() * 32.0
			queue_redraw()

	# 3. Mouse input emulation (for web / desktop testing)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var local_pos: Vector2 = (mb.position - global_position)
			var box_rect: Rect2 = Rect2(_box_origin, Vector2(BOX_W, BOX_H))
			if mb.pressed:
				if box_rect.has_point(local_pos):
					_touch_drag_active = true
					_touch_drag_id = -99
					_touch_drag_last_pos = mb.position
				else:
					_virtual_stick_active = true
					_virtual_stick_touch_id = -99
					_virtual_stick_origin = local_pos
					_virtual_stick_current = local_pos
					_virtual_dir = Vector2.ZERO
					queue_redraw()
			else:
				_touch_drag_active = false
				_touch_drag_id = -1
				_virtual_stick_active = false
				_virtual_stick_touch_id = -1
				_virtual_dir = Vector2.ZERO
				queue_redraw()

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _touch_drag_active and _touch_drag_id == -99:
			var delta_drag: Vector2 = mm.position - _touch_drag_last_pos
			_touch_drag_last_pos = mm.position
			_pending_drag_delta += delta_drag
		elif _virtual_stick_active and _virtual_stick_touch_id == -99:
			_virtual_stick_current = (mm.position - global_position)
			var diff: Vector2 = _virtual_stick_current - _virtual_stick_origin
			var dist: float = diff.length()
			if dist > 3.0:
				_virtual_dir = diff.normalized() * clampf((dist - 3.0) / 24.0, 0.0, 1.0)
			else:
				_virtual_dir = Vector2.ZERO
			if dist > 32.0:
				_virtual_stick_origin = _virtual_stick_current - diff.normalized() * 32.0
			queue_redraw()

func _clamp_avatar_position() -> void:
	_avatar_root.position.x = clampf(
		_avatar_root.position.x,
		_box_origin.x + 11.0,
		_box_origin.x + BOX_W - 11.0
	)
	_avatar_root.position.y = clampf(
		_avatar_root.position.y,
		_box_origin.y + 12.0,
		_box_origin.y + BOX_H - 12.0
	)


## Запуск фазы уворота. Поддерживает StringName, String, или Array волн (Issue #10)
func start_dodge(
	defender_name: String,
	pattern_data: Variant,
	base_damage: int,
	speed_mult: float,
	duration: float = 3.5,
	part_hp_ratios: Dictionary = {}
) -> void:
	_clear_bullets()
	_base_damage = base_damage
	_speed_multiplier = speed_mult
	_total_duration = maxf(0.5, duration)
	_time_left = _total_duration
	_invuln_timer = 0.0
	_total_hits = 0
	_bg_anim_time = 0.0
	_border_flash_timer = 0.0
	_graze_flash_timer = 0.0
	_graze_count = 0
	_segment_hp_ratios = {
		PartData.PartSlot.ARMS: 1.0,
		PartData.PartSlot.BODY: 1.0,
		PartData.PartSlot.LEGS: 1.0
	}
	_segment_spark_timers = {
		PartData.PartSlot.ARMS: 0.0,
		PartData.PartSlot.BODY: 0.0,
		PartData.PartSlot.LEGS: 0.0
	}
	_virtual_stick_active = false
	_virtual_stick_touch_id = -1
	_virtual_dir = Vector2.ZERO
	_dpad_dir = Vector2.ZERO
	_touch_drag_active = false
	_touch_drag_id = -1
	_pending_drag_delta = Vector2.ZERO
	_detect_touch_mode()

	_parse_pattern_sequence(pattern_data)
	_current_wave_index = 0
	_pattern_id = _pattern_sequence[0]
	_wave_duration = _total_duration / float(maxi(1, _pattern_sequence.size()))
	_wave_time_left = _wave_duration
	_spawn_timer = 0.08

	_avatar_root.position = _box_origin + Vector2(BOX_W * 0.5, BOX_H * 0.5)
	_avatar_root.modulate = Color(1, 1, 1, 1)
	if not part_hp_ratios.is_empty():
		set_segment_states(part_hp_ratios)
	else:
		_update_segment_visuals(0.0)

	var leg_warn: String = ""
	if _speed_multiplier < 0.99:
		var pct_lost: int = int(round((1.0 - _speed_multiplier) * 100.0))
		leg_warn = " [-" + str(pct_lost) + "% СКОР]"
	_defender_title = "ЗАЩИТА: " + defender_name + leg_warn
	_update_status_text()
	_active = true
	visible = true
	queue_redraw()
	if _fx_overlay != null:
		_fx_overlay.queue_redraw()


func set_segment_states(hp_ratios: Dictionary) -> void:
	for slot: PartData.PartSlot in [PartData.PartSlot.ARMS, PartData.PartSlot.BODY, PartData.PartSlot.LEGS]:
		if hp_ratios.has(slot):
			_segment_hp_ratios[slot] = clampf(float(hp_ratios[slot]), 0.0, 1.0)
		elif hp_ratios.has(int(slot)):
			_segment_hp_ratios[slot] = clampf(float(hp_ratios[int(slot)]), 0.0, 1.0)
	_update_segment_visuals(0.0)


func get_segment_state(slot: PartData.PartSlot) -> StringName:
	var ratio: float = float(_segment_hp_ratios.get(slot, 1.0))
	if ratio <= 0.0:
		return &"broken"
	if ratio <= SEGMENT_DAMAGED_THRESHOLD:
		return &"damaged"
	return &"intact"


func _get_slot_offset(slot: PartData.PartSlot) -> Vector2:
	match slot:
		PartData.PartSlot.ARMS:
			return Vector2(0.0, -7.0)
		PartData.PartSlot.LEGS:
			return Vector2(0.0, 7.0)
	return Vector2.ZERO


func _update_segment_visuals(delta: float) -> void:
	for slot: PartData.PartSlot in [PartData.PartSlot.ARMS, PartData.PartSlot.BODY, PartData.PartSlot.LEGS]:
		var seg_spr: Sprite2D = _segment_sprites.get(slot, null) as Sprite2D
		if seg_spr == null or not is_instance_valid(seg_spr):
			continue
		var state: StringName = get_segment_state(slot)
		var slot_offset: Vector2 = _get_slot_offset(slot)
		match state:
			&"intact":
				seg_spr.modulate = Color(1.0, 1.0, 1.0, 1.0)
				if slot == PartData.PartSlot.BODY and _core_glow_sprite != null and is_instance_valid(_core_glow_sprite):
					_core_glow_sprite.modulate = Color(0.32, 0.92, 1.0, 0.45)
			&"damaged":
				var blink: float = sin(_bg_anim_time * 10.5 + float(int(slot)) * 2.1) * 0.5 + 0.5
				seg_spr.modulate = Color(1.0, 0.78, 0.36, 1.0).lerp(Color(1.0, 0.36, 0.22, 0.72), blink)
				if delta > 0.0:
					var t_rem: float = float(_segment_spark_timers.get(slot, 0.0)) - delta
					if t_rem <= 0.0:
						t_rem = _rng.randf_range(0.22, 0.36)
						if _avatar_root != null:
							for _k: int in range(2):
								_spawn_fx_spark(
									_avatar_root.position + slot_offset + Vector2(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-2.0, 2.0)),
									Vector2(_rng.randf_range(-32.0, 32.0), _rng.randf_range(-36.0, -8.0)),
									Color(1.0, 0.78, 0.26, 0.95),
									_rng.randf_range(0.14, 0.24),
									1.5,
									45.0
								)
					_segment_spark_timers[slot] = t_rem
				if slot == PartData.PartSlot.BODY and _core_glow_sprite != null and is_instance_valid(_core_glow_sprite):
					_core_glow_sprite.modulate = Color(0.32, 0.92, 1.0, 0.42).lerp(Color(1.0, 0.65, 0.22, 0.55), blink)
			&"broken":
				var short_on: bool = (int(_bg_anim_time * 14.0 + float(int(slot)) * 3.0) % 3) == 0
				seg_spr.modulate = Color(1.0, 0.32, 0.25, 0.92) if short_on else Color(0.42, 0.20, 0.24, 0.50)
				if delta > 0.0:
					var t_rem_b: float = float(_segment_spark_timers.get(slot, 0.0)) - delta
					if t_rem_b <= 0.0:
						t_rem_b = _rng.randf_range(0.11, 0.20)
						if _avatar_root != null:
							for k_b: int in range(3):
								var sp_col: Color = Color(0.45, 0.96, 1.0, 1.0) if (k_b % 2 == 0) else Color(1.0, 0.42, 0.20, 1.0)
								_spawn_fx_spark(
									_avatar_root.position + slot_offset + Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-2.0, 2.0)),
									Vector2(_rng.randf_range(-48.0, 48.0), _rng.randf_range(-46.0, 10.0)),
									sp_col,
									_rng.randf_range(0.16, 0.28),
									2.0,
									55.0
								)
					_segment_spark_timers[slot] = t_rem_b
				if slot == PartData.PartSlot.BODY and _core_glow_sprite != null and is_instance_valid(_core_glow_sprite):
					_core_glow_sprite.modulate = Color(1.0, 0.25, 0.20, 0.48 if short_on else 0.16)

func _parse_pattern_sequence(pattern_data: Variant) -> void:
	_pattern_sequence.clear()
	if pattern_data is Array:
		for item: Variant in pattern_data:
			var s_item: String = str(item).strip_edges()
			if not s_item.is_empty():
				_pattern_sequence.append(StringName(s_item))
	elif pattern_data is StringName or pattern_data is String:
		var s: String = str(pattern_data).strip_edges()
		if s.contains(",") or s.contains(";"):
			var sep: String = ";" if s.contains(";") else ","
			var parts: PackedStringArray = s.split(sep)
			for p_part: String in parts:
				var clean: String = p_part.strip_edges()
				if not clean.is_empty():
					_pattern_sequence.append(StringName(clean))
		elif s == "boss_press":
			_pattern_sequence = [&"boss_press_hammers", &"press_crush"]
		elif s == "boss_atamansha":
			_pattern_sequence = [&"boss_atamansha_crane", &"boss_atamansha_rotating"]
		elif s == "boss_satellite":
			_pattern_sequence = [&"boss_satellite_orbital", &"boss_satellite_homing", &"boss_satellite_interference"]
		else:
			_pattern_sequence = [StringName(s)]

	if _pattern_sequence.is_empty():
		_pattern_sequence = [&"saw_sweep"]

func force_finish() -> void:
	if not _active:
		return
	_active = false
	_border_flash_timer = 0.0
	_graze_flash_timer = 0.0
	_virtual_stick_active = false
	_virtual_stick_touch_id = -1
	_virtual_dir = Vector2.ZERO
	_dpad_dir = Vector2.ZERO
	_touch_drag_active = false
	_touch_drag_id = -1
	_pending_drag_delta = Vector2.ZERO
	_clear_bullets()
	if _fx_overlay != null:
		_fx_overlay.queue_redraw()
	visible = false
	dodge_finished.emit(_total_hits)

func cancel_dodge() -> void:
	_active = false
	_border_flash_timer = 0.0
	_graze_flash_timer = 0.0
	_virtual_stick_active = false
	_virtual_stick_touch_id = -1
	_virtual_dir = Vector2.ZERO
	_dpad_dir = Vector2.ZERO
	_touch_drag_active = false
	_touch_drag_id = -1
	_pending_drag_delta = Vector2.ZERO
	_clear_bullets()
	if _fx_overlay != null:
		_fx_overlay.queue_redraw()
	visible = false

func _update_status_text() -> void:
	var wave_info: String = ""
	if _pattern_sequence.size() > 1:
		wave_info = " [ВОЛНА " + str(_current_wave_index + 1) + "/" + str(_pattern_sequence.size()) + "]"
	_status_label.text = _defender_title + wave_info + " (" + String.num(maxf(0.0, _time_left), 1) + "с)"

func _process(delta: float) -> void:
	if not _active:
		return

	# Таймер общего завершения фазы уворота
	_time_left -= delta
	if _time_left <= 0.0:
		force_finish()
		return

	# Прогрессия модульных волн (Multi-Wave Sequencer)
	if _pattern_sequence.size() > 1:
		_wave_time_left -= delta
		if _wave_time_left <= 0.0 and _current_wave_index + 1 < _pattern_sequence.size():
			_current_wave_index += 1
			_pattern_id = _pattern_sequence[_current_wave_index]
			_wave_time_left = _wave_duration
			_spawn_timer = 0.05
			wave_started.emit(_current_wave_index, _pattern_sequence.size(), _pattern_id)
			AudioManager.play_sfx("ui_click")

	_bg_anim_time += delta
	_border_flash_timer = maxf(0.0, _border_flash_timer - delta)
	_graze_flash_timer = maxf(0.0, _graze_flash_timer - delta)
	_tick_fx_pools(delta)
	_update_segment_visuals(delta)

	_update_status_text()
	queue_redraw()
	if _fx_overlay != null:
		_fx_overlay.queue_redraw()

	if _invuln_timer > 0.0:
		_invuln_timer -= delta
		_avatar_root.modulate.a = 0.45 if int(_invuln_timer * 20.0) % 2 == 0 else 1.0
	else:
		_avatar_root.modulate.a = 1.0

	# Управление аватаром (Gamepad Stick/D-Pad, WASD, Стрелки, Тач) без двойного суммирования стика
	var action_dir: Vector2 = Vector2.ZERO
	if InputMap.has_action(&"dodge_left") and InputMap.has_action(&"dodge_right") and InputMap.has_action(&"dodge_up") and InputMap.has_action(&"dodge_down"):
		action_dir = Input.get_vector(&"dodge_left", &"dodge_right", &"dodge_up", &"dodge_down")
	else:
		action_dir = Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")

	# 2. Keyboard keys fallback
	var key_dir: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		key_dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		key_dir.x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		key_dir.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		key_dir.y += 1.0
	if key_dir.length_squared() > 1.0:
		key_dir = key_dir.normalized()

	# 3. Direct joypad axis & button fallback (только если сильнее action_dir, без удвоения чувствительности)
	var joy_dir: Vector2 = Vector2.ZERO
	for joy_id: int in Input.get_connected_joypads():
		var pad_vec: Vector2 = Vector2.ZERO
		var jx: float = Input.get_joy_axis(joy_id, JOY_AXIS_LEFT_X)
		var jy: float = Input.get_joy_axis(joy_id, JOY_AXIS_LEFT_Y)
		if absf(jx) > 0.18:
			pad_vec.x += ((absf(jx) - 0.18) / 0.82) * signf(jx)
		if absf(jy) > 0.18:
			pad_vec.y += ((absf(jy) - 0.18) / 0.82) * signf(jy)
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_LEFT):
			pad_vec.x -= 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_RIGHT):
			pad_vec.x += 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_UP):
			pad_vec.y -= 1.0
		if Input.is_joy_button_pressed(joy_id, JOY_BUTTON_DPAD_DOWN):
			pad_vec.y += 1.0
		if pad_vec.length_squared() > 1.0:
			pad_vec = pad_vec.normalized()
		if pad_vec.length_squared() > joy_dir.length_squared():
			joy_dir = pad_vec

	var hw_dir: Vector2 = action_dir
	if key_dir.length_squared() > hw_dir.length_squared():
		hw_dir = key_dir
	if joy_dir.length_squared() > hw_dir.length_squared():
		hw_dir = joy_dir

	var dir: Vector2 = hw_dir

	# 4. Touch D-Pad buttons
	if _dpad_dir.length_squared() > 0.0:
		dir += _dpad_dir

	# 5. Virtual floating joystick
	if _virtual_dir.length_squared() > 0.0:
		dir += _virtual_dir

	if dir.length_squared() > 1.0:
		dir = dir.normalized()

	if dir.length_squared() > 0.0:
		var move_spd: float = BASE_AVATAR_SPEED * _speed_multiplier
		_avatar_root.position += dir * move_spd * delta

	# 6. Direct / relative touch drag
	if _pending_drag_delta.length_squared() > 0.0:
		_avatar_root.position += _pending_drag_delta * _speed_multiplier
		_pending_drag_delta = Vector2.ZERO

	# Ограничение внутри бокса
	_clamp_avatar_position()
	# Обработка активных маркеров телеграфа (Telegraphing)
	for i: int in range(_telegraphs.size() - 1, -1, -1):
		var tg: Dictionary = _telegraphs[i]
		var t_rem: float = float(tg.get("time_left", 0.0)) - delta
		tg["time_left"] = t_rem
		if t_rem <= 0.0:
			_telegraphs.remove_at(i)
			var cb: Variant = tg.get("on_trigger", null)
			if cb is Callable and cb.is_valid():
				cb.call()

	# Спавн снарядов по паттерну
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_pattern_wave()

	# Движение снарядов с поддержкой продвинутых паттернов (линейный, молот, осколки, наведение, орбита, волны)
	for i: int in range(_bullets.size() - 1, -1, -1):
		var b_entry: Dictionary = _bullets[i]
		var raw_node: Variant = b_entry.get("node", null)
		if raw_node == null or not is_instance_valid(raw_node):
			_bullets.remove_at(i)
			continue
		var b_node: Area2D = raw_node as Area2D
		if b_node == null or b_node.is_queued_for_deletion():
			_bullets.remove_at(i)
			continue

		var b_type: StringName = b_entry.get("type", &"linear")
		var b_vel: Vector2 = b_entry.get("vel", Vector2.ZERO)

		match b_type:
			&"hammer":
				# Молот Трёхголового Пресса: если ещё взведён, слегка вибрирует у потолка
				if bool(b_entry.get("primed", false)):
					var base_hx: float = float(b_entry.get("hx", b_node.position.x))
					b_node.position.x = base_hx + _rng.randf_range(-1.2, 1.2)
				else:
					b_node.position += b_vel * delta
					var floor_y: float = float(b_entry.get("floor_y", _box_origin.y + BOX_H - 8.0))
					if b_node.position.y >= floor_y:
						# Удар о пол: порождает осколки по нижней зоне (Legs)
						_create_bullet(Vector2(b_node.position.x, floor_y - 2.0), Vector2(-130.0, 0.0), _tex_shard, Vector2(10, 6), &"shard")
						_create_bullet(Vector2(b_node.position.x, floor_y - 2.0), Vector2(130.0, 0.0), _tex_shard, Vector2(10, 6), &"shard")
						AudioManager.play_sfx("hit")
						_archive_bullet_trail(b_entry)
						b_node.queue_free()
						_bullets.remove_at(i)
						continue

			&"shard":
				# Осколки от удара молота: летят по полу, вращаясь
				b_node.position += b_vel * delta
				b_node.rotation += (12.0 if b_vel.x > 0.0 else -12.0) * delta

			&"homing":
				# Самонаводящиеся радио-сферы Спящего Спутника
				var spd: float = float(b_entry.get("homing_speed", 62.0))
				var turn_rate: float = float(b_entry.get("turn_rate", 2.2))
				var desired_dir: Vector2 = (_avatar_root.position - b_node.position).normalized()
				var cur_dir: Vector2 = b_vel.normalized()
				if cur_dir.length_squared() < 0.01:
					cur_dir = desired_dir
				var new_dir: Vector2 = cur_dir.slerp(desired_dir, clampf(turn_rate * delta, 0.0, 1.0)).normalized()
				b_vel = new_dir * spd
				b_entry["vel"] = b_vel
				b_node.position += b_vel * delta
				b_node.rotation += 3.5 * delta

			&"orbit":
				# Вращающиеся лазерные лучи Атаманши
				var pivot: Vector2 = b_entry.get("pivot", _box_origin + Vector2(BOX_W * 0.5, BOX_H * 0.5))
				var ang: float = float(b_entry.get("angle", 0.0)) + float(b_entry.get("ang_spd", 2.2)) * delta
				var rad: float = float(b_entry.get("radius", 14.0)) + float(b_entry.get("expand_spd", 35.0)) * delta
				b_entry["angle"] = ang
				b_entry["radius"] = rad
				b_node.position = pivot + Vector2(cos(ang), sin(ang)) * rad
				b_node.rotation = ang + PI * 0.5

			&"wave":
				# Фазовые помехи (синусоидальные волны радиочастот)
				var w_time: float = float(b_entry.get("w_time", 0.0)) + delta
				b_entry["w_time"] = w_time
				var base_x: float = float(b_entry.get("base_x", b_node.position.x)) + b_vel.x * delta
				b_entry["base_x"] = base_x
				var base_y: float = float(b_entry.get("base_y", b_node.position.y))
				var freq: float = float(b_entry.get("freq", 7.0))
				var amp: float = float(b_entry.get("amp", 16.0))
				b_node.position = Vector2(base_x, base_y + sin(w_time * freq) * amp)

			_:
				# Обычные линейные пули и вращающиеся пилы
				if bool(b_entry.get("primed", false)):
					# Ожидание триггера телеграфа
					pass
				else:
					b_node.position += b_vel * delta
					var spin_spd: float = float(b_entry.get("spin_speed", 0.0))
					if spin_spd != 0.0:
						b_node.rotation += spin_spd * delta

		# Обновление шлейфа за снарядами (лазеры, орбы, орбитальные бомбы)
		var t_style: StringName = b_entry.get("trail_style", &"") as StringName
		if t_style != &"" and not bool(b_entry.get("primed", false)):
			var raw_trail: Variant = b_entry.get("trail", null)
			var trail_arr: Array[Vector2] = (raw_trail as Array[Vector2]) if (raw_trail is Array) else ([] as Array[Vector2])
			var t_timer: float = float(b_entry.get("trail_timer", 0.0)) - delta
			var need_sample: bool = trail_arr.is_empty() or (t_timer <= 0.0)
			if not need_sample and trail_arr.size() > 0:
				if b_node.position.distance_squared_to(trail_arr[trail_arr.size() - 1]) >= 4.0:
					need_sample = true
			if need_sample:
				if trail_arr.is_empty() or b_node.position.distance_squared_to(trail_arr[trail_arr.size() - 1]) >= 0.25:
					trail_arr.append(b_node.position)
					var t_max: int = int(b_entry.get("trail_max", 6))
					while trail_arr.size() > t_max:
						trail_arr.pop_front()
				t_timer = TRAIL_SAMPLE_INTERVAL
			b_entry["trail_timer"] = t_timer
			b_entry["trail"] = trail_arr

		var p: Vector2 = b_node.position
		if (
			p.x < _box_origin.x - 30.0
			or p.x > _box_origin.x + BOX_W + 30.0
			or p.y < _box_origin.y - 30.0
			or p.y > _box_origin.y + BOX_H + 30.0
		):
			_archive_bullet_trail(b_entry)
			b_node.queue_free()
			_bullets.remove_at(i)
			continue

		# Проверка близкого уворота (Graze) для искр
		var g_cd: float = maxf(0.0, float(b_entry.get("graze_cd", 0.0)) - delta)
		b_entry["graze_cd"] = g_cd
		if _invuln_timer <= 0.0 and g_cd <= 0.0 and not bool(b_entry.get("primed", false)):
			var box_check_rect: Rect2 = Rect2(_box_origin, Vector2(BOX_W, BOX_H)).grow(4.0)
			if box_check_rect.has_point(p) and _avatar_root != null:
				var av_pos: Vector2 = _avatar_root.position
				var hb: Vector2 = b_entry.get("hitbox", Vector2(10.0, 10.0)) as Vector2
				var dx: float = maxf(0.0, absf(p.x - av_pos.x) - (9.0 + hb.x * 0.5))
				var dy: float = maxf(0.0, absf(p.y - av_pos.y) - (10.0 + hb.y * 0.5))
				var gap_sq: float = dx * dx + dy * dy
				if gap_sq > 0.25 and gap_sq <= GRAZE_MARGIN * GRAZE_MARGIN:
					_trigger_graze(b_entry, p)

## Создание предупреждающих маркеров (Telegraphing)
func add_telegraph_rect(rect: Rect2, duration: float, on_trigger: Callable, color: Color = Color(1.0, 0.22, 0.22)) -> Dictionary:
	var tg: Dictionary = {
		"type": &"rect",
		"rect": rect,
		"time_left": duration,
		"duration": duration,
		"color": color,
		"on_trigger": on_trigger
	}
	_telegraphs.append(tg)
	queue_redraw()
	return tg

func add_telegraph_line(p1: Vector2, p2: Vector2, duration: float, on_trigger: Callable, width: float = 2.0, color: Color = Color(1.0, 0.22, 0.22)) -> Dictionary:
	var tg: Dictionary = {
		"type": &"line",
		"p1": p1,
		"p2": p2,
		"width": width,
		"time_left": duration,
		"duration": duration,
		"color": color,
		"on_trigger": on_trigger
	}
	_telegraphs.append(tg)
	queue_redraw()
	return tg

func add_telegraph_circle(center: Vector2, radius: float, duration: float, on_trigger: Callable, color: Color = Color(1.0, 0.22, 0.22)) -> Dictionary:
	var tg: Dictionary = {
		"type": &"circle",
		"center": center,
		"radius": radius,
		"time_left": duration,
		"duration": duration,
		"color": color,
		"on_trigger": on_trigger
	}
	_telegraphs.append(tg)
	queue_redraw()
	return tg

func _spawn_pattern_wave() -> void:
	if String(_pattern_id).contains("+"):
		var sub_patterns: PackedStringArray = String(_pattern_id).split("+")
		for sub: String in sub_patterns:
			var sp_id: StringName = StringName(sub.strip_edges())
			_spawn_single_pattern(sp_id)
	else:
		_spawn_single_pattern(_pattern_id)

func _spawn_single_pattern(pattern_name: StringName) -> void:
	match pattern_name:
		&"acid_rain":
			_spawn_timer = 0.34
			var bx: float = _box_origin.x + _rng.randf_range(12.0, BOX_W - 12.0)
			var by: float = _box_origin.y - 6.0
			_create_bullet(Vector2(bx, by), Vector2(_rng.randf_range(-15.0, 15.0), 82.0), _tex_acid, Vector2(8, 8))

		&"press_crush":
			_spawn_timer = 0.48
			if _rng.randf() < 0.6:
				# Сверху (бьет по Верхнему коллайдеру -> Arms)
				var px: float = _box_origin.x + _rng.randf_range(16.0, BOX_W - 16.0)
				_create_bullet(Vector2(px, _box_origin.y - 8.0), Vector2(0, 92.0), _tex_press, Vector2(20, 10))
			else:
				# Сбоку по низу (бьет по Нижнему коллайдеру -> Legs)
				var py: float = _box_origin.y + BOX_H - _rng.randf_range(12.0, 32.0)
				_create_bullet(Vector2(_box_origin.x + BOX_W + 8.0, py), Vector2(-105.0, 0.0), _tex_saw, Vector2(10, 10))

		&"laser_grid":
			_spawn_timer = 0.40
			var from_left: bool = _rng.randf() < 0.5
			var start_x: float = (_box_origin.x - 8.0) if from_left else (_box_origin.x + BOX_W + 8.0)
			var start_y: float = _box_origin.y + _rng.randf_range(10.0, BOX_H - 10.0)
			var start_pos: Vector2 = Vector2(start_x, start_y)
			var aim_dir: Vector2 = (_avatar_root.position - start_pos).normalized()
			_create_bullet(start_pos, aim_dir * 108.0, _tex_laser, Vector2(12, 5))

		# === Уникальные паттерны боссов и элиток (Issue #10) ===

		&"boss_press_hammers", &"boss_press":
			# Трёхголовый пресс: вертикальные молоты с предупреждающими линиями телеграфа + осколки по зоне Legs
			_spawn_timer = 0.52
			var hx: float = _box_origin.x + _rng.randf_range(20.0, BOX_W - 20.0)
			var col_rect: Rect2 = Rect2(hx - 12.0, _box_origin.y, 24.0, BOX_H)
			var floor_y: float = _box_origin.y + BOX_H - 8.0

			var hammer_node: Area2D = _create_bullet(
				Vector2(hx, _box_origin.y - 10.0),
				Vector2.ZERO,
				_tex_hammer,
				Vector2(20.0, 16.0),
				&"hammer",
				{"floor_y": floor_y, "primed": true, "slam_vel": Vector2(0.0, 240.0), "hx": hx}
			)

			add_telegraph_rect(col_rect, 0.42, func() -> void:
				if is_instance_valid(hammer_node):
					for b_entry: Dictionary in _bullets:
						if b_entry.get("node") == hammer_node:
							b_entry["primed"] = false
							b_entry["vel"] = b_entry.get("slam_vel", Vector2(0.0, 240.0))
							break
			)

		&"boss_atamansha_crane":
			# Атаманша (Кран-Шагатель): сканирующий лазерный прицел турели крана
			_spawn_timer = 0.55
			var turret_pos: Vector2 = _box_origin + Vector2(BOX_W * 0.5, 0.0)
			var target_pos: Vector2 = _avatar_root.position
			var aim_dir: Vector2 = (target_pos - turret_pos).normalized()
			var end_pos: Vector2 = turret_pos + aim_dir * 250.0

			# Ведущий снаряд сразу создаётся для мгновенного наличия пули
			var b_lead: Area2D = _create_bullet(
				turret_pos,
				aim_dir * 45.0,
				_tex_laser,
				Vector2(14.0, 5.0),
				&"linear"
			)

			add_telegraph_line(turret_pos, end_pos, 0.40, func() -> void:
				# Залп из 2 концентрированных лучей по маркеру
				_create_bullet(turret_pos, aim_dir * 185.0, _tex_laser, Vector2(16.0, 5.0), &"linear")
				_create_bullet(turret_pos - aim_dir * 14.0, aim_dir * 185.0, _tex_laser, Vector2(16.0, 5.0), &"linear")
			)

		&"boss_atamansha_rotating":
			# Атаманша: вращающиеся расширяющиеся лазерные лучи
			_spawn_timer = 0.70
			var pivot: Vector2 = _box_origin + Vector2(BOX_W * 0.5, BOX_H * 0.5)
			var base_ang: float = _rng.randf_range(0.0, TAU)
			for k: int in 3:
				var ang: float = base_ang + k * (TAU / 3.0)
				_create_bullet(
					pivot,
					Vector2.ZERO,
					_tex_laser,
					Vector2(14.0, 5.0),
					&"orbit",
					{"pivot": pivot, "angle": ang, "radius": 14.0, "ang_spd": 2.2, "expand_spd": 35.0}
				)

		&"boss_atamansha":
			# Композитный паттерн Атаманши: чередование турели и вращающихся лучей
			if _rng.randf() < 0.55:
				_spawn_single_pattern(&"boss_atamansha_crane")
			else:
				_spawn_single_pattern(&"boss_atamansha_rotating")

		&"boss_satellite_orbital":
			# Спящий Спутник: орбитальная бомбардировка с прицельным ретикулом
			_spawn_timer = 0.50
			var bx: float = clampf(_avatar_root.position.x + _rng.randf_range(-14.0, 14.0), _box_origin.x + 16.0, _box_origin.x + BOX_W - 16.0)
			var reticle_center: Vector2 = Vector2(bx, _avatar_root.position.y)

			var bomb_node: Area2D = _create_bullet(
				Vector2(bx, _box_origin.y - 12.0),
				Vector2.ZERO,
				_tex_satellite_bomb,
				Vector2(12.0, 18.0),
				&"linear",
				{"primed": true, "strike_vel": Vector2(0.0, 260.0)}
			)

			add_telegraph_circle(reticle_center, 15.0, 0.44, func() -> void:
				if is_instance_valid(bomb_node):
					for b_entry: Dictionary in _bullets:
						if b_entry.get("node") == bomb_node:
							b_entry["primed"] = false
							b_entry["vel"] = b_entry.get("strike_vel", Vector2(0.0, 260.0))
							var bomb_trail: Array[Vector2] = [bomb_node.position]
							b_entry["trail"] = bomb_trail
							break
			)

		&"boss_satellite_homing":
			# Спящий Спутник: самонаводящиеся радио-сферы
			_spawn_timer = 0.75
			var from_left: bool = _rng.randf() < 0.5
			var sx: float = (_box_origin.x - 6.0) if from_left else (_box_origin.x + BOX_W + 6.0)
			var sy: float = _box_origin.y + _rng.randf_range(16.0, BOX_H - 16.0)
			var init_vel: Vector2 = Vector2(55.0 if from_left else -55.0, 0.0)
			_create_bullet(
				Vector2(sx, sy),
				init_vel,
				_tex_orb,
				Vector2(12.0, 12.0),
				&"homing",
				{"homing_speed": 62.0, "turn_rate": 2.2}
			)

		&"boss_satellite_interference":
			# Спящий Спутник: фазовые радиочастотные помехи (синусоидальные волны)
			_spawn_timer = 0.45
			var from_left: bool = _rng.randf() < 0.5
			var sx: float = (_box_origin.x - 8.0) if from_left else (_box_origin.x + BOX_W + 8.0)
			var sy: float = _box_origin.y + _rng.randf_range(20.0, BOX_H - 20.0)
			var vx: float = 85.0 if from_left else -85.0
			_create_bullet(
				Vector2(sx, sy),
				Vector2(vx, 0.0),
				_tex_pulse,
				Vector2(16.0, 8.0),
				&"wave",
				{"base_x": sx, "base_y": sy, "freq": 7.0, "amp": 16.0, "w_time": 0.0}
			)

		&"boss_satellite":
			# Композитный паттерн Спутника: орбитальные бомбы, сферы и фазовые волны
			var roll: float = _rng.randf()
			if roll < 0.45:
				_spawn_single_pattern(&"boss_satellite_orbital")
			elif roll < 0.75:
				_spawn_single_pattern(&"boss_satellite_homing")
			else:
				_spawn_single_pattern(&"boss_satellite_interference")

		_:
			# saw_sweep: пилы справа/слева преимущественно по низу и центру
			_spawn_timer = 0.38
			var side_left: bool = _rng.randf() < 0.45
			var sx: float = (_box_origin.x - 8.0) if side_left else (_box_origin.x + BOX_W + 8.0)
			var sy: float = _box_origin.y + _rng.randf_range(14.0, BOX_H - 10.0)
			var vx: float = 96.0 if side_left else -96.0
			_create_bullet(Vector2(sx, sy), Vector2(vx, _rng.randf_range(-18.0, 18.0)), _tex_saw, Vector2(10, 10))

func _create_bullet(
	pos: Vector2,
	vel: Vector2,
	tex: Texture2D,
	hitbox: Vector2,
	b_type: StringName = &"linear",
	custom_props: Dictionary = {}
) -> Area2D:
	var b: Area2D = Area2D.new()
	b.position = pos
	b.collision_layer = 4
	b.collision_mask = 2

	var spr: Sprite2D = Sprite2D.new()
	spr.texture = tex
	if b_type == &"wave" or tex == _tex_pulse:
		spr.material = ShaderLibrary.create_glitch_material(0.62)
	b.add_child(spr)

	var glow_tex_path: String = ShaderLibrary.GLOW_SMALL_TEX_PATH
	var glow_col: Color = Color(1.0, 0.45, 0.22, 0.55)
	var glow_scale: Vector2 = Vector2(1.25, 1.05)
	if tex == _tex_laser:
		glow_tex_path = ShaderLibrary.GLOW_BEAM_TEX_PATH
		glow_col = Color(1.0, 0.28, 0.45, 0.85)
		glow_scale = Vector2(0.7, 0.75)
	elif tex == _tex_pulse:
		glow_tex_path = ShaderLibrary.GLOW_BEAM_TEX_PATH
		glow_col = Color(0.32, 0.92, 1.0, 0.85)
		glow_scale = Vector2(0.65, 0.7)
	elif tex == _tex_orb:
		glow_tex_path = ShaderLibrary.GLOW_ORB_TEX_PATH
		glow_col = Color(0.75, 0.35, 1.0, 0.82)
		glow_scale = Vector2(0.8, 0.8)
	elif tex == _tex_satellite_bomb:
		glow_tex_path = ShaderLibrary.GLOW_ORB_TEX_PATH
		glow_col = Color(0.28, 0.92, 1.0, 0.85)
		glow_scale = Vector2(0.85, 1.1)
	elif tex == _tex_acid:
		glow_tex_path = ShaderLibrary.GLOW_SMALL_TEX_PATH
		glow_col = Color(0.55, 1.0, 0.25, 0.75)
		glow_scale = Vector2(0.95, 0.95)
	elif tex == _tex_shard:
		glow_tex_path = ShaderLibrary.GLOW_SMALL_TEX_PATH
		glow_col = Color(1.0, 0.72, 0.25, 0.7)
		glow_scale = Vector2(0.85, 0.85)

	var bullet_glow: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		glow_tex_path,
		glow_col,
		Vector2.ZERO,
		glow_scale,
		"BulletAdditiveGlow"
	)
	bullet_glow.z_index = 1
	b.add_child(bullet_glow)

	var col: CollisionShape2D = CollisionShape2D.new()
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = hitbox
	col.shape = shape
	b.add_child(col)

	_bullets_root.add_child(b)

	var spin_speed: float = 0.0
	var trail_style: StringName = &""
	var trail_max: int = 0
	var trail_color: Color = Color.WHITE
	if tex == _tex_saw:
		spin_speed = SAW_SPIN_SPEED if vel.x >= 0.0 else -SAW_SPIN_SPEED
	elif tex == _tex_laser:
		if b_type == &"linear" and vel.length_squared() > 0.01:
			b.rotation = vel.angle()
		trail_style = &"laser"
		trail_max = 6
		trail_color = Color(1.0, 0.28, 0.48, 0.68)
	elif tex == _tex_orb:
		trail_style = &"orb"
		trail_max = 8
		trail_color = Color(0.76, 0.36, 1.0, 0.64)
	elif tex == _tex_satellite_bomb:
		trail_style = &"bomb"
		trail_max = 7
		trail_color = Color(0.28, 0.92, 1.0, 0.70)

	var init_trail: Array[Vector2] = []
	if trail_max > 0 and not bool(custom_props.get("primed", false)):
		init_trail.append(pos)

	var entry: Dictionary = {
		"node": b,
		"vel": vel,
		"type": b_type,
		"hitbox": hitbox,
		"graze_cd": 0.0,
		"spin_speed": spin_speed,
		"trail_style": trail_style,
		"trail_max": trail_max,
		"trail_color": trail_color,
		"trail_timer": 0.0,
		"trail": init_trail
	}
	for k: Variant in custom_props.keys():
		entry[k] = custom_props[k]
	_bullets.append(entry)
	return b

func _on_segment_hit(slot: PartData.PartSlot, bullet_area: Area2D) -> void:
	if not _active:
		return
	if bullet_area != null and is_instance_valid(bullet_area):
		for i: int in range(_bullets.size() - 1, -1, -1):
			var raw_node: Variant = _bullets[i].get("node", null)
			if raw_node != null and is_instance_valid(raw_node) and raw_node == bullet_area:
				_archive_bullet_trail(_bullets[i])
				_bullets.remove_at(i)
		bullet_area.set_deferred("monitoring", false)
		bullet_area.set_deferred("monitorable", false)
		bullet_area.queue_free()
	if _invuln_timer > 0.0:
		return
	_invuln_timer = 0.32
	_total_hits += 1
	_border_flash_timer = BORDER_FLASH_DURATION
	if _avatar_root != null:
		var hit_pos: Vector2 = _avatar_root.position + _get_slot_offset(slot)
		for h_i: int in range(6):
			var h_vel: Vector2 = Vector2(_rng.randf_range(-68.0, 68.0), _rng.randf_range(-68.0, 68.0))
			var h_col: Color = Color(1.0, 0.25, 0.22, 1.0) if (h_i % 2 == 0) else Color(1.0, 0.72, 0.25, 1.0)
			_spawn_fx_spark(hit_pos, h_vel, h_col, _rng.randf_range(0.16, 0.26), 2.0, 35.0)
	_flash_segment_sprite(slot)
	AudioManager.play_sfx("hit")
	if _fx_overlay != null:
		_fx_overlay.queue_redraw()
	queue_redraw()
	part_hit.emit(slot, _base_damage)


func _flash_segment_sprite(slot: PartData.PartSlot) -> void:
	var seg_spr: Sprite2D = _segment_sprites.get(slot, null) as Sprite2D
	if seg_spr == null or not is_instance_valid(seg_spr):
		return
	if seg_spr.has_meta(&"_hit_tw"):
		var prev_tw: Variant = seg_spr.get_meta(&"_hit_tw")
		if prev_tw is Tween and (prev_tw as Tween).is_valid():
			(prev_tw as Tween).kill()

	var is_sat: bool = String(_pattern_id).begins_with("boss_satellite")
	var mat: ShaderMaterial = null
	var param_name: String = "shader_parameter/flash_amount"
	if is_sat:
		mat = ShaderLibrary.create_glitch_material(0.9)
		param_name = "shader_parameter/intensity"
	else:
		mat = ShaderLibrary.create_hit_flash_material(Color(1.0, 0.95, 0.55, 1.0), 1.0)

	seg_spr.material = mat
	var tw: Tween = create_tween()
	tw.tween_property(mat, param_name, 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	seg_spr.set_meta(&"_hit_tw", tw)
	tw.finished.connect(func() -> void:
		if is_instance_valid(seg_spr):
			seg_spr.material = null
			if seg_spr.has_meta(&"_hit_tw"):
				seg_spr.remove_meta(&"_hit_tw")
	)

func _clear_bullets() -> void:
	for b_entry: Dictionary in _bullets:
		var raw_node: Variant = b_entry.get("node", null)
		if raw_node != null and is_instance_valid(raw_node):
			var b_node: Area2D = raw_node as Area2D
			if b_node != null:
				b_node.queue_free()
	_bullets.clear()
	_telegraphs.clear()
	_fading_trails.clear()
	_fx_sparks.clear()
	_fx_rings.clear()


func _archive_bullet_trail(b_entry: Dictionary) -> void:
	var t_style: StringName = b_entry.get("trail_style", &"") as StringName
	if t_style == &"":
		return
	var raw_trail: Variant = b_entry.get("trail", null)
	if not (raw_trail is Array):
		return
	var trail_arr: Array[Vector2] = raw_trail as Array[Vector2]
	if trail_arr.size() < 2:
		return
	_fading_trails.append({
		"style": t_style,
		"color": b_entry.get("trail_color", Color.WHITE) as Color,
		"points": trail_arr.duplicate(),
		"life": TRAIL_FADE_DURATION,
		"max_life": TRAIL_FADE_DURATION
	})
	while _fading_trails.size() > MAX_FADING_TRAILS:
		_fading_trails.pop_front()


func _spawn_fx_spark(
	pos: Vector2,
	vel: Vector2,
	col: Color,
	life: float = 0.22,
	spark_size: float = 2.0,
	gravity_y: float = 40.0
) -> void:
	_fx_sparks.append({
		"pos": pos,
		"vel": vel,
		"color": col,
		"life": life,
		"max_life": maxf(0.01, life),
		"size": spark_size,
		"gravity": gravity_y
	})
	while _fx_sparks.size() > MAX_FX_SPARKS:
		_fx_sparks.pop_front()


func _spawn_fx_ring(
	pos: Vector2,
	start_r: float,
	end_r: float,
	life: float,
	col: Color,
	width: float = 1.5
) -> void:
	_fx_rings.append({
		"pos": pos,
		"start_r": start_r,
		"end_r": end_r,
		"life": life,
		"max_life": maxf(0.01, life),
		"color": col,
		"width": width
	})
	while _fx_rings.size() > MAX_FX_RINGS:
		_fx_rings.pop_front()


func _trigger_graze(b_entry: Dictionary, bullet_pos: Vector2) -> void:
	b_entry["graze_cd"] = GRAZE_COOLDOWN
	_graze_count += 1
	_graze_flash_timer = 0.11

	var av_pos: Vector2 = _avatar_root.position if _avatar_root != null else (_box_origin + Vector2(BOX_W * 0.5, BOX_H * 0.5))
	var to_bullet: Vector2 = bullet_pos - av_pos
	var dir_to_b: Vector2 = to_bullet.normalized() if to_bullet.length_squared() > 0.001 else Vector2.UP
	var tangent: Vector2 = Vector2(-dir_to_b.y, dir_to_b.x)
	var origin: Vector2 = av_pos + dir_to_b * minf(10.0, to_bullet.length() * 0.55)

	for k: int in range(6):
		var side: float = 1.0 if (k % 2 == 0) else -1.0
		var v: Vector2 = (tangent * side * _rng.randf_range(38.0, 76.0)) + (dir_to_b * _rng.randf_range(-20.0, 26.0))
		var col: Color = Color(0.45, 0.98, 1.0, 1.0) if (k % 2 == 0) else Color(1.0, 0.92, 0.38, 1.0)
		_spawn_fx_spark(origin, v, col, _rng.randf_range(0.18, 0.28), 2.0, 20.0)

	_spawn_fx_ring(origin, 2.5, 9.5, 0.16, Color(0.42, 0.98, 1.0, 0.85), 1.3)


func _tick_fx_pools(delta: float) -> void:
	for i: int in range(_fading_trails.size() - 1, -1, -1):
		var tr: Dictionary = _fading_trails[i]
		var rem: float = float(tr.get("life", 0.0)) - delta
		if rem <= 0.0:
			_fading_trails.remove_at(i)
		else:
			tr["life"] = rem

	for i: int in range(_fx_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _fx_sparks[i]
		var rem_sp: float = float(sp.get("life", 0.0)) - delta
		if rem_sp <= 0.0:
			_fx_sparks.remove_at(i)
			continue
		sp["life"] = rem_sp
		var vel_sp: Vector2 = sp.get("vel", Vector2.ZERO) as Vector2
		vel_sp.y += float(sp.get("gravity", 40.0)) * delta
		vel_sp *= clampf(1.0 - delta * 2.2, 0.2, 1.0)
		sp["vel"] = vel_sp
		sp["pos"] = (sp.get("pos", Vector2.ZERO) as Vector2) + vel_sp * delta

	for i: int in range(_fx_rings.size() - 1, -1, -1):
		var rg: Dictionary = _fx_rings[i]
		var rem_rg: float = float(rg.get("life", 0.0)) - delta
		if rem_rg <= 0.0:
			_fx_rings.remove_at(i)
		else:
			rg["life"] = rem_rg


func get_oscilloscope_points(box_rect: Rect2, phase_offset: float = 0.0, amp_scale: float = 1.0) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var seg_count: int = 32
	var min_x: float = box_rect.position.x + 2.0
	var max_x: float = box_rect.end.x - 2.0
	var min_y: float = box_rect.position.y + 4.0
	var max_y: float = box_rect.end.y - 4.0
	var center_y: float = box_rect.position.y + box_rect.size.y * 0.5
	var is_sat: bool = String(_pattern_id).begins_with("boss_satellite")
	var freq_mult: float = 1.45 if is_sat else 1.0
	var amp_base: float = (13.0 if is_sat else 10.5) * amp_scale

	for idx: int in range(seg_count + 1):
		var u: float = float(idx) / float(seg_count)
		var px: float = lerpf(min_x, max_x, u)
		var env: float = sin(u * PI)
		var w1: float = sin((u * 9.5 * freq_mult) - (_bg_anim_time * 4.2) + phase_offset)
		var w2: float = sin((u * 21.0 * freq_mult) + (_bg_anim_time * 7.6) + phase_offset * 1.4) * 0.42
		var py: float = clampf(center_y + (w1 + w2) * amp_base * (0.45 + 0.55 * env), min_y, max_y)
		pts.append(Vector2(px, py))
	return pts


func _draw_bullet_trail(
	points: Array[Vector2],
	style: StringName,
	base_color: Color,
	alpha_mult: float,
	box_rect: Rect2
) -> void:
	if points.size() < 2 or alpha_mult <= 0.01:
		return
	var clamp_rect: Rect2 = box_rect.grow(2.0)
	var count: int = points.size()
	match style:
		&"laser":
			for idx: int in range(count - 1):
				var p0: Vector2 = points[idx].clamp(clamp_rect.position, clamp_rect.end)
				var p1: Vector2 = points[idx + 1].clamp(clamp_rect.position, clamp_rect.end)
				if p0.distance_squared_to(p1) < 0.1:
					continue
				var frac: float = float(idx + 1) / float(count - 1)
				var a: float = base_color.a * alpha_mult * frac * 0.85
				var w: float = lerpf(1.0, 4.2, frac)
				draw_line(p0, p1, Color(base_color.r, base_color.g, base_color.b, a), w)
				draw_line(p0, p1, Color(1.0, 0.88, 0.92, a * 0.72), maxf(0.6, w * 0.38))
		&"orb":
			for idx: int in range(count):
				var pt: Vector2 = points[idx].clamp(clamp_rect.position, clamp_rect.end)
				var frac: float = float(idx + 1) / float(count)
				var rad: float = lerpf(1.4, 5.2, frac)
				var a: float = base_color.a * alpha_mult * frac * 0.65
				draw_circle(pt, rad, Color(base_color.r, base_color.g, base_color.b, a))
				if idx < count - 1:
					var nxt: Vector2 = points[idx + 1].clamp(clamp_rect.position, clamp_rect.end)
					if pt.distance_squared_to(nxt) >= 0.1:
						draw_line(pt, nxt, Color(base_color.r, base_color.g, base_color.b, a * 0.55), maxf(1.0, rad * 0.75))
		&"bomb":
			for idx: int in range(count - 1):
				var p0: Vector2 = points[idx].clamp(clamp_rect.position, clamp_rect.end)
				var p1: Vector2 = points[idx + 1].clamp(clamp_rect.position, clamp_rect.end)
				if p0.distance_squared_to(p1) < 0.1:
					continue
				var frac: float = float(idx + 1) / float(count - 1)
				var a: float = base_color.a * alpha_mult * frac * 0.85
				var w: float = lerpf(1.2, 5.5, frac)
				draw_line(p0, p1, Color(base_color.r, base_color.g, base_color.b, a), w)
				draw_line(p0, p1, Color(1.0, 0.95, 0.75, a * 0.68), maxf(0.8, w * 0.36))
		_:
			for idx: int in range(count - 1):
				var p0: Vector2 = points[idx].clamp(clamp_rect.position, clamp_rect.end)
				var p1: Vector2 = points[idx + 1].clamp(clamp_rect.position, clamp_rect.end)
				var frac: float = float(idx + 1) / float(count - 1)
				draw_line(p0, p1, Color(base_color.r, base_color.g, base_color.b, base_color.a * alpha_mult * frac), 1.5)


func _draw() -> void:
	# Тёмный фон подложки
	draw_rect(Rect2(0, 0, size.x, size.y), Color(0.04, 0.05, 0.08, 0.94), true)
	draw_rect(Rect2(0, 0, size.x, size.y), Color(0.4, 0.45, 0.55, 1.0), false, 1.0)

	# Бокс арены Undertale-style: осциллограмма и сетка радиочастоты
	var box_rect: Rect2 = Rect2(_box_origin, Vector2(BOX_W, BOX_H))
	draw_rect(box_rect, Color(0.015, 0.032, 0.052, 1.0), true)

	var grid_col: Color = Color(0.10, 0.36, 0.44, 0.14)
	var gx: float = _box_origin.x + 22.0
	while gx < _box_origin.x + BOX_W - 1.0:
		draw_line(Vector2(gx, _box_origin.y + 1.0), Vector2(gx, _box_origin.y + BOX_H - 1.0), grid_col, 1.0)
		gx += 22.0
	var gy: float = _box_origin.y + 16.0
	while gy < _box_origin.y + BOX_H - 1.0:
		draw_line(Vector2(_box_origin.x + 1.0, gy), Vector2(_box_origin.x + BOX_W - 1.0, gy), grid_col, 1.0)
		gy += 16.0

	var mid_x: float = _box_origin.x + BOX_W * 0.5
	var mid_y: float = _box_origin.y + BOX_H * 0.5
	var axis_col: Color = Color(0.16, 0.52, 0.62, 0.18)
	draw_line(Vector2(_box_origin.x + 1.0, mid_y), Vector2(_box_origin.x + BOX_W - 1.0, mid_y), axis_col, 1.0)
	draw_line(Vector2(mid_x, _box_origin.y + 1.0), Vector2(mid_x, _box_origin.y + BOX_H - 1.0), axis_col, 1.0)
	var tx: float = _box_origin.x + 11.0
	while tx < _box_origin.x + BOX_W - 1.0:
		draw_line(Vector2(tx, mid_y - 1.5), Vector2(tx, mid_y + 1.5), axis_col, 1.0)
		tx += 11.0

	var scan_offset: float = fmod(_bg_anim_time * 48.0, BOX_W)
	var scan_x: float = _box_origin.x + scan_offset
	var trail_band_w: float = minf(12.0, scan_offset)
	if trail_band_w > 1.0:
		draw_rect(Rect2(scan_x - trail_band_w, _box_origin.y + 1.0, trail_band_w, BOX_H - 2.0), Color(0.16, 0.72, 0.85, 0.035), true)
	draw_line(Vector2(scan_x, _box_origin.y + 1.0), Vector2(scan_x, _box_origin.y + BOX_H - 1.0), Color(0.28, 0.88, 0.98, 0.08), 1.5)

	var flash_tint: float = clampf(_border_flash_timer / BORDER_FLASH_DURATION, 0.0, 1.0)
	var osc_col: Color = Color(0.20, 0.88, 0.96, 1.0).lerp(Color(1.0, 0.42, 0.30, 1.0), flash_tint * 0.55)
	var pts_secondary: PackedVector2Array = get_oscilloscope_points(box_rect, 1.7, 0.55)
	if pts_secondary.size() >= 2:
		draw_polyline(pts_secondary, Color(osc_col.r, osc_col.g, osc_col.b, 0.10), 1.0)
	var pts_primary: PackedVector2Array = get_oscilloscope_points(box_rect, 0.0, 1.0)
	if pts_primary.size() >= 2:
		draw_polyline(pts_primary, Color(osc_col.r, osc_col.g, osc_col.b, 0.07), 3.0)
		draw_polyline(pts_primary, Color(osc_col.r, osc_col.g, osc_col.b, 0.21), 1.0)

	# Отрисовка активных маркеров предупреждения (Telegraphing)
	for tg: Dictionary in _telegraphs:
		var col: Color = tg.get("color", Color(1.0, 0.22, 0.22))
		var total_t: float = maxf(0.01, float(tg.get("duration", 0.5)))
		var t_left: float = clampf(float(tg.get("time_left", 0.0)), 0.0, total_t)
		var progress: float = 1.0 - (t_left / total_t)
		var pulse: float = sin(progress * PI * 8.0) * 0.5 + 0.5
		var alpha_fill: float = 0.18 + 0.20 * pulse + 0.15 * progress
		var alpha_line: float = 0.65 + 0.35 * pulse

		var tg_type: StringName = tg.get("type", &"rect")
		match tg_type:
			&"rect":
				var r: Rect2 = tg.get("rect", Rect2())
				# Полупрозрачная зона предупреждения
				draw_rect(r, Color(col.r, col.g, col.b, alpha_fill), true)
				draw_rect(r, Color(col.r, col.g, col.b, alpha_line), false, 1.5)
				# Диагональные предупреждающие штрихи
				draw_line(Vector2(r.position.x, r.position.y), Vector2(r.position.x + r.size.x, r.position.y + r.size.y), Color(col.r, col.g, col.b, 0.25 * pulse), 1.0)

			&"line":
				var p1: Vector2 = tg.get("p1", Vector2.ZERO)
				var p2: Vector2 = tg.get("p2", Vector2.ZERO)
				var w: float = float(tg.get("width", 2.0))
				# Ореол луча
				draw_line(p1, p2, Color(col.r, col.g, col.b, alpha_fill * 1.5), w + 4.0)
				# Концентрированный лазерный прицел
				draw_line(p1, p2, Color(1.0, 0.65 + 0.35 * pulse, 0.65 + 0.35 * pulse, alpha_line), w)
				# Точка наведения на цели
				draw_circle(p2, 3.5 + 2.0 * pulse, Color(col.r, col.g, col.b, alpha_line))

			&"circle":
				var center: Vector2 = tg.get("center", Vector2.ZERO)
				var radius: float = float(tg.get("radius", 14.0))
				draw_circle(center, radius, Color(col.r, col.g, col.b, alpha_fill))
				draw_arc(center, radius, 0.0, TAU, 32, Color(col.r, col.g, col.b, alpha_line), 1.5)
				var cross_len: float = radius + 4.0
				draw_line(center - Vector2(cross_len, 0), center + Vector2(cross_len, 0), Color(col.r, col.g, col.b, alpha_line), 1.0)
				draw_line(center - Vector2(0, cross_len), center + Vector2(0, cross_len), Color(col.r, col.g, col.b, alpha_line), 1.0)

	# Отрисовка остаточных шлейфов (Fading Trails) и шлейфов активных снарядов
	for tr_entry: Dictionary in _fading_trails:
		var raw_tr_pts: Variant = tr_entry.get("points", null)
		if not (raw_tr_pts is Array):
			continue
		var tr_pts: Array[Vector2] = raw_tr_pts as Array[Vector2]
		var tr_style: StringName = tr_entry.get("style", &"") as StringName
		var tr_col: Color = tr_entry.get("color", Color.WHITE) as Color
		var tr_alpha: float = clampf(float(tr_entry.get("life", 0.0)) / maxf(0.01, float(tr_entry.get("max_life", TRAIL_FADE_DURATION))), 0.0, 1.0)
		_draw_bullet_trail(tr_pts, tr_style, tr_col, tr_alpha, box_rect)

	for b_entry: Dictionary in _bullets:
		var b_style: StringName = b_entry.get("trail_style", &"") as StringName
		if b_style == &"" or bool(b_entry.get("primed", false)):
			continue
		var raw_b_pts: Variant = b_entry.get("trail", null)
		if not (raw_b_pts is Array):
			continue
		var b_pts: Array[Vector2] = raw_b_pts as Array[Vector2]
		var b_col: Color = b_entry.get("trail_color", Color.WHITE) as Color
		_draw_bullet_trail(b_pts, b_style, b_col, 1.0, box_rect)

	# Полоска оставшегося времени уворота над боксом
	var ratio: float = clampf(_time_left / maxf(0.1, _total_duration), 0.0, 1.0)
	draw_rect(Rect2(_box_origin.x, _box_origin.y - 4.0, BOX_W * ratio, 2.0), Color(0.3, 0.95, 1.0, 1.0), true)


func _on_fx_overlay_draw() -> void:
	if _fx_overlay == null:
		return
	var box_rect: Rect2 = Rect2(_box_origin, Vector2(BOX_W, BOX_H))

	# Микро-кольца близкого уворота (Graze Rings)
	for rg: Dictionary in _fx_rings:
		var t_prog: float = 1.0 - clampf(float(rg.get("life", 0.0)) / maxf(0.01, float(rg.get("max_life", 0.16))), 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t_prog, 2.0)
		var r_cur: float = lerpf(float(rg.get("start_r", 2.0)), float(rg.get("end_r", 10.0)), ease_t)
		var rg_col: Color = rg.get("color", Color.CYAN) as Color
		rg_col.a *= (1.0 - t_prog)
		_fx_overlay.draw_arc(rg.get("pos", Vector2.ZERO) as Vector2, r_cur, 0.0, TAU, 18, rg_col, float(rg.get("width", 1.5)))

	# Искры повреждённых сегментов, graze-искры и искры попаданий
	for sp: Dictionary in _fx_sparks:
		var sp_alpha: float = clampf(float(sp.get("life", 0.0)) / maxf(0.01, float(sp.get("max_life", 0.2))), 0.0, 1.0)
		var sp_col: Color = sp.get("color", Color.WHITE) as Color
		sp_col.a *= sp_alpha
		var sp_pos: Vector2 = (sp.get("pos", Vector2.ZERO) as Vector2).clamp(box_rect.position + Vector2(1.0, 1.0), box_rect.end - Vector2(1.0, 1.0))
		var sp_sz: float = float(sp.get("size", 2.0))
		_fx_overlay.draw_rect(Rect2(sp_pos - Vector2(sp_sz * 0.5, sp_sz * 0.5), Vector2(sp_sz, sp_sz)), sp_col, true)

	# Лёгкая вспышка контура при близком увороте (Graze Pulse)
	if _graze_flash_timer > 0.0 and _avatar_root != null:
		var g_alpha: float = 0.35 * clampf(_graze_flash_timer / 0.11, 0.0, 1.0)
		_fx_overlay.draw_arc(_avatar_root.position, 11.5, 0.0, TAU, 20, Color(0.45, 0.98, 1.0, g_alpha), 1.2)

	# Рамка бокса + красная вспышка при получении урона
	var flash_t: float = clampf(_border_flash_timer / BORDER_FLASH_DURATION, 0.0, 1.0)
	if flash_t > 0.0:
		var vig_col: Color = Color(1.0, 0.10, 0.16, 0.26 * flash_t)
		var strip: float = 6.0
		_fx_overlay.draw_rect(Rect2(_box_origin.x, _box_origin.y, BOX_W, strip), vig_col, true)
		_fx_overlay.draw_rect(Rect2(_box_origin.x, _box_origin.y + BOX_H - strip, BOX_W, strip), vig_col, true)
		_fx_overlay.draw_rect(Rect2(_box_origin.x, _box_origin.y + strip, strip, BOX_H - strip * 2.0), vig_col, true)
		_fx_overlay.draw_rect(Rect2(_box_origin.x + BOX_W - strip, _box_origin.y + strip, strip, BOX_H - strip * 2.0), vig_col, true)
		_fx_overlay.draw_rect(box_rect.grow(1.5), Color(1.0, 0.14, 0.20, 0.55 * flash_t), false, 3.0)

	var frame_col: Color = Color(0.95, 0.95, 0.98, 1.0).lerp(Color(1.0, 0.16, 0.20, 1.0), flash_t)
	_fx_overlay.draw_rect(box_rect, frame_col, false, 2.0)

	# Виртуальный плавающий джойстик при таче (Floating Virtual Stick)
	if _virtual_stick_active:
		var ring_col: Color = Color(0.2, 0.8, 1.0, 0.35)
		var knob_col: Color = Color(0.35, 0.95, 1.0, 0.75)
		_fx_overlay.draw_circle(_virtual_stick_origin, 26.0, Color(ring_col.r, ring_col.g, ring_col.b, 0.12))
		_fx_overlay.draw_arc(_virtual_stick_origin, 26.0, 0.0, TAU, 28, ring_col, 2.0)
		var nub_pos: Vector2 = _virtual_stick_origin + (_virtual_stick_current - _virtual_stick_origin).limit_length(26.0)
		_fx_overlay.draw_circle(nub_pos, 10.0, knob_col)
		_fx_overlay.draw_line(_virtual_stick_origin, nub_pos, Color(1.0, 1.0, 1.0, 0.5), 1.5)
