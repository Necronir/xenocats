extends Node

func _ready() -> void:
	print("=== XENOCATS: BREMEN-4 AUTOMATED VERIFICATION ===")
	SaveManager.use_test_save_paths()
	DataCatalog.ensure_loaded()
	SaveManager.hard_reset_all_progress()
	if SaveManager.settings != null:
		SaveManager.settings.tutorials_enabled = false

	# 1. Verify .tres catalog counts
	var parts_count: int = DataCatalog.get_all_parts().size()
	var tapes_count: int = DataCatalog.get_all_tapes().size()
	print("[1] Loaded parts: ", parts_count, " | tapes: ", tapes_count)
	assert(parts_count >= 16, "Expected at least 16 parts in catalog")
	assert(tapes_count >= 4, "Expected at least 4 music tapes in catalog")
	assert(DataCatalog.get_tape("tape_bremen_triumph") != null, "tape_bremen_triumph must be registered in catalog")

	# 2. Verify Front Mission 3-part rules on CatMechInstance
	SaveManager.start_new_run(777888)
	var felix: CatMechInstance = SaveManager.party[0]
	var base_init: int = felix.get_initiative_score()
	var base_dodge_mult: float = felix.get_dodge_speed_multiplier()
	felix.legs_part.current_hp = 0
	var broken_init: int = felix.get_initiative_score()
	var broken_dodge_mult: float = felix.get_dodge_speed_multiplier()
	print("[2] FELIX initiative intact=", base_init, " broken_legs=", broken_init, " | dodge_mult=", broken_dodge_mult)
	assert(broken_init == int(float(base_init) * 0.3), "Broken legs must apply 70% speed penalty")
	assert(is_equal_approx(broken_dodge_mult, 0.6), "Broken legs must apply 40% dodge box speed penalty")

	felix.arms_part.current_hp = 0
	var broken_arms_skills: Array[SkillData] = felix.get_available_skills()
	assert(broken_arms_skills[0].skill_id == &"emergency_poke", "Broken arms must fallback to emergency_poke")
	felix.legs_part.repair_full()
	felix.arms_part.repair_full()

	# 3. Verify Hybrid Enemy Modularity (Regular vs Elite/Boss)
	var reg_data: EnemyData = DataCatalog.get_enemy("scrap_drone")
	var boss_data: EnemyData = DataCatalog.get_enemy("boss_press")
	assert(reg_data != null and not reg_data.is_modular, "Regular enemy must have unified HP")
	assert(boss_data != null and boss_data.is_modular, "Boss enemy must have 3 destructible parts")
	var boss_inst: EnemyInstance = EnemyInstance.new(boss_data)
	var hit_arms: Dictionary = boss_inst.take_damage(35, PartData.PartSlot.ARMS, false)
	print("[3] Boss arms targeted -> dealt=", hit_arms["damage"], " remaining arms HP=", boss_inst.arms_part.current_hp)

	# 4. Verify 15-floor deterministic StS DAG generator
	var dag1: Array[Dictionary] = MapGenerator.generate_sector_dag(777888, 1)
	var dag2: Array[Dictionary] = MapGenerator.generate_sector_dag(777888, 1)
	assert(dag1.size() == dag2.size(), "DAG generation must be deterministic for same seed")
	var max_floor: int = int(dag1[dag1.size() - 1]["floor"])
	var boss_type: String = String(dag1[dag1.size() - 1]["type"])
	print("[4] Generated DAG nodes: ", dag1.size(), " | Top floor: ", max_floor, " (", boss_type, ")")
	assert(max_floor == 15 and boss_type == "BOSS", "Floor 15 must be BOSS node")

	# 5. Verify SaveManager persistence (user://meta_save.json and user://current_run.json)
	SaveManager.save_meta()
	SaveManager.save_run()
	var loaded_ok: bool = SaveManager.load_run()
	print("[5] Persistence check: load_run()=", loaded_ok, " seed=", SaveManager.run_seed)
	assert(loaded_ok and SaveManager.run_seed == 777888, "Run save/load roundtrip failed")

	# 6. Instantiate and test all 6 scenes in SceneTree
	var scenes_to_test: Array[String] = [
		"res://src/core/game_root.tscn",
		"res://src/hub/hub_scene.tscn",
		"res://src/map/map_scene.tscn",
		"res://src/combat/combat_arena.tscn",
		"res://src/garage/garage_scene.tscn",
		"res://src/event/event_scene.tscn",
		"res://src/core/video_player_scene.tscn",
		"res://src/epilogue/epilogue_scene.tscn"
	]
	for spath: String in scenes_to_test:
		var packed: PackedScene = load(spath) as PackedScene
		assert(packed != null, "Failed to load scene: " + spath)
		var node: Node = packed.instantiate()
		add_child(node)
		await get_tree().process_frame
		if spath == "res://src/combat/combat_arena.tscn":
			var arena: CombatArena = node as CombatArena

			# Verify Marker2D joints and CPUParticles2D hierarchy on cat rigs (Issue #11)
			assert(arena._cat_rigs.size() > 0, "Cat rigs must be spawned")
			for crig: Dictionary in arena._cat_rigs:
				var body_s: Sprite2D = crig["body_spr"] as Sprite2D
				assert(body_s != null and body_s.has_node("ArmsJoint") and body_s.has_node("LegsJoint"), "Body sprite must have ArmsJoint and LegsJoint Marker2D nodes")
				var arms_j: Marker2D = body_s.get_node("ArmsJoint") as Marker2D
				var legs_j: Marker2D = body_s.get_node("LegsJoint") as Marker2D
				assert(arms_j != null and legs_j != null, "Joints must be Marker2D")
				assert((crig["arms_spr"] as Node).get_parent() == arms_j, "ArmsSprite must be child of ArmsJoint")
				assert((crig["legs_spr"] as Node).get_parent() == legs_j, "LegsSprite must be child of LegsJoint")
				assert(crig["body_smoke"] is CPUParticles2D and crig["body_sparks"] is CPUParticles2D, "Body must have smoke/sparks CPUParticles2D")
				assert(crig["arms_smoke"] is CPUParticles2D and crig["arms_sparks"] is CPUParticles2D, "Arms must have smoke/sparks CPUParticles2D")
				assert(crig["legs_smoke"] is CPUParticles2D and crig["legs_sparks"] is CPUParticles2D, "Legs must have smoke/sparks CPUParticles2D")

			# Verify damage number floating label
			var dmg_lbl: Label = arena.spawn_damage_number(Vector2(200, 150), "-25", Color.RED)
			assert(dmg_lbl != null and dmg_lbl.is_inside_tree(), "Damage number label must be spawned in tree")

			# Verify screen shake and recoil triggers without exceptions
			arena._trigger_screenshake(4.0, 0.05)
			arena._play_cat_attack_recoil(0)
			arena._play_enemy_attack_recoil(0)
			arena._play_rig_hurt(arena._cat_rigs[0], 3.0)

			# Verify CPUParticles2D activation when part HP drops below 25% or breaks
			var test_cat: CatMechInstance = arena._party[0]
			test_cat.body_part.current_hp = int(float(test_cat.body_part.get_max_hp()) * 0.2)
			arena._refresh_hud()
			assert((arena._cat_rigs[0]["body_smoke"] as CPUParticles2D).emitting, "Smoke must emit when HP <= 25%")
			assert((arena._cat_rigs[0]["body_sparks"] as CPUParticles2D).emitting, "Sparks must emit when HP <= 25%")
			test_cat.body_part.repair_full()
			arena._refresh_hud()
			assert(not (arena._cat_rigs[0]["body_smoke"] as CPUParticles2D).emitting, "Smoke must stop when HP > 25%")

			arena._begin_enemy_turn(0)
			await get_tree().create_timer(0.6).timeout
			# Test real bullet hit & freed Area2D inside _bullets array across frames
			arena._dodge_arena._spawn_pattern_wave()
			assert(arena._dodge_arena._bullets.size() > 0, "Bullet should be spawned")
			var b_node: Area2D = arena._dodge_arena._bullets[0]["node"] as Area2D
			arena._dodge_arena._on_segment_hit(PartData.PartSlot.BODY, b_node)
			await get_tree().process_frame
			await get_tree().process_frame
			# Step _process after bullet is freed to verify no freed-object cast error
			arena._dodge_arena._process(1.5)
			arena._dodge_arena._process(2.5)
			assert(not arena._dodge_arena._active, "DodgeArena must finish when timer expires")
			await get_tree().create_timer(0.5).timeout

			# Test immediate termination when defending cat's Body HP reaches 0
			arena._begin_enemy_turn(0)
			await get_tree().create_timer(0.6).timeout
			var def_cat: CatMechInstance = arena._party[arena._defending_cat_index]
			def_cat.body_part.current_hp = 1
			arena._on_dodge_part_hit(PartData.PartSlot.BODY, 50)
			await get_tree().process_frame
			assert(not arena._dodge_arena._active, "DodgeArena must stop immediately when cat Body HP reaches 0")
			await get_tree().create_timer(0.5).timeout
		elif spath == "res://src/garage/garage_scene.tscn":
			var garage: GarageScene = node as GarageScene
			assert(garage._exit_btn != null and garage._exit_btn.is_inside_tree(), "Garage must have active exit button in scene tree")
			assert(garage._repair_all_btn != null and garage._repair_all_btn.is_inside_tree(), "Garage must have repair_all button")
			# Verify Marker2D joints on garage preview (Issue #11)
			assert(garage._preview_body != null and garage._preview_body.has_node("ArmsJoint") and garage._preview_body.has_node("LegsJoint"), "Garage preview body must have ArmsJoint and LegsJoint Marker2D nodes")
			assert(garage._preview_arms.get_parent() == garage._preview_body.get_node("ArmsJoint"), "Preview arms must be child of ArmsJoint")
			assert(garage._preview_legs.get_parent() == garage._preview_body.get_node("LegsJoint"), "Preview legs must be child of LegsJoint")
			# Verify Weight indicator and Progress bar (Issue #8)
			assert(garage.find_child("WeightIndicatorBox", true, false) != null, "Garage must display WeightIndicatorBox")
			assert(garage.find_child("WeightSummaryLabel", true, false) != null, "Garage must display WeightSummaryLabel")
			assert(garage.find_child("WeightProgressBar", true, false) != null, "Garage must display WeightProgressBar")
		node.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		print("[6] Scene verified OK: ", spath)

	# 7. Verify Story & Cutscene Timelines (.dtl) and Boss Portraits (Issue #7)
	var story_timelines: Array[String] = [
		"res://data/dialogues/story_intro_crash.dtl",
		"res://data/dialogues/story_intro_cat.dtl",
		"res://data/dialogues/story_intro_hound.dtl",
		"res://data/dialogues/boss_prelude_sector1.dtl",
		"res://data/dialogues/boss_prelude_sector2.dtl",
		"res://data/dialogues/boss_prelude_sector3.dtl",
		"res://data/dialogues/boss_postlude_sector1.dtl",
		"res://data/dialogues/boss_postlude_sector2.dtl",
		"res://data/dialogues/boss_postlude_sector3.dtl",
		"res://data/dialogues/boss_prelude_sputnik_solo.dtl",
		"res://data/dialogues/boss_postlude_sputnik_solo.dtl"
	]
	for tl_path: String in story_timelines:
		assert(FileAccess.file_exists(tl_path), "Timeline missing: " + tl_path)
		var f: FileAccess = FileAccess.open(tl_path, FileAccess.READ)
		var txt: String = f.get_as_text()
		f.close()
		assert(txt.length() > 50, "Timeline file too short: " + tl_path)

	# Verify portraits for 4 cats and 3 bosses across 4 mood states
	var required_portraits: Array[String] = [
		"felix", "mule", "hound", "cock", "atamansha", "press", "satellite"
	]
	var moods: Array[String] = ["normal", "battle", "damaged", "glitch"]
	for p_char: String in required_portraits:
		for mood: String in moods:
			var img_path: String = "res://assets/sprites/portraits/" + p_char + "_" + mood + ".png"
			assert(ResourceLoader.exists(img_path), "Portrait texture missing: " + img_path)

	# Verify all 9 Brothers Grimm story cutscene illustrations
	var story_illustrations: Array[String] = [
		"res://assets/sprites/story/story_cat_exile.png",
		"res://assets/sprites/story/story_cat_alone_road.png",
		"res://assets/sprites/story/story_meet_hound.png",
		"res://assets/sprites/story/story_mill_mule_captive.png",
		"res://assets/sprites/story/story_mule_joins.png",
		"res://assets/sprites/story/story_tavern_cock_soup.png",
		"res://assets/sprites/story/story_cock_joins_quartet.png",
		"res://assets/sprites/story/story_bremen_window_pyramid.png",
		"res://assets/sprites/story/story_bremen_victory_concert.png"
	]
	for sil_path: String in story_illustrations:
		assert(ResourceLoader.exists(sil_path), "Story illustration missing: " + sil_path)

	# Verify progressive Bremen Musicians party recruitment (Sector 1: 2 -> Sector 2: 3 -> Sector 3: 4)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_1_DUO)
	SaveManager.start_new_run(777888)
	assert(SaveManager.party.size() == 2, "Sector 1 must start with FELIX + HOUND (2 musicians)")
	SaveManager.advance_to_next_sector()
	assert(SaveManager.party.size() == 3 and SaveManager.has_party_member("MULE"), "Sector 2 must recruit MULE (3 musicians)")
	SaveManager.advance_to_next_sector()
	assert(SaveManager.party.size() == 4 and SaveManager.has_party_member("COCK"), "Sector 3 must recruit COCK (4 musicians)")

	# Test EventScene with story cutscene payload and dynamic illustration switching
	var ev_scene_packed: PackedScene = load("res://src/event/event_scene.tscn") as PackedScene
	var ev_node: EventScene = ev_scene_packed.instantiate() as EventScene
	ev_node.setup_event({
		"timeline": "res://data/dialogues/story_intro_crash.dtl",
		"next_scene": &"MAP",
		"title": "ТЕСТОВОЕ ИНТРО",
		"continue_text": "ВПЕРЁД ->",
		"action_on_complete": "save"
	})
	add_child(ev_node)
	await get_tree().process_frame
	assert(ev_node._illustration_rect.texture != null, "Story illustration must be loaded on first slide")
	# Advance through all lines of narrative cutscene
	while ev_node._line_cursor < ev_node._lines.size() - 1:
		ev_node._line_cursor += 1
		ev_node._render_dialogue_state()
	assert(ev_node._continue_btn.visible, "Continue button must be visible at end of narrative cutscene")
	assert(ev_node._continue_btn.text == "ВПЕРЁД ->", "Continue button text mismatch")
	ev_node.queue_free()
	await get_tree().process_frame
	print("[7] Bremen Musicians story cutscenes, 9 illustrations, party recruitment (2->3->4) verified OK")

	# 7.1 Verify Issue #24 Plot Photos, Video assets and VideoPlayerScene
	var plot_photos: Array[String] = [
		"res://assets/photos/0-battle-fail.jpg",
		"res://assets/photos/1-1-cat-start.jpg",
		"res://assets/photos/1-2-sputnik-apperiance.jpg",
		"res://assets/photos/1-3-cat-and-sputnik.jpg",
		"res://assets/photos/1-4a-cat-and-sputnik-fail.jpg",
		"res://assets/photos/1-4b-trubadur-apperiance.jpg",
		"res://assets/photos/1-5a-trubadur-fail.jpg",
		"res://assets/photos/1-5b-trubadur-win.jpg",
		"res://assets/photos/2-1-cat-and-hound-together.jpg",
		"res://assets/photos/2-2-press-boss-appirance.jpg",
		"res://assets/photos/2-3a-press-boss-win.jpg",
		"res://assets/photos/2-3b-press-boss-fail.jpg",
		"res://assets/photos/3-1-atamansha-boss-apperiance.jpg",
		"res://assets/photos/3-2a-atamansha-boss-win.jpg",
		"res://assets/photos/3-2b-atamansha-boss-fail.jpg",
		"res://assets/photos/4-1-sputnik-boss-apperiance.jpg",
		"res://assets/photos/4-2a-sputnik-boss-win.jpg",
		"res://assets/photos/4-2b-sputnik-boss-fail.jpg",
		"res://assets/photos/5-1-trubadur-full.jpg",
		"res://assets/photos/5-2-trubadur-blue.jpg",
		"res://assets/photos/5-3-trubadur-red.jpg",
		"res://assets/photos/5-3-trubadur-yellow.jpg",
		"res://assets/photos/5-4-trubadur-win.jpg",
		"res://assets/photos/5-4a-trubadur-fail.jpg",
		"res://assets/photos/6-1-fake-boss-apperiance.jpg",
		"res://assets/photos/6-2-fake-boss-monster.jpg",
		"res://assets/photos/6-3-fake-boss-piramide.jpg",
		"res://assets/photos/6-4-fake-boss-win.jpg",
		"res://assets/photos/7-final.jpg"
	]
	for ppath: String in plot_photos:
		assert(ResourceLoader.exists(ppath), "Plot photo missing: " + ppath)
		var p_tex: Texture2D = ResourceLoader.load(ppath) as Texture2D
		assert(p_tex != null, "Failed to load plot photo texture: " + ppath)

	var vid_packed: PackedScene = load("res://src/core/video_player_scene.tscn") as PackedScene
	assert(vid_packed != null, "video_player_scene.tscn must be loadable")

	# Test VideoPlayerScene with Photo Slide
	var photo_scene: VideoPlayerScene = vid_packed.instantiate() as VideoPlayerScene
	photo_scene.setup_video({
		"image_path": "res://assets/photos/1-1-cat-start.jpg",
		"title": "ТЕСТОВОЕ ФОТО",
		"next_scene": &"HUB",
		"next_payload": {}
	})
	add_child(photo_scene)
	await get_tree().process_frame
	assert(photo_scene._photo_rect != null, "Photo rect must exist")
	assert(photo_scene._skip_btn != null, "Skip/Continue button must exist")
	photo_scene._on_skip_pressed()
	assert(photo_scene._is_finishing, "Skip button must trigger finish")
	photo_scene.queue_free()
	await get_tree().process_frame

	# Test VideoPlayerScene with Video Stream
	var vid_scene: VideoPlayerScene = vid_packed.instantiate() as VideoPlayerScene
	vid_scene.setup_video({
		"video_path": "res://assets/videos/1-1-start.ogv",
		"title": "ТЕСТОВОЕ ВИДЕО",
		"next_scene": &"HUB",
		"next_payload": {}
	})
	add_child(vid_scene)
	await get_tree().process_frame
	assert(vid_scene._video_player != null, "Video player node must exist")
	vid_scene._on_skip_pressed()
	assert(vid_scene._is_finishing, "Skip button must trigger finish")
	vid_scene.queue_free()
	await get_tree().process_frame
	print("[7.1] All 13 Plot photos, video assets, and cutscene player modes verified OK")

	# 8. Verify Sector 3 Boss Victory Screen, Run Statistics, Meta-Rewards & Save Lifecycle (Issue #6)
	SaveManager.start_new_run(888999)
	SaveManager.advance_to_next_sector() # Sector 2
	SaveManager.advance_to_next_sector() # Sector 3 (4 cats)
	SaveManager.run_elapsed_sec = 425.0  # 07:05
	SaveManager.record_enemies_defeated(12)
	var pre_scrap: int = SaveManager.titanium_scrap
	var pre_cores: int = SaveManager.ai_cores
	var pre_evacs: int = SaveManager.successful_evacuations

	var boss_arena_packed: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var boss_arena: CombatArena = boss_arena_packed.instantiate() as CombatArena
	boss_arena.setup_battle({"node_id": 99, "node_type": "BOSS"})
	add_child(boss_arena)
	await get_tree().process_frame
	assert(boss_arena._enemies.size() == 1 and boss_arena._enemies[0].data.is_boss, "Sector 3 boss must be spawned")
	boss_arena._enemies[0].body_part.current_hp = 0
	boss_arena._handle_victory()

	await get_tree().process_frame
	assert(boss_arena._end_overlay.visible, "Victory overlay must be visible on Sector 3 boss defeat")
	assert(boss_arena._end_overlay.position.y + boss_arena._end_overlay.size.y <= 360.0, "Final victory overlay must fit inside 640x360 viewport")
	assert(
		boss_arena._end_title.text == "КИБЕР-ТРУБАДУР ПОВЕРЖЕН! ЭФИР БРЕМЕН-4 СВОБОДЕН!",
		"Victory title must match Cyber-Trubadur final victory message"
	)
	assert(boss_arena._end_btn.text == "В ЛАГЕРЬ БРОДЯГ (ХАБ)", "Victory screen must have Hub return button")
	assert(not SaveManager.has_active_run and not FileAccess.file_exists(SaveManager.RUN_SAVE_PATH), "Current run save must be deleted on victory")
	assert(SaveManager.titanium_scrap >= pre_scrap + SaveManager.VICTORY_BONUS_SCRAP, "Meta titanium scrap bonus must be awarded")
	assert(SaveManager.ai_cores >= pre_cores + SaveManager.VICTORY_BONUS_CORES, "Meta AI cores bonus must be awarded")
	assert(String(SaveManager.last_victory_stats.get("formatted_time", "")) == "07:05", "last_victory_stats must store formatted run time")
	assert(int(SaveManager.last_victory_stats.get("enemies_defeated", 0)) == 13, "last_victory_stats must store total defeated enemies")
	SaveManager.load_meta()
	assert(SaveManager.successful_evacuations == pre_evacs + 1, "Successful evacuations counter must be persisted in meta_save.json")

	var ep_stats_8: EpilogueScene = (load("res://src/epilogue/epilogue_scene.tscn") as PackedScene).instantiate() as EpilogueScene
	ep_stats_8.setup_epilogue({"act": 3, "victory_stats": SaveManager.last_victory_stats})
	add_child(ep_stats_8)
	await get_tree().process_frame
	assert(ep_stats_8.get_current_act() == EpilogueScene.Act.VICTORY_STATS, "EpilogueScene act=3 must open VICTORY_STATS")
	assert(ep_stats_8._stats_panel.position.y + ep_stats_8._stats_panel.size.y <= 360.0, "EpilogueScene victory stats panel must fit inside 640x360")
	var stats_txt_8: String = ep_stats_8.get_victory_stats_text()
	assert(stats_txt_8.contains("07:05"), "EpilogueScene victory stats must display formatted run time")
	assert(stats_txt_8.contains("Побеждено врагов: 13"), "EpilogueScene victory stats must display total defeated enemies")
	assert(stats_txt_8.contains("Спасенные детали:"), "EpilogueScene victory stats must display salvaged parts count")
	assert(stats_txt_8.contains("Заработанные ресурсы:"), "EpilogueScene victory stats must display earned resources")
	ep_stats_8.queue_free()
	await get_tree().process_frame

	boss_arena.queue_free()
	await get_tree().process_frame
	print("[8] Sector 3 Boss Victory screen, SOS Bremen-4 broadcast, run stats & meta-save verified OK")

	# 9. Verify Developer Fast-Track Menu (DevMenuBar & jump_to_boss_battle) (Issue #16)
	SaveManager.start_new_run(999111)
	var map_packed: PackedScene = load("res://src/map/map_scene.tscn") as PackedScene
	var map_inst: MapScene = map_packed.instantiate() as MapScene
	add_child(map_inst)
	await get_tree().process_frame
	assert(map_inst._dev_menu_bar != null and map_inst._dev_menu_bar.is_inside_tree(), "MapScene must have DevMenuBar at the top")
	assert(map_inst._fast_boss_btn != null and map_inst._fast_boss_btn.is_inside_tree(), "MapScene top bar must have fast boss button")
	assert(map_inst._dev_menu_bar._current_boss_btn != null, "DevMenuBar must have current level boss button")
	assert(map_inst._dev_menu_bar._boss1_btn != null and map_inst._dev_menu_bar._boss2_btn != null and map_inst._dev_menu_bar._boss3_btn != null, "DevMenuBar must have Boss 1/2/3 buttons")
	map_inst.queue_free()
	await get_tree().process_frame

	var captured_scene: Array[String] = [""]
	var captured_payload: Array[Dictionary] = [{}]
	var scene_cb: Callable = func(sc_name: StringName, pl: Dictionary) -> void:
		captured_scene[0] = String(sc_name)
		captured_payload[0] = pl
	EventBus.request_scene_change.connect(scene_cb)

	# Jump to current sector (Sector 1) boss prelude dialogue
	var p1: Dictionary = SaveManager.jump_to_boss_battle(-1)
	assert(captured_scene[0] == "EVENT" and String(p1.get("timeline", "")) == "res://data/dialogues/boss_prelude_sector1.dtl", "jump_to_boss_battle(-1) must request EVENT with boss_prelude_sector1.dtl")
	assert(String(p1.get("next_scene", "")) == "BATTLE" and String((p1.get("next_payload", {}) as Dictionary).get("node_type", "")) == "BOSS", "Prelude event must lead to BOSS BATTLE")
	assert(SaveManager.current_sector == 1 and SaveManager.current_floor == 15, "Sector 1 boss jump must set floor to 15")
	assert(SaveManager.party.size() == 2, "Sector 1 boss jump must have 2 cats")

	# Jump directly to Sector 2 boss prelude dialogue
	var p2: Dictionary = SaveManager.jump_to_boss_battle(2)
	assert(captured_scene[0] == "EVENT" and String(p2.get("timeline", "")) == "res://data/dialogues/boss_prelude_sector2.dtl", "jump_to_boss_battle(2) must request EVENT with boss_prelude_sector2.dtl")
	assert(SaveManager.current_sector == 2 and SaveManager.current_floor == 15, "Sector 2 boss jump must set sector=2, floor=15")
	assert(SaveManager.party.size() == 3 and SaveManager.has_party_member("MULE"), "Sector 2 boss jump must include MULE")

	# Jump directly to Sector 3 boss prelude dialogue (shortened 7-floor Spire Bremen-4 -> Cyber-Trubadur boss_censor)
	var p3: Dictionary = SaveManager.jump_to_boss_battle(3)
	assert(captured_scene[0] == "EVENT" and String(p3.get("timeline", "")) == "res://data/dialogues/boss_prelude_sector3.dtl", "jump_to_boss_battle(3) must request EVENT with boss_prelude_sector3.dtl")
	assert(SaveManager.current_sector == 3 and SaveManager.current_floor == MapGenerator.SHORTENED_FLOORS, "Sector 3 boss jump must set sector=3, floor=7")
	assert(String((p3.get("next_payload", {}) as Dictionary).get("boss_id", "")) == "boss_censor", "Sector 3 boss jump must target boss_censor (Cyber-Trubadur)")
	assert(SaveManager.party.size() == 4 and SaveManager.has_party_member("COCK"), "Sector 3 boss jump must include full quartet")

	EventBus.request_scene_change.disconnect(scene_cb)
	print("[9] Developer Fast-Track Menu (DevMenuBar & jump_to_boss_battle) verified OK")

	# 10. Verify Bremen Pyramid Unified HP Pool, Proportional Damage Routing, Undock VFX/SFX & Progressive Story Melodies (Issue #9)
	var required_themes: Dictionary = {
		"FELIX": ["res://assets/audio/themes/theme_felix_guitar.wav", "Гитара"],
		"MULE": ["res://assets/audio/themes/theme_mule_bass.wav", "Бас"],
		"HOUND": ["res://assets/audio/themes/theme_hound_drums.wav", "Барабан"],
		"COCK": ["res://assets/audio/themes/theme_cock_synth.wav", "Синтезатор"]
	}
	for c_key: String in required_themes.keys():
		var t_info: Array = required_themes[c_key] as Array
		var t_path: String = String(t_info[0])
		assert(ResourceLoader.exists(t_path), "Character theme WAV missing: " + t_path)

	assert(ResourceLoader.exists("res://assets/audio/themes/theme_duo_cat_hound.wav"), "Duo theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_trio_cat_hound_mule.wav"), "Trio theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_bremen_ensemble.wav"), "Ensemble theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_pyramid_2.wav"), "Pyramid 2 theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_pyramid_3.wav"), "Pyramid 3 theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_pyramid_4.wav"), "Pyramid 4 theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_boss_sector1.wav"), "Boss 1 theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_boss_sector2.wav"), "Boss 2 theme WAV missing")
	assert(ResourceLoader.exists("res://assets/audio/themes/theme_boss_sector3.wav"), "Boss 3 theme WAV missing")
	assert(ResourceLoader.exists("res://assets/sprites/cats/bremen_pyramid_2.png"), "2-tier tower sprite missing")
	assert(ResourceLoader.exists("res://assets/sprites/cats/bremen_pyramid_3.png"), "3-tier tower sprite missing")
	assert(ResourceLoader.exists("res://assets/sprites/cats/bremen_pyramid.png"), "4-tier tower sprite missing")
	assert(ResourceLoader.exists("res://assets/audio/sfx/pyramid_undock.wav"), "Pyramid undock SFX WAV missing")

	# Verify Boss themes use only the party's current instruments for that sector (no foreign instruments)
	AudioManager.play_boss_theme(1)
	assert(AudioManager.current_theme_id == &"BOSS_1" and AudioManager.active_instruments == ["Гитара", "Барабан"], "Boss 1 theme must use Sector 1 instruments (Guitar + Drums)")
	AudioManager.play_boss_theme(2)
	assert(AudioManager.current_theme_id == &"BOSS_2" and AudioManager.active_instruments == ["Гитара", "Барабан", "Бас"], "Boss 2 theme must use Sector 2 instruments (Guitar + Drums + Bass)")
	AudioManager.play_boss_theme(3)
	assert(AudioManager.current_theme_id == &"BOSS_3" and AudioManager.active_instruments == ["Гитара", "Барабан", "Бас", "Синтезатор"], "Boss 3 theme must use Sector 3 instruments (all 4)")

	# Verify progressive story music stages: 1 (Cat) -> 2 (Cat+Dog) -> 3 (Cat+Dog+Donkey) -> 4 (Full Quartet)
	AudioManager.play_story_stage(1)
	assert(AudioManager.current_story_stage == 1 and AudioManager.active_instruments == ["Гитара"], "Stage 1 must play only Cat's Guitar")

	# Verify Prologue cutscene progression: starts with Stage 1 (Cat alone), switches to Stage 2 when meeting Hound
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_1_DUO)
	SaveManager.start_new_run(444555)
	var intro_ev: EventScene = ev_scene_packed.instantiate() as EventScene
	intro_ev.setup_event({"timeline": "res://data/dialogues/story_intro_crash.dtl"})
	add_child(intro_ev)
	await get_tree().process_frame
	assert(AudioManager.current_story_stage == 1 and AudioManager.active_instruments.size() == 1, "Prologue slide 1 (story_cat_exile.png) must play Stage 1 (only Cat)")
	intro_ev._line_cursor = 5
	intro_ev._render_dialogue_state()
	assert(AudioManager.current_story_stage == 2 and AudioManager.active_instruments == ["Гитара", "Барабан"], "Prologue slide 3 (story_meet_hound.png) must play Stage 2 (Cat + Dog)")
	intro_ev.queue_free()
	await get_tree().process_frame

	# Sector 1 (2 cats) -> Stage 2; Sector 2 (3 cats) -> Stage 3; Sector 3 (4 cats) -> Stage 4
	var pyr_arena_packed: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	AudioManager.sync_music_to_party(SaveManager.party)
	assert(AudioManager.current_story_stage == 2 and AudioManager.active_instruments.size() == 2, "2-cat party must play Stage 2 (Guitar + Drums)")

	# Verify Tier 2 Small Tower ("Дуэт") in Sector 1 (2 cats)
	var pyr_arena_t2: CombatArena = pyr_arena_packed.instantiate() as CombatArena
	pyr_arena_t2.setup_battle({"node_id": 10, "node_type": "COMBAT"})
	add_child(pyr_arena_t2)
	await get_tree().process_frame
	SaveManager.sync_gauge = 100
	pyr_arena_t2._activate_bremen_pyramid()
	assert(pyr_arena_t2._pyramid_tier == 2, "2-cat party must build 2-tier Small Tower")
	assert(AudioManager.current_theme_id == &"PYRAMID_2" and AudioManager.active_instruments.has("Резонатор «Бремен»"), "Tier 2 Tower must play PYRAMID_2 with Resonator")
	assert(DataCatalog.get_skill("pyramid_2_acoustic_storm").base_damage == 26 and DataCatalog.get_skill("pyramid_2_cascade_overload").base_damage == 46, "Tier 2 Tower skills must be ~55% power")
	pyr_arena_t2.queue_free()
	await get_tree().process_frame

	SaveManager.advance_to_next_sector()
	AudioManager.sync_music_to_party(SaveManager.party)
	assert(AudioManager.current_story_stage == 3 and AudioManager.active_instruments == ["Гитара", "Барабан", "Бас"], "3-cat party must play Stage 3 (Guitar + Drums + Bass)")

	# Verify Tier 3 Medium Tower ("Трио") in Sector 2 (3 cats)
	var pyr_arena_t3: CombatArena = pyr_arena_packed.instantiate() as CombatArena
	pyr_arena_t3.setup_battle({"node_id": 25, "node_type": "COMBAT"})
	add_child(pyr_arena_t3)
	await get_tree().process_frame
	SaveManager.sync_gauge = 100
	pyr_arena_t3._activate_bremen_pyramid()
	assert(pyr_arena_t3._pyramid_tier == 3, "3-cat party must build 3-tier Medium Tower")
	assert(AudioManager.current_theme_id == &"PYRAMID_3" and AudioManager.active_instruments.has("Резонатор «Бремен»"), "Tier 3 Tower must play PYRAMID_3 with Resonator")
	assert(DataCatalog.get_skill("pyramid_3_acoustic_storm").base_damage == 36 and DataCatalog.get_skill("pyramid_3_cascade_overload").base_damage == 64, "Tier 3 Tower skills must be ~75% power")
	pyr_arena_t3.queue_free()
	await get_tree().process_frame

	SaveManager.advance_to_next_sector()
	AudioManager.sync_music_to_party(SaveManager.party)
	assert(AudioManager.current_story_stage == 4 and AudioManager.active_instruments == ["Гитара", "Барабан", "Бас", "Синтезатор"], "4-cat party must play Stage 4 (Full Quartet)")

	# Prepare full quartet (4 cats) and damage one part slightly to verify exact total_current_hp / total_max_hp
	assert(SaveManager.party.size() == 4, "Quartet must have 4 cats")
	SaveManager.party[0].arms_part.current_hp -= 10

	var expected_curr_hp: int = 0
	var expected_max_hp: int = 0
	for c_inst: CatMechInstance in SaveManager.party:
		expected_curr_hp += c_inst.get_total_current_hp()
		expected_max_hp += c_inst.get_total_max_hp()

	var pyr_arena: CombatArena = pyr_arena_packed.instantiate() as CombatArena
	pyr_arena.setup_battle({"node_id": 50, "node_type": "ELITE"})
	add_child(pyr_arena)
	await get_tree().process_frame

	SaveManager.sync_gauge = 100
	pyr_arena._activate_bremen_pyramid()
	assert(pyr_arena._pyramid_active and pyr_arena._pyramid_tier == 4, "Bremen Pyramid Tier 4 must be active")
	assert(pyr_arena._pyramid_current_hp == expected_curr_hp, "Pyramid current HP must equal sum of all alive cats' current HP")
	assert(pyr_arena._pyramid_max_hp == expected_max_hp, "Pyramid max HP must equal sum of all alive cats' max HP")
	assert(pyr_arena._pyramid_hp_bar != null and pyr_arena._pyramid_hp_bar.is_inside_tree(), "HUD must display unified Pyramid HP ProgressBar")
	assert(int(pyr_arena._pyramid_hp_bar.value) == expected_curr_hp and int(pyr_arena._pyramid_hp_bar.max_value) == expected_max_hp, "Unified HP bar values must match total_current_hp / total_max_hp")
	assert(pyr_arena._pyramid_hp_label != null and pyr_arena._pyramid_hp_label.text.contains(str(expected_curr_hp) + "/" + str(expected_max_hp)), "Unified HP label must show total_current_hp/total_max_hp")
	assert(AudioManager.current_theme_id == &"PYRAMID_4" and AudioManager.active_instruments.size() == 5 and AudioManager.active_instruments.has("Резонатор «Бремен»"), "Full Pyramid mode must play 4 instruments + Bremen Resonator")

	# Route damage to Pyramid totem during docking round
	pyr_arena._on_dodge_part_hit(PartData.PartSlot.BODY, 60)
	pyr_arena._on_dodge_part_hit(PartData.PartSlot.ARMS, 40)
	assert(pyr_arena._pyramid_current_hp == expected_curr_hp - 100, "Pyramid HP pool must deduct 100 routed damage")
	assert(pyr_arena._pyramid_damage_taken == 100, "Pyramid must track 100 total damage taken")
	assert(int(pyr_arena._pyramid_hp_bar.value) == expected_curr_hp - 100, "Unified HP bar must update after totem takes damage")

	# Undock at end of Pyramid round and verify proportional damage distribution + undock audio/visual accent
	var undock_emitted: Array[bool] = [false]
	var undock_cb: Callable = func() -> void:
		undock_emitted[0] = true
	EventBus.pyramid_deactivated.connect(undock_cb)

	var dist_info: Dictionary = pyr_arena._deactivate_bremen_pyramid()
	EventBus.pyramid_deactivated.disconnect(undock_cb)

	assert(not pyr_arena._pyramid_active, "Pyramid must be inactive after undock")
	assert(undock_emitted[0], "pyramid_deactivated signal must be emitted on undock")
	assert(AudioManager.last_sfx_played == "pyramid_undock", "pyramid_undock SFX must play on undock")
	assert(int(dist_info.get("total_distributed", 0)) == 100, "All 100 damage from Pyramid pool must be distributed to cat parts")

	var post_undock_hp: int = 0
	for c_after: CatMechInstance in SaveManager.party:
		post_undock_hp += c_after.get_total_current_hp()
		assert(c_after.get_total_current_hp() < c_after.get_total_max_hp(), "Each alive cat must receive proportional share of totem damage")
	assert(post_undock_hp == expected_curr_hp - 100, "Sum of party parts HP after undock must equal Pyramid remaining HP pool")

	pyr_arena.queue_free()
	await get_tree().process_frame
	print("[10] Bremen Pyramid Unified HP Pool, proportional damage routing, undock VFX/SFX & 4 instrument themes verified OK")

	# 11. Verify Settings, Audio Buses, Pause Menu, Battle Retry Checkpoint & Tutorial System (Issue #12)
	var music_bus_idx: int = AudioServer.get_bus_index(AudioManager.BUS_MUSIC)
	var sfx_bus_idx: int = AudioServer.get_bus_index(AudioManager.BUS_SFX)
	assert(music_bus_idx >= 0 and sfx_bus_idx >= 0, "Music and SFX audio buses must exist")
	assert(AudioManager._music_player.bus == AudioManager.BUS_MUSIC, "Music player must be routed to Music bus")
	assert(AudioManager._sfx_players[0].bus == AudioManager.BUS_SFX, "SFX players must be routed to SFX bus")

	SaveManager.settings.set_bus_linear(AudioManager.BUS_MUSIC, 0.5)
	assert(is_equal_approx(AudioServer.get_bus_volume_db(music_bus_idx), linear_to_db(0.5)), "Music bus dB must match linear_to_db(0.5)")
	assert(not AudioServer.is_bus_mute(music_bus_idx), "Music bus must not be muted at 0.5")
	SaveManager.settings.set_bus_linear(AudioManager.BUS_MUSIC, 0.0)
	assert(AudioServer.is_bus_mute(music_bus_idx), "Music bus must be muted at 0.0")
	SaveManager.settings.set_bus_linear(AudioManager.BUS_MUSIC, 0.85)

	AudioManager.set_pause_duck(true)
	assert(AudioManager.is_pause_ducked, "AudioManager must report pause ducking active")
	assert(AudioServer.is_bus_effect_enabled(music_bus_idx, 0) and AudioServer.is_bus_effect_enabled(music_bus_idx, 1), "Music bus ducking effects (LPF + Amplify) must be enabled on pause")
	AudioManager.set_pause_duck(false)
	assert(not AudioServer.is_bus_effect_enabled(music_bus_idx, 0) and not AudioServer.is_bus_effect_enabled(music_bus_idx, 1), "Music bus ducking effects must be disabled when unpaused")

	# Settings persistence round-trip
	var temp_settings_path: String = "user://verify_test_settings.cfg"
	var gs_out: GameSettings = GameSettings.new()
	gs_out.master_volume = 0.75
	gs_out.music_volume = 0.40
	gs_out.sfx_volume = 0.65
	gs_out.fullscreen = true
	gs_out.tutorials_enabled = false
	gs_out.seen_tutorials = ["elite_targeting", "qte_timing"]
	assert(gs_out.save_to_disk(temp_settings_path), "GameSettings save_to_disk must succeed")

	var gs_in: GameSettings = GameSettings.new()
	assert(gs_in.load_from_disk(temp_settings_path), "GameSettings load_from_disk must succeed")
	assert(is_equal_approx(gs_in.master_volume, 0.75) and is_equal_approx(gs_in.music_volume, 0.40) and is_equal_approx(gs_in.sfx_volume, 0.65), "Loaded volumes must match")
	assert(gs_in.fullscreen == true and gs_in.tutorials_enabled == false, "Loaded display and tutorial flags must match")
	assert(gs_in.seen_tutorials.size() == 2 and gs_in.seen_tutorials.has("elite_targeting"), "Loaded seen_tutorials must match")
	gs_in.apply_display()
	if FileAccess.file_exists(temp_settings_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_settings_path))

	# PauseMenu in GameRoot: allowed only in MAP and BATTLE, blocked in HUB and after VICTORY
	var root_packed: PackedScene = load("res://src/core/game_root.tscn") as PackedScene
	var root_inst: SceneManager = root_packed.instantiate() as SceneManager
	add_child(root_inst)
	await get_tree().process_frame
	assert(root_inst._pause_menu != null, "GameRoot must own a PauseMenu instance")
	assert(not root_inst._pause_menu.allowed and not root_inst._pause_menu.open(), "PauseMenu must be disallowed in HUB")

	root_inst.change_scene(&"MAP", {})
	await get_tree().process_frame
	assert(root_inst._pause_menu.allowed and root_inst._pause_menu.open(), "PauseMenu must open in MAP")
	assert(get_tree().paused and AudioManager.is_pause_ducked, "Opening PauseMenu must pause SceneTree and duck music")
	assert(not root_inst._pause_menu._retry_battle_btn.visible, "Retry Battle button must be hidden on MAP")
	root_inst._pause_menu.close()
	assert(not get_tree().paused and not AudioManager.is_pause_ducked, "Closing PauseMenu must unpause SceneTree and unduck music")

	root_inst.change_scene(&"BATTLE", {"node_id": 3, "node_type": "COMBAT"})
	await get_tree().process_frame
	assert(root_inst._pause_menu.allowed and root_inst._pause_menu.open(), "PauseMenu must open in BATTLE")
	assert(root_inst._pause_menu._retry_battle_btn.visible, "Retry Battle button must be visible in BATTLE")
	root_inst._pause_menu.close()
	var battle_node: CombatArena = root_inst._current_scene as CombatArena
	battle_node._handle_victory()
	assert(not battle_node.can_pause() and not root_inst._pause_menu.open(), "PauseMenu must be blocked on VICTORY screen")
	root_inst.queue_free()
	await get_tree().process_frame

	# Battle Retry Checkpoint verification
	SaveManager.start_new_run(314159)
	var pre_battle_hp: int = SaveManager.party[0].body_part.current_hp
	var pre_battle_scrap: int = SaveManager.run_scrap
	var retry_arena: CombatArena = pyr_arena_packed.instantiate() as CombatArena
	retry_arena.setup_battle({"node_id": 7, "node_type": "ELITE"})
	add_child(retry_arena)
	await get_tree().process_frame
	assert(int(SaveManager.pending_battle.get("node_id", -1)) == 7 and String(SaveManager.pending_battle.get("node_type", "")) == "ELITE", "CombatArena must record pending_battle checkpoint on entry")
	SaveManager.party[0].body_part.current_hp = 5
	SaveManager.run_scrap = 999
	var restored_payload: Dictionary = SaveManager.restore_battle_checkpoint()
	assert(int(restored_payload.get("node_id", -1)) == 7, "restore_battle_checkpoint must return battle payload")
	assert(SaveManager.party[0].body_part.current_hp == pre_battle_hp and SaveManager.run_scrap == pre_battle_scrap, "restore_battle_checkpoint must restore party HP and scrap to battle entry state")
	SaveManager.clear_battle_checkpoint()
	SaveManager.save_run()
	SaveManager.load_run()
	assert(SaveManager.pending_battle.is_empty(), "clear_battle_checkpoint + save_run must clear pending_battle on disk")
	retry_arena.queue_free()
	await get_tree().process_frame

	# Tutorial Catalog, Modal TutorialOverlay & Non-blocking TutorialToast verification
	var all_tuts: Array[TutorialData] = DataCatalog.get_all_tutorials()
	assert(all_tuts.size() == 4, "DataCatalog must load all 4 TutorialData resources")
	assert(DataCatalog.get_tutorial("pyramid_ready").presentation == TutorialData.Presentation.TOAST, "pyramid_ready tutorial must have TOAST presentation")

	SaveManager.settings.reset_tutorials()
	assert(SaveManager.settings.is_tutorial_needed(&"elite_targeting"), "elite_targeting must be needed after reset")
	TutorialOverlay.show_if_needed(self, &"elite_targeting")
	await get_tree().process_frame
	var active_modals: Array[Node] = get_tree().get_nodes_in_group(&"modal_overlay")
	assert(active_modals.size() == 1 and get_tree().paused, "TutorialOverlay must join modal_overlay group and pause SceneTree")
	var modal_inst: TutorialOverlay = active_modals[0] as TutorialOverlay
	modal_inst.confirm_and_close()
	await get_tree().process_frame
	assert(not get_tree().paused, "Closing TutorialOverlay must restore unpaused state")
	assert(SaveManager.settings.seen_tutorials.has("elite_targeting") and not SaveManager.settings.is_tutorial_needed(&"elite_targeting"), "Confirmed tutorial must be marked seen")

	TutorialOverlay.show_if_needed(self, &"qte_timing")
	await get_tree().process_frame
	var active_modals2: Array[Node] = get_tree().get_nodes_in_group(&"modal_overlay")
	assert(active_modals2.size() == 1, "qte_timing TutorialOverlay must open")
	var modal_inst2: TutorialOverlay = active_modals2[0] as TutorialOverlay
	assert(modal_inst2._ok_btn != null and modal_inst2._ok_btn.has_theme_stylebox_override("focus"), "Tutorial _ok_btn must have high-contrast focus stylebox")
	assert(modal_inst2._disable_btn != null and modal_inst2._disable_btn.has_theme_stylebox_override("focus"), "Tutorial _disable_btn must have high-contrast focus stylebox")

	# Test joypad [X] button skips and disables tutorials
	var joy_x: InputEventJoypadButton = InputEventJoypadButton.new()
	joy_x.button_index = JOY_BUTTON_X
	joy_x.pressed = true
	modal_inst2._input(joy_x)
	await get_tree().process_frame
	assert(not SaveManager.settings.tutorials_enabled, "Joypad [X] must skip and disable tutorials")
	assert(not get_tree().paused, "Joypad [X] must unpause game after skipping tutorial")

	# Test joypad [B] button closes tutorial
	SaveManager.settings.tutorials_enabled = true
	TutorialOverlay.show_if_needed(self, &"dodge_segments")
	await get_tree().process_frame
	var active_modals3: Array[Node] = get_tree().get_nodes_in_group(&"modal_overlay")
	assert(active_modals3.size() == 1, "dodge_segments TutorialOverlay must open")
	var modal_inst3: TutorialOverlay = active_modals3[0] as TutorialOverlay
	var joy_b: InputEventJoypadButton = InputEventJoypadButton.new()
	joy_b.button_index = JOY_BUTTON_B
	joy_b.pressed = true
	modal_inst3._input(joy_b)
	await get_tree().process_frame
	assert(not get_tree().paused, "Joypad [B] must confirm/close tutorial overlay")

	# Test joypad [A] button confirms tutorial
	SaveManager.settings.reset_tutorials()
	TutorialOverlay.show_if_needed(self, &"dodge_segments")
	await get_tree().process_frame
	var active_modals4: Array[Node] = get_tree().get_nodes_in_group(&"modal_overlay")
	assert(active_modals4.size() == 1, "dodge_segments TutorialOverlay re-open must succeed")
	var modal_inst4: TutorialOverlay = active_modals4[0] as TutorialOverlay
	var joy_a: InputEventJoypadButton = InputEventJoypadButton.new()
	joy_a.button_index = JOY_BUTTON_A
	joy_a.pressed = true
	modal_inst4._input(joy_a)
	await get_tree().process_frame
	assert(not get_tree().paused, "Joypad [A] must confirm and close tutorial overlay")

	SaveManager.settings.reset_tutorials()
	var toast_inst: TutorialToast = TutorialToast.show_if_needed(self, &"pyramid_ready")
	assert(toast_inst != null and toast_inst.is_inside_tree(), "TutorialToast must be spawned for pyramid_ready")
	assert(not get_tree().paused, "TutorialToast must NOT pause SceneTree")
	assert(SaveManager.settings.seen_tutorials.has("pyramid_ready"), "TutorialToast must immediately mark pyramid_ready seen")
	toast_inst.dismiss()
	await get_tree().process_frame

	SaveManager.settings.reset_tutorials()
	SaveManager.settings.master_volume = 1.0
	SaveManager.settings.music_volume = 0.85
	SaveManager.settings.sfx_volume = 0.90
	SaveManager.settings.fullscreen = false
	SaveManager.settings.save_to_disk(SaveManager.SETTINGS_PATH)
	print("[11] Settings, Audio Buses, Pause Menu, Battle Retry & Tutorial System verified OK")

	# 12. Verify Unique Boss Patterns, Telegraph Markers & Multi-Wave Sequences (Issue #10)
	var b_press: EnemyData = DataCatalog.get_enemy("boss_press")
	var b_ata: EnemyData = DataCatalog.get_enemy("boss_atamansha")
	var b_sat: EnemyData = DataCatalog.get_enemy("boss_satellite")
	assert(b_press != null and b_press.dodge_pattern_id == &"boss_press_hammers", "boss_press must have boss_press_hammers pattern")
	assert(b_press.dodge_patterns.has(&"boss_press_hammers") and b_press.dodge_patterns.has(&"press_crush"), "boss_press must have multi-wave dodge_patterns")
	assert(b_ata != null and b_ata.dodge_pattern_id == &"boss_atamansha_crane", "boss_atamansha must have boss_atamansha_crane pattern")
	assert(b_ata.dodge_patterns.has(&"boss_atamansha_crane") and b_ata.dodge_patterns.has(&"boss_atamansha_rotating"), "boss_atamansha must have rotating laser multi-wave")
	assert(b_sat != null and b_sat.dodge_pattern_id == &"boss_satellite_orbital", "boss_satellite must have boss_satellite_orbital pattern")
	assert(b_sat.dodge_patterns.size() == 3, "boss_satellite must have 3-wave sequence: orbital, homing, and interference")

	var sk_press: SkillData = DataCatalog.get_skill("enemy_heavy_press")
	var sk_laser: SkillData = DataCatalog.get_skill("enemy_laser_barrage")
	var sk_sat: SkillData = DataCatalog.get_skill("enemy_satellite_strike")
	assert(sk_press != null and sk_press.dodge_pattern_id == &"boss_press_hammers", "enemy_heavy_press skill must have boss_press_hammers")
	assert(sk_laser != null and sk_laser.dodge_pattern_id == &"boss_atamansha_crane", "enemy_laser_barrage skill must have boss_atamansha_crane")
	assert(sk_sat != null and sk_sat.dodge_pattern_id == &"boss_satellite_orbital", "enemy_satellite_strike skill must exist")

	# Test Telegraphing primitives & callbacks
	var test_dodge: DodgeArena = DodgeArena.new()
	add_child(test_dodge)
	await get_tree().process_frame
	test_dodge.start_dodge("TEST", &"saw_sweep", 10, 1.0, 10.0)

	var trig: Dictionary = {"rect": false, "line": false, "circle": false}
	test_dodge.add_telegraph_rect(Rect2(20, 20, 30, 80), 0.2, func() -> void:
		trig["rect"] = true
	)
	test_dodge.add_telegraph_line(Vector2(10, 10), Vector2(100, 100), 0.2, func() -> void:
		trig["line"] = true
	)
	test_dodge.add_telegraph_circle(Vector2(50, 50), 15.0, 0.2, func() -> void:
		trig["circle"] = true
	)
	assert(test_dodge._telegraphs.size() == 3, "3 telegraph markers must be registered")
	test_dodge._process(0.25)
	assert(trig["rect"] and trig["line"] and trig["circle"], "All telegraph callbacks must trigger upon timer completion")
	assert(test_dodge._telegraphs.is_empty(), "Telegraphs must be cleared after triggering")

	# Test unique Boss 1: Трёхголовый пресс (vertical hammers + floor shards)
	test_dodge.start_dodge("FELIX", &"boss_press_hammers", 18, 1.0, 3.0)
	test_dodge._spawn_pattern_wave()
	assert(test_dodge._bullets.size() > 0, "Hammer bullet must be spawned")
	assert(test_dodge._telegraphs.size() > 0, "Vertical column telegraph must be created for hammer")
	var hammer_entry: Dictionary = test_dodge._bullets[0]
	assert(hammer_entry["type"] == &"hammer" and bool(hammer_entry.get("primed", false)), "Hammer must start in primed state")
	test_dodge._process(0.45)
	assert(not bool(hammer_entry.get("primed", true)), "Hammer must unprime and fall after telegraph finishes")
	var h_node: Area2D = hammer_entry["node"] as Area2D
	if is_instance_valid(h_node):
		h_node.position.y = test_dodge._box_origin.y + test_dodge.BOX_H - 7.0
	test_dodge._process(0.05)
	var found_shard: bool = false
	for b_e: Dictionary in test_dodge._bullets:
		if b_e.get("type") == &"shard":
			found_shard = true
			break
	assert(found_shard, "Hammer ground impact must spawn shards in floor zone")

	# Test unique Boss 2: Атаманша (Crane scanning laser & rotating beams)
	test_dodge.start_dodge("FELIX", &"boss_atamansha_crane", 20, 1.0, 3.0)
	test_dodge._spawn_pattern_wave()
	assert(test_dodge._bullets.size() > 0, "Lead laser bullet must be spawned")
	assert(test_dodge._telegraphs.size() > 0, "Crane laser sight line telegraph must be created")
	var bullets_before_burst: int = test_dodge._bullets.size()
	test_dodge._process(0.45)
	assert(test_dodge._bullets.size() > bullets_before_burst, "Laser salvo must fire along telegraphed trajectory")

	test_dodge.start_dodge("FELIX", &"boss_atamansha_rotating", 16, 1.0, 3.0)
	test_dodge._spawn_pattern_wave()
	var orbit_count: int = 0
	for b_e: Dictionary in test_dodge._bullets:
		if b_e.get("type") == &"orbit":
			orbit_count += 1
	assert(orbit_count >= 3, "Atamansha rotating beams must spawn at least 3 orbiting bullets")
	var prev_angle: float = float(test_dodge._bullets[0].get("angle", 0.0))
	test_dodge._process(0.1)
	assert(float(test_dodge._bullets[0].get("angle", 0.0)) > prev_angle, "Orbiting bullets must rotate over time")

	# Test unique Boss 3: Спящий спутник (Orbital bombardment, homing radio-spheres, phase interference)
	test_dodge.start_dodge("FELIX", &"boss_satellite_orbital", 22, 1.0, 3.0)
	test_dodge._spawn_pattern_wave()
	assert(test_dodge._bullets.size() > 0 and test_dodge._telegraphs.size() > 0, "Orbital bomb and circular reticle must be created")

	test_dodge.start_dodge("FELIX", &"boss_satellite_homing", 14, 1.0, 3.0)
	test_dodge._spawn_pattern_wave()
	var found_homing: bool = false
	for b_e: Dictionary in test_dodge._bullets:
		if b_e.get("type") == &"homing":
			found_homing = true
			break
	assert(found_homing, "Satellite homing radio-sphere must be spawned")

	test_dodge.start_dodge("FELIX", &"boss_satellite_interference", 12, 1.0, 3.0)
	test_dodge._spawn_pattern_wave()
	var found_wave: bool = false
	for b_e: Dictionary in test_dodge._bullets:
		if b_e.get("type") == &"wave":
			found_wave = true
			break
	assert(found_wave, "Satellite phase interference pulse wave must be spawned")

	# Test Multi-Wave Sequencer (Array of waves + Comma separated + Simultaneous '+')
	var wave_res: Dictionary = {"switched": false}
	test_dodge.wave_started.connect(func(idx: int, count: int, pat: StringName) -> void:
		wave_res["switched"] = true
	)
	test_dodge.start_dodge("FELIX", [&"boss_press_hammers", &"acid_rain"], 15, 1.0, 2.0)
	assert(test_dodge._pattern_sequence.size() == 2 and test_dodge._current_wave_index == 0, "Multi-wave must initialize with 2 waves at index 0")
	test_dodge._process(1.1)
	assert(wave_res["switched"] and test_dodge._current_wave_index == 1 and test_dodge._pattern_id == &"acid_rain", "Sequencer must advance to wave 2 at midpoint")

	test_dodge.start_dodge("MULE", "boss_press_hammers,press_crush", 15, 1.0, 2.0)
	assert(test_dodge._pattern_sequence.size() == 2, "Comma-separated string must parse into 2 waves")

	test_dodge.start_dodge("HOUND", &"boss_press_hammers+acid_rain", 15, 1.0, 2.0)
	test_dodge._spawn_pattern_wave()
	var has_hammer: bool = false
	var has_acid: bool = false
	for b_e: Dictionary in test_dodge._bullets:
		if b_e.get("type") == &"hammer":
			has_hammer = true
		if (b_e.get("node") as Area2D).position.y < test_dodge._box_origin.y:
			has_acid = true
	assert(has_hammer and has_acid, "Simultaneous '+' combo must spawn bullets from both patterns")

	test_dodge.force_finish()
	assert(not test_dodge._active and test_dodge._bullets.is_empty(), "force_finish must clear active state and bullets")
	test_dodge.queue_free()
	await get_tree().process_frame
	print("[12] Unique Boss Bullet Patterns, Telegraph Markers & Multi-Wave Sequences (Issue #10) verified OK")

	# 13. Front Mission Weight & Power Output System (Issue #8)
	var felix_test: CatMechInstance = SaveManager.party[0]
	assert(felix_test.body_part.data.power_output == 35, "Felix Body power_output must be 35")
	assert(felix_test.body_part.data.max_weight_capacity == 35, "max_weight_capacity alias must match power_output")
	var f_tot_w: int = felix_test.get_total_weight()
	assert(f_tot_w == 10 + 12 + 11, "Felix total weight must be 33 tons (10 body + 12 arms + 11 legs)")
	assert(felix_test.get_power_capacity() == 35, "Felix power capacity must be 35 tons")
	assert(not felix_test.is_overweight(), "Default Felix assembly must not be overweight")
	assert(felix_test.get_overweight() == 0, "Default overweight must be 0")
	assert(is_equal_approx(felix_test.get_overweight_penalty_multiplier(), 1.0), "No overweight penalty multiplier for normal weight")

	# Overweight simulation: equip heavy Titan Arms (22 tons) and Titan Legs (20 tons) on Felix Body (capacity 35)
	var titan_arms_data: PartData = DataCatalog.get_part("titan_arms")
	var titan_legs_data: PartData = DataCatalog.get_part("titan_legs")
	assert(titan_arms_data != null and titan_legs_data != null, "Titan parts must be loaded in catalog")

	var old_arms: PartInstance = felix_test.set_part(PartData.PartSlot.ARMS, PartInstance.new(titan_arms_data))
	# Weight is now 10 (body) + 22 (arms) + 11 (legs) = 43 tons. Overweight by 8 tons.
	assert(felix_test.get_total_weight() == 43, "Projected weight with Titan arms must be 43 tons")
	assert(felix_test.is_overweight(), "Felix must be overweight with Titan arms")
	assert(felix_test.get_overweight() == 8, "Overweight must be 8 tons")
	# 8 * 0.3 = 2.4 penalty -> clamped to 0.15 floor
	assert(is_equal_approx(felix_test.get_overweight_penalty_multiplier(), 0.15), "Heavy overweight must clamp to 0.15 floor")
	assert(is_equal_approx(felix_test.get_dodge_speed_multiplier(), 0.15), "Dodge speed multiplier must clamp to 0.15")

	# Single unit overweight test: custom part with 1 ton overweight
	var p_1ton_over: PartData = PartData.new()
	p_1ton_over.slot = PartData.PartSlot.ARMS
	p_1ton_over.weight = 15 # 10 (body) + 15 (arms) + 11 (legs) = 36 vs 35 capacity -> 1 ton overweight!
	p_1ton_over.base_speed = 16
	felix_test.set_part(PartData.PartSlot.ARMS, PartInstance.new(p_1ton_over))
	assert(felix_test.get_total_weight() == 36, "Total weight must be 36 tons")
	assert(felix_test.get_overweight() == 1, "Overweight must be exactly 1 ton")
	assert(is_equal_approx(felix_test.get_overweight_penalty_multiplier(), 0.7), "1 ton overweight must apply 30% penalty (0.7x mult)")
	assert(is_equal_approx(felix_test.get_dodge_speed_multiplier(), 0.7), "Dodge speed multiplier must be 0.7")
	var normal_init: int = felix_test.legs_part.get_base_speed()
	assert(felix_test.get_initiative_score() == int(float(normal_init) * 0.7), "Initiative must be reduced by 30% when 1 ton overweight")

	# Both broken legs AND overweight
	felix_test.legs_part.current_hp = 0
	var broken_and_over_init: int = felix_test.get_initiative_score()
	var broken_and_over_dodge: float = felix_test.get_dodge_speed_multiplier()
	assert(broken_and_over_init == int(float(int(float(normal_init) * 0.3)) * 0.7), "Both broken legs and overweight penalties must stack")
	assert(is_equal_approx(broken_and_over_dodge, 0.6 * 0.7), "Both dodge penalties must stack multiplicatively")

	# Restore Felix
	felix_test.legs_part.repair_full()
	felix_test.set_part(PartData.PartSlot.ARMS, old_arms)
	assert(not felix_test.is_overweight(), "Felix must be normal after restoring arms")

	# Test strict_weight_limit setting
	SaveManager.settings.strict_weight_limit = true
	assert(SaveManager.settings.strict_weight_limit, "Strict weight limit setting must be enabled")
	SaveManager.settings.strict_weight_limit = false

	# Verify PartData .tres roundtrip in temporary user:// sandbox without dirtying res:// working tree
	var sample_part: PartData = DataCatalog.get_part("felix_body")
	var temp_part_path: String = "user://verify_part_roundtrip.tres"
	assert(sample_part != null and ResourceSaver.save(sample_part, temp_part_path) == OK, "PartData ResourceSaver roundtrip must succeed")
	var loaded_part: PartData = ResourceLoader.load(temp_part_path) as PartData
	assert(loaded_part != null and loaded_part.power_output == sample_part.power_output and loaded_part.weight == sample_part.weight, "Saved PartData must preserve power_output and weight")
	if FileAccess.file_exists(temp_part_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_part_path))

	print("[13] Front Mission Weight & Power Output System (Issue #8) verified OK")

	# 14. Verify Issue #26: Game Balance, Trump Card Pyramid, Partial Carryover, Inventory HP & NG+
	SaveManager.start_new_run(123999)
	# 14.1 Start without free titan body
	assert(SaveManager.spare_parts_inventory.size() == 1, "Starter inventory must only have scrap_arms")
	var starter_part: Dictionary = SaveManager.spare_parts_inventory[0] as Dictionary
	assert(starter_part["part_id"] == "scrap_arms", "Starter part must be scrap_arms")

	# 14.2 Partial sync carryover
	SaveManager.sync_gauge = 100
	SaveManager.prepare_battle_sync()
	assert(SaveManager.sync_gauge <= 25 + int(SaveManager.shuttle_upgrades.get("harmonic_battery", 0)) * 12, "Battle sync carryover must be capped at 25% + battery bonus")

	# 14.3 Overheat & Pyramid Trump Card
	var pyr_check_arena: CombatArena = pyr_arena_packed.instantiate() as CombatArena
	pyr_check_arena.setup_battle({"node_id": 1, "node_type": "COMBAT"})
	add_child(pyr_check_arena)
	await get_tree().process_frame
	SaveManager.sync_gauge = 100
	pyr_check_arena._activate_bremen_pyramid()
	assert(pyr_check_arena._pyramid_active, "Pyramid must be active after activation")
	pyr_check_arena._selected_skill = DataCatalog.get_skill("pyramid_2_acoustic_storm")
	pyr_check_arena._on_qte_completed(1.5, "КРИТ-СИНХРО", 12)
	assert(SaveManager.sync_gauge == 0, "No sync must be gained during active Pyramid or overheat")
	assert(not pyr_check_arena._pyramid_active, "Pyramid must undock after 1 ultimate action")
	assert(pyr_check_arena._pyramid_overheat_rounds == 1, "Pyramid must trigger 1 round of overheat")
	pyr_check_arena.queue_free()
	await get_tree().process_frame

	# 14.4 Inventory HP preservation & Modifiers application
	var test_cat: CatMechInstance = SaveManager.party[0]
	test_cat.arms_part.current_hp = 15
	var damaged_hp: int = test_cat.arms_part.current_hp
	var garage_inst: GarageScene = (load("res://src/garage/garage_scene.tscn") as PackedScene).instantiate() as GarageScene
	add_child(garage_inst)
	await get_tree().process_frame
	var scrap_pdata: PartData = DataCatalog.get_part("scrap_arms")
	garage_inst._selected_cat_idx = 0
	garage_inst._equip_inventory_part(0, scrap_pdata, 40)
	var stored_entry: Dictionary = SaveManager.spare_parts_inventory[0] as Dictionary
	assert(stored_entry["current_hp"] == damaged_hp, "Unequipped part must retain its damaged HP in inventory")
	assert(test_cat.arms_part.data.part_id == &"scrap_arms", "Scrap arms must be equipped")
	garage_inst.queue_free()
	await get_tree().process_frame

	# 14.5 NG+ Cycle Scaling
	assert(SaveManager.ng_cycle == 0, "Default ng_cycle must be 0")
	SaveManager.advance_to_ng_plus_cycle()
	assert(SaveManager.ng_cycle == 1, "ng_cycle must be 1 after advancing")
	assert(SaveManager.highest_ng_cycle == 1, "highest_ng_cycle must track 1")
	assert(SaveManager.get_enemy_hp_mult() > 1.0, "Enemy HP mult must scale above 1.0 in NG+")
	assert(SaveManager.get_enemy_damage_mult() > 1.0, "Enemy damage mult must scale above 1.0 in NG+")

	# 14.6 Progressive Shuttle Upgrade Costs
	SaveManager.shuttle_upgrades["hull_reinforce"] = 0
	assert(SaveManager.get_shuttle_upgrade_cost("hull_reinforce") == 40, "Level 0 hull upgrade must cost 40")
	SaveManager.shuttle_upgrades["hull_reinforce"] = 1
	assert(SaveManager.get_shuttle_upgrade_cost("hull_reinforce") == 80, "Level 1 hull upgrade must cost 80")
	SaveManager.shuttle_upgrades["hull_reinforce"] = 2
	assert(SaveManager.get_shuttle_upgrade_cost("hull_reinforce") == 140, "Level 2 hull upgrade must cost 140")

	# 14.7 Hard Reset / Reset Progress
	SaveManager.titanium_scrap = 500
	SaveManager.ai_cores = 10
	SaveManager.hard_reset_all_progress()
	assert(SaveManager.titanium_scrap == 0 and SaveManager.ai_cores == 0, "Hard reset must clear scrap and cores")
	assert(SaveManager.ng_cycle == 0 and SaveManager.highest_ng_cycle == 0, "Hard reset must clear NG+ cycles")
	assert(SaveManager.unlocked_perks.is_empty(), "Hard reset must clear unlocked perks")
	assert(not SaveManager.has_active_run, "Hard reset must delete active run")
	print("[14] Issue #26: Game Balance, Trump Card Pyramid, Partial Carryover, Inventory HP Preservation, Hard Reset & NG+ Cycle verified OK")

	# 15. Verify Issue #28: Dynamic 4-Run Story Loop & Sequential Biome Unlock Topology
	# 15.1 Verify StoryProgressionData enum and defaults
	var sp_fresh: StoryProgressionData = StoryProgressionData.new()
	assert(int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT) == 0, "CYCLE_0_SOLO_CAT must be 0")
	assert(int(StoryProgressionData.StoryPhase.CYCLE_1_DUO) == 1, "CYCLE_1_DUO must be 1")
	assert(int(StoryProgressionData.StoryPhase.CYCLE_2_TRIO) == 2, "CYCLE_2_TRIO must be 2")
	assert(int(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET) == 3, "CYCLE_3_QUARTET must be 3")
	assert(int(StoryProgressionData.StoryPhase.COMPLETED) == 4, "COMPLETED must be 4")
	assert(sp_fresh.current_phase == StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT, "Default phase must be CYCLE_0_SOLO_CAT")
	assert(sp_fresh.unlocked_party_members == [&"FELIX"], "Default unlocked party members must be FELIX only")
	assert(sp_fresh.unlocked_fusion_tiers == [0], "Default unlocked fusion tiers must be [0]")

	# 15.2 Verify phase advancement and companion defaults
	assert(sp_fresh.advance_phase(), "Advancing from CYCLE_0 must succeed")
	assert(sp_fresh.current_phase == StoryProgressionData.StoryPhase.CYCLE_1_DUO, "Advanced phase must be CYCLE_1_DUO")
	assert(sp_fresh.unlocked_party_members.has(&"FELIX") and sp_fresh.unlocked_party_members.has(&"HOUND"), "CYCLE_1_DUO must unlock FELIX and HOUND")
	assert(sp_fresh.unlocked_fusion_tiers.has(1), "CYCLE_1_DUO must unlock Tier 1 fusion")

	assert(sp_fresh.advance_phase(), "Advancing from CYCLE_1 must succeed")
	assert(sp_fresh.current_phase == StoryProgressionData.StoryPhase.CYCLE_2_TRIO, "Advanced phase must be CYCLE_2_TRIO")
	assert(sp_fresh.unlocked_party_members.has(&"MULE"), "CYCLE_2_TRIO must unlock MULE")
	assert(sp_fresh.unlocked_fusion_tiers.has(2), "CYCLE_2_TRIO must unlock Tier 2 fusion")

	assert(sp_fresh.advance_phase(), "Advancing from CYCLE_2 must succeed")
	assert(sp_fresh.current_phase == StoryProgressionData.StoryPhase.CYCLE_3_QUARTET, "Advanced phase must be CYCLE_3_QUARTET")
	assert(sp_fresh.unlocked_party_members.has(&"COCK"), "CYCLE_3_QUARTET must unlock COCK")
	assert(sp_fresh.unlocked_fusion_tiers.has(3), "CYCLE_3_QUARTET must unlock Tier 3 fusion")

	assert(sp_fresh.advance_phase(), "Advancing from CYCLE_3 to COMPLETED must succeed")
	assert(sp_fresh.current_phase == StoryProgressionData.StoryPhase.COMPLETED, "Advanced phase must be COMPLETED")
	assert(not sp_fresh.advance_phase(), "Advancing beyond COMPLETED must return false")

	# 15.3 Verify Unit Test save/load roundtrip of StoryProgressionData
	var sp_custom: StoryProgressionData = StoryProgressionData.new()
	sp_custom.set_phase(StoryProgressionData.StoryPhase.CYCLE_2_TRIO)
	sp_custom.seen_boomer_dialog = true
	sp_custom.player_is_boomer = true
	sp_custom.concert_hall_liberated = true
	var sp_dict: Dictionary = sp_custom.to_dict()
	var sp_loaded: StoryProgressionData = StoryProgressionData.new()
	sp_loaded.from_dict(sp_dict)
	assert(sp_loaded.current_phase == StoryProgressionData.StoryPhase.CYCLE_2_TRIO, "Roundtrip phase mismatch")
	assert(sp_loaded.unlocked_party_members == [&"FELIX", &"HOUND", &"MULE"], "Roundtrip party members mismatch")
	assert(sp_loaded.unlocked_fusion_tiers == [0, 1, 2], "Roundtrip fusion tiers mismatch")
	assert(sp_loaded.seen_boomer_dialog and sp_loaded.player_is_boomer and sp_loaded.concert_hall_liberated, "Roundtrip flags mismatch")

	var test_res_path: String = "user://test_story_progression.tres"
	var res_save_err: Error = ResourceSaver.save(sp_custom, test_res_path)
	assert(res_save_err == OK, "ResourceSaver failed to save StoryProgressionData")
	var sp_disk_res: StoryProgressionData = ResourceLoader.load(test_res_path) as StoryProgressionData
	assert(sp_disk_res != null and sp_disk_res.current_phase == StoryProgressionData.StoryPhase.CYCLE_2_TRIO, "ResourceLoader failed to load StoryProgressionData")
	if FileAccess.file_exists(test_res_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_res_path))

	# 15.4 Verify SaveManager.meta_save.json stores current_phase, unlocked_party_members, unlocked_fusion_tiers
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_2_TRIO)
	SaveManager.save_meta()
	assert(FileAccess.file_exists(SaveManager.META_SAVE_PATH), "meta_save.json must exist")
	var mfile: FileAccess = FileAccess.open(SaveManager.META_SAVE_PATH, FileAccess.READ)
	assert(mfile != null, "Failed to read meta_save.json")
	var meta_raw: Variant = JSON.parse_string(mfile.get_as_text())
	mfile.close()
	assert(meta_raw is Dictionary, "meta_save.json must be valid JSON dictionary")
	var mdict: Dictionary = meta_raw as Dictionary
	assert(mdict.has("current_phase") and int(mdict["current_phase"]) == 2, "meta_save.json must store current_phase at top-level")
	assert(mdict.has("unlocked_party_members") and (mdict["unlocked_party_members"] as Array).has("MULE"), "meta_save.json must store unlocked_party_members at top-level")
	assert(mdict.has("unlocked_fusion_tiers") and (mdict["unlocked_fusion_tiers"] as Array).map(func(v: Variant) -> int: return int(v)).has(2), "meta_save.json must store unlocked_fusion_tiers at top-level")

	SaveManager.story_progression = null
	SaveManager.load_meta()
	assert(SaveManager.story_progression != null, "load_meta() must recreate story_progression")
	assert(SaveManager.get_story_phase() == StoryProgressionData.StoryPhase.CYCLE_2_TRIO, "Loaded phase mismatch")
	assert(SaveManager.story_progression.unlocked_party_members.has(&"MULE"), "Loaded unlocked members mismatch")

	# 15.5 Verify SaveManager.start_new_run() initializes party matching current story phase
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT)
	SaveManager.start_new_run(888111)
	assert(SaveManager.party.size() == 1 and SaveManager.party[0].cat_id == &"FELIX", "CYCLE_0 must start with Solo Felix")

	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_1_DUO)
	SaveManager.start_new_run(888222)
	assert(SaveManager.party.size() == 2 and SaveManager.has_party_member("FELIX") and SaveManager.has_party_member("HOUND"), "CYCLE_1 must start with Felix and Hound")

	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_2_TRIO)
	SaveManager.start_new_run(888333)
	assert(SaveManager.party.size() == 3 and SaveManager.has_party_member("MULE"), "CYCLE_2 must start with Trio (including MULE)")

	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET)
	SaveManager.start_new_run(888444)
	assert(SaveManager.party.size() == 4 and SaveManager.has_party_member("COCK"), "CYCLE_3 must start with full Quartet (including COCK)")

	# 15.6 Verify on party wipe, unlocked characters are not lost; subsequent runs start with all unlocked companions
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_1_DUO)
	SaveManager.start_new_run(777111)
	assert(SaveManager.party.size() == 2, "Starting run in CYCLE_1 must have 2 cats")
	SaveManager.recruit_cat("MULE")
	assert(SaveManager.party.size() == 3, "After recruiting MULE party size must be 3")
	assert(SaveManager.story_progression.unlocked_party_members.has(&"MULE"), "MULE must be permanently unlocked")

	# Simulate party wipe
	SaveManager.delete_run_save()
	assert(not SaveManager.has_active_run, "Run save must be deleted after party wipe")
	SaveManager.load_meta()
	assert(SaveManager.story_progression.unlocked_party_members.has(&"MULE"), "MULE must persist in meta-save across wipe")

	SaveManager.start_new_run(777222)
	assert(SaveManager.party.size() == 3 and SaveManager.has_party_member("MULE"), "Subsequent run after wipe must start with unlocked companions")

	# 15.7 Verify MapGenerator.generate_sector_dag() floor count and sector theme adaptation
	# Prologue (Run 0): shortened Blue Biome (7 floors)
	var dag_c0: Array[Dictionary] = MapGenerator.generate_sector_dag(555, 1, -1, int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT))
	assert(dag_c0[dag_c0.size() - 1]["floor"] == 7, "Prologue must adapt floor count to 7")
	assert(dag_c0[dag_c0.size() - 1]["type"] == "BOSS", "Floor 7 must be BOSS node in Prologue")
	assert(dag_c0[0]["theme"] == "BLUE", "Prologue sector theme must be BLUE")
	assert(MapGenerator.get_sector_theme(1, int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT)) == "BLUE", "Sector theme for CYCLE_0 must be BLUE")
	assert(MapGenerator.get_sector_floor_count(1, int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT)) == 7, "Sector floor count for CYCLE_0 must be 7")

	# Canonical unified campaign sequence: Yellow (Sector 1, 15) -> Purple (Sector 2, 15) -> Blue (Sector 3, 7)
	var dag_s1: Array[Dictionary] = MapGenerator.generate_sector_dag(555, 1, -1, int(StoryProgressionData.StoryPhase.CYCLE_1_DUO))
	assert(dag_s1[dag_s1.size() - 1]["floor"] == 15 and dag_s1[0]["theme"] == "YELLOW", "Sector 1 must be 15 floors and YELLOW theme")
	assert(MapGenerator.get_sector_theme(1) == "YELLOW", "Sector 1 default theme must be YELLOW")
	assert(MapGenerator.get_sector_title(1, int(StoryProgressionData.StoryPhase.CYCLE_1_DUO)).find("Жёлтый биом") != -1, "Sector 1 title must mention Жёлтый биом")

	var dag_s2: Array[Dictionary] = MapGenerator.generate_sector_dag(555, 2, -1, int(StoryProgressionData.StoryPhase.CYCLE_2_TRIO))
	assert(dag_s2[dag_s2.size() - 1]["floor"] == 15 and dag_s2[0]["theme"] == "PURPLE", "Sector 2 must be 15 floors and PURPLE theme")
	assert(MapGenerator.get_sector_theme(2) == "PURPLE", "Sector 2 default theme must be PURPLE")

	var dag_s3: Array[Dictionary] = MapGenerator.generate_sector_dag(555, 3, -1, int(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET))
	assert(dag_s3[dag_s3.size() - 1]["floor"] == MapGenerator.SHORTENED_FLOORS and dag_s3[0]["theme"] == "BLUE", "Sector 3 must be shortened 7 floors and BLUE theme")
	assert(MapGenerator.get_sector_theme(3) == "BLUE", "Sector 3 default theme must be BLUE")

	var dag_s4: Array[Dictionary] = MapGenerator.generate_sector_dag(555, 4, -1, int(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET))
	assert(dag_s4[dag_s4.size() - 1]["floor"] == MapGenerator.SHORTENED_FLOORS and dag_s4[0]["theme"] == "BLUE", "Sector 4 must be shortened 7 floors and BLUE theme")
	assert(MapGenerator.get_sector_theme(4) == "BLUE", "Sector 4 default theme must be BLUE")

	print("[15] Issue #28: Dynamic 4-Run Story Loop, Biome Themes, Save/Load Roundtrip & Wipe Persistence verified OK")

	# =========================================================================
	# [16] Issue #30: 4-Phase Final Boss with Color Vulnerability Matrix & Ensemble Finisher
	# =========================================================================
	print("\n--- [16] VERIFYING ISSUE #30: 4-PHASE FINAL BOSS & ENSEMBLE FINISHER ---")

	# 16.1 BossColoredSegment data class manages affinity color, shielding, and damage filters
	var seg_blue: BossColoredSegment = BossColoredSegment.new(
		&"segment_blue",
		"Синий резонатор",
		BossColoredSegment.AffinityColor.BLUE,
		100, # HP
		20,  # Shield
		2,   # Armor
		1,   # Required tier
		&"FELIX"
	)
	assert(seg_blue.affinity_color == BossColoredSegment.AffinityColor.BLUE, "Affinity color must be BLUE")
	assert(seg_blue.current_hp == 100 and seg_blue.shield == 20, "HP and Shield must match initial values")
	assert(seg_blue.is_vulnerable_to(&"FELIX"), "Blue segment must be vulnerable to FELIX")
	assert(not seg_blue.is_vulnerable_to(&"HOUND"), "Blue segment must not be vulnerable to HOUND solo")
	assert(not seg_blue.is_vulnerable_to(&"MULE"), "Blue segment must not be vulnerable to MULE solo")
	assert(not seg_blue.is_vulnerable_to(&"COCK"), "Blue segment must not be vulnerable to COCK solo")

	# 16.2 Attacking a segment with a non-matching hero deals 0 damage, plays dissonant clipping SFX, and displays floating notification \"0! МУЗЫКА СЛИШКОМ СЛАБАЯ!\"
	var immune_res: Dictionary = seg_blue.apply_damage(50, &"HOUND", 0)
	assert(immune_res["damage"] == 0, "Non-matching hero attack must deal strictly 0 damage")
	assert(immune_res["immune"] == true, "Non-matching attack must flag immune=true")
	assert(immune_res["floating_text"] == "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!", "Non-matching attack must display '0! МУЗЫКА СЛИШКОМ СЛАБАЯ!'")
	assert(immune_res["sfx"] == "dissonance", "Non-matching attack must trigger dissonant SFX")
	assert(seg_blue.current_hp == 100 and seg_blue.shield == 20, "Target HP and shield must be untouched on non-matching attack")

	AudioManager.play_sfx("dissonance")
	assert(AudioManager.last_sfx_played == "dissonance", "AudioManager must support dissonance SFX")
	AudioManager.play_sfx("clipping")
	assert(AudioManager.last_sfx_played == "clipping", "AudioManager must support clipping SFX")

	# Matching attack: absorbs shield, reduces armor, damages HP
	var hit_res_felix: Dictionary = seg_blue.apply_damage(30, &"FELIX", 0)
	assert(not hit_res_felix["immune"], "Matching hero attack must not be immune")
	assert(seg_blue.shield == 0, "20 shield absorbed from 30 raw damage")
	assert(hit_res_felix["absorbed_by_shield"] == 20, "Shield absorption mismatch")
	assert(hit_res_felix["damage"] == 8, "Damage after shield and armor must be 8")
	assert(seg_blue.current_hp == 92, "HP must be 92")

	# 16.3 Fusion attacks correctly deal multi-color damage corresponding to their constituent members
	var seg_red: BossColoredSegment = BossColoredSegment.new(&"segment_red", "Красный глушитель", BossColoredSegment.AffinityColor.RED, 100, 0, 0, 2, &"HOUND")
	var seg_yellow: BossColoredSegment = BossColoredSegment.new(&"segment_yellow", "Жёлтый цензор", BossColoredSegment.AffinityColor.YELLOW, 100, 0, 0, 3, &"MULE")
	var seg_purple: BossColoredSegment = BossColoredSegment.new(&"segment_purple", "Фиолетовый фильтр", BossColoredSegment.AffinityColor.PURPLE, 100, 0, 0, 3, &"COCK")
	assert(BossColoredSegment.string_to_color("GREEN") == BossColoredSegment.AffinityColor.PURPLE, "Legacy GREEN string must map to PURPLE")

	# Tier 1 (ROBO_CATDOG): Blue + Red
	assert(seg_blue.is_vulnerable_to(&"FELIX", 1) and seg_blue.is_vulnerable_to(&"HOUND", 1), "Tier 1 must damage Blue")
	assert(seg_red.is_vulnerable_to(&"FELIX", 1) and seg_red.is_vulnerable_to(&"HOUND", 1), "Tier 1 must damage Red")
	assert(not seg_yellow.is_vulnerable_to(&"FELIX", 1), "Tier 1 must NOT damage Yellow")
	assert(not seg_purple.is_vulnerable_to(&"FELIX", 1), "Tier 1 must NOT damage Purple")

	var t1_yellow_hit: Dictionary = seg_yellow.apply_damage(60, &"FELIX", 1)
	assert(t1_yellow_hit["damage"] == 0 and t1_yellow_hit["immune"] and t1_yellow_hit["floating_text"] == "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!", "Tier 1 on Yellow must deal 0 damage with weak music alert")

	# Tier 2 (ROBO_CATDOG_DONKEY): Blue + Red + Yellow
	assert(seg_blue.is_vulnerable_to(&"FELIX", 2), "Tier 2 must damage Blue")
	assert(seg_red.is_vulnerable_to(&"FELIX", 2), "Tier 2 must damage Red")
	assert(seg_yellow.is_vulnerable_to(&"FELIX", 2), "Tier 2 must damage Yellow")
	assert(not seg_purple.is_vulnerable_to(&"FELIX", 2), "Tier 2 must NOT damage Purple")

	var t2_purple_hit: Dictionary = seg_purple.apply_damage(60, &"FELIX", 2)
	assert(t2_purple_hit["damage"] == 0 and t2_purple_hit["immune"] and t2_purple_hit["floating_text"] == "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!", "Tier 2 on Purple must deal 0 damage with weak music alert")

	# Tier 3 (ROBO_MEGA_PYRAMID): Blue + Red + Yellow + Purple (Universal spectral damage)
	assert(seg_blue.is_vulnerable_to(&"FELIX", 3), "Tier 3 must damage Blue")
	assert(seg_red.is_vulnerable_to(&"FELIX", 3), "Tier 3 must damage Red")
	assert(seg_yellow.is_vulnerable_to(&"FELIX", 3), "Tier 3 must damage Yellow")
	assert(seg_purple.is_vulnerable_to(&"FELIX", 3), "Tier 3 must damage Purple")

	var t3_purple_hit: Dictionary = seg_purple.apply_damage(45, &"FELIX", 3)
	assert(t3_purple_hit["damage"] == 45 and not t3_purple_hit["immune"], "Tier 3 Mega-Pyramid must successfully damage Purple")

	# 16.4 Phase gates enforce fusion requirements:
	# - Phase 1 -> 2 requires Tier 1 (ROBO_CATDOG)
	# - Phase 2 -> 3 requires Tier 2 (ROBO_CATDOG_DONKEY)
	# - Phase 3 -> 4 requires Tier 3 (ROBO_MEGA_PYRAMID)
	var boss_ctrl: FinalBossController = FinalBossController.new()
	assert(boss_ctrl.current_phase == FinalBossController.Phase.PHASE_1_BLUE, "Boss must start in Phase 1 (Blue)")

	# Phase 1 -> 2 gate checks
	var p1_gate_notier: Dictionary = boss_ctrl.check_phase_gate(1, [&"FELIX", &"HOUND"], 0)
	assert(not p1_gate_notier["allowed"] and not p1_gate_notier["rejected"] and p1_gate_notier["requires_tier"] == 1, "Phase 1 -> 2 must require Tier 1 fusion")
	var p1_gate_pass: Dictionary = boss_ctrl.check_phase_gate(1, [&"FELIX", &"HOUND"], 1)
	assert(p1_gate_pass["allowed"] and p1_gate_pass["next_phase"] == 2, "Phase 1 -> 2 must pass with Tier 1")

	# Phase 2 -> 3 gate checks
	var p2_gate_notier: Dictionary = boss_ctrl.check_phase_gate(2, [&"FELIX", &"HOUND", &"MULE"], 1)
	assert(not p2_gate_notier["allowed"] and not p2_gate_notier["rejected"] and p2_gate_notier["requires_tier"] == 2, "Phase 2 -> 3 must require Tier 2 fusion")
	var p2_gate_pass: Dictionary = boss_ctrl.check_phase_gate(2, [&"FELIX", &"HOUND", &"MULE"], 2)
	assert(p2_gate_pass["allowed"] and p2_gate_pass["next_phase"] == 3, "Phase 2 -> 3 must pass with Tier 2")

	# Phase 3 -> 4 gate checks
	var p3_gate_notier: Dictionary = boss_ctrl.check_phase_gate(3, [&"FELIX", &"HOUND", &"MULE", &"COCK"], 2)
	assert(not p3_gate_notier["allowed"] and not p3_gate_notier["rejected"] and p3_gate_notier["requires_tier"] == 3, "Phase 3 -> 4 must require Tier 3 fusion")
	var p3_gate_pass: Dictionary = boss_ctrl.check_phase_gate(3, [&"FELIX", &"HOUND", &"MULE", &"COCK"], 3)
	assert(p3_gate_pass["allowed"] and p3_gate_pass["next_phase"] == 4, "Phase 3 -> 4 must pass with Tier 3")

	# 16.5 Scripted narrative rejection kicks player back to Hub if required party members are missing
	# Run 0 (Solo Cat): missing Hound on Phase 1 defeat
	var run0_boss: FinalBossController = FinalBossController.new()
	var run0_eject: Dictionary = run0_boss.check_phase_gate(1, [&"FELIX"], 0)
	assert(run0_eject["rejected"] == true, "Run 0 missing Hound must trigger scripted rejection")
	assert(run0_eject["target_story_phase"] == StoryProgressionData.StoryPhase.CYCLE_1_DUO, "Run 0 rejection must target CYCLE_1_DUO")
	assert(run0_eject["floating_text"] == "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!", "Run 0 rejection must display '0! МУЗЫКА СЛИШКОМ СЛАБАЯ!'")
	assert(run0_eject["sfx"] == "dissonance", "Run 0 rejection must trigger dissonant SFX")

	# Run 1 (Duo): missing Mule on Phase 2 defeat
	var run1_boss: FinalBossController = FinalBossController.new()
	var run1_eject: Dictionary = run1_boss.check_phase_gate(2, [&"FELIX", &"HOUND"], 1)
	assert(run1_eject["rejected"] == true, "Run 1 missing Mule must trigger scripted rejection")
	assert(run1_eject["target_story_phase"] == StoryProgressionData.StoryPhase.CYCLE_2_TRIO, "Run 1 rejection must target CYCLE_2_TRIO")

	# Run 2 (Trio): missing Cock on Phase 3 defeat
	var run2_boss: FinalBossController = FinalBossController.new()
	var run2_eject: Dictionary = run2_boss.check_phase_gate(3, [&"FELIX", &"HOUND", &"MULE"], 2)
	assert(run2_eject["rejected"] == true, "Run 2 missing Cock must trigger scripted rejection")
	assert(run2_eject["target_story_phase"] == StoryProgressionData.StoryPhase.CYCLE_3_QUARTET, "Run 2 rejection must target CYCLE_3_QUARTET")

	# 16.6 Phase 4 Finisher: Synchronized 4-note rhythmic QTE executing the full band chord to destroy the boss
	var run3_boss: FinalBossController = FinalBossController.new()
	run3_boss.current_phase = FinalBossController.Phase.PHASE_4_PURPLE
	var purple_seg: BossColoredSegment = run3_boss.get_current_segment()
	purple_seg.shield = 0
	purple_seg.armor = 0
	var pre_finisher_hit: Dictionary = run3_boss.apply_attack(258, &"FELIX", 3, true, [&"FELIX", &"HOUND", &"MULE", &"COCK"])
	assert(run3_boss.is_finisher_ready, "Boss in Phase 4 at <= 1% HP must transition to is_finisher_ready=true")
	assert(pre_finisher_hit["finisher_triggered"] == true, "Finisher trigger flag must be set")

	# 4-beat sequence: Felix -> Hound -> Mule -> Cock
	var b1: Dictionary = run3_boss.execute_finisher_beat(1, true)
	assert(b1["success"] and b1["hero"] == &"FELIX" and not b1["all_completed"], "Beat 1 must be Felix (Guitar)")

	var b2: Dictionary = run3_boss.execute_finisher_beat(2, true)
	assert(b2["success"] and b2["hero"] == &"HOUND" and not b2["all_completed"], "Beat 2 must be Hound (Drums)")

	var b3: Dictionary = run3_boss.execute_finisher_beat(3, true)
	assert(b3["success"] and b3["hero"] == &"MULE" and not b3["all_completed"], "Beat 3 must be Mule (Bass)")

	var b4: Dictionary = run3_boss.execute_finisher_beat(4, true)
	assert(b4["success"] and b4["hero"] == &"COCK" and b4["all_completed"], "Beat 4 must be Cock (Synth) and complete finisher")
	assert(run3_boss.finisher_succeeded and run3_boss.is_defeated, "Full 4-note finisher must defeat the final boss")

	var vfx_info: Dictionary = run3_boss.trigger_destruction_vfx()
	assert(vfx_info.has("screenshake_amplitude") and float(vfx_info["screenshake_amplitude"]) >= 15.0, "Finisher must trigger screenshake")
	assert(vfx_info.has("spark_colors") and (vfx_info["spark_colors"] as Array).size() == 4, "Finisher VFX must produce 4 spectral colors")
	assert(vfx_info["sfx_main"] == "part_break" and vfx_info["sfx_secondary"] == "pyramid_undock", "Finisher must trigger destruction SFX")

	# 16.7 Integration in EnemyInstance with boss_censor resource
	var censor_data: EnemyData = DataCatalog.get_enemy("boss_censor")
	assert(censor_data != null, "boss_censor resource must be registered in DataCatalog")
	assert(censor_data.is_boss and censor_data.sector_level == 4, "boss_censor must be sector 4 boss")

	var censor_enemy: EnemyInstance = EnemyInstance.new(censor_data)
	assert(censor_enemy.is_final_boss(), "EnemyInstance must identify boss_censor as final boss")
	assert(censor_enemy.final_boss_controller != null, "boss_censor must automatically initialize FinalBossController")

	# Non-matching attack on censor enemy deals 0 damage with floating text
	var en_immune_hit: Dictionary = censor_enemy.take_damage(70, PartData.PartSlot.BODY, false, &"HOUND", 0, [&"FELIX", &"HOUND"])
	assert(en_immune_hit["damage"] == 0 and en_immune_hit["immune"], "Non-matching attack on censor enemy must deal 0 damage")
	assert(en_immune_hit["floating_text"] == "0! МУЗЫКА СЛИШКОМ СЛАБАЯ!", "Must display '0! МУЗЫКА СЛИШКОМ СЛАБАЯ!'")
	assert(en_immune_hit["sfx"] == "dissonance", "Must trigger dissonance sfx")

	# Matching attack on censor enemy deals damage
	var en_hit_felix: Dictionary = censor_enemy.take_damage(40, PartData.PartSlot.BODY, false, &"FELIX", 0, [&"FELIX", &"HOUND"])
	assert(en_hit_felix["damage"] > 0 and not en_hit_felix["immune"], "Matching attack on censor enemy must deal damage")

	print("[16] Issue #30: 4-Phase Final Boss with Color Vulnerability Matrix & Ensemble Finisher verified OK")

	print("\n--- [17] VERIFYING ISSUE #31: BIOME BOSS DEFEAT & COMPANION RESCUE PIPELINE (MULE & COCK) ---")

	# 17.1 Verify Dialogic timeline files exist on disk
	var mule_tl_path: String = "res://data/dialogues/dialogic_rescue_mule.dtl"
	var cock_tl_path: String = "res://data/dialogues/dialogic_rescue_cock.dtl"
	assert(FileAccess.file_exists(mule_tl_path), "dialogic_rescue_mule.dtl must exist")
	assert(FileAccess.file_exists(cock_tl_path), "dialogic_rescue_cock.dtl must exist")

	# Verify EventScene parses dialogic_rescue_mule and dialogic_rescue_cock
	var ev_scene_res: PackedScene = load("res://src/event/event_scene.tscn") as PackedScene
	var ev_mule: EventScene = ev_scene_res.instantiate() as EventScene
	add_child(ev_mule)
	ev_mule.setup_event({"timeline": "dialogic_rescue_mule"})
	await get_tree().process_frame
	assert(ev_mule._lines.size() >= 3, "dialogic_rescue_mule must parse dialogue lines")
	ev_mule.queue_free()
	await get_tree().process_frame

	var ev_cock: EventScene = ev_scene_res.instantiate() as EventScene
	add_child(ev_cock)
	ev_cock.setup_event({"timeline": "dialogic_rescue_cock"})
	await get_tree().process_frame
	assert(ev_cock._lines.size() >= 3, "dialogic_rescue_cock must parse dialogue lines")
	ev_cock.queue_free()
	await get_tree().process_frame

	# 17.2 Initialize party with 2 members (Felix & Hound)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_1_DUO)
	SaveManager.start_new_run(999111)
	assert(SaveManager.party.size() == 2, "Starting party must have size 2 before Yellow boss")
	assert(SaveManager.has_party_member("FELIX") and SaveManager.has_party_member("HOUND"), "Party must have Felix and Hound")
	assert(not SaveManager.has_party_member("MULE"), "MULE must not be in party before Yellow boss rescue")
	assert(not SaveManager.has_party_member("COCK"), "COCK must not be in party before Purple boss rescue")

	# Damage a part to test 30% squad repair
	var felix_inst: CatMechInstance = SaveManager.party[0]
	var initial_body_hp: int = felix_inst.body_part.current_hp
	felix_inst.body_part.current_hp = 20
	var felix_damaged_body_hp: int = felix_inst.body_part.current_hp

	# 17.3 Yellow Biome Boss Defeat -> Rescues M.U.L.E.
	var yellow_res: Dictionary = SaveManager.handle_biome_boss_defeat("YELLOW", "boss_press")
	assert(yellow_res["rescued"] == true, "Yellow boss defeat must rescue companion")
	assert(yellow_res["companion_id"] == "MULE", "Yellow boss defeat must rescue MULE")
	assert(yellow_res["timeline_id"] == "dialogic_rescue_mule", "Timeline must be dialogic_rescue_mule")
	assert(yellow_res["timeline"] == mule_tl_path, "Timeline path mismatch")

	# Acceptance criteria check:
	# - Unlocks MULE in SaveManager
	assert(SaveManager.is_party_member_unlocked(&"MULE"), "MULE must be unlocked in SaveManager")
	# - Rescued character is immediately instantiated via DataCatalog.create_cat_instance() and appended to active party
	assert(SaveManager.has_party_member("MULE"), "MULE must be in active party")
	# - Unit test verifies party size increments to 3 after Yellow boss
	assert(SaveManager.party.size() == 3, "Party size must increment to 3 after Yellow boss defeat")
	# - Repair 30% HP across the squad
	var expected_heal: int = int(float(felix_inst.body_part.get_max_hp()) * 0.3)
	assert(felix_inst.body_part.current_hp >= felix_damaged_body_hp + expected_heal - 1, "Squad must receive 30% HP repair upon Yellow boss defeat")
	# - Story phase advanced in SaveManager
	assert(int(SaveManager.get_story_phase()) >= int(StoryProgressionData.StoryPhase.CYCLE_2_TRIO), "Story phase must advance in SaveManager")
	# - Fusion tier ROBO_CATDOG_DONKEY unlocked
	assert(SaveManager.is_fusion_tier_unlocked(2), "ROBO_CATDOG_DONKEY (Tier 2) must be unlocked")

	# 17.4 Next run retains MULE and ROBO_CATDOG_DONKEY
	SaveManager.start_new_run(999222)
	assert(SaveManager.party.size() >= 3 and SaveManager.has_party_member("MULE"), "Next run must retain rescued MULE")
	assert(SaveManager.is_fusion_tier_unlocked(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY), "Next run must retain ROBO_CATDOG_DONKEY unlock")

	# Prepare for Purple Biome Boss defeat: party has 3 members (Felix, Hound, Mule)
	if SaveManager.has_party_member("COCK"):
		var filtered_cats: Array[CatMechInstance] = []
		for c: CatMechInstance in SaveManager.party:
			if String(c.cat_id) != "COCK":
				filtered_cats.append(c)
		SaveManager.party = filtered_cats
	assert(SaveManager.party.size() == 3, "Party size must be 3 before Purple boss")
	assert(not SaveManager.has_party_member("COCK"), "COCK must not be in party before Purple boss rescue")

	# Damage party to test squad repair on Purple boss defeat
	SaveManager.party[1].arms_part.current_hp = 15
	var hound_arms_damaged: int = SaveManager.party[1].arms_part.current_hp
	var hound_arms_heal: int = int(float(SaveManager.party[1].arms_part.get_max_hp()) * 0.3)

	# 17.5 Purple Biome Boss Defeat -> Rescues C.O.C.K.
	var purple_res: Dictionary = SaveManager.handle_biome_boss_defeat("PURPLE", "boss_atamansha")
	assert(purple_res["rescued"] == true, "Purple boss defeat must rescue companion")
	assert(purple_res["companion_id"] == "COCK", "Purple boss defeat must rescue COCK")
	assert(purple_res["timeline_id"] == "dialogic_rescue_cock", "Timeline must be dialogic_rescue_cock")
	assert(purple_res["timeline"] == cock_tl_path, "Timeline path mismatch")

	# Acceptance criteria check:
	# - Unlocks COCK in SaveManager
	assert(SaveManager.is_party_member_unlocked(&"COCK"), "COCK must be unlocked in SaveManager")
	# - Rescued character is immediately instantiated via DataCatalog.create_cat_instance() and appended to active party
	assert(SaveManager.has_party_member("COCK"), "COCK must be in active party")
	# - Unit test verifies party size increments to 4 after Purple boss
	assert(SaveManager.party.size() == 4, "Party size must increment to 4 after Purple boss defeat")
	# - Repair 30% HP across the squad
	assert(SaveManager.party[1].arms_part.current_hp >= hound_arms_damaged + hound_arms_heal - 1, "Squad must receive 30% HP repair upon Purple boss defeat")
	# - Advance story phase in SaveManager
	assert(int(SaveManager.get_story_phase()) >= int(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET), "Story phase must advance in SaveManager")
	# - Fusion tier ROBO_MEGA_PYRAMID unlocked
	assert(SaveManager.is_fusion_tier_unlocked(3), "ROBO_MEGA_PYRAMID (Tier 3) must be unlocked")

	# 17.6 Next run retains COCK and ROBO_MEGA_PYRAMID
	SaveManager.start_new_run(999333)
	assert(SaveManager.party.size() == 4 and SaveManager.has_party_member("COCK"), "Next run must retain full quartet including COCK")
	assert(SaveManager.is_fusion_tier_unlocked(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID), "Next run must retain ROBO_MEGA_PYRAMID unlock")

	# 17.7 Verify CombatArena UI integration upon boss victory (first-time M.U.L.E. rescue in CYCLE_1_DUO)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_1_DUO)
	SaveManager.start_new_run(999444)
	var arena_packed: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var arena_inst: CombatArena = arena_packed.instantiate() as CombatArena
	arena_inst.setup_battle({"node_type": "BOSS", "biome_theme": "YELLOW", "boss_id": "boss_press"})
	add_child(arena_inst)
	await get_tree().process_frame
	arena_inst._handle_victory()
	assert(arena_inst._end_title.text.find("M.U.L.E.") != -1, "Victory title must mention M.U.L.E. rescue")
	assert(arena_inst._end_btn.text.find("M.U.L.E.") != -1, "Victory button text must mention M.U.L.E. rescue")
	arena_inst.queue_free()
	await get_tree().process_frame
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET)

	print("[17] Issue #31: Biome boss defeat triggers and companion rescue pipeline (MULE & COCK) verified OK")

	# -----------------------------------------------------------------------------------------------------------------
	# [18] VERIFY ISSUE #29: TIERED ROBO-FUSIONS WITH SELECTABLE COST TIERS IN ALL ENCOUNTERS (ADR-002)
	# -----------------------------------------------------------------------------------------------------------------
	print("\n--- [18] VERIFYING ISSUE #29: TIERED ROBO-FUSIONS WITH SELECTABLE COST TIERS IN ALL ENCOUNTERS ---")

	# 18.1 CombatFusionController structure and FusionTier enum
	var fusion_ctrl: CombatFusionController = CombatFusionController.new()
	assert(CombatFusionController.FusionTier.NONE == 0, "FusionTier.NONE must be 0")
	assert(CombatFusionController.FusionTier.ROBO_CATDOG == 1, "FusionTier.ROBO_CATDOG must be 1")
	assert(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY == 2, "FusionTier.ROBO_CATDOG_DONKEY must be 2")
	assert(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID == 3, "FusionTier.ROBO_MEGA_PYRAMID must be 3")

	# Sync costs: 50% / 75% / 100%
	assert(fusion_ctrl.get_tier_sync_cost(CombatFusionController.FusionTier.ROBO_CATDOG) == 50, "Tier 1 cost must be 50% Sync")
	assert(fusion_ctrl.get_tier_sync_cost(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY) == 75, "Tier 2 cost must be 75% Sync")
	assert(fusion_ctrl.get_tier_sync_cost(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID) == 100, "Tier 3 cost must be 100% Sync")

	# Durations: 2 turns for T1/T2, 3 turns for T3
	assert(fusion_ctrl.get_tier_duration(CombatFusionController.FusionTier.ROBO_CATDOG) == 2, "Tier 1 must last 2 turns")
	assert(fusion_ctrl.get_tier_duration(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY) == 2, "Tier 2 must last 2 turns")
	assert(fusion_ctrl.get_tier_duration(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID) == 3, "Tier 3 must last 3 turns")

	# Constituent members
	var t1_members: Array[StringName] = CombatFusionController.get_constituent_members(CombatFusionController.FusionTier.ROBO_CATDOG)
	var t2_members: Array[StringName] = CombatFusionController.get_constituent_members(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY)
	var t3_members: Array[StringName] = CombatFusionController.get_constituent_members(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID)
	assert(t1_members == [&"FELIX", &"HOUND"], "Tier 1 must consist of Felix + Hound")
	assert(t2_members == [&"FELIX", &"HOUND", &"MULE"], "Tier 2 must consist of Felix + Hound + Mule")
	assert(t3_members == [&"FELIX", &"HOUND", &"MULE", &"COCK"], "Tier 3 must consist of Full Quartet")

	# 18.2 Available tiers are filtered by currently alive and unlocked party members
	SaveManager.start_new_run(777111)
	SaveManager.story_progression.unlocked_fusion_tiers = [0, 1, 2, 3]

	# All 4 alive -> all 3 tiers available
	var all_4_alive: Array[StringName] = [&"FELIX", &"HOUND", &"MULE", &"COCK"]
	var avail_all: Array[CombatFusionController.FusionTier] = fusion_ctrl.get_available_tiers(all_4_alive)
	assert(avail_all.size() == 3, "All 3 tiers must be available when all 4 cats are alive")
	assert(avail_all.has(CombatFusionController.FusionTier.ROBO_CATDOG), "T1 must be available")
	assert(avail_all.has(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY), "T2 must be available")
	assert(avail_all.has(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID), "T3 must be available")

	# Mule dead -> only T1 available (T2 and T3 require Mule)
	var mule_dead: Array[StringName] = [&"FELIX", &"HOUND", &"COCK"]
	var avail_no_mule: Array[CombatFusionController.FusionTier] = fusion_ctrl.get_available_tiers(mule_dead)
	assert(avail_no_mule.size() == 1 and avail_no_mule[0] == CombatFusionController.FusionTier.ROBO_CATDOG, "Only T1 must be available if Mule is dead")

	# Hound dead -> no tiers available (all fusions require Hound)
	var hound_dead: Array[StringName] = [&"FELIX", &"MULE", &"COCK"]
	assert(fusion_ctrl.get_available_tiers(hound_dead).is_empty(), "No tiers must be available if Hound is dead")

	# Lock T2 and T3 in progression -> only T1 available even if all 4 are alive
	SaveManager.story_progression.unlocked_fusion_tiers = [0, 1]
	var avail_prog_t1: Array[CombatFusionController.FusionTier] = fusion_ctrl.get_available_tiers(all_4_alive)
	assert(avail_prog_t1.size() == 1 and avail_prog_t1[0] == CombatFusionController.FusionTier.ROBO_CATDOG, "Only unlocked tiers in progression must be available")
	SaveManager.story_progression.unlocked_fusion_tiers = [0, 1, 2, 3]

	# 18.3 Dynamic combat UI buttons with tooltips and activation thresholds (50% / 75% / 100%)
	var ui_arena: CombatArena = arena_packed.instantiate() as CombatArena
	ui_arena.setup_battle({"node_type": "COMBAT"})
	add_child(ui_arena)
	await get_tree().process_frame

	# At 40% Sync: all buttons exist but disabled (locked)
	SaveManager.sync_gauge = 40
	ui_arena._begin_player_turn(0)
	var btn_t1: Button = ui_arena._action_box.get_node_or_null("FusionButton_Tier1") as Button
	var btn_t2: Button = ui_arena._action_box.get_node_or_null("FusionButton_Tier2") as Button
	var btn_t3: Button = ui_arena._action_box.get_node_or_null("FusionButton_Tier3") as Button
	assert(btn_t1 != null and btn_t2 != null and btn_t3 != null, "All 3 fusion buttons must exist in action box")
	assert(btn_t1.disabled and btn_t2.disabled and btn_t3.disabled, "All fusion buttons must be disabled below 50% Sync")
	assert(btn_t1.tooltip_text.contains("50%"), "T1 button tooltip must specify 50% threshold")
	assert(btn_t2.tooltip_text.contains("75%"), "T2 button tooltip must specify 75% threshold")
	assert(btn_t3.tooltip_text.contains("100%"), "T3 button tooltip must specify 100% threshold")

	# At 50% Sync: T1 enabled, T2 and T3 disabled
	SaveManager.sync_gauge = 50
	ui_arena._begin_player_turn(0)
	await get_tree().process_frame
	btn_t1 = ui_arena._action_box.get_node_or_null("FusionButton_Tier1") as Button
	btn_t2 = ui_arena._action_box.get_node_or_null("FusionButton_Tier2") as Button
	btn_t3 = ui_arena._action_box.get_node_or_null("FusionButton_Tier3") as Button
	assert(not btn_t1.disabled, "T1 button must be enabled at 50% Sync")
	assert(btn_t2.disabled and btn_t3.disabled, "T2 and T3 buttons must remain disabled at 50% Sync")

	# At 75% Sync: T1 and T2 enabled, T3 disabled
	SaveManager.sync_gauge = 75
	ui_arena._begin_player_turn(0)
	await get_tree().process_frame
	btn_t1 = ui_arena._action_box.get_node_or_null("FusionButton_Tier1") as Button
	btn_t2 = ui_arena._action_box.get_node_or_null("FusionButton_Tier2") as Button
	btn_t3 = ui_arena._action_box.get_node_or_null("FusionButton_Tier3") as Button
	assert(not btn_t1.disabled and not btn_t2.disabled, "T1 and T2 buttons must be enabled at 75% Sync")
	assert(btn_t3.disabled, "T3 button must remain disabled at 75% Sync")

	# At 100% Sync: all 3 buttons enabled
	SaveManager.sync_gauge = 100
	ui_arena._begin_player_turn(0)
	await get_tree().process_frame
	btn_t1 = ui_arena._action_box.get_node_or_null("FusionButton_Tier1") as Button
	btn_t2 = ui_arena._action_box.get_node_or_null("FusionButton_Tier2") as Button
	btn_t3 = ui_arena._action_box.get_node_or_null("FusionButton_Tier3") as Button
	assert(not btn_t1.disabled and not btn_t2.disabled and not btn_t3.disabled, "All 3 fusion buttons must be enabled at 100% Sync")
	ui_arena.queue_free()
	await get_tree().process_frame

	# 18.4 Fusions can be activated in regular, elite, and boss combats
	for node_t: String in ["COMBAT", "ELITE", "BOSS"]:
		var test_arena: CombatArena = arena_packed.instantiate() as CombatArena
		test_arena.setup_battle({"node_type": node_t})
		add_child(test_arena)
		await get_tree().process_frame
		SaveManager.sync_gauge = 50
		test_arena._begin_player_turn(0)
		var fbtn: Button = test_arena._action_box.get_node_or_null("FusionButton_Tier1") as Button
		assert(fbtn != null and not fbtn.disabled, "Fusion must be activatable in " + node_t + " encounters")
		test_arena.queue_free()
		await get_tree().process_frame

	# 18.5 Stats and HP pool correctly computed as the sum of participating mechs; debuffs cleansed on merge
	var merge_arena: CombatArena = arena_packed.instantiate() as CombatArena
	merge_arena.setup_battle({"node_type": "COMBAT"})
	add_child(merge_arena)
	await get_tree().process_frame

	# Set debuffs on party
	SaveManager.party[0].bleed_stacks = 2 # Felix
	SaveManager.party[1].stunned = true   # Hound
	SaveManager.party[2].bleed_stacks = 3 # Mule (non-participant in T1)
	SaveManager.party[3].stunned = true   # Cock (non-participant in T1)

	var felix_hp: int = SaveManager.party[0].get_total_current_hp()
	var hound_hp: int = SaveManager.party[1].get_total_current_hp()
	var mule_hp: int = SaveManager.party[2].get_total_current_hp()
	var cock_hp: int = SaveManager.party[3].get_total_current_hp()
	var expected_t1_hp: int = felix_hp + hound_hp

	SaveManager.sync_gauge = 100
	merge_arena._activate_fusion_tier(CombatFusionController.FusionTier.ROBO_CATDOG)

	# Verify Sync deducted by exactly 50 (leaves 50)
	assert(SaveManager.sync_gauge == 50, "Activating Tier 1 (50% Sync) from 100% must leave 50% Sync")
	assert(merge_arena._pyramid_active, "Fusion must be active")
	assert(merge_arena._fusion_controller.current_tier == CombatFusionController.FusionTier.ROBO_CATDOG, "Active tier must be ROBO_CATDOG")
	assert(merge_arena._pyramid_turns_left == 2, "T1 duration must be 2 turns")
	assert(merge_arena._pyramid_current_hp == expected_t1_hp, "T1 HP pool must strictly equal sum of Felix + Hound HP")

	# Verify debuffs cleansed on participating mechs, preserved on non-participating
	assert(SaveManager.party[0].bleed_stacks == 0, "Felix bleed debuff must be cleansed on merge")
	assert(not SaveManager.party[1].stunned, "Hound stun debuff must be cleansed on merge")
	assert(SaveManager.party[2].bleed_stacks == 3, "Non-participating Mule debuff must NOT be cleansed")
	assert(SaveManager.party[3].stunned == true, "Non-participating Cock debuff must NOT be cleansed")

	# 18.6 Upon fusion expiration (2 turns for T1/T2, 3 turns for T3), total damage received is distributed proportionally across participating body parts
	merge_arena.apply_pyramid_damage(30, true)
	assert(merge_arena._pyramid_damage_taken == 30, "Fusion must track 30 damage taken")
	assert(merge_arena._pyramid_current_hp == expected_t1_hp - 30, "Fusion HP must deduct 30 damage")

	# Advance round 1 -> 1 turn left
	merge_arena._start_new_round()
	assert(merge_arena._pyramid_active and merge_arena._pyramid_turns_left == 1, "Fusion must remain active after 1 round with 1 turn left")

	# Advance round 2 -> expiration
	merge_arena._start_new_round()
	assert(not merge_arena._pyramid_active, "Fusion must expire after 2 turns")
	assert(not merge_arena._fusion_controller.is_active(), "Fusion controller must be inactive after expiration")

	# Damage distributed only across Felix and Hound; Mule and Cock took 0 damage
	assert(SaveManager.party[2].get_total_current_hp() == mule_hp, "Non-participating Mule must take 0 damage from fusion")
	assert(SaveManager.party[3].get_total_current_hp() == cock_hp, "Non-participating Cock must take 0 damage from fusion")
	var t1_participants_hp: int = SaveManager.party[0].get_total_current_hp() + SaveManager.party[1].get_total_current_hp()
	assert(t1_participants_hp == expected_t1_hp - 30, "Participating mechs (Felix + Hound) must absorb exactly 30 total distributed damage")
	merge_arena.queue_free()
	await get_tree().process_frame

	# 18.7 Tier 2 (ROBO_CATDOG_DONKEY): Heavy armor (+60%), 2 turns duration, 3 mechs damage distribution
	var t2_arena: CombatArena = arena_packed.instantiate() as CombatArena
	t2_arena.setup_battle({"node_type": "COMBAT"})
	add_child(t2_arena)
	await get_tree().process_frame
	SaveManager.sync_gauge = 100
	t2_arena._activate_fusion_tier(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY)
	assert(SaveManager.sync_gauge == 25, "Activating Tier 2 (75% Sync) from 100% must leave 25% Sync")
	assert(t2_arena._pyramid_turns_left == 2, "Tier 2 duration must be 2 turns")

	# Test heavy armor (+60% damage reduction = takes 40% damage)
	var t2_hit_res: Dictionary = t2_arena.apply_pyramid_damage(50, false)
	assert(int(t2_hit_res["damage"]) == 20, "Tier 2 heavy armor (+60%) must reduce 50 raw damage to 20")

	# Expire after 2 turns
	t2_arena._start_new_round()
	t2_arena._start_new_round()
	assert(not t2_arena._pyramid_active, "Tier 2 must expire after 2 turns")
	t2_arena.queue_free()
	await get_tree().process_frame

	# 18.8 Tier 3 (ROBO_MEGA_PYRAMID): 3 turns duration, status immunity, full quartet
	var t3_arena: CombatArena = arena_packed.instantiate() as CombatArena
	t3_arena.setup_battle({"node_type": "BOSS"})
	add_child(t3_arena)
	await get_tree().process_frame
	SaveManager.sync_gauge = 100
	t3_arena._activate_fusion_tier(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID)
	assert(SaveManager.sync_gauge == 0, "Activating Tier 3 (100% Sync) must leave 0% Sync")
	assert(t3_arena._pyramid_turns_left == 3, "Tier 3 duration must be 3 turns")

	# Advance 2 rounds -> still active (3 turns duration)
	t3_arena._start_new_round()
	assert(t3_arena._pyramid_active and t3_arena._pyramid_turns_left == 2, "Tier 3 must have 2 turns remaining after round 1")
	t3_arena._start_new_round()
	assert(t3_arena._pyramid_active and t3_arena._pyramid_turns_left == 1, "Tier 3 must have 1 turn remaining after round 2")
	t3_arena._start_new_round()
	assert(not t3_arena._pyramid_active, "Tier 3 must expire after 3 turns")
	t3_arena.queue_free()
	await get_tree().process_frame

	# 18.9 Audio theme switches dynamically via AudioManager.play_pyramid_theme(tier)
	AudioManager.play_pyramid_theme(CombatFusionController.FusionTier.ROBO_CATDOG)
	assert(AudioManager.current_theme_id == &"PYRAMID_2" and AudioManager.active_instruments.size() == 3, "Tier 1 theme must be PYRAMID_2 with 3 instruments")

	AudioManager.play_pyramid_theme(CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY)
	assert(AudioManager.current_theme_id == &"PYRAMID_3" and AudioManager.active_instruments.size() == 4, "Tier 2 theme must be PYRAMID_3 with 4 instruments")

	AudioManager.play_pyramid_theme(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID)
	assert(AudioManager.current_theme_id == &"PYRAMID_4" and AudioManager.active_instruments.size() == 5, "Tier 3 theme must be PYRAMID_4 with 5 instruments")

	print("[18] Issue #29: Tiered robo-fusions with selectable cost tiers in all encounters verified OK")
	# --- [19] VERIFYING ISSUE #32: DIALOGIC 2 TIMELINES WITH 4TH-WALL BREAK CHOICE, PISIKOT GAG & MID-BATTLE COMBAT PAUSE ---
	print("\n--- [19] VERIFYING ISSUE #32: DIALOGIC 2 TIMELINES WITH 4TH-WALL BREAK CHOICE, PISIKOT GAG & MID-BATTLE COMBAT PAUSE ---")

	# 19.1 Verify timeline files exist on disk
	var first_fusion_tl_path: String = "res://data/dialogues/timeline_first_fusion.dtl"
	var rescue_mule_tl_path: String = "res://data/dialogues/timeline_rescue_mule.dtl"
	var rescue_cock_tl_path: String = "res://data/dialogues/timeline_rescue_cock.dtl"
	assert(FileAccess.file_exists(first_fusion_tl_path), "timeline_first_fusion.dtl must exist")
	assert(FileAccess.file_exists(rescue_mule_tl_path), "timeline_rescue_mule.dtl must exist")
	assert(FileAccess.file_exists(rescue_cock_tl_path), "timeline_rescue_cock.dtl must exist")

	# Verify contents of timeline_first_fusion.dtl
	var f_fusion_file: FileAccess = FileAccess.open(first_fusion_tl_path, FileAccess.READ)
	var f_fusion_txt: String = f_fusion_file.get_as_text()
	f_fusion_file.close()
	assert(f_fusion_txt.find("Robo-CatDog") != -1 or f_fusion_txt.find("Робокотопёс") != -1, "Must mention Robo-CatDog")
	assert(f_fusion_txt.find("писикот") != -1, "Must contain pisikot gag")
	assert(f_fusion_txt.find("Уральских пельменей") != -1, "Must reference Ural Pelmeni KVN sketch")
	assert(f_fusion_txt.find("эщкере") != -1 or f_fusion_txt.find("eshkere") != -1, "Must reference eshkere")
	assert(f_fusion_txt.find("40-") != -1 or f_fusion_txt.find("40-летние") != -1 or f_fusion_txt.find("boomers") != -1, "Must contain 4th wall break about 40yo boomers")
	assert(f_fusion_txt.find("player") != -1 or f_fusion_txt.find("игрок") != -1, "Hound must address player")
	assert(f_fusion_txt.find("Yes, that's true") != -1 or f_fusion_txt.find("Да, это правда") != -1, "Must have Yes choice")
	assert(f_fusion_txt.find("No, I'm younger") != -1 or f_fusion_txt.find("Нет, я моложе") != -1, "Must have No choice")
	assert(f_fusion_txt.find("пали контору") != -1 or f_fusion_txt.find("blow their cover") != -1, "Felix must tell Hound not to blow cover")
	assert(f_fusion_txt.find("замоггаю") != -1 or f_fusion_txt.find("mog") != -1, "Felix must threaten to mog Hound")

	# Verify contents of timeline_rescue_mule.dtl
	var f_mule_file: FileAccess = FileAccess.open(rescue_mule_tl_path, FileAccess.READ)
	var f_mule_txt: String = f_mule_file.get_as_text()
	f_mule_file.close()
	assert(f_mule_txt.find("писикотоосла") != -1 or f_mule_txt.find("pisikotodonkey") != -1, "Must mention pisikotodonkey")
	assert(f_mule_txt.find("закатывает глаза") != -1 or f_mule_txt.find("rolls eyes") != -1, "Felix must roll eyes")
	assert(f_mule_txt.find("part_break") != -1, "Must have part_break audio SFX")
	assert(f_mule_txt.find("heal") != -1, "Must have heal audio SFX")
	assert(f_mule_txt.find("(normal)") != -1 and f_mule_txt.find("(battle)") != -1, "Must have portrait expressions")

	# Verify contents of timeline_rescue_cock.dtl
	var f_cock_file: FileAccess = FileAccess.open(rescue_cock_tl_path, FileAccess.READ)
	var f_cock_txt: String = f_cock_file.get_as_text()
	f_cock_file.close()
	assert(f_cock_txt.find("писикота") != -1, "Must mention pisikot")
	assert(f_cock_txt.find("C.O.C.K.") != -1, "Must mention C.O.C.K. callsign")
	assert(f_cock_txt.find("part_break") != -1, "Must have part_break audio SFX")
	assert(f_cock_txt.find("qte_perfect") != -1, "Must have qte_perfect audio SFX")

	# 19.2 Verify EventScene parsing and choice branching for timeline_first_fusion
	var ev_fusion: EventScene = ev_scene_res.instantiate() as EventScene
	ev_fusion.setup_event({"timeline": first_fusion_tl_path})
	add_child(ev_fusion)
	await get_tree().process_frame
	assert(ev_fusion._lines.size() >= 3, "timeline_first_fusion must parse introductory lines")
	assert(ev_fusion._choices.size() == 2, "timeline_first_fusion must parse 2 branching choice nodes")

	# Test choice 0 in EventScene: Yes -> player_is_boomer = true
	SaveManager.story_progression.player_is_boomer = false
	SaveManager.story_progression.seen_boomer_dialog = false
	ev_fusion._on_choice_selected(ev_fusion._choices[0])
	assert(SaveManager.story_progression.player_is_boomer == true, "Selecting Yes must set player_is_boomer to true")
	assert(SaveManager.story_progression.seen_boomer_dialog == true, "Selecting choice must set seen_boomer_dialog to true")
	assert(ev_fusion._lines.size() >= 1, "Branch lines must be loaded into _lines")
	assert(String(ev_fusion._lines[0]["text"]).find("пали контору") != -1, "Felix blow cover response must be displayed")
	ev_fusion.queue_free()
	await get_tree().process_frame

	# Test choice 1 in EventScene: No -> player_is_boomer = false
	var ev_fusion2: EventScene = ev_scene_res.instantiate() as EventScene
	ev_fusion2.setup_event({"timeline": first_fusion_tl_path})
	add_child(ev_fusion2)
	await get_tree().process_frame
	ev_fusion2._on_choice_selected(ev_fusion2._choices[1])
	assert(SaveManager.story_progression.player_is_boomer == false, "Selecting No must set player_is_boomer to false")
	assert(String(ev_fusion2._lines[0]["text"]).find("замоггаю") != -1, "Felix mogging response must be displayed")
	ev_fusion2.queue_free()
	await get_tree().process_frame

	# 19.3 Verify SaveManager persistence round-trip for player_is_boomer
	SaveManager.set_player_is_boomer(true)
	assert(SaveManager.is_player_boomer() == true, "SaveManager.is_player_boomer() helper must return true")
	SaveManager.save_meta()
	SaveManager.set_player_is_boomer(false)
	assert(SaveManager.is_player_boomer() == false, "Must be false after set")
	SaveManager.load_meta()
	assert(SaveManager.is_player_boomer() == true, "load_meta() must restore player_is_boomer")

	# 19.4 Verify Mid-Battle Dialogue Trigger, Seamless Combat Pause and Resume
	var combat_arena_packed: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var combat_arena: CombatArena = combat_arena_packed.instantiate() as CombatArena
	combat_arena.setup_battle({"node_type": "COMBAT"})
	add_child(combat_arena)
	await get_tree().process_frame

	# Ensure combat starts unpaused
	assert(get_tree().paused == false, "Combat tree must be unpaused initially")
	assert(not combat_arena.is_mid_battle_dialogue_active(), "Mid-battle dialogue must be inactive initially")

	# Trigger mid-battle dialogue
	var dlg_overlay: MidBattleDialogueOverlay = combat_arena.trigger_mid_battle_dialogue("res://data/dialogues/timeline_first_fusion.dtl")
	assert(dlg_overlay != null, "Dialogue overlay must be created")
	assert(combat_arena.is_mid_battle_dialogue_active() == true, "is_mid_battle_dialogue_active must be true")

	# Acceptance Criteria: Combat seamlessly pauses during mid-battle dialogue trigger
	assert(get_tree().paused == true, "Combat must seamlessly pause when mid-battle dialogue is triggered")

	# Verify overlay parsed timeline and SFX
	assert(dlg_overlay._lines.size() >= 4, "Overlay must parse dialogue lines")
	assert(dlg_overlay._choices.size() == 2, "Overlay must parse 2 choices")
	assert(AudioManager.last_sfx_played == "pyramid_siren", "First fusion timeline must play pyramid_siren SFX")

	# Advance lines to reach choices
	while not dlg_overlay.is_showing_choices() and dlg_overlay._line_cursor < dlg_overlay._lines.size() - 1:
		dlg_overlay._line_cursor += 1
		dlg_overlay._render_dialogue_state()

	assert(dlg_overlay.is_showing_choices(), "Overlay must present player choices")
	var choices: Array[Dictionary] = dlg_overlay.get_choices()
	assert(choices.size() == 2, "Must have exactly 2 choices")

	# Select choice 0: Yes -> sets player_is_boomer = true
	dlg_overlay.select_choice(0)
	assert(SaveManager.story_progression.player_is_boomer == true, "Overlay select_choice(0) must set player_is_boomer = true")
	assert(String(dlg_overlay.get_current_line()["text"]).find("пали контору") != -1, "Felix response displayed in overlay")

	# Advance past Felix response to close dialogue
	dlg_overlay.close_dialogue()
	await get_tree().process_frame

	# Acceptance Criteria: Combat seamlessly resumes upon dialogue completion
	assert(not combat_arena.is_mid_battle_dialogue_active(), "Dialogue overlay must be cleared")
	assert(get_tree().paused == false, "Combat must seamlessly resume (unpause) upon dialogue completion")

	# 19.5 Verify automatic trigger on first fusion in CombatArena
	SaveManager.story_progression.seen_boomer_dialog = false
	SaveManager.sync_gauge = 100
	combat_arena._force_headless_mid_battle_dialogue = true
	combat_arena._activate_fusion_tier(CombatFusionController.FusionTier.ROBO_CATDOG)

	assert(combat_arena.is_mid_battle_dialogue_active() == true, "First fusion must automatically trigger mid-battle dialogue")
	assert(get_tree().paused == true, "Combat must pause on first fusion dialogue trigger")

	# Select choice 1: No -> sets player_is_boomer = false
	var auto_dlg: MidBattleDialogueOverlay = combat_arena.get_mid_battle_dialogue()
	assert(auto_dlg != null, "Overlay ref must be valid")
	auto_dlg.select_choice(1)
	assert(SaveManager.story_progression.player_is_boomer == false, "Selecting choice 1 must set player_is_boomer = false")
	assert(String(auto_dlg.get_current_line()["text"]).find("замоггаю") != -1, "Felix mogging response displayed in auto overlay")

	auto_dlg.close_dialogue()
	await get_tree().process_frame
	assert(get_tree().paused == false, "Combat must resume after auto-dialogue completion")
	assert(SaveManager.story_progression.seen_boomer_dialog == true, "seen_boomer_dialog must be set to true")

	# Subsequent fusion must NOT re-trigger dialogue
	SaveManager.sync_gauge = 100
	combat_arena._activate_fusion_tier(CombatFusionController.FusionTier.ROBO_CATDOG)
	assert(not combat_arena.is_mid_battle_dialogue_active(), "Subsequent fusion must NOT trigger dialogue after already seen")

	combat_arena.queue_free()
	await get_tree().process_frame

	# 19.6 Verify EventScene parses timeline_rescue_mule.dtl and timeline_rescue_cock.dtl with audio SFX
	var ev_mule_32: EventScene = ev_scene_res.instantiate() as EventScene
	ev_mule_32.setup_event({"timeline": rescue_mule_tl_path})
	add_child(ev_mule_32)
	await get_tree().process_frame
	assert(ev_mule_32._lines.size() >= 4, "timeline_rescue_mule must parse at least 4 dialogue lines")
	assert(AudioManager.last_sfx_played == "heal" or AudioManager.last_sfx_played == "part_break", "timeline_rescue_mule must trigger audio SFX")
	ev_mule_32.queue_free()
	await get_tree().process_frame

	var ev_cock_32: EventScene = ev_scene_res.instantiate() as EventScene
	ev_cock_32.setup_event({"timeline": rescue_cock_tl_path})
	add_child(ev_cock_32)
	await get_tree().process_frame
	assert(ev_cock_32._lines.size() >= 4, "timeline_rescue_cock must parse at least 4 dialogue lines")
	assert(AudioManager.last_sfx_played == "qte_perfect" or AudioManager.last_sfx_played == "part_break", "timeline_rescue_cock must trigger audio SFX")
	ev_cock_32.queue_free()
	await get_tree().process_frame

	print("[19] Issue #32: Dialogic 2 timelines, 4th-wall break choice, pisikot gag & mid-battle pause verified OK")
	# =========================================================================
	# [20] Issue #34: Epilogue: Robbers' Cabin Fairy-Tale Cutscene & Grand Victory Rock Concert
	# =========================================================================
	print("\n--- [20] VERIFYING ISSUE #34: EPILOGUE: ROBBERS' CABIN CUTSCENE & GRAND VICTORY ROCK CONCERT ---")

	# 20.1 Verify SceneManager routing and registration for EPILOGUE scene
	assert(SceneManager.SCENE_PATHS.has("EPILOGUE"), "SceneManager must register EPILOGUE scene")
	var epilogue_packed: PackedScene = load("res://src/epilogue/epilogue_scene.tscn") as PackedScene
	assert(epilogue_packed != null, "Epilogue scene must be loadable")
	var epilogue: EpilogueScene = epilogue_packed.instantiate() as EpilogueScene
	assert(epilogue != null, "Epilogue scene must instantiate as EpilogueScene")
	add_child(epilogue)
	await get_tree().process_frame

	# 20.2 Verify Act 1: Initial state starts at Cabin, showing Robo-Mega-Pyramid sprite
	assert(epilogue.get_current_act() == EpilogueScene.Act.CABIN, "Epilogue must start at Act 1: CABIN")
	assert(epilogue.get_cabin_sprite_path().ends_with("story_cabin_mega_pyramid.png") or epilogue.get_cabin_sprite_path().ends_with("bremen_pyramid.png") or epilogue.get_cabin_sprite_path().ends_with("6-2-fake-boss-monster.jpg") or epilogue.get_cabin_sprite_path().ends_with("6-1-fake-boss-apperiance.jpg"), "Initial Act 1 sprite must be Mega-Pyramid")
	assert(not epilogue.is_animal_pyramid_active(), "Classic animal pyramid must not be active initially")

	# 20.3 Verify Cabin cutscene sequence switches sprites from Mega-Pyramid to stacked animal pyramid with comic SFX
	# Step through dialogue to the disassembly line
	var reached_switch: bool = false
	for line_i: int in range(12):
		var cur_line: Dictionary = epilogue.get_dialogue_line(epilogue._line_cursor)
		if bool(cur_line.get("switch_pyramid", false)):
			reached_switch = true
			break
		epilogue.advance_cabin_dialogue()
		await get_tree().process_frame

	assert(reached_switch, "Must reach classic pyramid disassembly line in dialogue")
	assert(epilogue.is_animal_pyramid_active() == true, "Must switch to classic animal pyramid")
	assert(epilogue.get_cabin_sprite_path().ends_with("story_bremen_window_pyramid.png") or epilogue.get_cabin_sprite_path().ends_with("bremen_animal_pyramid.png") or epilogue.get_cabin_sprite_path().ends_with("6-3-fake-boss-piramide.jpg"), "Sprite must switch to classic animal pyramid")
	assert(epilogue.has_comic_sfx_played() == true, "Comic SFX must play on pyramid disassembly switch")

	# 20.4 Verify Outlaw dialogue displays authentic Brothers Grimm panic quotes and Felix punchline
	var found_outlaw_panic: bool = false
	var found_felix_punchline: bool = false
	for ch_line: Dictionary in epilogue._lines:
		var txt: String = String(ch_line.get("text", ""))
		var spk: String = String(ch_line.get("speaker", ""))
		if spk == "outlaw" and (txt.find("ведьма") != -1 or txt.find("witch") != -1) and (txt.find("когтями") != -1 or txt.find("claws") != -1) and (txt.find("ножом") != -1 or txt.find("knife") != -1 or txt.find("devil") != -1):
			found_outlaw_panic = true
		if spk == "felix" and (txt.find("робопетухокотопсоосла") != -1 or txt.find("Robo-RoosterCatDogDonkey") != -1):
			found_felix_punchline = true

	assert(found_outlaw_panic, "Outlaw dialogue must contain authentic Brothers Grimm panic quotes")
	assert(found_felix_punchline, "Felix dialogue must contain punchline: Robo-RoosterCatDogDonkey")

	# 20.5 Verify Act 2: Grand Victory Rock Concert
	var prev_highest_ng: int = SaveManager.highest_ng_cycle
	epilogue.start_act_2_concert()
	await get_tree().process_frame

	assert(epilogue.get_current_act() == EpilogueScene.Act.CONCERT, "Must transition to Act 2: CONCERT")

	# 20.6 Final Concert plays full polyphonic track (Guitar + Drums + Bass + Synth)
	assert(epilogue.is_polyphonic_track_playing() == true, "Final Concert must play full polyphonic track")
	assert(AudioManager.active_instruments.has("Гитара"), "Active instruments must include Guitar")
	assert(AudioManager.active_instruments.has("Барабан"), "Active instruments must include Drums")
	assert(AudioManager.active_instruments.has("Бас"), "Active instruments must include Bass")
	assert(AudioManager.active_instruments.has("Синтезатор"), "Active instruments must include Synth")

	# 20.7 Animated character rigs for all 4 musicians
	var rigs: Array[Dictionary] = epilogue.get_character_rigs()
	assert(rigs.size() == 4, "Concert stage must have exactly 4 character rigs (Mule, Felix, Hound, Cock)")
	var rig_ids: Array[String] = []
	for r: Dictionary in rigs:
		rig_ids.append(String(r["id"]))
	assert(rig_ids.has("FELIX") and rig_ids.has("HOUND") and rig_ids.has("MULE") and rig_ids.has("COCK"), "All 4 heroes must have animated character rigs on stage")

	# Simulate several process frames to verify animations, lighting & pyro
	epilogue._process(0.16)
	epilogue._process(0.16)
	await get_tree().process_frame
	assert(epilogue.are_lights_and_pyro_active() == true, "Stage spotlights and pyrotechnic cannons must be active")

	# 20.8 Credits roll over concert performance and player input allows skipping to Hub
	var initial_scroll_y: float = epilogue.get_credits_scroll_position()
	epilogue._process(0.5)
	assert(epilogue.get_credits_scroll_position() < initial_scroll_y, "Credits must roll upward over concert performance")

	var hub_requested: Array[bool] = [false]
	var scene_handler: Callable = func(s_name: StringName, _pl: Dictionary) -> void:
		if s_name == &"HUB":
			hub_requested[0] = true
	EventBus.request_scene_change.connect(scene_handler)
	epilogue.skip_to_hub()
	await get_tree().process_frame
	EventBus.request_scene_change.disconnect(scene_handler)
	assert(hub_requested[0] == true, "Player input skipping concert must navigate to Hub")

	# 20.9 Unlocks tape_bremen_triumph and sets highest_ng_cycle += 1 in SaveManager
	assert(SaveManager.unlocked_tapes.has("tape_bremen_triumph"), "Must unlock tape_bremen_triumph in SaveManager")
	assert(SaveManager.highest_ng_cycle == prev_highest_ng + 1, "Must set highest_ng_cycle += 1 in SaveManager")
	assert(SaveManager.story_progression.concert_hall_liberated == true, "Must set concert_hall_liberated = true")
	assert(SaveManager.story_progression.current_phase == StoryProgressionData.StoryPhase.COMPLETED, "Story phase must be COMPLETED")

	# Verify persistence of unlocked tape and NG+ cycle in meta_save.json
	SaveManager.save_meta()
	SaveManager.load_meta()
	assert(SaveManager.unlocked_tapes.has("tape_bremen_triumph"), "tape_bremen_triumph must persist across save_meta/load_meta roundtrip")
	assert(SaveManager.highest_ng_cycle == prev_highest_ng + 1, "highest_ng_cycle must persist across save_meta/load_meta roundtrip")

	# 20.10 Verify Dialogic 2 timeline files for Epilogue
	assert(FileAccess.file_exists("res://data/dialogues/epilogue_cabin_scene.dtl"), "epilogue_cabin_scene.dtl must exist")
	assert(FileAccess.file_exists("res://data/dialogues/boss_postlude_sector3.dtl"), "boss_postlude_sector3.dtl must exist")

	var ev_scene_epilogue: EventScene = ev_scene_res.instantiate() as EventScene
	ev_scene_epilogue.setup_event({"timeline": "res://data/dialogues/epilogue_cabin_scene.dtl"})
	add_child(ev_scene_epilogue)
	await get_tree().process_frame
	assert(ev_scene_epilogue._lines.size() >= 8, "epilogue_cabin_scene.dtl must parse into at least 8 lines in EventScene")
	ev_scene_epilogue.queue_free()
	await get_tree().process_frame

	epilogue.queue_free()
	await get_tree().process_frame

	print("[20] Issue #34: Robbers' cabin fairy-tale cutscene, sprite switch, Grimm quotes & victory rock concert verified OK")

	# =========================================================================
	# 21. Verify Issue #41: Dynamic Loop Prologue, Sputnik Boss Duel, Trubadur Entrance and Deferred Hound Join
	# =========================================================================
	print("[21] Verifying Issue #41: Dynamic Loop Prologue, Sputnik Boss Duel, Trubadur Entrance and Deferred Hound Join...")

	# 21.1 In CYCLE_0_SOLO_CAT, Cat enters Sector 1 alone (Hound does NOT join immediately)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT)
	SaveManager.start_new_run(12345)
	assert(SaveManager.party.size() == 1, "CYCLE_0_SOLO_CAT must start with solo Felix")
	assert(SaveManager.party[0].cat_id == &"FELIX", "Party must contain only Felix")
	assert(not SaveManager.has_party_member("HOUND"), "Hound must NOT be in party at start of prologue")
	assert(SaveManager.current_sector == 1, "Prologue must start in Sector 1")

	# 21.2 Sector 1 Boss in CYCLE_0_SOLO_CAT is Sputnik (Blue biome)
	var p0_val: int = int(SaveManager.story_progression.current_phase)
	var p0_theme: String = MapGenerator.get_sector_theme(1, p0_val)
	assert(p0_theme == "BLUE", "CYCLE_0_SOLO_CAT Sector 1 theme must be BLUE")

	# 21.3 Defeating Sputnik in Cycle 0 yields Hound rescue data, postlude_sputnik_solo, and triggers Trubadur entrance
	var sputnik_defeat_res: Dictionary = SaveManager.handle_biome_boss_defeat("BLUE", "boss_satellite")
	assert(sputnik_defeat_res["companion_id"] == "HOUND", "Cycle 0 Sputnik defeat must yield companion HOUND")
	assert(sputnik_defeat_res["timeline_id"] == "boss_postlude_sputnik_solo", "Must route to boss_postlude_sputnik_solo timeline")
	assert(sputnik_defeat_res["photo_path"] == "res://assets/photos/1-4b-trubadur-apperiance.jpg", "Photo must be 1-4b-trubadur-apperiance.jpg")
	assert(int(SaveManager.story_progression.current_phase) == int(StoryProgressionData.StoryPhase.CYCLE_1_DUO), "Must advance to CYCLE_1_DUO")
	assert(SaveManager.story_progression.unlocked_party_members.has(&"HOUND"), "HOUND must be unlocked")
	assert(SaveManager.is_fusion_tier_unlocked(1), "Fusion Tier 1 (ROBO_CATDOG) must be unlocked")

	# 21.4 Advancing to next sector after Cycle 0 transition sets up Cycle 1 Duo at Sector 1
	SaveManager.advance_to_next_sector()
	assert(SaveManager.current_sector == 1, "Cycle 1 Duo must start at Sector 1 (Red Biome)")
	assert(SaveManager.has_party_member("FELIX") and SaveManager.has_party_member("HOUND"), "Party must now have Felix and Hound")
	assert(SaveManager.party.size() == 2, "Party must be exactly 2 members (MULE must not be recruited yet)")
	assert(not SaveManager.has_party_member("MULE"), "MULE must not be recruited in Cycle 1 Sector 1")

	# 21.5 Verify EventScene parses boss_prelude_sputnik_solo.dtl and boss_postlude_sputnik_solo.dtl
	var ev_p0_prelude: EventScene = ev_scene_res.instantiate() as EventScene
	ev_p0_prelude.setup_event({"timeline": "res://data/dialogues/boss_prelude_sputnik_solo.dtl"})
	add_child(ev_p0_prelude)
	await get_tree().process_frame
	assert(ev_p0_prelude._lines.size() >= 3, "boss_prelude_sputnik_solo.dtl must parse into at least 3 lines")
	ev_p0_prelude.queue_free()
	await get_tree().process_frame

	var ev_p0_postlude: EventScene = ev_scene_res.instantiate() as EventScene
	ev_p0_postlude.setup_event({"timeline": "res://data/dialogues/boss_postlude_sputnik_solo.dtl"})
	add_child(ev_p0_postlude)
	await get_tree().process_frame
	assert(ev_p0_postlude._lines.size() >= 7, "boss_postlude_sputnik_solo.dtl must parse into at least 7 lines")
	ev_p0_postlude.queue_free()
	await get_tree().process_frame

	# 21.6 In Cycle 1 Sector 1, Boss is Press (2-2-press-boss-appirance.jpg, boss_prelude_sector1.dtl)
	var p1_val: int = int(SaveManager.story_progression.current_phase)
	assert(p1_val == int(StoryProgressionData.StoryPhase.CYCLE_1_DUO), "Must be in CYCLE_1_DUO")
	var press_defeat_res: Dictionary = SaveManager.handle_biome_boss_defeat("YELLOW", "boss_press")
	assert(press_defeat_res["companion_id"] == "MULE", "Press defeat must rescue MULE")
	assert(press_defeat_res["photo_path"] == "res://assets/photos/2-3a-press-boss-win.jpg", "Press defeat must show 2-3a-press-boss-win.jpg")
	assert(press_defeat_res["timeline_id"] == "dialogic_rescue_mule", "Must route to dialogic_rescue_mule")
	assert(SaveManager.party.size() == 3, "Party must now have Felix, Hound, Mule")

	# 21.7 Subsequent Sputnik defeat in Cycle 1 routes to Trubadur Trio postlude & photo (breaking 3 stations)
	var sputnik_c1_res: Dictionary = SaveManager.handle_biome_boss_defeat("BLUE", "boss_satellite")
	assert(sputnik_c1_res["timeline_id"] == "boss_postlude_trubadur_trio", "Cycle 1 Sputnik defeat must route to boss_postlude_trubadur_trio")
	assert(sputnik_c1_res["photo_path"] == "res://assets/photos/5-1-trubadur-full.jpg", "Cycle 1 Sputnik defeat must show 5-1-trubadur-full.jpg")
	assert(SaveManager.current_sector == 1, "Sputnik defeat in Cycle 1 sets current_sector to 1 so advance enters Sector 2")

	# 21.8 In Cycle 2 Sector 2, Boss is Atamansha (3-1-atamansha-boss-apperiance.jpg, boss_prelude_sector2.dtl)
	SaveManager.advance_to_next_sector()
	assert(SaveManager.current_sector == 2, "Must advance to Sector 2 (Bandit Den) for Cycle 2")
	var atamansha_defeat_res: Dictionary = SaveManager.handle_biome_boss_defeat("PURPLE", "boss_atamansha")
	assert(atamansha_defeat_res["companion_id"] == "COCK", "Atamansha defeat must rescue COCK")
	assert(atamansha_defeat_res["photo_path"] == "res://assets/photos/3-2a-atamansha-boss-win.jpg", "Atamansha defeat must show 3-2a-atamansha-boss-win.jpg")
	assert(atamansha_defeat_res["timeline_id"] == "dialogic_rescue_cock", "Must route to dialogic_rescue_cock")
	assert(SaveManager.party.size() == 4, "Party must now have all 4 members")

	# 21.9 Subsequent Sputnik defeat in Cycle 2 routes to Trubadur Quartet postlude (breaking all 4 stations)
	var sputnik_c2_res: Dictionary = SaveManager.handle_biome_boss_defeat("BLUE", "boss_satellite")
	assert(sputnik_c2_res["timeline_id"] == "boss_postlude_trubadur_quartet", "Cycle 2 Sputnik defeat must route to boss_postlude_trubadur_quartet")
	assert(sputnik_c2_res["photo_path"] == "res://assets/photos/5-1-trubadur-full.jpg", "Cycle 2 Sputnik defeat must show 5-1-trubadur-full.jpg")

	# 21.10 Verify EventScene parses boss_postlude_trubadur_trio.dtl, story_intro_trio.dtl and boss_postlude_trubadur_quartet.dtl
	var ev_trio: EventScene = ev_scene_res.instantiate() as EventScene
	ev_trio.setup_event({"timeline": "res://data/dialogues/boss_postlude_trubadur_trio.dtl"})
	add_child(ev_trio)
	await get_tree().process_frame
	assert(ev_trio._lines.size() >= 8, "boss_postlude_trubadur_trio.dtl must parse into at least 8 lines")
	ev_trio.queue_free()
	await get_tree().process_frame

	var ev_trio_intro: EventScene = ev_scene_res.instantiate() as EventScene
	ev_trio_intro.setup_event({"timeline": "res://data/dialogues/story_intro_trio.dtl"})
	add_child(ev_trio_intro)
	await get_tree().process_frame
	assert(ev_trio_intro._lines.size() >= 6, "story_intro_trio.dtl must parse into at least 6 lines")
	ev_trio_intro.queue_free()
	await get_tree().process_frame

	var ev_quartet: EventScene = ev_scene_res.instantiate() as EventScene
	ev_quartet.setup_event({"timeline": "res://data/dialogues/boss_postlude_trubadur_quartet.dtl"})
	add_child(ev_quartet)
	await get_tree().process_frame
	assert(ev_quartet._lines.size() >= 10, "boss_postlude_trubadur_quartet.dtl must parse into at least 10 lines")
	ev_quartet.queue_free()
	await get_tree().process_frame

	print("[21] Issue #41: Dynamic Loop Prologue, Sputnik Boss Duel, Trubadur Entrance and Deferred Hound Join verified OK")

	# 22. Issue #43: Arts Compression & Preview Aspect Ratio in Dialogues
	print("--- [22] VERIFYING ISSUE #43: ARTS COMPRESSION & PREVIEW IN DIALOGUES ---")
	var ev_test_43: EventScene = ev_scene_res.instantiate() as EventScene
	ev_test_43.setup_event({"timeline": "res://data/dialogues/story_intro_cat.dtl"})
	add_child(ev_test_43)
	await get_tree().process_frame
	assert(ev_test_43._illustration_rect.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "Illustration rect must use TEXTURE_FILTER_LINEAR_WITH_MIPMAPS")
	assert(ev_test_43._illustration_rect.custom_minimum_size.x == 256 and ev_test_43._illustration_rect.custom_minimum_size.y == 144, "16:9 illustration must be 256x144, not cramped 280x100")
	var ev_aspect: float = ev_test_43._illustration_rect.custom_minimum_size.x / ev_test_43._illustration_rect.custom_minimum_size.y
	assert(abs(ev_aspect - (16.0 / 9.0)) < 0.05, "Illustration aspect ratio must be 16:9")

	# Verify dynamic adaptation for wide sprite
	if ResourceLoader.exists("res://assets/sprites/story/story_cat_exile.png"):
		ev_test_43._update_illustration(load("res://assets/sprites/story/story_cat_exile.png") as Texture2D)
		assert(ev_test_43._illustration_rect.custom_minimum_size.x == 280 and ev_test_43._illustration_rect.custom_minimum_size.y == 99, "Wide sprite must scale to 280x99 preserving aspect")
	ev_test_43.queue_free()
	await get_tree().process_frame

	# Verify EpilogueScene cabin illustration
	var ep_test_43_packed: PackedScene = load("res://src/epilogue/epilogue_scene.tscn") as PackedScene
	var ep_test_43: EpilogueScene = ep_test_43_packed.instantiate() as EpilogueScene
	ep_test_43.setup_epilogue({"act": 1})
	add_child(ep_test_43)
	await get_tree().process_frame
	assert(ep_test_43._cabin_illustration_rect.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "Cabin illustration rect must use TEXTURE_FILTER_LINEAR_WITH_MIPMAPS")
	assert(ep_test_43._cabin_illustration_rect.custom_minimum_size.x == 256 and ep_test_43._cabin_illustration_rect.custom_minimum_size.y == 144, "Cabin 16:9 photo must be 256x144")
	ep_test_43.queue_free()
	await get_tree().process_frame

	# Verify VideoPlayerScene photo filter
	var vid_test_43_packed: PackedScene = load("res://src/core/video_player_scene.tscn") as PackedScene
	var vid_test_43: VideoPlayerScene = vid_test_43_packed.instantiate() as VideoPlayerScene
	add_child(vid_test_43)
	await get_tree().process_frame
	assert(vid_test_43._photo_rect.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "Video player photo rect must use TEXTURE_FILTER_LINEAR_WITH_MIPMAPS")
	vid_test_43.queue_free()
	await get_tree().process_frame

	print("[22] Issue #43: Arts compression & dialogue preview aspect ratio verified OK")

	# 23. Unified Final Boss (Cyber-Trubadur / boss_censor), Zero Duplicate Cabin Scene & Rock Concert Routing
	print("\n--- [23] VERIFYING UNIFIED FINAL BOSS (CYBER-TRUBADUR) & ROCK CONCERT ROUTING ---")
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET)
	SaveManager.start_new_run()
	SaveManager.current_sector = 3
	SaveManager.recruit_cat("HOUND")
	SaveManager.recruit_cat("MULE")
	SaveManager.recruit_cat("COCK")
	assert(SaveManager.party.size() == 4, "Party must have all 4 members for quartet finale test")

	var captured_scene_23: Array[StringName] = [&""]
	var captured_payload_23: Array[Dictionary] = [{}]
	var on_scene_change: Callable = func(sn: StringName, sp: Dictionary) -> void:
		captured_scene_23[0] = sn
		captured_payload_23[0] = sp

	# 23.1 Test boss_censor (Cyber-Trubadur) transition chain & victory stats in CombatArena
	var arena_23_packed: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var censor_arena: CombatArena = arena_23_packed.instantiate() as CombatArena
	censor_arena.setup_battle({"node_id": 89, "node_type": "BOSS", "boss_id": "boss_censor", "biome_theme": "BLUE"})
	add_child(censor_arena)
	await get_tree().process_frame

	EventBus.request_scene_change.connect(on_scene_change)
	censor_arena._enemies[0].final_boss_controller.is_defeated = true
	censor_arena._handle_victory()
	await get_tree().process_frame
	assert(censor_arena._epilogue_btn.visible, "Final boss victory must show _epilogue_btn")
	assert(censor_arena._end_overlay.position.y + censor_arena._end_overlay.size.y <= 360.0, "Final boss overlay must fit inside 640x360 viewport")
	assert(not SaveManager.has_active_run, "Final boss victory must complete run and delete run save")
	censor_arena._epilogue_btn.pressed.emit()
	await get_tree().process_frame

	# Step 1: Quartet postlude event (boss_postlude_trubadur_quartet)
	assert(captured_scene_23[0] == &"EVENT", "Must transition to EVENT for boss_postlude_trubadur_quartet")
	assert(captured_payload_23[0]["timeline_name"] == "boss_postlude_trubadur_quartet", "Must route to boss_postlude_trubadur_quartet")

	# Step 2: 5-4-tubadur-win.ogv victory video -> Cabin exterior cutscene payload
	var p2_quartet_win_video: Dictionary = captured_payload_23[0]["next_payload"] as Dictionary
	assert(captured_payload_23[0]["next_scene"] == &"VIDEO", "Next scene after quartet postlude must be VIDEO")
	assert(p2_quartet_win_video.get("video_path", "") == "res://assets/videos/5-4-tubadur-win.ogv", "Must play 5-4-tubadur-win.ogv")
	assert(p2_quartet_win_video["next_scene"] == &"VIDEO", "Next scene after quartet win video must be VIDEO")
	var p2_cabin_cutscene: Dictionary = p2_quartet_win_video["next_payload"] as Dictionary
	assert(p2_cabin_cutscene["image_path"] == "res://assets/photos/6-1-fake-boss-apperiance.jpg", "Must show 6-1-fake-boss-apperiance.jpg")

	# Step 3: Cabin dialogue payload (played ONCE as boss_postlude_sector3)
	var p3_cabin_dialogue: Dictionary = p2_cabin_cutscene["next_payload"] as Dictionary
	assert(p2_cabin_cutscene["next_scene"] == &"EVENT", "Next scene after cabin photo must be EVENT")
	assert(p3_cabin_dialogue["timeline_name"] == "boss_postlude_sector3", "Cabin dialogue must run boss_postlude_sector3")

	# Step 4: Epilogue concert cutscene payload
	var p4_concert_cutscene: Dictionary = p3_cabin_dialogue["next_payload"] as Dictionary
	assert(p3_cabin_dialogue["next_scene"] == &"VIDEO", "Next scene after cabin dialogue must be VIDEO")
	assert(p4_concert_cutscene["image_path"] == "res://assets/photos/7-final.jpg", "Must show 7-final.jpg for grand rock concert")

	# Step 5: Epilogue rock concert scene (NOT a duplicate cabin scene, and NOT directly HUB!)
	assert(p4_concert_cutscene["next_scene"] == &"EPILOGUE", "7-final.jpg must route directly to EPILOGUE scene")
	var p5_concert: Dictionary = p4_concert_cutscene["next_payload"] as Dictionary
	assert(int(p5_concert.get("act", 0)) == 2, "EPILOGUE payload must launch Act 2 (Rock Concert)")
	assert(p5_concert.has("victory_stats") and not (p5_concert["victory_stats"] as Dictionary).is_empty(), "EPILOGUE concert payload must carry victory_stats for Act 3")
	assert(p4_concert_cutscene.get("action_on_complete", "") == "finish_run", "Must mark action_on_complete as finish_run")

	# Verify that duplicate epilogue_cabin_scene.dtl is completely absent from the entire payload tree
	var serialized_payload: String = str(captured_payload_23[0])
	assert(not serialized_payload.contains("epilogue_cabin_scene"), "Duplicate epilogue_cabin_scene must NOT be present in transition chain")

	EventBus.request_scene_change.disconnect(on_scene_change)
	censor_arena.queue_free()
	await get_tree().process_frame

	# 23.3 Verify EpilogueScene starting directly in Act 2 (Rock Concert)
	var ep_direct_packed: PackedScene = load("res://src/epilogue/epilogue_scene.tscn") as PackedScene
	var ep_direct: EpilogueScene = ep_direct_packed.instantiate() as EpilogueScene
	ep_direct.setup_epilogue({"act": 2, "source": "final_boss_victory"})
	add_child(ep_direct)
	await get_tree().process_frame

	assert(ep_direct.get_current_act() == EpilogueScene.Act.CONCERT, "Must start directly at Act 2: CONCERT")
	assert(ep_direct._act1_root.visible == false, "Cabin Act 1 must be invisible")
	assert(ep_direct._act2_root.visible == true, "Concert Act 2 must be visible")
	assert(ep_direct.is_polyphonic_track_playing() == true, "4-instrument polyphonic concert music must play")
	assert(ep_direct.are_lights_and_pyro_active() == true, "Stage lights and pyrotechnics must be active")
	assert(SaveManager.story_progression.concert_hall_liberated == true, "Concert hall must be marked liberated")
	assert(SaveManager.unlocked_tapes.has("tape_bremen_triumph"), "tape_bremen_triumph must be unlocked")

	# Verify return to hub from concert deletes active run save
	SaveManager.has_active_run = true
	ep_direct.skip_to_hub()
	await get_tree().process_frame
	assert(not SaveManager.has_active_run, "Returning to HUB from epilogue concert must delete active run save")
	ep_direct.queue_free()
	await get_tree().process_frame

	print("[23] Elimination of duplicate robbers' cabin scene & routing to epilogue rock concert verified OK")

	print("\n--- [24] VERIFYING ISSUE #45: GAMEPAD & MOBILE TOUCH SUPPORT ---")

	# 24.1 Input Actions Registration
	assert(InputMap.has_action(&"dodge_left"), "dodge_left action must be registered")
	assert(InputMap.has_action(&"dodge_right"), "dodge_right action must be registered")
	assert(InputMap.has_action(&"dodge_up"), "dodge_up action must be registered")
	assert(InputMap.has_action(&"dodge_down"), "dodge_down action must be registered")
	assert(InputMap.has_action(&"qte_strike"), "qte_strike action must be registered")
	assert(InputMap.has_action(&"pause"), "pause action must be registered")

	var dodge_l_events: Array[InputEvent] = InputMap.action_get_events(&"dodge_left")
	var has_joy_dodge: bool = false
	for ev: InputEvent in dodge_l_events:
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			has_joy_dodge = true
			break
	assert(has_joy_dodge, "dodge_left must have gamepad joypad event mapped")

	var qte_events: Array[InputEvent] = InputMap.action_get_events(&"qte_strike")
	var has_joy_qte: bool = false
	for ev: InputEvent in qte_events:
		if ev is InputEventJoypadButton:
			has_joy_qte = true
			break
	assert(has_joy_qte, "qte_strike must have gamepad joypad button event mapped")

	# 24.2 DodgeArena Mobile Touch D-Pad & Boundaries
	var da: DodgeArena = DodgeArena.new()
	add_child(da)
	await get_tree().process_frame
	da.start_dodge("TEST_MOBILE", &"saw_sweep", 10, 1.0, 5.0)

	var start_pos: Vector2 = da._avatar_root.position
	# Simulate left button press
	da._touch_btn_left.emit_signal("button_down")
	assert(da._dpad_dir.x < -0.9, "Left D-pad button down must set negative X direction")
	da._process(0.2)
	assert(da._avatar_root.position.x < start_pos.x, "Avatar must move left when left touch D-pad is held")
	da._touch_btn_left.emit_signal("button_up")
	assert(da._dpad_dir == Vector2.ZERO, "Releasing touch D-pad button must reset direction")

	# Simulate up button press
	var pos_before_up: Vector2 = da._avatar_root.position
	da._touch_btn_up.emit_signal("button_down")
	da._process(0.2)
	assert(da._avatar_root.position.y < pos_before_up.y, "Avatar must move up when up touch D-pad is held")
	da._touch_btn_up.emit_signal("button_up")

	# 24.3 DodgeArena Floating Virtual Joystick (Touch)
	var touch_down: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_down.index = 1
	touch_down.pressed = true
	touch_down.position = da.global_position + Vector2(-50.0, 50.0)
	da._unhandled_input(touch_down)
	assert(da._virtual_stick_active, "Touch outside arena box must activate floating virtual joystick")

	var touch_drag: InputEventScreenDrag = InputEventScreenDrag.new()
	touch_drag.index = 1
	touch_drag.position = touch_down.position + Vector2(25.0, 0.0)
	da._unhandled_input(touch_drag)
	assert(da._virtual_dir.x > 0.5, "Dragging right on virtual joystick must steer avatar right")

	var pos_before_joy: Vector2 = da._avatar_root.position
	da._process(0.2)
	assert(da._avatar_root.position.x > pos_before_joy.x, "Avatar must move right from floating virtual stick")

	var touch_up: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_up.index = 1
	touch_up.pressed = false
	touch_up.position = touch_drag.position
	da._unhandled_input(touch_up)
	assert(not da._virtual_stick_active, "Releasing touch must deactivate floating virtual stick")
	assert(da._virtual_dir == Vector2.ZERO, "Releasing touch must reset virtual direction to ZERO")

	# 24.4 DodgeArena Direct/Relative Touch Drag Inside Box
	var drag_touch_down: InputEventScreenTouch = InputEventScreenTouch.new()
	drag_touch_down.index = 2
	drag_touch_down.pressed = true
	drag_touch_down.position = da.global_position + da._box_origin + Vector2(20.0, 20.0)
	da._unhandled_input(drag_touch_down)
	assert(da._touch_drag_active, "Touching inside arena box must activate touch drag mode")

	var drag_touch_move: InputEventScreenDrag = InputEventScreenDrag.new()
	drag_touch_move.index = 2
	drag_touch_move.position = drag_touch_down.position + Vector2(15.0, 15.0)
	da._unhandled_input(drag_touch_move)
	assert(da._pending_drag_delta.x > 10.0, "Dragging inside box must record drag delta")

	var pos_before_drag: Vector2 = da._avatar_root.position
	da._process(0.016)
	assert(da._avatar_root.position.x > pos_before_drag.x, "Avatar must move from direct touch drag")

	# Test box boundaries clamping
	da._avatar_root.position = Vector2(9999.0, 9999.0)
	da._clamp_avatar_position()
	assert(da._avatar_root.position.x <= da._box_origin.x + da.BOX_W - 11.0, "Clamping must prevent avatar exceeding right boundary")
	assert(da._avatar_root.position.y <= da._box_origin.y + da.BOX_H - 12.0, "Clamping must prevent avatar exceeding bottom boundary")

	da.queue_free()
	await get_tree().process_frame

	# 24.5 QTE Controller Gamepad and Touch Strike
	var qte: QTEController = QTEController.new()
	add_child(qte)
	await get_tree().process_frame

	# Test Joypad Button strike
	qte.start_qte("TEST_SKILL", 1.0)
	assert(qte._active and not qte._resolved, "QTE must start active")
	var joy_btn_ev: InputEventJoypadButton = InputEventJoypadButton.new()
	joy_btn_ev.button_index = JOY_BUTTON_A
	joy_btn_ev.pressed = true
	qte._input(joy_btn_ev)
	assert(qte._resolved, "Gamepad JOY_BUTTON_A must trigger QTE strike")

	# Test Touch Screen tap strike
	qte.start_qte("TEST_SKILL_TOUCH", 1.0)
	assert(qte._active and not qte._resolved, "QTE must start active")
	var screen_touch_ev: InputEventScreenTouch = InputEventScreenTouch.new()
	screen_touch_ev.pressed = true
	qte._input(screen_touch_ev)
	assert(qte._resolved, "Screen touch tap must trigger QTE strike")

	qte.queue_free()
	await get_tree().process_frame

	# 24.6 UI Focus Navigation for Gamepad in Combat Arena
	var combat_test: CombatArena = (load("res://src/combat/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	add_child(combat_test)
	await get_tree().process_frame
	combat_test._begin_player_turn(0)
	await get_tree().process_frame
	var focused_action: Control = combat_test.get_viewport().gui_get_focus_owner()
	assert(focused_action != null and focused_action is Button, "First action button must automatically grab focus on player turn for gamepad")
	assert((focused_action as Button).has_theme_stylebox_override("focus"), "Combat action button must have high-contrast focus stylebox")

	# Test focus reclaim when focus is lost in action menu
	combat_test.get_viewport().gui_release_focus()
	assert(combat_test.get_viewport().gui_get_focus_owner() == null, "Focus should be cleared")
	var stick_nav: InputEventJoypadMotion = InputEventJoypadMotion.new()
	stick_nav.axis = JOY_AXIS_LEFT_Y
	stick_nav.axis_value = 0.8
	combat_test._unhandled_input(stick_nav)
	await get_tree().process_frame
	var reclaimed_action: Control = combat_test.get_viewport().gui_get_focus_owner()
	assert(reclaimed_action != null and reclaimed_action is Button, "Stick movement must reclaim focus in action menu when lost")

	# Test Modular Enemy Target Box with Vertical Part Buttons and Circular Navigation
	var modular_ed: EnemyData = DataCatalog.get_enemy("elite_crusher")
	assert(modular_ed != null, "elite_crusher must exist")
	var modular_en: EnemyInstance = EnemyInstance.new(modular_ed)
	assert(modular_en.is_modular(), "elite_crusher must be modular")
	combat_test._enemies = [modular_en]
	combat_test._turn_queue = [
		{"is_player": true, "index": 0, "score": 20},
		{"is_player": false, "index": 0, "score": 15}
	]
	combat_test._turn_cursor = 0

	var test_sk: SkillData = DataCatalog.get_skill("felix_laser_claws")
	combat_test._on_skill_chosen(test_sk)
	await get_tree().process_frame

	var focused_target: Control = combat_test.get_viewport().gui_get_focus_owner()
	assert(focused_target != null and focused_target is Button, "First target button must automatically grab focus on targeting for gamepad")
	assert((focused_target as Button).has_theme_stylebox_override("focus"), "Target button must have high-contrast focus stylebox")

	# Find Body, Arms, Legs, and Back buttons in _target_box
	var body_btn: Button = null
	var arms_btn: Button = null
	var legs_btn: Button = null
	var back_btn: Button = null

	for child: Node in combat_test._target_box.get_children():
		if child is Button:
			var btn: Button = child as Button
			var txt: String = btn.text.to_upper()
			if "КОРПУС" in txt:
				body_btn = btn
			elif "ОРУЖИЕ" in txt:
				arms_btn = btn
			elif "ШАССИ" in txt:
				legs_btn = btn
			elif "НАЗАД" in txt:
				back_btn = btn

	assert(body_btn != null, "Target box must have full-width Body button")
	assert(arms_btn != null, "Target box must have full-width Arms button")
	assert(legs_btn != null, "Target box must have full-width Legs button")
	assert(back_btn != null, "Target box must have Back button")

	# Verify circular focus neighbor chain (Body <-> Arms <-> Legs <-> Back <-> Body)
	assert(body_btn.get_node(body_btn.focus_neighbor_bottom) == arms_btn, "Body down must lead to Arms")
	assert(arms_btn.get_node(arms_btn.focus_neighbor_bottom) == legs_btn, "Arms down must lead to Legs")
	assert(legs_btn.get_node(legs_btn.focus_neighbor_bottom) == back_btn, "Legs down must lead to Back")
	assert(back_btn.get_node(back_btn.focus_neighbor_bottom) == body_btn, "Back down must wrap to Body")

	assert(body_btn.get_node(body_btn.focus_neighbor_top) == back_btn, "Body up must wrap to Back")
	assert(back_btn.get_node(back_btn.focus_neighbor_top) == legs_btn, "Back up must lead to Legs")
	assert(legs_btn.get_node(legs_btn.focus_neighbor_top) == arms_btn, "Legs up must lead to Arms")
	assert(arms_btn.get_node(arms_btn.focus_neighbor_top) == body_btn, "Arms up must lead to Body")

	# Verify broken part is disabled and skipped by circular chain
	modular_en.get_part(PartData.PartSlot.ARMS).current_hp = 0
	assert(modular_en.get_part(PartData.PartSlot.ARMS).is_broken())
	combat_test._on_skill_chosen(test_sk)
	await get_tree().process_frame

	var body_btn2: Button = null
	var arms_btn2: Button = null
	var legs_btn2: Button = null
	for child2: Node in combat_test._target_box.get_children():
		if child2 is Button:
			var btn2: Button = child2 as Button
			if "КОРПУС" in btn2.text.to_upper():
				body_btn2 = btn2
			elif "ОРУЖИЕ" in btn2.text.to_upper():
				arms_btn2 = btn2
			elif "ШАССИ" in btn2.text.to_upper():
				legs_btn2 = btn2

	assert(arms_btn2 != null and arms_btn2.disabled, "Broken arms part button must be disabled")
	assert(body_btn2 != null and legs_btn2 != null)
	assert(body_btn2.get_node(body_btn2.focus_neighbor_bottom) == legs_btn2, "Body down must skip broken Arms and lead directly to Legs")

	# Test Joypad B button cancel returning to action box
	var b_ev: InputEventJoypadButton = InputEventJoypadButton.new()
	b_ev.button_index = JOY_BUTTON_B
	b_ev.pressed = true
	combat_test._unhandled_input(b_ev)
	await get_tree().process_frame
	assert(combat_test._action_box.visible and not combat_test._target_box.visible, "Joypad B must return to action menu")

	# Test Elite + Regular Mob targeting (No black menu, both targets selectable)
	var reg_ed: EnemyData = DataCatalog.get_enemy("drone_scout")
	if reg_ed == null:
		var sec1_regs: Array[EnemyData] = DataCatalog.get_enemies_for_sector(1, false, false)
		assert(not sec1_regs.is_empty())
		reg_ed = sec1_regs[0]
	var reg_en: EnemyInstance = EnemyInstance.new(reg_ed)
	var modular_en3: EnemyInstance = EnemyInstance.new(modular_ed)
	combat_test._enemies = [modular_en3, reg_en]
	combat_test._turn_queue = [
		{"is_player": true, "index": 0, "score": 20},
		{"is_player": false, "index": 0, "score": 15},
		{"is_player": false, "index": 1, "score": 10}
	]
	combat_test._turn_cursor = 0
	combat_test._on_skill_chosen(test_sk)
	await get_tree().process_frame

	assert(combat_test._target_box.visible, "Target box must be visible")
	var elite_part_count: int = 0
	var mob_btn_found: bool = false
	for ch_e: Node in combat_test._target_box.get_children():
		if ch_e is Button:
			var bt: Button = ch_e as Button
			var btxt: String = bt.text.to_upper()
			if "КОРПУС" in btxt or "ОРУЖИЕ" in btxt or "ШАССИ" in btxt:
				elite_part_count += 1
			elif reg_ed.enemy_name.to_upper() in btxt:
				mob_btn_found = true

	assert(elite_part_count >= 3, "Elite parts must all be present when targeting elite + mob")
	assert(mob_btn_found, "Regular mob button must be present alongside elite parts")

	combat_test.queue_free()
	await get_tree().process_frame

	# 24.7 Mid-Battle Dialogue & Hound Question Gamepad Navigation
	var mid_dlg: MidBattleDialogueOverlay = MidBattleDialogueOverlay.new()
	add_child(mid_dlg)
	mid_dlg.setup_timeline("res://data/dialogues/timeline_first_fusion.dtl")
	await get_tree().process_frame

	mid_dlg._line_cursor = mid_dlg._lines.size() - 1
	mid_dlg._render_dialogue_state()
	await get_tree().process_frame

	var choice_btns: Array[Button] = []
	for ch_d: Node in mid_dlg._choices_box.get_children():
		if ch_d is Button:
			choice_btns.append(ch_d as Button)

	assert(choice_btns.size() >= 2, "Hound question must have at least 2 choice buttons")
	assert(choice_btns[0].has_theme_stylebox_override("focus"), "Choice button must have high-contrast focus stylebox")
	assert(choice_btns[0].get_node(choice_btns[0].focus_neighbor_bottom) == choice_btns[1], "Down on choice 0 must lead to choice 1")
	assert(choice_btns[1].get_node(choice_btns[1].focus_neighbor_top) == choice_btns[0], "Up on choice 1 must lead to choice 0")

	mid_dlg.get_viewport().gui_release_focus()
	assert(mid_dlg.get_viewport().gui_get_focus_owner() == null)
	var dlg_nav: InputEventJoypadMotion = InputEventJoypadMotion.new()
	dlg_nav.axis = JOY_AXIS_LEFT_Y
	dlg_nav.axis_value = 0.7
	mid_dlg._unhandled_input(dlg_nav)
	await get_tree().process_frame
	assert(mid_dlg.get_viewport().gui_get_focus_owner() != null, "Joypad navigation must reclaim focus on dialogue choices")

	choice_btns[0].grab_focus()
	var choice_advanced: bool = mid_dlg.advance()
	assert(choice_advanced, "Advance on focused choice button must select that choice")

	mid_dlg.close_dialogue()
	await get_tree().process_frame

	# 24.8 Event Scene Gamepad Choice Navigation
	var ev_scene: EventScene = (load("res://src/event/event_scene.tscn") as PackedScene).instantiate() as EventScene
	add_child(ev_scene)
	ev_scene.setup_event({"timeline": "res://data/dialogues/event_overloaded_core.dtl"})
	await get_tree().process_frame

	ev_scene._line_cursor = ev_scene._lines.size() - 1
	ev_scene._render_dialogue_state()
	await get_tree().process_frame

	var ev_choice_btns: Array[Button] = []
	for ch_ev: Node in ev_scene._choices_box.get_children():
		if ch_ev is Button:
			ev_choice_btns.append(ch_ev as Button)

	assert(ev_choice_btns.size() >= 2, "Event must display choice buttons")
	assert(ev_choice_btns[0].has_theme_stylebox_override("focus"), "Event choice button must have high-contrast focus stylebox")
	assert(ev_choice_btns[0].get_node(ev_choice_btns[0].focus_neighbor_bottom) == ev_choice_btns[1], "Down on event choice 0 must lead to choice 1")

	ev_choice_btns[1].grab_focus()
	var ev_advanced: bool = ev_scene._advance_dialogue_or_continue()
	assert(ev_advanced, "Advance on focused event choice button must activate that choice")

	ev_scene.queue_free()
	await get_tree().process_frame

	# 24.9 Garage Parts List Gamepad Navigation & Scrolling
	var garage_test: GarageScene = (load("res://src/garage/garage_scene.tscn") as PackedScene).instantiate() as GarageScene
	SaveManager.spare_parts_inventory = [
		{"part_id": "titan_body", "current_hp": 80},
		{"part_id": "titan_arms", "current_hp": 60},
		{"part_id": "titan_legs", "current_hp": 50},
		{"part_id": "titan_body", "current_hp": 80},
		{"part_id": "titan_arms", "current_hp": 60},
		{"part_id": "titan_legs", "current_hp": 50},
		{"part_id": "titan_body", "current_hp": 80},
		{"part_id": "titan_arms", "current_hp": 60},
		{"part_id": "titan_legs", "current_hp": 50}
	]
	add_child(garage_test)
	await get_tree().process_frame

	assert(garage_test._right_scroll != null, "Garage must have ScrollContainer for spare parts")
	var garage_eq_btns: Array[Button] = []
	for inv_c: Node in garage_test._inventory_box.get_children():
		if inv_c is VBoxContainer:
			for sub_b: Node in inv_c.get_children():
				if sub_b is Button:
					garage_eq_btns.append(sub_b as Button)

	assert(garage_eq_btns.size() >= 3, "Garage must have equip buttons for all inventory items")
	assert(garage_eq_btns[0].has_theme_stylebox_override("focus"), "Equip button must have high-contrast focus stylebox")
	assert(garage_eq_btns[0].get_node(garage_eq_btns[0].focus_neighbor_bottom) == garage_eq_btns[1], "Down on part 0 must lead to part 1")
	assert(garage_eq_btns[1].get_node(garage_eq_btns[1].focus_neighbor_bottom) == garage_eq_btns[2], "Down on part 1 must lead to part 2")

	var r_stick: InputEventJoypadMotion = InputEventJoypadMotion.new()
	r_stick.axis = JOY_AXIS_RIGHT_Y
	r_stick.axis_value = 1.0
	garage_test._unhandled_input(r_stick)
	assert(garage_test.get_viewport().is_input_handled(), "Right analog stick motion must be handled by garage scroll")

	var initial_cat_idx: int = garage_test._selected_cat_idx
	var rb_ev: InputEventJoypadButton = InputEventJoypadButton.new()
	rb_ev.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb_ev.pressed = true
	garage_test._unhandled_input(rb_ev)
	assert(garage_test._selected_cat_idx != initial_cat_idx or SaveManager.party.size() <= 1, "RB must cycle selected cat in garage")

	garage_test.queue_free()
	await get_tree().process_frame

	# 24.10 GameSettings Touch Controls Persistence
	SaveManager.settings.touch_controls_enabled = false
	SaveManager.settings.save_to_disk(SaveManager.SETTINGS_PATH)
	SaveManager.settings.load_from_disk(SaveManager.SETTINGS_PATH)
	assert(not SaveManager.settings.touch_controls_enabled, "touch_controls_enabled false must persist to settings.cfg")
	SaveManager.settings.touch_controls_enabled = true
	SaveManager.settings.save_to_disk(SaveManager.SETTINGS_PATH)

	# 24.11 MapScene Centering on Selectable Path & Gamepad Scrolling
	SaveManager.start_new_run(555666)
	var map_test: MapScene = map_packed.instantiate() as MapScene
	add_child(map_test)
	await get_tree().process_frame

	assert(map_test._scroll != null, "MapScene must have a ScrollContainer")
	assert(map_test._selectable_buttons.size() >= 1, "MapScene must have at least 1 selectable button at start")
	assert(map_test._selectable_buttons[0].has_theme_stylebox_override("focus"), "Selectable map node button must have high-contrast focus stylebox")
	assert(map_test._selectable_buttons[0].has_focus(), "First selectable map node must automatically receive focus on map open")

	# Test right analog stick horizontal scroll
	var map_initial_scroll: int = map_test._scroll.scroll_horizontal
	var r_stick_map: InputEventJoypadMotion = InputEventJoypadMotion.new()
	r_stick_map.axis = JOY_AXIS_RIGHT_X
	r_stick_map.axis_value = 1.0
	map_test._unhandled_input(r_stick_map)
	assert(map_test._scroll.scroll_horizontal > map_initial_scroll, "Right analog stick right must scroll map to the right")

	# Test RB bumper page scroll
	var before_rb: int = map_test._scroll.scroll_horizontal
	var rb_map: InputEventJoypadButton = InputEventJoypadButton.new()
	rb_map.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb_map.pressed = true
	map_test._unhandled_input(rb_map)
	assert(map_test._scroll.scroll_horizontal > before_rb, "RB button must scroll map to the right")

	# Test [Y] button re-center on selectable path
	var y_map: InputEventJoypadButton = InputEventJoypadButton.new()
	y_map.button_index = JOY_BUTTON_Y
	y_map.pressed = true
	map_test._unhandled_input(y_map)
	assert(map_test._scroll.scroll_horizontal == map_initial_scroll or map_test._scroll_tween != null, "Y button must re-center on selectable path")

	# Test centering on a middle floor
	for n_map: Dictionary in SaveManager.map_graph:
		if int(n_map.get("floor", 0)) == 5:
			SaveManager.current_node_id = int(n_map.get("id", -1))
			SaveManager.current_floor = 5
			if not SaveManager.completed_node_ids.has(SaveManager.current_node_id):
				SaveManager.completed_node_ids.append(SaveManager.current_node_id)
			break
	map_test._populate_map_nodes()
	assert(map_test._scroll.scroll_horizontal > 0, "MapScene on floor 5/6 must be centered with scroll_horizontal > 0")

	map_test.queue_free()
	await get_tree().process_frame

	print("[24] Issue #45: Gamepad & Mobile Touch support in Dodge Box, Combat & Map verified OK")

	# --- [25] VERIFYING ISSUE #48: MOBILE MENU BUTTON, FONT GLYPHS & DEV MENU CHECK TOGGLE ---
	print("\n--- [25] VERIFYING ISSUE #48: MOBILE MENU BUTTON, FONT GLYPHS & DEV MENU CHECK TOGGLE ---")

	# 25.1 Verify on-screen Menu button opens PauseMenu via EventBus.pause_requested
	var root_48: SceneManager = SceneManager.new()
	add_child(root_48)
	await get_tree().process_frame

	root_48.change_scene(&"BATTLE", {"is_boss": false, "sector": 1})
	await get_tree().process_frame

	assert(root_48._pause_menu != null, "SceneManager must own PauseMenu")
	assert(not root_48._pause_menu.is_open, "PauseMenu must initially be closed in BATTLE")

	# Emit pause_requested directly (as the on-screen Menu button does on mobile click)
	EventBus.pause_requested.emit()
	await get_tree().process_frame
	assert(root_48._pause_menu.is_open and get_tree().paused, "Clicking on-screen Menu button must open PauseMenu in BATTLE")

	# Clicking again closes it
	EventBus.pause_requested.emit()
	await get_tree().process_frame
	assert(not root_48._pause_menu.is_open and not get_tree().paused, "Clicking Menu button again must close PauseMenu")

	# Test in MAP
	root_48.change_scene(&"MAP", {})
	await get_tree().process_frame
	EventBus.pause_requested.emit()
	await get_tree().process_frame
	assert(root_48._pause_menu.is_open and get_tree().paused, "Clicking Menu button must open PauseMenu in MAP")
	EventBus.pause_requested.emit()
	await get_tree().process_frame
	assert(not root_48._pause_menu.is_open, "Clicking Menu button again must close PauseMenu in MAP")

	# Test in GARAGE
	root_48.change_scene(&"GARAGE", {})
	await get_tree().process_frame
	EventBus.pause_requested.emit()
	await get_tree().process_frame
	assert(root_48._pause_menu.is_open and get_tree().paused, "Clicking Menu button must open PauseMenu in GARAGE")
	root_48._pause_menu.close()

	# 25.2 Verify Dev Menu hidden by default & toggled via CheckButton
	SaveManager.settings.set_dev_menu_enabled(false)
	await get_tree().process_frame

	var map_48: MapScene = MapScene.new()
	add_child(map_48)
	await get_tree().process_frame

	assert(map_48._dev_menu_bar != null and not map_48._dev_menu_bar.visible, "DevMenuBar must be hidden by default in MapScene")
	assert(map_48._fast_boss_btn != null and not map_48._fast_boss_btn.visible, "Fast boss button must be hidden by default in MapScene")

	var combat_48: CombatArena = CombatArena.new()
	add_child(combat_48)
	combat_48.setup_battle({"is_boss": false, "sector": 1})
	await get_tree().process_frame

	assert(combat_48._dev_boss_btn != null and not combat_48._dev_boss_btn.visible, "DEV: К БОССУ must be hidden by default in CombatArena")
	assert(combat_48._dev_win_btn != null and not combat_48._dev_win_btn.visible, "DEV: ПОБЕДА must be hidden by default in CombatArena")

	# Enable Dev Menu via setting / check button
	SaveManager.settings.set_dev_menu_enabled(true)
	await get_tree().process_frame

	assert(map_48._dev_menu_bar.visible, "DevMenuBar must become visible when dev_menu_enabled is true")
	assert(map_48._fast_boss_btn.visible, "Fast boss button must become visible when dev_menu_enabled is true")
	assert(combat_48._dev_boss_btn.visible, "DEV: К БОССУ must become visible when dev_menu_enabled is true")
	assert(combat_48._dev_win_btn.visible, "DEV: ПОБЕДА must become visible when dev_menu_enabled is true")

	# Verify CheckButton in SettingsPanel
	var sp_48: SettingsPanel = SettingsPanel.new()
	add_child(sp_48)
	sp_48.open_panel()
	assert(sp_48._dev_menu_check != null and sp_48._dev_menu_check.button_pressed, "SettingsPanel dev check button must reflect enabled state")
	sp_48.close_panel()
	sp_48.queue_free()

	# Re-hide Dev Menu
	SaveManager.settings.set_dev_menu_enabled(false)
	await get_tree().process_frame
	assert(not map_48._dev_menu_bar.visible, "DevMenuBar must hide when dev_menu_enabled is toggled off")
	assert(not combat_48._dev_boss_btn.visible, "DEV: К БОССУ must hide when dev_menu_enabled is toggled off")

	map_48.queue_free()
	combat_48.queue_free()
	root_48.queue_free()
	await get_tree().process_frame

	# 25.3 Verify Gamepad Controls (All device IDs, JOY_BUTTON_START, JOY_BUTTON_A, JOY_BUTTON_B, HUB pause)
	# 25.3.1 Ensure InputMap actions match events regardless of joypad device ID (device 0, 1, 2)
	for dev_id: int in [0, 1, 2]:
		var test_start: InputEventJoypadButton = InputEventJoypadButton.new()
		test_start.button_index = JOY_BUTTON_START
		test_start.pressed = true
		test_start.device = dev_id
		assert(InputMap.event_is_action(test_start, &"pause"), "pause action must match JOY_BUTTON_START from device " + str(dev_id))

		var test_back: InputEventJoypadButton = InputEventJoypadButton.new()
		test_back.button_index = JOY_BUTTON_BACK
		test_back.pressed = true
		test_back.device = dev_id
		assert(InputMap.event_is_action(test_back, &"pause"), "pause action must match JOY_BUTTON_BACK from device " + str(dev_id))

		var test_a: InputEventJoypadButton = InputEventJoypadButton.new()
		test_a.button_index = JOY_BUTTON_A
		test_a.pressed = true
		test_a.device = dev_id
		assert(InputMap.event_is_action(test_a, &"ui_accept"), "ui_accept action must match JOY_BUTTON_A from device " + str(dev_id))
		assert(InputMap.event_is_action(test_a, &"ui_select"), "ui_select action must match JOY_BUTTON_A from device " + str(dev_id))

		var test_b: InputEventJoypadButton = InputEventJoypadButton.new()
		test_b.button_index = JOY_BUTTON_B
		test_b.pressed = true
		test_b.device = dev_id
		assert(InputMap.event_is_action(test_b, &"ui_cancel"), "ui_cancel action must match JOY_BUTTON_B from device " + str(dev_id))

	# 25.3.2 Test opening PauseMenu with Gamepad START in HUB, BATTLE, MAP, GARAGE
	var root_joy: SceneManager = SceneManager.new()
	add_child(root_joy)
	await get_tree().process_frame

	# Test in HUB: START button opens SettingsPanel
	root_joy.change_scene(&"HUB", {})
	await get_tree().process_frame
	assert(not root_joy._pause_menu.allowed, "PauseMenu must remain disallowed in HUB per ADR-001")
	var hub_scene: HubScene = root_joy._current_scene as HubScene
	assert(hub_scene != null, "Current scene must be HubScene")
	var joy_start_ev: InputEventJoypadButton = InputEventJoypadButton.new()
	joy_start_ev.button_index = JOY_BUTTON_START
	joy_start_ev.pressed = true
	joy_start_ev.device = 1
	hub_scene._unhandled_input(joy_start_ev)
	await get_tree().process_frame
	assert(hub_scene._settings_panel != null and hub_scene._settings_panel.visible, "Gamepad START on device 1 must open SettingsPanel in HUB")

	# Test closing SettingsPanel with Gamepad B in HUB
	var joy_b_ev: InputEventJoypadButton = InputEventJoypadButton.new()
	joy_b_ev.button_index = JOY_BUTTON_B
	joy_b_ev.pressed = true
	joy_b_ev.device = 1
	hub_scene._settings_panel._unhandled_input(joy_b_ev)
	await get_tree().process_frame
	assert(not hub_scene._settings_panel.visible, "Gamepad B must close SettingsPanel in HUB")

	# Test opening PauseMenu with Gamepad START in BATTLE
	root_joy.change_scene(&"BATTLE", {"is_boss": false, "sector": 1})
	await get_tree().process_frame
	assert(root_joy._pause_menu.allowed, "PauseMenu must be allowed in BATTLE")
	root_joy._pause_menu._input(joy_start_ev)
	await get_tree().process_frame
	assert(root_joy._pause_menu.is_open and get_tree().paused, "Gamepad START on device 1 must open PauseMenu in BATTLE")

	# Test closing PauseMenu with Gamepad B
	root_joy._pause_menu._input(joy_b_ev)
	await get_tree().process_frame
	assert(not root_joy._pause_menu.is_open and not get_tree().paused, "Gamepad B on device 1 must close PauseMenu")

	# Test opening PauseMenu with Gamepad BACK in MAP
	root_joy.change_scene(&"MAP", {})
	await get_tree().process_frame
	var joy_back_ev: InputEventJoypadButton = InputEventJoypadButton.new()
	joy_back_ev.button_index = JOY_BUTTON_BACK
	joy_back_ev.pressed = true
	joy_back_ev.device = 2
	root_joy._pause_menu._input(joy_back_ev)
	await get_tree().process_frame
	assert(root_joy._pause_menu.is_open and get_tree().paused, "Gamepad BACK on device 2 must open PauseMenu in MAP")
	root_joy._pause_menu.close()

	# 25.3.3 Verify SettingsPanel closing with Gamepad B
	var sp_joy: SettingsPanel = SettingsPanel.new()
	add_child(sp_joy)
	sp_joy.open_panel()
	assert(sp_joy.visible, "SettingsPanel must be open")
	sp_joy._unhandled_input(joy_b_ev)
	assert(not sp_joy.visible, "Gamepad B must close SettingsPanel")
	sp_joy.queue_free()

	root_joy.queue_free()
	await get_tree().process_frame

	# 25.4 Verify font glyphs (DodgeArena D-Pad and UI buttons)
	var da_48: DodgeArena = DodgeArena.new()
	add_child(da_48)
	await get_tree().process_frame
	assert(da_48._touch_btn_left.text == "◀", "DodgeArena left touch button must use font-supported '◀'")
	assert(da_48._touch_btn_right.text == "▶", "DodgeArena right touch button must use font-supported '▶'")
	assert(da_48._touch_btn_up.text == "▲", "DodgeArena up touch button must use font-supported '▲'")
	assert(da_48._touch_btn_down.text == "▼", "DodgeArena down touch button must use font-supported '▼'")
	da_48.queue_free()
	await get_tree().process_frame

	print("[25] Issue #48: Mobile menu button, font glyphs & dev menu check toggle verified OK")

	# --- [26] VERIFYING ISSUE #51: 7 NEW PLOT CUTSCENE VIDEOS ---
	print("\n--- [26] VERIFYING ISSUE #51: 7 NEW PLOT CUTSCENE VIDEOS ---")

	# 26.1 All 7 converted .ogv assets must exist and load cleanly as VideoStream
	var issue_51_videos: Array[String] = [
		"res://assets/videos/1-1-start.ogv",
		"res://assets/videos/1-fb-taubadur-win.ogv",
		"res://assets/videos/2-3a-press-boss-win.ogv",
		"res://assets/videos/2-4-trubadur-win.ogv",
		"res://assets/videos/3-2a-atamansha-boss-win.ogv",
		"res://assets/videos/5-4-tubadur-win.ogv",
		"res://assets/videos/6-2-fake-boss-monster.ogv"
	]
	for v_path: String in issue_51_videos:
		assert(ResourceLoader.exists(v_path), "Cutscene video must exist: " + v_path)
		var v_stream: VideoStream = ResourceLoader.load(v_path) as VideoStream
		assert(v_stream != null, "Cutscene video must load as VideoStream: " + v_path)

	var cap_scene_51: Array[StringName] = [&""]
	var cap_payload_51: Array[Dictionary] = [{}]
	var on_sc_51: Callable = func(sn: StringName, sp: Dictionary) -> void:
		cap_scene_51[0] = sn
		cap_payload_51[0] = sp
	EventBus.request_scene_change.connect(on_sc_51)

	# 26.2 Prologue (HubScene -> 1-1-cat-start.jpg -> 1-1-start.ogv -> story_intro_cat.dtl)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT)
	SaveManager.start_new_run()
	var hub_51_packed: PackedScene = load("res://src/hub/hub_scene.tscn") as PackedScene
	var hub_51: HubScene = hub_51_packed.instantiate() as HubScene
	add_child(hub_51)
	await get_tree().process_frame
	hub_51._new_run_btn.pressed.emit()
	await get_tree().process_frame
	assert(cap_scene_51[0] == &"VIDEO", "Prologue must start with VIDEO scene")
	assert(String(cap_payload_51[0].get("image_path", "")) == "res://assets/photos/1-1-cat-start.jpg", "Prologue must show 1-1-cat-start.jpg first")
	assert(cap_payload_51[0].get("next_scene", &"") == &"VIDEO", "1-1-cat-start.jpg must chain to 1-1-start.ogv VIDEO")
	var prologue_vid_pl: Dictionary = cap_payload_51[0].get("next_payload", {}) as Dictionary
	assert(String(prologue_vid_pl.get("video_path", "")) == "res://assets/videos/1-1-start.ogv", "Prologue must play 1-1-start.ogv before text")
	assert(prologue_vid_pl.get("next_scene", &"") == &"EVENT", "1-1-start.ogv must chain to story_intro_cat EVENT")
	var prologue_dtl_pl: Dictionary = prologue_vid_pl.get("next_payload", {}) as Dictionary
	assert(String(prologue_dtl_pl.get("timeline", "")) == "res://data/dialogues/story_intro_cat.dtl", "Must launch story_intro_cat.dtl")
	hub_51.queue_free()
	await get_tree().process_frame

	# 26.3 Cycle 0 Solo Felix -> 1st Trubadur victory -> 1-fb-taubadur-win.ogv before scrap heap
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT)
	SaveManager.start_new_run()
	assert(SaveManager.party.size() == 1, "Cycle 0 solo run must have 1 member")
	var arena_51_packed: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var solo_arena_51: CombatArena = arena_51_packed.instantiate() as CombatArena
	solo_arena_51.setup_battle({"node_id": 91, "node_type": "BOSS", "boss_id": "boss_satellite", "biome_theme": "BLUE"})
	add_child(solo_arena_51)
	await get_tree().process_frame
	solo_arena_51._enemies[0].body_part.current_hp = 0
	solo_arena_51._handle_victory()
	solo_arena_51._end_btn.pressed.emit()
	await get_tree().process_frame
	var s0_ev: Dictionary = cap_payload_51[0].get("next_payload", {}) as Dictionary
	assert(String(s0_ev.get("timeline_name", "")) == "boss_postlude_sputnik_solo", "Solo Sputnik win must run boss_postlude_sputnik_solo")
	var s0_win_vid: Dictionary = s0_ev.get("next_payload", {}) as Dictionary
	assert(String(s0_win_vid.get("video_path", "")) == "res://assets/videos/1-fb-taubadur-win.ogv", "Must play 1-fb-taubadur-win.ogv after 1st Trubadur win")
	var s0_scrap_pic: Dictionary = s0_win_vid.get("next_payload", {}) as Dictionary
	assert(String(s0_scrap_pic.get("image_path", "")) == "res://assets/photos/2-1-cat-and-hound-together.jpg", "Must show scrap heap wakeup after 1-fb-taubadur-win.ogv")
	solo_arena_51.queue_free()
	await get_tree().process_frame

	# 26.4 Press Boss victory -> 2-3a-press-boss-win.ogv -> rescue MULE -> Trio Trubadur cutscene (2-4-trubadur-win.ogv) -> Sector 2 MAP (no repeat Sputnik battle!)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_1_DUO)
	SaveManager.start_new_run()
	var press_arena_51: CombatArena = arena_51_packed.instantiate() as CombatArena
	press_arena_51.setup_battle({"node_id": 92, "node_type": "BOSS", "boss_id": "boss_press", "biome_theme": "YELLOW"})
	add_child(press_arena_51)
	await get_tree().process_frame
	press_arena_51._enemies[0].body_part.current_hp = 0
	press_arena_51._handle_victory()
	press_arena_51._end_btn.pressed.emit()
	await get_tree().process_frame
	assert(cap_scene_51[0] == &"VIDEO", "Press defeat must emit VIDEO")
	assert(String(cap_payload_51[0].get("video_path", "")) == "res://assets/videos/2-3a-press-boss-win.ogv", "Must play 2-3a-press-boss-win.ogv after defeating Press")
	var press_rescue_ev: Dictionary = cap_payload_51[0].get("next_payload", {}) as Dictionary
	assert(String(press_rescue_ev.get("timeline_name", "")) == "dialogic_rescue_mule", "Press defeat must chain to dialogic_rescue_mule")
	var trio_intro_pic: Dictionary = press_rescue_ev.get("next_payload", {}) as Dictionary
	assert(String(trio_intro_pic.get("image_path", "")) == "res://assets/photos/5-1-trubadur-full.jpg", "Mule rescue must show 5-1-trubadur-full.jpg")
	var trio_post_ev: Dictionary = trio_intro_pic.get("next_payload", {}) as Dictionary
	assert(String(trio_post_ev.get("timeline_name", "")) == "boss_postlude_trubadur_trio", "Must run boss_postlude_trubadur_trio without repeat boss battle")
	var trio_win_vid: Dictionary = trio_post_ev.get("next_payload", {}) as Dictionary
	assert(String(trio_win_vid.get("video_path", "")) == "res://assets/videos/2-4-trubadur-win.ogv", "Must play 2-4-trubadur-win.ogv after Trio Trubadur cutscene")
	var trio_next_ev: Dictionary = trio_win_vid.get("next_payload", {}) as Dictionary
	assert(String(trio_next_ev.get("timeline_name", "")) == "story_intro_trio", "Must play story_intro_trio")
	assert(String(trio_next_ev.get("action_on_complete", "")) == "advance_sector", "Must advance to Sector 2 after story_intro_trio")
	assert(trio_next_ev.get("next_scene", &"") == &"MAP", "Must route to Sector 2 MAP")
	press_arena_51.queue_free()
	await get_tree().process_frame

	# 26.5 Atamansha Boss victory -> 3-2a-atamansha-boss-win.ogv -> rescue COCK -> shortened Sector 3 MAP
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_2_TRIO)
	SaveManager.start_new_run()
	SaveManager.current_sector = 2
	var atamansha_arena_51: CombatArena = arena_51_packed.instantiate() as CombatArena
	atamansha_arena_51.setup_battle({"node_id": 94, "node_type": "BOSS", "boss_id": "boss_atamansha", "biome_theme": "PURPLE"})
	add_child(atamansha_arena_51)
	await get_tree().process_frame
	atamansha_arena_51._enemies[0].body_part.current_hp = 0
	atamansha_arena_51._handle_victory()
	atamansha_arena_51._end_btn.pressed.emit()
	await get_tree().process_frame
	assert(cap_scene_51[0] == &"VIDEO", "Atamansha defeat must emit VIDEO")
	assert(String(cap_payload_51[0].get("video_path", "")) == "res://assets/videos/3-2a-atamansha-boss-win.ogv", "Must play 3-2a-atamansha-boss-win.ogv after defeating Atamansha")
	var cock_rescue_ev: Dictionary = cap_payload_51[0].get("next_payload", {}) as Dictionary
	assert(String(cock_rescue_ev.get("timeline_name", "")) == "dialogic_rescue_cock", "Atamansha defeat must chain to dialogic_rescue_cock")
	assert(String(cock_rescue_ev.get("action_on_complete", "")) == "advance_sector", "Must advance to Sector 3 after rescuing COCK")
	assert(cock_rescue_ev.get("next_scene", &"") == &"MAP", "Must route to Sector 3 MAP (not skip directly to BATTLE)")
	atamansha_arena_51.queue_free()
	await get_tree().process_frame

	EventBus.request_scene_change.disconnect(on_sc_51)

	# 26.7 Inline monster transformation video (6-2-fake-boss-monster.ogv) in EventScene & EpilogueScene
	var ev_51_packed: PackedScene = load("res://src/event/event_scene.tscn") as PackedScene
	var ev_51: EventScene = ev_51_packed.instantiate() as EventScene
	ev_51.setup_event({"timeline": "res://data/dialogues/boss_postlude_sector3.dtl"})
	add_child(ev_51)
	await get_tree().process_frame
	assert(ev_51.last_video_played == "", "Line 0 must not play monster video yet")
	ev_51._line_cursor = 1
	ev_51._render_dialogue_state()
	await get_tree().process_frame
	assert(ev_51.last_video_played == "res://assets/videos/6-2-fake-boss-monster.ogv", "EventScene must play 6-2-fake-boss-monster.ogv before transforming into monster")
	ev_51.queue_free()
	await get_tree().process_frame

	var ep_51_packed: PackedScene = load("res://src/epilogue/epilogue_scene.tscn") as PackedScene
	var ep_51: EpilogueScene = ep_51_packed.instantiate() as EpilogueScene
	ep_51.setup_epilogue({"act": 1})
	add_child(ep_51)
	await get_tree().process_frame
	assert(ep_51.last_video_played == "", "Act 1 line 0 must not play monster video yet")
	ep_51._line_cursor = 3
	ep_51._render_act1_dialogue()
	await get_tree().process_frame
	assert(ep_51.last_video_played == "res://assets/videos/6-2-fake-boss-monster.ogv", "EpilogueScene Act 1 must play 6-2-fake-boss-monster.ogv before monster line")
	ep_51.queue_free()
	await get_tree().process_frame

	# 26.8 VideoPlayerScene .mp4 -> .ogv resolution & overlay_mode self-cleanup
	var vp_51: VideoPlayerScene = VideoPlayerScene.new()
	var vp_finished: Array[bool] = [false]
	vp_51.media_finished.connect(func() -> void:
		vp_finished[0] = true
	)
	add_child(vp_51)
	vp_51.setup_video({"video_path": "res://assets/videos/1-1-start.mp4", "overlay_mode": true})
	await get_tree().process_frame
	assert(vp_finished[0], "VideoPlayerScene overlay_mode must emit media_finished and self-close")

	print("[26] Issue #51: All 7 plot cutscene videos verified OK")

	# 27. Verify T-13: Test Save Isolation & DtlTimelineParser
	assert(SaveManager.META_SAVE_PATH == SaveManager.TEST_META_SAVE_PATH, "Test suite must isolate META_SAVE_PATH from real user saves")
	assert(SaveManager.RUN_SAVE_PATH == SaveManager.TEST_RUN_SAVE_PATH, "Test suite must isolate RUN_SAVE_PATH from real user saves")
	assert(SaveManager.SETTINGS_PATH == SaveManager.TEST_SETTINGS_PATH, "Test suite must isolate SETTINGS_PATH from real user saves")
	var parsed_dtl: Dictionary = DtlTimelineParser.parse_timeline("timeline_first_fusion", "", false)
	assert(bool(parsed_dtl.get("found", false)), "DtlTimelineParser must resolve short timeline name")
	assert((parsed_dtl["lines"] as Array).size() >= 3 and (parsed_dtl["choices"] as Array).size() >= 2, "DtlTimelineParser must extract lines and choices")
	print("[27] T-13: Save path isolation & shared DtlTimelineParser verified OK")

	# 28. Verify Issue #60: Multi-layer Biome Backgrounds, Parallax & Pause-Safe Particles
	var biome_ids_60: Array[StringName] = [
		BiomeBackground.BIOME_SECTOR_1,
		BiomeBackground.BIOME_SECTOR_2,
		BiomeBackground.BIOME_SECTOR_3,
		BiomeBackground.BIOME_SECTOR_4,
		BiomeBackground.BIOME_HUB
	]
	var full_layer_suffixes: Array[String] = ["", "_sky", "_clouds", "_city", "_ground"]
	for b_id: StringName in biome_ids_60:
		for sfx: String in full_layer_suffixes:
			var l_path: String = "res://assets/sprites/backgrounds/bg_" + String(b_id) + sfx + ".png"
			assert(ResourceLoader.exists(l_path), "Background layer asset missing: " + l_path)
			var l_tex: Texture2D = ResourceLoader.load(l_path) as Texture2D
			assert(l_tex != null, "Failed to load background texture: " + l_path)
			assert(l_tex.get_width() == 640 and l_tex.get_height() == 360, "Background layer must be 640x360: " + l_path)
		var t_path: String = "res://assets/sprites/backgrounds/bg_" + String(b_id) + "_tower.png"
		assert(ResourceLoader.exists(t_path), "Background tower asset missing: " + t_path)
		var t_tex: Texture2D = ResourceLoader.load(t_path) as Texture2D
		assert(t_tex != null and t_tex.get_width() == 160 and t_tex.get_height() == 120, "Tower layer must be 160x120: " + t_path)

	var bg_packed: PackedScene = load("res://src/core/biome_background.tscn") as PackedScene
	assert(bg_packed != null, "biome_background.tscn must be loadable")
	var bg_ctrl: BiomeBackground = bg_packed.instantiate() as BiomeBackground
	add_child(bg_ctrl)
	await get_tree().process_frame

	for b_id2: StringName in biome_ids_60:
		bg_ctrl.setup_biome(b_id2)
		assert(bg_ctrl.get_biome_id() == b_id2, "BiomeBackground must track active biome id: " + String(b_id2))
		var p_list: Array[CPUParticles2D] = bg_ctrl.get_particle_nodes()
		assert(p_list.size() >= 2, "Biome must spawn at least 2 CPUParticles2D emitters: " + String(b_id2))
		for p_node: CPUParticles2D in p_list:
			assert(p_node.emitting, "Biome particle emitter must be emitting: " + p_node.name)
		assert(bg_ctrl.is_pause_safe(), "BiomeBackground and all particles must use PROCESS_MODE_PAUSABLE")

	bg_ctrl.set_parallax_offset(120.0)
	assert(not is_equal_approx(bg_ctrl._clouds_tile_a.position.x, bg_ctrl._city_tile_a.position.x), "Clouds and city must shift at distinct parallax depths")
	assert(not is_equal_approx(bg_ctrl._city_tile_a.position.x, bg_ctrl._ground_tile_a.position.x), "City and ground must shift at distinct parallax depths")

	# Live pause-safety test on BiomeBackground & its CPUParticles2D
	for _f1: int in range(3):
		await get_tree().process_frame
	assert(bg_ctrl.get_anim_time() > 0.0, "BiomeBackground anim_time must advance while unpaused")
	for p_unpaused: CPUParticles2D in bg_ctrl.get_particle_nodes():
		assert(p_unpaused.can_process(), "Biome particles must process while unpaused")

	get_tree().paused = true
	var paused_anim_t: float = bg_ctrl.get_anim_time()
	var paused_cloud_x: float = bg_ctrl.get_cloud_scroll_x()
	for _f2: int in range(3):
		await get_tree().process_frame
	assert(is_equal_approx(bg_ctrl.get_anim_time(), paused_anim_t), "BiomeBackground anim_time must freeze when paused")
	assert(is_equal_approx(bg_ctrl.get_cloud_scroll_x(), paused_cloud_x), "BiomeBackground clouds must freeze when paused")
	assert(not bg_ctrl.can_process(), "BiomeBackground must stop processing when SceneTree is paused")
	for p_paused: CPUParticles2D in bg_ctrl.get_particle_nodes():
		assert(not p_paused.can_process(), "Biome particle must stop processing when SceneTree is paused")
		assert(p_paused.process_mode == Node.PROCESS_MODE_PAUSABLE, "Biome particle must have PROCESS_MODE_PAUSABLE")

	get_tree().paused = false
	for _f3: int in range(2):
		await get_tree().process_frame
	assert(bg_ctrl.can_process() and bg_ctrl.get_anim_time() > paused_anim_t, "BiomeBackground must resume after unpause")
	bg_ctrl.queue_free()
	await get_tree().process_frame

	# Verify scene integrations: CombatArena (sectors 1..4), HubScene, MapScene (sector 4 + parallax)
	assert(
		BiomeBackground.biome_id_for_sector(1, int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT)) == BiomeBackground.BIOME_SECTOR_3,
		"Prologue Sector 1 must resolve to BIOME_SECTOR_3 (Blue Spire)"
	)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_3_QUARTET)
	var combat_packed_60: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	for sec_idx: int in [1, 2, 3, 4]:
		SaveManager.start_new_run(1000 + sec_idx)
		SaveManager.current_sector = sec_idx
		var arena_60: CombatArena = combat_packed_60.instantiate() as CombatArena
		arena_60.setup_battle({"node_id": 10 + sec_idx, "node_type": "COMBAT"})
		add_child(arena_60)
		await get_tree().process_frame
		assert(arena_60._biome_bg != null and arena_60._biome_bg.get_biome_id() == BiomeBackground.biome_id_for_sector(sec_idx), "CombatArena must use matching sector BiomeBackground")
		assert(arena_60._biome_bg.is_pause_safe(), "CombatArena BiomeBackground must be pause-safe")
		assert(not arena_60._bg_rect.visible, "Non-final-boss CombatArena must display BiomeBackground instead of static photo overlay")
		arena_60.queue_free()
		await get_tree().process_frame

	var hub_packed_60: PackedScene = load("res://src/hub/hub_scene.tscn") as PackedScene
	var hub_60: HubScene = hub_packed_60.instantiate() as HubScene
	add_child(hub_60)
	await get_tree().process_frame
	assert(hub_60._biome_bg != null and hub_60._biome_bg.get_biome_id() == BiomeBackground.BIOME_HUB, "HubScene must use BIOME_HUB BiomeBackground")
	assert(hub_60._biome_bg.is_pause_safe(), "HubScene BiomeBackground must be pause-safe")
	hub_60.queue_free()
	await get_tree().process_frame

	SaveManager.start_new_run(606060)
	SaveManager.current_sector = 4
	SaveManager.map_graph = MapGenerator.generate_sector_dag(SaveManager.run_seed, 4)
	var map_packed_60: PackedScene = load("res://src/map/map_scene.tscn") as PackedScene
	var map_60: MapScene = map_packed_60.instantiate() as MapScene
	add_child(map_60)
	await get_tree().process_frame
	assert(map_60._biome_bg != null and map_60._biome_bg.get_biome_id() == BiomeBackground.BIOME_SECTOR_4, "MapScene must use sector 4 BiomeBackground")
	var pre_city_x: float = map_60._biome_bg._city_tile_a.position.x
	map_60._scroll_horizontal_by(180.0)
	assert(not is_equal_approx(map_60._biome_bg._city_tile_a.position.x, pre_city_x), "Scrolling MapScene must update BiomeBackground parallax")
	map_60.queue_free()
	await get_tree().process_frame

	print("[28] Issue #60: Multi-layer biome backgrounds, parallax & pause-safe particles verified OK")

	# 29. Verify Issue #61: 2D Shaders, CRT Overlay & Additive Glow
	print("\n--- [29] VERIFYING ISSUE #61: 2D SHADERS, CRT OVERLAY & ADDITIVE GLOW ---")

	var shader_paths_61: Array[String] = [
		ShaderLibrary.HIT_FLASH_SHADER_PATH,
		ShaderLibrary.OUTLINE_SHADER_PATH,
		ShaderLibrary.GLITCH_SHADER_PATH,
		ShaderLibrary.CRT_SHADER_PATH
	]
	for sp_61: String in shader_paths_61:
		assert(ResourceLoader.exists(sp_61), "Shader resource must exist: " + sp_61)
		var sh_res: Shader = ResourceLoader.load(sp_61) as Shader
		assert(sh_res != null and not sh_res.code.strip_edges().is_empty(), "Shader must load with non-empty code: " + sp_61)

	var glow_specs_61: Array[Dictionary] = [
		{"path": ShaderLibrary.GLOW_SMALL_TEX_PATH, "w": 16, "h": 16},
		{"path": ShaderLibrary.GLOW_ORB_TEX_PATH, "w": 32, "h": 32},
		{"path": ShaderLibrary.GLOW_BEAM_TEX_PATH, "w": 48, "h": 16},
		{"path": ShaderLibrary.GLOW_BEACON_TEX_PATH, "w": 64, "h": 64}
	]
	for gspec: Dictionary in glow_specs_61:
		var gp: String = String(gspec["path"])
		assert(ResourceLoader.exists(gp), "VFX glow texture must exist: " + gp)
		var gtex: Texture2D = ResourceLoader.load(gp) as Texture2D
		assert(gtex != null, "VFX glow texture must load: " + gp)
		assert(
			gtex.get_width() == int(gspec["w"]) and gtex.get_height() == int(gspec["h"]),
			"VFX glow texture dimensions mismatch for " + gp
		)
	var add_mat_61: CanvasItemMaterial = ShaderLibrary.get_additive_material()
	assert(add_mat_61 != null and add_mat_61.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, "Additive material must use BLEND_MODE_ADD")

	# 29.1 GameSettings & SettingsPanel CRT persistence
	var gs_default_61: GameSettings = GameSettings.new()
	assert(not gs_default_61.crt_overlay_enabled, "crt_overlay_enabled must default to false")
	var temp_crt_cfg: String = "user://verify_crt_settings.cfg"
	gs_default_61.set_crt_overlay_enabled(true)
	assert(gs_default_61.save_to_disk(temp_crt_cfg), "GameSettings must save crt_overlay_enabled")
	var gs_loaded_61: GameSettings = GameSettings.new()
	assert(gs_loaded_61.load_from_disk(temp_crt_cfg) and gs_loaded_61.crt_overlay_enabled, "GameSettings must load crt_overlay_enabled=true")
	if FileAccess.file_exists(temp_crt_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_crt_cfg))

	var prev_crt_state: bool = SaveManager.settings.crt_overlay_enabled
	SaveManager.settings.set_crt_overlay_enabled(false)
	var sp_61: SettingsPanel = SettingsPanel.new()
	add_child(sp_61)
	await get_tree().process_frame
	assert(sp_61._crt_overlay_check != null and not sp_61._crt_overlay_check.button_pressed, "SettingsPanel CRT checkbox must initialize to false")
	sp_61._crt_overlay_check.button_pressed = true
	await get_tree().process_frame
	assert(SaveManager.settings.crt_overlay_enabled, "Toggling SettingsPanel CRT checkbox must update GameSettings")
	sp_61.queue_free()
	await get_tree().process_frame

	# 29.2 SceneManager CrtOverlay live sync (including while paused)
	SaveManager.settings.set_crt_overlay_enabled(false)
	var root_61: SceneManager = SceneManager.new()
	add_child(root_61)
	await get_tree().process_frame
	assert(root_61._crt_overlay != null, "SceneManager must instantiate CrtOverlay")
	assert(root_61._crt_overlay.layer == 90, "CrtOverlay must render on layer 90")
	assert(root_61._crt_overlay.process_mode == Node.PROCESS_MODE_PAUSABLE, "CrtOverlay must use PROCESS_MODE_PAUSABLE")
	assert(root_61._crt_overlay._overlay_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CrtOverlayRect must ignore mouse input")
	assert(not root_61._crt_overlay.visible, "CrtOverlay must start hidden when disabled")

	get_tree().paused = true
	SaveManager.settings.set_crt_overlay_enabled(true)
	assert(root_61._crt_overlay.visible, "CrtOverlay must show live when enabled in settings even while paused")
	SaveManager.settings.set_crt_overlay_enabled(false)
	assert(not root_61._crt_overlay.visible, "CrtOverlay must hide live when disabled in settings")
	get_tree().paused = false
	root_61.queue_free()
	await get_tree().process_frame
	SaveManager.settings.set_crt_overlay_enabled(prev_crt_state)

	# 29.3 CombatArena: Outline, Hit-Flash, Glitch, Eye Glows & Additive Lasers
	SaveManager.start_new_run(616161)
	var combat_packed_61: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var arena_61: CombatArena = combat_packed_61.instantiate() as CombatArena
	arena_61.mid_battle_dialogue_enabled = false
	arena_61.setup_battle({"node_id": 61, "node_type": "BOSS", "boss_id": "boss_press", "biome_theme": "YELLOW"})
	add_child(arena_61)
	await get_tree().process_frame

	var active_cat_rig: Dictionary = arena_61._cat_rigs[arena_61._active_cat_index]
	var active_cat_body: Sprite2D = active_cat_rig["body_spr"] as Sprite2D
	assert(active_cat_body.material is ShaderMaterial and (active_cat_body.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "Active cat must show outline.gdshader during player turn")
	var cat_eye_glows_61: Array = active_cat_rig.get("eye_glows", []) as Array
	assert(not cat_eye_glows_61.is_empty() and (cat_eye_glows_61[0] as Sprite2D).material == add_mat_61, "Cat rigs must have BLEND_MODE_ADD eye glows")

	var boss_rig_61: Dictionary = arena_61._enemy_rigs[0]
	var boss_body_61: Sprite2D = boss_rig_61["body_spr"] as Sprite2D
	var boss_arms_61: Sprite2D = boss_rig_61["arms_spr"] as Sprite2D
	var boss_legs_61: Sprite2D = boss_rig_61["legs_spr"] as Sprite2D
	var boss_eye_glows_61: Array = boss_rig_61.get("eye_glows", []) as Array
	assert(not boss_eye_glows_61.is_empty() and (boss_eye_glows_61[0] as Sprite2D).material == add_mat_61, "Enemy/Boss rigs must have BLEND_MODE_ADD eye glows")

	arena_61._set_highlighted_target(0, int(PartData.PartSlot.ARMS))
	assert(boss_arms_61.material is ShaderMaterial and (boss_arms_61.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "Targeted ARMS must show outline.gdshader")
	assert(boss_body_61.material == null and boss_legs_61.material == null, "Non-targeted modular parts must not show outline.gdshader")

	arena_61._set_highlighted_target(0, int(PartData.PartSlot.LEGS))
	assert(boss_legs_61.material is ShaderMaterial and (boss_legs_61.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "Targeted LEGS must show outline.gdshader")
	assert(boss_arms_61.material == null, "Previously targeted ARMS outline must clear")
	arena_61._clear_highlighted_target()

	arena_61._play_rig_hurt(boss_rig_61, 5.0, PartData.PartSlot.BODY, true)
	assert(boss_body_61.material is ShaderMaterial and (boss_body_61.material as ShaderMaterial).shader == ShaderLibrary.get_hit_flash_shader(), "Crit hit must apply hit_flash.gdshader")
	var hf_mat: ShaderMaterial = boss_body_61.material as ShaderMaterial
	assert(float(hf_mat.get_shader_parameter(&"flash_amount")) > 0.5, "hit_flash flash_amount must start high")
	assert((hf_mat.get_shader_parameter(&"flash_color") as Color).g > 0.8, "Crit hit flash must use bright yellow/white tint")
	assert(boss_body_61.modulate.is_equal_approx(Color(1.0, 1.0, 1.0, 1.0)), "Hit flash must not rely on non-HDR modulate red tint")

	arena_61._activate_fusion_tier(CombatFusionController.FusionTier.ROBO_CATDOG)
	arena_61.apply_pyramid_damage(10, true)
	assert(arena_61._pyramid_sprite.material is ShaderMaterial and (arena_61._pyramid_sprite.material as ShaderMaterial).shader == ShaderLibrary.get_hit_flash_shader(), "Pyramid damage must trigger hit_flash.gdshader")

	arena_61._play_rig_glitch(boss_rig_61, 0.85, 0.3)
	assert(boss_body_61.material is ShaderMaterial and (boss_body_61.material as ShaderMaterial).shader == ShaderLibrary.get_glitch_shader(), "_play_rig_glitch must apply glitch_frequency.gdshader")

	var beam_holder_61: Node2D = arena_61._spawn_additive_laser_beam(Vector2(100, 140), Vector2(450, 140), Color.CYAN, true)
	assert(beam_holder_61 != null and beam_holder_61.get_child_count() == 3, "Additive laser beam must spawn muzzle, beam, and impact glow sprites")
	assert((beam_holder_61.get_node("BeamGlow") as Sprite2D).material == add_mat_61, "Laser BeamGlow must use BLEND_MODE_ADD")
	arena_61.queue_free()
	await get_tree().process_frame

	var sat_arena_61: CombatArena = combat_packed_61.instantiate() as CombatArena
	sat_arena_61.mid_battle_dialogue_enabled = false
	sat_arena_61.setup_battle({"node_id": 62, "node_type": "BOSS", "boss_id": "boss_satellite", "biome_theme": "BLUE"})
	add_child(sat_arena_61)
	await get_tree().process_frame
	sat_arena_61._begin_enemy_turn(0)
	var sat_body_61: Sprite2D = sat_arena_61._enemy_rigs[0]["body_spr"] as Sprite2D
	assert(sat_body_61.material is ShaderMaterial and (sat_body_61.material as ShaderMaterial).shader == ShaderLibrary.get_glitch_shader(), "Satellite enemy turn must apply glitch_frequency.gdshader")
	sat_arena_61.queue_free()
	await get_tree().process_frame

	# 29.4 GarageScene: Slot Outline & Eye Glows
	var garage_packed_61: PackedScene = load("res://src/garage/garage_scene.tscn") as PackedScene
	var garage_61: GarageScene = garage_packed_61.instantiate() as GarageScene
	add_child(garage_61)
	await get_tree().process_frame
	assert(not garage_61._preview_eye_glows.is_empty() and garage_61._preview_eye_glows[0].material == add_mat_61, "Garage preview mech must have BLEND_MODE_ADD eye glows")
	garage_61.set_highlighted_slot(int(PartData.PartSlot.ARMS))
	assert(garage_61._preview_arms.material is ShaderMaterial and (garage_61._preview_arms.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "Garage ARMS slot highlight must apply outline.gdshader")
	assert(garage_61._preview_body.material == null and garage_61._preview_legs.material == null, "Garage non-selected slots must clear outline")
	garage_61.set_highlighted_slot(int(PartData.PartSlot.LEGS))
	assert(garage_61._preview_legs.material is ShaderMaterial and (garage_61._preview_legs.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "Garage LEGS slot highlight must apply outline.gdshader")
	garage_61.queue_free()
	await get_tree().process_frame

	# 29.5 EventScene & MidBattleDialogueOverlay: Glitch Shader on Glitch Mood & 4th Wall Break
	var ev_61_packed: PackedScene = load("res://src/event/event_scene.tscn") as PackedScene
	var ev_61: EventScene = ev_61_packed.instantiate() as EventScene
	ev_61.setup_event({"timeline": "res://data/dialogues/boss_prelude_sector3.dtl"})
	add_child(ev_61)
	await get_tree().process_frame
	assert(ev_61._portrait_rect.material == null, "Normal mood line in EventScene must not have glitch material")
	assert(String(ev_61._lines[2]["mood"]) == "glitch", "boss_prelude_sector3.dtl line 2 must be glitch mood")
	ev_61._line_cursor = 2
	ev_61._render_dialogue_state()
	assert(ev_61._portrait_rect.material is ShaderMaterial and (ev_61._portrait_rect.material as ShaderMaterial).shader == ShaderLibrary.get_glitch_shader(), "Glitch mood line in EventScene must apply glitch_frequency.gdshader")
	ev_61.queue_free()
	await get_tree().process_frame

	var mb_61: MidBattleDialogueOverlay = MidBattleDialogueOverlay.new()
	add_child(mb_61)
	mb_61.setup_timeline("res://data/dialogues/timeline_first_fusion.dtl")
	await get_tree().process_frame
	assert(mb_61._portrait_rect.material == null, "Initial non-glitch line in MidBattleDialogueOverlay must not apply glitch shader")
	mb_61._line_cursor = mb_61._lines.size() - 1
	mb_61._render_dialogue_state()
	assert(mb_61._portrait_rect.material is ShaderMaterial and (mb_61._portrait_rect.material as ShaderMaterial).shader == ShaderLibrary.get_glitch_shader(), "4th-wall break prompt must apply glitch_frequency.gdshader")
	mb_61.select_choice(1)
	assert(mb_61._portrait_rect.material is ShaderMaterial and (mb_61._portrait_rect.material as ShaderMaterial).shader == ShaderLibrary.get_glitch_shader(), "felix (glitch) line must apply glitch_frequency.gdshader")
	mb_61.close_dialogue()
	await get_tree().process_frame

	# 29.6 DodgeArena: Additive Bullet Glows & Pulse Wave Glitch
	var da_61: DodgeArena = DodgeArena.new()
	add_child(da_61)
	await get_tree().process_frame
	var b_laser: Area2D = da_61._create_bullet(Vector2(100, 60), Vector2(40, 0), da_61._tex_laser, Vector2(12, 5), &"linear")
	var b_pulse: Area2D = da_61._create_bullet(Vector2(100, 80), Vector2(40, 0), da_61._tex_pulse, Vector2(16, 8), &"wave")
	var laser_glow: Sprite2D = b_laser.get_node_or_null("BulletAdditiveGlow") as Sprite2D
	assert(laser_glow != null and laser_glow.material == add_mat_61, "DodgeArena laser bullet must have BLEND_MODE_ADD glow")
	var pulse_spr: Sprite2D = b_pulse.get_child(0) as Sprite2D
	assert(pulse_spr.material is ShaderMaterial and (pulse_spr.material as ShaderMaterial).shader == ShaderLibrary.get_glitch_shader(), "DodgeArena wave/pulse bullet must use glitch_frequency.gdshader")
	da_61.queue_free()
	await get_tree().process_frame

	# 29.7 BiomeBackground: Tower Beacon Additive Glow
	var bg_packed_61: PackedScene = load("res://src/core/biome_background.tscn") as PackedScene
	var bg_61: BiomeBackground = bg_packed_61.instantiate() as BiomeBackground
	bg_61.setup_biome(BiomeBackground.BIOME_SECTOR_3)
	add_child(bg_61)
	await get_tree().process_frame
	assert(bg_61._beacon_glow_sprite != null and bg_61._beacon_glow_sprite.material == add_mat_61, "BiomeBackground beacon must have BLEND_MODE_ADD glow sprite")
	assert(bg_61._beacon_glow_sprite.texture == ShaderLibrary.get_glow_texture(ShaderLibrary.GLOW_BEACON_TEX_PATH), "BiomeBackground beacon glow must use glow_beacon.png")
	assert(bg_61.is_pause_safe(), "BiomeBackground with additive beacon glow must remain pause-safe")
	bg_61.queue_free()
	await get_tree().process_frame

	print("[29] Issue #61: 2D shaders, CRT overlay & additive glow verified OK")

	# 30. Verify Issue #62: Combat VFX Library, Idle Rig Animations, Contact Shadows & Hitstop
	print("\n--- [30] VERIFYING ISSUE #62: COMBAT VFX, IDLE ANIMATIONS, CONTACT SHADOWS & HITSTOP ---")
	CombatVFX.clear_cache()

	var vfx_tex_specs_62: Array[Dictionary] = [
		{"tex": CombatVFX.get_contact_shadow_texture(), "w": 48, "h": 16},
		{"tex": CombatVFX.get_ring_texture(), "w": 32, "h": 32},
		{"tex": CombatVFX.get_note_texture(0), "w": 12, "h": 12},
		{"tex": CombatVFX.get_note_texture(1), "w": 12, "h": 12},
		{"tex": CombatVFX.get_saw_texture(), "w": 20, "h": 20},
		{"tex": CombatVFX.get_grenade_texture(), "w": 12, "h": 12},
		{"tex": CombatVFX.get_acid_drop_texture(), "w": 10, "h": 10},
		{"tex": CombatVFX.get_debris_texture(), "w": 6, "h": 6}
	]
	for tspec_62: Dictionary in vfx_tex_specs_62:
		var t62: ImageTexture = tspec_62["tex"] as ImageTexture
		assert(t62 != null, "CombatVFX procedural texture must not be null")
		assert(
			t62.get_width() == int(tspec_62["w"]) and t62.get_height() == int(tspec_62["h"]),
			"CombatVFX texture dimensions mismatch"
		)

	var expected_profiles_62: Dictionary = {
		&"felix_laser_claws": &"laser_claws",
		&"felix_battery_grenade": &"battery_grenade",
		&"cock_sonic_wave": &"sonic_wave",
		&"cock_dawn_howl": &"dawn_howl",
		&"pyramid_acoustic_storm": &"acoustic_storm",
		&"titan_rail_shot": &"rail_shot",
		&"scrap_flamer": &"flamer",
		&"hound_saw_bite": &"saw_bite",
		&"mule_bucket_bash": &"bucket_bash",
		&"enemy_laser_barrage": &"enemy_laser",
		&"enemy_acid_spray": &"enemy_acid",
		&"enemy_heavy_press": &"enemy_press",
		&"enemy_saw_slash": &"enemy_saw",
		&"enemy_satellite_strike": &"enemy_satellite"
	}
	for sk_id_62: StringName in expected_profiles_62.keys():
		assert(
			CombatVFX.get_vfx_profile(sk_id_62) == (expected_profiles_62[sk_id_62] as StringName),
			"CombatVFX profile mismatch for " + String(sk_id_62)
		)

	SaveManager.start_new_run(626262)
	for req_cat_62: String in ["HOUND", "MULE", "COCK"]:
		if not SaveManager.has_party_member(req_cat_62):
			SaveManager.recruit_cat(req_cat_62)
	assert(SaveManager.party.size() == 4, "Issue #62 test requires all 4 cats in party")

	var combat_packed_62: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var arena_62: CombatArena = combat_packed_62.instantiate() as CombatArena
	arena_62.mid_battle_dialogue_enabled = false
	arena_62.setup_battle({"node_id": 620, "node_type": "BOSS", "boss_id": "boss_satellite", "biome_theme": "BLUE"})
	add_child(arena_62)
	await get_tree().process_frame

	assert(arena_62._vfx_layer != null and arena_62._vfx_layer.process_mode == Node.PROCESS_MODE_PAUSABLE, "CombatArena must create pause-safe VFXLayer")
	assert(arena_62._pyramid_shadow != null and arena_62._pyramid_shadow.texture == CombatVFX.get_contact_shadow_texture(), "Pyramid sprite must have ContactShadow")

	var mule_idx_62: int = -1
	var cock_idx_62: int = -1
	for c_idx_62: int in range(arena_62._party.size()):
		var crig_62: Dictionary = arena_62._cat_rigs[c_idx_62]
		var sh_62: Sprite2D = crig_62.get("shadow_spr", null) as Sprite2D
		assert(sh_62 != null and sh_62.name == "ContactShadow", "Cat rig must have ContactShadow Sprite2D")
		assert(sh_62.texture == CombatVFX.get_contact_shadow_texture(), "Cat ContactShadow must use procedural shadow texture")
		if arena_62._party[c_idx_62].cat_id == &"MULE":
			mule_idx_62 = c_idx_62
		elif arena_62._party[c_idx_62].cat_id == &"COCK":
			cock_idx_62 = c_idx_62
	assert(mule_idx_62 >= 0 and cock_idx_62 >= 0, "Party must include MULE and COCK")
	assert((arena_62._cat_rigs[cock_idx_62]["idle_style"] as StringName) == &"hover", "C.O.C.K. must use hover idle_style")
	assert((arena_62._cat_rigs[mule_idx_62]["idle_style"] as StringName) == &"treads", "M.U.L.E. must use treads idle_style")

	var boss_rig_62: Dictionary = arena_62._enemy_rigs[0]
	var boss_sh_62: Sprite2D = boss_rig_62.get("shadow_spr", null) as Sprite2D
	assert(boss_sh_62 != null and boss_sh_62.name == "ContactShadow", "Enemy/Boss rig must have ContactShadow Sprite2D")
	assert((boss_rig_62["idle_style"] as StringName) == &"boss_levitate", "boss_satellite must use boss_levitate idle_style")

	# Verify idle animations advance and modulate transforms + shadow scales
	var pre_idle_t: float = arena_62._idle_time
	var cock_body_62: Sprite2D = arena_62._cat_rigs[cock_idx_62]["body_spr"] as Sprite2D
	var cock_shadow_62: Sprite2D = arena_62._cat_rigs[cock_idx_62]["shadow_spr"] as Sprite2D
	var mule_legs_spr_62: Sprite2D = arena_62._cat_rigs[mule_idx_62]["legs_spr"] as Sprite2D
	var boss_body_62: Sprite2D = boss_rig_62["body_spr"] as Sprite2D
	var felix_arms_j_62: Marker2D = arena_62._cat_rigs[0]["arms_joint"] as Marker2D

	var cock_y_samples: Array[float] = []
	var cock_sh_samples: Array[float] = []
	var boss_y_samples: Array[float] = []
	var mule_tread_samples: Array[float] = []
	var felix_arm_rot_samples: Array[float] = []
	for step_62: int in range(6):
		arena_62._process(0.11)
		cock_y_samples.append(cock_body_62.position.y)
		cock_sh_samples.append(cock_shadow_62.scale.x)
		boss_y_samples.append(boss_body_62.position.y)
		mule_tread_samples.append(mule_legs_spr_62.position.x)
		felix_arm_rot_samples.append(felix_arms_j_62.rotation)
	assert(arena_62._idle_time > pre_idle_t + 0.5, "Idle time must advance during _process")
	assert(not is_equal_approx(cock_y_samples[0], cock_y_samples[3]), "C.O.C.K. hover must animate BodySprite Y")
	assert(not is_equal_approx(cock_sh_samples[0], cock_sh_samples[3]), "C.O.C.K. hover must dynamically scale ContactShadow")
	assert(not is_equal_approx(boss_y_samples[0], boss_y_samples[3]), "Boss levitate must animate BodySprite Y")
	assert(not is_equal_approx(mule_tread_samples[0], mule_tread_samples[1]), "M.U.L.E. treads must vibrate")
	assert(not is_equal_approx(felix_arm_rot_samples[0], felix_arm_rot_samples[3]), "ArmsJoint must sway in idle")

	# Verify Pause safety of idle animations & VFX
	var paused_t_62: float = arena_62._idle_time
	get_tree().paused = true
	for _pf: int in range(3):
		await get_tree().process_frame
	assert(not arena_62.can_process() and is_equal_approx(arena_62._idle_time, paused_t_62), "CombatArena idle animations must freeze while SceneTree is paused")
	get_tree().paused = false
	await get_tree().process_frame
	assert(arena_62.can_process() and arena_62._idle_time > paused_t_62, "CombatArena idle animations must resume after unpause")

	# Verify spawning all major skill VFX profiles on _vfx_layer
	for sk_vfx_id: StringName in expected_profiles_62.keys():
		var is_en_sk: bool = String(sk_vfx_id).begins_with("enemy_")
		var t_list: Array[Vector2] = [Vector2(140, 140)]
		if not is_en_sk:
			t_list = [Vector2(455, 132), Vector2(548, 152)]
		var f_pos: Vector2 = Vector2(455, 132) if is_en_sk else Vector2(100, 140)
		var fx_node: Node2D = CombatVFX.spawn_skill_vfx(arena_62._vfx_layer, sk_vfx_id, f_pos, t_list, true, is_en_sk)
		assert(fx_node != null and fx_node.is_inside_tree(), "Skill VFX must spawn in tree for " + String(sk_vfx_id))
		assert(fx_node.process_mode == Node.PROCESS_MODE_PAUSABLE, "Skill VFX root must use PROCESS_MODE_PAUSABLE")
		assert(fx_node.get_child_count() > 0, "Skill VFX must create visual child nodes for " + String(sk_vfx_id))

	# Verify Hitstop timing clamp & stage pause/resume
	arena_62.trigger_hitstop(0.05)
	assert(arena_62._hitstop_active, "trigger_hitstop must activate hitstop")
	assert(arena_62._hitstop_remaining >= 0.04 and arena_62._hitstop_remaining <= 0.06, "Hitstop duration must stay in 40-60ms range")
	assert(arena_62._cats_stage.process_mode == Node.PROCESS_MODE_DISABLED, "Hitstop must disable _cats_stage")
	assert(arena_62._enemies_stage.process_mode == Node.PROCESS_MODE_DISABLED, "Hitstop must disable _enemies_stage")
	assert(arena_62._vfx_layer.process_mode == Node.PROCESS_MODE_DISABLED, "Hitstop must disable _vfx_layer")
	arena_62._process(0.06)
	assert(not arena_62._hitstop_active, "Hitstop must clear once duration elapses")
	assert(arena_62._cats_stage.process_mode == Node.PROCESS_MODE_INHERIT, "Hitstop end must restore _cats_stage")
	assert(arena_62._enemies_stage.process_mode == Node.PROCESS_MODE_INHERIT, "Hitstop end must restore _enemies_stage")
	assert(arena_62._vfx_layer.process_mode == Node.PROCESS_MODE_PAUSABLE, "Hitstop end must restore _vfx_layer")

	# Verify QTE Crit-Sync triggers Hitstop and breaking enemy part spawns PartDebrisBurst + Hitstop
	var prev_hs_count: int = arena_62._hitstop_trigger_count
	arena_62._active_cat_index = 0
	arena_62._selected_skill = DataCatalog.get_skill("titan_rail_shot")
	arena_62._selected_enemy_index = 0
	arena_62._selected_part_slot = PartData.PartSlot.ARMS
	arena_62._enemies[0].arms_part.current_hp = 10
	arena_62._on_qte_completed(1.5, "КРИТ-СИНХРО! (x1.5)", 12)
	assert(arena_62._hitstop_trigger_count == prev_hs_count + 1, "QTE Crit-Sync / part destruction must trigger Hitstop")
	assert(arena_62._vfx_layer.find_child("PartDebrisBurst", true, false) != null, "Breaking enemy part must spawn PartDebrisBurst")
	assert(arena_62._enemies[0].arms_part.is_broken(), "Targeted enemy arms_part must be broken")

	# Verify broken part periodic electric arcs on both cat and enemy rigs
	arena_62._end_hitstop()
	arena_62._party[0].arms_part.current_hp = 0
	arena_62._cat_rigs[0]["electric_arc_timer"] = 0.05
	arena_62._enemy_rigs[0]["electric_arc_timer"] = 0.05
	arena_62._process(0.1)
	var cat_arc_62: Line2D = (arena_62._cat_rigs[0]["arms_joint"] as Node).get_node_or_null("BrokenElectricArc") as Line2D
	var enemy_arc_62: Line2D = (arena_62._enemy_rigs[0]["arms_joint"] as Node).get_node_or_null("BrokenElectricArc") as Line2D
	assert(cat_arc_62 != null and cat_arc_62.process_mode == Node.PROCESS_MODE_PAUSABLE, "Broken cat part must emit pause-safe BrokenElectricArc")
	assert(enemy_arc_62 != null and enemy_arc_62.process_mode == Node.PROCESS_MODE_PAUSABLE, "Broken enemy part must emit pause-safe BrokenElectricArc")

	arena_62.queue_free()
	await get_tree().process_frame

	# Verify regular enemies arena (including drone hover & standard shadow)
	var reg_arena_62: CombatArena = combat_packed_62.instantiate() as CombatArena
	reg_arena_62.mid_battle_dialogue_enabled = false
	reg_arena_62.setup_battle({"node_id": 621, "node_type": "COMBAT"})
	add_child(reg_arena_62)
	await get_tree().process_frame
	for erig_62: Dictionary in reg_arena_62._enemy_rigs:
		var rsh_62: Sprite2D = erig_62.get("shadow_spr", null) as Sprite2D
		assert(rsh_62 != null and rsh_62.name == "ContactShadow", "Regular enemy rig must also have ContactShadow")
	reg_arena_62.queue_free()
	await get_tree().process_frame

	print("[30] Issue #62: Combat VFX, idle animations, contact shadows & Hitstop verified OK")

	# 31. Verify Issue #63: Fusion Docking Choreography, Part-Targeting Reticle, Active Turn Ground Ring & Final Boss Phase Visuals
	print("\n--- [31] VERIFYING ISSUE #63: FUSION DOCKING, PART RETICLE, GROUND RING & BOSS PHASES ---")
	CombatVFX.clear_cache()

	var ground_ring_63: ImageTexture = CombatVFX.get_ground_ring_texture()
	var bracket_63: ImageTexture = CombatVFX.get_reticle_bracket_texture()
	var shield_tex_63: ImageTexture = CombatVFX.get_boss_shield_texture()
	assert(ground_ring_63 != null and ground_ring_63.get_width() == 56 and ground_ring_63.get_height() == 20, "Ground ring texture must be 56x20")
	assert(bracket_63 != null and bracket_63.get_width() == 12 and bracket_63.get_height() == 12, "Reticle bracket texture must be 12x12")
	assert(shield_tex_63 != null and shield_tex_63.get_width() == 88 and shield_tex_63.get_height() == 88, "Boss shield texture must be 88x88")

	var test_vfx_host_63: Node2D = Node2D.new()
	add_child(test_vfx_host_63)
	var f_burst_63: Node2D = CombatVFX.spawn_fusion_docking_burst(test_vfx_host_63, Vector2(112, 148), 3, [Color.CYAN, Color.RED, Color.YELLOW, Color(0.75, 0.35, 1.0)])
	assert(f_burst_63 != null and f_burst_63.name == "FusionDockingBurst" and f_burst_63.process_mode == Node.PROCESS_MODE_PAUSABLE, "FusionDockingBurst must be pause-safe")
	assert(f_burst_63.find_child("HarmonyBeamGlow", true, false) != null and f_burst_63.find_child("HarmonyBeamCore", true, false) != null, "FusionDockingBurst must spawn vertical harmony beam")
	var sh_vfx_63: Node2D = CombatVFX.spawn_boss_shield_shatter(test_vfx_host_63, Vector2(455, 132), Color.CYAN, Color.RED, 18)
	assert(sh_vfx_63 != null and sh_vfx_63.name == "BossShieldShatterVFX" and sh_vfx_63.process_mode == Node.PROCESS_MODE_PAUSABLE, "BossShieldShatterVFX must be pause-safe")
	assert(sh_vfx_63.find_child("ShieldShard_0", true, false) != null, "BossShieldShatterVFX must spawn crystalline shards")
	var ri_vfx_63: Node2D = CombatVFX.spawn_radio_interference_wave(test_vfx_host_63, Vector2(455, 132), Color.CYAN, Color(1.0, 0.24, 0.52), 3, 6)
	assert(ri_vfx_63 != null and ri_vfx_63.name == "RadioInterferenceWaveVFX" and ri_vfx_63.process_mode == Node.PROCESS_MODE_PAUSABLE, "RadioInterferenceWaveVFX must be pause-safe")
	assert(ri_vfx_63.find_child("GlitchScanBar_0", true, false) != null and ri_vfx_63.find_child("StaticWaveform_0", true, false) != null, "RadioInterferenceWaveVFX must spawn waveforms and scanline bars")
	test_vfx_host_63.queue_free()
	await get_tree().process_frame

	# 31.1 Fusion Docking Choreography (Tier 1 / 2 / 3) & Active Turn Ground Ring & Part-Targeting Reticle
	SaveManager.start_new_run(636363)
	for req_cat_63: String in ["HOUND", "MULE", "COCK"]:
		if not SaveManager.has_party_member(req_cat_63):
			SaveManager.recruit_cat(req_cat_63)
	if SaveManager.story_progression != null:
		for ft_63: int in [1, 2, 3]:
			SaveManager.story_progression.unlock_fusion_tier(ft_63)

	var combat_packed_63: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var arena_63: CombatArena = combat_packed_63.instantiate() as CombatArena
	arena_63.mid_battle_dialogue_enabled = false
	arena_63.setup_battle({"node_id": 630, "node_type": "BOSS", "boss_id": "boss_press", "biome_theme": "YELLOW"})
	add_child(arena_63)
	await get_tree().process_frame

	# Active turn ground ring checks
	assert(arena_63._active_turn_ring != null and arena_63._active_turn_ring.is_inside_tree(), "CombatArena must build ActiveTurnGroundRing")
	assert(arena_63._active_turn_ring.visible, "ActiveTurnGroundRing must be visible on player turn")
	var expected_ring_pos: Vector2 = (arena_63._cat_rigs[arena_63._active_cat_index]["base_pos"] as Vector2) + Vector2(0.0, 23.0)
	assert(arena_63._active_turn_ring.position.is_equal_approx(expected_ring_pos), "ActiveTurnGroundRing must sit beneath active cat feet")
	var ring_scale_a: float = arena_63._active_turn_ring.scale.x
	arena_63._process(0.18)
	var ring_scale_b: float = arena_63._active_turn_ring.scale.x
	assert(not is_equal_approx(ring_scale_a, ring_scale_b), "ActiveTurnGroundRing must pulse during _process")

	# Part-targeting reticle & shader outline precision on boss_press
	assert(arena_63._target_reticle != null and not arena_63._target_reticle.visible, "TargetReticle must start hidden")
	var press_rig_63: Dictionary = arena_63._enemy_rigs[0]
	var press_body_63: Sprite2D = press_rig_63["body_spr"] as Sprite2D
	var press_arms_63: Sprite2D = press_rig_63["arms_spr"] as Sprite2D
	var press_legs_63: Sprite2D = press_rig_63["legs_spr"] as Sprite2D

	arena_63._set_highlighted_target(0, int(PartData.PartSlot.BODY))
	assert(arena_63._target_reticle.visible and arena_63._reticle_label.text == "КОРПУС", "BODY highlight must show TargetReticle with КОРПУС tag")
	var body_ret_pos: Vector2 = arena_63._target_reticle.position
	assert(press_body_63.material is ShaderMaterial and (press_body_63.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "BODY highlight must outline body_spr")
	assert(press_arms_63.material == null and press_legs_63.material == null, "BODY highlight must leave arms/legs unoutlined")

	arena_63._set_highlighted_target(0, int(PartData.PartSlot.ARMS))
	assert(arena_63._target_reticle.visible and arena_63._reticle_label.text == "ОРУЖИЕ", "ARMS highlight must show TargetReticle with ОРУЖИЕ tag")
	var arms_ret_pos: Vector2 = arena_63._target_reticle.position
	assert(arms_ret_pos.x < body_ret_pos.x - 10.0, "ARMS reticle must center over left weapon sprite (x=" + str(arms_ret_pos.x) + " < body x=" + str(body_ret_pos.x) + ")")
	assert(press_arms_63.material is ShaderMaterial and (press_arms_63.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "ARMS highlight must outline arms_spr")
	assert(press_body_63.material == null and press_legs_63.material == null, "ARMS highlight must leave body/legs unoutlined")

	arena_63._set_highlighted_target(0, int(PartData.PartSlot.LEGS))
	assert(arena_63._target_reticle.visible and arena_63._reticle_label.text == "ШАССИ", "LEGS highlight must show TargetReticle with ШАССИ tag")
	var legs_ret_pos: Vector2 = arena_63._target_reticle.position
	assert(legs_ret_pos.y > body_ret_pos.y + 10.0, "LEGS reticle must center over lower chassis sprite (y=" + str(legs_ret_pos.y) + " > body y=" + str(body_ret_pos.y) + ")")
	assert(press_legs_63.material is ShaderMaterial and (press_legs_63.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "LEGS highlight must outline legs_spr")
	assert(press_body_63.material == null and press_arms_63.material == null, "LEGS highlight must leave body/arms unoutlined")

	arena_63._set_aoe_target_highlight(true)
	assert(not arena_63._target_reticle.visible and arena_63._aoe_reticles.size() == 1, "AoE highlight must spawn AoE reticles over alive enemies")
	arena_63._clear_highlighted_target()
	assert(not arena_63._target_reticle.visible and arena_63._aoe_reticles.is_empty(), "_clear_highlighted_target must clear single and AoE reticles")

	# Fusion docking choreography across Tier 1, 2, 3 (no await hang, 0.5-0.7s completion)
	for tier_spec_63: Dictionary in [
		{"tier": CombatFusionController.FusionTier.ROBO_CATDOG, "tex": "res://assets/sprites/cats/bremen_pyramid_2.png"},
		{"tier": CombatFusionController.FusionTier.ROBO_CATDOG_DONKEY, "tex": "res://assets/sprites/cats/bremen_pyramid_3.png"},
		{"tier": CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID, "tex": "res://assets/sprites/cats/bremen_pyramid.png"}
	]:
		var f_tier_63: CombatFusionController.FusionTier = tier_spec_63["tier"] as CombatFusionController.FusionTier
		var f_tex_path_63: String = String(tier_spec_63["tex"])
		SaveManager.sync_gauge = 100
		arena_63._activate_fusion_tier(f_tier_63)
		assert(arena_63._fusion_docking_active and arena_63._fusion_docking_converging, "Docking choreography must start immediately on _activate_fusion_tier")
		assert(arena_63._fusion_docking_vfx != null and arena_63._fusion_docking_vfx.is_inside_tree(), "FusionDockingVFX must spawn during converge phase")
		assert(not arena_63._pyramid_sprite.visible, "Pyramid sprite must wait hidden during converge phase before reveal")
		await get_tree().create_timer(0.7, false).timeout
		assert(not arena_63._fusion_docking_active and not arena_63._fusion_docking_converging, "Fusion docking choreography must complete within 0.7s")
		assert(arena_63._pyramid_sprite.visible, "Tier pyramid sprite must be revealed after docking burst")
		assert(arena_63._pyramid_sprite.texture != null and arena_63._pyramid_sprite.texture.resource_path == f_tex_path_63, "Pyramid texture must match tier: " + f_tex_path_63)
		assert(arena_63._active_turn_ring.visible and is_equal_approx(arena_63._active_turn_ring.position.y, 192.0), "ActiveTurnGroundRing must shift under Pyramid during fusion turn")
		for cr_63: Dictionary in arena_63._cat_rigs:
			assert((cr_63["root"] as Node2D).position.is_equal_approx(cr_63["base_pos"] as Vector2), "Participating cat rigs must restore to base_pos after docking")
		arena_63._deactivate_bremen_pyramid()

	arena_63.queue_free()
	await get_tree().process_frame

	# 31.2 Final Boss 4 Color Phases Visuals (BLUE -> RED -> YELLOW -> PURPLE), Shield Shatter & Immune Interference Wave
	SaveManager.start_new_run(636364)
	for req_cat_63b: String in ["HOUND", "MULE", "COCK"]:
		if not SaveManager.has_party_member(req_cat_63b):
			SaveManager.recruit_cat(req_cat_63b)
	if SaveManager.story_progression != null:
		for ft_63b: int in [1, 2, 3]:
			SaveManager.story_progression.unlock_fusion_tier(ft_63b)

	var censor_arena_63: CombatArena = combat_packed_63.instantiate() as CombatArena
	censor_arena_63.mid_battle_dialogue_enabled = false
	censor_arena_63.setup_battle({"node_id": 631, "node_type": "BOSS", "boss_id": "boss_censor", "biome_theme": "BLUE"})
	add_child(censor_arena_63)
	await get_tree().process_frame

	var censor_en_63: EnemyInstance = censor_arena_63._enemies[0]
	var fbc_63: FinalBossController = censor_en_63.final_boss_controller
	assert(fbc_63 != null, "boss_censor must initialize FinalBossController")

	var expected_phase_colors: Array[BossColoredSegment.AffinityColor] = [
		BossColoredSegment.AffinityColor.BLUE,
		BossColoredSegment.AffinityColor.RED,
		BossColoredSegment.AffinityColor.YELLOW,
		BossColoredSegment.AffinityColor.PURPLE
	]
	for ph_idx_63: int in range(1, 5):
		var ph_spec: Dictionary = fbc_63.get_phase_visual_spec(ph_idx_63)
		assert(ph_spec["affinity_color"] == expected_phase_colors[ph_idx_63 - 1], "Phase " + str(ph_idx_63) + " affinity color mismatch")
		assert((ph_spec["color"] as Color).is_equal_approx(BossColoredSegment.color_to_godot_color(expected_phase_colors[ph_idx_63 - 1])), "Phase " + str(ph_idx_63) + " color mismatch")

	var censor_rig_63: Dictionary = censor_arena_63._enemy_rigs[0]
	var boss_aura_63: Dictionary = censor_rig_63.get("boss_aura", {}) as Dictionary
	assert(not boss_aura_63.is_empty(), "Final boss rig must build FinalBossPhaseAura")
	var aura_glow_63: Sprite2D = boss_aura_63["aura_glow"] as Sprite2D
	var shield_bubble_63: Sprite2D = boss_aura_63["shield_bubble"] as Sprite2D
	var shield_ring_63: Sprite2D = boss_aura_63["shield_ring"] as Sprite2D
	var orbs_63: Array = boss_aura_63["orbs"] as Array
	assert(aura_glow_63.visible and shield_bubble_63.visible and shield_ring_63.visible, "Phase 1 aura and shield must be visible")
	assert(orbs_63.size() == 4, "Final boss must spawn 4 resonator orbs")
	assert(is_equal_approx(aura_glow_63.modulate.b, 1.0), "Phase 1 aura must be BLUE")

	# Immune hit (HOUND vs Phase 1 BLUE) -> RadioInterferenceWaveVFX + Glitch shader
	var hound_idx_63: int = -1
	for pi_63: int in range(censor_arena_63._party.size()):
		if censor_arena_63._party[pi_63].cat_id == &"HOUND":
			hound_idx_63 = pi_63
			break
	assert(hound_idx_63 >= 0, "Party must contain HOUND")
	censor_arena_63._active_cat_index = hound_idx_63
	censor_arena_63._selected_skill = DataCatalog.get_skill("hound_saw_bite")
	censor_arena_63._selected_enemy_index = 0
	censor_arena_63._selected_part_slot = PartData.PartSlot.BODY
	censor_arena_63._on_qte_completed(1.0, "ХОРОШО (x1.0)", 5)
	assert(censor_arena_63._vfx_layer.find_child("RadioInterferenceWaveVFX", true, false) != null, "Immune hit on final boss must spawn RadioInterferenceWaveVFX")
	var censor_body_63: Sprite2D = censor_rig_63["body_spr"] as Sprite2D
	assert(censor_body_63.material is ShaderMaterial and (censor_body_63.material as ShaderMaterial).shader == ShaderLibrary.get_glitch_shader(), "Immune hit must apply glitch_frequency.gdshader")
	censor_arena_63._finish_sprite_transient_fx(censor_body_63)

	# Transition Phase 1 (BLUE) -> Phase 2 (RED) -> Phase 3 (YELLOW) -> Phase 4 (PURPLE) -> Finisher Ready
	SaveManager.sync_gauge = 100
	censor_arena_63._activate_fusion_tier(CombatFusionController.FusionTier.ROBO_MEGA_PYRAMID)
	censor_arena_63.complete_fusion_docking_immediately(false)
	censor_arena_63._active_cat_index = 0
	censor_arena_63._selected_skill = DataCatalog.get_skill("pyramid_cascade_overload")
	censor_arena_63._selected_enemy_index = 0
	censor_arena_63._selected_part_slot = PartData.PartSlot.BODY

	fbc_63.get_current_segment().current_hp = 5
	censor_arena_63._on_qte_completed(1.2, "ОТЛИЧНО (x1.2)", 8)
	assert(fbc_63.current_phase == FinalBossController.Phase.PHASE_2_RED, "Boss must transition from Phase 1 BLUE to Phase 2 RED")
	assert(censor_arena_63._vfx_layer.find_child("BossShieldShatterVFX", true, false) != null, "Phase transition must spawn BossShieldShatterVFX")
	assert(is_equal_approx(aura_glow_63.modulate.r, 1.0) and aura_glow_63.modulate.g < 0.5, "Phase 2 aura must turn RED")
	censor_arena_63._end_hitstop()

	fbc_63.get_current_segment().current_hp = 5
	fbc_63.get_current_segment().shield = 0
	censor_arena_63._fusion_just_activated = true
	censor_arena_63._on_qte_completed(1.2, "ОТЛИЧНО (x1.2)", 8)
	assert(fbc_63.current_phase == FinalBossController.Phase.PHASE_3_YELLOW, "Boss must transition from Phase 2 RED to Phase 3 YELLOW")
	assert(aura_glow_63.modulate.r > 0.9 and aura_glow_63.modulate.g > 0.8 and aura_glow_63.modulate.b < 0.4, "Phase 3 aura must turn YELLOW")
	censor_arena_63._end_hitstop()

	fbc_63.get_current_segment().current_hp = 5
	fbc_63.get_current_segment().shield = 0
	censor_arena_63._fusion_just_activated = true
	censor_arena_63._on_qte_completed(1.2, "ОТЛИЧНО (x1.2)", 8)
	assert(fbc_63.current_phase == FinalBossController.Phase.PHASE_4_PURPLE, "Boss must transition from Phase 3 YELLOW to Phase 4 PURPLE")
	assert(aura_glow_63.modulate.r > 0.6 and aura_glow_63.modulate.b > 0.9 and aura_glow_63.modulate.g < 0.5, "Phase 4 aura must turn PURPLE")
	censor_arena_63._end_hitstop()

	# Break Phase 4 -> Finisher ready shatters purple shield & hides ShieldBubble
	fbc_63.get_current_segment().current_hp = 5
	fbc_63.get_current_segment().shield = 0
	censor_arena_63._fusion_just_activated = true
	censor_arena_63._on_qte_completed(1.2, "ОТЛИЧНО (x1.2)", 8)
	assert(fbc_63.is_finisher_ready, "Breaking Phase 4 must trigger Ensemble Finisher")
	assert(not shield_bubble_63.visible and not shield_ring_63.visible, "Breaking Phase 4 must shatter and hide final boss shield")
	censor_arena_63._end_hitstop()

	censor_arena_63.queue_free()
	await get_tree().process_frame

	print("[31] Issue #63: Fusion docking choreography, part reticle, ground ring & final boss phases verified OK")

	# 32. Verify Issue #64: Dodge Box VFX (Spinning Saws, Trails, Oscilloscope, Segment Damage, Graze & Flash) and QTE VFX
	print("\n--- [32] VERIFYING ISSUE #64: DODGE BOX VFX & QTE TIMING BAR VFX ---")
	var da_64: DodgeArena = DodgeArena.new()
	add_child(da_64)
	await get_tree().process_frame
	da_64.start_dodge("FELIX", &"saw_sweep", 10, 1.0, 6.0)

	# 32.1 Spinning saw bullet
	var b_saw_64: Area2D = da_64._create_bullet(Vector2(140.0, 80.0), Vector2(-96.0, 0.0), da_64._tex_saw, Vector2(10.0, 10.0))
	var saw_rot_before: float = b_saw_64.rotation
	da_64._process(0.1)
	assert(absf(b_saw_64.rotation - saw_rot_before) > 0.5, "Saw bullet must spin during _process")

	# 32.2 Trails behind laser, orb, and orbital bomb + residual fading trails
	var b_laser_64: Area2D = da_64._create_bullet(Vector2(40.0, 60.0), Vector2(110.0, 0.0), da_64._tex_laser, Vector2(12.0, 5.0), &"linear")
	var b_orb_64: Area2D = da_64._create_bullet(Vector2(40.0, 90.0), Vector2(60.0, 0.0), da_64._tex_orb, Vector2(12.0, 12.0), &"homing", {"homing_speed": 62.0, "turn_rate": 2.2})
	var b_bomb_64: Area2D = da_64._create_bullet(Vector2(110.0, 22.0), Vector2(0.0, 260.0), da_64._tex_satellite_bomb, Vector2(12.0, 18.0), &"linear")
	for _step_64: int in range(5):
		da_64._process(0.04)

	var seen_trail_styles: Array[StringName] = []
	for b_ent_64: Dictionary in da_64._bullets:
		var bn_64: Area2D = b_ent_64.get("node", null) as Area2D
		if bn_64 == b_laser_64 or bn_64 == b_orb_64 or bn_64 == b_bomb_64:
			var tr_style_64: StringName = b_ent_64.get("trail_style", &"") as StringName
			var tr_pts_64: Array = b_ent_64.get("trail", []) as Array
			assert(tr_pts_64.size() >= 2, "Trail bullets must accumulate >= 2 trail points for " + String(tr_style_64))
			seen_trail_styles.append(tr_style_64)
	assert(seen_trail_styles.has(&"laser") and seen_trail_styles.has(&"orb") and seen_trail_styles.has(&"bomb"), "Laser, orb, and orbital bomb must all record trails")

	da_64._on_segment_hit(PartData.PartSlot.BODY, b_laser_64)
	assert(da_64._fading_trails.size() >= 1, "Removed bullet with trail must archive into _fading_trails")
	da_64._process(0.25)
	assert(da_64._fading_trails.is_empty(), "Archived fading trails must expire cleanly")

	# 32.3 Oscilloscope radio-frequency backdrop & pause safety
	var box_r_64: Rect2 = Rect2(da_64._box_origin, Vector2(DodgeArena.BOX_W, DodgeArena.BOX_H))
	var osc_a: PackedVector2Array = da_64.get_oscilloscope_points(box_r_64)
	assert(osc_a.size() >= 20, "Oscilloscope waveform must contain >= 20 points")
	for pt_64: Vector2 in osc_a:
		assert(box_r_64.has_point(pt_64), "Oscilloscope waveform point must stay inside dodge box")
	da_64._process(0.12)
	var osc_b: PackedVector2Array = da_64.get_oscilloscope_points(box_r_64)
	assert(not osc_a[4].is_equal_approx(osc_b[4]), "Oscilloscope waveform must animate over time")

	var bg_t_before: float = da_64._bg_anim_time
	get_tree().paused = true
	for _pf64: int in range(3):
		await get_tree().process_frame
	assert(not da_64.can_process() and is_equal_approx(da_64._bg_anim_time, bg_t_before), "DodgeArena backdrop animation must freeze while SceneTree is paused")
	get_tree().paused = false
	await get_tree().process_frame

	# 32.4 3-segment visual states (ARMS / BODY / LEGS)
	da_64.set_segment_states({
		PartData.PartSlot.ARMS: 0.0,
		PartData.PartSlot.BODY: 0.35,
		PartData.PartSlot.LEGS: 1.0
	})
	assert(da_64.get_segment_state(PartData.PartSlot.ARMS) == &"broken", "ARMS at 0% must report broken")
	assert(da_64.get_segment_state(PartData.PartSlot.BODY) == &"damaged", "BODY at 35% must report damaged")
	assert(da_64.get_segment_state(PartData.PartSlot.LEGS) == &"intact", "LEGS at 100% must report intact")
	da_64._fx_sparks.clear()
	for _seg_step: int in range(6):
		da_64._process(0.08)
	assert(da_64._fx_sparks.size() > 0, "Damaged/broken avatar segments must emit sparks")
	assert((da_64._segment_sprites[PartData.PartSlot.LEGS] as Sprite2D).modulate.is_equal_approx(Color(1.0, 1.0, 1.0, 1.0)), "Intact LEGS segment must remain unmodulated white")
	assert(not (da_64._segment_sprites[PartData.PartSlot.ARMS] as Sprite2D).modulate.is_equal_approx(Color(1.0, 1.0, 1.0, 1.0)), "Broken ARMS segment must modulate/blink")

	da_64.queue_free()
	await get_tree().process_frame

	# 32.5 CombatArena live segment state sync into DodgeArena
	var prev_tuts_64: bool = SaveManager.settings.tutorials_enabled if SaveManager.settings != null else false
	if SaveManager.settings != null:
		SaveManager.settings.tutorials_enabled = false
	SaveManager.start_new_run(646464)
	for cat_64: CatMechInstance in SaveManager.party:
		cat_64.arms_part.current_hp = 0
		cat_64.legs_part.current_hp = int(float(cat_64.legs_part.get_max_hp()) * 0.3)
	var combat_packed_64: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var arena_64: CombatArena = combat_packed_64.instantiate() as CombatArena
	arena_64.mid_battle_dialogue_enabled = false
	arena_64.setup_battle({"node_id": 640, "node_type": "COMBAT"})
	add_child(arena_64)
	await get_tree().process_frame
	arena_64._begin_enemy_turn(0)
	await get_tree().create_timer(0.65, false).timeout
	assert(arena_64._dodge_arena._active, "DodgeArena must become active on enemy turn")
	assert(arena_64._dodge_arena.get_segment_state(PartData.PartSlot.ARMS) == &"broken", "DodgeArena must reflect broken ARMS")
	assert(arena_64._dodge_arena.get_segment_state(PartData.PartSlot.LEGS) == &"damaged", "DodgeArena must reflect damaged LEGS")
	assert(arena_64._dodge_arena.get_segment_state(PartData.PartSlot.BODY) == &"intact", "DodgeArena must reflect intact BODY")
	var def_cat_64: CatMechInstance = arena_64._party[arena_64._defending_cat_index]
	def_cat_64.body_part.current_hp = int(float(def_cat_64.body_part.get_max_hp()) * 0.4)
	arena_64._on_dodge_part_hit(PartData.PartSlot.BODY, 5)
	assert(arena_64._dodge_arena.get_segment_state(PartData.PartSlot.BODY) == &"damaged", "Hit dropping BODY <= 50% must live-update DodgeArena segment state")
	arena_64.queue_free()
	await get_tree().process_frame
	if SaveManager.settings != null:
		SaveManager.settings.tutorials_enabled = prev_tuts_64

	# 32.6 Graze sparks & red border flash on damage
	var da_64_gr: DodgeArena = DodgeArena.new()
	add_child(da_64_gr)
	await get_tree().process_frame
	da_64_gr.start_dodge("FELIX", &"saw_sweep", 10, 1.0, 5.0)
	var graze_b: Area2D = da_64_gr._create_bullet(
		da_64_gr._avatar_root.position + Vector2(19.0, 0.0),
		Vector2(0.0, 0.0),
		da_64_gr._tex_saw,
		Vector2(10.0, 10.0),
		&"linear"
	)
	da_64_gr._process(0.02)
	assert(da_64_gr._graze_count >= 1 and da_64_gr._fx_sparks.size() > 0, "Near-miss bullet must trigger graze sparks")
	da_64_gr._on_segment_hit(PartData.PartSlot.BODY, graze_b)
	assert(da_64_gr._border_flash_timer > 0.2, "Segment hit must trigger red box border flash")
	da_64_gr._process(0.35)
	assert(is_equal_approx(da_64_gr._border_flash_timer, 0.0), "Red box border flash must decay cleanly")
	da_64_gr.queue_free()
	await get_tree().process_frame

	# 32.7 QTEController cursor trail, pulsing PERFECT glow, and Crit-Sync shockwave + pixel notes burst
	var qte_64: QTEController = QTEController.new()
	add_child(qte_64)
	await get_tree().process_frame
	qte_64.start_qte("ЛАЗЕРНЫЕ КОГТИ", 1.0)
	assert(qte_64._perfect_glow_sprite != null and qte_64._perfect_glow_sprite.material == ShaderLibrary.get_additive_material(), "QTE PERFECT zone must have BLEND_MODE_ADD glow sprite")
	for _q_step: int in range(5):
		qte_64._process(0.03)
	assert(qte_64._cursor_trail.size() >= 3 and qte_64._pulse_time > 0.1, "QTE cursor must accumulate trail samples and pulse PERFECT glow")

	qte_64._cursor_pos = 0.60
	qte_64.trigger_strike()
	assert(qte_64._crit_shockwaves.is_empty() and qte_64._crit_notes.is_empty(), "GOOD QTE hit must not spawn Crit-Sync shockwave/notes")

	qte_64.start_qte("АКУСТИЧЕСКИЙ ШТОРМ", 1.0)
	qte_64._cursor_pos = 0.78
	qte_64.trigger_strike()
	assert(qte_64._title_label.text == "КРИТ-СИНХРО! (x1.5)", "PERFECT zone strike must trigger КРИТ-СИНХРО! (x1.5)")
	assert(qte_64._crit_shockwaves.size() >= 2, "Crit-Sync must spawn concentric shockwaves")
	assert(qte_64._crit_notes.size() >= 6, "Crit-Sync must spawn bursting pixel notes")
	var first_note_tex: Texture2D = qte_64._crit_notes[0]["tex"] as Texture2D
	assert(first_note_tex == CombatVFX.get_note_texture(0) or first_note_tex == CombatVFX.get_note_texture(1), "QTE burst notes must use CombatVFX pixel note textures")
	var sw_r0: float = float(qte_64._crit_shockwaves[0]["radius"])
	var note_p0: Vector2 = qte_64._crit_notes[0]["pos"] as Vector2
	qte_64._process(0.08)
	assert(float(qte_64._crit_shockwaves[0]["radius"]) > sw_r0, "Crit-Sync shockwave must expand over time")
	assert(not (qte_64._crit_notes[0]["pos"] as Vector2).is_equal_approx(note_p0), "Crit-Sync pixel notes must scatter outward")

	var qte_pt_before: float = qte_64._pulse_time
	get_tree().paused = true
	for _pq: int in range(3):
		await get_tree().process_frame
	assert(not qte_64.can_process() and is_equal_approx(qte_64._pulse_time, qte_pt_before), "QTEController animations must freeze while SceneTree is paused")
	get_tree().paused = false
	await get_tree().process_frame

	qte_64.queue_free()
	await get_tree().process_frame

	print("[32] Issue #64: Dodge Box & QTE Timing Bar VFX verified OK")

	# 33. Verify Issue #65: Map Node Icons & Routes, Garage Holographic Stand & Welding VFX, EventScene Typewriter & Ken Burns
	print("\n--- [33] VERIFYING ISSUE #65: MAP UI, GARAGE HOLO STAND & DIALOGUE TYPEWRITER/KEN BURNS ---")

	# 33.1 Verify 5 pixel-art map node icons exist, are 24x24, and are visually distinct
	var node_icon_paths_65: Array[String] = [
		"res://assets/sprites/ui/node_combat.png",
		"res://assets/sprites/ui/node_elite.png",
		"res://assets/sprites/ui/node_workshop.png",
		"res://assets/sprites/ui/node_event.png",
		"res://assets/sprites/ui/node_boss.png"
	]
	var seen_icon_bytes_65: Dictionary = {}
	for nip_65: String in node_icon_paths_65:
		assert(ResourceLoader.exists(nip_65), "Map node icon missing: " + nip_65)
		var icon_tex_65: Texture2D = load(nip_65) as Texture2D
		assert(icon_tex_65 != null and icon_tex_65.get_width() == 24 and icon_tex_65.get_height() == 24, "Map node icon must be 24x24: " + nip_65)
		var icon_img_65: Image = icon_tex_65.get_image()
		assert(icon_img_65 != null and not icon_img_65.is_empty(), "Map node icon image must not be empty: " + nip_65)
		var bytes_key_65: String = Marshalls.raw_to_base64(icon_img_65.get_data())
		assert(not seen_icon_bytes_65.has(bytes_key_65), "Map node icons must be visually distinct: " + nip_65)
		seen_icon_bytes_65[bytes_key_65] = true

	# 33.2 MapScene: Pixel icons on node buttons, animated route lines, pulsing party marker & gamepad nav
	SaveManager.start_new_run(656565)
	var map_packed_65: PackedScene = load("res://src/map/map_scene.tscn") as PackedScene
	var map_65: MapScene = map_packed_65.instantiate() as MapScene
	add_child(map_65)
	await get_tree().process_frame

	assert(not map_65._selectable_buttons.is_empty(), "MapScene must have selectable buttons")
	var first_sel_btn_65: Button = map_65._selectable_buttons[0]
	assert(first_sel_btn_65.icon != null, "Map node button must have pixel-art icon")
	assert(first_sel_btn_65.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Map node button icon must use TEXTURE_FILTER_NEAREST")
	assert(map_65._marker_overlay != null and map_65._marker_overlay.is_inside_tree(), "MapScene must create MapMarkerOverlay")
	var anim_t0_65: float = map_65._anim_time
	map_65._process(0.15)
	assert(map_65._anim_time > anim_t0_65 + 0.1, "MapScene _anim_time must advance during _process")

	var paused_map_t_65: float = map_65._anim_time
	get_tree().paused = true
	for _pm65: int in range(3):
		await get_tree().process_frame
	assert(not map_65.can_process() and is_equal_approx(map_65._anim_time, paused_map_t_65), "MapScene animations must freeze while SceneTree is paused")
	get_tree().paused = false
	await get_tree().process_frame

	var target_nid_65: int = -1
	for nd_65: Dictionary in SaveManager.map_graph:
		if int(nd_65.get("floor", 0)) == 2:
			target_nid_65 = int(nd_65["id"])
			break
	assert(target_nid_65 >= 0, "DAG must have floor 2 node")
	SaveManager.current_node_id = target_nid_65
	if not SaveManager.completed_node_ids.has(target_nid_65):
		SaveManager.completed_node_ids.append(target_nid_65)
	map_65._populate_map_nodes()
	await get_tree().process_frame
	assert(map_65.get_current_party_marker_pos().is_equal_approx(map_65._node_positions[target_nid_65] as Vector2), "Party marker pos must match current_node_id position")
	var focus_owner_65: Control = map_65.get_viewport().gui_get_focus_owner()
	if focus_owner_65 != null:
		focus_owner_65.release_focus()
	map_65._reclaim_map_focus()
	assert(map_65.get_viewport().gui_get_focus_owner() in map_65._selectable_buttons, "_reclaim_map_focus must restore focus to selectable map node")

	var rb_ev_65: InputEventJoypadButton = InputEventJoypadButton.new()
	rb_ev_65.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb_ev_65.pressed = true
	map_65._unhandled_input(rb_ev_65)
	var lb_ev_65: InputEventJoypadButton = InputEventJoypadButton.new()
	lb_ev_65.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb_ev_65.pressed = true
	map_65._unhandled_input(lb_ev_65)
	var y_ev_65: InputEventJoypadButton = InputEventJoypadButton.new()
	y_ev_65.button_index = JOY_BUTTON_Y
	y_ev_65.pressed = true
	map_65._unhandled_input(y_ev_65)

	map_65.queue_free()
	await get_tree().process_frame

	# 33.3 GarageScene: Holographic stand, blueprint grid, scanner beam, mount flash & welding sparks
	SaveManager.start_new_run(656566)
	SaveManager.run_scrap = 100
	SaveManager.party[0].arms_part.current_hp = 5
	SaveManager.spare_parts_inventory = [{"part_id": "titan_arms", "current_hp": 65}]
	var garage_packed_65: PackedScene = load("res://src/garage/garage_scene.tscn") as PackedScene
	var garage_65: GarageScene = garage_packed_65.instantiate() as GarageScene
	add_child(garage_65)
	await get_tree().process_frame

	assert(garage_65._preview_ctrl != null and garage_65._holo_backdrop != null and garage_65._holo_scanner_overlay != null, "GarageScene must build holographic preview stand layers")
	assert(garage_65._holo_scan_glow != null and garage_65._holo_scan_glow.material == ShaderLibrary.get_additive_material(), "Garage scanner glow must use BLEND_MODE_ADD")
	assert(garage_65._vfx_layer != null and garage_65._vfx_layer.process_mode == Node.PROCESS_MODE_PAUSABLE, "GarageVFXLayer must be pause-safe")
	var holo_t0_65: float = garage_65._holo_anim_time
	var scan_p0_65: float = garage_65._scan_phase
	garage_65._process(0.12)
	assert(garage_65._holo_anim_time > holo_t0_65 and not is_equal_approx(garage_65._scan_phase, scan_p0_65), "Garage holographic scan must advance in _process")

	var paused_holo_t_65: float = garage_65._holo_anim_time
	get_tree().paused = true
	for _pg65: int in range(3):
		await get_tree().process_frame
	assert(not garage_65.can_process() and is_equal_approx(garage_65._holo_anim_time, paused_holo_t_65), "Garage holographic animations must freeze while SceneTree is paused")
	get_tree().paused = false
	await get_tree().process_frame

	garage_65.trigger_part_vfx(int(PartData.PartSlot.ARMS), false)
	assert(garage_65._mount_flash_alpha > 0.5, "trigger_part_vfx must activate mount flash")
	assert(garage_65._vfx_layer.find_child("MountFlashGlow", true, false) != null, "trigger_part_vfx must spawn additive MountFlashGlow")
	assert(garage_65._vfx_layer.find_child("WeldingSparks", true, false) != null, "trigger_part_vfx must spawn WeldingSparks CPUParticles2D")
	assert(garage_65._welding_sparks.size() > 0, "trigger_part_vfx must populate welding spark streaks")
	garage_65._process(0.6)
	assert(is_equal_approx(garage_65._mount_flash_alpha, 0.0) and garage_65._welding_sparks.is_empty(), "Garage mount flash and sparks must decay cleanly")

	# Equip spare part and repair damaged part -> verify VFX, outline, joints & focus reclaim
	var eq_btn_65: Button = null
	for inv_c_65: Node in garage_65._inventory_box.get_children():
		if inv_c_65 is VBoxContainer:
			for sub_65: Node in inv_c_65.get_children():
				if sub_65 is Button and not (sub_65 as Button).disabled:
					eq_btn_65 = sub_65 as Button
					break
	assert(eq_btn_65 != null, "Garage must have enabled equip button for titan_arms")
	eq_btn_65.emit_signal("pressed")
	await get_tree().process_frame
	assert(garage_65._mount_flash_alpha > 0.5 and garage_65.get_highlighted_slot() == int(PartData.PartSlot.ARMS), "Equipping ARMS part must trigger flash and highlight ARMS slot")
	assert(garage_65._preview_arms.material is ShaderMaterial and (garage_65._preview_arms.material as ShaderMaterial).shader == ShaderLibrary.get_outline_shader(), "ARMS outline must stay intact after equip")
	assert(garage_65.get_viewport().gui_get_focus_owner() != null, "Garage focus must be reclaimed after equip")

	# Repair damaged BODY part -> verify mount flash, HP repair, BODY highlight & focus reclaim
	SaveManager.spare_parts_inventory = []
	SaveManager.party[0].arms_part.repair_full()
	SaveManager.party[0].legs_part.repair_full()
	SaveManager.party[0].body_part.current_hp = 10
	garage_65._refresh_view()
	var rep_body_btn_65: Button = null
	for det_c_65: Node in garage_65._cat_details_box.get_children():
		if det_c_65 is VBoxContainer:
			for sub_det_65: Node in det_c_65.get_children():
				if sub_det_65 is Button and not (sub_det_65 as Button).disabled:
					rep_body_btn_65 = sub_det_65 as Button
					break
		if rep_body_btn_65 != null:
			break
	assert(rep_body_btn_65 != null, "Garage must have enabled repair button for damaged BODY part")
	rep_body_btn_65.emit_signal("pressed")
	assert(garage_65.get_highlighted_slot() == int(PartData.PartSlot.BODY), "Repairing BODY part must highlight BODY slot immediately")
	await get_tree().process_frame
	assert(garage_65._mount_flash_alpha > 0.5, "Repairing BODY part must trigger mount flash")
	assert(SaveManager.party[0].body_part.current_hp == SaveManager.party[0].body_part.get_max_hp(), "Repairing BODY part must restore full HP")
	assert(garage_65.get_highlighted_slot() == int(PartData.PartSlot.BODY), "Repairing BODY part must keep BODY slot highlighted")
	assert(garage_65.get_viewport().gui_get_focus_owner() != null, "Garage focus must be reclaimed after repair")

	garage_65.queue_free()
	await get_tree().process_frame

	# 33.4 EventScene: Typewriter text reveal & Ken Burns illustration motion
	var ev_packed_65: PackedScene = load("res://src/event/event_scene.tscn") as PackedScene
	var ev_65: EventScene = ev_packed_65.instantiate() as EventScene
	ev_65.setup_event({"timeline": "res://data/dialogues/story_intro_cat.dtl"})
	add_child(ev_65)
	await get_tree().process_frame

	assert(ev_65._illustration_clip != null and ev_65._illustration_clip.clip_contents, "EventScene must clip illustration inside IllustrationClip for Ken Burns")
	assert(ev_65._ken_burns_tween != null and ev_65._ken_burns_tween.is_valid(), "EventScene must start Ken Burns tween for illustration")
	assert(ev_65.is_typewriter_active() and ev_65._dialogue_text.visible_ratio < 1.0, "EventScene must start typewriter reveal on dialogue render")

	var kb_scale0: Vector2 = ev_65._illustration_rect.scale
	await get_tree().create_timer(0.15, false).timeout
	assert(not ev_65._illustration_rect.scale.is_equal_approx(kb_scale0), "Ken Burns tween must animate illustration scale over time")

	var kb_paused_scale: Vector2 = ev_65._illustration_rect.scale
	var tw_paused_ratio: float = ev_65._dialogue_text.visible_ratio
	get_tree().paused = true
	for _pe65: int in range(3):
		await get_tree().process_frame
	assert(ev_65._illustration_rect.scale.is_equal_approx(kb_paused_scale) and is_equal_approx(ev_65._dialogue_text.visible_ratio, tw_paused_ratio), "EventScene Ken Burns and typewriter tweens must freeze while SceneTree is paused")
	get_tree().paused = false
	await get_tree().process_frame

	var cursor_before_65: int = ev_65._line_cursor
	if not ev_65.is_typewriter_active():
		ev_65._render_dialogue_state()
	var adv_1_65: bool = ev_65._advance_dialogue_or_continue()
	assert(adv_1_65 and not ev_65.is_typewriter_active() and is_equal_approx(ev_65._dialogue_text.visible_ratio, 1.0), "First advance during typewriter must complete text immediately")
	assert(ev_65._line_cursor == cursor_before_65, "First advance completing typewriter must not skip to next line")

	var adv_2_65: bool = ev_65._advance_dialogue_or_continue()
	assert(adv_2_65 and ev_65._line_cursor == cursor_before_65 + 1, "Second advance after completed typewriter must advance to next line")
	assert(ev_65.is_typewriter_active(), "Next line must start fresh typewriter reveal")
	await get_tree().process_frame
	assert(ev_65.get_viewport().gui_get_focus_owner() != null, "EventScene must automatically reclaim focus after advancing dialogue line")
	ev_65._reclaim_choice_focus()
	assert(ev_65.get_viewport().gui_get_focus_owner() != null, "EventScene must keep focus on next/choice/continue button")

	ev_65.queue_free()
	await get_tree().process_frame

	print("[33] Issue #65: Map UI, Garage holographic stand & Dialogue typewriter/Ken Burns verified OK")

	# --- [34] VERIFYING ISSUE #66: UNIFIED PIXEL THEME, TYPOGRAPHY, SEGMENTED HP, VU-METER & SCENE TRANSITIONS ---
	print("\n--- [34] VERIFYING ISSUE #66: UNIFIED PIXEL THEME, TYPOGRAPHY, SEGMENTED HP, VU-METER & SCENE TRANSITIONS ---")

	# 34.1 Project theme & Cyrillic pixel font + fallback
	assert(
		String(ProjectSettings.get_setting("gui/theme/custom")) == UiTheme.THEME_PATH,
		"project.godot must point gui/theme/custom to bremen_theme.tres"
	)
	assert(
		String(ProjectSettings.get_setting("gui/theme/custom_font")) == UiTheme.PIXEL_FONT_PATH,
		"project.godot must point gui/theme/custom_font to Ark Pixel 10px TTF"
	)
	var u_theme: Theme = UiTheme.get_theme()
	assert(u_theme != null, "UiTheme.get_theme() must load bremen_theme.tres")
	assert(u_theme.default_font is FontVariation, "Theme default_font must be FontVariation with Xolonium fallback")
	var df_var: FontVariation = u_theme.default_font as FontVariation
	assert(df_var.base_font != null and df_var.base_font.resource_path == UiTheme.PIXEL_FONT_PATH, "Theme base_font must be Ark Pixel 10px TTF")
	assert(df_var.fallbacks.size() >= 1 and df_var.fallbacks[0].resource_path.ends_with("Xolonium-Regular.ttf"), "Theme fallback font must be Xolonium-Regular.ttf")
	assert(u_theme.default_font_size == 10 and u_theme.get_font_size(&"font_size", &"ProgressBar") == 10, "Theme font sizes must lock to native 10px grid")
	assert(not u_theme.has_constant(&"shadow_offset_x", &"Label") or u_theme.get_constant(&"shadow_offset_x", &"Label") == 0, "Label must not apply 1px shadow over 10px pixel glyphs")

	for p_type: StringName in [&"PanelContainer", &"PanelAccent", &"PanelViolet", &"PanelInset", &"PanelCompact", &"PanelCard", &"PanelCardActive"]:
		var psb: StyleBox = u_theme.get_stylebox(&"panel", p_type)
		assert(psb is StyleBoxTexture and (psb as StyleBoxTexture).texture != null, String(p_type) + " must use 9-slice StyleBoxTexture")
	for b_state: StringName in [&"normal", &"hover", &"focus", &"pressed", &"disabled"]:
		var bsb: StyleBox = u_theme.get_stylebox(b_state, &"Button")
		assert(bsb is StyleBoxTexture and (bsb as StyleBoxTexture).texture != null, "Button/" + String(b_state) + " must use 9-slice StyleBoxTexture")
	assert(u_theme.get_stylebox(&"normal", &"FusionButton") is StyleBoxTexture, "FusionButton/normal must be StyleBoxTexture")
	assert(u_theme.get_stylebox(&"normal", &"DangerButton") is StyleBoxTexture, "DangerButton/normal must be StyleBoxTexture")

	# 34.2 HarmonyVuMeter & SegmentedHpBar in CombatArena (full 4-cat party) and GarageScene
	SaveManager.start_new_run(666600)
	for ally_id_66: String in ["HOUND", "MULE", "COCK"]:
		if not SaveManager.has_party_member(ally_id_66):
			SaveManager.recruit_cat(ally_id_66)
	var arena_66: CombatArena = (load("res://src/combat/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	add_child(arena_66)
	await get_tree().process_frame
	SaveManager.sync_gauge = 65
	arena_66._refresh_hud()

	assert(arena_66._sync_bar is HarmonyVuMeter, "CombatArena _sync_bar must be HarmonyVuMeter")
	var vu_66: HarmonyVuMeter = arena_66._sync_bar as HarmonyVuMeter
	assert(is_equal_approx(vu_66.value, 65.0) and vu_66.get_lit_band_count() > 0, "HarmonyVuMeter must reflect SaveManager.sync_gauge")
	var vu_t0: float = vu_66.anim_time
	vu_66._process(0.12)
	assert(vu_66.anim_time > vu_t0 and vu_66.band_levels[0] > 0.0, "HarmonyVuMeter must animate equalizer band_levels")
	var vu_paused_t: float = vu_66.anim_time
	get_tree().paused = true
	for _pvu: int in range(2):
		await get_tree().process_frame
	assert(not vu_66.can_process() and is_equal_approx(vu_66.anim_time, vu_paused_t), "HarmonyVuMeter animation must freeze when SceneTree is paused")
	get_tree().paused = false
	await get_tree().process_frame

	var seg_bars_combat: Array[Node] = arena_66._party_status_box.find_children("*", "SegmentedHpBar", true, false)
	assert(seg_bars_combat.size() == 12, "4-cat combat HUD must display 12 SegmentedHpBar widgets (got " + str(seg_bars_combat.size()) + ")")
	var probe_bar: SegmentedHpBar = seg_bars_combat[0] as SegmentedHpBar
	probe_bar.set_hp(100, 100)
	assert(probe_bar.get_filled_segments() == 8 and not probe_bar.is_broken, "Full HP must fill all 8 segments")
	probe_bar.set_hp(50, 100)
	assert(probe_bar.get_filled_segments() == 4, "50% HP must fill 4/8 segments")
	probe_bar.set_hp(10, 100)
	assert(probe_bar.get_filled_segments() == 1 and probe_bar.get_hp_ratio() <= 0.25, "10% HP must fill 1/8 segments in critical state")
	probe_bar.set_hp(0, 100)
	assert(probe_bar.get_filled_segments() == 0 and probe_bar.is_broken, "0 HP must set broken state with 0 segments")

	# Helper to verify all visible UI controls stay inside 640x360 viewport (Issue #19)
	var assert_within_viewport_66: Callable = func(root_ctrl: Node, label_ctx: String) -> void:
		var q: Array[Node] = [root_ctrl]
		while not q.is_empty():
			var cur: Node = q.pop_front() as Node
			if cur is Control:
				var c: Control = cur as Control
				if not c.visible:
					continue
				if c is PanelContainer or c is Button or c is HarmonyVuMeter or c is SegmentedHpBar or c is ScrollContainer:
					var r: Rect2 = c.get_global_rect()
					assert(
						r.position.x >= -1.0 and r.position.y >= -1.0
						and r.position.x + r.size.x <= 641.0 and r.position.y + r.size.y <= 361.0,
						label_ctx + " control out of 640x360 bounds: " + c.name + " rect=" + str(r)
					)
				if c is ScrollContainer:
					continue
			for ch: Node in cur.get_children():
				q.append(ch)

	assert_within_viewport_66.call(arena_66, "CombatArena")
	arena_66.queue_free()
	await get_tree().process_frame

	var garage_66: GarageScene = (load("res://src/garage/garage_scene.tscn") as PackedScene).instantiate() as GarageScene
	add_child(garage_66)
	await get_tree().process_frame
	var seg_bars_garage: Array[Node] = garage_66._cat_details_box.find_children("*", "SegmentedHpBar", true, false)
	assert(seg_bars_garage.size() == 3, "GarageScene must display 3 SegmentedHpBar widgets (Body, Arms, Legs)")
	assert_within_viewport_66.call(garage_66, "GarageScene")
	garage_66.queue_free()
	await get_tree().process_frame

	for sc_pair: Array in [
		["MapScene", "res://src/map/map_scene.tscn"],
		["HubScene", "res://src/hub/hub_scene.tscn"],
		["EventScene", "res://src/event/event_scene.tscn"]
	]:
		var sc_inst: Node = (load(String(sc_pair[1])) as PackedScene).instantiate()
		add_child(sc_inst)
		await get_tree().process_frame
		assert_within_viewport_66.call(sc_inst, String(sc_pair[0]))
		sc_inst.queue_free()
		await get_tree().process_frame

	# Check PauseMenu, SettingsPanel & TutorialOverlay bounds
	var pause_66: PauseMenu = PauseMenu.new()
	add_child(pause_66)
	pause_66.allowed = true
	pause_66.mode = &"BATTLE"
	assert(pause_66.open(), "PauseMenu must open for bounds check")
	await get_tree().process_frame
	assert_within_viewport_66.call(pause_66._main_panel, "PauseMenu")
	pause_66._main_panel.visible = false
	pause_66._settings_panel.open_panel()
	await get_tree().process_frame
	assert_within_viewport_66.call(pause_66._settings_panel, "SettingsPanel")
	pause_66.close()
	pause_66.queue_free()
	await get_tree().process_frame

	var tut_66: TutorialOverlay = TutorialOverlay.show_reference(self, &"DODGE_CONTROLS")
	if tut_66 != null:
		await get_tree().process_frame
		assert_within_viewport_66.call(tut_66, "TutorialOverlay")
		tut_66.confirm_and_close()
		await get_tree().process_frame

	# 34.3 SceneManager 0.25s transitions + headless instant fallback + interruption safety
	var root_66: SceneManager = (load("res://src/core/game_root.tscn") as PackedScene).instantiate() as SceneManager
	add_child(root_66)
	await get_tree().process_frame
	assert(root_66.current_scene_key == &"HUB" and not root_66.is_transitioning, "GameRoot must boot to HUB instantly")

	# Headless default instant transition
	root_66.change_scene(&"MAP", {})
	assert(root_66.current_scene_key == &"MAP" and root_66._current_scene is MapScene and not root_66.is_transitioning, "Headless change_scene must swap synchronously")
	await get_tree().process_frame

	# Forced animated 0.25s transition
	root_66._force_animated_transitions_for_test = true
	root_66.change_scene(&"GARAGE", {})
	assert(root_66.is_transitioning and root_66._transition_layer.visible, "Animated transition must activate SceneTransitionLayer")
	assert(root_66._transition_tween != null and root_66._transition_tween.is_valid(), "Animated transition must run active Tween")
	await get_tree().create_timer(0.35).timeout
	assert(not root_66.is_transitioning and not root_66._transition_layer.visible, "Animated transition must complete and hide overlay")
	assert(root_66.current_scene_key == &"GARAGE" and root_66._current_scene is GarageScene, "Scene must swap to GARAGE after transition")

	# Interruption safety: rapid back-to-back change_scene
	root_66.change_scene(&"MAP", {})
	root_66.change_scene(&"HUB", {})
	await get_tree().create_timer(0.35).timeout
	assert(not root_66.is_transitioning and root_66.current_scene_key == &"HUB" and root_66._current_scene is HubScene, "Interrupted transition must cleanly land on final requested scene HUB")

	root_66.queue_free()
	await get_tree().process_frame

	print("[34] Issue #66: Unified Pixel Theme, Typography, Segmented HP, VU-Meter & Scene Transitions verified OK")

	# 35. Verify Web Fullscreen & Landscape Shell + PWA Config + GameSettings Sync (Issue #77)
	var web_shell_path: String = "res://tools/web_shell.html"
	assert(FileAccess.file_exists(web_shell_path), "Custom Web shell tools/web_shell.html must exist")
	var web_shell_html: String = FileAccess.get_file_as_string(web_shell_path)
	for token: String in [
		"$GODOT_PROJECT_NAME",
		"$GODOT_HEAD_INCLUDE",
		"$GODOT_CONFIG",
		"$GODOT_URL",
		"$GODOT_THREADS_ENABLED",
		"$GODOT_SPLASH",
		"viewport-fit=cover",
		"apple-mobile-web-app-capable",
		"bremen-fs-btn",
		"bremen-fs-toast",
		"requestFullscreen",
		"orientation.lock",
		"orientation.unlock",
		"BremenFullscreen",
		"is-fullscreen"
	]:
		assert(web_shell_html.contains(token), "web_shell.html must contain: " + token)

	var export_cfg_text: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	assert(export_cfg_text.contains('html/custom_html_shell="res://tools/web_shell.html"'), "Web preset must reference custom_html_shell")
	assert(export_cfg_text.contains("progressive_web_app/enabled=true"), "Web preset must enable PWA")
	assert(export_cfg_text.contains("progressive_web_app/display=0"), "Web preset PWA display must be Fullscreen (0)")
	assert(export_cfg_text.contains("progressive_web_app/orientation=1"), "Web preset PWA orientation must be Landscape (1)")

	var gs_77: GameSettings = GameSettings.new()
	var gs_77_changes: Array[int] = [0]
	gs_77.changed.connect(func() -> void:
		gs_77_changes[0] += 1
	)
	gs_77.apply_display(false)
	gs_77.register_web_fullscreen_listener()
	assert(gs_77.sync_fullscreen_from_platform() == false, "Headless sync_fullscreen_from_platform must keep false")
	gs_77._on_web_fullscreen_changed([true])
	assert(gs_77.fullscreen and gs_77_changes[0] == 1, "_on_web_fullscreen_changed([true]) must update fullscreen and emit changed")
	gs_77._on_web_fullscreen_changed([true])
	assert(gs_77_changes[0] == 1, "Duplicate _on_web_fullscreen_changed([true]) must not re-emit changed")
	gs_77._on_web_fullscreen_changed([false])
	assert(not gs_77.fullscreen and gs_77_changes[0] == 2, "_on_web_fullscreen_changed([false]) must reset fullscreen and emit changed")
	print("[35] Issue #77: Web Fullscreen & Landscape Shell, PWA Export Config & GameSettings Sync verified OK")

	# 36. Verify Issue #79: Buttons in HBoxContainer keep text minimum width (not collapsed to 12px)
	var probe_btn_default: Button = Button.new()
	probe_btn_default.text = "⚙ НАСТРОЙКИ"
	probe_btn_default.add_theme_font_size_override("font_size", 10)
	UiTheme.apply_button(probe_btn_default, &"default")
	assert(not probe_btn_default.clip_text, "UiTheme.apply_button default must leave clip_text=false")
	assert(probe_btn_default.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, "UiTheme.apply_button default must use OVERRUN_NO_TRIMMING")
	assert(probe_btn_default.get_combined_minimum_size().x >= 40.0, "Default button minimum width must include text width, got " + str(probe_btn_default.get_combined_minimum_size().x))
	probe_btn_default.queue_free()

	var probe_btn_clip: Button = Button.new()
	probe_btn_clip.text = "Длинный текст кнопки"
	probe_btn_clip.add_theme_font_size_override("font_size", 10)
	UiTheme.apply_button(probe_btn_clip, &"default", Color(-1.0, -1.0, -1.0, -1.0), true)
	assert(probe_btn_clip.clip_text and probe_btn_clip.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, "UiTheme.apply_button with clip_overflow=true must enable ellipsis clipping")
	probe_btn_clip.queue_free()

	var assert_buttons_readable_79: Callable = func(root_ctrl: Node, label_ctx: String) -> void:
		var q: Array[Dictionary] = [{"node": root_ctrl, "in_scroll": false}]
		while not q.is_empty():
			var item: Dictionary = q.pop_front() as Dictionary
			var cur: Node = item["node"] as Node
			var in_scroll: bool = bool(item["in_scroll"])
			if cur is Control:
				var c: Control = cur as Control
				if not c.visible:
					continue
				if c is Button:
					var b: Button = c as Button
					var trimmed: String = b.text.strip_edges()
					if not trimmed.is_empty():
						var min_w: float = 32.0 if trimmed.length() >= 3 else 16.0
						assert(b.size.x >= min_w, label_ctx + " button collapsed: " + b.text + " width=" + str(b.size.x))
						if not in_scroll:
							var r: Rect2 = b.get_global_rect()
							assert(
								r.position.x >= -1.0 and r.position.y >= -1.0
								and r.position.x + r.size.x <= 641.0 and r.position.y + r.size.y <= 361.0,
								label_ctx + " button out of 640x360 bounds: " + b.text + " rect=" + str(r)
							)
				if c is ScrollContainer:
					in_scroll = true
			for ch: Node in cur.get_children():
				q.append({"node": ch, "in_scroll": in_scroll})

	var prev_dev_menu_79: bool = SaveManager.settings.dev_menu_enabled if SaveManager.settings != null else false
	if SaveManager.settings != null:
		SaveManager.settings.dev_menu_enabled = true

	SaveManager.start_new_run(797979)
	for ally_id_79: String in ["HOUND", "MULE", "COCK"]:
		if not SaveManager.has_party_member(ally_id_79):
			SaveManager.recruit_cat(ally_id_79)
	if not SaveManager.party.is_empty() and SaveManager.party[0].body_part != null:
		SaveManager.party[0].body_part.current_hp = maxi(1, SaveManager.party[0].body_part.current_hp - 10)
	SaveManager.spare_parts_inventory.append({"part_id": "felix_arms", "current_hp": 10})
	SaveManager.map_graph = MapGenerator.generate_sector_dag(SaveManager.run_seed, SaveManager.current_sector)

	# HubScene + DevMenuBar
	var hub_79: HubScene = (load("res://src/hub/hub_scene.tscn") as PackedScene).instantiate() as HubScene
	add_child(hub_79)
	await get_tree().process_frame
	assert(hub_79._settings_btn != null and hub_79._settings_btn.size.x >= 50.0, "HubScene _settings_btn must not collapse, got " + str(hub_79._settings_btn.size.x))
	assert(hub_79._dev_menu_bar != null and hub_79._dev_menu_bar.visible, "HubScene DevMenuBar must be visible when dev_menu_enabled=true")
	for dev_b: Button in [
		hub_79._dev_menu_bar._current_boss_btn,
		hub_79._dev_menu_bar._boss1_btn,
		hub_79._dev_menu_bar._boss2_btn,
		hub_79._dev_menu_bar._boss3_btn,
		hub_79._dev_menu_bar._boss4_btn
	]:
		assert(dev_b != null and dev_b.size.x >= 50.0, "DevMenuBar button collapsed: " + dev_b.text + " width=" + str(dev_b.size.x))
	assert_buttons_readable_79.call(hub_79, "HubScene")
	hub_79.queue_free()
	await get_tree().process_frame

	# GarageScene
	var garage_79: GarageScene = (load("res://src/garage/garage_scene.tscn") as PackedScene).instantiate() as GarageScene
	add_child(garage_79)
	await get_tree().process_frame
	assert(garage_79._repair_all_btn != null and garage_79._repair_all_btn.size.x >= 80.0, "GarageScene _repair_all_btn must not collapse, got " + str(garage_79._repair_all_btn.size.x))
	assert(garage_79._exit_btn != null and garage_79._exit_btn.size.x >= 70.0, "GarageScene _exit_btn must not collapse, got " + str(garage_79._exit_btn.size.x))
	assert_buttons_readable_79.call(garage_79, "GarageScene")
	garage_79.queue_free()
	await get_tree().process_frame

	# MapScene
	var map_79: MapScene = (load("res://src/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	add_child(map_79)
	await get_tree().process_frame
	for top_b: Button in map_79._top_bar_buttons:
		assert(top_b != null and top_b.size.x >= 36.0, "MapScene top bar button collapsed: " + top_b.text + " width=" + str(top_b.size.x))
	assert_buttons_readable_79.call(map_79, "MapScene")
	map_79.queue_free()
	await get_tree().process_frame

	# EpilogueScene Act 1
	var ep_79: EpilogueScene = (load("res://src/epilogue/epilogue_scene.tscn") as PackedScene).instantiate() as EpilogueScene
	ep_79.setup_epilogue({"act": 1})
	add_child(ep_79)
	await get_tree().process_frame
	assert(ep_79._skip_cabin_btn != null and ep_79._skip_cabin_btn.size.x >= 90.0, "EpilogueScene _skip_cabin_btn must not collapse, got " + str(ep_79._skip_cabin_btn.size.x))
	assert_buttons_readable_79.call(ep_79, "EpilogueScene")
	ep_79.queue_free()
	await get_tree().process_frame

	# CombatArena
	var arena_79: CombatArena = (load("res://src/combat/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	arena_79.setup_battle({"node_id": 79, "node_type": "COMBAT"})
	add_child(arena_79)
	await get_tree().process_frame
	assert_buttons_readable_79.call(arena_79, "CombatArena")
	arena_79.queue_free()
	await get_tree().process_frame

	if SaveManager.settings != null:
		SaveManager.settings.dev_menu_enabled = prev_dev_menu_79
	print("[36] Issue #79: Button sizing in HBoxContainer & DevMenuBar layout verified OK")

	# =========================================================================
	# [37] Issue #81: Unified Story Loop, Cyber-Trubadur Visuals & Replay/NG+
	# =========================================================================
	print("\n--- [37] VERIFYING ISSUE #81: UNIFIED STORY, CYBER-TRUBADUR VISUALS & REPLAY ---")

	# 37.1 Cyber-Trubadur sprites & portraits exist and load; boss_censor uses boss_trubadur
	for trub_sp: String in [
		"res://assets/sprites/enemies/boss_trubadur.png",
		"res://assets/sprites/enemies/boss_trubadur_body.png",
		"res://assets/sprites/enemies/boss_trubadur_arms.png",
		"res://assets/sprites/enemies/boss_trubadur_legs.png",
		"res://assets/sprites/portraits/trubadur_normal.png",
		"res://assets/sprites/portraits/trubadur_battle.png",
		"res://assets/sprites/portraits/trubadur_glitch.png",
		"res://assets/sprites/portraits/trubadur_damaged.png"
	]:
		assert(ResourceLoader.exists(trub_sp), "Cyber-Trubadur visual asset must exist: " + trub_sp)
		assert(ResourceLoader.load(trub_sp) != null, "Cyber-Trubadur visual asset must load: " + trub_sp)

	var censor_81: EnemyData = DataCatalog.get_enemy("boss_censor")
	assert(censor_81 != null and censor_81.sprite_prefix == "boss_trubadur", "boss_censor must use boss_trubadur sprite_prefix")

	# 37.2 Replaced 1-fb-taubadur-win.ogv video loads cleanly
	assert(ResourceLoader.exists("res://assets/videos/1-fb-taubadur-win.ogv"), "1-fb-taubadur-win.ogv must exist")
	assert(ResourceLoader.load("res://assets/videos/1-fb-taubadur-win.ogv") is VideoStream, "1-fb-taubadur-win.ogv must load as VideoStream")

	# 37.3 Replay / NG+ Press & Atamansha victories advance Sector 1 -> Sector 2 -> Sector 3 cleanly
	var cap_sc_81: Array[StringName] = [&""]
	var cap_pl_81: Array[Dictionary] = [{}]
	var cb_81: Callable = func(sn: StringName, sp: Dictionary) -> void:
		cap_sc_81[0] = sn
		cap_pl_81[0] = sp
	EventBus.request_scene_change.connect(cb_81)

	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.COMPLETED)
	SaveManager.start_new_run(818181)
	assert(SaveManager.party.size() == 4 and SaveManager.has_party_member("COCK"), "Replay/NG+ run must start with full Quartet")
	assert(SaveManager.current_sector == 1, "Replay/NG+ run must start at Sector 1")

	var arena_81_packed: PackedScene = load("res://src/combat/combat_arena.tscn") as PackedScene
	var press_replay_81: CombatArena = arena_81_packed.instantiate() as CombatArena
	press_replay_81.setup_battle({"node_id": 811, "node_type": "BOSS", "boss_id": "boss_press", "biome_theme": "YELLOW"})
	add_child(press_replay_81)
	await get_tree().process_frame
	press_replay_81._enemies[0].body_part.current_hp = 0
	press_replay_81._handle_victory()
	press_replay_81._end_btn.pressed.emit()
	await get_tree().process_frame
	assert(cap_sc_81[0] == &"VIDEO" and cap_pl_81[0].get("next_scene", &"") == &"MAP", "Replay Press defeat must advance directly to Sector 2 MAP")
	assert(String(cap_pl_81[0].get("action_on_complete", "")) == "advance_sector", "Replay Press defeat must carry action_on_complete=advance_sector")
	press_replay_81.queue_free()
	await get_tree().process_frame

	SaveManager.advance_to_next_sector()
	assert(SaveManager.current_sector == 2, "Sector after Press must be 2")
	var atamansha_replay_81: CombatArena = arena_81_packed.instantiate() as CombatArena
	atamansha_replay_81.setup_battle({"node_id": 812, "node_type": "BOSS", "boss_id": "boss_atamansha", "biome_theme": "PURPLE"})
	add_child(atamansha_replay_81)
	await get_tree().process_frame
	atamansha_replay_81._enemies[0].body_part.current_hp = 0
	atamansha_replay_81._handle_victory()
	atamansha_replay_81._end_btn.pressed.emit()
	await get_tree().process_frame
	assert(cap_sc_81[0] == &"VIDEO" and cap_pl_81[0].get("next_scene", &"") == &"MAP", "Replay Atamansha defeat must advance directly to Sector 3 MAP")
	assert(String(cap_pl_81[0].get("action_on_complete", "")) == "advance_sector", "Replay Atamansha defeat must carry action_on_complete=advance_sector")
	atamansha_replay_81.queue_free()
	await get_tree().process_frame
	EventBus.request_scene_change.disconnect(cb_81)

	# 37.4 Sector 3 (7 floors, BLUE) BOSS spawns boss_censor (Cyber-Trubadur) with FinalBossController & boss_trubadur rig
	SaveManager.advance_to_next_sector()
	assert(SaveManager.current_sector == 3, "Sector after Atamansha must be 3")
	assert(SaveManager.map_graph.size() > 0 and int(SaveManager.map_graph[SaveManager.map_graph.size() - 1]["floor"]) == 7, "Sector 3 DAG must be shortened to 7 floors")

	var trub_arena_81: CombatArena = arena_81_packed.instantiate() as CombatArena
	trub_arena_81.mid_battle_dialogue_enabled = false
	trub_arena_81.setup_battle({"node_id": 813, "node_type": "BOSS"})
	add_child(trub_arena_81)
	await get_tree().process_frame
	assert(trub_arena_81._enemies.size() == 1 and trub_arena_81._enemies[0].is_final_boss(), "Sector 3 BOSS without explicit boss_id must spawn Cyber-Trubadur Final Boss")
	assert(trub_arena_81._enemies[0].data.enemy_id == &"boss_censor" and trub_arena_81._enemies[0].data.sprite_prefix == "boss_trubadur", "Sector 3 BOSS must be boss_censor with boss_trubadur visuals")
	assert(trub_arena_81._enemies[0].final_boss_controller != null, "Sector 3 BOSS must have FinalBossController initialized")
	assert(trub_arena_81._is_final_boss_battle(), "_is_final_boss_battle() must return true in Sector 3 BOSS")

	# 37.5 Background battle freeze & Ensemble Finisher QTE reentrancy guard
	trub_arena_81._begin_player_turn(0)
	trub_arena_81._ensemble_finisher_active = true
	var state_before_reentry: CombatFSM.State = trub_arena_81._fsm.current_state
	trub_arena_81._on_qte_completed(1.0, "ТЕСТ", 5)
	assert(trub_arena_81._fsm.current_state == state_before_reentry, "_on_qte_completed must be ignored while _ensemble_finisher_active is true")
	trub_arena_81._ensemble_finisher_active = false

	trub_arena_81._enemies[0].final_boss_controller.is_defeated = true
	trub_arena_81._handle_victory()
	assert(trub_arena_81._battle_ended, "_battle_ended must be true after _handle_victory()")
	assert(not trub_arena_81._dodge_arena.visible and not trub_arena_81._qte.visible and not trub_arena_81._action_box.visible, "Dodge/QTE/Action UI must all stay hidden after victory")
	trub_arena_81._on_qte_completed(1.0, "ТЕСТ", 5)
	trub_arena_81._advance_turn()
	trub_arena_81._on_dodge_finished(0)
	assert(trub_arena_81._fsm.current_state == CombatFSM.State.VICTORY, "Turn loop must stay frozen in VICTORY state after battle ends")
	assert(not trub_arena_81._dodge_arena.visible and not trub_arena_81._action_box.visible, "Background battle must never reopen action or dodge boxes after victory")
	trub_arena_81.queue_free()
	await get_tree().process_frame

	# 37.6 EpilogueScene Act 2 -> Act 3 (Victory Stats after credits)
	var ep_81: EpilogueScene = (load("res://src/epilogue/epilogue_scene.tscn") as PackedScene).instantiate() as EpilogueScene
	ep_81.setup_epilogue({"act": 2, "source": "final_boss_victory", "victory_stats": SaveManager.last_victory_stats})
	add_child(ep_81)
	await get_tree().process_frame
	assert(ep_81.get_current_act() == EpilogueScene.Act.CONCERT, "EpilogueScene must start in Act 2 CONCERT")
	ep_81._credits_scroll_y = -459.0
	ep_81._process(0.1)
	await get_tree().process_frame
	assert(ep_81.get_current_act() == EpilogueScene.Act.VICTORY_STATS, "Finishing credits must transition to Act 3 VICTORY_STATS")
	assert(ep_81._act3_root.visible and not ep_81._act2_root.visible, "Act 3 root must be visible and Act 2 hidden")
	assert(ep_81._stats_panel.position.y + ep_81._stats_panel.size.y <= 360.0, "Act 3 panel must fit strictly within 640x360")
	assert(ep_81.get_victory_stats_text().contains("СТАТИСТИКА ЗАБЕГА"), "Act 3 must display run statistics after credits")
	ep_81.queue_free()
	await get_tree().process_frame

	print("[37] Issue #81: Unified Story Loop, Cyber-Trubadur Visuals & Replay verified OK")

	# =========================================================================
	# [38] Release 1.0.0 Readiness Fixes
	# =========================================================================
	print("\n--- [38] VERIFYING RELEASE 1.0.0 READINESS FIXES ---")

	# 38.1 complete_run_victory() unlocks tape_bremen_triumph, concert_hall_liberated, and NG+ without double-increment in Epilogue
	SaveManager.hard_reset_all_progress()
	assert(not SaveManager.unlocked_tapes.has("tape_bremen_triumph"), "Fresh profile must not have tape_bremen_triumph")
	assert(SaveManager.highest_ng_cycle == 0, "Fresh profile must start with highest_ng_cycle == 0")
	SaveManager.start_new_run(3801)
	var v_stats_38: Dictionary = SaveManager.complete_run_victory()
	assert(SaveManager.unlocked_tapes.has("tape_bremen_triumph"), "complete_run_victory must unlock tape_bremen_triumph immediately")
	assert(SaveManager.story_progression.concert_hall_liberated, "complete_run_victory must mark concert_hall_liberated")
	assert(SaveManager.highest_ng_cycle == 1, "complete_run_victory must increment highest_ng_cycle to 1")
	assert(not SaveManager.has_active_run and not FileAccess.file_exists(SaveManager.RUN_SAVE_PATH), "complete_run_victory must clear current_run.json")

	var ep_38: EpilogueScene = (load("res://src/epilogue/epilogue_scene.tscn") as PackedScene).instantiate() as EpilogueScene
	ep_38.setup_epilogue({"act": 2, "source": "final_boss_victory", "victory_stats": v_stats_38})
	add_child(ep_38)
	await get_tree().process_frame
	assert(SaveManager.highest_ng_cycle == 1, "Entering Epilogue Act 2 right after complete_run_victory must NOT double-increment highest_ng_cycle")

	# 38.2 Epilogue Act 2 ignores stray mouse clicks & respects _act_input_lock_timer
	var lmb_ev: InputEventMouseButton = InputEventMouseButton.new()
	lmb_ev.button_index = MOUSE_BUTTON_LEFT
	lmb_ev.pressed = true
	ep_38._unhandled_input(lmb_ev)
	assert(ep_38.get_current_act() == EpilogueScene.Act.CONCERT, "Stray left click during Epilogue CONCERT must not skip credits")
	var space_ev: InputEventKey = InputEventKey.new()
	space_ev.keycode = KEY_SPACE
	space_ev.pressed = true
	ep_38._unhandled_input(space_ev)
	assert(ep_38.get_current_act() == EpilogueScene.Act.CONCERT, "Key press during _act_input_lock_timer must not skip CONCERT")
	ep_38._act_input_lock_timer = 0.0
	ep_38._unhandled_input(space_ev)
	assert(ep_38.get_current_act() == EpilogueScene.Act.VICTORY_STATS, "Key press after lock expires must advance CONCERT to VICTORY_STATS")
	ep_38.queue_free()
	await get_tree().process_frame

	# 38.3 EventScene._on_continue_pressed() must NOT recreate current_run.json when has_active_run == false
	SaveManager.delete_run_save()
	assert(not SaveManager.has_active_run and not FileAccess.file_exists(SaveManager.RUN_SAVE_PATH), "Run save must be absent before post-victory EventScene")
	var ev_38: EventScene = (load("res://src/event/event_scene.tscn") as PackedScene).instantiate() as EventScene
	ev_38.setup_event({"timeline": "res://data/dialogues/boss_postlude_sector3.dtl", "next_scene": &"HUB", "next_payload": {}})
	add_child(ev_38)
	await get_tree().process_frame
	var cap_ev_38: Array[StringName] = [&""]
	var cb_ev_38: Callable = func(sn: StringName, _pl: Dictionary) -> void:
		cap_ev_38[0] = sn
	EventBus.request_scene_change.connect(cb_ev_38)
	ev_38._on_continue_pressed()
	EventBus.request_scene_change.disconnect(cb_ev_38)
	assert(cap_ev_38[0] == &"HUB", "Post-victory EventScene must proceed to next_scene")
	assert(not SaveManager.has_active_run and not FileAccess.file_exists(SaveManager.RUN_SAVE_PATH), "Post-victory EventScene must NOT recreate current_run.json")
	ev_38.queue_free()
	await get_tree().process_frame

	# 38.4 Final Boss NG+ HP scaling + KO anti-softlock (no false ejection & revive button + phase break auto-revive)
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.COMPLETED)
	SaveManager.start_new_run(3804)
	SaveManager.ng_cycle = 2
	SaveManager.current_sector = 3
	var arena_38: CombatArena = (load("res://src/combat/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	arena_38.mid_battle_dialogue_enabled = false
	arena_38.setup_battle({"node_id": 384, "node_type": "BOSS", "boss_id": "boss_censor", "biome_theme": "BLUE"})
	add_child(arena_38)
	await get_tree().process_frame
	assert(not arena_38._bg_rect.visible, "Final Boss arena must display parallax BiomeBackground instead of static _bg_rect")
	assert(arena_38._biome_bg != null and arena_38._biome_bg.get_biome_id() == BiomeBackground.BIOME_SECTOR_4, "Final Boss arena must use BIOME_SECTOR_4")
	var fbc_38: FinalBossController = arena_38._enemies[0].final_boss_controller
	assert(fbc_38 != null, "Final Boss must have FinalBossController")
	var expected_p1_hp: int = int(round(150.0 * SaveManager.get_enemy_hp_mult()))
	assert(fbc_38.get_current_max_hp() == expected_p1_hp, "Final Boss NG+2 Phase 1 HP must scale to " + str(expected_p1_hp))

	# Knock out HOUND -> recruited IDs still include HOUND so no false ejection; revive button appears and revives
	arena_38._party[1].body_part.current_hp = 0
	assert(not arena_38._party[1].is_alive(), "HOUND must be KO for test")
	assert(arena_38._get_recruited_party_ids().has(&"HOUND"), "Recruited party IDs must retain KO members for phase gate check")
	arena_38._begin_player_turn(0)
	var found_revive_btn: Button = null
	for ch_38: Node in arena_38._action_box.get_children():
		if ch_38 is Button and ch_38.name == "FinalBossReviveButton":
			found_revive_btn = ch_38 as Button
			break
	assert(found_revive_btn != null, "FinalBossReviveButton must appear in _begin_player_turn when an ally is KO")
	var revived_list: Array[String] = arena_38._revive_ko_party_members(0.35, 0.25)
	assert(revived_list.size() == 1 and arena_38._party[1].is_alive(), "_revive_ko_party_members must revive KO HOUND")
	arena_38.queue_free()
	await get_tree().process_frame

	# 38.5 had_mule_before skips duplicate MULE rescue after Sector 2 wipe
	SaveManager.hard_reset_all_progress()
	SaveManager.set_story_phase(StoryProgressionData.StoryPhase.CYCLE_2_TRIO)
	SaveManager.start_new_run(3805)
	assert(SaveManager.has_party_member("MULE") and not SaveManager.has_party_member("COCK"), "CYCLE_2_TRIO run must have MULE without COCK")
	var press_38: CombatArena = (load("res://src/combat/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	press_38.setup_battle({"node_id": 385, "node_type": "BOSS", "boss_id": "boss_press", "biome_theme": "YELLOW"})
	add_child(press_38)
	await get_tree().process_frame
	press_38._enemies[0].body_part.current_hp = 0
	press_38._handle_victory()
	var cap_38_mule: Array[Dictionary] = [{}]
	var cb_38_mule: Callable = func(_sn: StringName, sp: Dictionary) -> void:
		cap_38_mule[0] = sp
	EventBus.request_scene_change.connect(cb_38_mule)
	press_38._end_btn.pressed.emit()
	EventBus.request_scene_change.disconnect(cb_38_mule)
	assert(cap_38_mule[0].get("next_scene", &"") == &"MAP" and String(cap_38_mule[0].get("action_on_complete", "")) == "advance_sector", "Press victory when MULE already recruited must advance directly to Sector 2")
	press_38.queue_free()
	await get_tree().process_frame

	# 38.6 Dialogue SFX integrity (no missing qte_hit.wav)
	for dtl_38: String in [
		"res://data/dialogues/boss_postlude_sputnik_solo.dtl",
		"res://data/dialogues/boss_postlude_trubadur_trio.dtl",
		"res://data/dialogues/boss_postlude_trubadur_quartet.dtl"
	]:
		var dtl_txt: String = FileAccess.get_file_as_string(dtl_38)
		assert(not dtl_txt.contains("qte_hit.wav"), "Broken qte_hit.wav reference must not remain in " + dtl_38)
	assert(ResourceLoader.exists("res://assets/audio/sfx/qte_perfect.wav"), "qte_perfect.wav must exist")

	# 38.7 Export config & PWA icons + DevMenuBar Prologue/Final buttons
	var exp_txt_38: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	assert(exp_txt_38.contains("product_version=\"1.0.0\""), "Windows export preset must specify product_version 1.0.0")
	assert(exp_txt_38.contains("tools/verify_all_systems.gd"), "Export presets must exclude test scripts from release .pck")
	for pwa_icon: String in [
		"res://assets/sprites/ui/pwa_icon_144.png",
		"res://assets/sprites/ui/pwa_icon_180.png",
		"res://assets/sprites/ui/pwa_icon_512.png"
	]:
		assert(exp_txt_38.contains(pwa_icon), "export_presets.cfg must reference " + pwa_icon)
		assert(ResourceLoader.exists(pwa_icon), "PWA icon must exist: " + pwa_icon)

	var dev_bar_38: DevMenuBar = DevMenuBar.new()
	add_child(dev_bar_38)
	await get_tree().process_frame
	var cap_dev_38: Array[Dictionary] = [{}]
	var cb_dev_38: Callable = func(_sn: StringName, sp: Dictionary) -> void:
		cap_dev_38[0] = sp
	EventBus.request_scene_change.connect(cb_dev_38)
	dev_bar_38._boss3_btn.pressed.emit()
	assert(String((cap_dev_38[0].get("next_payload", {}) as Dictionary).get("boss_id", "")) == "boss_satellite", "DevMenuBar _boss3_btn must jump to Prologue boss_satellite")
	dev_bar_38._boss4_btn.pressed.emit()
	assert(String((cap_dev_38[0].get("next_payload", {}) as Dictionary).get("boss_id", "")) == "boss_censor", "DevMenuBar _boss4_btn must jump to Final boss_censor")
	EventBus.request_scene_change.disconnect(cb_dev_38)
	dev_bar_38.queue_free()
	await get_tree().process_frame

	print("[38] Release 1.0.0 Readiness Fixes verified OK")

	AudioManager.stop_music()
	await get_tree().process_frame
	SaveManager.delete_run_save()
	SaveManager.cleanup_test_save_files()
	print("=== ALL SYSTEMS VERIFIED SUCCESSFULLY WITH 0 ERRORS ===")
	get_tree().quit(0)
