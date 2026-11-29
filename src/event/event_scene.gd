class_name EventScene
extends Control

## EventScene: Нарративные события и интеграция Dialogic 2 (.dtl таймлайны + портреты эмоций + EventBus)
## (ADR-001 Section 2.7)

var _payload: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _dev_menu_bar: DevMenuBar = null
var _main_panel: PanelContainer = null
var _illustration_panel: PanelContainer = null
var _illustration_clip: Control = null
var _illustration_rect: TextureRect = null
var _portrait_rect: TextureRect = null
var _speaker_label: Label = null
var _dialogue_text: RichTextLabel = null
var _choices_box: VBoxContainer = null
var _outcome_label: Label = null
var _continue_btn: Button = null

var _lines: Array[Dictionary] = []
var _choices: Array[Dictionary] = []
var _line_cursor: int = 0
var _active_video_overlay: VideoPlayerScene = null
var last_video_played: String = ""
var _current_illustration_tex: Texture2D = null
var _ken_burns_tween: Tween = null
var _ken_burns_dir: int = 1
var _typewriter_tween: Tween = null
var _is_typing: bool = false

const TYPEWRITER_CHARS_PER_SEC: float = 55.0

const TIMELINE_FILES: Array[String] = [
	"res://data/dialogues/event_scrap_container.dtl",
	"res://data/dialogues/event_overloaded_core.dtl",
	"res://data/dialogues/event_pirate_frequency.dtl"
]

const SPEAKER_NAMES: Dictionary = {
	"felix": "FELIX (Бродячий Кот-Музыкант)",
	"hound": "H.O.U.N.D. (Загнанный Пёс-Барабанщик)",
	"mule": "M.U.L.E. (Мельничный Осёл-Басист)",
	"cock": "C.O.C.K. (Голосистый Петух-Солист)",
	"press": "ХОЗЯИН МЕЛЬНИЦЫ (Трёхголовый Пресс)",
	"atamansha": "ХОЗЯЙКА ПРИТОНА (Атаманша)",
	"satellite": "НАДЗИРАТЕЛЬ ИЗБЫ (Спящий Спутник)",
	"outlaw": "ГЛАВАРЬ РАЗБОЙНИКОВ (Мародёр из Избы)",
	"trubadur": "КИБЕР-ТРУБАДУР (Владыка Башни «Бремен-4»)"
}

func setup_event(payload: Dictionary) -> void:
	_payload = payload

func _ready() -> void:
	_rng.randomize()
	DataCatalog.ensure_loaded()

	# Если глобальный синглтон Dialogic 2 активен в дереве, подписываемся на его signal_event
	var dialogic_node: Node = get_node_or_null("/root/Dialogic")
	if dialogic_node != null and dialogic_node.has_signal("signal_event"):
		dialogic_node.connect("signal_event", _on_dialogic_signal_event)

	EventBus.dialogic_event_triggered.connect(_on_eventbus_dialogic_reward)

	_build_ui()
	var tl_path: String = String(_payload.get("timeline", ""))
	if tl_path != "" and not FileAccess.file_exists(tl_path):
		var candidate_name: String = tl_path if tl_path.ends_with(".dtl") else (tl_path + ".dtl")
		if not candidate_name.begins_with("res://"):
			candidate_name = "res://data/dialogues/" + candidate_name
		if FileAccess.file_exists(candidate_name):
			tl_path = candidate_name
	if tl_path == "" or not FileAccess.file_exists(tl_path):
		var sec_idx: int = clampi(SaveManager.current_sector - 1, 0, TIMELINE_FILES.size() - 1)
		tl_path = TIMELINE_FILES[sec_idx]
	_parse_dtl_timeline(tl_path)
	_render_dialogue_state()

func _exit_tree() -> void:
	if _typewriter_tween != null and _typewriter_tween.is_valid():
		_typewriter_tween.kill()
		_typewriter_tween = null
	if _ken_burns_tween != null and _ken_burns_tween.is_valid():
		_ken_burns_tween.kill()
		_ken_burns_tween = null

func _build_ui() -> void:
	var bg: TextureRect = TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.modulate = Color(0.45, 0.5, 0.65, 1.0)
	var sec: int = clampi(SaveManager.current_sector, 1, 4)
	var bg_path: String = "res://assets/sprites/backgrounds/bg_sector" + str(sec) + ".png"
	if ResourceLoader.exists(bg_path):
		bg.texture = load(bg_path) as Texture2D
	add_child(bg)

	# Верхнее меню разработчика (Fast Track к боссу уровня, Issue #16)
	_dev_menu_bar = DevMenuBar.new()
	add_child(_dev_menu_bar)

	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.08, 0.14, 0.95)
	st.border_color = Color(0.55, 0.35, 0.9, 1.0)
	st.set_border_width_all(2)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(6)

	var main_panel: PanelContainer = PanelContainer.new()
	main_panel.position = Vector2(20, 24)
	main_panel.size = Vector2(600, 328)
	main_panel.add_theme_stylebox_override("panel", st)
	main_panel.gui_input.connect(_on_dialogue_area_gui_input)
	_main_panel = main_panel
	add_child(main_panel)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 4)
	main_panel.add_child(root_vbox)

	var top_title: Label = Label.new()
	top_title.text = String(_payload.get("title", "СЮЖЕТНАЯ СЦЕНА // БРЕМЕНСКИЕ МУЗЫКАНТЫ"))
	top_title.add_theme_font_size_override("font_size", 10)
	top_title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	root_vbox.add_child(top_title)

	# Сюжетная иллюстрация («история в картинках») с контейнером обрезки для Ken Burns
	_illustration_panel = PanelContainer.new()
	_illustration_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var pic_st: StyleBoxFlat = StyleBoxFlat.new()
	pic_st.bg_color = Color(0.03, 0.04, 0.08, 0.98)
	pic_st.border_color = Color(0.35, 0.85, 1.0, 0.9)
	pic_st.set_border_width_all(1)
	pic_st.set_content_margin_all(2)
	_illustration_panel.add_theme_stylebox_override("panel", pic_st)
	root_vbox.add_child(_illustration_panel)

	_illustration_clip = Control.new()
	_illustration_clip.name = "IllustrationClip"
	_illustration_clip.clip_contents = true
	_illustration_clip.custom_minimum_size = Vector2(256, 144)
	_illustration_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	_illustration_panel.add_child(_illustration_clip)

	_illustration_rect = TextureRect.new()
	_illustration_rect.custom_minimum_size = Vector2(256, 144)
	_illustration_rect.size = Vector2(256, 144)
	_illustration_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_illustration_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_illustration_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_illustration_rect.mouse_filter = Control.MOUSE_FILTER_PASS
	_illustration_clip.add_child(_illustration_rect)

	# Портрет говорящего персонажа + Диалоговое окно
	var speaker_hbox: HBoxContainer = HBoxContainer.new()
	speaker_hbox.add_theme_constant_override("separation", 10)
	root_vbox.add_child(speaker_hbox)

	_portrait_rect = TextureRect.new()
	_portrait_rect.custom_minimum_size = Vector2(60, 60)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	speaker_hbox.add_child(_portrait_rect)

	var text_vbox: VBoxContainer = VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speaker_hbox.add_child(text_vbox)

	_speaker_label = Label.new()
	_speaker_label.add_theme_font_size_override("font_size", 10)
	_speaker_label.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0))
	text_vbox.add_child(_speaker_label)

	_dialogue_text = RichTextLabel.new()
	_dialogue_text.custom_minimum_size = Vector2(480, 54)
	_dialogue_text.bbcode_enabled = true
	_dialogue_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_dialogue_text.gui_input.connect(_on_dialogue_area_gui_input)
	_dialogue_text.add_theme_font_size_override("normal_font_size", 9)
	text_vbox.add_child(_dialogue_text)

	# Кнопка пролистывания реплик / Список выборов
	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 3)
	root_vbox.add_child(_choices_box)

	_outcome_label = Label.new()
	_outcome_label.visible = false
	_outcome_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_outcome_label.add_theme_font_size_override("font_size", 9)
	_outcome_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.6))
	root_vbox.add_child(_outcome_label)

	_continue_btn = Button.new()
	_continue_btn.text = String(_payload.get("continue_text", "ВЕРНУТЬСЯ НА КАРТУ ->"))
	_continue_btn.visible = false
	_continue_btn.add_theme_font_size_override("font_size", 10)
	_continue_btn.pressed.connect(_on_continue_btn_pressed)
	root_vbox.add_child(_continue_btn)

func _unhandled_input(event: InputEvent) -> void:
	if _active_video_overlay != null and is_instance_valid(_active_video_overlay):
		return
	# Автоматический перехват и возврат фокуса в окне текстового события при потере
	var cur_focus: Control = get_viewport().gui_get_focus_owner()
	var is_focus_valid: bool = cur_focus != null and (
		cur_focus == _continue_btn or (_choices_box != null and _choices_box.is_ancestor_of(cur_focus))
	)
	if not is_focus_valid:
		var is_joy_btn: bool = (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed)
		var is_joy_stick: bool = (event is InputEventJoypadMotion and abs((event as InputEventJoypadMotion).axis_value) > 0.35)
		var is_ui_nav: bool = (
			event.is_action_pressed(&"ui_up")
			or event.is_action_pressed(&"ui_down")
			or event.is_action_pressed(&"ui_left")
			or event.is_action_pressed(&"ui_right")
		)
		if is_joy_btn or is_joy_stick or is_ui_nav:
			_reclaim_choice_focus()
			get_viewport().set_input_as_handled()
			return

	if (
		event.is_action_pressed("ui_accept")
		or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_START])
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
		or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	):
		if _advance_dialogue_or_continue():
			get_viewport().set_input_as_handled()

func _advance_dialogue_or_continue() -> bool:
	if is_typewriter_active():
		complete_typewriter()
		return true
	if _continue_btn != null and _continue_btn.visible:
		_on_continue_pressed()
		return true
	elif _choices_box != null:
		var buttons: Array[Button] = []
		for child: Node in _choices_box.get_children():
			if is_instance_valid(child) and not child.is_queued_for_deletion() and child is Button and not (child as Button).disabled:
				buttons.append(child as Button)
		if buttons.size() == 1:
			buttons[0].emit_signal("pressed")
			return true
		elif buttons.size() > 1:
			var focused: Control = get_viewport().gui_get_focus_owner()
			if focused is Button and buttons.has(focused as Button):
				(focused as Button).emit_signal("pressed")
				return true
			else:
				buttons[0].grab_focus()
				return true
	return false

func _on_continue_btn_pressed() -> void:
	if is_typewriter_active():
		complete_typewriter()
		return
	_on_continue_pressed()

func _on_dialogue_area_gui_input(event: InputEvent) -> void:
	if _active_video_overlay != null and is_instance_valid(_active_video_overlay):
		return
	var is_tap: bool = (
		(event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	)
	if is_tap and is_typewriter_active():
		complete_typewriter()
		get_viewport().set_input_as_handled()

func is_typewriter_active() -> bool:
	return _is_typing and _dialogue_text != null and _dialogue_text.visible_ratio < 0.999

func _start_typewriter(text_body: String) -> void:
	if _typewriter_tween != null and _typewriter_tween.is_valid():
		_typewriter_tween.kill()
		_typewriter_tween = null
	if _dialogue_text == null:
		_is_typing = false
		return
	_dialogue_text.text = text_body
	var char_count: int = maxi(_dialogue_text.get_total_character_count(), text_body.length())
	if char_count <= 0:
		_dialogue_text.visible_ratio = 1.0
		_is_typing = false
		return
	_dialogue_text.visible_ratio = 0.0
	_is_typing = true
	var dur: float = clampf(float(char_count) / TYPEWRITER_CHARS_PER_SEC, 0.25, 2.4)
	_typewriter_tween = create_tween()
	_typewriter_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	_typewriter_tween.tween_property(_dialogue_text, "visible_ratio", 1.0, dur)
	_typewriter_tween.tween_callback(func() -> void:
		_is_typing = false
	)

func complete_typewriter() -> void:
	if _typewriter_tween != null and _typewriter_tween.is_valid():
		_typewriter_tween.kill()
		_typewriter_tween = null
	_is_typing = false
	if _dialogue_text != null:
		_dialogue_text.visible_ratio = 1.0

func _on_continue_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	var action: String = String(_payload.get("action_on_complete", ""))
	if action == "advance_sector":
		SaveManager.advance_to_next_sector()
	elif action == "finish_run":
		SaveManager.delete_run_save()
	else:
		SaveManager.save_run()

	var next_sc: StringName = _payload.get("next_scene", &"MAP")
	var next_pl: Dictionary = _payload.get("next_payload", {})
	EventBus.request_scene_change.emit(next_sc, next_pl)

func _update_illustration(tex: Texture2D) -> void:
	if tex == null:
		if _ken_burns_tween != null and _ken_burns_tween.is_valid():
			_ken_burns_tween.kill()
			_ken_burns_tween = null
		_current_illustration_tex = null
		_illustration_panel.visible = false
		return

	_illustration_rect.texture = tex
	_illustration_panel.visible = true

	var tw: float = float(tex.get_width())
	var th: float = float(tex.get_height())
	var aspect: float = tw / maxf(th, 1.0)

	var max_w: float = 280.0
	var max_h: float = 144.0

	var target_w: float = max_w
	var target_h: float = round(target_w / aspect)
	if target_h > max_h:
		target_h = max_h
		target_w = round(target_h * aspect)

	var frame_size: Vector2 = Vector2(target_w, target_h)
	if _illustration_clip != null:
		_illustration_clip.custom_minimum_size = frame_size
	_illustration_rect.custom_minimum_size = frame_size
	_illustration_rect.size = frame_size

	if tex != _current_illustration_tex or _ken_burns_tween == null or not _ken_burns_tween.is_valid():
		_current_illustration_tex = tex
		_ken_burns_dir = -_ken_burns_dir
		_start_ken_burns(frame_size)

func _start_ken_burns(frame_size: Vector2) -> void:
	if _ken_burns_tween != null and _ken_burns_tween.is_valid():
		_ken_burns_tween.kill()
		_ken_burns_tween = null
	if _illustration_rect == null:
		return
	_illustration_rect.pivot_offset = frame_size * 0.5
	var start_pos: Vector2 = Vector2(-3.0 * float(_ken_burns_dir), -1.5)
	var end_pos: Vector2 = Vector2(3.0 * float(_ken_burns_dir), 1.5)
	_illustration_rect.scale = Vector2(1.03, 1.03)
	_illustration_rect.position = start_pos

	if not is_inside_tree():
		return
	_ken_burns_tween = create_tween()
	_ken_burns_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	_ken_burns_tween.set_loops()
	_ken_burns_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_ken_burns_tween.tween_property(_illustration_rect, "scale", Vector2(1.10, 1.10), 8.0)
	_ken_burns_tween.parallel().tween_property(_illustration_rect, "position", end_pos, 8.0)
	_ken_burns_tween.tween_property(_illustration_rect, "scale", Vector2(1.03, 1.03), 8.0)
	_ken_burns_tween.parallel().tween_property(_illustration_rect, "position", start_pos, 8.0)


func _apply_glitch_visuals(mood: String, text_body: String) -> void:
	var is_glitch: bool = (mood == "glitch")
	var is_fourth_wall: bool = (
		text_body.contains("монитора")
		or text_body.contains("игрок")
		or text_body.contains("4-й стены")
		or text_body.contains("КВН")
	)
	if is_glitch or is_fourth_wall:
		if _portrait_rect != null:
			_portrait_rect.material = ShaderLibrary.create_glitch_material(0.75 if is_glitch else 0.52)
		if _illustration_rect != null and is_glitch and _illustration_rect.texture != null:
			_illustration_rect.material = ShaderLibrary.create_glitch_material(0.36)
		elif _illustration_rect != null:
			_illustration_rect.material = null
	else:
		if _portrait_rect != null:
			_portrait_rect.material = null
		if _illustration_rect != null:
			_illustration_rect.material = null

func _parse_dtl_timeline(path: String) -> void:
	_lines.clear()
	_choices.clear()
	_line_cursor = 0

	var initial_img: String = String(_payload.get("image_path", _payload.get("image", _payload.get("photo_path", ""))))
	var parsed: Dictionary = DtlTimelineParser.parse_timeline(path, initial_img, true)
	if not bool(parsed.get("found", false)):
		_lines.append({
			"char": "felix",
			"mood": "normal",
			"text": "Пойман слабый сигнал с ретранслятора Бремен-4.",
			"image": "res://assets/sprites/story/story_cat_alone_road.png",
			"sfx": "",
			"video": "",
			"video_played": false
		})
		_choices.append({"label": "Собрать лом (+30 Лома)", "signal": "safe_scrap", "branch_lines": []})
		return

	_lines = parsed["lines"] as Array[Dictionary]
	_choices = parsed["choices"] as Array[Dictionary]

func _render_dialogue_state() -> void:
	for child: Node in _choices_box.get_children():
		_choices_box.remove_child(child)
		child.queue_free()

	if _line_cursor < _lines.size():
		var item: Dictionary = _lines[_line_cursor]
		var cid: String = String(item["char"])
		var mood: String = String(item["mood"])
		var img_path: String = String(item.get("image", ""))
		if img_path != "":
			var tex: Texture2D = null
			if ResourceLoader.exists(img_path):
				tex = load(img_path) as Texture2D
			if tex == null:
				var gpath: String = ProjectSettings.globalize_path(img_path)
				if FileAccess.file_exists(gpath) or FileAccess.file_exists(img_path):
					var img: Image = Image.load_from_file(gpath if FileAccess.file_exists(gpath) else img_path)
					if img != null and not img.is_empty():
						img.generate_mipmaps()
						tex = ImageTexture.create_from_image(img)
			if tex != null:
				_update_illustration(tex)
			else:
				_illustration_panel.visible = (_illustration_rect.texture != null)
		else:
			_illustration_panel.visible = (_illustration_rect.texture != null)

		var p_path: String = "res://assets/sprites/portraits/" + cid + "_" + mood + ".png"
		if ResourceLoader.exists(p_path):
			_portrait_rect.texture = load(p_path) as Texture2D
		elif ResourceLoader.exists("res://assets/sprites/portraits/" + cid + "_normal.png"):
			_portrait_rect.texture = load("res://assets/sprites/portraits/" + cid + "_normal.png") as Texture2D
		elif ResourceLoader.exists("res://assets/sprites/enemies/boss_" + cid + ".png"):
			_portrait_rect.texture = load("res://assets/sprites/enemies/boss_" + cid + ".png") as Texture2D
		elif ResourceLoader.exists("res://assets/sprites/enemies/" + cid + ".png"):
			_portrait_rect.texture = load("res://assets/sprites/enemies/" + cid + ".png") as Texture2D

		var line_sfx: String = String(item.get("sfx", ""))
		if line_sfx != "":
			AudioManager.play_sfx(line_sfx)

		var line_video: String = String(item.get("video", ""))
		var video_already_played: bool = bool(item.get("video_played", false))
		if line_video != "" and not video_already_played:
			item["video_played"] = true
			_lines[_line_cursor] = item
			_play_inline_video_overlay(line_video)

		_speaker_label.text = String(SPEAKER_NAMES.get(cid, cid.to_upper())) + " [" + mood.to_upper() + "]"
		var text_body: String = String(item["text"])
		_start_typewriter(text_body)
		_apply_glitch_visuals(mood, text_body)

		# Прогрессивная сюжетная мелодия, темы боссов и финальный концерт с Резонатором (Issue #9)
		if (
			img_path.ends_with("story_cat_exile.png")
			or img_path.ends_with("story_cat_alone_road.png")
			or img_path.ends_with("1-1-cat-start.jpg")
		):
			AudioManager.play_story_stage(1)
		elif img_path.ends_with("story_meet_hound.png") or img_path.ends_with("2-1-cat-and-hound-together.jpg"):
			AudioManager.play_story_stage(2)
		elif img_path.ends_with("story_mill_mule_captive.png") or img_path.ends_with("2-2-press-boss-appirance.jpg"):
			AudioManager.play_boss_theme(1)
		elif (
			img_path.ends_with("story_mule_joins.png")
			or img_path.ends_with("2-3a-press-boss-win.jpg")
			or img_path.find("rescue_mule") != -1
		):
			AudioManager.play_story_stage(3)
		elif img_path.ends_with("story_tavern_cock_soup.png") or img_path.ends_with("3-1-atamansha-boss-apperiance.jpg"):
			AudioManager.play_boss_theme(2)
		elif (
			img_path.ends_with("story_cock_joins_quartet.png")
			or img_path.ends_with("3-2a-atamansha-boss-win.jpg")
			or img_path.find("rescue_cock") != -1
		):
			AudioManager.play_story_stage(4)
		elif (
			img_path.ends_with("story_cabin_mega_pyramid.png")
			or img_path.ends_with("story_bremen_window_pyramid.png")
			or img_path.ends_with("4-1-sputnik-boss-apperiance.jpg")
			or img_path.ends_with("6-1-fake-boss-apperiance.jpg")
		):
			AudioManager.play_boss_theme(3)
		elif (
			img_path.ends_with("story_bremen_victory_concert.png")
			or img_path.ends_with("4-2a-sputnik-boss-win.jpg")
			or img_path.ends_with("6-4-fake-boss-win.jpg")
			or img_path.ends_with("7-final.jpg")
		):
			AudioManager.play_pyramid_theme(4)
		else:
			AudioManager.sync_music_to_party(SaveManager.party)

		if _line_cursor < _lines.size() - 1:
			var next_btn: Button = Button.new()
			next_btn.text = "Далее (" + str(_line_cursor + 1) + "/" + str(_lines.size()) + ") ->"
			next_btn.add_theme_font_size_override("font_size", 10)
			_style_event_button(next_btn)
			next_btn.pressed.connect(func() -> void:
				if is_typewriter_active():
					complete_typewriter()
					return
				AudioManager.play_sfx("ui_click")
				_line_cursor += 1
				_render_dialogue_state()
			)
			_choices_box.add_child(next_btn)
			next_btn.grab_focus()
			call_deferred("_reclaim_choice_focus")
			return

	# Если в диалоге нет развилок (чисто сюжетная кат-сцена / прелюдия / постлюдия)
	if _choices.is_empty():
		_continue_btn.text = String(_payload.get("continue_text", "ПРОДОЛЖИТЬ ->"))
		_continue_btn.visible = true
		_continue_btn.grab_focus()
		return

	# Отображаем варианты выбора из таймлайна Dialogic 2
	var choice_buttons: Array[Button] = []
	for ch: Dictionary in _choices:
		var c_btn: Button = Button.new()
		c_btn.text = "▶ " + String(ch["label"])
		c_btn.add_theme_font_size_override("font_size", 9)
		_style_event_button(c_btn)
		var ch_ref: Dictionary = ch
		c_btn.pressed.connect(func() -> void:
			if is_typewriter_active():
				complete_typewriter()
				return
			AudioManager.play_sfx("ui_click")
			_on_choice_selected(ch_ref)
		)
		_choices_box.add_child(c_btn)
		choice_buttons.append(c_btn)

	var hint_lbl: Label = Label.new()
	var is_touch: bool = (SaveManager.settings != null and SaveManager.settings.touch_controls_enabled)
	hint_lbl.text = "[D-Pad/Стик] Выбор решения  |  [A / ПРОБЕЛ] Подтвердить" + ("  |  [Тач]" if is_touch else "")
	hint_lbl.add_theme_font_size_override("font_size", 7)
	hint_lbl.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0, 0.8))
	_choices_box.add_child(hint_lbl)

	_link_button_focus_neighbors(choice_buttons)
	if not choice_buttons.is_empty():
		choice_buttons[0].grab_focus()
		call_deferred("_reclaim_choice_focus")

func _on_choice_selected(ch: Dictionary) -> void:
	var sig_arg: String = String(ch.get("signal", ""))
	if sig_arg != "":
		_on_dialogic_signal_event(sig_arg)
	var b_lines: Array = ch.get("branch_lines", []) as Array
	if not b_lines.is_empty():
		_lines.clear()
		for b: Variant in b_lines:
			_lines.append(b as Dictionary)
		_line_cursor = 0
		_choices.clear()
		_render_dialogue_state()

func _on_dialogic_signal_event(argument: Variant) -> void:
	var code: String = String(argument)
	EventBus.dialogic_event_triggered.emit(code, 1)

func _on_eventbus_dialogic_reward(event_code: String, _amount: int) -> void:
	for child: Node in _choices_box.get_children():
		_choices_box.remove_child(child)
		child.queue_free()

	var summary: String = ""
	match event_code:
		"boomer_yes", "boomer_true":
			SaveManager.set_player_is_boomer(true)
			AudioManager.play_sfx("pyramid_siren")
			summary = "Вы признались: «Да, чистая правда, я скуф!» Кот шипит на Пса за слом 4-й стены."
		"boomer_no", "boomer_false":
			SaveManager.set_player_is_boomer(false)
			AudioManager.play_sfx("qte_perfect")
			summary = "Вы заявили: «Нет, я моложе!» Кот угрожает замоггать Пса прямо внутри слияния."
		"risky_container":
			var c: CatMechInstance = SaveManager.party[0]
			c.apply_part_damage(PartData.PartSlot.ARMS, 15, true)
			SaveManager.add_run_scrap(35)
			SaveManager.spare_parts_inventory.append({"part_id": "titan_arms", "current_hp": 70})
			AudioManager.play_sfx("part_break")
			summary = "Взрыв конденсатора задел манипуляторы (-15 HP Рукам), но внутри найден [Рельсотрон «Авангард»] и +35 Лома!"
		"safe_scrap":
			SaveManager.add_run_scrap(30)
			SaveManager.add_sync(20)
			AudioManager.play_sfx("heal")
			summary = "Музыканты аккуратно собрали ресурсы вокруг повозки: +30 Лома и +20% Гармонии!"
		"field_recharge":
			for cat: CatMechInstance in SaveManager.party:
				cat.body_part.repair(25)
				cat.arms_part.repair(25)
				cat.legs_part.repair(25)
			AudioManager.play_sfx("heal")
			summary = "Энергия аккумулятора направлена на сервоприводы: +25 HP всем деталям отряда!"
		"hack_convoy":
			SaveManager.add_run_scrap(45)
			SaveManager.add_meta_rewards(15, 1)
			AudioManager.play_sfx("qte_perfect")
			summary = "C.O.C.K. успешно заглушил конвой! Получено +45 Лома и +1 Ядро ИИ!"
		"record_harmony":
			SaveManager.add_sync(50)
			AudioManager.play_sfx("pyramid_siren")
			summary = "Записана генеральная репетиция на кассету: +50% к шкале Гармонии «Пирамиды Бремена»!"
		"salvage_relay":
			SaveManager.add_run_scrap(30)
			for cat2: CatMechInstance in SaveManager.party:
				cat2.body_part.repair_full()
			AudioManager.play_sfx("heal")
			summary = "Ретранслятор разобран: +30 Лома, все Корпуса отряда полностью отремонтированы!"
		"plasma_dive":
			var target_cat: CatMechInstance = SaveManager.party[SaveManager.party.size() - 1]
			target_cat.apply_part_damage(PartData.PartSlot.BODY, 12, true)
			SaveManager.add_run_scrap(25)
			SaveManager.spare_parts_inventory.append({"part_id": "titan_legs", "current_hp": 85})
			AudioManager.play_sfx("qte_perfect")
			summary = "Щит M.U.L.E. принял тепловой удар (-12 HP Корпусу) и достал из горна [Турбо-траки «Бастион»] + 25 Лома!"
		"plasma_charge":
			SaveManager.add_sync(40)
			SaveManager.add_run_scrap(20)
			AudioManager.play_sfx("heal")
			summary = "Инструменты настроены у тёплого горна: +40% Гармонии и +20 Лома!"
		_:
			SaveManager.add_run_scrap(40)
			AudioManager.play_sfx("heal")
			summary = "Слито охлаждающее масло и редкие сплавы: +40 Лома!"

	_outcome_label.text = "ИТОГ СОБЫТИЯ: " + summary
	_outcome_label.visible = true
	_continue_btn.text = String(_payload.get("continue_text", "ВЕРНУТЬСЯ НА КАРТУ ->"))
	_continue_btn.visible = true
	_continue_btn.grab_focus()
	call_deferred("_reclaim_choice_focus")


func _link_button_focus_neighbors(buttons: Array[Button]) -> void:
	if buttons.is_empty():
		return
	if buttons.size() == 1:
		var b0: Button = buttons[0]
		b0.focus_neighbor_top = b0.get_path()
		b0.focus_neighbor_bottom = b0.get_path()
		b0.focus_neighbor_left = b0.get_path()
		b0.focus_neighbor_right = b0.get_path()
		return
	for i: int in range(buttons.size()):
		var cur: Button = buttons[i]
		var prev: Button = buttons[(i - 1 + buttons.size()) % buttons.size()]
		var nxt: Button = buttons[(i + 1) % buttons.size()]
		cur.focus_neighbor_top = cur.get_path_to(prev)
		cur.focus_neighbor_bottom = cur.get_path_to(nxt)
		cur.focus_neighbor_left = cur.get_path_to(prev)
		cur.focus_neighbor_right = cur.get_path_to(nxt)

func _reclaim_choice_focus() -> void:
	if not is_inside_tree():
		return
	if _continue_btn != null and _continue_btn.visible and not _continue_btn.disabled:
		_continue_btn.grab_focus()
		return
	if _choices_box != null:
		for child: Node in _choices_box.get_children():
			if is_instance_valid(child) and not child.is_queued_for_deletion() and child is Button and not (child as Button).disabled:
				(child as Button).grab_focus()
				return

func _style_event_button(btn: Button) -> void:
	if btn == null:
		return
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.focus_mode = Control.FOCUS_ALL

	var normal_box: StyleBoxFlat = StyleBoxFlat.new()
	var hover_box: StyleBoxFlat = StyleBoxFlat.new()
	var focus_box: StyleBoxFlat = StyleBoxFlat.new()
	var pressed_box: StyleBoxFlat = StyleBoxFlat.new()

	for box: StyleBoxFlat in [normal_box, hover_box, focus_box, pressed_box]:
		box.set_corner_radius_all(3)
		box.content_margin_left = 8
		box.content_margin_right = 8
		box.content_margin_top = 4
		box.content_margin_bottom = 4

	normal_box.bg_color = Color(0.08, 0.12, 0.2, 0.95)
	normal_box.border_color = Color(0.3, 0.65, 0.85, 0.8)
	normal_box.set_border_width_all(1)

	hover_box.bg_color = Color(0.18, 0.26, 0.42, 1.0)
	hover_box.border_color = Color(0.4, 0.9, 1.0, 1.0)
	hover_box.set_border_width_all(2)

	focus_box.bg_color = Color(0.22, 0.35, 0.55, 1.0)
	focus_box.border_color = Color(0.35, 0.95, 1.0, 1.0)
	focus_box.set_border_width_all(2)
	focus_box.set_expand_margin_all(2)

	pressed_box.bg_color = Color(0.32, 0.48, 0.72, 1.0)
	pressed_box.border_color = Color(1.0, 1.0, 1.0, 1.0)
	pressed_box.set_border_width_all(2)

	btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 0.3))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.55))

	btn.add_theme_stylebox_override("normal", normal_box)
	btn.add_theme_stylebox_override("hover", hover_box)
	btn.add_theme_stylebox_override("focus", focus_box)
	btn.add_theme_stylebox_override("pressed", pressed_box)

func _play_inline_video_overlay(video_path: String) -> void:
	last_video_played = video_path
	if _active_video_overlay != null and is_instance_valid(_active_video_overlay):
		_active_video_overlay.queue_free()
	var overlay: VideoPlayerScene = VideoPlayerScene.new()
	overlay.name = "InlineVideoOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 100
	add_child(overlay)
	_active_video_overlay = overlay
	overlay.setup_video({
		"video_path": video_path,
		"title": "СТЫКОВКА: РОБО-МЕГА-ПИРАМИДА",
		"overlay_mode": true
	})
