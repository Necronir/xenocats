class_name GameSettings
extends RefCounted

## GameSettings: Модель пользовательских настроек звука, экрана и подсказок обучения (user://settings.cfg)

signal changed()

const DEFAULT_PATH: String = "user://settings.cfg"

var master_volume: float = 1.0
var music_volume: float = 0.85
var sfx_volume: float = 0.90
var fullscreen: bool = false
var crt_overlay_enabled: bool = false
var tutorials_enabled: bool = true
var strict_weight_limit: bool = false
var touch_controls_enabled: bool = false
var dev_menu_enabled: bool = false
var seen_tutorials: Array[String] = []
var _web_fs_callback: JavaScriptObject = null

func _init() -> void:
	touch_controls_enabled = _default_touch_controls()

static func _default_touch_controls() -> bool:
	return (
		DisplayServer.is_touchscreen_available()
		or OS.has_feature("mobile")
		or OS.has_feature("web_android")
		or OS.has_feature("web_ios")
	)

func load_from_disk(path: String = DEFAULT_PATH) -> bool:
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK:
		return false

	master_volume = clampf(float(cfg.get_value("audio", "master", 1.0)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music", 0.85)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", 0.90)), 0.0, 1.0)
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	crt_overlay_enabled = bool(cfg.get_value("display", "crt_overlay", false))
	tutorials_enabled = bool(cfg.get_value("tutorial", "enabled", true))
	strict_weight_limit = bool(cfg.get_value("gameplay", "strict_weight_limit", false))
	touch_controls_enabled = bool(cfg.get_value("gameplay", "touch_controls", _default_touch_controls()))
	dev_menu_enabled = bool(cfg.get_value("gameplay", "dev_menu_enabled", false))

	seen_tutorials.clear()
	var raw_seen: Variant = cfg.get_value("tutorial", "seen", [])
	if raw_seen is Array:
		for item: Variant in raw_seen as Array:
			var s: String = String(item)
			if s != "" and not seen_tutorials.has(s):
				seen_tutorials.append(s)
	return true

func save_to_disk(path: String = DEFAULT_PATH) -> bool:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "crt_overlay", crt_overlay_enabled)
	cfg.set_value("tutorial", "enabled", tutorials_enabled)
	cfg.set_value("gameplay", "strict_weight_limit", strict_weight_limit)
	cfg.set_value("gameplay", "touch_controls", touch_controls_enabled)
	cfg.set_value("gameplay", "dev_menu_enabled", dev_menu_enabled)
	cfg.set_value("tutorial", "seen", seen_tutorials.duplicate())
	return cfg.save(path) == OK

func set_bus_linear(bus_name: StringName, linear_val: float) -> void:
	var v: float = clampf(linear_val, 0.0, 1.0)
	if bus_name == AudioManager.BUS_MASTER:
		master_volume = v
	elif bus_name == AudioManager.BUS_MUSIC:
		music_volume = v
	elif bus_name == AudioManager.BUS_SFX:
		sfx_volume = v

	AudioManager._ensure_audio_buses()
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		if v <= 0.001:
			AudioServer.set_bus_mute(idx, true)
			AudioServer.set_bus_volume_db(idx, -80.0)
		else:
			AudioServer.set_bus_mute(idx, false)
			AudioServer.set_bus_volume_db(idx, linear_to_db(v))
	changed.emit()

func apply_audio() -> void:
	set_bus_linear(AudioManager.BUS_MASTER, master_volume)
	set_bus_linear(AudioManager.BUS_MUSIC, music_volume)
	set_bus_linear(AudioManager.BUS_SFX, sfx_volume)

func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	apply_display(true)
	changed.emit()

func set_crt_overlay_enabled(enabled: bool) -> void:
	crt_overlay_enabled = enabled
	changed.emit()

func set_touch_controls_enabled(enabled: bool) -> void:
	touch_controls_enabled = enabled
	changed.emit()

func set_dev_menu_enabled(enabled: bool) -> void:
	dev_menu_enabled = enabled
	changed.emit()

## Синхронизирует флаг fullscreen с фактическим состоянием окна или браузера (Issue #77)
func sync_fullscreen_from_platform() -> bool:
	if DisplayServer.get_name() == "headless":
		return fullscreen
	if OS.has_feature("web"):
		var res: Variant = JavaScriptBridge.eval(
			"Boolean(window.BremenFullscreen ? window.BremenFullscreen.isFullscreen() : (document.fullscreenElement || document.webkitFullscreenElement))",
			true
		)
		var actual_web: bool = bool(res)
		if actual_web != fullscreen:
			fullscreen = actual_web
			changed.emit()
		return fullscreen
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	var actual_desk: bool = (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)
	if actual_desk != fullscreen:
		fullscreen = actual_desk
		changed.emit()
	return fullscreen

## Регистрирует callback браузерного fullscreenchange для синхронизации настроек (Issue #77)
func register_web_fullscreen_listener() -> void:
	if DisplayServer.get_name() == "headless" or not OS.has_feature("web"):
		return
	if _web_fs_callback == null:
		_web_fs_callback = JavaScriptBridge.create_callback(_on_web_fullscreen_changed)
	var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
	if win != null:
		win.set(&"_bremenOnFullscreenChange", _web_fs_callback)

func _on_web_fullscreen_changed(args: Array) -> void:
	var is_fs: bool = (args.size() > 0 and bool(args[0]))
	if fullscreen != is_fs:
		fullscreen = is_fs
		changed.emit()

func apply_display(from_user_action: bool = true) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web"):
		if not from_user_action:
			sync_fullscreen_from_platform()
			return
		var method_name: String = "enter()" if fullscreen else "exit()"
		var handled_res: Variant = JavaScriptBridge.eval(
			"window.BremenFullscreen ? (window.BremenFullscreen." + method_name + ", true) : false",
			true
		)
		if bool(handled_res):
			return
	if OS.has_feature("android") or OS.has_feature("ios"):
		if fullscreen:
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	var target_mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN
		if fullscreen
		else DisplayServer.WINDOW_MODE_WINDOWED
	)
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)

func apply_all() -> void:
	apply_audio()
	apply_display(false)

func is_tutorial_needed(tutorial_id: StringName) -> bool:
	var key: String = String(tutorial_id)
	return tutorials_enabled and key != "" and not seen_tutorials.has(key)

func mark_tutorial_seen(tutorial_id: StringName) -> void:
	var key: String = String(tutorial_id)
	if key != "" and not seen_tutorials.has(key):
		seen_tutorials.append(key)
		changed.emit()

func reset_tutorials() -> void:
	seen_tutorials.clear()
	tutorials_enabled = true
	changed.emit()

