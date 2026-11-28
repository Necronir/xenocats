class_name CombatArena
extends Control

## CombatArena: Боевая сцена 4vX JRPG + QTE + Undertale Dodge Box + Пирамида Бремена (ADR-001 Section 2.4)

var _fsm: CombatFSM = null
var _qte: QTEController = null
var _dodge_arena: DodgeArena = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _party: Array[CatMechInstance] = []
var _enemies: Array[EnemyInstance] = []

# Очередь ходов: Array[Dictionary] -> {is_player: bool, index: int, score: int}
var _turn_queue: Array[Dictionary] = []
var _turn_cursor: int = 0
var _round_number: int = 1

# Выбранное действие игрока
var _active_cat_index: int = 0
var _selected_skill: SkillData = null
var _selected_enemy_index: int = 0
var _selected_part_slot: PartData.PartSlot = PartData.PartSlot.BODY
var _last_qte_mult: float = 1.0

# Выбранное действие врага
var _active_enemy_index: int = 0
var _enemy_skill: SkillData = null
var _defending_cat_index: int = 0

# Состояние режима «Пирамида Бремена» (Issue #9 & #26)
var _pyramid_active: bool = false
var _pyramid_tier: int = 4
var _pyramid_turns_left: int = 0
var _pyramid_current_hp: int = 0
var _pyramid_max_hp: int = 0
var _pyramid_initial_hp: int = 0
var _pyramid_damage_taken: int = 0
var _pyramid_overheat_rounds: int = 0
var _pyramid_action_used: bool = false
var _pyramid_single_shot_mode: bool = false
var _fusion_just_activated: bool = false
var _pyramid_hp_bar: ProgressBar = null
var _pyramid_hp_label: Label = null

# Узлы сцены
var _biome_bg: BiomeBackground = null
var _bg_rect: TextureRect = null
var _cats_stage: Node2D = null
var _enemies_stage: Node2D = null
var _vfx_layer: Node2D = null
var _cat_rigs: Array[Dictionary] = []
var _pyramid_sprite: Sprite2D = null
var _pyramid_shadow: Sprite2D = null
var _enemy_rigs: Array[Dictionary] = []
var _fusion_controller: CombatFusionController = null
var _fusion_participating_ids: Array[StringName] = []
var _shake_tween: Tween = null
var _idle_time: float = 0.0
var _hitstop_active: bool = false
var _hitstop_remaining: float = 0.0
var _hitstop_trigger_count: int = 0
var _shake_paused_by_hitstop: bool = false
var _highlighted_enemy_index: int = -1
var _highlighted_part_slot: int = -1
var _highlight_all_enemies: bool = false
var _fusion_docking_active: bool = false
var _fusion_docking_converging: bool = false
var _fusion_docking_tween: Tween = null
var _fusion_docking_vfx: Node2D = null
var _active_turn_ring: Node2D = null
var _active_turn_ring_outer: Sprite2D = null
var _active_turn_ring_inner: Sprite2D = null
var _active_turn_ring_base_scale: Vector2 = Vector2.ONE
var _target_reticle: Node2D = null
var _reticle_brackets: Array[Sprite2D] = []
var _reticle_ring: Sprite2D = null
var _reticle_label: Label = null
var _reticle_half_size: Vector2 = Vector2(18, 16)
var _reticle_base_color: Color = Color(1.0, 0.35, 0.28, 1.0)
var _aoe_reticles: Array[Node2D] = []
var _sprite_bounds_cache: Dictionary = {}
var mid_battle_dialogue_enabled: bool = true
var _mid_battle_dialogue: MidBattleDialogueOverlay = null
var _force_headless_mid_battle_dialogue: bool = false
signal mid_battle_dialogue_started(timeline: String)
signal mid_battle_dialogue_completed(timeline: String)

# UI узлы
var _top_bar_label: Label = null
var _sync_bar: ProgressBar = null
var _pause_btn: Button = null
var _dev_boss_btn: Button = null
var _dev_win_btn: Button = null
var _log_label: Label = null
var _party_status_box: HBoxContainer = null
var _action_box: VBoxContainer = null
var _target_box: VBoxContainer = null
var _end_overlay: PanelContainer = null
var _end_art_rect: TextureRect = null
var _end_title: Label = null
var _end_desc: Label = null
var _epilogue_btn: Button = null
var _end_btn: Button = null

var _battle_payload: Dictionary = {}

func setup_battle(payload: Dictionary) -> void:
	_battle_payload = payload

func can_pause() -> bool:
	if _fsm == null:
		return false
	return (
		_fsm.current_state != CombatFSM.State.VICTORY
		and _fsm.current_state != CombatFSM.State.DEFEAT
	)

func _exit_tree() -> void:
	_end_hitstop()
	complete_fusion_docking_immediately(false)
	if SaveManager.settings != null and SaveManager.settings.changed.is_connected(_sync_dev_visibility):
		SaveManager.settings.changed.disconnect(_sync_dev_visibility)
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	if _mid_battle_dialogue != null and is_instance_valid(_mid_battle_dialogue):
		_mid_battle_dialogue.close_dialogue()

func _sync_dev_visibility() -> void:
	var dev_on: bool = SaveManager.is_dev_menu_enabled()
	if _dev_boss_btn != null:
		_dev_boss_btn.visible = dev_on
	if _dev_win_btn != null:
		_dev_win_btn.visible = dev_on

func is_mid_battle_dialogue_active() -> bool:
	return _mid_battle_dialogue != null and is_instance_valid(_mid_battle_dialogue)

func get_mid_battle_dialogue() -> MidBattleDialogueOverlay:
	return _mid_battle_dialogue

func trigger_mid_battle_dialogue(timeline_path: String = "res://data/dialogues/timeline_first_fusion.dtl") -> MidBattleDialogueOverlay:
	if is_mid_battle_dialogue_active():
		return _mid_battle_dialogue

	var overlay: MidBattleDialogueOverlay = MidBattleDialogueOverlay.new()
	_mid_battle_dialogue = overlay
	add_child(overlay)
	overlay.setup_timeline(timeline_path)
	overlay.dialogue_completed.connect(func(tl: String) -> void:
		_mid_battle_dialogue = null
		mid_battle_dialogue_completed.emit(tl)
		call_deferred("_reclaim_combat_menu_focus")
	)
	mid_battle_dialogue_started.emit(timeline_path)
	return overlay

func _ready() -> void:
	_rng.randomize()
	DataCatalog.ensure_loaded()
	SaveManager.begin_battle_checkpoint(_battle_payload)

	_fsm = CombatFSM.new()
	add_child(_fsm)

	_build_visual_hierarchy()
	_init_combat_entities()
	_start_new_round()

func _build_visual_hierarchy() -> void:
	# 1. Многослойный фон сектора + опциональный фото-бэкдроп финального босса
	var sec: int = clampi(SaveManager.current_sector, 1, 4)
	_biome_bg = BiomeBackground.new()
	_biome_bg.setup_biome(BiomeBackground.biome_id_for_sector(sec))
	add_child(_biome_bg)

	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_rect.visible = false
	if _is_final_boss_battle() and ResourceLoader.exists("res://assets/photos/5-1-trubadur-full.jpg"):
		_bg_rect.texture = load("res://assets/photos/5-1-trubadur-full.jpg") as Texture2D
		_bg_rect.visible = true
	add_child(_bg_rect)

	# 2. 2D сцена для модульных спрайтов котов и врагов + слой боевых VFX
	_cats_stage = Node2D.new()
	add_child(_cats_stage)

	_enemies_stage = Node2D.new()
	add_child(_enemies_stage)

	_vfx_layer = Node2D.new()
	_vfx_layer.name = "VFXLayer"
	_vfx_layer.z_index = 25
	_vfx_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_vfx_layer)
	_build_target_reticle()

	# 3. Верхняя информационная панель (Очередь ходов + Шкала Гармонии + Меню разработчика)
	var top_panel: PanelContainer = _make_styled_panel(Rect2(6, 4, 628, 28))
	top_panel.clip_contents = true
	add_child(top_panel)
	var top_hbox: HBoxContainer = HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 6)
	top_panel.add_child(top_hbox)

	_top_bar_label = Label.new()
	_top_bar_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar_label.clip_text = true
	_top_bar_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_top_bar_label.add_theme_font_size_override("font_size", 10)
	_top_bar_label.text = "РАУНД 1 | Инициализация боя..."
	top_hbox.add_child(_top_bar_label)

	var sync_lbl: Label = Label.new()
	sync_lbl.text = "ГАРМОНИЯ:"
	sync_lbl.add_theme_font_size_override("font_size", 9)
	sync_lbl.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0))
	top_hbox.add_child(sync_lbl)

	_sync_bar = ProgressBar.new()
	_sync_bar.custom_minimum_size = Vector2(80, 14)
	_sync_bar.max_value = 100
	_sync_bar.value = SaveManager.sync_gauge
	_sync_bar.show_percentage = true
	top_hbox.add_child(_sync_bar)

	var pause_btn: Button = Button.new()
	pause_btn.text = "|| МЕНЮ"
	pause_btn.custom_minimum_size = Vector2(56, 20)
	pause_btn.add_theme_font_size_override("font_size", 9)
	_style_combat_button(pause_btn, &"default")
	pause_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		EventBus.pause_requested.emit()
	)
	_pause_btn = pause_btn
	top_hbox.add_child(pause_btn)

	_dev_boss_btn = Button.new()
	_dev_boss_btn.text = "DEV: К БОССУ"
	_dev_boss_btn.add_theme_font_size_override("font_size", 8)
	_dev_boss_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_dev_boss_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		SaveManager.jump_to_boss_battle(-1)
	)
	top_hbox.add_child(_dev_boss_btn)

	_dev_win_btn = Button.new()
	_dev_win_btn.text = "DEV: ПОБЕДА"
	_dev_win_btn.add_theme_font_size_override("font_size", 8)
	_dev_win_btn.add_theme_color_override("font_color", Color(0.45, 1.0, 0.6))
	_dev_win_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("ui_click")
		for en: EnemyInstance in _enemies:
			if en.final_boss_controller != null:
				en.final_boss_controller.is_defeated = true
			if en.is_modular():
				en.body_part.current_hp = 0
			else:
				en.current_hp = 0
		_refresh_hud()
		_handle_victory()
	)
	top_hbox.add_child(_dev_win_btn)
	_sync_dev_visibility()
	if SaveManager.settings != null and not SaveManager.settings.changed.is_connected(_sync_dev_visibility):
		SaveManager.settings.changed.connect(_sync_dev_visibility)

	# 4. Лог боевых сообщений
	var log_panel: PanelContainer = _make_styled_panel(Rect2(6, 34, 628, 22))
	add_child(log_panel)
	_log_label = Label.new()
	_log_label.add_theme_font_size_override("font_size", 10)
	_log_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.72))
	_log_label.text = "Боевая тревога! Отстреливайте детали элиток и боссов!"
	log_panel.add_child(_log_label)

	# 5. Нижняя панель HUD (Статус 4 котов слева + Меню действий и прицеливания справа)
	var bottom_panel: PanelContainer = _make_styled_panel(Rect2(6, 232, 628, 124))
	add_child(bottom_panel)
	var bottom_hbox: HBoxContainer = HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 8)
	bottom_panel.add_child(bottom_hbox)

	_party_status_box = HBoxContainer.new()
	_party_status_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_party_status_box.custom_minimum_size = Vector2(0, 0)
	_party_status_box.clip_contents = true
	_party_status_box.add_theme_constant_override("separation", 4)
	bottom_hbox.add_child(_party_status_box)

	var right_scroll: ScrollContainer = ScrollContainer.new()
	right_scroll.custom_minimum_size = Vector2(265, 114)
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	bottom_hbox.add_child(right_scroll)

	var menu_holder: VBoxContainer = VBoxContainer.new()
	menu_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(menu_holder)

	_action_box = VBoxContainer.new()
	_action_box.add_theme_constant_override("separation", 2)
	menu_holder.add_child(_action_box)

	_target_box = VBoxContainer.new()
	_target_box.add_theme_constant_override("separation", 2)
	_target_box.visible = false
	menu_holder.add_child(_target_box)

	# 6. QTE контроллер (по центру арены)
	_qte = QTEController.new()
	_qte.position = Vector2(180, 110)
	_qte.qte_completed.connect(_on_qte_completed)
	add_child(_qte)

	# 7. Undertale Dodge Box (по центру арены)
	_dodge_arena = DodgeArena.new()
	_dodge_arena.position = Vector2(210, 56)
	_dodge_arena.part_hit.connect(_on_dodge_part_hit)
	_dodge_arena.dodge_finished.connect(_on_dodge_finished)
	add_child(_dodge_arena)

	# 8. Оверлей завершения боя (Победа / Поражение)
	_end_overlay = _make_styled_panel(Rect2(140, 76, 360, 170))
	_end_overlay.visible = false
	add_child(_end_overlay)
	var end_vbox: VBoxContainer = VBoxContainer.new()
	end_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	end_vbox.add_theme_constant_override("separation", 8)
	_end_overlay.add_child(end_vbox)

	_end_art_rect = TextureRect.new()
	_end_art_rect.custom_minimum_size = Vector2(256, 144)
	_end_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_end_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_end_art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_end_art_rect.visible = false
	end_vbox.add_child(_end_art_rect)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 14)
	end_vbox.add_child(_end_title)

	_end_desc = Label.new()
	_end_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_desc.add_theme_font_size_override("font_size", 10)
	end_vbox.add_child(_end_desc)

	_epilogue_btn = Button.new()
	_epilogue_btn.text = "СЮЖЕТНЫЙ ЭПИЛОГ: КОНЦЕРТ БРЕМЕНСКИХ МУЗЫКАНТОВ ->"
	_epilogue_btn.add_theme_font_size_override("font_size", 10)
	_epilogue_btn.visible = false
	_style_combat_button(_epilogue_btn, &"fusion")
	end_vbox.add_child(_epilogue_btn)

	_end_btn = Button.new()
	_end_btn.text = "ПРОДОЛЖИТЬ"
	_end_btn.add_theme_font_size_override("font_size", 11)
	_style_combat_button(_end_btn, &"default")
	end_vbox.add_child(_end_btn)

func _make_styled_panel(rect: Rect2) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.position = rect.position
	p.size = rect.size
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.08, 0.12, 0.92)
	st.border_color = Color(0.28, 0.55, 0.75, 0.95)
	st.set_border_width_all(1)
	st.set_corner_radius_all(3)
	st.set_content_margin_all(4)
	p.add_theme_stylebox_override("panel", st)
	return p

func _init_combat_entities() -> void:
	_fsm.transition_to(CombatFSM.State.BATTLE_INIT)
	if SaveManager.party.is_empty():
		SaveManager.start_new_run()
	_party = SaveManager.party
	for cat: CatMechInstance in _party:
		cat.reset_combat_statuses()

	# Частичный перенос синхры и сброс боевых кулдаунов ульты (Issue #26)
	SaveManager.prepare_battle_sync()
	_fusion_controller = CombatFusionController.new()
	_fusion_participating_ids.clear()
	_pyramid_active = false
	_pyramid_tier = 4
	_pyramid_turns_left = 0
	_pyramid_overheat_rounds = 0
	_pyramid_action_used = false
	_pyramid_single_shot_mode = false
	_fusion_just_activated = false

	# Определяем состав врагов по типу ноды
	_enemies.clear()
	var node_type: String = String(_battle_payload.get("node_type", "COMBAT"))
	var sec: int = clampi(SaveManager.current_sector, 1, 4)

	if node_type == "BOSS":
		var p_val: int = int(SaveManager.story_progression.current_phase) if SaveManager.story_progression != null else -1
		var th: String = MapGenerator.get_sector_theme(SaveManager.current_sector, p_val)
		if sec >= 4 or String(_battle_payload.get("boss_id", "")) == "boss_censor":
			if sec >= 4 and not _battle_payload.has("boss_id"):
				# Прямой прыжок через DevMenu к Боссу 4: гарантируем полный квартет и тиры слияний
				for req_id: String in ["HOUND", "MULE", "COCK"]:
					if not SaveManager.has_party_member(req_id):
						SaveManager.recruit_cat(req_id)
				if SaveManager.story_progression != null:
					for ft_idx: int in [1, 2, 3]:
						SaveManager.story_progression.unlock_fusion_tier(ft_idx)
				_party = SaveManager.party
			var censor_ed: EnemyData = DataCatalog.get_enemy("boss_censor")
			if censor_ed == null:
				var b_list: Array[EnemyData] = DataCatalog.get_enemies_for_sector(sec, false, true)
				censor_ed = b_list[0] if not b_list.is_empty() else null
			var boss_inst: EnemyInstance = EnemyInstance.new(censor_ed)
			boss_inst.setup_final_boss_controller()
			_enemies.append(boss_inst)
		else:
			var chosen_boss_ed: EnemyData = null
			var b_override: String = String(_battle_payload.get("boss_id", ""))
			var p_phase: int = int(SaveManager.story_progression.current_phase) if SaveManager.story_progression != null else -1
			if b_override != "":
				chosen_boss_ed = DataCatalog.get_enemy(b_override)
			elif p_phase == int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT) or (th == "BLUE" and sec == 1):
				chosen_boss_ed = DataCatalog.get_enemy("boss_satellite")
			elif sec == 1 or th == "YELLOW":
				chosen_boss_ed = DataCatalog.get_enemy("boss_press")
			elif sec == 2 or th == "GREEN":
				chosen_boss_ed = DataCatalog.get_enemy("boss_atamansha")
			elif sec >= 3:
				chosen_boss_ed = DataCatalog.get_enemy("boss_satellite")

			if chosen_boss_ed == null:
				var bosses: Array[EnemyData] = DataCatalog.get_enemies_for_sector(sec, false, true)
				if not bosses.is_empty():
					chosen_boss_ed = bosses[0]

			if chosen_boss_ed != null:
				var boss_einst: EnemyInstance = EnemyInstance.new(chosen_boss_ed)
				if p_phase == int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT):
					# Prologue balance: Solo Felix duels sleeping Satellite
					if boss_einst.body_part != null:
						boss_einst.body_part.current_hp = mini(boss_einst.body_part.current_hp, 140)
					if boss_einst.arms_part != null:
						boss_einst.arms_part.current_hp = mini(boss_einst.arms_part.current_hp, 70)
					if boss_einst.legs_part != null:
						boss_einst.legs_part.current_hp = mini(boss_einst.legs_part.current_hp, 60)
					boss_einst.current_hp = boss_einst.body_part.current_hp if boss_einst.body_part != null else 140
				_enemies.append(boss_einst)
	elif node_type == "ELITE":
		var elites: Array[EnemyData] = DataCatalog.get_enemies_for_sector(sec, true, false)
		if not elites.is_empty():
			_enemies.append(EnemyInstance.new(elites[_rng.randi_range(0, elites.size() - 1)]))
		if _party.size() >= 3:
			var regs: Array[EnemyData] = DataCatalog.get_enemies_for_sector(sec, false, false)
			if not regs.is_empty():
				_enemies.append(EnemyInstance.new(regs[_rng.randi_range(0, regs.size() - 1)]))
	else:
		var regular_pool: Array[EnemyData] = DataCatalog.get_enemies_for_sector(sec, false, false)
		var count: int = _rng.randi_range(1, 2) if _party.size() <= 2 else (2 if _party.size() == 3 else _rng.randi_range(2, 3))
		for i: int in range(count):
			if not regular_pool.is_empty():
				var ed: EnemyData = regular_pool[_rng.randi_range(0, regular_pool.size() - 1)]
				_enemies.append(EnemyInstance.new(ed))

	# Масштабирование статов врагов при активном цикле NG+ (Issue #26)
	if SaveManager.ng_cycle > 0:
		var hp_mult: float = SaveManager.get_enemy_hp_mult()
		for en: EnemyInstance in _enemies:
			if en.is_modular():
				if en.body_part != null:
					en.body_part.max_hp_bonus += int(float(en.body_part.data.max_hp) * (hp_mult - 1.0))
					en.body_part.repair_full()
				if en.arms_part != null:
					en.arms_part.max_hp_bonus += int(float(en.arms_part.data.max_hp) * (hp_mult - 1.0))
					en.arms_part.repair_full()
				if en.legs_part != null:
					en.legs_part.max_hp_bonus += int(float(en.legs_part.data.max_hp) * (hp_mult - 1.0))
					en.legs_part.repair_full()
				en.current_hp = en.body_part.current_hp if en.body_part != null else en.current_hp
			else:
				en.current_hp = int(float(en.data.max_hp) * hp_mult)

	_spawn_cat_rigs()
	_spawn_enemy_rigs()
	_sync_arena_music()
	_refresh_hud()

func _is_boss_battle() -> bool:
	if String(_battle_payload.get("node_type", "")) == "BOSS":
		return true
	for en: EnemyInstance in _enemies:
		if en != null and en.data != null and en.data.is_boss:
			return true
	return false

func _is_final_boss_battle() -> bool:
	if not _is_boss_battle():
		return false
	if SaveManager.current_sector >= 4 and String(_battle_payload.get("node_type", "")) == "BOSS":
		return true
	for en: EnemyInstance in _enemies:
		if en != null and en.is_final_boss():
			return true
	return false

func _sync_arena_music() -> void:
	if _pyramid_active:
		var active_t: int = int(_fusion_controller.current_tier) if (_fusion_controller != null and _fusion_controller.is_active()) else (_pyramid_tier - 1)
		AudioManager.play_pyramid_theme(active_t)
	elif _is_final_boss_battle():
		AudioManager.play_boss_theme(3)
	elif _is_boss_battle():
		AudioManager.play_boss_theme(clampi(SaveManager.current_sector, 1, 3))
	else:
		AudioManager.sync_music_to_party(_party)

func get_available_pyramid_tier() -> int:
	var alive_count: int = 0
	for cat: CatMechInstance in _party:
		if cat.is_alive():
			alive_count += 1
	return clampi(alive_count, 2, 4)

func get_pyramid_title(tier: int = -1) -> String:
	if tier < 0 and _fusion_controller != null and _fusion_controller.is_active():
		return CombatFusionController.get_tier_title(_fusion_controller.current_tier)
	var t: int = _pyramid_tier if tier < 0 else clampi(tier, 1, 4)
	match t:
		1, 2:
			return "РОБОКОТОПЁС (ТИР 1)"
		3:
			return "РОБОКОТОПСООСЁЛ (ТИР 2)"
		4:
			return "МЕГА-ПИРАМИДА (ТИР 3)"
		_:
			return "ТОТЕМ «ПИРАМИДА БРЕМЕНА» (4 ЯРУСА)"

# --- VFX, партиклы, микро-анимации и шейк экрана (ADR-001 Section 4, Issue #11) ---

func _create_smoke_particles() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.emitting = false
	p.amount = 8
	p.lifetime = 0.65
	p.speed_scale = 1.0
	p.direction = Vector2(0, -1)
	p.spread = 30.0
	p.gravity = Vector2(0, -16)
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 24.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = Color(0.28, 0.28, 0.32, 0.65)
	p.z_index = 8
	return p

func _create_sparks_particles() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.emitting = false
	p.amount = 10
	p.lifetime = 0.45
	p.speed_scale = 1.2
	p.direction = Vector2(0, -1)
	p.spread = 50.0
	p.gravity = Vector2(0, 48)
	p.initial_velocity_min = 18.0
	p.initial_velocity_max = 42.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.0
	p.color = Color(1.0, 0.82, 0.2, 0.95)
	p.z_index = 9
	return p

func _emit_spark_burst(spawn_pos: Vector2, count: int = 18) -> void:
	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.process_mode = Node.PROCESS_MODE_PAUSABLE
	burst.position = spawn_pos
	burst.emitting = true
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.amount = count
	burst.lifetime = 0.5
	burst.direction = Vector2(0, -1)
	burst.spread = 180.0
	burst.gravity = Vector2(0, 70)
	burst.initial_velocity_min = 35.0
	burst.initial_velocity_max = 75.0
	burst.scale_amount_min = 1.5
	burst.scale_amount_max = 3.5
	burst.color = Color(1.0, 0.75, 0.2, 1.0)
	burst.z_index = 20
	add_child(burst)
	get_tree().create_timer(0.65, false).timeout.connect(burst.queue_free)

func spawn_damage_number(spawn_pos: Vector2, text: String, color: Color = Color.WHITE, is_crit: bool = false) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.position = spawn_pos + Vector2(_rng.randf_range(-6.0, 6.0) - 25.0, -32.0)
	lbl.custom_minimum_size = Vector2(50, 18)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11 if is_crit else 9)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.12, 1.0))
	lbl.add_theme_constant_override("outline_size", 3 if is_crit else 2)
	lbl.z_index = 45
	add_child(lbl)

	var start_pos: Vector2 = lbl.position
	var end_pos: Vector2 = start_pos + Vector2(0, -20)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position", end_pos, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if is_crit:
		lbl.scale = Vector2(1.35, 1.35)
		lbl.pivot_offset = Vector2(25, 9)
		tw.tween_property(lbl, "scale", Vector2(1.0, 1.0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75).set_ease(Tween.EASE_IN)
	tw.finished.connect(lbl.queue_free)
	return lbl

func _process(delta: float) -> void:
	if _hitstop_active:
		_hitstop_remaining -= delta
		if _hitstop_remaining <= 0.0:
			_end_hitstop()
		return
	_idle_time += delta
	_update_rig_idle_animations()
	_update_broken_part_arcs(delta)
	_update_active_turn_ring_animation()
	_update_target_reticle_animation()
	_update_final_boss_aura_animations()

func trigger_hitstop(duration_sec: float = 0.05) -> void:
	var clamped: float = clampf(duration_sec, 0.04, 0.06)
	_hitstop_active = true
	_hitstop_remaining = maxf(_hitstop_remaining, clamped)
	_hitstop_trigger_count += 1
	if _cats_stage != null and is_instance_valid(_cats_stage):
		_cats_stage.process_mode = Node.PROCESS_MODE_DISABLED
	if _enemies_stage != null and is_instance_valid(_enemies_stage):
		_enemies_stage.process_mode = Node.PROCESS_MODE_DISABLED
	if _vfx_layer != null and is_instance_valid(_vfx_layer):
		_vfx_layer.process_mode = Node.PROCESS_MODE_DISABLED
	if _shake_tween != null and _shake_tween.is_valid() and _shake_tween.is_running():
		_shake_tween.pause()
		_shake_paused_by_hitstop = true

func _end_hitstop() -> void:
	if not _hitstop_active and not _shake_paused_by_hitstop:
		return
	_hitstop_active = false
	_hitstop_remaining = 0.0
	if _cats_stage != null and is_instance_valid(_cats_stage):
		_cats_stage.process_mode = Node.PROCESS_MODE_INHERIT
	if _enemies_stage != null and is_instance_valid(_enemies_stage):
		_enemies_stage.process_mode = Node.PROCESS_MODE_INHERIT
	if _vfx_layer != null and is_instance_valid(_vfx_layer):
		_vfx_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	if _shake_paused_by_hitstop and _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.play()
	_shake_paused_by_hitstop = false

func _update_rig_idle_animations() -> void:
	var t: float = _idle_time

	for i: int in range(_cat_rigs.size()):
		if i >= _party.size():
			continue
		var cat: CatMechInstance = _party[i]
		var rig: Dictionary = _cat_rigs[i]
		var root: Node2D = rig.get("root", null) as Node2D
		if root == null or not root.visible or not cat.is_alive():
			continue

		var body_spr: Sprite2D = rig.get("body_spr", null) as Sprite2D
		var arms_joint: Marker2D = rig.get("arms_joint", null) as Marker2D
		var legs_joint: Marker2D = rig.get("legs_joint", null) as Marker2D
		var legs_spr: Sprite2D = rig.get("legs_spr", null) as Sprite2D
		var shadow_spr: Sprite2D = rig.get("shadow_spr", null) as Sprite2D

		var ph: float = float(rig.get("phase", 0.0))
		var style: StringName = rig.get("idle_style", &"standard") as StringName
		var body_base: Vector2 = rig.get("body_base_pos", Vector2(0, -4)) as Vector2
		var arms_base: Vector2 = rig.get("arms_base_pos", Vector2(2, 2)) as Vector2
		var legs_base: Vector2 = rig.get("legs_base_pos", Vector2(0, 16)) as Vector2
		var shadow_base_sc: Vector2 = rig.get("shadow_base_scale", Vector2(0.88, 0.72)) as Vector2
		var shadow_base_a: float = float(rig.get("shadow_base_alpha", 0.62))

		var arms_broken: bool = (cat.arms_part != null and cat.arms_part.is_broken())
		var legs_broken: bool = (cat.legs_part != null and cat.legs_part.is_broken())

		if style == &"hover":
			var hover_y: float = sin(t * 3.1 + ph) * 3.2
			var hover_x: float = cos(t * 1.5 + ph) * 1.1
			if body_spr != null:
				body_spr.position = body_base + Vector2(hover_x, hover_y)
				body_spr.scale = Vector2.ONE
			if legs_joint != null:
				legs_joint.position = legs_base
			if legs_spr != null:
				legs_spr.position = Vector2.ZERO
			if arms_joint != null:
				var sway_amp: float = 0.025 if arms_broken else 0.06
				arms_joint.rotation = sin(t * 2.5 + ph + 0.85) * sway_amp + (0.2 if arms_broken else 0.0)
				arms_joint.position = arms_base + Vector2(0.0, sin(t * 3.1 + ph + 0.85) * 0.9)
			if shadow_spr != null:
				var hover_norm: float = clampf(-hover_y / 3.2, -1.0, 1.0)
				shadow_spr.scale = shadow_base_sc * (1.0 - hover_norm * 0.14)
				shadow_spr.modulate.a = clampf(shadow_base_a * (1.0 - hover_norm * 0.16), 0.25, 0.9)
		elif style == &"treads":
			var breath: float = sin(t * 2.0 + ph)
			var body_bob: float = breath * 1.1
			if body_spr != null:
				body_spr.position = body_base + Vector2(0.0, body_bob)
				body_spr.scale = Vector2(1.0 - breath * 0.015, 1.0 + breath * 0.022)
			if legs_joint != null:
				legs_joint.position = legs_base + Vector2(0.0, -body_bob)
			if legs_spr != null:
				if not legs_broken:
					legs_spr.position = Vector2(sin(t * 36.0 + ph) * 0.45, cos(t * 44.0 + ph) * 0.3)
				else:
					legs_spr.position = Vector2.ZERO
			if arms_joint != null:
				var sway_amp_t: float = 0.02 if arms_broken else 0.045
				arms_joint.rotation = sin(t * 2.0 + ph + 0.95) * sway_amp_t + (0.2 if arms_broken else 0.0)
				arms_joint.position = arms_base + Vector2(0.0, sin(t * 2.0 + ph + 0.95) * 0.6)
			if shadow_spr != null:
				shadow_spr.scale = shadow_base_sc
				shadow_spr.modulate.a = shadow_base_a
		else:
			var breath_s: float = sin(t * 2.7 + ph)
			var body_bob_s: float = breath_s * 1.4
			if body_spr != null:
				body_spr.position = body_base + Vector2(0.0, body_bob_s)
				body_spr.scale = Vector2(1.0 - breath_s * 0.016, 1.0 + breath_s * 0.022)
			if legs_joint != null:
				legs_joint.position = legs_base + Vector2(0.0, -body_bob_s)
			if legs_spr != null:
				legs_spr.position = Vector2.ZERO
			if arms_joint != null:
				var sway_amp_s: float = 0.025 if arms_broken else 0.065
				arms_joint.rotation = sin(t * 2.7 + ph + 0.95) * sway_amp_s + (0.2 if arms_broken else 0.0)
				arms_joint.position = arms_base + Vector2(0.0, sin(t * 2.7 + ph + 0.95) * 0.8)
			if shadow_spr != null:
				shadow_spr.scale = shadow_base_sc * (1.0 + breath_s * 0.03)
				shadow_spr.modulate.a = shadow_base_a

	if _pyramid_active and _pyramid_sprite != null and _pyramid_sprite.visible:
		var pyr_offset_y: float = sin(t * 2.8) * 1.5
		_pyramid_sprite.position.y = 148.0 + pyr_offset_y
		if _pyramid_shadow != null and is_instance_valid(_pyramid_shadow):
			_pyramid_shadow.position.y = 44.0 - pyr_offset_y
			_pyramid_shadow.scale = Vector2(1.45, 1.05) * (1.0 - (pyr_offset_y / 1.5) * 0.05)

	for j: int in range(_enemy_rigs.size()):
		if j >= _enemies.size():
			continue
		var en: EnemyInstance = _enemies[j]
		var erig: Dictionary = _enemy_rigs[j]
		var eroot: Node2D = erig.get("root", null) as Node2D
		if eroot == null or not eroot.visible or not en.is_alive():
			continue

		var e_body: Sprite2D = erig.get("body_spr", null) as Sprite2D
		var e_arms_j: Marker2D = erig.get("arms_joint", null) as Marker2D
		var e_legs_j: Marker2D = erig.get("legs_joint", null) as Marker2D
		var e_shadow: Sprite2D = erig.get("shadow_spr", null) as Sprite2D

		var e_ph: float = float(erig.get("phase", 0.0))
		var e_style: StringName = erig.get("idle_style", &"standard") as StringName
		var e_body_base: Vector2 = erig.get("body_base_pos", Vector2.ZERO) as Vector2
		var e_arms_base: Vector2 = erig.get("arms_base_pos", Vector2(-2, 2)) as Vector2
		var e_legs_base: Vector2 = erig.get("legs_base_pos", Vector2(0, 16)) as Vector2
		var e_sh_sc: Vector2 = erig.get("shadow_base_scale", Vector2(1.0, 0.75)) as Vector2
		var e_sh_a: float = float(erig.get("shadow_base_alpha", 0.62))
		var e_arms_broken: bool = (en.is_modular() and en.arms_part != null and en.arms_part.is_broken())

		if e_style == &"boss_levitate":
			var is_sat: bool = (
				en.data != null
				and (
					en.data.sprite_prefix == "boss_satellite"
					or en.data.enemy_id == &"boss_satellite"
					or en.data.enemy_id == &"boss_censor"
				)
			)
			var float_amp: float = 4.8 if is_sat else 2.6
			var float_y: float = sin(t * 2.1 + e_ph) * float_amp
			var float_x: float = cos(t * 1.1 + e_ph) * 1.8
			if e_body != null:
				e_body.position = e_body_base + Vector2(float_x, float_y)
			if e_arms_j != null:
				var e_sway: float = 0.025 if e_arms_broken else 0.055
				e_arms_j.rotation = sin(t * 2.1 + e_ph + 0.9) * e_sway - (0.18 if e_arms_broken else 0.0)
				e_arms_j.position = e_arms_base + Vector2(0.0, sin(t * 2.1 + e_ph + 0.9) * 0.9)
			if e_legs_j != null:
				e_legs_j.position = e_legs_base + (Vector2.ZERO if is_sat else Vector2(-float_x * 0.5, -float_y * 0.65))
			if e_shadow != null:
				var norm_h: float = clampf(-float_y / maxf(0.1, float_amp), -1.0, 1.0)
				e_shadow.scale = e_sh_sc * (1.0 - norm_h * 0.14)
				e_shadow.modulate.a = clampf(e_sh_a * (1.0 - norm_h * 0.16), 0.25, 0.9)
		elif e_style == &"drone_hover":
			var d_y: float = sin(t * 3.4 + e_ph) * 2.8
			var d_x: float = cos(t * 1.7 + e_ph) * 1.2
			if e_body != null:
				e_body.position = e_body_base + Vector2(d_x, d_y)
			if e_shadow != null:
				var d_norm: float = clampf(-d_y / 2.8, -1.0, 1.0)
				e_shadow.scale = e_sh_sc * (1.0 - d_norm * 0.14)
				e_shadow.modulate.a = clampf(e_sh_a * (1.0 - d_norm * 0.15), 0.25, 0.9)
		else:
			var eb_sin: float = sin(t * 2.4 + e_ph)
			var eb_bob: float = eb_sin * 1.3
			if e_body != null:
				e_body.position = e_body_base + Vector2(0.0, eb_bob)
				e_body.scale = Vector2(1.0 - eb_sin * 0.014, 1.0 + eb_sin * 0.02)
			if e_legs_j != null:
				e_legs_j.position = e_legs_base + Vector2(0.0, -eb_bob)
			if e_arms_j != null:
				var es_amp: float = 0.025 if e_arms_broken else 0.06
				e_arms_j.rotation = sin(t * 2.4 + e_ph + 0.9) * es_amp - (0.18 if e_arms_broken else 0.0)
				e_arms_j.position = e_arms_base + Vector2(0.0, sin(t * 2.4 + e_ph + 0.9) * 0.7)
			if e_shadow != null:
				e_shadow.scale = e_sh_sc * (1.0 + eb_sin * 0.03)
				e_shadow.modulate.a = e_sh_a

func spawn_broken_part_arc_for_rig(rig: Dictionary, slot: PartData.PartSlot, is_enemy: bool = false) -> Line2D:
	var joint_key: String = "arms_joint" if slot == PartData.PartSlot.ARMS else "legs_joint"
	var joint: Node2D = rig.get(joint_key, null) as Node2D
	if joint == null or not is_instance_valid(joint):
		joint = rig.get("body_spr", null) as Node2D
	if joint == null:
		return null
	var arc_col: Color = Color(1.0, 0.55, 0.28, 1.0) if is_enemy else Color(0.45, 0.95, 1.0, 1.0)
	return CombatVFX.spawn_electric_arc(joint, Vector2(0, 0), arc_col, _rng)

func _update_broken_part_arcs(delta: float) -> void:
	for i: int in range(_cat_rigs.size()):
		if i >= _party.size():
			continue
		var cat: CatMechInstance = _party[i]
		var rig: Dictionary = _cat_rigs[i]
		var root: Node2D = rig.get("root", null) as Node2D
		if root == null or not root.visible or not cat.is_alive():
			continue
		var arms_broken: bool = (cat.arms_part != null and cat.arms_part.is_broken())
		var legs_broken: bool = (cat.legs_part != null and cat.legs_part.is_broken())
		if not arms_broken and not legs_broken:
			continue
		var timer_val: float = float(rig.get("electric_arc_timer", 0.6)) - delta
		if timer_val <= 0.0:
			timer_val = _rng.randf_range(0.55, 1.35)
			if arms_broken and (not legs_broken or _rng.randf() < 0.5):
				spawn_broken_part_arc_for_rig(rig, PartData.PartSlot.ARMS, false)
			elif legs_broken:
				spawn_broken_part_arc_for_rig(rig, PartData.PartSlot.LEGS, false)
		rig["electric_arc_timer"] = timer_val

	for j: int in range(_enemy_rigs.size()):
		if j >= _enemies.size():
			continue
		var en: EnemyInstance = _enemies[j]
		var erig: Dictionary = _enemy_rigs[j]
		var eroot: Node2D = erig.get("root", null) as Node2D
		if eroot == null or not eroot.visible or not en.is_alive() or not en.is_modular():
			continue
		var e_arms_broken: bool = (en.arms_part != null and en.arms_part.is_broken())
		var e_legs_broken: bool = (en.legs_part != null and en.legs_part.is_broken())
		if not e_arms_broken and not e_legs_broken:
			continue
		var e_timer_val: float = float(erig.get("electric_arc_timer", 0.65)) - delta
		if e_timer_val <= 0.0:
			e_timer_val = _rng.randf_range(0.55, 1.35)
			if e_arms_broken and (not e_legs_broken or _rng.randf() < 0.5):
				spawn_broken_part_arc_for_rig(erig, PartData.PartSlot.ARMS, true)
			elif e_legs_broken:
				spawn_broken_part_arc_for_rig(erig, PartData.PartSlot.LEGS, true)
		erig["electric_arc_timer"] = e_timer_val

func _get_rig_part_world_pos(rig: Dictionary, slot: PartData.PartSlot) -> Vector2:
	var fallback: Vector2 = rig.get("base_pos", Vector2.ZERO) as Vector2
	var root: Node2D = rig.get("root", null) as Node2D
	if root != null and is_instance_valid(root):
		fallback = root.position
	if slot == PartData.PartSlot.ARMS and rig.get("arms_joint") != null:
		var aj: Node2D = rig["arms_joint"] as Node2D
		if is_instance_valid(aj):
			return fallback + (aj.position if root == null else (aj.global_position - root.global_position))
	elif slot == PartData.PartSlot.LEGS and rig.get("legs_joint") != null:
		var lj: Node2D = rig["legs_joint"] as Node2D
		if is_instance_valid(lj):
			return fallback + (lj.position if root == null else (lj.global_position - root.global_position))
	elif rig.get("body_spr") != null:
		var bs: Node2D = rig["body_spr"] as Node2D
		if is_instance_valid(bs):
			return fallback + bs.position
	return fallback

func _trigger_screenshake(intensity: float = 7.0, duration: float = 0.22) -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	var steps: int = 6
	var step_time: float = duration / float(steps)
	for s: int in range(steps):
		var decay: float = 1.0 - (float(s) / float(steps))
		var offset: Vector2 = Vector2(
			_rng.randf_range(-intensity, intensity) * decay,
			_rng.randf_range(-intensity, intensity) * decay
		)
		_shake_tween.tween_property(self, "position", offset, step_time)
	_shake_tween.tween_property(self, "position", Vector2.ZERO, 0.03)

func _play_cat_attack_recoil(cat_index: int) -> void:
	if _pyramid_active and _pyramid_sprite != null:
		var orig_p_pos: Vector2 = Vector2(112, 148)
		var p_tw: Tween = create_tween()
		p_tw.tween_property(_pyramid_sprite, "position:x", orig_p_pos.x - 12.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		p_tw.tween_property(_pyramid_sprite, "position:x", orig_p_pos.x, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return

	if cat_index < 0 or cat_index >= _cat_rigs.size():
		return
	var rig: Dictionary = _cat_rigs[cat_index]
	var root: Node2D = rig["root"] as Node2D
	var base_pos: Vector2 = rig["base_pos"] as Vector2
	var body_spr: Sprite2D = rig["body_spr"] as Sprite2D

	var tw: Tween = root.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	# Отдача назад при выстреле/ударе кота (Issue #11)
	tw.tween_property(root, "position:x", base_pos.x - 10.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if body_spr != null:
		tw.parallel().tween_property(body_spr, "rotation", -0.08, 0.07)
	tw.tween_property(root, "position:x", base_pos.x, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if body_spr != null:
		tw.parallel().tween_property(body_spr, "rotation", 0.0, 0.15)

func _play_enemy_attack_recoil(enemy_index: int) -> void:
	if enemy_index < 0 or enemy_index >= _enemy_rigs.size():
		return
	var rig: Dictionary = _enemy_rigs[enemy_index]
	var root: Node2D = rig["root"] as Node2D
	var base_pos: Vector2 = rig["base_pos"] as Vector2
	var body_spr: Sprite2D = rig["body_spr"] as Sprite2D

	var tw: Tween = root.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	# Отдача назад для врага (смотрит влево -> отдача вправо)
	tw.tween_property(root, "position:x", base_pos.x + 10.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if body_spr != null:
		tw.parallel().tween_property(body_spr, "rotation", 0.08, 0.07)
	tw.tween_property(root, "position:x", base_pos.x, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if body_spr != null:
		tw.parallel().tween_property(body_spr, "rotation", 0.0, 0.15)

func _play_rig_hurt(rig: Dictionary, intensity: float = 6.0, target_part: PartData.PartSlot = PartData.PartSlot.BODY, is_crit: bool = false) -> void:
	var root: Node2D = rig.get("root") as Node2D
	var base_pos: Vector2 = rig.get("base_pos", Vector2.ZERO) as Vector2
	if root == null:
		return

	# Встряска спрайта при получении урона (Issue #11)
	var tw: Tween = root.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tw.tween_property(root, "position", base_pos + Vector2(-intensity, 0), 0.03)
	tw.tween_property(root, "position", base_pos + Vector2(intensity * 0.8, -1), 0.03)
	tw.tween_property(root, "position", base_pos + Vector2(-intensity * 0.4, 1), 0.03)
	tw.tween_property(root, "position", base_pos, 0.04)

	# Шейдерная вспышка силуэта поврежденного спрайта (Issue #61)
	var flash_spr: Sprite2D = null
	if target_part == PartData.PartSlot.ARMS and rig.get("arms_spr") != null:
		flash_spr = rig["arms_spr"] as Sprite2D
	elif target_part == PartData.PartSlot.LEGS and rig.get("legs_spr") != null:
		flash_spr = rig["legs_spr"] as Sprite2D
	else:
		flash_spr = rig.get("body_spr") as Sprite2D

	if flash_spr != null:
		var flash_col: Color = Color(1.0, 0.94, 0.42, 1.0) if is_crit else Color(1.0, 1.0, 1.0, 1.0)
		_play_sprite_hit_flash(flash_spr, flash_col, 0.045, 0.14)


func _start_sprite_transient_fx(spr: Sprite2D, mat: ShaderMaterial) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	if spr.has_meta(&"_transient_fx_tween"):
		var prev_tw: Variant = spr.get_meta(&"_transient_fx_tween")
		if prev_tw is Tween and (prev_tw as Tween).is_valid():
			(prev_tw as Tween).kill()
	spr.set_meta(&"_transient_fx_active", true)
	spr.material = mat


func _finish_sprite_transient_fx(spr: Sprite2D) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	spr.set_meta(&"_transient_fx_active", false)
	if spr.has_meta(&"_transient_fx_tween"):
		spr.remove_meta(&"_transient_fx_tween")
	spr.material = null
	_refresh_combat_outlines()


func _play_sprite_hit_flash(
	spr: Sprite2D,
	flash_color: Color = Color.WHITE,
	peak_sec: float = 0.045,
	fade_sec: float = 0.14
) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	var mat: ShaderMaterial = ShaderLibrary.create_hit_flash_material(flash_color, 1.0)
	_start_sprite_transient_fx(spr, mat)
	var tw: Tween = spr.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	if peak_sec > 0.0:
		tw.tween_interval(peak_sec)
	tw.tween_property(mat, "shader_parameter/flash_amount", 0.0, maxf(0.02, fade_sec)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	spr.set_meta(&"_transient_fx_tween", tw)
	tw.finished.connect(func() -> void:
		_finish_sprite_transient_fx(spr)
	)


func _play_sprite_glitch(spr: Sprite2D, peak_intensity: float = 0.85, duration: float = 0.42) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	var mat: ShaderMaterial = ShaderLibrary.create_glitch_material(peak_intensity)
	_start_sprite_transient_fx(spr, mat)
	var tw: Tween = spr.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tw.tween_interval(0.12)
	tw.tween_property(mat, "shader_parameter/intensity", 0.0, maxf(0.05, duration)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	spr.set_meta(&"_transient_fx_tween", tw)
	tw.finished.connect(func() -> void:
		_finish_sprite_transient_fx(spr)
	)


func _play_rig_glitch(rig: Dictionary, peak_intensity: float = 0.85, duration: float = 0.42) -> void:
	for key: String in ["body_spr", "arms_spr", "legs_spr"]:
		var spr: Sprite2D = rig.get(key, null) as Sprite2D
		if spr != null and is_instance_valid(spr):
			_play_sprite_glitch(spr, peak_intensity, duration)


func _apply_outline_to_sprite(
	spr: Sprite2D,
	active: bool,
	col: Color = Color(1.0, 0.92, 0.35, 1.0),
	outline_width: float = 1.0
) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	if spr.has_meta(&"_transient_fx_active") and bool(spr.get_meta(&"_transient_fx_active")):
		return
	if active:
		var existing: ShaderMaterial = spr.material as ShaderMaterial
		if existing != null and existing.shader == ShaderLibrary.get_outline_shader():
			existing.set_shader_parameter(&"outline_color", col)
			existing.set_shader_parameter(&"outline_width", outline_width)
			existing.set_shader_parameter(&"enabled", 1.0)
		else:
			spr.material = ShaderLibrary.create_outline_material(col, outline_width, 4.5)
	else:
		var existing: ShaderMaterial = spr.material as ShaderMaterial
		if existing != null and existing.shader == ShaderLibrary.get_outline_shader():
			spr.material = null


func _set_highlighted_target(enemy_idx: int, part_slot: int = -1) -> void:
	_highlight_all_enemies = false
	_highlighted_enemy_index = enemy_idx
	_highlighted_part_slot = part_slot
	_refresh_combat_outlines()


func _set_aoe_target_highlight(active: bool) -> void:
	_highlight_all_enemies = active
	_highlighted_enemy_index = -1
	_highlighted_part_slot = -1
	_refresh_combat_outlines()


func _clear_highlighted_target() -> void:
	_highlight_all_enemies = false
	_highlighted_enemy_index = -1
	_highlighted_part_slot = -1
	_refresh_combat_outlines()


func _refresh_combat_outlines() -> void:
	var state: int = int(_fsm.current_state) if _fsm != null else -1
	var is_player_turn: bool = (
		state == int(CombatFSM.State.PLAYER_SELECT_ACTION)
		or state == int(CombatFSM.State.PLAYER_SELECT_TARGET)
	)
	var is_enemy_turn: bool = (
		state == int(CombatFSM.State.ENEMY_AI_SELECT)
		or state == int(CombatFSM.State.SPAWN_DODGE_BOX)
		or state == int(CombatFSM.State.DODGE_REALTIME_MINIGAME)
	)

	var active_cat: CatMechInstance = (
		_party[_active_cat_index]
		if (_active_cat_index >= 0 and _active_cat_index < _party.size())
		else null
	)
	var defending_cat: CatMechInstance = (
		_party[_defending_cat_index]
		if (_defending_cat_index >= 0 and _defending_cat_index < _party.size())
		else null
	)
	var pyramid_highlight: bool = false
	var pyramid_col: Color = Color(1.0, 0.92, 0.32, 1.0)

	if _pyramid_active and not _fusion_docking_converging:
		if is_player_turn and active_cat != null and (_is_cat_in_active_fusion(active_cat) or _fusion_just_activated):
			pyramid_highlight = true
			pyramid_col = Color(1.0, 0.92, 0.32, 1.0)
		elif is_enemy_turn and defending_cat != null and (
			_is_cat_in_active_fusion(defending_cat)
			or (_fusion_controller != null and _fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY)
		):
			pyramid_highlight = true
			pyramid_col = Color(0.35, 0.92, 1.0, 0.95)
	_apply_outline_to_sprite(_pyramid_sprite, pyramid_highlight, pyramid_col)

	for i: int in range(_cat_rigs.size()):
		var rig: Dictionary = _cat_rigs[i]
		var cat: CatMechInstance = _party[i] if i < _party.size() else null
		var active_hl: bool = false
		var hl_col: Color = Color(1.0, 0.92, 0.32, 1.0)
		if cat != null and cat.is_alive() and (not (_pyramid_active and _is_cat_in_active_fusion(cat)) or _fusion_docking_converging):
			if is_player_turn and i == _active_cat_index:
				active_hl = true
				hl_col = Color(1.0, 0.92, 0.32, 1.0)
			elif is_enemy_turn and i == _defending_cat_index:
				active_hl = true
				hl_col = Color(0.35, 0.92, 1.0, 0.95)
		for key: String in ["body_spr", "arms_spr", "legs_spr"]:
			_apply_outline_to_sprite(rig.get(key, null) as Sprite2D, active_hl, hl_col)

	for j: int in range(_enemy_rigs.size()):
		var erig: Dictionary = _enemy_rigs[j]
		var en: EnemyInstance = _enemies[j] if j < _enemies.size() else null
		var b_spr: Sprite2D = erig.get("body_spr", null) as Sprite2D
		var a_spr: Sprite2D = erig.get("arms_spr", null) as Sprite2D
		var l_spr: Sprite2D = erig.get("legs_spr", null) as Sprite2D

		if en == null or not en.is_alive():
			_apply_outline_to_sprite(b_spr, false)
			_apply_outline_to_sprite(a_spr, false)
			_apply_outline_to_sprite(l_spr, false)
			continue

		if _highlight_all_enemies:
			var aoe_col: Color = Color(1.0, 0.42, 0.24, 1.0)
			_apply_outline_to_sprite(b_spr, true, aoe_col)
			_apply_outline_to_sprite(a_spr, true, aoe_col)
			_apply_outline_to_sprite(l_spr, true, aoe_col)
		elif _highlighted_enemy_index == j:
			if en.final_boss_controller != null:
				var fseg: BossColoredSegment = en.final_boss_controller.get_current_segment()
				var seg_col: Color = BossColoredSegment.color_to_godot_color(fseg.affinity_color) if fseg != null else Color(1.0, 0.35, 0.28, 1.0)
				_apply_outline_to_sprite(b_spr, true, seg_col, 1.5)
				_apply_outline_to_sprite(a_spr, true, seg_col, 1.5)
				_apply_outline_to_sprite(l_spr, true, seg_col, 1.5)
			elif en.is_modular() and _highlighted_part_slot >= 0:
				var body_on: bool = (_highlighted_part_slot == int(PartData.PartSlot.BODY))
				var arms_on: bool = (_highlighted_part_slot == int(PartData.PartSlot.ARMS))
				var legs_on: bool = (_highlighted_part_slot == int(PartData.PartSlot.LEGS))
				_apply_outline_to_sprite(b_spr, body_on, Color(1.0, 0.32, 0.28, 1.0), 1.5)
				_apply_outline_to_sprite(a_spr, arms_on, Color(1.0, 0.78, 0.24, 1.0), 1.5)
				_apply_outline_to_sprite(l_spr, legs_on, Color(0.42, 1.0, 0.48, 1.0), 1.5)
			else:
				_apply_outline_to_sprite(b_spr, true, Color(1.0, 0.35, 0.28, 1.0))
				_apply_outline_to_sprite(a_spr, true, Color(1.0, 0.35, 0.28, 1.0))
				_apply_outline_to_sprite(l_spr, true, Color(1.0, 0.35, 0.28, 1.0))
		elif is_enemy_turn and j == _active_enemy_index:
			var atk_col: Color = Color(1.0, 0.32, 0.25, 1.0)
			_apply_outline_to_sprite(b_spr, true, atk_col)
			_apply_outline_to_sprite(a_spr, true, atk_col)
			_apply_outline_to_sprite(l_spr, true, atk_col)
		else:
			_apply_outline_to_sprite(b_spr, false)
			_apply_outline_to_sprite(a_spr, false)
			_apply_outline_to_sprite(l_spr, false)

	_refresh_active_turn_ring()
	_refresh_target_reticle()


func _build_target_reticle() -> void:
	if _vfx_layer == null:
		return
	if _target_reticle != null and is_instance_valid(_target_reticle):
		_target_reticle.queue_free()
	_reticle_brackets.clear()

	_target_reticle = Node2D.new()
	_target_reticle.name = "TargetReticle"
	_target_reticle.process_mode = Node.PROCESS_MODE_PAUSABLE
	_target_reticle.z_index = 30
	_target_reticle.visible = false
	_vfx_layer.add_child(_target_reticle)

	var bracket_tex: Texture2D = CombatVFX.get_reticle_bracket_texture()
	var add_mat: CanvasItemMaterial = ShaderLibrary.get_additive_material()
	var rots: Array[float] = [0.0, PI * 0.5, PI, -PI * 0.5]
	for b_i: int in range(4):
		var br: Sprite2D = Sprite2D.new()
		br.name = "Bracket_" + str(b_i)
		br.process_mode = Node.PROCESS_MODE_PAUSABLE
		br.material = add_mat
		br.texture = bracket_tex
		br.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		br.rotation = rots[b_i]
		_target_reticle.add_child(br)
		_reticle_brackets.append(br)

	_reticle_ring = Sprite2D.new()
	_reticle_ring.name = "ReticleRing"
	_reticle_ring.process_mode = Node.PROCESS_MODE_PAUSABLE
	_reticle_ring.material = add_mat
	_reticle_ring.texture = CombatVFX.get_ring_texture()
	_reticle_ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_reticle_ring.scale = Vector2(0.55, 0.55)
	_target_reticle.add_child(_reticle_ring)

	_reticle_label = Label.new()
	_reticle_label.name = "PartTagLabel"
	_reticle_label.custom_minimum_size = Vector2(110, 14)
	_reticle_label.position = Vector2(-55, -28)
	_reticle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reticle_label.add_theme_font_size_override("font_size", 8)
	_reticle_label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.1, 1.0))
	_reticle_label.add_theme_constant_override("outline_size", 2)
	_target_reticle.add_child(_reticle_label)


func _clear_aoe_reticles() -> void:
	for ret_node: Node2D in _aoe_reticles:
		if ret_node != null and is_instance_valid(ret_node):
			ret_node.queue_free()
	_aoe_reticles.clear()


func _get_sprite_opaque_rect_info(spr: Sprite2D) -> Dictionary:
	var fallback: Dictionary = {
		"center_offset": Vector2.ZERO,
		"half_size": Vector2(18.0, 16.0)
	}
	if spr == null or spr.texture == null:
		return fallback
	var tex: Texture2D = spr.texture
	var cache_key: String = tex.resource_path
	if cache_key == "":
		cache_key = str(tex.get_rid().get_id())
	if _sprite_bounds_cache.has(cache_key):
		return _sprite_bounds_cache[cache_key] as Dictionary
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		_sprite_bounds_cache[cache_key] = fallback
		return fallback
	var used: Rect2i = img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		_sprite_bounds_cache[cache_key] = fallback
		return fallback
	var tex_w: float = float(tex.get_width())
	var tex_h: float = float(tex.get_height())
	var used_center: Vector2 = Vector2(float(used.position.x) + float(used.size.x) * 0.5, float(used.position.y) + float(used.size.y) * 0.5)
	var tex_center: Vector2 = Vector2(tex_w * 0.5, tex_h * 0.5)
	var center_off: Vector2 = used_center - tex_center
	var half_sz: Vector2 = Vector2(
		clampf(float(used.size.x) * 0.5, 12.0, 34.0),
		clampf(float(used.size.y) * 0.5, 10.0, 32.0)
	)
	var info: Dictionary = {
		"center_offset": center_off,
		"half_size": half_sz
	}
	_sprite_bounds_cache[cache_key] = info
	return info


func _get_rig_part_visual_target(rig: Dictionary, slot: int) -> Dictionary:
	var root: Node2D = rig.get("root", null) as Node2D
	var root_pos: Vector2 = root.position if (root != null and is_instance_valid(root)) else (rig.get("base_pos", Vector2.ZERO) as Vector2)
	var body_spr: Sprite2D = rig.get("body_spr", null) as Sprite2D
	var body_pos: Vector2 = body_spr.position if (body_spr != null and is_instance_valid(body_spr)) else Vector2.ZERO

	var target_spr: Sprite2D = body_spr
	var local_pos: Vector2 = root_pos + body_pos
	if slot == int(PartData.PartSlot.ARMS) and rig.get("arms_spr", null) != null:
		target_spr = rig["arms_spr"] as Sprite2D
		var aj: Marker2D = rig.get("arms_joint", null) as Marker2D
		if aj != null and is_instance_valid(aj):
			local_pos += aj.position
		if is_instance_valid(target_spr):
			local_pos += target_spr.position
	elif slot == int(PartData.PartSlot.LEGS) and rig.get("legs_spr", null) != null:
		target_spr = rig["legs_spr"] as Sprite2D
		var lj: Marker2D = rig.get("legs_joint", null) as Marker2D
		if lj != null and is_instance_valid(lj):
			local_pos += lj.position
		if is_instance_valid(target_spr):
			local_pos += target_spr.position

	var bounds: Dictionary = _get_sprite_opaque_rect_info(target_spr)
	var c_off: Vector2 = bounds.get("center_offset", Vector2.ZERO) as Vector2
	var half_sz: Vector2 = bounds.get("half_size", Vector2(18.0, 16.0)) as Vector2
	return {
		"pos": local_pos + c_off,
		"half_size": half_sz
	}


func _apply_reticle_geometry(pulse_pad: float) -> void:
	if _target_reticle == null or _reticle_brackets.size() < 4:
		return
	var hx: float = _reticle_half_size.x + 4.0 + pulse_pad
	var hy: float = _reticle_half_size.y + 4.0 + pulse_pad
	var offsets: Array[Vector2] = [
		Vector2(-hx, -hy),
		Vector2(hx, -hy),
		Vector2(hx, hy),
		Vector2(-hx, hy)
	]
	for b_i: int in range(4):
		var br: Sprite2D = _reticle_brackets[b_i]
		if br != null and is_instance_valid(br):
			br.position = offsets[b_i]
			br.modulate = _reticle_base_color
	if _reticle_ring != null and is_instance_valid(_reticle_ring):
		_reticle_ring.modulate = Color(_reticle_base_color.r, _reticle_base_color.g, _reticle_base_color.b, 0.72)
	if _reticle_label != null and is_instance_valid(_reticle_label):
		_reticle_label.position = Vector2(-55.0, -hy - 14.0)
		_reticle_label.add_theme_color_override("font_color", _reticle_base_color.lerp(Color.WHITE, 0.25))


func _refresh_active_turn_ring() -> void:
	if _active_turn_ring == null or not is_instance_valid(_active_turn_ring):
		return
	var state: int = int(_fsm.current_state) if _fsm != null else -1
	var is_player_phase: bool = (
		state == int(CombatFSM.State.PLAYER_SELECT_ACTION)
		or state == int(CombatFSM.State.PLAYER_SELECT_TARGET)
		or state == int(CombatFSM.State.QTE_ATTACK_PHASE)
		or state == int(CombatFSM.State.RESOLVE_PLAYER_DAMAGE)
	)
	var active_cat: CatMechInstance = (
		_party[_active_cat_index]
		if (_active_cat_index >= 0 and _active_cat_index < _party.size())
		else null
	)
	if not is_player_phase or active_cat == null or not active_cat.is_alive():
		_active_turn_ring.visible = false
		return

	var is_fusion_turn: bool = (
		_pyramid_active
		and (not _fusion_docking_converging)
		and (_is_cat_in_active_fusion(active_cat) or _fusion_just_activated)
	)
	if is_fusion_turn:
		var pyr_base: Vector2 = _pyramid_sprite.position if (_pyramid_sprite != null and is_instance_valid(_pyramid_sprite)) else Vector2(112, 148)
		_active_turn_ring.position = Vector2(pyr_base.x, 192.0)
		_active_turn_ring_base_scale = Vector2(1.45, 1.25)
		_active_turn_ring.visible = true
	elif _active_cat_index >= 0 and _active_cat_index < _cat_rigs.size():
		var rig: Dictionary = _cat_rigs[_active_cat_index]
		var cat_base: Vector2 = rig.get("base_pos", Vector2(112, 148)) as Vector2
		_active_turn_ring.position = cat_base + Vector2(0.0, 23.0)
		_active_turn_ring_base_scale = Vector2(1.0, 1.0)
		_active_turn_ring.visible = true
	else:
		_active_turn_ring.visible = false


func _update_active_turn_ring_animation() -> void:
	if _active_turn_ring == null or not is_instance_valid(_active_turn_ring) or not _active_turn_ring.visible:
		return
	var wave: float = 0.5 + 0.5 * sin(_idle_time * 4.4)
	_active_turn_ring.scale = _active_turn_ring_base_scale * (0.94 + wave * 0.14)
	if _active_turn_ring_outer != null and is_instance_valid(_active_turn_ring_outer):
		_active_turn_ring_outer.modulate = Color(1.0, 0.9, 0.32, 0.58 + wave * 0.34)
	if _active_turn_ring_inner != null and is_instance_valid(_active_turn_ring_inner):
		_active_turn_ring_inner.modulate = Color(0.35, 0.96, 1.0, 0.45 + (1.0 - wave) * 0.32)


func _refresh_target_reticle() -> void:
	if _target_reticle == null or not is_instance_valid(_target_reticle):
		return
	_clear_aoe_reticles()

	if _highlight_all_enemies:
		_target_reticle.visible = false
		if _vfx_layer == null:
			return
		var aoe_col: Color = Color(1.0, 0.42, 0.24, 1.0)
		var bracket_tex: Texture2D = CombatVFX.get_reticle_bracket_texture()
		var add_mat: CanvasItemMaterial = ShaderLibrary.get_additive_material()
		var rots: Array[float] = [0.0, PI * 0.5, PI, -PI * 0.5]
		for j: int in range(_enemies.size()):
			if j >= _enemy_rigs.size():
				continue
			var en: EnemyInstance = _enemies[j]
			if en == null or not en.is_alive():
				continue
			var tgt: Dictionary = _get_rig_part_visual_target(_enemy_rigs[j], int(PartData.PartSlot.BODY))
			var hsz: Vector2 = tgt["half_size"] as Vector2
			var aoe_node: Node2D = Node2D.new()
			aoe_node.name = "AoeTargetReticle_" + str(j)
			aoe_node.process_mode = Node.PROCESS_MODE_PAUSABLE
			aoe_node.z_index = 30
			aoe_node.position = tgt["pos"] as Vector2
			var hx: float = hsz.x + 4.0
			var hy: float = hsz.y + 4.0
			var offs: Array[Vector2] = [Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)]
			for b_i: int in range(4):
				var br: Sprite2D = Sprite2D.new()
				br.process_mode = Node.PROCESS_MODE_PAUSABLE
				br.material = add_mat
				br.texture = bracket_tex
				br.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				br.rotation = rots[b_i]
				br.position = offs[b_i]
				br.modulate = aoe_col
				aoe_node.add_child(br)
			_vfx_layer.add_child(aoe_node)
			_aoe_reticles.append(aoe_node)
		return

	if _highlighted_enemy_index < 0 or _highlighted_enemy_index >= _enemies.size() or _highlighted_enemy_index >= _enemy_rigs.size():
		_target_reticle.visible = false
		return
	var target_en: EnemyInstance = _enemies[_highlighted_enemy_index]
	if target_en == null or not target_en.is_alive():
		_target_reticle.visible = false
		return

	var target_info: Dictionary = _get_rig_part_visual_target(_enemy_rigs[_highlighted_enemy_index], _highlighted_part_slot)
	_target_reticle.position = target_info["pos"] as Vector2
	_reticle_half_size = target_info["half_size"] as Vector2

	var tag_text: String = "ЦЕЛЬ"
	_reticle_base_color = Color(1.0, 0.35, 0.28, 1.0)
	if target_en.final_boss_controller != null:
		var spec: Dictionary = target_en.final_boss_controller.get_phase_visual_spec()
		_reticle_base_color = spec["color"] as Color
		tag_text = "ФАЗА " + str(spec["phase"]) + ": " + String(spec["short_tag"])
	elif target_en.is_modular() and _highlighted_part_slot >= 0:
		match _highlighted_part_slot:
			int(PartData.PartSlot.BODY):
				_reticle_base_color = Color(1.0, 0.32, 0.28, 1.0)
				tag_text = "КОРПУС"
			int(PartData.PartSlot.ARMS):
				_reticle_base_color = Color(1.0, 0.78, 0.24, 1.0)
				tag_text = "ОРУЖИЕ"
			int(PartData.PartSlot.LEGS):
				_reticle_base_color = Color(0.42, 1.0, 0.48, 1.0)
				tag_text = "ШАССИ"

	if _reticle_label != null and is_instance_valid(_reticle_label):
		_reticle_label.text = tag_text
	_target_reticle.visible = true
	_apply_reticle_geometry(0.0)


func _update_target_reticle_animation() -> void:
	if _target_reticle != null and is_instance_valid(_target_reticle) and _target_reticle.visible:
		if _highlighted_enemy_index >= 0 and _highlighted_enemy_index < _enemy_rigs.size():
			var live_tgt: Dictionary = _get_rig_part_visual_target(_enemy_rigs[_highlighted_enemy_index], _highlighted_part_slot)
			_target_reticle.position = live_tgt["pos"] as Vector2
		var pulse_pad: float = sin(_idle_time * 7.0) * 2.5
		_apply_reticle_geometry(pulse_pad)
		if _reticle_ring != null and is_instance_valid(_reticle_ring):
			_reticle_ring.rotation = _idle_time * 2.2
	for aoe_n: Node2D in _aoe_reticles:
		if aoe_n != null and is_instance_valid(aoe_n):
			var sc: float = 1.0 + sin(_idle_time * 6.5) * 0.08
			aoe_n.scale = Vector2(sc, sc)


func _spawn_additive_laser_beam(
	from_pos: Vector2,
	to_pos: Vector2,
	beam_color: Color = Color(0.35, 0.96, 1.0, 0.95),
	is_crit: bool = false
) -> Node2D:
	var holder: Node2D = Node2D.new()
	holder.name = "AdditiveLaserBeam"
	holder.z_index = 22
	add_child(holder)

	var delta_vec: Vector2 = to_pos - from_pos
	var dist: float = maxf(8.0, delta_vec.length())
	var ang: float = delta_vec.angle()

	var muzzle: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_ORB_TEX_PATH,
		beam_color,
		from_pos,
		Vector2.ONE * (0.95 if is_crit else 0.7),
		"MuzzleFlare"
	)
	holder.add_child(muzzle)

	var beam: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEAM_TEX_PATH,
		beam_color,
		(from_pos + to_pos) * 0.5,
		Vector2(dist / 42.0, 1.35 if is_crit else 0.95),
		"BeamGlow"
	)
	beam.rotation = ang
	holder.add_child(beam)

	var impact: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_ORB_TEX_PATH,
		beam_color,
		to_pos,
		Vector2.ONE * (1.25 if is_crit else 0.9),
		"ImpactFlare"
	)
	holder.add_child(impact)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(beam, "scale:y", 0.2, 0.22)
	tw.finished.connect(holder.queue_free)
	return holder

func _spawn_cat_rigs() -> void:
	for child: Node in _cats_stage.get_children():
		child.queue_free()
	_cat_rigs.clear()

	_active_turn_ring = Node2D.new()
	_active_turn_ring.name = "ActiveTurnGroundRing"
	_active_turn_ring.process_mode = Node.PROCESS_MODE_PAUSABLE
	_active_turn_ring.z_index = -1
	_active_turn_ring.visible = false
	_cats_stage.add_child(_active_turn_ring)

	var ring_tex: Texture2D = CombatVFX.get_ground_ring_texture()
	var ring_mat: CanvasItemMaterial = ShaderLibrary.get_additive_material()
	_active_turn_ring_outer = Sprite2D.new()
	_active_turn_ring_outer.name = "OuterRing"
	_active_turn_ring_outer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_active_turn_ring_outer.material = ring_mat
	_active_turn_ring_outer.texture = ring_tex
	_active_turn_ring_outer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_active_turn_ring_outer.modulate = Color(1.0, 0.9, 0.32, 0.9)
	_active_turn_ring.add_child(_active_turn_ring_outer)

	_active_turn_ring_inner = Sprite2D.new()
	_active_turn_ring_inner.name = "InnerRing"
	_active_turn_ring_inner.process_mode = Node.PROCESS_MODE_PAUSABLE
	_active_turn_ring_inner.material = ring_mat
	_active_turn_ring_inner.texture = ring_tex
	_active_turn_ring_inner.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_active_turn_ring_inner.scale = Vector2(0.72, 0.72)
	_active_turn_ring_inner.modulate = Color(0.35, 0.96, 1.0, 0.7)
	_active_turn_ring.add_child(_active_turn_ring_inner)

	var positions: Array[Vector2] = [
		Vector2(62, 118),
		Vector2(138, 134),
		Vector2(74, 186),
		Vector2(152, 196)
	]

	for i: int in range(_party.size()):
		var cat: CatMechInstance = _party[i]
		var root: Node2D = Node2D.new()
		root.name = "CatRig_" + cat.cat_id
		root.position = positions[i % positions.size()]
		_cats_stage.add_child(root)

		var idle_style: StringName = &"standard"
		var shadow_alpha: float = 0.62
		var legs_pid: StringName = cat.legs_part.data.part_id if (cat.legs_part != null and cat.legs_part.data != null) else &""
		if cat.cat_id == &"COCK" or legs_pid == &"cock_legs":
			idle_style = &"hover"
			shadow_alpha = 0.52
		elif cat.cat_id == &"MULE" or legs_pid == &"mule_legs" or legs_pid == &"titan_legs":
			idle_style = &"treads"

		var shadow_scale: Vector2 = Vector2(0.88, 0.72)
		var shadow_spr: Sprite2D = CombatVFX.create_contact_shadow(Vector2(0, 23), shadow_scale, shadow_alpha)
		root.add_child(shadow_spr)

		# Спрайт Корпуса (Body) - центральный опорный узел
		var body_spr: Sprite2D = Sprite2D.new()
		body_spr.name = "BodySprite"
		body_spr.position = Vector2(0, -4)
		if cat.body_part != null and cat.body_part.data != null and ResourceLoader.exists(cat.body_part.data.texture_path):
			body_spr.texture = load(cat.body_part.data.texture_path) as Texture2D
		root.add_child(body_spr)
		var body_pid: StringName = cat.body_part.data.part_id if (cat.body_part != null and cat.body_part.data != null) else &""
		var eye_glows: Array[Sprite2D] = ShaderLibrary.attach_eye_glows(
			body_spr,
			ShaderLibrary.get_cat_eye_glow_specs(body_pid, cat.cat_id)
		)

		# Точки сочленений Marker2D на спрайте Корпуса (ADR-001 Section 4, Issue #11)
		var arms_joint_pos: Vector2 = Vector2(2, 2)
		var legs_joint_pos: Vector2 = Vector2(0, 16)
		if cat.body_part != null and cat.body_part.data != null:
			arms_joint_pos = cat.body_part.data.arms_joint_offset
			legs_joint_pos = cat.body_part.data.legs_joint_offset

		var arms_joint: Marker2D = Marker2D.new()
		arms_joint.name = "ArmsJoint"
		arms_joint.position = arms_joint_pos
		body_spr.add_child(arms_joint)

		var arms_spr: Sprite2D = Sprite2D.new()
		arms_spr.name = "ArmsSprite"
		if cat.arms_part != null and cat.arms_part.data != null and ResourceLoader.exists(cat.arms_part.data.texture_path):
			arms_spr.texture = load(cat.arms_part.data.texture_path) as Texture2D
		arms_joint.add_child(arms_spr)

		var legs_joint: Marker2D = Marker2D.new()
		legs_joint.name = "LegsJoint"
		legs_joint.position = legs_joint_pos
		body_spr.add_child(legs_joint)

		var legs_spr: Sprite2D = Sprite2D.new()
		legs_spr.name = "LegsSprite"
		legs_spr.show_behind_parent = true
		if cat.legs_part != null and cat.legs_part.data != null and ResourceLoader.exists(cat.legs_part.data.texture_path):
			legs_spr.texture = load(cat.legs_part.data.texture_path) as Texture2D
		legs_joint.add_child(legs_spr)

		# Партиклы повреждений (CPUParticles2D) для Корпуса, Рук и Ног
		var body_smoke: CPUParticles2D = _create_smoke_particles()
		body_smoke.name = "BodySmoke"
		body_smoke.position = Vector2(0, -2)
		body_spr.add_child(body_smoke)

		var body_sparks: CPUParticles2D = _create_sparks_particles()
		body_sparks.name = "BodySparks"
		body_sparks.position = Vector2(0, -2)
		body_spr.add_child(body_sparks)

		var arms_smoke: CPUParticles2D = _create_smoke_particles()
		arms_smoke.name = "ArmsSmoke"
		arms_smoke.position = Vector2(4, 0)
		arms_joint.add_child(arms_smoke)

		var arms_sparks: CPUParticles2D = _create_sparks_particles()
		arms_sparks.name = "ArmsSparks"
		arms_sparks.position = Vector2(4, 0)
		arms_joint.add_child(arms_sparks)

		var legs_smoke: CPUParticles2D = _create_smoke_particles()
		legs_smoke.name = "LegsSmoke"
		legs_smoke.position = Vector2(0, 4)
		legs_joint.add_child(legs_smoke)

		var legs_sparks: CPUParticles2D = _create_sparks_particles()
		legs_sparks.name = "LegsSparks"
		legs_sparks.position = Vector2(0, 4)
		legs_joint.add_child(legs_sparks)

		var name_lbl: Label = Label.new()
		name_lbl.position = Vector2(-36, -32)
		name_lbl.size = Vector2(72, 14)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
		name_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.12, 1.0))
		name_lbl.add_theme_constant_override("outline_size", 2)
		name_lbl.text = cat.display_name
		name_lbl.add_theme_font_size_override("font_size", 8)
		root.add_child(name_lbl)

		_cat_rigs.append({
			"root": root,
			"base_pos": positions[i % positions.size()],
			"shadow_spr": shadow_spr,
			"shadow_base_scale": shadow_scale,
			"shadow_base_alpha": shadow_alpha,
			"idle_style": idle_style,
			"phase": float(i) * 1.37 + 0.35,
			"body_base_pos": body_spr.position,
			"arms_base_pos": arms_joint.position,
			"legs_base_pos": legs_joint.position,
			"electric_arc_timer": _rng.randf_range(0.45, 1.1),
			"body_spr": body_spr,
			"arms_joint": arms_joint,
			"arms_spr": arms_spr,
			"legs_joint": legs_joint,
			"legs_spr": legs_spr,
			"body_smoke": body_smoke,
			"body_sparks": body_sparks,
			"arms_smoke": arms_smoke,
			"arms_sparks": arms_sparks,
			"legs_smoke": legs_smoke,
			"legs_sparks": legs_sparks,
			"eye_glows": eye_glows,
			"label": name_lbl
		})

	# Спрайт Пирамиды Бремена (скрыт по умолчанию)
	_pyramid_sprite = Sprite2D.new()
	_pyramid_sprite.position = Vector2(112, 148)
	_pyramid_sprite.texture = load("res://assets/sprites/cats/bremen_pyramid.png") as Texture2D
	_pyramid_sprite.visible = false
	_pyramid_shadow = CombatVFX.create_contact_shadow(Vector2(0, 44), Vector2(1.45, 1.05), 0.65)
	_pyramid_shadow.show_behind_parent = true
	_pyramid_sprite.add_child(_pyramid_shadow)
	var pyr_glow: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_ORB_TEX_PATH,
		Color(0.35, 0.95, 1.0, 0.65),
		Vector2(0, -14),
		Vector2(0.85, 0.85),
		"PyramidCoreGlow"
	)
	_pyramid_sprite.add_child(pyr_glow)
	_cats_stage.add_child(_pyramid_sprite)

func _spawn_enemy_rigs() -> void:
	for child: Node in _enemies_stage.get_children():
		child.queue_free()
	_enemy_rigs.clear()

	var positions: Array[Vector2] = [
		Vector2(455, 132),
		Vector2(548, 152),
		Vector2(485, 198)
	]

	for i: int in range(_enemies.size()):
		var en: EnemyInstance = _enemies[i]
		var root: Node2D = Node2D.new()
		root.name = "EnemyRig_" + str(i)
		root.position = positions[i % positions.size()]
		_enemies_stage.add_child(root)

		var en_prefix: String = en.data.sprite_prefix if en.data != null else ""
		var e_idle_style: StringName = &"standard"
		var e_shadow_pos: Vector2 = Vector2(0, 22)
		var e_shadow_scale: Vector2 = Vector2(1.0, 0.75)
		var e_shadow_alpha: float = 0.62
		if en.data != null and en.data.is_boss:
			e_idle_style = &"boss_levitate"
			e_shadow_pos = Vector2(0, 39 if (en_prefix == "boss_satellite" or en.data.enemy_id == &"boss_censor") else 36)
			e_shadow_scale = Vector2(1.85, 1.25)
			e_shadow_alpha = 0.66
		elif en.is_modular():
			e_idle_style = &"standard"
			e_shadow_pos = Vector2(0, 30)
			e_shadow_scale = Vector2(1.35, 0.95)
		elif en_prefix == "scrap_drone" or en_prefix == "spectre_drone" or en_prefix == "core_sentinel":
			e_idle_style = &"drone_hover"
			e_shadow_pos = Vector2(0, 24)
			e_shadow_scale = Vector2(0.92, 0.72)
			e_shadow_alpha = 0.52

		var e_shadow_spr: Sprite2D = CombatVFX.create_contact_shadow(e_shadow_pos, e_shadow_scale, e_shadow_alpha)
		root.add_child(e_shadow_spr)

		var body_spr: Sprite2D = Sprite2D.new()
		body_spr.name = "BodySprite"
		root.add_child(body_spr)

		var arms_joint: Marker2D = null
		var arms_spr: Sprite2D = null
		var legs_joint: Marker2D = null
		var legs_spr: Sprite2D = null

		var body_smoke: CPUParticles2D = _create_smoke_particles()
		body_smoke.name = "BodySmoke"
		body_spr.add_child(body_smoke)

		var body_sparks: CPUParticles2D = _create_sparks_particles()
		body_sparks.name = "BodySparks"
		body_sparks.position = Vector2(0, -2)
		body_spr.add_child(body_sparks)

		var arms_smoke: CPUParticles2D = null
		var arms_sparks: CPUParticles2D = null
		var legs_smoke: CPUParticles2D = null
		var legs_sparks: CPUParticles2D = null

		if en.is_modular():
			arms_joint = Marker2D.new()
			arms_joint.name = "ArmsJoint"
			arms_joint.position = Vector2(-2, 2)
			body_spr.add_child(arms_joint)

			arms_spr = Sprite2D.new()
			arms_spr.name = "ArmsSprite"
			arms_joint.add_child(arms_spr)

			legs_joint = Marker2D.new()
			legs_joint.name = "LegsJoint"
			legs_joint.position = Vector2(0, 16)
			body_spr.add_child(legs_joint)

			legs_spr = Sprite2D.new()
			legs_spr.name = "LegsSprite"
			legs_spr.show_behind_parent = true
			legs_joint.add_child(legs_spr)

			arms_smoke = _create_smoke_particles()
			arms_smoke.name = "ArmsSmoke"
			arms_joint.add_child(arms_smoke)

			arms_sparks = _create_sparks_particles()
			arms_sparks.name = "ArmsSparks"
			arms_joint.add_child(arms_sparks)

			legs_smoke = _create_smoke_particles()
			legs_smoke.name = "LegsSmoke"
			legs_joint.add_child(legs_smoke)

			legs_sparks = _create_sparks_particles()
			legs_sparks.name = "LegsSparks"
			legs_joint.add_child(legs_sparks)

			var pfx: String = "res://assets/sprites/enemies/" + en.data.sprite_prefix
			if ResourceLoader.exists(pfx + "_legs.png"):
				legs_spr.texture = load(pfx + "_legs.png") as Texture2D
			if ResourceLoader.exists(pfx + "_body.png"):
				body_spr.texture = load(pfx + "_body.png") as Texture2D
			if ResourceLoader.exists(pfx + "_arms.png"):
				arms_spr.texture = load(pfx + "_arms.png") as Texture2D
		else:
			var sp_path: String = "res://assets/sprites/enemies/" + en.data.sprite_prefix + ".png"
			if ResourceLoader.exists(sp_path):
				body_spr.texture = load(sp_path) as Texture2D

		var en_eye_glows: Array[Sprite2D] = ShaderLibrary.attach_eye_glows(
			body_spr,
			ShaderLibrary.get_enemy_eye_glow_specs(en_prefix)
		)

		var info_lbl: Label = Label.new()
		info_lbl.position = Vector2(-52, -48)
		info_lbl.size = Vector2(104, 20)
		info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.12, 1.0))
		info_lbl.add_theme_constant_override("outline_size", 2)
		info_lbl.add_theme_font_size_override("font_size", 8)
		root.add_child(info_lbl)

		var boss_aura_dict: Dictionary = {}
		if en.final_boss_controller != null:
			boss_aura_dict = _build_final_boss_aura(root, en.final_boss_controller)

		_enemy_rigs.append({
			"root": root,
			"base_pos": positions[i % positions.size()],
			"shadow_spr": e_shadow_spr,
			"shadow_base_scale": e_shadow_scale,
			"shadow_base_alpha": e_shadow_alpha,
			"idle_style": e_idle_style,
			"phase": float(i) * 1.61 + 0.75,
			"body_base_pos": body_spr.position,
			"arms_base_pos": arms_joint.position if arms_joint != null else Vector2(-2, 2),
			"legs_base_pos": legs_joint.position if legs_joint != null else Vector2(0, 16),
			"electric_arc_timer": _rng.randf_range(0.45, 1.1),
			"body_spr": body_spr,
			"arms_joint": arms_joint,
			"arms_spr": arms_spr,
			"legs_joint": legs_joint,
			"legs_spr": legs_spr,
			"body_smoke": body_smoke,
			"body_sparks": body_sparks,
			"arms_smoke": arms_smoke,
			"arms_sparks": arms_sparks,
			"legs_smoke": legs_smoke,
			"legs_sparks": legs_sparks,
			"eye_glows": en_eye_glows,
			"boss_aura": boss_aura_dict,
			"label": info_lbl
		})
		if en.final_boss_controller != null:
			_sync_final_boss_phase_visuals(i)


func _build_final_boss_aura(root: Node2D, fbc: FinalBossController) -> Dictionary:
	var spec: Dictionary = fbc.get_phase_visual_spec()
	var phase_col: Color = spec["color"] as Color
	var add_mat: CanvasItemMaterial = ShaderLibrary.get_additive_material()

	var aura_root: Node2D = Node2D.new()
	aura_root.name = "FinalBossPhaseAura"
	aura_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(aura_root)

	var aura_glow: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEACON_TEX_PATH,
		Color(phase_col.r, phase_col.g, phase_col.b, 0.52),
		Vector2.ZERO,
		Vector2(1.55, 1.55),
		"AuraGlow"
	)
	aura_glow.process_mode = Node.PROCESS_MODE_PAUSABLE
	aura_glow.z_index = -1
	aura_root.add_child(aura_glow)

	var shield_bubble: Sprite2D = Sprite2D.new()
	shield_bubble.name = "ShieldBubble"
	shield_bubble.process_mode = Node.PROCESS_MODE_PAUSABLE
	shield_bubble.material = add_mat
	shield_bubble.texture = CombatVFX.get_boss_shield_texture()
	shield_bubble.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shield_bubble.modulate = Color(phase_col.r, phase_col.g, phase_col.b, 0.65)
	shield_bubble.z_index = 6
	aura_root.add_child(shield_bubble)

	var shield_ring: Sprite2D = Sprite2D.new()
	shield_ring.name = "ShieldOrbitRing"
	shield_ring.process_mode = Node.PROCESS_MODE_PAUSABLE
	shield_ring.material = add_mat
	shield_ring.texture = CombatVFX.get_ring_texture()
	shield_ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shield_ring.scale = Vector2(2.6, 2.6)
	shield_ring.modulate = Color(phase_col.r, phase_col.g, phase_col.b, 0.55)
	shield_ring.z_index = 5
	aura_root.add_child(shield_ring)

	var orb_positions: Array[Vector2] = [
		Vector2(-44, -24),
		Vector2(-42, 22),
		Vector2(44, -24),
		Vector2(42, 22)
	]
	var orb_colors: Array[Color] = [
		BossColoredSegment.color_to_godot_color(BossColoredSegment.AffinityColor.BLUE),
		BossColoredSegment.color_to_godot_color(BossColoredSegment.AffinityColor.RED),
		BossColoredSegment.color_to_godot_color(BossColoredSegment.AffinityColor.YELLOW),
		BossColoredSegment.color_to_godot_color(BossColoredSegment.AffinityColor.GREEN)
	]
	var orbs: Array[Sprite2D] = []
	for p_i: int in range(4):
		var orb: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
			ShaderLibrary.GLOW_SMALL_TEX_PATH,
			orb_colors[p_i],
			orb_positions[p_i],
			Vector2(0.85, 0.85),
			"ResonatorOrb_" + str(p_i + 1)
		)
		orb.process_mode = Node.PROCESS_MODE_PAUSABLE
		orb.z_index = 7
		aura_root.add_child(orb)
		orbs.append(orb)

	return {
		"aura_root": aura_root,
		"aura_glow": aura_glow,
		"shield_bubble": shield_bubble,
		"shield_ring": shield_ring,
		"orbs": orbs,
		"orb_base_positions": orb_positions,
		"orb_colors": orb_colors
	}


func _sync_final_boss_phase_visuals(enemy_idx: int) -> void:
	if enemy_idx < 0 or enemy_idx >= _enemies.size() or enemy_idx >= _enemy_rigs.size():
		return
	var en: EnemyInstance = _enemies[enemy_idx]
	if en == null or en.final_boss_controller == null:
		return
	var erig: Dictionary = _enemy_rigs[enemy_idx]
	var aura: Dictionary = erig.get("boss_aura", {}) as Dictionary
	if aura.is_empty():
		return

	var spec: Dictionary = en.final_boss_controller.get_phase_visual_spec()
	var cur_phase: int = int(spec["phase"])
	var phase_col: Color = spec["color"] as Color
	var accent_col: Color = spec["accent_color"] as Color
	var shield_on: bool = bool(spec["shield_active"]) and en.is_alive()

	var aura_glow: Sprite2D = aura.get("aura_glow", null) as Sprite2D
	if aura_glow != null and is_instance_valid(aura_glow):
		aura_glow.visible = en.is_alive()
		aura_glow.modulate = Color(phase_col.r, phase_col.g, phase_col.b, 0.56)

	var shield_bubble: Sprite2D = aura.get("shield_bubble", null) as Sprite2D
	if shield_bubble != null and is_instance_valid(shield_bubble):
		shield_bubble.visible = shield_on
		shield_bubble.modulate = Color(phase_col.r, phase_col.g, phase_col.b, 0.68)

	var shield_ring: Sprite2D = aura.get("shield_ring", null) as Sprite2D
	if shield_ring != null and is_instance_valid(shield_ring):
		shield_ring.visible = shield_on
		shield_ring.modulate = Color(accent_col.r, accent_col.g, accent_col.b, 0.58)

	var eye_glows: Array = erig.get("eye_glows", []) as Array
	for eg: Variant in eye_glows:
		if eg is Sprite2D and is_instance_valid(eg):
			(eg as Sprite2D).modulate = Color(accent_col.r, accent_col.g, accent_col.b, 0.78)

	var orbs: Array = aura.get("orbs", []) as Array
	var orb_cols: Array = aura.get("orb_colors", []) as Array
	for o_i: int in range(orbs.size()):
		var orb: Sprite2D = orbs[o_i] as Sprite2D
		if orb == null or not is_instance_valid(orb):
			continue
		var p_num: int = o_i + 1
		var base_c: Color = orb_cols[o_i] as Color if o_i < orb_cols.size() else phase_col
		if not en.is_alive() or en.final_boss_controller.is_finisher_ready:
			orb.modulate = Color(base_c.r, base_c.g, base_c.b, 0.14)
			orb.scale = Vector2(0.65, 0.65)
		elif p_num < cur_phase:
			orb.modulate = Color(base_c.r, base_c.g, base_c.b, 0.12)
			orb.scale = Vector2(0.55, 0.55)
		elif p_num == cur_phase:
			orb.modulate = Color(base_c.r, base_c.g, base_c.b, 1.0)
			orb.scale = Vector2(1.25, 1.25)
		else:
			orb.modulate = Color(base_c.r, base_c.g, base_c.b, 0.4)
			orb.scale = Vector2(0.75, 0.75)

	var info_lbl: Label = erig.get("label", null) as Label
	if info_lbl != null and is_instance_valid(info_lbl):
		info_lbl.add_theme_color_override("font_color", accent_col)


func _update_final_boss_aura_animations() -> void:
	for j: int in range(_enemy_rigs.size()):
		if j >= _enemies.size():
			continue
		var en: EnemyInstance = _enemies[j]
		if en == null or en.final_boss_controller == null or not en.is_alive():
			continue
		var erig: Dictionary = _enemy_rigs[j]
		var aura: Dictionary = erig.get("boss_aura", {}) as Dictionary
		if aura.is_empty():
			continue
		var spec: Dictionary = en.final_boss_controller.get_phase_visual_spec()
		var pulse_spd: float = float(spec.get("aura_pulse_speed", 2.8))
		var cur_phase: int = int(spec.get("phase", 1))
		var pulse: float = 0.5 + 0.5 * sin(_idle_time * pulse_spd)

		var aura_glow: Sprite2D = aura.get("aura_glow", null) as Sprite2D
		if aura_glow != null and is_instance_valid(aura_glow) and aura_glow.visible:
			var sc: float = 1.48 + pulse * 0.24
			aura_glow.scale = Vector2(sc, sc)
			aura_glow.modulate.a = 0.42 + pulse * 0.26

		var shield_bubble: Sprite2D = aura.get("shield_bubble", null) as Sprite2D
		if shield_bubble != null and is_instance_valid(shield_bubble) and shield_bubble.visible:
			shield_bubble.modulate.a = 0.52 + pulse * 0.24
			shield_bubble.rotation = sin(_idle_time * 1.1) * 0.05

		var shield_ring: Sprite2D = aura.get("shield_ring", null) as Sprite2D
		if shield_ring != null and is_instance_valid(shield_ring) and shield_ring.visible:
			shield_ring.rotation = _idle_time * 0.9

		var orbs: Array = aura.get("orbs", []) as Array
		var orb_bases: Array = aura.get("orb_base_positions", []) as Array
		for o_i: int in range(orbs.size()):
			var orb: Sprite2D = orbs[o_i] as Sprite2D
			if orb == null or not is_instance_valid(orb) or o_i >= orb_bases.size():
				continue
			var base_p: Vector2 = orb_bases[o_i] as Vector2
			orb.position = base_p + Vector2(0.0, sin(_idle_time * 2.8 + float(o_i) * 1.3) * 2.5)
			if o_i + 1 == cur_phase and not en.final_boss_controller.is_finisher_ready:
				var o_sc: float = 1.18 + pulse * 0.26
				orb.scale = Vector2(o_sc, o_sc)


func _play_final_boss_phase_transition_vfx(enemy_idx: int, prev_phase: int, new_phase: int) -> void:
	if enemy_idx < 0 or enemy_idx >= _enemies.size() or enemy_idx >= _enemy_rigs.size():
		return
	var en: EnemyInstance = _enemies[enemy_idx]
	if en == null or en.final_boss_controller == null:
		return
	var erig: Dictionary = _enemy_rigs[enemy_idx]
	var epos: Vector2 = (erig["root"] as Node2D).position
	var body_spr: Sprite2D = erig.get("body_spr", null) as Sprite2D
	var vfx_spec: Dictionary = en.final_boss_controller.get_phase_transition_vfx(prev_phase, new_phase)
	var shatter_col: Color = vfx_spec["shatter_color"] as Color
	var new_col: Color = vfx_spec["new_phase_color"] as Color
	var shard_count: int = int(vfx_spec["shard_count"])
	var vfx_parent: Node = _vfx_layer if _vfx_layer != null else self

	CombatVFX.spawn_boss_shield_shatter(vfx_parent, epos, shatter_col, new_col, shard_count)
	if body_spr != null:
		_play_sprite_hit_flash(body_spr, Color.WHITE, 0.08, float(vfx_spec["flash_duration"]))
	_trigger_screenshake(float(vfx_spec["screenshake_amplitude"]), float(vfx_spec["screenshake_duration"]))
	trigger_hitstop(float(vfx_spec["hitstop_sec"]))
	_sync_final_boss_phase_visuals(enemy_idx)


func _play_final_boss_immune_interference_vfx(enemy_idx: int) -> void:
	if enemy_idx < 0 or enemy_idx >= _enemies.size() or enemy_idx >= _enemy_rigs.size():
		return
	var en: EnemyInstance = _enemies[enemy_idx]
	if en == null or en.final_boss_controller == null:
		return
	var erig: Dictionary = _enemy_rigs[enemy_idx]
	var epos: Vector2 = (erig["root"] as Node2D).position
	var vfx_spec: Dictionary = en.final_boss_controller.get_immune_interference_vfx()
	var vfx_parent: Node = _vfx_layer if _vfx_layer != null else self

	_play_rig_glitch(erig, float(vfx_spec["glitch_intensity"]), float(vfx_spec["glitch_duration"]))
	CombatVFX.spawn_radio_interference_wave(
		vfx_parent,
		epos,
		vfx_spec["phase_color"] as Color,
		vfx_spec["interference_color"] as Color,
		int(vfx_spec["wave_rings"]),
		int(vfx_spec["scanline_bars"])
	)
	var aura: Dictionary = erig.get("boss_aura", {}) as Dictionary
	var shield_bubble: Sprite2D = aura.get("shield_bubble", null) as Sprite2D
	if shield_bubble != null and is_instance_valid(shield_bubble) and shield_bubble.visible:
		shield_bubble.scale = Vector2(1.18, 1.18)
		var sh_tw: Tween = shield_bubble.create_tween()
		sh_tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
		sh_tw.tween_property(shield_bubble, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_trigger_screenshake(float(vfx_spec["screenshake_amplitude"]), float(vfx_spec["screenshake_duration"]))

func _refresh_hud() -> void:
	_sync_bar.value = SaveManager.sync_gauge

	# Обновляем визуальное состояние модульных спрайтов и партиклов котов
	for i: int in range(_party.size()):
		if i >= _cat_rigs.size():
			continue
		var cat: CatMechInstance = _party[i]
		var rig: Dictionary = _cat_rigs[i]
		var root: Node2D = rig["root"] as Node2D
		var is_participating: bool = _pyramid_active and (_fusion_participating_ids.is_empty() or _fusion_participating_ids.has(cat.cat_id))
		root.visible = ((not is_participating) or _fusion_docking_converging) and cat.is_alive()

		var b_spr: Sprite2D = rig["body_spr"] as Sprite2D
		var a_spr: Sprite2D = rig["arms_spr"] as Sprite2D
		var l_spr: Sprite2D = rig["legs_spr"] as Sprite2D
		b_spr.modulate = Color(0.35, 0.35, 0.35) if cat.body_part.is_broken() else Color(1, 1, 1)
		a_spr.modulate = Color(0.4, 0.2, 0.2, 0.65) if cat.arms_part.is_broken() else Color(1, 1, 1)
		l_spr.modulate = Color(0.4, 0.2, 0.2, 0.65) if cat.legs_part.is_broken() else Color(1, 1, 1)

		# Партиклы дыма и искр при HP детали ниже 25% или ее поломке (Issue #11)
		var cat_is_alive: bool = cat.is_alive() and ((not is_participating) or _fusion_docking_converging)
		var b_crit: bool = cat_is_alive and (cat.body_part.is_broken() or float(cat.body_part.current_hp) <= float(cat.body_part.get_max_hp()) * 0.25)
		var a_crit: bool = cat_is_alive and (cat.arms_part.is_broken() or float(cat.arms_part.current_hp) <= float(cat.arms_part.get_max_hp()) * 0.25)
		var l_crit: bool = cat_is_alive and (cat.legs_part.is_broken() or float(cat.legs_part.current_hp) <= float(cat.legs_part.get_max_hp()) * 0.25)

		(rig["body_smoke"] as CPUParticles2D).emitting = b_crit
		(rig["body_sparks"] as CPUParticles2D).emitting = b_crit
		(rig["arms_smoke"] as CPUParticles2D).emitting = a_crit
		(rig["arms_sparks"] as CPUParticles2D).emitting = a_crit
		(rig["legs_smoke"] as CPUParticles2D).emitting = l_crit
		(rig["legs_sparks"] as CPUParticles2D).emitting = l_crit
		var cat_glows: Array = rig.get("eye_glows", []) as Array
		for eg: Variant in cat_glows:
			if eg is Sprite2D and is_instance_valid(eg):
				(eg as Sprite2D).visible = cat_is_alive and not cat.body_part.is_broken()

	_pyramid_sprite.visible = _pyramid_active and (not _fusion_docking_converging)

	# Обновляем спрайты, подписи и партиклы врагов
	for j: int in range(_enemies.size()):
		if j >= _enemy_rigs.size():
			continue
		var en: EnemyInstance = _enemies[j]
		var erig: Dictionary = _enemy_rigs[j]
		var eroot: Node2D = erig.get("root", null) as Node2D
		if eroot != null:
			eroot.visible = en.is_alive()

		var en_is_alive: bool = en.is_alive()
		var en_glows: Array = erig.get("eye_glows", []) as Array
		for e_eg: Variant in en_glows:
			if e_eg is Sprite2D and is_instance_valid(e_eg):
				(e_eg as Sprite2D).visible = en_is_alive
		if en.is_modular():
			var eb: PartInstance = en.body_part
			var ea: PartInstance = en.arms_part
			var el: PartInstance = en.legs_part
			var eb_crit: bool = en_is_alive and (eb.is_broken() or float(eb.current_hp) <= float(eb.get_max_hp()) * 0.25)
			var ea_crit: bool = en_is_alive and (ea.is_broken() or float(ea.current_hp) <= float(ea.get_max_hp()) * 0.25)
			var el_crit: bool = en_is_alive and (el.is_broken() or float(el.current_hp) <= float(el.get_max_hp()) * 0.25)

			(erig["body_smoke"] as CPUParticles2D).emitting = eb_crit
			(erig["body_sparks"] as CPUParticles2D).emitting = eb_crit
			if erig.get("arms_smoke") != null:
				(erig["arms_smoke"] as CPUParticles2D).emitting = ea_crit
				(erig["arms_sparks"] as CPUParticles2D).emitting = ea_crit
			if erig.get("legs_smoke") != null:
				(erig["legs_smoke"] as CPUParticles2D).emitting = el_crit
				(erig["legs_sparks"] as CPUParticles2D).emitting = el_crit
		else:
			var non_crit: bool = en_is_alive and (float(en.current_hp) <= float(en.data.max_hp) * 0.25)
			(erig["body_smoke"] as CPUParticles2D).emitting = non_crit
			(erig["body_sparks"] as CPUParticles2D).emitting = non_crit

		if not en.is_alive():
			continue

		var status_tags: String = ""
		if en.marked:
			status_tags += " [МЕТКА]"
		if en.bleed_stacks > 0:
			status_tags += " [МАСЛО:" + str(en.bleed_stacks) + "]"
		if en.stunned:
			status_tags += " [ОГЛУШ]"

		var elbl: Label = erig["label"] as Label
		if en.final_boss_controller != null:
			var fbc: FinalBossController = en.final_boss_controller
			var fseg: BossColoredSegment = fbc.get_current_segment()
			var phase_num: int = int(fbc.current_phase)
			var seg_hp: int = fbc.get_current_hp()
			var seg_max: int = fbc.get_current_max_hp()
			var sh_tag: String = (" [ЩИТ:" + str(fseg.shield) + "]") if (fseg != null and fseg.shield > 0) else ""
			var col_name: String = fseg.segment_name if fseg != null else ("Фаза " + str(phase_num))
			elbl.text = (
				en.data.enemy_name + status_tags + "\n"
				+ "Ф" + str(phase_num) + "/4 (" + col_name + "): "
				+ str(seg_hp) + "/" + str(seg_max) + sh_tag
			)
			_sync_final_boss_phase_visuals(j)
		elif en.is_modular():
			var eb: PartInstance = en.body_part
			var ea: PartInstance = en.arms_part
			var el: PartInstance = en.legs_part
			elbl.text = (
				en.data.enemy_name + status_tags + "\n"
				+ "Корп:" + str(eb.current_hp) + "/" + str(eb.get_max_hp())
				+ " Оруд:" + str(ea.current_hp)
				+ " Шасси:" + str(el.current_hp)
			)
			if erig.get("arms_spr") != null:
				(erig["arms_spr"] as Sprite2D).modulate = Color(0.35, 0.2, 0.2, 0.5) if ea.is_broken() else Color(1, 1, 1)
			if erig.get("legs_spr") != null:
				(erig["legs_spr"] as Sprite2D).modulate = Color(0.35, 0.2, 0.2, 0.5) if el.is_broken() else Color(1, 1, 1)
		else:
			elbl.text = en.data.enemy_name + status_tags + "\nHP: " + str(en.current_hp) + "/" + str(en.data.max_hp)

	# Перестраиваем карточки статуса 4 котов внизу (или сводный HP-бар тотема «Пирамида Бремена», Issue #9)
	for child: Node in _party_status_box.get_children():
		child.queue_free()
	_pyramid_hp_bar = null
	_pyramid_hp_label = null

	if _pyramid_active:
		var pyr_card: PanelContainer = PanelContainer.new()
		pyr_card.name = "PyramidTotemCard"
		pyr_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pyr_card.clip_contents = true
		var pst: StyleBoxFlat = StyleBoxFlat.new()
		pst.bg_color = Color(0.14, 0.12, 0.22, 0.96)
		pst.border_color = Color(1.0, 0.86, 0.28, 1.0)
		pst.set_border_width_all(2)
		pst.set_corner_radius_all(4)
		pst.set_content_margin_all(5)
		pyr_card.add_theme_stylebox_override("panel", pst)
		_party_status_box.add_child(pyr_card)

		var pv: VBoxContainer = VBoxContainer.new()
		pv.add_theme_constant_override("separation", 3)
		pyr_card.add_child(pv)

		var p_title: Label = Label.new()
		var band_str: String = (
			" + ".join(AudioManager.active_instruments)
			if not AudioManager.active_instruments.is_empty()
			else "Гитара + Бас + Барабан + Синтезатор + Резонатор «Бремен»"
		)
		var p_title_str: String = CombatFusionController.get_tier_title(_fusion_controller.current_tier) if (_fusion_controller != null and _fusion_controller.is_active()) else get_pyramid_title(_pyramid_tier)
		p_title.text = "★ " + p_title_str + " | " + band_str
		p_title.add_theme_font_size_override("font_size", 9)
		p_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.35))
		p_title.clip_text = true
		p_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		p_title.tooltip_text = p_title.text
		p_title.mouse_filter = Control.MOUSE_FILTER_PASS
		pv.add_child(p_title)

		_pyramid_hp_bar = ProgressBar.new()
		_pyramid_hp_bar.name = "PyramidHPBar"
		_pyramid_hp_bar.custom_minimum_size = Vector2(0, 18)
		_pyramid_hp_bar.max_value = maxi(1, _pyramid_max_hp)
		_pyramid_hp_bar.value = clampi(_pyramid_current_hp, 0, _pyramid_max_hp)
		_pyramid_hp_bar.show_percentage = true
		var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
		bar_bg.bg_color = Color(0.08, 0.06, 0.12, 0.95)
		bar_bg.border_color = Color(0.4, 0.85, 1.0, 0.9)
		bar_bg.set_border_width_all(1)
		bar_bg.set_corner_radius_all(3)
		var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
		bar_fill.bg_color = (
			Color(0.25, 0.88, 0.55, 0.95)
			if float(_pyramid_current_hp) > float(_pyramid_max_hp) * 0.35
			else Color(0.95, 0.35, 0.35, 0.95)
		)
		bar_fill.set_corner_radius_all(3)
		_pyramid_hp_bar.add_theme_stylebox_override("background", bar_bg)
		_pyramid_hp_bar.add_theme_stylebox_override("fill", bar_fill)
		pv.add_child(_pyramid_hp_bar)

		_pyramid_hp_label = Label.new()
		_pyramid_hp_label.name = "PyramidHPLabel"
		_pyramid_hp_label.text = (
			"СВОДНЫЙ ПУЛ HP ТОТЕМА: " + str(_pyramid_current_hp) + "/" + str(_pyramid_max_hp)
			+ " HP (Урон по пулу: -" + str(_pyramid_damage_taken) + " HP)"
		)
		_pyramid_hp_label.add_theme_font_size_override("font_size", 9)
		_pyramid_hp_label.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0))
		_pyramid_hp_label.clip_text = true
		_pyramid_hp_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pv.add_child(_pyramid_hp_label)

		var cat_names: PackedStringArray = PackedStringArray()
		var intact_parts: int = 0
		for c: CatMechInstance in _party:
			if c.is_alive() and (_fusion_participating_ids.is_empty() or _fusion_participating_ids.has(c.cat_id)):
				cat_names.append(c.display_name + " [" + c.instrument_name + "]")
				for sl: PartData.PartSlot in [PartData.PartSlot.BODY, PartData.PartSlot.ARMS, PartData.PartSlot.LEGS]:
					var pt: PartInstance = c.get_part(sl)
					if pt != null and not pt.is_broken():
						intact_parts += 1
		var p_sub: Label = Label.new()
		p_sub.text = "В стыковке (" + str(intact_parts) + " дет.): " + ", ".join(cat_names)
		p_sub.add_theme_font_size_override("font_size", 8)
		p_sub.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
		p_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p_sub.custom_minimum_size = Vector2(0, 0)
		p_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_child(p_sub)
	else:
		for idx: int in range(_party.size()):
			var c: CatMechInstance = _party[idx]
			var card: PanelContainer = PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.clip_contents = true
			var cst: StyleBoxFlat = StyleBoxFlat.new()
			var is_active_turn: bool = (
				_fsm.current_state == CombatFSM.State.PLAYER_SELECT_ACTION
				or _fsm.current_state == CombatFSM.State.PLAYER_SELECT_TARGET
			) and (_active_cat_index == idx)
			cst.bg_color = Color(0.11, 0.16, 0.24, 0.95) if is_active_turn else Color(0.07, 0.09, 0.14, 0.9)
			cst.border_color = Color(0.95, 0.85, 0.3, 1.0) if is_active_turn else Color(0.25, 0.35, 0.45, 0.8)
			cst.set_border_width_all(1)
			cst.set_content_margin_all(3)
			card.add_theme_stylebox_override("panel", cst)
			_party_status_box.add_child(card)

			var cv: VBoxContainer = VBoxContainer.new()
			cv.add_theme_constant_override("separation", 1)
			card.add_child(cv)

			var title_l: Label = Label.new()
			var st_str: String = ""
			if c.shield > 0:
				st_str += " [Щ:" + str(c.shield) + "]"
			if c.taunt_turns > 0:
				st_str += " [ТАНК]"
			if c.bleed_stacks > 0:
				st_str += " [МАСЛО]"
			title_l.text = c.display_name + " [" + c.instrument_name + "]" + st_str
			title_l.clip_text = true
			title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			title_l.tooltip_text = title_l.text
			title_l.mouse_filter = Control.MOUSE_FILTER_PASS
			title_l.add_theme_font_size_override("font_size", 9)
			title_l.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0) if c.is_alive() else Color(0.6, 0.3, 0.3))
			cv.add_child(title_l)

			cv.add_child(_make_part_hp_row("Корп:", c.body_part, Color(0.3, 0.85, 0.95)))
			cv.add_child(_make_part_hp_row("Руки:", c.arms_part, Color(0.95, 0.65, 0.25)))
			cv.add_child(_make_part_hp_row("Ноги:", c.legs_part, Color(0.45, 0.9, 0.45)))

			var spd_l: Label = Label.new()
			spd_l.text = "Иниц: " + str(c.get_initiative_score()) + (" (НОГИ СЛОМ!)" if c.legs_part.is_broken() else "")
			spd_l.add_theme_font_size_override("font_size", 8)
			cv.add_child(spd_l)

	_refresh_combat_outlines()

func _make_part_hp_row(prefix: String, part: PartInstance, col: Color) -> Label:
	var l: Label = Label.new()
	l.add_theme_font_size_override("font_size", 8)
	if part == null:
		l.text = prefix + " -"
		return l
	if part.is_broken():
		l.text = prefix + " 0/" + str(part.get_max_hp()) + " [СЛОМ]"
		l.add_theme_color_override("font_color", Color(0.95, 0.35, 0.35))
	else:
		l.text = prefix + " " + str(part.current_hp) + "/" + str(part.get_max_hp()) + " (Бр:" + str(part.get_armor()) + ")"
		l.add_theme_color_override("font_color", col)
	return l

# --- Логика раундов и очереди инициативы (по Ногам) ---

func _is_cat_in_active_fusion(cat: CatMechInstance) -> bool:
	return _pyramid_active and cat != null and (_fusion_participating_ids.is_empty() or _fusion_participating_ids.has(cat.cat_id))

func _get_alive_party_ids() -> Array[StringName]:
	var alive_ids: Array[StringName] = []
	for ally_m: CatMechInstance in _party:
		if ally_m != null and ally_m.is_alive():
			alive_ids.append(ally_m.cat_id)
	return alive_ids

func _get_active_fusion_tier_for_turn(is_fusion_action: bool) -> int:
	if not is_fusion_action:
		return 0
	if _fusion_controller != null and _fusion_controller.is_active():
		return int(_fusion_controller.current_tier)
	if _pyramid_active:
		match _pyramid_tier:
			2: return 1
			3: return 2
			4: return 3
			_: return 3
	return 0

func _start_new_round() -> void:
	_fsm.transition_to(CombatFSM.State.TURN_ORDER_CALC)
	_turn_queue.clear()
	_turn_cursor = 0
	_pyramid_action_used = false
	_fusion_just_activated = false

	if _pyramid_overheat_rounds > 0:
		_pyramid_overheat_rounds -= 1

	if _pyramid_active:
		_pyramid_turns_left -= 1
		if _fusion_controller != null:
			_fusion_controller.turns_remaining = _pyramid_turns_left
		if _pyramid_turns_left <= 0:
			_deactivate_bremen_pyramid()

	for i: int in range(_party.size()):
		var cat: CatMechInstance = _party[i]
		if cat.is_alive():
			if cat.taunt_turns > 0:
				cat.taunt_turns -= 1
			if cat.speed_buff_turns > 0:
				cat.speed_buff_turns -= 1
			var init_score: int = cat.get_initiative_score()
			if _pyramid_active and _fusion_controller != null and _fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_CATDOG:
				init_score += 6
			_turn_queue.append({
				"is_player": true,
				"index": i,
				"score": init_score
			})

	for j: int in range(_enemies.size()):
		var en: EnemyInstance = _enemies[j]
		if en.is_alive():
			_turn_queue.append({
				"is_player": false,
				"index": j,
				"score": en.get_initiative_score()
			})

	# Сортировка по убыванию инициативы
	_turn_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) > int(b["score"])
	)

	_update_turn_order_header()
	_advance_turn()

func _update_turn_order_header() -> void:
	var names: PackedStringArray = PackedStringArray()
	for k: int in range(_turn_cursor, _turn_queue.size()):
		var item: Dictionary = _turn_queue[k]
		if bool(item["is_player"]):
			var c_idx: int = int(item["index"])
			if c_idx < _party.size():
				var c: CatMechInstance = _party[c_idx]
				if c.is_alive():
					names.append(c.display_name + "(" + str(item["score"]) + ")")
		else:
			var e_idx: int = int(item["index"])
			if e_idx < _enemies.size():
				var e: EnemyInstance = _enemies[e_idx]
				if e.is_alive():
					names.append(e.data.enemy_name + "(" + str(item["score"]) + ")")
	var ng_prefix: String = (" [NG+ " + str(SaveManager.ng_cycle) + "]" if SaveManager.ng_cycle > 0 else "")
	_top_bar_label.text = "РАУНД " + str(_round_number) + ng_prefix + " | Очередь: " + " -> ".join(names)

func _advance_turn() -> void:
	if _check_battle_end():
		return

	while _turn_cursor < _turn_queue.size():
		var entry: Dictionary = _turn_queue[_turn_cursor]
		_turn_cursor += 1
		var is_plr: bool = bool(entry["is_player"])
		var idx: int = int(entry["index"])

		if is_plr:
			var cat: CatMechInstance = _party[idx]
			if not cat.is_alive():
				continue
			if _is_cat_in_active_fusion(cat) and _pyramid_action_used:
				continue
			if cat.bleed_stacks > 0:
				if _pyramid_active and _fusion_controller != null and _fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID:
					cat.bleed_stacks = 0
				else:
					var bleed_dmg: int = cat.bleed_stacks * 2
					cat.bleed_stacks = maxi(0, cat.bleed_stacks - 1)
					if _is_cat_in_active_fusion(cat):
						apply_pyramid_damage(bleed_dmg, true)
						if _check_battle_end():
							return
					else:
						cat.apply_part_damage(PartData.PartSlot.BODY, bleed_dmg, true)
						if idx < _cat_rigs.size():
							var crig: Dictionary = _cat_rigs[idx]
							_play_rig_hurt(crig, 4.0, PartData.PartSlot.BODY)
							spawn_damage_number((crig["root"] as Node2D).position, "МАСЛО -" + str(bleed_dmg), Color(0.85, 0.45, 1.0))
						_refresh_hud()
						if not cat.is_alive():
							if _check_battle_end():
								return
							continue
			if cat.stunned:
				cat.stunned = false
				_log_label.text = cat.display_name + " перегружен (Оглушение) и пропускает ход!"
				_refresh_hud()
				await get_tree().create_timer(0.6, false).timeout
				if not is_inside_tree():
					return
				continue
			_begin_player_turn(idx)
			return
		else:
			var en: EnemyInstance = _enemies[idx]
			if not en.is_alive():
				continue
			if en.bleed_stacks > 0:
				var bleed_dmg: int = en.bleed_stacks * 4
				if en.final_boss_controller != null:
					var fbc_seg: BossColoredSegment = en.final_boss_controller.get_current_segment()
					var max_safe_bleed: int = maxi(0, en.final_boss_controller.get_current_hp() - 1)
					bleed_dmg = mini(bleed_dmg, max_safe_bleed)
					if bleed_dmg > 0 and fbc_seg != null:
						en.take_damage(bleed_dmg, PartData.PartSlot.BODY, true, fbc_seg.constituent_hero, 0, _get_alive_party_ids())
				else:
					en.take_damage(bleed_dmg, PartData.PartSlot.BODY, true)
				en.bleed_stacks = maxi(0, en.bleed_stacks - 1)
				if bleed_dmg > 0 and idx < _enemy_rigs.size():
					var erig: Dictionary = _enemy_rigs[idx]
					_play_rig_hurt(erig, 4.0, PartData.PartSlot.BODY)
					spawn_damage_number((erig["root"] as Node2D).position, "МАСЛО -" + str(bleed_dmg), Color(0.85, 0.45, 1.0))
				_refresh_hud()
				if not en.is_alive():
					if _check_battle_end():
						return
					continue
			if en.stunned:
				en.stunned = false
				_log_label.text = en.data.enemy_name + " оглушён звуковой волной и пропускает ход!"
				_refresh_hud()
				await get_tree().create_timer(0.6, false).timeout
				if not is_inside_tree():
					return
				continue
			_begin_enemy_turn(idx)
			return

	_round_number += 1
	_start_new_round()

# --- Ход игрока ---

func _begin_player_turn(cat_index: int) -> void:
	_active_cat_index = cat_index
	_highlighted_enemy_index = -1
	_highlighted_part_slot = -1
	_highlight_all_enemies = false
	_fsm.transition_to(CombatFSM.State.PLAYER_SELECT_ACTION)
	_update_turn_order_header()

	var cat: CatMechInstance = _party[_active_cat_index]
	_refresh_hud()

	_action_box.visible = true
	_target_box.visible = false
	for child: Node in _action_box.get_children():
		_action_box.remove_child(child)
		child.queue_free()

	var header: Label = Label.new()
	var is_fusion_turn: bool = _pyramid_active and (_is_cat_in_active_fusion(cat) or _fusion_just_activated)
	var f_title: String = CombatFusionController.get_tier_title(_fusion_controller.current_tier) if (_fusion_controller != null and _fusion_controller.is_active()) else get_pyramid_title(_pyramid_tier)
	header.text = (
		("ХОД: " + f_title + " [+Резонатор «Бремен»]:")
		if is_fusion_turn
		else ("ХОД: " + cat.display_name + " (" + cat.role_title + " | " + cat.instrument_name + ")")
	)
	header.add_theme_font_size_override("font_size", 10)
	header.add_theme_color_override("font_color", Color(0.95, 0.88, 0.35))
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.custom_minimum_size = Vector2(240, 0)
	header.tooltip_text = header.text
	_action_box.add_child(header)

	var enabled_action_buttons: Array[Button] = []

	if _pyramid_overheat_rounds > 0 and not _pyramid_active:
		var cool_lbl: Label = Label.new()
		cool_lbl.text = "⚡ Резонатор «Бремен» остывает (перегрев)..."
		cool_lbl.add_theme_font_size_override("font_size", 8)
		cool_lbl.add_theme_color_override("font_color", Color(0.85, 0.65, 0.35))
		_action_box.add_child(cool_lbl)
	elif not _pyramid_active and _pyramid_overheat_rounds <= 0:
		var alive_ids: Array[StringName] = []
		for c: CatMechInstance in _party:
			if c.is_alive():
				alive_ids.append(c.cat_id)

		for t: CombatFusionController.FusionTier in [
			CombatFusionController.FusionTier.ROBO_CATDOG,
			CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY,
			CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID
		]:
			if not _fusion_controller.is_tier_available(t, alive_ids):
				continue
			var cost: int = _fusion_controller.get_tier_sync_cost(t)
			var can_afford: bool = (SaveManager.sync_gauge >= cost)
			var btn: Button = Button.new()
			btn.name = "FusionButton_Tier" + str(int(t))
			var t_name: String = CombatFusionController.get_tier_name(t)
			var t_tip: String = CombatFusionController.get_tier_tooltip(t)
			btn.add_theme_font_size_override("font_size", 9)
			btn.clip_text = true
			btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

			if can_afford:
				btn.text = "★ " + t_name + " [" + str(cost) + "% Sync] ★"
				btn.disabled = false
				btn.tooltip_text = t_tip + "\nПорог активации: " + str(cost) + "% (Доступно! Нажмите для активации)"
				_style_combat_button(btn, &"fusion")
				btn.pressed.connect(func() -> void:
					AudioManager.play_sfx("ui_click")
					_activate_fusion_tier(t)
				)
				TutorialToast.show_if_needed(self, &"pyramid_ready")
				enabled_action_buttons.append(btn)
			else:
				btn.text = "* " + t_name + " [" + str(cost) + "% Sync]"
				btn.disabled = true
				btn.tooltip_text = t_tip + "\nПорог активации: " + str(cost) + "% (Текущий заряд: " + str(SaveManager.sync_gauge) + "% / " + str(cost) + "%)"
				_style_combat_button(btn, &"default")
			_action_box.add_child(btn)

	var skills: Array[SkillData] = []
	if is_fusion_turn:
		var storm_id: String = "pyramid_acoustic_storm"
		var cascade_id: String = "pyramid_cascade_overload"
		var cur_t: CombatFusionController.FusionTier = _fusion_controller.current_tier if _fusion_controller != null else CombatFusionController.FusionTier.NONE
		if cur_t == CombatFusionController.FusionTier.ROBO_CATDOG or _pyramid_tier <= 2:
			storm_id = "pyramid_2_acoustic_storm"
			cascade_id = "pyramid_2_cascade_overload"
		elif cur_t == CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY or _pyramid_tier == 3:
			storm_id = "pyramid_3_acoustic_storm"
			cascade_id = "pyramid_3_cascade_overload"
		var u1: SkillData = DataCatalog.get_skill(storm_id)
		var u2: SkillData = DataCatalog.get_skill(cascade_id)
		if u1 != null:
			skills.append(u1)
		if u2 != null:
			skills.append(u2)
	else:
		skills = cat.get_available_skills()

	for sk: SkillData in skills:
		var btn: Button = Button.new()
		btn.text = sk.skill_name + " (" + (
			"Урон:" + str(sk.base_damage) if sk.base_damage > 0 else "Саппорт"
		) + ")"
		btn.tooltip_text = btn.text + "\n" + sk.description
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.add_theme_font_size_override("font_size", 9)
		_style_combat_button(btn, &"default")
		var is_aoe_sk: bool = (sk.target_type == SkillData.TargetType.ALL_ENEMIES)
		btn.focus_entered.connect(func() -> void:
			_set_aoe_target_highlight(is_aoe_sk)
		)
		btn.mouse_entered.connect(func() -> void:
			_set_aoe_target_highlight(is_aoe_sk)
		)
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			_on_skill_chosen(sk)
		)
		_action_box.add_child(btn)
		enabled_action_buttons.append(btn)

	var hint_lbl: Label = Label.new()
	var is_touch_a: bool = (SaveManager.settings != null and SaveManager.settings.touch_controls_enabled)
	hint_lbl.text = "[D-Pad/Стик] Выбор | [A] Удар" + (" | [Тач]" if is_touch_a else "")
	hint_lbl.add_theme_font_size_override("font_size", 7)
	hint_lbl.add_theme_color_override("font_color", Color(0.45, 0.72, 0.88, 0.8))
	_action_box.add_child(hint_lbl)

	_link_button_focus_neighbors(enabled_action_buttons)
	if _pause_btn != null and not enabled_action_buttons.is_empty():
		enabled_action_buttons[0].focus_neighbor_top = _pause_btn.get_path()
		_pause_btn.focus_neighbor_bottom = enabled_action_buttons[0].get_path()
	_focus_first_action_button()
	call_deferred("_reclaim_combat_menu_focus")

func get_pyramid_current_hp() -> int:
	if _pyramid_active:
		return _pyramid_current_hp
	var total: int = 0
	for cat: CatMechInstance in _party:
		if cat.is_alive():
			total += cat.get_total_current_hp()
	return total

func get_pyramid_max_hp() -> int:
	if _pyramid_active:
		return _pyramid_max_hp
	var total: int = 0
	for cat: CatMechInstance in _party:
		if cat.is_alive():
			total += cat.get_total_max_hp()
	return total

func _get_default_fusion_tier_for_party() -> CombatFusionController.FusionTier:
	var alive_ids: Array[StringName] = []
	for c: CatMechInstance in _party:
		if c.is_alive():
			alive_ids.append(c.cat_id)
	# Check from highest to lowest unlocked and alive
	if alive_ids.has(&"COCK") and (SaveManager.story_progression == null or SaveManager.is_fusion_tier_unlocked(3)):
		return CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID
	if alive_ids.has(&"MULE") and (SaveManager.story_progression == null or SaveManager.is_fusion_tier_unlocked(2)):
		return CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY
	if alive_ids.has(&"HOUND") and (SaveManager.story_progression == null or SaveManager.is_fusion_tier_unlocked(1)):
		return CombatFusionController.FusionTier.ROBO_CATDOG
	if alive_ids.size() >= 4:
		return CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID
	if alive_ids.size() >= 3:
		return CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY
	return CombatFusionController.FusionTier.ROBO_CATDOG

func _activate_bremen_pyramid(tier: CombatFusionController.FusionTier = CombatFusionController.FusionTier.NONE) -> void:
	var single_shot: bool = (tier == CombatFusionController.FusionTier.NONE)
	if single_shot:
		tier = _get_default_fusion_tier_for_party()
	_activate_fusion_tier(tier)
	_pyramid_single_shot_mode = single_shot

func _activate_fusion_tier(tier: CombatFusionController.FusionTier) -> void:
	if _fusion_controller == null:
		_fusion_controller = CombatFusionController.new()

	var cost: int = _fusion_controller.get_tier_sync_cost(tier)
	SaveManager.sync_gauge = maxi(0, SaveManager.sync_gauge - cost)

	_pyramid_active = true
	_pyramid_action_used = false
	_pyramid_single_shot_mode = false
	_fusion_just_activated = true
	_fusion_controller.current_tier = tier

	match tier:
		CombatFusionController.FusionTier.ROBO_CATDOG:
			_pyramid_tier = 2
		CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY:
			_pyramid_tier = 3
		CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID:
			_pyramid_tier = 4
		_:
			_pyramid_tier = 4

	var turns: int = _fusion_controller.get_tier_duration(tier)
	_pyramid_turns_left = turns
	_fusion_controller.turns_remaining = turns

	_fusion_participating_ids = CombatFusionController.get_constituent_members(tier)
	_pyramid_initial_hp = 0
	_pyramid_max_hp = 0
	_pyramid_damage_taken = 0

	# Все уцелевшие детали участвующих живых котов складывают суммарный пул HP
	# и очищаются от дебаффов при слиянии (ADR-002, Issue #29)
	for cat: CatMechInstance in _party:
		if cat.is_alive() and _fusion_participating_ids.has(cat.cat_id):
			cat.clear_debuffs()
			_pyramid_initial_hp += cat.get_total_current_hp()
			_pyramid_max_hp += cat.get_total_max_hp()

	_pyramid_current_hp = _pyramid_initial_hp

	AudioManager.play_sfx("pyramid_siren")
	AudioManager.play_pyramid_theme(int(tier))
	EventBus.pyramid_activated.emit()

	if _pyramid_sprite != null:
		var spr_path: String = "res://assets/sprites/cats/bremen_pyramid.png"
		if _pyramid_tier <= 2 and ResourceLoader.exists("res://assets/sprites/cats/bremen_pyramid_2.png"):
			spr_path = "res://assets/sprites/cats/bremen_pyramid_2.png"
		elif _pyramid_tier == 3 and ResourceLoader.exists("res://assets/sprites/cats/bremen_pyramid_3.png"):
			spr_path = "res://assets/sprites/cats/bremen_pyramid_3.png"
		if ResourceLoader.exists(spr_path):
			_pyramid_sprite.texture = load(spr_path) as Texture2D

	_play_fusion_docking_animation(tier)

	_log_label.text = (
		"СТЫКОВКА! " + CombatFusionController.get_tier_title(tier) + " (" + str(_pyramid_current_hp) + "/"
		+ str(_pyramid_max_hp) + " HP)! Длительность: " + str(_pyramid_turns_left) + " хода."
	)
	_refresh_hud()
	_begin_player_turn(_active_cat_index)

	if (
		mid_battle_dialogue_enabled
		and SaveManager.story_progression != null
		and not SaveManager.story_progression.seen_boomer_dialog
		and (DisplayServer.get_name() != "headless" or _force_headless_mid_battle_dialogue)
	):
		trigger_mid_battle_dialogue("res://data/dialogues/timeline_first_fusion.dtl")


func complete_fusion_docking_immediately(play_reveal_flash: bool = false) -> void:
	if _fusion_docking_tween != null and _fusion_docking_tween.is_valid():
		_fusion_docking_tween.kill()
	_fusion_docking_tween = null
	_fusion_docking_active = false
	_fusion_docking_converging = false

	if _fusion_docking_vfx != null and is_instance_valid(_fusion_docking_vfx):
		_fusion_docking_vfx.queue_free()
	_fusion_docking_vfx = null

	for i: int in range(_cat_rigs.size()):
		var rig: Dictionary = _cat_rigs[i]
		var root: Node2D = rig.get("root", null) as Node2D
		var base_pos: Vector2 = rig.get("base_pos", Vector2.ZERO) as Vector2
		if root != null and is_instance_valid(root):
			root.position = base_pos
			root.scale = Vector2.ONE
			root.modulate = Color.WHITE
			if i < _party.size():
				var cat: CatMechInstance = _party[i]
				var is_part: bool = _pyramid_active and (_fusion_participating_ids.is_empty() or _fusion_participating_ids.has(cat.cat_id))
				root.visible = (not is_part) and cat.is_alive()

	if _pyramid_sprite != null and is_instance_valid(_pyramid_sprite):
		_pyramid_sprite.position = Vector2(112, 148)
		_pyramid_sprite.scale = Vector2.ONE
		_pyramid_sprite.visible = _pyramid_active
		if _pyramid_active and play_reveal_flash:
			_play_sprite_hit_flash(_pyramid_sprite, Color(1.0, 0.92, 0.45, 1.0), 0.08, 0.16)
	_refresh_combat_outlines()


func _play_fusion_docking_animation(tier: CombatFusionController.FusionTier) -> void:
	complete_fusion_docking_immediately(false)
	var dock_pos: Vector2 = Vector2(112, 148)
	_fusion_docking_active = true
	_fusion_docking_converging = true

	if _pyramid_sprite != null and is_instance_valid(_pyramid_sprite):
		_pyramid_sprite.position = dock_pos
		_pyramid_sprite.visible = false

	var vfx_parent: Node = _vfx_layer if _vfx_layer != null else self
	_fusion_docking_vfx = Node2D.new()
	_fusion_docking_vfx.name = "FusionDockingVFX"
	_fusion_docking_vfx.process_mode = Node.PROCESS_MODE_PAUSABLE
	_fusion_docking_vfx.z_index = 28
	vfx_parent.add_child(_fusion_docking_vfx)

	var aff_colors: Array[BossColoredSegment.AffinityColor] = CombatFusionController.get_constituent_colors(tier)
	var tier_colors: Array[Color] = []
	for ac: BossColoredSegment.AffinityColor in aff_colors:
		tier_colors.append(BossColoredSegment.color_to_godot_color(ac))
	if tier_colors.is_empty():
		tier_colors.append(Color(0.35, 0.96, 1.0, 1.0))

	_fusion_docking_tween = create_tween()
	_fusion_docking_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)

	var converge_dur: float = 0.34
	var reveal_dur: float = 0.28
	var add_mat: CanvasItemMaterial = ShaderLibrary.get_additive_material()

	# Phase 1 (0.00s -> 0.34s): Participating mechs converge toward dock_pos with energy tethers
	var part_count: int = 0
	for i: int in range(_cat_rigs.size()):
		if i >= _party.size():
			continue
		var cat: CatMechInstance = _party[i]
		if not cat.is_alive() or not _fusion_participating_ids.has(cat.cat_id):
			continue
		var rig: Dictionary = _cat_rigs[i]
		var root: Node2D = rig.get("root", null) as Node2D
		var base_pos: Vector2 = rig.get("base_pos", dock_pos) as Vector2
		if root == null or not is_instance_valid(root):
			continue

		root.visible = true
		root.position = base_pos
		root.scale = Vector2.ONE
		root.modulate = Color.WHITE

		var target_pos: Vector2 = dock_pos + Vector2(0.0, float(part_count - 1) * -4.0)
		_fusion_docking_tween.parallel().tween_property(root, "position", target_pos, converge_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_fusion_docking_tween.parallel().tween_property(root, "scale", Vector2(0.72, 1.24), converge_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_fusion_docking_tween.parallel().tween_property(root, "modulate", Color(0.85, 0.96, 1.0, 0.92), converge_dur)

		var tether_col: Color = tier_colors[part_count % tier_colors.size()]
		var tether: Line2D = Line2D.new()
		tether.name = "ConvergeTether_" + str(part_count)
		tether.process_mode = Node.PROCESS_MODE_PAUSABLE
		tether.material = add_mat
		tether.width = 2.4
		tether.default_color = tether_col
		tether.points = PackedVector2Array([base_pos, dock_pos])
		_fusion_docking_vfx.add_child(tether)
		_fusion_docking_tween.parallel().tween_property(tether, "modulate:a", 0.15, converge_dur)

		var orb: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
			ShaderLibrary.GLOW_SMALL_TEX_PATH, tether_col, base_pos, Vector2(0.95, 0.95), "ConvergeOrb_" + str(part_count)
		)
		orb.process_mode = Node.PROCESS_MODE_PAUSABLE
		_fusion_docking_vfx.add_child(orb)
		_fusion_docking_tween.parallel().tween_property(orb, "position", dock_pos, converge_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		part_count += 1

	var charge_ring: Sprite2D = Sprite2D.new()
	charge_ring.name = "ChargeRing"
	charge_ring.process_mode = Node.PROCESS_MODE_PAUSABLE
	charge_ring.material = add_mat
	charge_ring.texture = CombatVFX.get_ring_texture()
	charge_ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	charge_ring.position = dock_pos
	charge_ring.scale = Vector2(2.6, 2.6)
	charge_ring.modulate = Color(0.4, 0.95, 1.0, 0.85)
	_fusion_docking_vfx.add_child(charge_ring)
	_fusion_docking_tween.parallel().tween_property(charge_ring, "scale", Vector2(0.3, 0.3), converge_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# Phase 2 (at 0.34s): Vertical Harmony Beam + Sound Wave + Sparks + Tier 1/2/3 Sprite Reveal
	_fusion_docking_tween.tween_callback(func() -> void:
		if not is_inside_tree():
			return
		_fusion_docking_converging = false
		if _fusion_docking_vfx != null and is_instance_valid(_fusion_docking_vfx):
			for ch: Node in _fusion_docking_vfx.get_children():
				ch.queue_free()
		for j_c: int in range(_cat_rigs.size()):
			var crig: Dictionary = _cat_rigs[j_c]
			var croot: Node2D = crig.get("root", null) as Node2D
			var cbase: Vector2 = crig.get("base_pos", Vector2.ZERO) as Vector2
			if croot != null and is_instance_valid(croot):
				croot.position = cbase
				croot.scale = Vector2.ONE
				croot.modulate = Color.WHITE
				if j_c < _party.size():
					var pcat: CatMechInstance = _party[j_c]
					var is_p: bool = _pyramid_active and (_fusion_participating_ids.is_empty() or _fusion_participating_ids.has(pcat.cat_id))
					croot.visible = (not is_p) and pcat.is_alive()

		var burst_parent: Node = _vfx_layer if _vfx_layer != null else self
		CombatVFX.spawn_fusion_docking_burst(burst_parent, dock_pos, int(tier), tier_colors)
		_trigger_screenshake(6.5, 0.22)
		_emit_spark_burst(dock_pos, 24)
		if _pyramid_sprite != null and is_instance_valid(_pyramid_sprite):
			_pyramid_sprite.position = dock_pos
			_pyramid_sprite.visible = _pyramid_active
			_pyramid_sprite.scale = Vector2(0.65, 1.35)
			_play_sprite_hit_flash(_pyramid_sprite, Color(1.0, 0.92, 0.45, 1.0), 0.08, 0.16)
			spawn_damage_number(
				dock_pos,
				"СТЫКОВКА (" + str(_pyramid_tier) + "/4)! " + str(_pyramid_current_hp) + "/" + str(_pyramid_max_hp) + " HP",
				Color(1.0, 0.9, 0.3),
				true
			)
		_refresh_combat_outlines()
	)
	if _pyramid_sprite != null and is_instance_valid(_pyramid_sprite):
		_fusion_docking_tween.tween_property(_pyramid_sprite, "scale", Vector2.ONE, reveal_dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_fusion_docking_tween.tween_interval(reveal_dur)

	# Phase 3 (at 0.62s): Clean up docking state
	_fusion_docking_tween.tween_callback(func() -> void:
		_fusion_docking_active = false
		_fusion_docking_converging = false
		_fusion_docking_tween = null
		if _fusion_docking_vfx != null and is_instance_valid(_fusion_docking_vfx):
			_fusion_docking_vfx.queue_free()
		_fusion_docking_vfx = null
		_refresh_combat_outlines()
	)

func apply_pyramid_damage(raw_damage: int, _ignore_armor: bool = false) -> Dictionary:
	if _fusion_docking_active:
		complete_fusion_docking_immediately(false)
	if _pyramid_current_hp <= 0:
		return {
			"damage": 0,
			"current_hp": 0,
			"max_hp": _pyramid_max_hp,
			"totem_destroyed": true
		}

	var effective_damage: int = raw_damage
	if not _ignore_armor and _fusion_controller != null and _fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY:
		# Броня +60% для Робокотопсоосла (ADR-002 Section 2.2)
		effective_damage = maxi(1, int(float(raw_damage) * 0.4))

	var dealt: int = clampi(maxi(1, effective_damage), 0, _pyramid_current_hp)
	_pyramid_current_hp = maxi(0, _pyramid_current_hp - dealt)
	_pyramid_damage_taken += dealt
	EventBus.pyramid_damaged.emit(dealt, _pyramid_current_hp, _pyramid_max_hp)

	if _pyramid_sprite != null:
		var orig_pos: Vector2 = Vector2(112, 148)
		var p_tw: Tween = create_tween()
		p_tw.tween_property(_pyramid_sprite, "position", orig_pos + Vector2(-6, 0), 0.03)
		p_tw.tween_property(_pyramid_sprite, "position", orig_pos + Vector2(5, -1), 0.03)
		p_tw.tween_property(_pyramid_sprite, "position", orig_pos, 0.04)

		_play_sprite_hit_flash(_pyramid_sprite, Color.WHITE, 0.045, 0.14)

		spawn_damage_number(_pyramid_sprite.position, "-" + str(dealt) + " HP", Color(1.0, 0.4, 0.35), false)
		_emit_spark_burst(_pyramid_sprite.position, 14)

	if _pyramid_current_hp <= 0:
		for cat: CatMechInstance in _party:
			if _fusion_participating_ids.is_empty() or _fusion_participating_ids.has(cat.cat_id):
				for slot: PartData.PartSlot in [PartData.PartSlot.BODY, PartData.PartSlot.ARMS, PartData.PartSlot.LEGS]:
					var pt: PartInstance = cat.get_part(slot)
					if pt != null:
						pt.current_hp = 0

	_refresh_hud()
	return {
		"damage": dealt,
		"current_hp": _pyramid_current_hp,
		"max_hp": _pyramid_max_hp,
		"totem_destroyed": _pyramid_current_hp <= 0
	}

func _distribute_pyramid_damage_on_undock() -> Dictionary:
	var surviving_entries: Array[Dictionary] = []
	var pool_hp: int = 0
	for cat_idx: int in range(_party.size()):
		var cat: CatMechInstance = _party[cat_idx]
		if not cat.is_alive():
			continue
		if not _fusion_participating_ids.is_empty() and not _fusion_participating_ids.has(cat.cat_id):
			continue
		for slot: PartData.PartSlot in [PartData.PartSlot.BODY, PartData.PartSlot.ARMS, PartData.PartSlot.LEGS]:
			var part: PartInstance = cat.get_part(slot)
			if part != null and part.current_hp > 0:
				var hp_val: int = part.current_hp
				pool_hp += hp_val
				surviving_entries.append({
					"cat_idx": cat_idx,
					"cat": cat,
					"slot": slot,
					"part": part,
					"hp": hp_val,
					"share": 0,
					"rem": 0.0
				})

	var total_to_distribute: int = clampi(_pyramid_damage_taken, 0, pool_hp)
	var per_cat_damage: Dictionary = {}
	if total_to_distribute <= 0 or pool_hp <= 0 or surviving_entries.is_empty():
		return {"total_distributed": 0, "per_cat_damage": per_cat_damage}

	# Пропорциональное распределение урона по методу наибольшего остатка (Largest Remainder / Hamilton)
	var assigned_sum: int = 0
	for entry: Dictionary in surviving_entries:
		var hp_val: int = int(entry["hp"])
		var exact: float = float(total_to_distribute) * float(hp_val) / float(pool_hp)
		var fl_share: int = mini(hp_val, int(floor(exact)))
		entry["share"] = fl_share
		entry["rem"] = exact - float(fl_share)
		assigned_sum += fl_share

	var leftover: int = total_to_distribute - assigned_sum
	if leftover > 0:
		var order: Array[int] = []
		for idx_e: int in range(surviving_entries.size()):
			order.append(idx_e)
		order.sort_custom(func(a: int, b: int) -> bool:
			var ra: float = float(surviving_entries[a]["rem"])
			var rb: float = float(surviving_entries[b]["rem"])
			if not is_equal_approx(ra, rb):
				return ra > rb
			return int(surviving_entries[a]["hp"]) > int(surviving_entries[b]["hp"])
		)
		for ord_idx: int in order:
			if leftover <= 0:
				break
			var item: Dictionary = surviving_entries[ord_idx]
			if int(item["share"]) < int(item["hp"]):
				item["share"] = int(item["share"]) + 1
				leftover -= 1

	var actual_distributed: int = 0
	for entry2: Dictionary in surviving_entries:
		var dmg: int = int(entry2["share"])
		if dmg <= 0:
			continue
		var c_inst: CatMechInstance = entry2["cat"] as CatMechInstance
		var sl: PartData.PartSlot = int(entry2["slot"]) as PartData.PartSlot
		var p_inst: PartInstance = entry2["part"] as PartInstance
		var c_idx: int = int(entry2["cat_idx"])

		var was_broken: bool = p_inst.is_broken()
		p_inst.current_hp = maxi(0, p_inst.current_hp - dmg)
		actual_distributed += dmg
		per_cat_damage[c_idx] = int(per_cat_damage.get(c_idx, 0)) + dmg

		EventBus.cat_part_damaged.emit(c_inst.cat_id, int(sl), dmg, p_inst.current_hp)
		if (not was_broken) and p_inst.is_broken():
			EventBus.cat_part_destroyed.emit(c_inst.cat_id, int(sl))
			if _vfx_layer != null and c_idx < _cat_rigs.size():
				CombatVFX.spawn_part_debris_burst(_vfx_layer, _get_rig_part_world_pos(_cat_rigs[c_idx], sl), sl, false)

	_pyramid_damage_taken = 0
	return {"total_distributed": actual_distributed, "per_cat_damage": per_cat_damage}

func _play_pyramid_undock_vfx(dist_res: Dictionary) -> void:
	var pyr_pos: Vector2 = _pyramid_sprite.position if _pyramid_sprite != null else Vector2(112, 148)
	_trigger_screenshake(6.5, 0.22)
	_emit_spark_burst(pyr_pos, 24)
	spawn_damage_number(pyr_pos, "РАССТЫКОВКА!", Color(0.4, 0.95, 1.0), true)

	var per_cat: Dictionary = dist_res.get("per_cat_damage", {}) as Dictionary
	for i: int in range(_cat_rigs.size()):
		if i >= _party.size() or not _party[i].is_alive():
			continue
		var rig: Dictionary = _cat_rigs[i]
		var root: Node2D = rig["root"] as Node2D
		var base_pos: Vector2 = rig["base_pos"] as Vector2
		var body_spr: Sprite2D = rig["body_spr"] as Sprite2D
		if root != null:
			root.visible = true
			root.position = base_pos.lerp(pyr_pos, 0.35)
			var tw: Tween = create_tween()
			tw.tween_property(root, "position", base_pos, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if body_spr != null:
			_play_sprite_hit_flash(body_spr, Color(0.45, 0.96, 1.0, 1.0), 0.06, 0.16)
		var cat_dmg: int = int(per_cat.get(i, 0))
		if cat_dmg > 0:
			spawn_damage_number(base_pos + Vector2(0, -10), "-" + str(cat_dmg) + " HP", Color(1.0, 0.55, 0.35), false)

func _deactivate_bremen_pyramid() -> Dictionary:
	if _fusion_docking_active:
		complete_fusion_docking_immediately(false)
	if not _pyramid_active:
		return {"total_distributed": 0, "per_cat_damage": {}}

	var dist_res: Dictionary = _distribute_pyramid_damage_on_undock()
	_pyramid_active = false
	_pyramid_turns_left = 0
	_pyramid_action_used = false
	_pyramid_single_shot_mode = false
	_fusion_just_activated = false
	_pyramid_overheat_rounds = 1
	_fusion_participating_ids.clear()
	if _fusion_controller != null:
		_fusion_controller.deactivate()
	AudioManager.play_sfx("pyramid_undock")
	_sync_arena_music()
	EventBus.pyramid_deactivated.emit()
	_play_pyramid_undock_vfx(dist_res)

	var total_dist: int = int(dist_res.get("total_distributed", 0))
	if total_dist > 0:
		_log_label.text = (
			"Режим «Пирамида Бремена» завершён — коты расстыковались! Урон тотема (-"
			+ str(total_dist) + " HP) пропорционально распределён по деталям!"
		)
	else:
		_log_label.text = "Режим «Пирамида Бремена» завершён — коты расстыковались!"

	_refresh_hud()
	return dist_res

func _on_skill_chosen(sk: SkillData) -> void:
	_selected_skill = sk
	if (
		sk.target_type == SkillData.TargetType.ALL_ENEMIES
		or sk.target_type == SkillData.TargetType.ALL_ALLIES
		or sk.target_type == SkillData.TargetType.SELF
	):
		_start_player_qte()
		return

	# Иначе выбираем цель и деталь (для модульных боссов/элиток)
	_fsm.transition_to(CombatFSM.State.PLAYER_SELECT_TARGET)
	_action_box.visible = false
	_target_box.visible = true
	for child: Node in _target_box.get_children():
		_target_box.remove_child(child)
		child.queue_free()

	var t_lbl: Label = Label.new()
	t_lbl.text = "ВЫБЕРИТЕ ЦЕЛЬ (" + sk.skill_name + "):"
	t_lbl.add_theme_font_size_override("font_size", 9)
	t_lbl.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0))
	_target_box.add_child(t_lbl)

	var target_buttons: Array[Button] = []
	var has_modular_enemy: bool = false
	var first_highlight_enemy: int = -1
	var first_highlight_slot: int = -1
	var living_enemies_count: int = 0
	for en_chk: EnemyInstance in _enemies:
		if en_chk.is_alive():
			living_enemies_count += 1

	for e_idx: int in range(_enemies.size()):
		var en: EnemyInstance = _enemies[e_idx]
		if not en.is_alive():
			continue
		if en.final_boss_controller != null:
			has_modular_enemy = true
			var fbc: FinalBossController = en.final_boss_controller
			var seg: BossColoredSegment = fbc.get_current_segment()
			var seg_btn: Button = Button.new()
			seg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seg_btn.add_theme_font_size_override("font_size", 8)
			var col_str: String = BossColoredSegment.color_to_russian(seg.affinity_color)
			var g_col: Color = BossColoredSegment.color_to_godot_color(seg.affinity_color)
			seg_btn.text = "СЕГМЕНТ [ФАЗА " + str(fbc.current_phase) + "]: " + seg.segment_name + " (" + str(seg.current_hp) + " HP) - " + col_str
			_style_combat_button(seg_btn, &"default")
			seg_btn.add_theme_color_override("font_color", g_col)
			if first_highlight_enemy < 0:
				first_highlight_enemy = e_idx
				first_highlight_slot = -1
			seg_btn.focus_entered.connect(func() -> void:
				_set_highlighted_target(e_idx, -1)
			)
			seg_btn.mouse_entered.connect(func() -> void:
				_set_highlighted_target(e_idx, -1)
			)
			seg_btn.pressed.connect(func() -> void:
				AudioManager.play_sfx("ui_click")
				_selected_enemy_index = e_idx
				_selected_part_slot = PartData.PartSlot.BODY
				_start_player_qte()
			)
			_target_box.add_child(seg_btn)
			target_buttons.append(seg_btn)
		elif en.is_modular():
			has_modular_enemy = true
			if living_enemies_count > 1:
				var m_hdr: Label = Label.new()
				m_hdr.text = "▶ " + str(e_idx + 1) + ". " + en.data.enemy_name + (" [ЭЛИТА]" if (en.data != null and en.data.is_elite) else "") + ":"
				m_hdr.add_theme_font_size_override("font_size", 8)
				m_hdr.add_theme_color_override("font_color", Color(0.95, 0.8, 0.4))
				_target_box.add_child(m_hdr)

			var prefix: String = (str(e_idx + 1) + ". ") if living_enemies_count > 1 else ""

			# Вертикальные полноразмерные кнопки для частей мехов (Front Mission)
			for slot: PartData.PartSlot in [PartData.PartSlot.BODY, PartData.PartSlot.ARMS, PartData.PartSlot.LEGS]:
				var p: PartInstance = en.get_part(slot)
				if p == null:
					continue
				var p_btn: Button = Button.new()
				p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				p_btn.add_theme_font_size_override("font_size", 8)
				var s_name: String = "КОРПУС"
				if slot == PartData.PartSlot.ARMS:
					s_name = "ОРУЖИЕ / РУКИ"
				elif slot == PartData.PartSlot.LEGS:
					s_name = "ШАССИ / НОГИ"
				var max_h: int = p.get_max_hp()
				if p.is_broken() and slot != PartData.PartSlot.BODY:
					p_btn.text = prefix + s_name + " [ОТСТРЕЛЕНО]"
					p_btn.disabled = true
					p_btn.tooltip_text = s_name + " уже отстрелено! Нельзя атаковать."
					_style_combat_button(p_btn, &"default")
					_target_box.add_child(p_btn)
				else:
					p_btn.text = prefix + s_name + " (" + str(p.current_hp) + "/" + str(max_h) + " HP)"
					if slot == PartData.PartSlot.BODY:
						p_btn.tooltip_text = "КОРПУС: При HP=0 враг полностью выводится из строя!"
					elif slot == PartData.PartSlot.ARMS:
						p_btn.tooltip_text = "ОРУЖИЕ: Отстрел лишает врага всех спецприёмов!"
					elif slot == PartData.PartSlot.LEGS:
						p_btn.tooltip_text = "ШАССИ: Отстрел снижает скорость и инициативу на 70%!"
					_style_combat_button(p_btn, &"default")
					if first_highlight_enemy < 0:
						first_highlight_enemy = e_idx
						first_highlight_slot = int(slot)
					p_btn.focus_entered.connect(func() -> void:
						_set_highlighted_target(e_idx, int(slot))
					)
					p_btn.mouse_entered.connect(func() -> void:
						_set_highlighted_target(e_idx, int(slot))
					)
					p_btn.pressed.connect(func() -> void:
						AudioManager.play_sfx("ui_click")
						_selected_enemy_index = e_idx
						_selected_part_slot = slot
						_start_player_qte()
					)
					_target_box.add_child(p_btn)
					target_buttons.append(p_btn)
		else:
			var e_btn: Button = Button.new()
			e_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var mob_prefix: String = ("▶ " + str(e_idx + 1) + ". ") if living_enemies_count > 1 else ""
			e_btn.text = mob_prefix + en.data.enemy_name + " (HP: " + str(en.current_hp) + "/" + str(en.data.max_hp) + ")"
			e_btn.add_theme_font_size_override("font_size", 9)
			_style_combat_button(e_btn, &"default")
			if first_highlight_enemy < 0:
				first_highlight_enemy = e_idx
				first_highlight_slot = -1
			e_btn.focus_entered.connect(func() -> void:
				_set_highlighted_target(e_idx, -1)
			)
			e_btn.mouse_entered.connect(func() -> void:
				_set_highlighted_target(e_idx, -1)
			)
			e_btn.pressed.connect(func() -> void:
				AudioManager.play_sfx("ui_click")
				_selected_enemy_index = e_idx
				_selected_part_slot = PartData.PartSlot.BODY
				_start_player_qte()
			)
			_target_box.add_child(e_btn)
			target_buttons.append(e_btn)

	var back_btn: Button = Button.new()
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.text = "◀ Назад к навыкам [B / ESC]"
	back_btn.add_theme_font_size_override("font_size", 9)
	_style_combat_button(back_btn, &"back")
	back_btn.focus_entered.connect(func() -> void:
		_clear_highlighted_target()
	)
	back_btn.mouse_entered.connect(func() -> void:
		_clear_highlighted_target()
	)
	back_btn.pressed.connect(func() -> void:
		_begin_player_turn(_active_cat_index)
	)
	_target_box.add_child(back_btn)
	target_buttons.append(back_btn)

	var t_hint: Label = Label.new()
	var is_touch_t: bool = (SaveManager.settings != null and SaveManager.settings.touch_controls_enabled)
	t_hint.text = "[D-Pad/Стик] Выбор | [A] Удар | [B] Назад" + (" | [Тач]" if is_touch_t else "")
	t_hint.add_theme_font_size_override("font_size", 7)
	t_hint.add_theme_color_override("font_color", Color(0.45, 0.72, 0.88, 0.8))
	_target_box.add_child(t_hint)

	_link_button_focus_neighbors(target_buttons)
	_focus_first_target_button()
	if first_highlight_enemy >= 0:
		_set_highlighted_target(first_highlight_enemy, first_highlight_slot)
	call_deferred("_reclaim_combat_menu_focus")

	if has_modular_enemy:
		await TutorialOverlay.show_if_needed(self, &"elite_targeting")
		if not is_inside_tree():
			return
		_reclaim_combat_menu_focus()
		call_deferred("_reclaim_combat_menu_focus")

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

func _focus_first_action_button() -> void:
	if _action_box == null or not _action_box.visible:
		return
	for child: Node in _action_box.get_children():
		if child is Button and not (child as Button).disabled:
			(child as Button).grab_focus()
			return

func _focus_first_target_button() -> void:
	if _target_box == null or not _target_box.visible:
		return
	for child: Node in _target_box.get_children():
		if child is Button and not (child as Button).disabled:
			(child as Button).grab_focus()
			return
		elif child is HBoxContainer:
			for sub: Node in child.get_children():
				if sub is Button and not (sub as Button).disabled:
					(sub as Button).grab_focus()
					return

func _reclaim_combat_menu_focus() -> void:
	if not is_inside_tree():
		return
	if _end_overlay != null and _end_overlay.visible:
		_focus_end_overlay_btn()
		return
	if _target_box != null and _target_box.visible:
		_focus_first_target_button()
		return
	if _action_box != null and _action_box.visible:
		_focus_first_action_button()
		return

func _is_node_in_combat_menu(ctrl: Control) -> bool:
	if ctrl == null:
		return false
	if ctrl == _pause_btn:
		return true
	if _target_box != null and _target_box.visible and _target_box.is_ancestor_of(ctrl):
		return true
	if _action_box != null and _action_box.visible and _action_box.is_ancestor_of(ctrl):
		return true
	if _end_overlay != null and _end_overlay.visible and _end_overlay.is_ancestor_of(ctrl):
		return true
	return false

func _style_combat_button(btn: Button, style_variant: StringName = &"default") -> void:
	if btn == null:
		return

	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.focus_mode = Control.FOCUS_ALL

	var normal_box: StyleBoxFlat = StyleBoxFlat.new()
	var hover_box: StyleBoxFlat = StyleBoxFlat.new()
	var focus_box: StyleBoxFlat = StyleBoxFlat.new()
	var pressed_box: StyleBoxFlat = StyleBoxFlat.new()
	var disabled_box: StyleBoxFlat = StyleBoxFlat.new()

	for box: StyleBoxFlat in [normal_box, hover_box, focus_box, pressed_box, disabled_box]:
		box.set_corner_radius_all(3)
		box.content_margin_left = 6
		box.content_margin_right = 6
		box.content_margin_top = 3
		box.content_margin_bottom = 3

	if style_variant == &"fusion":
		normal_box.bg_color = Color(0.18, 0.15, 0.06, 0.92)
		normal_box.border_color = Color(0.85, 0.72, 0.22, 0.9)
		normal_box.set_border_width_all(1)

		hover_box.bg_color = Color(0.28, 0.23, 0.08, 0.98)
		hover_box.border_color = Color(1.0, 0.9, 0.35, 1.0)
		hover_box.set_border_width_all(2)

		focus_box.bg_color = Color(0.35, 0.28, 0.1, 1.0)
		focus_box.border_color = Color(1.0, 0.96, 0.45, 1.0)
		focus_box.set_border_width_all(2)
		focus_box.set_expand_margin_all(2)

		pressed_box.bg_color = Color(0.5, 0.4, 0.15, 1.0)
		pressed_box.border_color = Color(1.0, 1.0, 0.8, 1.0)
		pressed_box.set_border_width_all(2)

		btn.add_theme_color_override("font_color", Color(1.0, 0.92, 0.4))
		btn.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 0.7))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.6))
	elif style_variant == &"back":
		normal_box.bg_color = Color(0.14, 0.09, 0.12, 0.92)
		normal_box.border_color = Color(0.55, 0.32, 0.42, 0.85)
		normal_box.set_border_width_all(1)

		hover_box.bg_color = Color(0.24, 0.13, 0.18, 0.98)
		hover_box.border_color = Color(0.85, 0.45, 0.58, 1.0)
		hover_box.set_border_width_all(2)

		focus_box.bg_color = Color(0.3, 0.15, 0.22, 1.0)
		focus_box.border_color = Color(1.0, 0.55, 0.7, 1.0)
		focus_box.set_border_width_all(2)
		focus_box.set_expand_margin_all(2)

		pressed_box.bg_color = Color(0.45, 0.2, 0.3, 1.0)
		pressed_box.border_color = Color(1.0, 0.85, 0.9, 1.0)
		pressed_box.set_border_width_all(2)

		btn.add_theme_color_override("font_color", Color(0.95, 0.78, 0.85))
		btn.add_theme_color_override("font_focus_color", Color(1.0, 0.9, 0.95))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.9))
	else:
		normal_box.bg_color = Color(0.08, 0.12, 0.18, 0.92)
		normal_box.border_color = Color(0.24, 0.46, 0.68, 0.85)
		normal_box.set_border_width_all(1)

		hover_box.bg_color = Color(0.15, 0.25, 0.38, 0.98)
		hover_box.border_color = Color(0.4, 0.82, 1.0, 1.0)
		hover_box.set_border_width_all(2)

		focus_box.bg_color = Color(0.18, 0.32, 0.52, 1.0)
		focus_box.border_color = Color(0.35, 0.95, 1.0, 1.0)
		focus_box.set_border_width_all(2)
		focus_box.set_expand_margin_all(2)

		pressed_box.bg_color = Color(0.26, 0.48, 0.75, 1.0)
		pressed_box.border_color = Color(0.8, 0.96, 1.0, 1.0)
		pressed_box.set_border_width_all(2)

		btn.add_theme_color_override("font_color", Color(0.88, 0.93, 1.0))
		btn.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 0.35))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.55))

	disabled_box.bg_color = Color(0.05, 0.07, 0.1, 0.6)
	disabled_box.border_color = Color(0.2, 0.22, 0.28, 0.45)
	disabled_box.set_border_width_all(1)
	btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.45, 0.5, 0.65))

	btn.add_theme_stylebox_override("normal", normal_box)
	btn.add_theme_stylebox_override("hover", hover_box)
	btn.add_theme_stylebox_override("focus", focus_box)
	btn.add_theme_stylebox_override("pressed", pressed_box)
	btn.add_theme_stylebox_override("disabled", disabled_box)

func _unhandled_input(event: InputEvent) -> void:
	if _target_box != null and _target_box.visible:
		var is_b_pressed: bool = (
			event is InputEventJoypadButton
			and (event as InputEventJoypadButton).pressed
			and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B
		)
		if event.is_action_pressed(&"ui_cancel") or is_b_pressed:
			AudioManager.play_sfx("ui_click")
			_begin_player_turn(_active_cat_index)
			get_viewport().set_input_as_handled()
			return

	if _fsm != null and (
		_fsm.current_state == CombatFSM.State.PLAYER_SELECT_ACTION
		or _fsm.current_state == CombatFSM.State.PLAYER_SELECT_TARGET
	):
		var current_focus: Control = get_viewport().gui_get_focus_owner()
		if current_focus == null or (not _is_node_in_combat_menu(current_focus)):
			if event.is_action(&"pause"):
				return
			if event is InputEventJoypadButton:
				var jb_btn: int = (event as InputEventJoypadButton).button_index
				if jb_btn in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]:
					return
			var is_joy_btn: bool = (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed)
			var is_joy_stick: bool = (event is InputEventJoypadMotion and abs((event as InputEventJoypadMotion).axis_value) > 0.35)
			var is_ui_nav: bool = (
				event.is_action_pressed(&"ui_up")
				or event.is_action_pressed(&"ui_down")
				or event.is_action_pressed(&"ui_left")
				or event.is_action_pressed(&"ui_right")
				or event.is_action_pressed(&"ui_accept")
			)
			if is_joy_btn or is_joy_stick or is_ui_nav:
				_reclaim_combat_menu_focus()
				get_viewport().set_input_as_handled()
				return

func _start_player_qte() -> void:
	_action_box.visible = false
	_target_box.visible = false
	_clear_highlighted_target()
	_refresh_combat_outlines()
	if _selected_skill.qte_profile == SkillData.QTEProfile.NONE:
		_on_qte_completed(1.0, "АВТО", 5)
		return
	await TutorialOverlay.show_if_needed(self, &"qte_timing")
	if not is_inside_tree():
		return
	_fsm.transition_to(CombatFSM.State.QTE_ATTACK_PHASE)
	_qte.start_qte(_selected_skill.skill_name)

func _on_qte_completed(multiplier: float, rating_label: String, bonus_sync: int) -> void:
	_last_qte_mult = multiplier
	_fsm.transition_to(CombatFSM.State.RESOLVE_PLAYER_DAMAGE)

	var is_crit_sync: bool = multiplier >= 1.4 or rating_label.begins_with("КРИТ-СИНХРО")
	if is_crit_sync:
		# Тряска экрана (screenshake) при идеальном QTE-ударе («Крит-Синхро») (Issue #11)
		_trigger_screenshake(7.5, 0.25)

	# Отдача назад при выстреле/ударе кота (Issue #11)
	_play_cat_attack_recoil(_active_cat_index)

	var cat: CatMechInstance = _party[_active_cat_index]
	var sk: SkillData = _selected_skill
	var was_fusion_turn: bool = _pyramid_active and (_is_cat_in_active_fusion(cat) or _fusion_just_activated)
	if was_fusion_turn and _fusion_docking_active:
		complete_fusion_docking_immediately(false)
	_fusion_just_activated = false
	if not _pyramid_active and _pyramid_overheat_rounds <= 0:
		SaveManager.add_sync(sk.sync_gain + bonus_sync)

	var active_tape: MusicTapeData = SaveManager.get_active_tape()
	var aura_dmg_mult: float = 1.0
	if active_tape != null and active_tape.passive_aura_type == &"TRIUMPH_AURA":
		aura_dmg_mult += float(active_tape.passive_aura_value) / 100.0
	var scaled_dmg: int = int(round(float(sk.base_damage) * multiplier * aura_dmg_mult))
	var active_fusion_tier: int = _get_active_fusion_tier_for_turn(was_fusion_turn)
	var alive_party_ids: Array[StringName] = _get_alive_party_ids()
	var log_parts: PackedStringArray = PackedStringArray()
	log_parts.append(cat.display_name + " -> " + sk.skill_name + " [" + rating_label + "]")

	var attacker_pos: Vector2 = Vector2(112, 148)
	if was_fusion_turn and _pyramid_sprite != null:
		attacker_pos = _pyramid_sprite.position
	elif _active_cat_index >= 0 and _active_cat_index < _cat_rigs.size():
		attacker_pos = (_cat_rigs[_active_cat_index]["root"] as Node2D).position
	var vfx_parent: Node = _vfx_layer if _vfx_layer != null else self

	if sk.target_type == SkillData.TargetType.ALL_ALLIES or sk.target_type == SkillData.TargetType.SELF:
		AudioManager.play_sfx("heal")
		var ally_positions: Array[Vector2] = []
		for a_i: int in range(_party.size()):
			var ally: CatMechInstance = _party[a_i]
			if not ally.is_alive():
				continue
			var sh_amt: int = int(round(float(sk.shield_amount) * multiplier))
			var h_amt: int = int(round(float(sk.heal_amount) * multiplier))
			if sh_amt > 0:
				ally.shield += sh_amt
			if h_amt > 0:
				ally.body_part.repair(h_amt)
			if sk.status_effect == SkillData.StatusEffect.CLEANSE:
				ally.clear_debuffs()
			elif sk.status_effect == SkillData.StatusEffect.SPEED_UP:
				ally.speed_buff_turns = maxi(ally.speed_buff_turns, sk.status_stacks)

			if a_i < _cat_rigs.size():
				var ally_pos: Vector2 = (_cat_rigs[a_i]["root"] as Node2D).position
				ally_positions.append(ally_pos)
				if h_amt > 0:
					spawn_damage_number(ally_pos, "+" + str(h_amt) + " HP", Color(0.35, 1.0, 0.55), false)
				if sh_amt > 0:
					spawn_damage_number(ally_pos + Vector2(0, -10 if h_amt > 0 else 0), "+ЩИТ " + str(sh_amt), Color(0.35, 0.85, 1.0), false)
		CombatVFX.spawn_skill_vfx(vfx_parent, sk.skill_id, attacker_pos, ally_positions, is_crit_sync, false)
		log_parts.append("Поддержка отряда выполнена!")
	elif sk.target_type == SkillData.TargetType.ALL_ENEMIES:
		AudioManager.play_sfx("laser")
		var aoe_target_positions: Array[Vector2] = []
		for e_pos_idx: int in range(_enemies.size()):
			if _enemies[e_pos_idx].is_alive() and e_pos_idx < _enemy_rigs.size():
				aoe_target_positions.append((_enemy_rigs[e_pos_idx]["root"] as Node2D).position)
		CombatVFX.spawn_skill_vfx(vfx_parent, sk.skill_id, attacker_pos + Vector2(14, -4), aoe_target_positions, is_crit_sync, false)
		var finisher_target: EnemyInstance = null
		for e_idx: int in range(_enemies.size()):
			var en: EnemyInstance = _enemies[e_idx]
			if not en.is_alive():
				continue
			var res: Dictionary = en.take_damage(
				scaled_dmg,
				PartData.PartSlot.BODY,
				sk.ignore_armor,
				cat.cat_id,
				active_fusion_tier,
				alive_party_ids
			)
			if bool(res.get("ejected", false)):
				var alert_text_aoe: String = String(res.get("floating_text", "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!"))
				AudioManager.play_sfx(String(res.get("sfx", "dissonance")))
				if e_idx < _enemy_rigs.size():
					var erig_ej: Dictionary = _enemy_rigs[e_idx]
					var epos_ej: Vector2 = (erig_ej["root"] as Node2D).position
					if en.final_boss_controller != null:
						_play_final_boss_immune_interference_vfx(e_idx)
					else:
						_play_rig_glitch(erig_ej, 0.95, 0.45)
						_trigger_screenshake(7.0, 0.35)
					spawn_damage_number(epos_ej, alert_text_aoe, Color(1.0, 0.25, 0.4), true)
				var rej_reason_aoe: String = String(res.get("ejection_reason", "Музыка слишком слабая. Прослушивание не пройдено!"))
				var new_phase_aoe: StoryProgressionData.StoryPhase = res.get("target_story_phase", StoryProgressionData.StoryPhase.CYCLE_1_DUO) as StoryProgressionData.StoryPhase
				log_parts.append("РЕВИЗОР ЭФИРА: " + rej_reason_aoe)
				_log_label.text = " | ".join(log_parts)
				_refresh_hud()
				await get_tree().create_timer(1.2, false).timeout
				if not is_inside_tree():
					return
				if SaveManager.story_progression != null:
					SaveManager.set_story_phase(new_phase_aoe)
				SaveManager.delete_run_save()
				EventBus.request_scene_change.emit(&"HUB", {
					"ejected": true,
					"ejection_reason": rej_reason_aoe
				})
				return

			if bool(res.get("immune", false)):
				var alert_imm: String = String(res.get("floating_text", "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!"))
				AudioManager.play_sfx(String(res.get("sfx", "dissonance")))
				if e_idx < _enemy_rigs.size():
					var erig_imm: Dictionary = _enemy_rigs[e_idx]
					var epos_imm: Vector2 = (erig_imm["root"] as Node2D).position
					if en.final_boss_controller != null:
						_play_final_boss_immune_interference_vfx(e_idx)
					else:
						_play_rig_glitch(erig_imm, 0.95, 0.45)
						_trigger_screenshake(4.0, 0.2)
					spawn_damage_number(epos_imm, alert_imm, Color(1.0, 0.25, 0.4), true)
				log_parts.append(en.data.enemy_name + ": 0 УРОНА! МУЗЫКА СЛИШКОМ СЛАБАЯ!")
			else:
				_apply_skill_status_to_enemy(en, sk, multiplier)
				var dealt_dmg: int = int(res["damage"])
				log_parts.append(en.data.enemy_name + ": -" + str(dealt_dmg) + " HP")

				if e_idx < _enemy_rigs.size():
					var erig: Dictionary = _enemy_rigs[e_idx]
					var epos: Vector2 = (erig["root"] as Node2D).position
					_play_rig_hurt(erig, 5.0, PartData.PartSlot.BODY, is_crit_sync)
					spawn_damage_number(epos, ("КРИТ! -" if is_crit_sync else "-") + str(dealt_dmg), Color(1.0, 0.9, 0.25) if is_crit_sync else Color(1.0, 0.35, 0.35), is_crit_sync)
					_emit_spark_burst(epos, 16 if is_crit_sync else 8)
					if bool(res.get("gate_blocked", false)):
						AudioManager.play_sfx(String(res.get("sfx", "dissonance")))
						if en.final_boss_controller != null:
							_play_final_boss_immune_interference_vfx(e_idx)
						else:
							_play_rig_glitch(erig, 0.85, 0.4)
						spawn_damage_number(epos + Vector2(0, -14), String(res.get("floating_text", "ТРЕБУЕТСЯ СЛИЯНИЕ!")), Color(1.0, 0.55, 0.25), true)
					elif bool(res.get("phase_transition", false)):
						AudioManager.play_sfx("part_break")
						if en.final_boss_controller != null:
							_play_final_boss_phase_transition_vfx(e_idx, int(res.get("prev_phase", 1)), int(res.get("new_phase", 2)))
						spawn_damage_number(epos + Vector2(0, -14), String(res.get("floating_text", "НОВАЯ ФАЗА!")), Color(0.4, 0.95, 1.0), true)
					elif bool(res.get("finisher_triggered", false)) and en.final_boss_controller != null:
						AudioManager.play_sfx("part_break")
						_play_final_boss_phase_transition_vfx(e_idx, 4, 4)
					elif not en.is_alive():
						_emit_spark_burst(epos, 26)
						_trigger_screenshake(8.0, 0.25)

			if bool(res.get("finisher_triggered", false)) or (en.final_boss_controller != null and en.final_boss_controller.is_finisher_ready and not en.final_boss_controller.finisher_succeeded):
				finisher_target = en

		if is_crit_sync:
			trigger_hitstop(0.05)

		if finisher_target != null:
			_log_label.text = "ФИНАЛЬНЫЙ АККОРД! ВЫПОЛНИТЕ РИТМ-ДОБИВАНИЕ ВСЕМ АНСАМБЛЕМ!"
			_trigger_screenshake(10.0, 0.4)
			await get_tree().create_timer(0.4, false).timeout
			if not is_inside_tree():
				return
			await _start_ensemble_finisher(finisher_target)
			return
	else:
		AudioManager.play_sfx("laser")
		if sk.shield_amount > 0:
			cat.shield += sk.shield_amount
			var cat_pos: Vector2 = (_cat_rigs[_active_cat_index]["root"] as Node2D).position
			spawn_damage_number(cat_pos, "+ЩИТ " + str(sk.shield_amount), Color(0.35, 0.85, 1.0), false)
		if sk.status_effect == SkillData.StatusEffect.TAUNT:
			cat.taunt_turns = sk.status_stacks

		var target_en: EnemyInstance = _enemies[_selected_enemy_index]
		var actual_e_idx: int = _selected_enemy_index
		if not target_en.is_alive():
			for fallback_idx: int in range(_enemies.size()):
				if _enemies[fallback_idx].is_alive():
					target_en = _enemies[fallback_idx]
					actual_e_idx = fallback_idx
					break
		if target_en != null and target_en.is_alive():
			var hit_res: Dictionary = target_en.take_damage(
				scaled_dmg,
				_selected_part_slot,
				sk.ignore_armor,
				cat.cat_id,
				active_fusion_tier,
				alive_party_ids
			)
			# Проверка сюжетного катапультирования (ADR-002, Issue #30)
			if bool(hit_res.get("ejected", false)):
				var alert_text: String = String(hit_res.get("floating_text", "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!"))
				AudioManager.play_sfx(String(hit_res.get("sfx", "dissonance")))
				if actual_e_idx < _enemy_rigs.size():
					var erig: Dictionary = _enemy_rigs[actual_e_idx]
					var epos: Vector2 = (erig["root"] as Node2D).position
					CombatVFX.spawn_skill_vfx(vfx_parent, sk.skill_id, attacker_pos + Vector2(14, -4), [epos], is_crit_sync, false)
					if target_en.final_boss_controller != null:
						_play_final_boss_immune_interference_vfx(actual_e_idx)
					else:
						_play_rig_glitch(erig, 0.95, 0.45)
						_trigger_screenshake(7.0, 0.35)
					spawn_damage_number(epos, alert_text, Color(1.0, 0.25, 0.4), true)
				var rej_reason: String = String(hit_res.get("ejection_reason", "Музыка слишком слабая. Прослушивание не пройдено!"))
				var new_phase: StoryProgressionData.StoryPhase = hit_res.get("target_story_phase", StoryProgressionData.StoryPhase.CYCLE_1_DUO) as StoryProgressionData.StoryPhase
				log_parts.append("РЕВИЗОР ЭФИРА: " + rej_reason)
				_log_label.text = " | ".join(log_parts)
				_refresh_hud()
				await get_tree().create_timer(1.2, false).timeout
				if not is_inside_tree():
					return
				if SaveManager.story_progression != null:
					SaveManager.set_story_phase(new_phase)
				SaveManager.delete_run_save()
				EventBus.request_scene_change.emit(&"HUB", {
					"ejected": true,
					"ejection_reason": rej_reason
				})
				return

			# Проверка иммунитета к несовпадающему цвету (ADR-002, Issue #30)
			if bool(hit_res.get("immune", false)):
				var alert_text: String = String(hit_res.get("floating_text", "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!"))
				AudioManager.play_sfx(String(hit_res.get("sfx", "dissonance")))
				if actual_e_idx < _enemy_rigs.size():
					var erig: Dictionary = _enemy_rigs[actual_e_idx]
					var epos: Vector2 = (erig["root"] as Node2D).position
					CombatVFX.spawn_skill_vfx(vfx_parent, sk.skill_id, attacker_pos + Vector2(14, -4), [epos], is_crit_sync, false)
					if target_en.final_boss_controller != null:
						_play_final_boss_immune_interference_vfx(actual_e_idx)
					else:
						_play_rig_glitch(erig, 0.95, 0.45)
						_trigger_screenshake(4.0, 0.2)
					spawn_damage_number(epos, alert_text, Color(1.0, 0.25, 0.4), true)
				log_parts.append(target_en.data.enemy_name + ": 0 УРОНА! МУЗЫКА СЛИШКОМ СЛАБАЯ!")
			else:
				_apply_skill_status_to_enemy(target_en, sk, multiplier)
				var hit_slot: PartData.PartSlot = hit_res["slot"] as PartData.PartSlot
				var slot_str: String = PartData.slot_to_russian(hit_slot)
				var dealt_dmg: int = int(hit_res["damage"])
				log_parts.append(target_en.data.enemy_name + " (" + slot_str + "): -" + str(dealt_dmg) + " HP")

				var is_crit_hit: bool = is_crit_sync or bool(hit_res["triggered_mark"])
				var part_world_pos: Vector2 = Vector2(455, 132)
				if actual_e_idx < _enemy_rigs.size():
					var erig: Dictionary = _enemy_rigs[actual_e_idx]
					var epos: Vector2 = (erig["root"] as Node2D).position
					part_world_pos = _get_rig_part_world_pos(erig, hit_slot)
					CombatVFX.spawn_skill_vfx(vfx_parent, sk.skill_id, attacker_pos + Vector2(14, -4), [part_world_pos], is_crit_hit, false)
					_play_rig_hurt(erig, 6.0, hit_slot, is_crit_hit)
					var d_text: String = ("КРИТ! -" if is_crit_hit else "-") + str(dealt_dmg)
					var d_col: Color = Color(1.0, 0.9, 0.25) if is_crit_hit else Color(1.0, 0.35, 0.35)
					spawn_damage_number(epos, d_text, d_col, is_crit_hit)
					_emit_spark_burst(epos, 16 if is_crit_hit else 9)
					if bool(hit_res.get("gate_blocked", false)):
						AudioManager.play_sfx(String(hit_res.get("sfx", "dissonance")))
						if target_en.final_boss_controller != null:
							_play_final_boss_immune_interference_vfx(actual_e_idx)
						else:
							_play_rig_glitch(erig, 0.85, 0.4)
						spawn_damage_number(epos + Vector2(0, -14), String(hit_res.get("floating_text", "ТРЕБУЕТСЯ СЛИЯНИЕ!")), Color(1.0, 0.55, 0.25), true)
					elif bool(hit_res.get("phase_transition", false)):
						AudioManager.play_sfx("part_break")
						if target_en.final_boss_controller != null:
							_play_final_boss_phase_transition_vfx(actual_e_idx, int(hit_res.get("prev_phase", 1)), int(hit_res.get("new_phase", 2)))
						spawn_damage_number(epos + Vector2(0, -14), String(hit_res.get("floating_text", "НОВАЯ ФАЗА!")), Color(0.4, 0.95, 1.0), true)
					elif bool(hit_res.get("finisher_triggered", false)) and target_en.final_boss_controller != null:
						AudioManager.play_sfx("part_break")
						_play_final_boss_phase_transition_vfx(actual_e_idx, 4, 4)

				if bool(hit_res["triggered_mark"]):
					if not _pyramid_active and _pyramid_overheat_rounds <= 0:
						SaveManager.add_sync(15)
					log_parts.append("КОМБО ПО МЕТКЕ!")
				if bool(hit_res["just_broken"]) and target_en.is_modular():
					AudioManager.play_sfx("part_break")
					EventBus.enemy_part_destroyed.emit(actual_e_idx, int(hit_res["slot"]))
					log_parts.append("ДЕТАЛЬ [" + slot_str + "] ОТСТРЕЛЕНА!")
					# Тряска экрана, разлёт обломков и Hitstop при взрыве детали (Issue #11 / #62)
					_trigger_screenshake(9.0, 0.3)
					trigger_hitstop(0.06)
					if actual_e_idx < _enemy_rigs.size():
						var epos: Vector2 = (_enemy_rigs[actual_e_idx]["root"] as Node2D).position
						CombatVFX.spawn_part_debris_burst(vfx_parent, part_world_pos, hit_slot, true)
						_emit_spark_burst(epos, 28)
						spawn_damage_number(epos + Vector2(0, -14), "СЛОМАН!", Color(1.0, 0.25, 0.25), true)
				else:
					if is_crit_sync:
						trigger_hitstop(0.05)
					if not target_en.is_alive():
						_trigger_screenshake(8.0, 0.25)
						if actual_e_idx < _enemy_rigs.size():
							var epos: Vector2 = (_enemy_rigs[actual_e_idx]["root"] as Node2D).position
							_emit_spark_burst(epos, 26)

			# Проверка активации 4-нотного добивания (Ensemble Finisher, Issue #30)
			if bool(hit_res.get("finisher_triggered", false)) or (target_en.final_boss_controller != null and target_en.final_boss_controller.is_finisher_ready and not target_en.final_boss_controller.finisher_succeeded):
				_log_label.text = "ФИНАЛЬНЫЙ АККОРД! ВЫПОЛНИТЕ РИТМ-ДОБИВАНИЕ ВСЕМ АНСАМБЛЕМ!"
				_trigger_screenshake(10.0, 0.4)
				await get_tree().create_timer(0.4, false).timeout
				if not is_inside_tree():
					return
				await _start_ensemble_finisher(target_en)
				return

	_log_label.text = " | ".join(log_parts)
	_refresh_hud()

	# Многоходовые слияния (T1/T2: 2 хода, T3: 3 хода) против legacy single-shot вызова (Issue #26 / #29)
	if _pyramid_active and was_fusion_turn:
		if _pyramid_single_shot_mode:
			_deactivate_bremen_pyramid()
		else:
			_pyramid_action_used = true

	await get_tree().create_timer(0.65, false).timeout
	if not is_inside_tree():
		return
	_advance_turn()

func _apply_skill_status_to_enemy(en: EnemyInstance, sk: SkillData, mult: float) -> void:
	if not en.is_alive():
		return
	match sk.status_effect:
		SkillData.StatusEffect.MARK:
			en.marked = true
		SkillData.StatusEffect.BLEED:
			en.bleed_stacks += sk.status_stacks
		SkillData.StatusEffect.STUN:
			if mult >= 1.1 or _rng.randf() < 0.65:
				en.stunned = true

# --- Ход врага и мини-игра уворота DodgeArena ---

func _begin_enemy_turn(enemy_index: int) -> void:
	_active_enemy_index = enemy_index
	_fsm.transition_to(CombatFSM.State.ENEMY_AI_SELECT)
	_action_box.visible = false
	_target_box.visible = false
	_update_turn_order_header()

	var en: EnemyInstance = _enemies[enemy_index]
	_enemy_skill = en.choose_next_skill(_rng)
	_defending_cat_index = _pick_target_cat_index()
	var defender: CatMechInstance = _party[_defending_cat_index]

	# Отдача назад врага при атаке (Issue #11)
	_play_enemy_attack_recoil(enemy_index)

	var target_is_totem: bool = _pyramid_active and (
		_is_cat_in_active_fusion(defender)
		or (_fusion_controller != null and _fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY)
	)
	if enemy_index >= 0 and enemy_index < _enemy_rigs.size():
		var atk_erig: Dictionary = _enemy_rigs[enemy_index]
		var atk_epos: Vector2 = (atk_erig["root"] as Node2D).position
		var def_pos: Vector2 = (
			(_pyramid_sprite.position if _pyramid_sprite != null else Vector2(112, 148))
			if target_is_totem
			else (
				(_cat_rigs[_defending_cat_index]["root"] as Node2D).position
				if _defending_cat_index < _cat_rigs.size()
				else Vector2(112, 148)
			)
		)
		var e_vfx_parent: Node = _vfx_layer if _vfx_layer != null else self
		var e_skill_id: StringName = _enemy_skill.skill_id if _enemy_skill != null else &"enemy_laser_barrage"
		CombatVFX.spawn_skill_vfx(e_vfx_parent, e_skill_id, atk_epos + Vector2(-14, -4), [def_pos], false, true)
		var is_sat_enemy: bool = (
			en.data != null
			and (
				en.data.enemy_id == &"boss_satellite"
				or en.data.enemy_id == &"boss_censor"
				or en.data.sprite_prefix == "boss_satellite"
			)
		)
		if is_sat_enemy:
			_play_rig_glitch(atk_erig, 0.82, 0.5)
	var target_title: String = (
		(CombatFusionController.get_tier_title(_fusion_controller.current_tier) if (_fusion_controller != null and _fusion_controller.is_active()) else "ПИРАМИДА БРЕМЕНА")
		if target_is_totem
		else defender.display_name
	)
	_log_label.text = (
		en.data.enemy_name + " применяет «" + _enemy_skill.skill_name
		+ "» по " + target_title + "! Уклоняйтесь в боксе!"
	)
	_refresh_hud()

	await get_tree().create_timer(0.55, false).timeout
	if not is_inside_tree():
		return
	await TutorialOverlay.show_if_needed(self, &"dodge_segments")
	if not is_inside_tree():
		return
	_fsm.transition_to(CombatFSM.State.SPAWN_DODGE_BOX)
	_fsm.transition_to(CombatFSM.State.DODGE_REALTIME_MINIGAME)

	var chosen_pattern: Variant = en.data.dodge_pattern_id
	if not _enemy_skill.dodge_patterns.is_empty():
		chosen_pattern = _enemy_skill.dodge_patterns
	elif _enemy_skill.dodge_pattern_id != &"":
		chosen_pattern = _enemy_skill.dodge_pattern_id
	elif not en.data.dodge_patterns.is_empty():
		chosen_pattern = en.data.dodge_patterns

	var raw_skill_dmg: int = _enemy_skill.base_damage if _enemy_skill != null else 12
	var final_enemy_dmg: int = int(round(float(raw_skill_dmg) * SaveManager.get_enemy_damage_mult()))
	_dodge_arena.start_dodge(
		target_title,
		chosen_pattern,
		final_enemy_dmg,
		1.0 if target_is_totem else defender.get_dodge_speed_multiplier(),
		3.5,
		_build_dodge_segment_ratios(defender, target_is_totem)
	)

func _build_dodge_segment_ratios(defender: CatMechInstance, is_totem: bool) -> Dictionary:
	if is_totem:
		var totem_ratio: float = clampf(float(_pyramid_current_hp) / float(maxi(1, _pyramid_max_hp)), 0.0, 1.0)
		return {
			PartData.PartSlot.ARMS: totem_ratio,
			PartData.PartSlot.BODY: totem_ratio,
			PartData.PartSlot.LEGS: totem_ratio
		}
	var ratios: Dictionary = {
		PartData.PartSlot.ARMS: 1.0,
		PartData.PartSlot.BODY: 1.0,
		PartData.PartSlot.LEGS: 1.0
	}
	if defender == null:
		return ratios
	for slot: PartData.PartSlot in [PartData.PartSlot.ARMS, PartData.PartSlot.BODY, PartData.PartSlot.LEGS]:
		var part: PartInstance = defender.get_part(slot)
		if part == null or part.is_broken():
			ratios[slot] = 0.0
		else:
			ratios[slot] = clampf(float(part.current_hp) / float(maxi(1, part.get_max_hp())), 0.0, 1.0)
	return ratios

func _pick_target_cat_index() -> int:
	# Тир 2 (Робокотопсоосёл) автоматически провоцирует врагов на тотем (ADR-002 Section 2.2)
	if _pyramid_active and _fusion_controller != null and _fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY:
		for fi: int in range(_party.size()):
			if _party[fi].is_alive() and _is_cat_in_active_fusion(_party[fi]):
				return fi
	# Сначала проверяем котов с активной провокацией (Taunt)
	var taunt_indices: Array[int] = []
	var alive_indices: Array[int] = []
	for i: int in range(_party.size()):
		if _party[i].is_alive():
			alive_indices.append(i)
			if _party[i].taunt_turns > 0:
				taunt_indices.append(i)
	if not taunt_indices.is_empty():
		return taunt_indices[_rng.randi_range(0, taunt_indices.size() - 1)]
	if not alive_indices.is_empty():
		return alive_indices[_rng.randi_range(0, alive_indices.size() - 1)]
	return 0

func _on_dodge_part_hit(slot: PartData.PartSlot, raw_damage: int) -> void:
	# Если удар приходится по участнику активного слияния (или тотему с провокацией) — маршрутизируем в общий пул (Issue #9 / #29)
	var hit_defender: CatMechInstance = _party[_defending_cat_index] if (_defending_cat_index >= 0 and _defending_cat_index < _party.size()) else null
	var route_to_totem: bool = _pyramid_active and (
		hit_defender == null
		or _is_cat_in_active_fusion(hit_defender)
		or (_fusion_controller != null and _fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY)
	)
	if route_to_totem:
		if _pyramid_current_hp <= 0:
			_dodge_arena.call_deferred("force_finish")
			return
		var pyr_res: Dictionary = apply_pyramid_damage(raw_damage, false)
		var dealt_pyr: int = int(pyr_res["damage"])
		var s_name_pyr: String = PartData.slot_to_russian(slot)
		_dodge_arena.set_segment_states(_build_dodge_segment_ratios(hit_defender, true))
		_log_label.text = (
			"ПОПАДАНИЕ по тотему «Пирамида Бремена» [" + s_name_pyr + "]: -"
			+ str(dealt_pyr) + " HP из общего пула (" + str(_pyramid_current_hp) + "/" + str(_pyramid_max_hp) + ")!"
		)
		if bool(pyr_res["totem_destroyed"]):
			_log_label.text += " ТОТЕМ РАЗРУШЕН!"
			_dodge_arena.call_deferred("force_finish")
		return

	var defender: CatMechInstance = _party[_defending_cat_index]
	if not defender.is_alive():
		_dodge_arena.call_deferred("force_finish")
		return
	var res: Dictionary = defender.apply_part_damage(slot, raw_damage, false)
	_dodge_arena.set_segment_states(_build_dodge_segment_ratios(defender, false))
	var actual_slot: PartData.PartSlot = int(res["slot"]) as PartData.PartSlot
	var dealt: int = int(res["damage"])
	var part_obj: PartInstance = defender.get_part(actual_slot)

	# Встряска спрайта кота, вспышка, цифра урона и партиклы искр (Issue #11)
	if _defending_cat_index < _cat_rigs.size():
		var def_rig: Dictionary = _cat_rigs[_defending_cat_index]
		_play_rig_hurt(def_rig, 5.0, actual_slot)
		var cpos: Vector2 = (def_rig["root"] as Node2D).position
		spawn_damage_number(cpos, "-" + str(dealt), Color(1.0, 0.4, 0.4), false)
		_emit_spark_burst(cpos, 10)

	EventBus.cat_part_damaged.emit(defender.cat_id, int(actual_slot), dealt, part_obj.current_hp)
	var s_name: String = PartData.slot_to_russian(actual_slot)
	_log_label.text = "ПОПАДАНИЕ в [" + s_name + "] (" + defender.display_name + "): -" + str(dealt) + " HP!"

	if bool(res["just_broken"]):
		AudioManager.play_sfx("part_break")
		EventBus.cat_part_destroyed.emit(defender.cat_id, int(actual_slot))
		_log_label.text += " ДЕТАЛЬ [" + s_name + "] РАЗРУШЕНА!"
		# Тряска экрана, разлёт обломков и Hitstop при взрыве детали (Issue #11 / #62)
		_trigger_screenshake(9.0, 0.3)
		trigger_hitstop(0.055)
		if _defending_cat_index < _cat_rigs.size():
			var cpos: Vector2 = (_cat_rigs[_defending_cat_index]["root"] as Node2D).position
			var part_pos: Vector2 = _get_rig_part_world_pos(_cat_rigs[_defending_cat_index], actual_slot)
			CombatVFX.spawn_part_debris_burst(_vfx_layer if _vfx_layer != null else self, part_pos, actual_slot, false)
			_emit_spark_burst(cpos, 28)
			spawn_damage_number(cpos + Vector2(0, -14), "СЛОМАН!", Color(1.0, 0.25, 0.25), true)

	_refresh_hud()

	# Если Корпус защищающегося кота выбит до 0 HP — немедленно завершаем обстрел!
	if not defender.is_alive():
		_log_label.text += " КОРПУС ВЫБИТ!"
		_dodge_arena.call_deferred("force_finish")

func _on_dodge_finished(total_hits: int) -> void:
	_fsm.transition_to(CombatFSM.State.RESOLVE_PART_DAMAGE)
	if total_hits == 0:
		if not _pyramid_active and _pyramid_overheat_rounds <= 0:
			SaveManager.add_sync(10)
			_log_label.text = "ИДЕАЛЬНОЕ УКЛОНЕНИЕ! Ни один снаряд не задел кота (+10 Гармонии)!"
		else:
			_log_label.text = "ИДЕАЛЬНОЕ УКЛОНЕНИЕ! Ни один снаряд не задел кота!"
	_refresh_hud()
	await get_tree().create_timer(0.45, false).timeout
	if not is_inside_tree():
		return
	_advance_turn()

# --- Проверка окончания боя ---

func _check_battle_end() -> bool:
	_fsm.transition_to(CombatFSM.State.CHECK_BATTLE_END)

	var any_enemy_alive: bool = false
	for en: EnemyInstance in _enemies:
		if en.is_alive():
			any_enemy_alive = true
			break

	var any_cat_alive: bool = false
	if _pyramid_active:
		any_cat_alive = _pyramid_current_hp > 0
	else:
		for cat: CatMechInstance in _party:
			if cat.is_alive():
				any_cat_alive = true
				break

	if not any_enemy_alive:
		_handle_victory()
		return true

	if not any_cat_alive:
		_handle_defeat()
		return true

	return false

func _handle_victory() -> void:
	complete_fusion_docking_immediately(false)
	if _pyramid_active:
		_deactivate_bremen_pyramid()
	SaveManager.clear_battle_checkpoint()
	_fsm.transition_to(CombatFSM.State.VICTORY)
	_clear_highlighted_target()
	_refresh_combat_outlines()
	_action_box.visible = false
	_target_box.visible = false

	var total_scrap: int = 0
	var total_cores: int = 0
	var was_boss: bool = false
	var was_elite: bool = false

	for en: EnemyInstance in _enemies:
		if en.data != null:
			total_scrap += en.data.scrap_reward
			total_cores += en.data.core_reward
			if en.data.is_boss:
				was_boss = true
			if en.data.is_elite:
				was_elite = true

	SaveManager.record_enemies_defeated(_enemies.size())
	SaveManager.add_run_scrap(total_scrap)
	SaveManager.add_meta_rewards(total_scrap / 2, total_cores)

	var dropped_part_name: String = ""
	if was_elite or was_boss or _rng.randf() < 0.45:
		var loot_pool: Array[PartData] = [
			DataCatalog.get_part("titan_body"),
			DataCatalog.get_part("titan_arms"),
			DataCatalog.get_part("titan_legs"),
			DataCatalog.get_part("scrap_arms")
		]
		var picked: PartData = loot_pool[_rng.randi_range(0, loot_pool.size() - 1)]
		if picked != null:
			SaveManager.spare_parts_inventory.append({
				"part_id": String(picked.part_id),
				"current_hp": picked.max_hp
			})
			dropped_part_name = picked.part_name

	EventBus.battle_finished.emit(true, total_scrap, total_cores, dropped_part_name)

	_end_overlay.visible = true
	_epilogue_btn.visible = false
	call_deferred("_focus_end_overlay_btn")
	for conn: Dictionary in _end_btn.pressed.get_connections():
		_end_btn.pressed.disconnect(conn["callable"] as Callable)
	for econn: Dictionary in _epilogue_btn.pressed.get_connections():
		_epilogue_btn.pressed.disconnect(econn["callable"] as Callable)

	if was_boss:
		var current_sec: int = clampi(SaveManager.current_sector, 1, 3)
		var postlude_path: String = "res://data/dialogues/boss_postlude_sector" + str(current_sec) + ".dtl"

		var enemy_boss_id_pre: String = ""
		for en_pre: EnemyInstance in _enemies:
			if en_pre != null and en_pre.data != null and en_pre.data.is_boss:
				enemy_boss_id_pre = String(en_pre.data.enemy_id)
				break
		if enemy_boss_id_pre == "":
			enemy_boss_id_pre = String(_battle_payload.get("boss_id", ""))

		if enemy_boss_id_pre != "boss_censor" and (SaveManager.current_sector >= 3 or current_sec >= 3 or _is_final_boss_battle()):
			var victory_stats: Dictionary = SaveManager.complete_run_victory()
			_end_overlay.position = Vector2(60, 26)
			_end_overlay.size = Vector2(520, 298)
			if _end_art_rect != null and ResourceLoader.exists("res://assets/photos/5-4-trubadur-win.jpg"):
				_end_art_rect.texture = ResourceLoader.load("res://assets/photos/5-4-trubadur-win.jpg") as Texture2D
				_end_art_rect.visible = true
			_end_title.text = "СИГНАЛ SOS БРЕМЕН-4 ПЕРЕДАН В ОТКРЫТЫЙ КОСМОС!"
			_end_title.add_theme_font_size_override("font_size", 13)
			_end_title.add_theme_color_override("font_color", Color(0.3, 1.0, 0.55))
			_end_desc.add_theme_font_size_override("font_size", 9)
			_end_desc.text = (
				"Надзиратель «Спящий спутник» повержен! Аварийный маяк «Бремен-4» вещает в глубокий космос!\n\n"
				+ "=== СТАТИСТИКА ЗАБЕГА ===\n"
				+ "• Потраченное время: " + String(victory_stats["formatted_time"]) + "\n"
				+ "• Побеждено врагов: " + str(victory_stats["enemies_defeated"]) + "\n"
				+ "• Спасенные детали: " + str(victory_stats["total_salvaged_parts"])
				+ " (в строю: " + str(victory_stats["intact_party_parts"])
				+ ", в трюме: " + str(victory_stats["spare_parts_count"]) + ")\n"
				+ "• Заработанные ресурсы: +" + str(victory_stats["run_scrap_earned"]) + " Лома | +"
				+ str(victory_stats["run_cores_earned"]) + " Ядер ИИ\n"
				+ "• Мета-бонус эвакуации: +" + str(victory_stats["bonus_titanium_scrap"]) + " Титанового сплава, +"
				+ str(victory_stats["bonus_ai_cores"]) + " Ядер ИИ\n"
				+ "• Успешных эвакуаций: " + str(victory_stats["successful_evacuations"]) + "\n"
				+ "• Текущий цикл сложности: " + ("Обычный (Цикл 0)" if SaveManager.ng_cycle == 0 else ("NG+ Цикл " + str(SaveManager.ng_cycle)))
			)
			_epilogue_btn.visible = true
			_epilogue_btn.text = "СЮЖЕТНЫЙ ЭПИЛОГ: ИЗБА И РОК-КОНЦЕРТ ->"
			_epilogue_btn.pressed.connect(func() -> void:
				EventBus.request_scene_change.emit(&"VIDEO", {
					"video_path": "res://assets/videos/5-4-tubadur-win.ogv",
					"image_path": "res://assets/photos/5-4-trubadur-win.jpg",
					"title": "ТРУБАДУР ПОВЕРЖЕН // ПОБЕДА КВАРТЕТА",
					"subtitle": "Путь к лесной избе открыт...",
					"next_scene": &"EPILOGUE",
					"next_payload": {
						"act": 1,
						"source": "final_boss_victory"
					}
				})
			)
			_end_btn.text = "В ЛАГЕРЬ БРОДЯГ (ХАБ)"
			_end_btn.pressed.connect(func() -> void:
				EventBus.request_scene_change.emit(&"HUB", {})
			)
		else:
			var p_val: int = int(SaveManager.story_progression.current_phase) if SaveManager.story_progression != null else -1
			var biome_theme: String = MapGenerator.get_sector_theme(SaveManager.current_sector, p_val)
			if _battle_payload.has("biome_theme"):
				biome_theme = String(_battle_payload["biome_theme"]).to_upper()

			var enemy_boss_id: String = ""
			for en: EnemyInstance in _enemies:
				if en != null and en.data != null and en.data.is_boss:
					enemy_boss_id = String(en.data.enemy_id)
					break
			if enemy_boss_id == "":
				enemy_boss_id = String(_battle_payload.get("boss_id", ""))

			# Trigger companion rescue pipeline (Issue #31 / ADR-002)
			var rescue_res: Dictionary = SaveManager.handle_biome_boss_defeat(biome_theme, enemy_boss_id)
			_party = SaveManager.party
			_refresh_hud()
			AudioManager.sync_music_to_party(_party)

			postlude_path = String(rescue_res.get("timeline", "res://data/dialogues/dialogic_rescue_mule.dtl"))
			var timeline_id: String = String(rescue_res.get("timeline_id", "dialogic_rescue_mule"))
			var cid: String = String(rescue_res.get("companion_id", "MULE"))
			var photo_path: String = String(rescue_res.get("photo_path", ""))
			var post_title: String = String(rescue_res.get("post_title", "СЕКТОР ЗАЧИЩЕН"))

			var battle_party_size: int = _party.size()
			var has_cock: bool = false
			var has_mule: bool = false
			var has_hound: bool = false
			for c: CatMechInstance in _party:
				if c != null:
					if c.cat_id == &"COCK": has_cock = true
					if c.cat_id == &"MULE": has_mule = true
					if c.cat_id == &"HOUND": has_hound = true

			if enemy_boss_id == "boss_satellite" or cid == "HOUND":
				if has_cock or battle_party_size >= 4:
					_end_title.text = "СПУТНИК ПОВЕРЖЕН! ФИНАЛЬНЫЙ ШТУРМ КВАРТЕТА!"
					_end_btn.text = "СОКРУШИТЬ 4 СТАНЦИИ ТРУБАДУРА ->"
				elif has_mule:
					_end_title.text = "СПУТНИК ПОВЕРЖЕН! ШТУРМ ВЫШКИ ТРИО!"
					_end_btn.text = "ШТУРМОВАТЬ СТАНЦИИ ТРУБАДУРА ->"
				else:
					_end_title.text = "СПУТНИК ПОВЕРЖЕН! ПОЯВЛЕНИЕ КИБЕР-ТРУБАДУРА!"
					_end_btn.text = "УЗНАТЬ, КТО ВЫШЕЛ ИЗ ТЕНИ ->"
			elif enemy_boss_id == "boss_press" or cid == "MULE":
				_end_title.text = "ХОЗЯИН МЕЛЬНИЦЫ ПОВЕРЖЕН! ОСЁЛ M.U.L.E. СПАСЁН!"
				_end_btn.text = "СПАСТИ ОСЛА M.U.L.E. ->"
			elif enemy_boss_id == "boss_atamansha" or cid == "COCK":
				_end_title.text = "АТАМАНША ПОВЕРЖЕНА! ПЕТУХ C.O.C.K. СПАСЁН!"
				_end_btn.text = "СПАСТИ ПЕТУХА C.O.C.K. ->"
			elif enemy_boss_id == "boss_censor":
				_end_title.text = "ЦЕНЗОР СВЕРГНУТ! ПИРАМИДА БРЕМЕНА СВОБОДНА!"
				_end_btn.text = "ФИНАЛЬНЫЙ ТРИУМФ ->"
			else:
				_end_title.text = "БОСС БИОМА ПОВЕРЖЕН!"
				_end_btn.text = "СЮЖЕТ: ИТОГ БОЯ ->"

			_end_title.add_theme_color_override("font_color", Color(0.35, 0.95, 1.0))
			var drop_txt: String = ("\nНайден модуль: [" + dropped_part_name + "]!") if dropped_part_name != "" else ""
			_end_desc.text = (
				"Собрано лома: +" + str(total_scrap)
				+ ((" | Ядра ИИ: +" + str(total_cores)) if total_cores > 0 else "")
				+ drop_txt
				+ "\nРемонт +30% HP проведён для всего отряда! В отряде: " + str(SaveManager.party.size()) + " музыканта."
			)

			_end_btn.pressed.connect(func() -> void:
				if enemy_boss_id == "boss_satellite" or cid == "HOUND":
					if has_cock or battle_party_size >= 4:
						# 3.3 Cycle 2: Full Quartet destroys all 4 stations -> Trubadur defeated -> Cabin & Rock Concert!
						var concert_payload: Dictionary = {
							"act": 2,
							"source": "final_boss_victory"
						}
						var epilogue_cutscene_payload: Dictionary = {
							"image_path": "res://assets/photos/7-final.jpg",
							"title": "ВЕЛИКИЙ ПОБЕДНЫЙ РОК-КОНЦЕРТ",
							"story_stage": 4,
							"action_on_complete": "finish_run",
							"next_scene": &"EPILOGUE",
							"next_payload": concert_payload
						}
						var cabin_dialogue_payload: Dictionary = {
							"timeline": "res://data/dialogues/boss_postlude_sector3.dtl",
							"timeline_name": "boss_postlude_sector3",
							"title": "ИЗБА РАЗБОЙНИКОВ: БЕГСТВО ПОПСЫ",
							"continue_text": "ВЫЙТИ НА СЦЕНУ БРЕМЕН-4 ->",
							"next_scene": &"VIDEO",
							"next_payload": epilogue_cutscene_payload
						}
						var cabin_cutscene_payload: Dictionary = {
							"image_path": "res://assets/photos/6-1-fake-boss-apperiance.jpg",
							"title": "ИЗБА РАЗБОЙНИКОВ // ЗОЛОТОЙ АВТОТЮН",
							"next_scene": &"EVENT",
							"next_payload": cabin_dialogue_payload
						}
						var quartet_win_video_payload: Dictionary = {
							"video_path": "res://assets/videos/5-4-tubadur-win.ogv",
							"image_path": "res://assets/photos/5-4-trubadur-win.jpg",
							"title": "ТРУБАДУР ПОВЕРЖЕН // ПОБЕДА КВАРТЕТА",
							"subtitle": "Четыре генератора синхронизированы. Падение дирижёра...",
							"story_stage": 4,
							"next_scene": &"VIDEO",
							"next_payload": cabin_cutscene_payload
						}
						var trubadur_quartet_payload: Dictionary = {
							"timeline": "res://data/dialogues/boss_postlude_trubadur_quartet.dtl",
							"timeline_name": "boss_postlude_trubadur_quartet",
							"title": "СОКРУШЕНИЕ 4 СТАНЦИЙ // ТРУБАДУР ПОВЕРЖЕН",
							"continue_text": "В ИЗБУ РАДИОРУБКИ ->",
							"next_scene": &"VIDEO",
							"next_payload": quartet_win_video_payload
						}
						EventBus.request_scene_change.emit(&"VIDEO", {
							"image_path": "res://assets/photos/5-1-trubadur-full.jpg",
							"title": "ФИНАЛЬНЫЙ ШТУРМ: БРЕМЕНСКИЙ КВАРТЕТ",
							"story_stage": 4,
							"next_scene": &"EVENT",
							"next_payload": trubadur_quartet_payload
						})
						return

					elif has_mule:
						# 3.2 Cycle 1: Trio breaks 3 stations -> Green station ejects them -> wake up, go to Sector 2
						var trio_dialogue_payload: Dictionary = {
							"timeline": "res://data/dialogues/story_intro_trio.dtl",
							"timeline_name": "story_intro_trio",
							"next_scene": &"MAP",
							"next_payload": {},
							"title": "В ПОИСКАХ КЛАВИШНИКА: ПРИТОН АТАМАНШИ",
							"continue_text": "В ПРИТОН АТАМАНШИ (СЕКТОР 2) ->",
							"action_on_complete": "advance_sector"
						}
						var trio_cutscene_payload: Dictionary = {
							"video_path": "res://assets/videos/2-4-trubadur-win.ogv",
							"image_path": "res://assets/photos/2-1-cat-and-hound-together.jpg",
							"title": "ОЧНУТЬСЯ НА СВАЛКЕ // В ПОИСКАХ ПЕТУХА",
							"story_stage": 2,
							"next_scene": &"EVENT",
							"next_payload": trio_dialogue_payload
						}
						var trubadur_trio_payload: Dictionary = {
							"timeline": "res://data/dialogues/boss_postlude_trubadur_trio.dtl",
							"timeline_name": "boss_postlude_trubadur_trio",
							"title": "ШТУРМ ВЫШКИ: ТРИ СТАНЦИИ РАЗБИТЫ",
							"continue_text": "ОЧНУТЬСЯ НА СВАЛКЕ ->",
							"next_scene": &"VIDEO",
							"next_payload": trio_cutscene_payload
						}
						EventBus.request_scene_change.emit(&"VIDEO", {
							"image_path": "res://assets/photos/5-1-trubadur-full.jpg",
							"title": "ВЛАДЫКА БАШНИ: ШТУРМ ТРИО",
							"story_stage": 3,
							"next_scene": &"EVENT",
							"next_payload": trubadur_trio_payload
						})
						return

					else:
						# 3.1 Cycle 0: Solo Felix breaks Blue station -> ejected to scrap heap -> meets Hound
						var hound_dialogue_payload: Dictionary = {
							"timeline": "res://data/dialogues/story_intro_hound.dtl",
							"timeline_name": "story_intro_hound",
							"next_scene": &"MAP",
							"next_payload": {},
							"title": "АКТ 1: Встреча со Псом на свалке",
							"continue_text": "ОТПРАВИТЬСЯ В ПУТЬ ВМЕСТЕ ->",
							"action_on_complete": "advance_sector"
						}
						var hound_cutscene_payload: Dictionary = {
							"image_path": "res://assets/photos/2-1-cat-and-hound-together.jpg",
							"title": "АКТ 1: Пробуждение на свалке",
							"story_stage": 2,
							"next_scene": &"EVENT",
							"next_payload": hound_dialogue_payload
						}
						var trubadur_solo_win_video_payload: Dictionary = {
							"video_path": "res://assets/videos/1-fb-taubadur-win.ogv",
							"image_path": "res://assets/photos/1-5b-trubadur-win.jpg",
							"title": "ПРОЛОГ: УДАРНАЯ ВОЛНА ТРУБАДУРА",
							"subtitle": "Два генератора искрят. Выброс на свалку Сектора 1...",
							"next_scene": &"VIDEO",
							"next_payload": hound_cutscene_payload
						}
						var trubadur_solo_payload: Dictionary = {
							"timeline": "res://data/dialogues/boss_postlude_sputnik_solo.dtl",
							"timeline_name": "boss_postlude_sputnik_solo",
							"title": "АУДИЕНЦИЯ У ТРУБАДУРА // СИНИЙ ГЕНЕРАТОР",
							"continue_text": "ОЧНУТЬСЯ НА СВАЛКЕ ->",
							"next_scene": &"VIDEO",
							"next_payload": trubadur_solo_win_video_payload
						}
						EventBus.request_scene_change.emit(&"VIDEO", {
							"image_path": "res://assets/photos/1-4b-trubadur-apperiance.jpg",
							"title": "ВЛАДЫКА БАШНИ «БРЕМЕН-4»: КИБЕР-ТРУБАДУР",
							"story_stage": 1,
							"next_scene": &"EVENT",
							"next_payload": trubadur_solo_payload
						})
						return

				elif enemy_boss_id == "boss_press" or cid == "MULE":
					# Press defeat -> Rescue MULE cutscene & dialogue -> IMMEDIATELY launch Sputnik boss battle!
					var sputnik_battle_payload: Dictionary = {
						"node_id": SaveManager.current_node_id,
						"node_type": "BOSS",
						"boss_id": "boss_satellite",
						"biome_theme": "BLUE"
					}
					var sputnik_prelude_payload: Dictionary = {
						"timeline": "res://data/dialogues/boss_prelude_sputnik_solo.dtl",
						"timeline_name": "boss_prelude_sputnik_solo",
						"title": "ВЕРШИНА ВЫШКИ // СПЯЩИЙ СПУТНИК",
						"continue_text": "В БОЙ СО СПУТНИКОМ ->",
						"next_scene": &"BATTLE",
						"next_payload": sputnik_battle_payload
					}
					var sputnik_video_payload: Dictionary = {
						"image_path": "res://assets/photos/1-2-sputnik-apperiance.jpg",
						"title": "ВЕРШИНА ВЫШКИ: СПЯЩИЙ СПУТНИК БРЕМЕН-4",
						"next_scene": &"EVENT",
						"next_payload": sputnik_prelude_payload
					}
					var rescue_dialogue_payload: Dictionary = {
						"timeline": "res://data/dialogues/dialogic_rescue_mule.dtl",
						"timeline_name": "dialogic_rescue_mule",
						"title": "СЕКТОР 1: ПОБЕДА НАД ПРЕССОМ // СПАСЕНИЕ ОСЛА M.U.L.E.",
						"continue_text": "ШТУРМ ВЫШКИ: В БОЙ СО СПУТНИКОМ ->",
						"next_scene": &"VIDEO",
						"next_payload": sputnik_video_payload
					}
					var win_photo: String = "res://assets/photos/2-3a-press-boss-win.jpg" if ResourceLoader.exists("res://assets/photos/2-3a-press-boss-win.jpg") else photo_path
					EventBus.request_scene_change.emit(&"VIDEO", {
						"video_path": "res://assets/videos/2-3a-press-boss-win.ogv",
						"image_path": win_photo,
						"title": "СЕКТОР 1: ПОБЕДА НАД ПРЕССОМ // СПАСЕНИЕ ОСЛА M.U.L.E.",
						"story_stage": 3,
						"next_scene": &"EVENT",
						"next_payload": rescue_dialogue_payload
					})
					return

				elif enemy_boss_id == "boss_atamansha" or cid == "COCK":
					# Atamansha defeat -> Rescue COCK cutscene & dialogue -> IMMEDIATELY launch Final 4-Phase Censor Boss battle!
					var sputnik_battle_payload: Dictionary = {
						"node_id": SaveManager.current_node_id,
						"node_type": "BOSS",
						"boss_id": "boss_censor",
						"biome_theme": "BLUE"
					}
					var sputnik_prelude_payload: Dictionary = {
						"timeline": "res://data/dialogues/boss_prelude_sector3.dtl",
						"timeline_name": "boss_prelude_sector3",
						"title": "ШПИЛЬ БРЕМЕН-4 // ГЛАВНЫЙ РЕВИЗОР ЭФИРА",
						"continue_text": "ВЛОМИТЬСЯ В ОКНО (ФИНАЛЬНЫЙ БОЙ) ->",
						"next_scene": &"BATTLE",
						"next_payload": sputnik_battle_payload
					}
					var sputnik_video_payload: Dictionary = {
						"image_path": "res://assets/photos/6-1-fake-boss-apperiance.jpg",
						"title": "ШПИЛЬ БРЕМЕН-4: ХУДСОВЕТ И РЕВИЗОР ЭФИРА",
						"next_scene": &"EVENT",
						"next_payload": sputnik_prelude_payload
					}
					var rescue_dialogue_payload: Dictionary = {
						"timeline": "res://data/dialogues/dialogic_rescue_cock.dtl",
						"timeline_name": "dialogic_rescue_cock",
						"title": "СЕКТОР 2: ПОБЕДА НАД АТАМАНШЕЙ // СПАСЕНИЕ ПЕТУХА C.O.C.K.",
						"continue_text": "ШТУРМ ШПИЛЯ: ФИНАЛЬНЫЙ БОЙ КВАРТЕТА ->",
						"next_scene": &"VIDEO",
						"next_payload": sputnik_video_payload
					}
					var win_photo: String = "res://assets/photos/3-2a-atamansha-boss-win.jpg" if ResourceLoader.exists("res://assets/photos/3-2a-atamansha-boss-win.jpg") else photo_path
					EventBus.request_scene_change.emit(&"VIDEO", {
						"video_path": "res://assets/videos/3-2a-atamansha-boss-win.ogv",
						"image_path": win_photo,
						"title": "СЕКТОР 2: ПОБЕДА НАД АТАМАНШЕЙ // СПАСЕНИЕ ПЕТУХА C.O.C.K.",
						"story_stage": 4,
						"next_scene": &"EVENT",
						"next_payload": rescue_dialogue_payload
					})
					return

				elif enemy_boss_id == "boss_censor":
					var concert_payload: Dictionary = {
						"act": 2,
						"source": "final_boss_victory"
					}
					var epilogue_cutscene_payload: Dictionary = {
						"image_path": "res://assets/photos/7-final.jpg",
						"title": "ВЕЛИКИЙ ПОБЕДНЫЙ РОК-КОНЦЕРТ",
						"story_stage": 4,
						"action_on_complete": "finish_run",
						"next_scene": &"EPILOGUE",
						"next_payload": concert_payload
					}
					var postlude_payload: Dictionary = {
						"timeline": "res://data/dialogues/boss_postlude_sector3.dtl",
						"timeline_name": "boss_postlude_sector3",
						"title": "ФИНАЛ: СВЕРЖЕНИЕ ЦЕНЗОРА",
						"continue_text": "СВОБОДНЫЙ ЭФИР ->",
						"next_scene": &"VIDEO",
						"next_payload": epilogue_cutscene_payload
					}
					EventBus.request_scene_change.emit(&"VIDEO", {
						"image_path": "res://assets/photos/6-4-fake-boss-win.jpg",
						"title": "ФИНАЛ: ПОБЕДА КВАРТЕТА НАД ЦЕНЗОРОМ",
						"next_scene": &"EVENT",
						"next_payload": postlude_payload
					})
					return

				var postlude_payload: Dictionary = {
					"timeline": postlude_path,
					"timeline_name": timeline_id,
					"next_scene": &"MAP",
					"next_payload": {},
					"title": post_title,
					"continue_text": "ПЕРЕЙТИ В СЛЕДУЮЩИЙ СЕКТОР ->",
					"action_on_complete": "advance_sector"
				}
				EventBus.request_scene_change.emit(&"EVENT", postlude_payload)
			)

	else:
		_end_title.text = "ПОБЕДА В БОЮ!"
		_end_title.add_theme_color_override("font_color", Color(0.35, 0.95, 1.0))
		var drop_txt: String = ("\nНайден модуль: [" + dropped_part_name + "]!") if dropped_part_name != "" else ""
		_end_desc.text = (
			"Собрано лома: +" + str(total_scrap)
			+ ((" | Ядра ИИ: +" + str(total_cores)) if total_cores > 0 else "")
			+ drop_txt
		)
		_end_btn.text = "ВЕРНУТЬСЯ НА КАРТУ"
		_end_btn.pressed.connect(func() -> void:
			SaveManager.save_run()
			EventBus.request_scene_change.emit(&"MAP", {})
		)

func _handle_defeat() -> void:
	complete_fusion_docking_immediately(false)
	SaveManager.clear_battle_checkpoint()
	_fsm.transition_to(CombatFSM.State.DEFEAT)
	_clear_highlighted_target()
	_refresh_combat_outlines()
	_action_box.visible = false
	_target_box.visible = false

	# При гибели партии текущий сейв забега стирается, а ядра эвакуируются в Хаб (ADR-001 Section 2.8)
	SaveManager.add_meta_rewards(25, 1)
	SaveManager.delete_run_save()
	EventBus.battle_finished.emit(false, 25, 1, "")

	var def_art_path: String = "res://assets/photos/0-battle-fail.jpg"
	var was_boss: bool = _is_boss_battle()
	var current_sec: int = clampi(SaveManager.current_sector, 1, 4)
	var defeat_custom_title: String = "КОРПУСА ВЫБИТЫ — ЭВАКУАЦИЯ ЯДЕР!"
	var p_phase: int = int(SaveManager.story_progression.current_phase) if SaveManager.story_progression != null else -1

	var enemy_boss_id: String = ""
	for en: EnemyInstance in _enemies:
		if en != null and en.data != null and en.data.is_boss:
			enemy_boss_id = String(en.data.enemy_id)
			break
	if enemy_boss_id == "":
		enemy_boss_id = String(_battle_payload.get("boss_id", ""))

	if was_boss:
		if p_phase == int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT) or enemy_boss_id == "boss_satellite":
			def_art_path = "res://assets/photos/1-4a-cat-and-sputnik-fail.jpg"
			if not ResourceLoader.exists(def_art_path):
				def_art_path = "res://assets/photos/1-4a-cand-and-sputnik-fail.jpg"
			defeat_custom_title = "СПЯЩИЙ СПУТНИК НЕЙТРАЛИЗОВАЛ ОТРЯД!"
		elif enemy_boss_id == "boss_censor" or _is_final_boss_battle():
			def_art_path = "res://assets/photos/5-4a-trubadur-fail.jpg"
			defeat_custom_title = "КИБЕР-ТРУБАДУР ПОДАВИЛ СИГНАЛ БУНТАРЕЙ!"
		elif enemy_boss_id == "boss_press" or current_sec == 1:
			def_art_path = "res://assets/photos/2-3b-press-boss-fail.jpg"
			if not ResourceLoader.exists(def_art_path):
				def_art_path = "res://assets/photos/4b-press-boss-fail.jpg"
			defeat_custom_title = "ТРЁХГОЛОВЫЙ ПРЕСС СОКРУШИЛ ОТРЯД!"
		elif enemy_boss_id == "boss_atamansha" or current_sec == 2:
			def_art_path = "res://assets/photos/3-2b-atamansha-boss-fail.jpg"
			if not ResourceLoader.exists(def_art_path):
				def_art_path = "res://assets/photos/6b-atamansha-boss-fail.jpg"
			defeat_custom_title = "АТАМАНША РАЗОБРАЛА ВАШИ КОРПУСА НА МЕТАЛЛОЛОМ!"
		else:
			def_art_path = "res://assets/photos/4-2b-sputnik-boss-fail.jpg"
			defeat_custom_title = "СПУТНИК ИСПЕПЕЛИЛ ОТРЯД ОРБИТАЛЬНЫМ ЛУЧОМ!"

	_end_overlay.visible = true
	_end_overlay.position = Vector2(80, 24)
	_end_overlay.size = Vector2(480, 310)
	if _end_art_rect != null and ResourceLoader.exists(def_art_path):
		_end_art_rect.texture = ResourceLoader.load(def_art_path) as Texture2D
		_end_art_rect.visible = true
	_end_title.text = defeat_custom_title
	_end_title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	_end_desc.text = (
		"Все 4 корпуса котов выведены из строя.\n"
		+ "Аварийный маяк вернул AI-ядра в «Лагерь Бродяг» (+25 Титанового лома, +1 Ядро ИИ)."
	)
	_end_btn.text = "В ЛАГЕРЬ БРОДЯГ (ХАБ)"
	_end_btn.pressed.connect(func() -> void:
		EventBus.request_scene_change.emit(&"HUB", {})
	)
	call_deferred("_focus_end_overlay_btn")

func _focus_end_overlay_btn() -> void:
	if _epilogue_btn != null and _epilogue_btn.visible and not _epilogue_btn.disabled:
		_epilogue_btn.grab_focus()
	elif _end_btn != null and _end_btn.visible and not _end_btn.disabled:
		_end_btn.grab_focus()

func _start_ensemble_finisher(target_en: EnemyInstance) -> void:
	var fbc: FinalBossController = target_en.final_boss_controller
	if fbc == null:
		return

	_action_box.visible = false
	_target_box.visible = false
	_fsm.transition_to(CombatFSM.State.QTE_ATTACK_PHASE)

	var beats: Array[Dictionary] = [
		{"hero": &"FELIX", "name": "ФЕЛИКС", "inst": "СОЛО-ГИТАРА", "color": Color(0.2, 0.7, 1.0)},
		{"hero": &"HOUND", "name": "ХАУНД", "inst": "УДАРНЫЕ", "color": Color(1.0, 0.3, 0.3)},
		{"hero": &"MULE", "name": "МЬЮЛ", "inst": "БАС-ПАРТИЯ", "color": Color(1.0, 0.85, 0.2)},
		{"hero": &"COCK", "name": "КОК", "inst": "СИНТЕЗАТОР", "color": Color(0.3, 0.95, 0.4)}
	]

	var boss_pos: Vector2 = Vector2(480, 160)
	if not _enemy_rigs.is_empty():
		boss_pos = (_enemy_rigs[0]["root"] as Node2D).position

	var beat_idx: int = 1
	var retries_on_beat: int = 0
	while beat_idx <= 4:
		var beat_info: Dictionary = beats[beat_idx - 1]
		_log_label.text = "РИТМ-АККОРД [" + str(beat_idx) + "/4]: " + String(beat_info["name"]) + " (" + String(beat_info["inst"]) + ")"
		_qte.start_qte("АККОРД " + str(beat_idx) + "/4: " + String(beat_info["inst"]))
		var qte_res: Array = await _qte.qte_completed
		if not is_inside_tree():
			return
		var qte_mult: float = float(qte_res[0]) if not qte_res.is_empty() else 1.0
		var hit_ok: bool = (qte_mult >= 1.0) or (retries_on_beat >= 3)
		var step_res: Dictionary = fbc.execute_finisher_beat(beat_idx, hit_ok)
		if not bool(step_res.get("success", false)):
			retries_on_beat += 1
			var miss_col: Color = step_res.get("color", Color(1.0, 0.4, 0.4)) as Color
			spawn_damage_number(boss_pos + Vector2(0, -20), String(step_res.get("floating_text", "СБОЙ РИТМА! ПОВТОРИТЕ НОТУ!")), miss_col, true)
			_trigger_screenshake(4.5, 0.18)
			AudioManager.play_sfx("dissonance")
			await get_tree().create_timer(0.35, false).timeout
			if not is_inside_tree():
				return
			continue

		retries_on_beat = 0
		var b_color: Color = beat_info["color"] as Color
		spawn_damage_number(boss_pos + Vector2(0, -20), String(step_res.get("floating_text", "В РИТМЕ!")), b_color, true)
		_emit_spark_burst(boss_pos, 22)
		_trigger_screenshake(8.0, 0.25)
		AudioManager.play_sfx("qte_perfect" if qte_mult >= 1.4 else "qte_good")
		if _bg_rect != null:
			match beat_idx:
				1:
					if ResourceLoader.exists("res://assets/photos/5-2-trubadur-blue.jpg"):
						_bg_rect.texture = ResourceLoader.load("res://assets/photos/5-2-trubadur-blue.jpg") as Texture2D
						_bg_rect.visible = true
				2:
					if ResourceLoader.exists("res://assets/photos/5-3-trubadur-red.jpg"):
						_bg_rect.texture = ResourceLoader.load("res://assets/photos/5-3-trubadur-red.jpg") as Texture2D
						_bg_rect.visible = true
				3:
					if ResourceLoader.exists("res://assets/photos/5-3-trubadur-yellow.jpg"):
						_bg_rect.texture = ResourceLoader.load("res://assets/photos/5-3-trubadur-yellow.jpg") as Texture2D
						_bg_rect.visible = true
				4:
					if ResourceLoader.exists("res://assets/photos/5-4-trubadur-win.jpg"):
						_bg_rect.texture = ResourceLoader.load("res://assets/photos/5-4-trubadur-win.jpg") as Texture2D
						_bg_rect.visible = true
		beat_idx += 1
		await get_tree().create_timer(0.3, false).timeout
		if not is_inside_tree():
			return

	# 4 ноты завершены успешно!
	var vfx_data: Dictionary = fbc.trigger_destruction_vfx()
	_trigger_screenshake(float(vfx_data.get("screenshake_amplitude", 16.0)), float(vfx_data.get("screenshake_duration", 1.5)))
	AudioManager.play_sfx(String(vfx_data.get("sfx_main", "part_break")))
	AudioManager.play_sfx(String(vfx_data.get("sfx_secondary", "pyramid_undock")))
	AudioManager.play_ensemble_theme()

	for c: Color in vfx_data.get("spark_colors", [Color.CYAN, Color.RED, Color.YELLOW, Color.GREEN]):
		_emit_spark_burst(boss_pos, 30)

	spawn_damage_number(boss_pos + Vector2(0, -35), "ФИНАЛЬНЫЙ АККОРД: РЕВИЗОР ЭФИРА УНИЧТОЖЕН!", Color(0.35, 1.0, 0.6), true)

	target_en.current_hp = 0
	_log_label.text = "РЕВИЗОР ЭФИРА УНИЧТОЖЕН! КОНЦЕРТНЫЙ ЗАЛ ОСВОБОЖДЁН!"
	_refresh_hud()

	await get_tree().create_timer(1.2, false).timeout
	if not is_inside_tree():
		return
	_handle_victory()
