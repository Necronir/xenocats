class_name DevMenuBar
extends PanelContainer

## DevMenuBar: Верхняя панель разработчика (Fast Track) для мгновенного перехода к битве с боссом уровня (Issue #16)

var _title_label: Label = null
var _current_boss_btn: Button = null
var _boss1_btn: Button = null
var _boss2_btn: Button = null
var _boss3_btn: Button = null
var _boss4_btn: Button = null

func _ready() -> void:
	position = Vector2(8, 4)
	size = Vector2(624, 24)
	clip_contents = true
	UiTheme.apply_panel(self, &"PanelCompact")

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 3)
	add_child(hbox)

	_title_label = Label.new()
	_title_label.text = "DEV МЕНЮ:"
	_title_label.add_theme_font_size_override("font_size", 10)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.28))
	hbox.add_child(_title_label)

	var sec: int = clampi(SaveManager.current_sector if SaveManager.has_active_run else 1, 1, 4)
	_current_boss_btn = _make_dev_button(
		"⚡ К БОССУ (С" + str(sec) + ")",
		Color(1.0, 0.92, 0.35),
		func() -> void:
			_trigger_boss_jump(-1)
	,
		1.15
	)
	hbox.add_child(_current_boss_btn)

	_boss1_btn = _make_dev_button(
		"БОСС 1: Пресс",
		Color(0.55, 0.95, 1.0),
		func() -> void:
			_trigger_boss_jump(1)
	,
		1.0
	)
	hbox.add_child(_boss1_btn)

	_boss2_btn = _make_dev_button(
		"БОСС 2: Атаманша",
		Color(0.55, 0.95, 1.0),
		func() -> void:
			_trigger_boss_jump(2)
	,
		1.15
	)
	hbox.add_child(_boss2_btn)

	_boss3_btn = _make_dev_button(
		"БОСС 3: Трубадур",
		Color(1.0, 0.55, 0.65),
		func() -> void:
			_trigger_boss_jump(3)
	,
		1.05
	)
	hbox.add_child(_boss3_btn)

	_boss4_btn = _make_dev_button(
		"ФИНАЛ: Трубадур",
		Color(0.55, 1.0, 0.65),
		func() -> void:
			_trigger_boss_jump(4)
	,
		1.05
	)
	hbox.add_child(_boss4_btn)

	var epilogue_btn: Button = _make_dev_button(
		"★ ЭПИЛОГ",
		Color(1.0, 0.85, 0.35),
		func() -> void:
			AudioManager.play_sfx("ui_click")
			EventBus.request_scene_change.emit(&"EPILOGUE", {"act": 1})
	,
		0.85
	)
	hbox.add_child(epilogue_btn)

	_sync_visibility()
	if SaveManager.settings != null and not SaveManager.settings.changed.is_connected(_sync_visibility):
		SaveManager.settings.changed.connect(_sync_visibility)

func _exit_tree() -> void:
	if SaveManager.settings != null and SaveManager.settings.changed.is_connected(_sync_visibility):
		SaveManager.settings.changed.disconnect(_sync_visibility)

func _sync_visibility() -> void:
	visible = SaveManager.is_dev_menu_enabled()

func refresh_labels() -> void:
	if _current_boss_btn != null:
		var sec: int = clampi(SaveManager.current_sector if SaveManager.has_active_run else 1, 1, 4)
		_current_boss_btn.text = "⚡ К БОССУ (С" + str(sec) + ")"

func _make_dev_button(
	text_str: String,
	font_col: Color,
	on_press: Callable,
	stretch_ratio: float = 1.0
) -> Button:
	var btn: Button = Button.new()
	btn.text = text_str
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_stretch_ratio = stretch_ratio
	btn.add_theme_font_size_override("font_size", 10)
	UiTheme.apply_button(btn, &"default", font_col, true)
	btn.pressed.connect(on_press)
	return btn

func _trigger_boss_jump(target_sector: int) -> void:
	AudioManager.play_sfx("ui_click")
	SaveManager.jump_to_boss_battle(target_sector)

