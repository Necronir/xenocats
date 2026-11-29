class_name BiomeBackground
extends Control

## BiomeBackground: Многослойный параллакс-контроллер биомов с анимированным маяком и частицами (Issue #60)

const VIEWPORT_W: float = 640.0
const VIEWPORT_H: float = 360.0
const TOWER_ORIGIN_Y: float = 28.0

const BIOME_SECTOR_1: StringName = &"sector1"
const BIOME_SECTOR_2: StringName = &"sector2"
const BIOME_SECTOR_3: StringName = &"sector3"
const BIOME_SECTOR_4: StringName = &"sector4"
const BIOME_HUB: StringName = &"hub"

const BIOME_SPECS: Dictionary = {
	&"sector1": {
		"cloud_speed": 10.5,
		"beacon_local_y": 40.0,
		"beacon_color": Color(1.0, 0.56, 0.22, 1.0),
		"ring_color": Color(1.0, 0.68, 0.32, 0.65),
		"pulse_freq": 1.6,
		"win_color": Color(0.95, 0.58, 0.24, 0.72),
		"fx_kind": &"ember"
	},
	&"sector2": {
		"cloud_speed": 13.5,
		"beacon_local_y": 36.0,
		"beacon_color": Color(1.0, 0.32, 0.58, 1.0),
		"ring_color": Color(0.95, 0.38, 0.72, 0.68),
		"pulse_freq": 2.1,
		"win_color": Color(0.95, 0.38, 0.68, 0.75),
		"fx_kind": &"rain"
	},
	&"sector3": {
		"cloud_speed": 15.5,
		"beacon_local_y": 32.0,
		"beacon_color": Color(0.32, 0.92, 1.0, 1.0),
		"ring_color": Color(0.35, 0.92, 1.0, 0.75),
		"pulse_freq": 2.6,
		"win_color": Color(0.35, 0.88, 1.0, 0.75),
		"fx_kind": &"radio"
	},
	&"sector4": {
		"cloud_speed": 18.0,
		"beacon_local_y": 31.0,
		"beacon_color": Color(0.38, 0.86, 1.0, 1.0),
		"ring_color": Color(0.55, 0.78, 1.0, 0.8),
		"pulse_freq": 3.1,
		"win_color": Color(0.45, 0.85, 1.0, 0.8),
		"fx_kind": &"storm"
	},
	&"hub": {
		"cloud_speed": 5.5,
		"beacon_local_y": 46.0,
		"beacon_color": Color(1.0, 0.76, 0.28, 1.0),
		"ring_color": Color(1.0, 0.82, 0.42, 0.62),
		"pulse_freq": 1.25,
		"win_color": Color(1.0, 0.75, 0.32, 0.72),
		"fx_kind": &"campfire"
	}
}

var _biome_id: StringName = BIOME_SECTOR_1
var _dim_color: Color = Color.WHITE
var _anim_time: float = 0.0
var _cloud_scroll_x: float = 0.0
var _parallax_scroll_x: float = 0.0
var _hierarchy_built: bool = false

var _backdrop_root: Control = null
var _sky_rect: TextureRect = null
var _clouds_layer: Node2D = null
var _clouds_tile_a: Sprite2D = null
var _clouds_tile_b: Sprite2D = null
var _tower_layer: Node2D = null
var _tower_sprite: Sprite2D = null
var _beacon_fx: _BeaconFxNode = null
var _beacon_glow_sprite: Sprite2D = null
var _city_layer: Node2D = null
var _city_tile_a: Sprite2D = null
var _city_tile_b: Sprite2D = null
var _city_lights_fx: _CityLightsFxNode = null
var _ground_layer: Node2D = null
var _ground_tile_a: Sprite2D = null
var _ground_tile_b: Sprite2D = null
var _ground_fx: _GroundFxNode = null
var _particles_layer: Node2D = null
var _particle_nodes: Array[CPUParticles2D] = []


class _BeaconFxNode extends Node2D:
	var owner_bg: BiomeBackground = null

	func _draw() -> void:
		if owner_bg == null:
			return
		var spec: Dictionary = owner_bg._get_spec()
		var tip_y: float = float(spec.get("beacon_local_y", 40.0))
		var b_col: Color = spec.get("beacon_color", Color.CYAN) as Color
		var r_col: Color = spec.get("ring_color", Color.CYAN) as Color
		var freq: float = float(spec.get("pulse_freq", 1.8))
		var t: float = owner_bg.get_anim_time()

		var pulse: float = 0.5 + 0.5 * sin(t * freq * TAU)
		var halo_r: float = 3.0 + pulse * 4.0
		var halo_col: Color = Color(b_col.r, b_col.g, b_col.b, 0.16 + 0.22 * pulse)
		draw_circle(Vector2(0.0, tip_y), halo_r, halo_col)
		draw_circle(Vector2(0.0, tip_y), 2.0 + pulse * 0.8, Color(b_col.r, b_col.g, b_col.b, 0.72 + 0.25 * pulse))
		draw_rect(Rect2(-1.0, tip_y - 1.0, 2.0, 2.0), Color(1.0, 0.98, 0.92, 0.95))

		# Two staggered expanding concentric radio signal rings
		for ring_idx: int in range(2):
			var phase: float = fposmod(t * (freq * 0.42) + float(ring_idx) * 0.5, 1.0)
			var radius: float = 4.0 + phase * 32.0
			var alpha: float = (1.0 - phase) * (1.0 - phase) * r_col.a
			if alpha > 0.02:
				var arc_col: Color = Color(r_col.r, r_col.g, r_col.b, alpha)
				draw_arc(Vector2(0.0, tip_y), radius, 0.0, TAU, 24, arc_col, 1.0)

		# Blinking aircraft warning LEDs along tower lattice
		for led_i: int in range(3):
			var led_y: float = tip_y + 18.0 + float(led_i) * 20.0
			if led_y < 116.0:
				var blink: float = 0.25 + 0.75 * maxf(0.0, sin(t * 2.8 - float(led_i) * 1.3))
				var led_col: Color = Color(b_col.r, b_col.g, b_col.b, blink * 0.85)
				draw_rect(Rect2(-1.0, led_y, 2.0, 2.0), led_col)


class _CityLightsFxNode extends Node2D:
	var owner_bg: BiomeBackground = null
	var light_points: Array[Vector2] = []

	func _draw() -> void:
		if owner_bg == null or light_points.is_empty():
			return
		var spec: Dictionary = owner_bg._get_spec()
		var base_col: Color = spec.get("win_color", Color.ORANGE) as Color
		var t: float = owner_bg.get_anim_time()
		for copy_idx: int in range(2):
			var offset_x: float = float(copy_idx) * BiomeBackground.VIEWPORT_W
			for i: int in range(light_points.size()):
				var pt: Vector2 = light_points[i]
				var flicker: float = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * (1.1 + float(i % 5) * 0.37) + float(i) * 1.9))
				var col: Color = Color(base_col.r, base_col.g, base_col.b, base_col.a * flicker)
				draw_rect(Rect2(pt.x + offset_x, pt.y, 2.0, 2.0), col)


class _GroundFxNode extends Node2D:
	var owner_bg: BiomeBackground = null

	func _draw() -> void:
		if owner_bg == null:
			return
		var bid: StringName = owner_bg.get_biome_id()
		var t: float = owner_bg.get_anim_time()
		var spec: Dictionary = owner_bg._get_spec()
		var accent: Color = spec.get("beacon_color", Color.ORANGE) as Color

		for copy_idx: int in range(2):
			var ox: float = float(copy_idx) * BiomeBackground.VIEWPORT_W
			if bid == BiomeBackground.BIOME_HUB:
				var breath: float = 0.5 + 0.5 * sin(t * 2.6)
				var r_x: float = 54.0 + breath * 8.0
				var c_outer: Color = Color(1.0, 0.58, 0.18, 0.07 + 0.04 * breath)
				var c_inner: Color = Color(1.0, 0.78, 0.35, 0.11 + 0.05 * breath)
				draw_circle(Vector2(320.0 + ox, 316.0), r_x * 0.55, c_outer)
				draw_circle(Vector2(320.0 + ox, 318.0), r_x * 0.25, c_inner)
			elif bid == BiomeBackground.BIOME_SECTOR_2:
				var shimmer: float = 0.5 + 0.5 * sin(t * 2.2)
				var p_col: Color = Color(accent.r, accent.g, accent.b, 0.12 + 0.10 * shimmer)
				draw_rect(Rect2(96.0 + ox, 178.0, 28.0, 1.0), p_col)
				draw_rect(Rect2(266.0 + ox, 198.0, 36.0, 1.0), p_col)
				draw_rect(Rect2(446.0 + ox, 184.0, 32.0, 1.0), p_col)
			elif bid == BiomeBackground.BIOME_SECTOR_3 or bid == BiomeBackground.BIOME_SECTOR_4:
				var wave: float = 0.5 + 0.5 * sin(t * 3.0)
				var s_col: Color = Color(accent.r, accent.g, accent.b, 0.10 + 0.10 * wave)
				for cx: int in range(16, 640, 128):
					draw_rect(Rect2(float(cx) + ox, 166.0, 2.0, 18.0), s_col)


static func biome_id_for_sector(sector: int, story_phase: int = -1) -> StringName:
	var sec: int = clampi(sector, 1, 4)
	if story_phase == int(StoryProgressionData.StoryPhase.CYCLE_0_SOLO_CAT) and sec == 1:
		return BIOME_SECTOR_3
	match sec:
		1:
			return BIOME_SECTOR_1
		2:
			return BIOME_SECTOR_2
		3:
			return BIOME_SECTOR_3
		4:
			return BIOME_SECTOR_4
	return BIOME_SECTOR_1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = Vector2(VIEWPORT_W, VIEWPORT_H)
	_ensure_node_hierarchy()
	_rebuild_biome()


func setup_biome(biome_id: StringName, dim_color: Color = Color.WHITE) -> void:
	_biome_id = _normalize_biome_id(biome_id)
	_dim_color = dim_color
	if _hierarchy_built or is_node_ready():
		_ensure_node_hierarchy()
		_rebuild_biome()


func set_parallax_offset(scroll_x: float) -> void:
	_parallax_scroll_x = scroll_x
	_apply_layer_positions()


func set_dim_color(color: Color) -> void:
	_dim_color = color
	if _backdrop_root != null:
		_backdrop_root.modulate = _dim_color


func get_biome_id() -> StringName:
	return _biome_id


func get_anim_time() -> float:
	return _anim_time


func get_cloud_scroll_x() -> float:
	return _cloud_scroll_x


func get_particle_nodes() -> Array[CPUParticles2D]:
	return _particle_nodes.duplicate()


func is_pause_safe() -> bool:
	if process_mode != Node.PROCESS_MODE_PAUSABLE:
		return false
	for check_node: Node in [
		_backdrop_root,
		_clouds_layer,
		_tower_layer,
		_city_layer,
		_ground_layer,
		_particles_layer,
		_beacon_glow_sprite
	]:
		if check_node != null and check_node.process_mode != Node.PROCESS_MODE_PAUSABLE:
			return false
	for p: CPUParticles2D in _particle_nodes:
		if not is_instance_valid(p) or p.process_mode != Node.PROCESS_MODE_PAUSABLE:
			return false
	return true


func _process(delta: float) -> void:
	_anim_time += delta
	var spec: Dictionary = _get_spec()
	var cloud_speed: float = float(spec.get("cloud_speed", 10.0))
	_cloud_scroll_x = fposmod(_cloud_scroll_x + cloud_speed * delta, VIEWPORT_W)
	_apply_layer_positions()
	_update_beacon_glow()
	if _beacon_fx != null:
		_beacon_fx.queue_redraw()
	if _city_lights_fx != null:
		_city_lights_fx.queue_redraw()
	if _ground_fx != null:
		_ground_fx.queue_redraw()


func _normalize_biome_id(biome_id: StringName) -> StringName:
	if BIOME_SPECS.has(biome_id):
		return biome_id
	return BIOME_SECTOR_1


func _get_spec() -> Dictionary:
	return BIOME_SPECS.get(_biome_id, BIOME_SPECS[BIOME_SECTOR_1]) as Dictionary


func _ensure_node_hierarchy() -> void:
	if _hierarchy_built:
		return
	_hierarchy_built = true

	_backdrop_root = Control.new()
	_backdrop_root.name = "BackdropRoot"
	_backdrop_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	_backdrop_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_backdrop_root)

	_sky_rect = TextureRect.new()
	_sky_rect.name = "SkyLayer"
	_sky_rect.process_mode = Node.PROCESS_MODE_PAUSABLE
	_sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_sky_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_backdrop_root.add_child(_sky_rect)

	_clouds_layer = Node2D.new()
	_clouds_layer.name = "CloudsLayer"
	_clouds_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_backdrop_root.add_child(_clouds_layer)
	_clouds_tile_a = _create_tile_sprite("CloudsTileA")
	_clouds_tile_b = _create_tile_sprite("CloudsTileB")
	_clouds_layer.add_child(_clouds_tile_a)
	_clouds_layer.add_child(_clouds_tile_b)

	_tower_layer = Node2D.new()
	_tower_layer.name = "TowerLayer"
	_tower_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_tower_layer.position = Vector2(VIEWPORT_W * 0.5, TOWER_ORIGIN_Y)
	_backdrop_root.add_child(_tower_layer)
	_tower_sprite = Sprite2D.new()
	_tower_sprite.name = "TowerSprite"
	_tower_sprite.process_mode = Node.PROCESS_MODE_PAUSABLE
	_tower_sprite.centered = false
	_tower_sprite.position = Vector2(-80.0, 0.0)
	_tower_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tower_layer.add_child(_tower_sprite)

	_beacon_fx = _BeaconFxNode.new()
	_beacon_fx.name = "BeaconFx"
	_beacon_fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	_beacon_fx.owner_bg = self
	_tower_layer.add_child(_beacon_fx)

	_beacon_glow_sprite = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEACON_TEX_PATH,
		Color(0.32, 0.92, 1.0, 0.7),
		Vector2(0.0, 40.0),
		Vector2.ONE,
		"BeaconAdditiveGlow"
	)
	_beacon_glow_sprite.process_mode = Node.PROCESS_MODE_PAUSABLE
	_tower_layer.add_child(_beacon_glow_sprite)

	_city_layer = Node2D.new()
	_city_layer.name = "CityLayer"
	_city_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_backdrop_root.add_child(_city_layer)
	_city_tile_a = _create_tile_sprite("CityTileA")
	_city_tile_b = _create_tile_sprite("CityTileB")
	_city_layer.add_child(_city_tile_a)
	_city_layer.add_child(_city_tile_b)

	_city_lights_fx = _CityLightsFxNode.new()
	_city_lights_fx.name = "CityLightsFx"
	_city_lights_fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	_city_lights_fx.owner_bg = self
	_city_layer.add_child(_city_lights_fx)

	_ground_layer = Node2D.new()
	_ground_layer.name = "GroundLayer"
	_ground_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_backdrop_root.add_child(_ground_layer)
	_ground_tile_a = _create_tile_sprite("GroundTileA")
	_ground_tile_b = _create_tile_sprite("GroundTileB")
	_ground_layer.add_child(_ground_tile_a)
	_ground_layer.add_child(_ground_tile_b)

	_ground_fx = _GroundFxNode.new()
	_ground_fx.name = "GroundFx"
	_ground_fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	_ground_fx.owner_bg = self
	_ground_layer.add_child(_ground_fx)

	_particles_layer = Node2D.new()
	_particles_layer.name = "ParticlesLayer"
	_particles_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_particles_layer)


func _create_tile_sprite(node_name: String) -> Sprite2D:
	var spr: Sprite2D = Sprite2D.new()
	spr.name = node_name
	spr.process_mode = Node.PROCESS_MODE_PAUSABLE
	spr.centered = false
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return spr


func _load_layer_texture(suffix: String) -> Texture2D:
	var path: String = "res://assets/sprites/backgrounds/bg_" + String(_biome_id) + suffix + ".png"
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	return null


func _rebuild_biome() -> void:
	if not _hierarchy_built:
		return

	_backdrop_root.modulate = _dim_color

	var sky_tex: Texture2D = _load_layer_texture("_sky")
	if sky_tex == null:
		sky_tex = _load_layer_texture("")
	_sky_rect.texture = sky_tex

	var clouds_tex: Texture2D = _load_layer_texture("_clouds")
	_clouds_tile_a.texture = clouds_tex
	_clouds_tile_b.texture = clouds_tex

	_tower_sprite.texture = _load_layer_texture("_tower")

	var city_tex: Texture2D = _load_layer_texture("_city")
	_city_tile_a.texture = city_tex
	_city_tile_b.texture = city_tex

	var ground_tex: Texture2D = _load_layer_texture("_ground")
	_ground_tile_a.texture = ground_tex
	_ground_tile_b.texture = ground_tex

	_populate_city_lights()
	_rebuild_particles()
	_apply_layer_positions()
	_update_beacon_glow()

	if _beacon_fx != null:
		_beacon_fx.queue_redraw()
	if _city_lights_fx != null:
		_city_lights_fx.queue_redraw()
	if _ground_fx != null:
		_ground_fx.queue_redraw()


func _populate_city_lights() -> void:
	if _city_lights_fx == null:
		return
	var pts: Array[Vector2] = []
	match _biome_id:
		BIOME_SECTOR_1:
			pts = [
				Vector2(18.0, 128.0), Vector2(82.0, 124.0), Vector2(154.0, 137.0),
				Vector2(226.0, 126.0), Vector2(416.0, 126.0), Vector2(446.0, 137.0),
				Vector2(520.0, 122.0), Vector2(592.0, 128.0)
			]
		BIOME_SECTOR_2:
			pts = [
				Vector2(52.0, 125.0), Vector2(84.0, 124.0), Vector2(154.0, 125.0),
				Vector2(246.0, 125.0), Vector2(392.0, 125.0), Vector2(488.0, 125.0),
				Vector2(520.0, 122.0), Vector2(588.0, 125.0)
			]
		BIOME_SECTOR_3, BIOME_SECTOR_4:
			pts = [
				Vector2(76.0, 124.0), Vector2(148.0, 124.0), Vector2(218.0, 128.0),
				Vector2(412.0, 128.0), Vector2(446.0, 124.0), Vector2(518.0, 124.0)
			]
		BIOME_HUB:
			pts = [
				Vector2(22.0, 130.0), Vector2(158.0, 131.0), Vector2(474.0, 144.0),
				Vector2(514.0, 144.0), Vector2(578.0, 128.0), Vector2(618.0, 126.0)
			]
	_city_lights_fx.light_points = pts


func _apply_layer_positions() -> void:
	if not _hierarchy_built:
		return

	var cloud_off: float = roundf(fposmod(-_cloud_scroll_x - _parallax_scroll_x * 0.05, VIEWPORT_W))
	if cloud_off >= VIEWPORT_W:
		cloud_off -= VIEWPORT_W
	_clouds_tile_a.position = Vector2(cloud_off - VIEWPORT_W, 0.0)
	_clouds_tile_b.position = Vector2(cloud_off, 0.0)

	_tower_layer.position = Vector2(roundf(VIEWPORT_W * 0.5 - _parallax_scroll_x * 0.06), TOWER_ORIGIN_Y)

	var city_off: float = roundf(fposmod(-_parallax_scroll_x * 0.16, VIEWPORT_W))
	if city_off >= VIEWPORT_W:
		city_off -= VIEWPORT_W
	_city_tile_a.position = Vector2(city_off - VIEWPORT_W, 0.0)
	_city_tile_b.position = Vector2(city_off, 0.0)
	if _city_lights_fx != null:
		_city_lights_fx.position = Vector2(city_off - VIEWPORT_W, 0.0)

	var ground_off: float = roundf(fposmod(-_parallax_scroll_x * 0.36, VIEWPORT_W))
	if ground_off >= VIEWPORT_W:
		ground_off -= VIEWPORT_W
	_ground_tile_a.position = Vector2(ground_off - VIEWPORT_W, 0.0)
	_ground_tile_b.position = Vector2(ground_off, 0.0)
	if _ground_fx != null:
		_ground_fx.position = Vector2(ground_off - VIEWPORT_W, 0.0)


func _update_beacon_glow() -> void:
	if _beacon_glow_sprite == null:
		return
	var spec: Dictionary = _get_spec()
	var tip_y: float = float(spec.get("beacon_local_y", 40.0))
	var b_col: Color = spec.get("beacon_color", Color.CYAN) as Color
	var freq: float = float(spec.get("pulse_freq", 1.8))
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * freq * TAU)
	_beacon_glow_sprite.position = Vector2(0.0, tip_y)
	_beacon_glow_sprite.scale = Vector2.ONE * (0.78 + 0.42 * pulse)
	_beacon_glow_sprite.modulate = Color(b_col.r, b_col.g, b_col.b, 0.46 + 0.42 * pulse)


func _rebuild_particles() -> void:
	if _particles_layer == null:
		return
	for ch: Node in _particles_layer.get_children():
		_particles_layer.remove_child(ch)
		ch.queue_free()
	_particle_nodes.clear()

	match _biome_id:
		BIOME_SECTOR_1:
			_add_biome_particle(_make_ash_particles())
			_add_biome_particle(_make_ember_particles())
		BIOME_SECTOR_2:
			_add_biome_particle(_make_rain_particles())
			_add_biome_particle(_make_haze_particles())
		BIOME_SECTOR_3:
			_add_biome_particle(_make_radio_static_particles(26, false))
			_add_biome_particle(_make_discharge_particles(14, false))
		BIOME_SECTOR_4:
			_add_biome_particle(_make_radio_static_particles(34, true))
			_add_biome_particle(_make_discharge_particles(20, true))
		BIOME_HUB:
			_add_biome_particle(_make_campfire_sparks())
			_add_biome_particle(_make_campfire_motes())


func _add_biome_particle(p: CPUParticles2D) -> void:
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.preprocess = 2.0
	p.emitting = true
	_particles_layer.add_child(p)
	_particle_nodes.append(p)


func _make_pixel_tex(w: int, h: int, pattern: PackedInt32Array) -> ImageTexture:
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for py: int in range(h):
		for px: int in range(w):
			var idx: int = py * w + px
			var alpha_int: int = pattern[idx] if idx < pattern.size() else 255
			if alpha_int > 0:
				img.set_pixel(px, py, Color(1.0, 1.0, 1.0, float(alpha_int) / 255.0))
	return ImageTexture.create_from_image(img)


func _make_fade_ramp(start_alpha: float, mid_alpha: float, end_alpha: float) -> Gradient:
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.8, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, start_alpha),
		Color(1.0, 1.0, 1.0, mid_alpha),
		Color(1.0, 1.0, 1.0, mid_alpha),
		Color(1.0, 1.0, 1.0, end_alpha)
	])
	return grad


func _make_ash_particles() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "AshParticles"
	p.position = Vector2(320.0, 145.0)
	p.amount = 22
	p.lifetime = 6.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(320.0, 105.0)
	p.direction = Vector2(1.0, 0.35)
	p.spread = 22.0
	p.gravity = Vector2(2.0, 3.0)
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 14.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.6
	p.texture = _make_pixel_tex(2, 2, PackedInt32Array([255, 190, 170, 0]))
	p.color = Color(0.78, 0.72, 0.66, 0.48)
	p.color_ramp = _make_fade_ramp(0.0, 1.0, 0.0)
	return p


func _make_ember_particles() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "EmberParticles"
	p.position = Vector2(320.0, 210.0)
	p.amount = 18
	p.lifetime = 4.2
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(310.0, 60.0)
	p.direction = Vector2(0.45, -1.0)
	p.spread = 26.0
	p.gravity = Vector2(3.0, -7.0)
	p.initial_velocity_min = 9.0
	p.initial_velocity_max = 20.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.4
	p.texture = _make_pixel_tex(2, 2, PackedInt32Array([255, 220, 220, 140]))
	p.color = Color(1.0, 0.62, 0.24, 0.72)
	p.color_ramp = _make_fade_ramp(0.0, 1.0, 0.0)
	return p


func _make_rain_particles() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "RainParticles"
	p.position = Vector2(320.0, 24.0)
	p.amount = 42
	p.lifetime = 2.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(330.0, 12.0)
	p.direction = Vector2(-0.14, 1.0)
	p.spread = 4.0
	p.gravity = Vector2(-8.0, 35.0)
	p.initial_velocity_min = 125.0
	p.initial_velocity_max = 165.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.0
	p.texture = _make_pixel_tex(2, 7, PackedInt32Array([
		0, 90,
		0, 170,
		110, 220,
		170, 240,
		210, 190,
		220, 110,
		150, 0
	]))
	p.color = Color(0.76, 0.56, 0.96, 0.36)
	p.color_ramp = _make_fade_ramp(0.2, 1.0, 0.0)
	return p


func _make_haze_particles() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "HazeParticles"
	p.position = Vector2(320.0, 175.0)
	p.amount = 14
	p.lifetime = 6.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(310.0, 50.0)
	p.direction = Vector2(1.0, -0.05)
	p.spread = 10.0
	p.gravity = Vector2(1.5, -1.0)
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 11.0
	p.scale_amount_min = 1.8
	p.scale_amount_max = 3.2
	p.texture = _make_pixel_tex(6, 4, PackedInt32Array([
		0, 70, 130, 130, 70, 0,
		80, 180, 220, 220, 180, 80,
		80, 170, 210, 210, 170, 80,
		0, 60, 110, 110, 60, 0
	]))
	p.color = Color(0.86, 0.36, 0.68, 0.16)
	p.color_ramp = _make_fade_ramp(0.0, 1.0, 0.0)
	return p


func _make_radio_static_particles(amount_count: int, is_summit: bool) -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "RadioStaticParticles"
	p.position = Vector2(320.0, 128.0)
	p.amount = amount_count
	p.lifetime = 1.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(310.0, 95.0)
	p.direction = Vector2(1.0, 0.0)
	p.spread = 6.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 12.0
	p.initial_velocity_max = 28.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.2
	p.texture = _make_pixel_tex(6, 1, PackedInt32Array([110, 220, 255, 255, 200, 90]))
	p.color = Color(0.42, 0.88, 1.0, 0.50 if is_summit else 0.42)
	p.color_ramp = _make_fade_ramp(0.0, 1.0, 0.0)
	return p


func _make_discharge_particles(amount_count: int, is_summit: bool) -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "DischargeParticles"
	p.position = Vector2(320.0, 84.0)
	p.amount = amount_count
	p.lifetime = 0.85
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(190.0 if is_summit else 150.0, 48.0)
	p.direction = Vector2(0.0, -1.0)
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 22.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.5
	p.texture = _make_pixel_tex(3, 3, PackedInt32Array([
		0, 220, 0,
		220, 255, 220,
		0, 220, 0
	]))
	p.color = Color(0.62, 0.96, 1.0, 0.78 if is_summit else 0.65)
	p.color_ramp = _make_fade_ramp(0.2, 1.0, 0.0)
	return p


func _make_campfire_sparks() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "CampfireSparks"
	p.position = Vector2(320.0, 325.0)
	p.amount = 26
	p.lifetime = 3.2
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(44.0, 12.0)
	p.direction = Vector2(0.0, -1.0)
	p.spread = 28.0
	p.gravity = Vector2(1.5, -14.0)
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 32.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.5
	p.texture = _make_pixel_tex(2, 2, PackedInt32Array([255, 230, 230, 140]))
	p.color = Color(1.0, 0.72, 0.25, 0.78)
	p.color_ramp = _make_fade_ramp(0.0, 1.0, 0.0)
	return p


func _make_campfire_motes() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = "CampfireMotes"
	p.position = Vector2(320.0, 270.0)
	p.amount = 10
	p.lifetime = 4.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(160.0, 70.0)
	p.direction = Vector2(0.2, -1.0)
	p.spread = 35.0
	p.gravity = Vector2(0.0, -5.0)
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 12.0
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.0
	p.texture = _make_pixel_tex(3, 3, PackedInt32Array([
		0, 140, 0,
		140, 255, 140,
		0, 140, 0
	]))
	p.color = Color(1.0, 0.84, 0.45, 0.42)
	p.color_ramp = _make_fade_ramp(0.0, 1.0, 0.0)
	return p
