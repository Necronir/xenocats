class_name SceneManager
extends Control

## SceneManager / GameRoot: Корневой менеджер топологии сцен (ADR-001 Section 2.3, Issue #66)

signal scene_transition_finished(scene_key: StringName)

const TRANSITION_DURATION: float = 0.25
const PAUSABLE_SCENES: Array[StringName] = [&"BATTLE", &"MAP", &"GARAGE"]

const SCENE_PATHS: Dictionary = {
	"HUB": "res://src/hub/hub_scene.tscn",
	"MAP": "res://src/map/map_scene.tscn",
	"BATTLE": "res://src/combat/combat_arena.tscn",
	"GARAGE": "res://src/garage/garage_scene.tscn",
	"EVENT": "res://src/event/event_scene.tscn",
	"VIDEO": "res://src/core/video_player_scene.tscn",
	"EPILOGUE": "res://src/epilogue/epilogue_scene.tscn"
}

var _screen_container: Control = null
var _current_scene: Node = null
var _pause_menu: PauseMenu = null
var _crt_overlay: CrtOverlay = null
var current_scene_key: StringName = &""
var current_payload: Dictionary = {}

var is_transitioning: bool = false
var _transition_layer: CanvasLayer = null
var _transition_root: Control = null
var _curtain_top: ColorRect = null
var _curtain_bottom: ColorRect = null
var _transition_glitch_rect: TextureRect = null
var _scan_beam: ColorRect = null
var _freq_label: Label = null
var _transition_tween: Tween = null
var _force_animated_transitions_for_test: bool = false


func _ready() -> void:
	_screen_container = Control.new()
	_screen_container.name = "ScreenContainer"
	_screen_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen_container)

	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)

	_build_transition_overlay()

	_crt_overlay = CrtOverlay.new()
	_crt_overlay.name = "CrtOverlay"
	add_child(_crt_overlay)

	EventBus.request_scene_change.connect(_on_request_scene_change)
	change_scene(&"HUB", {}, true)


func _exit_tree() -> void:
	_kill_transition_tween()
	if _pause_menu != null:
		_pause_menu.close()
	if is_inside_tree():
		get_tree().paused = false


func _build_transition_overlay() -> void:
	_transition_layer = CanvasLayer.new()
	_transition_layer.name = "SceneTransitionLayer"
	_transition_layer.layer = 85
	_transition_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_transition_layer.visible = false
	add_child(_transition_layer)

	_transition_root = Control.new()
	_transition_root.name = "TransitionRoot"
	_transition_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_layer.add_child(_transition_root)

	_curtain_top = ColorRect.new()
	_curtain_top.name = "CurtainTop"
	_curtain_top.position = Vector2.ZERO
	_curtain_top.size = Vector2(640.0, 0.0)
	_curtain_top.color = Color(0.03, 0.05, 0.1, 0.98)
	_curtain_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_root.add_child(_curtain_top)

	_curtain_bottom = ColorRect.new()
	_curtain_bottom.name = "CurtainBottom"
	_curtain_bottom.position = Vector2(0.0, 360.0)
	_curtain_bottom.size = Vector2(640.0, 0.0)
	_curtain_bottom.color = Color(0.03, 0.05, 0.1, 0.98)
	_curtain_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_root.add_child(_curtain_bottom)

	_transition_glitch_rect = TextureRect.new()
	_transition_glitch_rect.name = "RadioGlitchRect"
	_transition_glitch_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_glitch_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_transition_glitch_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_transition_glitch_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_transition_glitch_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_glitch_rect.texture = _create_radio_static_texture()
	_transition_glitch_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_transition_glitch_rect.material = ShaderLibrary.create_glitch_material(0.0)
	_transition_root.add_child(_transition_glitch_rect)

	_scan_beam = ColorRect.new()
	_scan_beam.name = "ScanBeam"
	_scan_beam.position = Vector2(0.0, -3.0)
	_scan_beam.size = Vector2(640.0, 3.0)
	_scan_beam.color = Color(0.45, 0.96, 1.0, 0.95)
	_scan_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_root.add_child(_scan_beam)

	_freq_label = Label.new()
	_freq_label.name = "TuningFreqLabel"
	_freq_label.position = Vector2(180.0, 170.0)
	_freq_label.size = Vector2(280.0, 20.0)
	_freq_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_freq_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_freq_label.add_theme_font_size_override("font_size", 10)
	_freq_label.add_theme_color_override("font_color", Color(0.45, 0.96, 1.0, 0.95))
	_freq_label.text = "FREQ >> BREMEN-4 // TUNING..."
	_freq_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_freq_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_root.add_child(_freq_label)


func _create_radio_static_texture() -> ImageTexture:
	var img: Image = Image.create(64, 36, false, Image.FORMAT_RGBA8)
	for y: int in range(36):
		var is_scan: bool = (y % 2 == 0)
		for x: int in range(64):
			var hash_v: float = float((x * 37 + y * 91) % 19) / 19.0
			var c: Color = (
				Color(0.18, 0.42, 0.56, 0.35 + hash_v * 0.25)
				if is_scan
				else Color(0.06, 0.1, 0.18, 0.28 + hash_v * 0.2)
			)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _should_use_instant_transition() -> bool:
	if not is_inside_tree():
		return true
	if _current_scene == null:
		return true
	if DisplayServer.get_name() == "headless" and not _force_animated_transitions_for_test:
		return true
	return false


func _kill_transition_tween() -> void:
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = null


func _reset_transition_overlay() -> void:
	is_transitioning = false
	if _transition_layer != null:
		_transition_layer.visible = false
	if _transition_root != null:
		_transition_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _curtain_top != null:
		_curtain_top.size = Vector2(640.0, 0.0)
	if _curtain_bottom != null:
		_curtain_bottom.position = Vector2(0.0, 360.0)
		_curtain_bottom.size = Vector2(640.0, 0.0)
	if _scan_beam != null:
		_scan_beam.position = Vector2(0.0, -3.0)
	if _freq_label != null:
		_freq_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	if _transition_glitch_rect != null:
		_transition_glitch_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_set_transition_glitch_intensity(0.0)


func _set_transition_glitch_intensity(val: float) -> void:
	if _transition_glitch_rect == null:
		return
	var mat: ShaderMaterial = _transition_glitch_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"intensity", clampf(val, 0.0, 1.0))


func _on_request_scene_change(scene_name: StringName, payload: Dictionary) -> void:
	change_scene(scene_name, payload)


func change_scene(scene_name: StringName, payload: Dictionary = {}, instant: bool = false) -> void:
	var key: String = String(scene_name)
	if not SCENE_PATHS.has(key):
		push_error("Unknown scene requested: " + key)
		return

	if _pause_menu != null:
		_pause_menu.close()
	if is_inside_tree():
		get_tree().paused = false

	_kill_transition_tween()

	if instant or _should_use_instant_transition():
		_reset_transition_overlay()
		_perform_scene_swap(key, payload)
		scene_transition_finished.emit(current_scene_key)
		return

	var payload_copy: Dictionary = payload.duplicate(true)
	var half_dur: float = TRANSITION_DURATION * 0.5

	is_transitioning = true
	if _transition_layer != null:
		_transition_layer.visible = true
	if _transition_root != null:
		_transition_root.mouse_filter = Control.MOUSE_FILTER_STOP
	if _curtain_top != null:
		_curtain_top.size = Vector2(640.0, 0.0)
	if _curtain_bottom != null:
		_curtain_bottom.position = Vector2(0.0, 360.0)
		_curtain_bottom.size = Vector2(640.0, 0.0)
	if _scan_beam != null:
		_scan_beam.position = Vector2(0.0, 0.0)
	if _freq_label != null:
		_freq_label.text = "FREQ >> BREMEN-4 // " + key
		_freq_label.modulate = Color(1.0, 1.0, 1.0, 0.0)

	_transition_tween = create_tween()
	_transition_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)

	# Phase 1: Close scan curtains + radio frequency glitch burst (0.125s)
	_transition_tween.set_parallel(true)
	_transition_tween.tween_property(_curtain_top, "size:y", 180.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_transition_tween.tween_property(_curtain_bottom, "position:y", 180.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_transition_tween.tween_property(_curtain_bottom, "size:y", 180.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_transition_tween.tween_property(_scan_beam, "position:y", 180.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_transition_tween.tween_property(_transition_glitch_rect, "modulate:a", 0.65, half_dur)
	_transition_tween.tween_property(_freq_label, "modulate:a", 1.0, half_dur * 0.75)
	_transition_tween.tween_method(_set_transition_glitch_intensity, 0.0, 0.88, half_dur)

	# Midpoint: Swap scene cleanly behind closed curtain
	_transition_tween.chain().tween_callback(func() -> void:
		_perform_scene_swap(key, payload_copy)
	)

	# Phase 2: Open scan curtains + clear glitch (0.125s)
	_transition_tween.set_parallel(true)
	_transition_tween.tween_property(_curtain_top, "size:y", 0.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition_tween.tween_property(_curtain_bottom, "position:y", 360.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition_tween.tween_property(_curtain_bottom, "size:y", 0.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition_tween.tween_property(_scan_beam, "position:y", 360.0, half_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition_tween.tween_property(_transition_glitch_rect, "modulate:a", 0.0, half_dur)
	_transition_tween.tween_property(_freq_label, "modulate:a", 0.0, half_dur * 0.8)
	_transition_tween.tween_method(_set_transition_glitch_intensity, 0.88, 0.0, half_dur)

	_transition_tween.chain().tween_callback(func() -> void:
		_reset_transition_overlay()
		_transition_tween = null
		scene_transition_finished.emit(current_scene_key)
	)


func _perform_scene_swap(key: String, payload: Dictionary) -> void:
	if _current_scene != null and is_instance_valid(_current_scene):
		_current_scene.queue_free()
		_current_scene = null

	var packed: PackedScene = load(String(SCENE_PATHS[key])) as PackedScene
	if packed == null:
		return

	current_scene_key = StringName(key)
	current_payload = payload.duplicate(true)

	var inst: Node = packed.instantiate()
	if inst.has_method("setup_battle") and key == "BATTLE":
		inst.call("setup_battle", payload)
	elif inst.has_method("setup_garage") and key == "GARAGE":
		inst.call("setup_garage", payload)
	elif inst.has_method("setup_event") and key == "EVENT":
		inst.call("setup_event", payload)
	elif inst.has_method("setup_video") and key == "VIDEO":
		inst.call("setup_video", payload)
	elif inst.has_method("setup_epilogue") and key == "EPILOGUE":
		inst.call("setup_epilogue", payload)

	_screen_container.add_child(inst)
	_current_scene = inst

	if _pause_menu != null:
		_pause_menu.mode = current_scene_key
		_pause_menu.allowed = PAUSABLE_SCENES.has(current_scene_key)
		_pause_menu.current_scene_ref = _current_scene
