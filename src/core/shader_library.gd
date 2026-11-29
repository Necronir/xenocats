class_name ShaderLibrary
extends RefCounted

## ShaderLibrary: Централизованный кэш и фабрика 2D-шейдеров и аддитивных VFX-материалов (Issue #61)

const HIT_FLASH_SHADER_PATH: String = "res://assets/shaders/hit_flash.gdshader"
const OUTLINE_SHADER_PATH: String = "res://assets/shaders/outline.gdshader"
const GLITCH_SHADER_PATH: String = "res://assets/shaders/glitch_frequency.gdshader"
const CRT_SHADER_PATH: String = "res://assets/shaders/crt_overlay.gdshader"

const GLOW_SMALL_TEX_PATH: String = "res://assets/sprites/vfx/glow_small.png"
const GLOW_ORB_TEX_PATH: String = "res://assets/sprites/vfx/glow_orb.png"
const GLOW_BEAM_TEX_PATH: String = "res://assets/sprites/vfx/glow_beam.png"
const GLOW_BEACON_TEX_PATH: String = "res://assets/sprites/vfx/glow_beacon.png"

static var _shaders: Dictionary = {}
static var _textures: Dictionary = {}
static var _additive_material: CanvasItemMaterial = null


static func clear_cache() -> void:
	_shaders.clear()
	_textures.clear()
	_additive_material = null


static func get_shader(path: String) -> Shader:
	if _shaders.has(path):
		return _shaders[path] as Shader
	if ResourceLoader.exists(path):
		var sh: Shader = ResourceLoader.load(path) as Shader
		if sh != null:
			_shaders[path] = sh
			return sh
	return null


static func get_hit_flash_shader() -> Shader:
	return get_shader(HIT_FLASH_SHADER_PATH)


static func get_outline_shader() -> Shader:
	return get_shader(OUTLINE_SHADER_PATH)


static func get_glitch_shader() -> Shader:
	return get_shader(GLITCH_SHADER_PATH)


static func get_crt_shader() -> Shader:
	return get_shader(CRT_SHADER_PATH)


static func get_glow_texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex: Texture2D = ResourceLoader.load(path) as Texture2D
		if tex != null:
			_textures[path] = tex
			return tex
	return null


static func get_additive_material() -> CanvasItemMaterial:
	if _additive_material == null:
		_additive_material = CanvasItemMaterial.new()
		_additive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive_material


static func create_hit_flash_material(flash_color: Color = Color.WHITE, flash_amount: float = 0.0) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = get_hit_flash_shader()
	mat.set_shader_parameter(&"flash_color", flash_color)
	mat.set_shader_parameter(&"flash_amount", clampf(flash_amount, 0.0, 1.0))
	return mat


static func create_outline_material(
	outline_color: Color = Color(1.0, 0.92, 0.35, 1.0),
	outline_width: float = 1.0,
	pulse_speed: float = 4.5
) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = get_outline_shader()
	mat.set_shader_parameter(&"outline_color", outline_color)
	mat.set_shader_parameter(&"outline_width", outline_width)
	mat.set_shader_parameter(&"pulse_speed", pulse_speed)
	mat.set_shader_parameter(&"pulse_min", 0.55)
	mat.set_shader_parameter(&"enabled", 1.0)
	return mat


static func create_glitch_material(intensity: float = 0.72) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = get_glitch_shader()
	mat.set_shader_parameter(&"intensity", clampf(intensity, 0.0, 1.0))
	mat.set_shader_parameter(&"time_override", -1.0)
	return mat


static func create_crt_material() -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = get_crt_shader()
	return mat


static func create_additive_glow_sprite(
	tex_path: String,
	glow_color: Color,
	local_pos: Vector2 = Vector2.ZERO,
	glow_scale: Vector2 = Vector2.ONE,
	node_name: String = "AdditiveGlow"
) -> Sprite2D:
	var spr: Sprite2D = Sprite2D.new()
	spr.name = node_name
	spr.material = get_additive_material()
	spr.texture = get_glow_texture(tex_path)
	spr.modulate = glow_color
	spr.position = local_pos
	spr.scale = glow_scale
	spr.z_index = 2
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return spr


static func get_cat_eye_glow_specs(body_part_id: StringName, cat_id: StringName = &"") -> Array[Dictionary]:
	var key: String = String(body_part_id)
	if key == "" or (
		key != "felix_body"
		and key != "mule_body"
		and key != "hound_body"
		and key != "cock_body"
		and key != "titan_body"
		and key != "scrap_body"
	):
		match String(cat_id).to_upper():
			"FELIX":
				key = "felix_body"
			"MULE":
				key = "mule_body"
			"HOUND":
				key = "hound_body"
			"COCK":
				key = "cock_body"

	match key:
		"felix_body":
			return [
				{"pos": Vector2(-4.5, -6.0), "color": Color(1.0, 0.85, 0.25, 0.45), "scale": Vector2(0.45, 0.4)},
				{"pos": Vector2(4.0, -6.0), "color": Color(0.32, 0.96, 1.0, 0.65), "scale": Vector2(0.55, 0.45)},
				{"pos": Vector2(-0.5, 6.0), "color": Color(0.32, 0.96, 1.0, 0.45), "scale": Vector2(0.55, 0.45)}
			]
		"mule_body":
			return [
				{"pos": Vector2(0.0, -7.0), "color": Color(0.28, 0.94, 1.0, 0.62), "scale": Vector2(0.5, 0.45)},
				{"pos": Vector2(-0.5, 6.0), "color": Color(1.0, 0.84, 0.28, 0.48), "scale": Vector2(0.55, 0.45)}
			]
		"hound_body":
			return [
				{"pos": Vector2(3.0, -7.5), "color": Color(1.0, 0.76, 0.22, 0.62), "scale": Vector2(0.5, 0.4)},
				{"pos": Vector2(-0.5, 6.0), "color": Color(1.0, 0.38, 0.25, 0.48), "scale": Vector2(0.55, 0.45)}
			]
		"cock_body":
			return [
				{"pos": Vector2(-0.5, -7.0), "color": Color(0.35, 1.0, 0.88, 0.62), "scale": Vector2(0.52, 0.45)},
				{"pos": Vector2(-0.5, 6.0), "color": Color(0.42, 1.0, 0.68, 0.48), "scale": Vector2(0.55, 0.45)}
			]
		"titan_body":
			return [
				{"pos": Vector2(-3.5, -7.0), "color": Color(0.24, 0.92, 1.0, 0.58), "scale": Vector2(0.65, 0.4)},
				{"pos": Vector2(2.5, -7.0), "color": Color(0.24, 0.92, 1.0, 0.58), "scale": Vector2(0.65, 0.4)},
				{"pos": Vector2(-0.5, 6.0), "color": Color(0.24, 0.92, 1.0, 0.5), "scale": Vector2(0.6, 0.45)}
			]
		"scrap_body":
			return [
				{"pos": Vector2(-4.5, -7.0), "color": Color(1.0, 0.65, 0.2, 0.58), "scale": Vector2(0.48, 0.42)},
				{"pos": Vector2(3.0, -6.5), "color": Color(1.0, 0.4, 0.16, 0.55), "scale": Vector2(0.45, 0.4)},
				{"pos": Vector2(-0.5, 6.0), "color": Color(1.0, 0.65, 0.2, 0.45), "scale": Vector2(0.55, 0.45)}
			]
	return []


static func get_enemy_eye_glow_specs(sprite_prefix: String) -> Array[Dictionary]:
	match sprite_prefix:
		"scrap_drone":
			return [{"pos": Vector2(-3.5, -0.5), "color": Color(1.0, 0.65, 0.18, 0.62), "scale": Vector2(0.75, 0.5)}]
		"acid_cleaner":
			return [{"pos": Vector2(-2.5, -2.0), "color": Color(0.72, 1.0, 0.3, 0.62), "scale": Vector2(0.75, 0.45)}]
		"welder_raider":
			return [{"pos": Vector2(-3.5, -10.0), "color": Color(1.0, 0.86, 0.24, 0.62), "scale": Vector2(0.7, 0.42)}]
		"security_hound":
			return [{"pos": Vector2(-12.0, -6.0), "color": Color(1.0, 0.25, 0.38, 0.66), "scale": Vector2(0.52, 0.42)}]
		"spectre_drone":
			return [{"pos": Vector2(-5.0, -0.5), "color": Color(0.35, 0.96, 1.0, 0.66), "scale": Vector2(0.8, 0.45)}]
		"core_sentinel":
			return [{"pos": Vector2(-0.5, 0.5), "color": Color(1.0, 0.38, 0.94, 0.66), "scale": Vector2(0.8, 0.78)}]
		"elite_crusher":
			return [
				{"pos": Vector2(-2.0, -12.5), "color": Color(1.0, 0.44, 0.18, 0.66), "scale": Vector2(0.85, 0.45)},
				{"pos": Vector2(2.0, -1.0), "color": Color(1.0, 0.44, 0.18, 0.5), "scale": Vector2(0.65, 0.55)}
			]
		"elite_driller":
			return [
				{"pos": Vector2(-2.0, -12.5), "color": Color(1.0, 0.82, 0.24, 0.66), "scale": Vector2(0.85, 0.45)},
				{"pos": Vector2(1.5, -0.5), "color": Color(1.0, 0.82, 0.24, 0.5), "scale": Vector2(0.7, 0.65)}
			]
		"elite_aegis":
			return [
				{"pos": Vector2(-2.0, -12.5), "color": Color(0.35, 0.98, 0.96, 0.66), "scale": Vector2(0.85, 0.45)},
				{"pos": Vector2(2.0, 2.0), "color": Color(0.35, 0.98, 0.96, 0.5), "scale": Vector2(0.75, 0.75)}
			]
		"boss_press":
			return [
				{"pos": Vector2(-7.0, -12.0), "color": Color(1.0, 0.22, 0.18, 0.72), "scale": Vector2(0.75, 0.55)},
				{"pos": Vector2(7.0, -12.0), "color": Color(1.0, 0.22, 0.18, 0.72), "scale": Vector2(0.75, 0.55)}
			]
		"boss_atamansha":
			return [
				{"pos": Vector2(-4.5, -14.5), "color": Color(1.0, 0.45, 0.18, 0.68), "scale": Vector2(0.55, 0.5)},
				{"pos": Vector2(4.5, -14.5), "color": Color(0.28, 0.96, 1.0, 0.68), "scale": Vector2(0.55, 0.5)}
			]
		"boss_satellite":
			return [
				{"pos": Vector2(-8.0, 0.0), "color": Color(0.4, 0.98, 1.0, 0.74), "scale": Vector2(0.85, 0.85)},
				{"pos": Vector2(8.0, 0.0), "color": Color(0.4, 0.98, 1.0, 0.74), "scale": Vector2(0.85, 0.85)}
			]
		"boss_trubadur":
			return [
				{"pos": Vector2(3.5, -15.5), "color": Color(1.0, 0.22, 0.25, 0.78), "scale": Vector2(0.65, 0.65)},
				{"pos": Vector2(-5.5, -15.5), "color": Color(1.0, 0.38, 0.2, 0.55), "scale": Vector2(0.45, 0.45)}
			]
	return []


static func attach_eye_glows(body_spr: Sprite2D, specs: Array[Dictionary]) -> Array[Sprite2D]:
	var result: Array[Sprite2D] = []
	if body_spr == null or specs.is_empty():
		return result
	for idx: int in range(specs.size()):
		var spec: Dictionary = specs[idx]
		var pos: Vector2 = spec.get("pos", Vector2.ZERO) as Vector2
		var col: Color = spec.get("color", Color(0.35, 0.96, 1.0, 0.6)) as Color
		var sc: Vector2 = spec.get("scale", Vector2(0.6, 0.6)) as Vector2
		var glow_spr: Sprite2D = create_additive_glow_sprite(
			GLOW_SMALL_TEX_PATH,
			col,
			pos,
			sc,
			"EyeGlow_" + str(idx)
		)
		body_spr.add_child(glow_spr)
		result.append(glow_spr)
	return result
