class_name CombatVFX
extends RefCounted

## CombatVFX: Библиотека процедурных текстур, боевых VFX навыков, контактных теней и эффектов разрушения деталей (Issue #62)

static var _contact_shadow_tex: ImageTexture = null
static var _ring_tex: ImageTexture = null
static var _note_tex_0: ImageTexture = null
static var _note_tex_1: ImageTexture = null
static var _saw_tex: ImageTexture = null
static var _grenade_tex: ImageTexture = null
static var _acid_drop_tex: ImageTexture = null
static var _debris_tex: ImageTexture = null
static var _ground_ring_tex: ImageTexture = null
static var _reticle_bracket_tex: ImageTexture = null
static var _boss_shield_tex: ImageTexture = null


static func clear_cache() -> void:
	_contact_shadow_tex = null
	_ring_tex = null
	_note_tex_0 = null
	_note_tex_1 = null
	_saw_tex = null
	_grenade_tex = null
	_acid_drop_tex = null
	_debris_tex = null
	_ground_ring_tex = null
	_reticle_bracket_tex = null
	_boss_shield_tex = null


static func get_contact_shadow_texture() -> ImageTexture:
	if _contact_shadow_tex != null:
		return _contact_shadow_tex
	var w: int = 48
	var h: int = 16
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var rx: float = float(w) * 0.48
	var ry: float = float(h) * 0.45
	for y: int in range(h):
		for x: int in range(w):
			var dx: float = (float(x) - cx) / rx
			var dy: float = (float(y) - cy) / ry
			var d2: float = dx * dx + dy * dy
			if d2 < 1.0:
				var falloff: float = pow(1.0 - d2, 1.55)
				var alpha: float = clampf(falloff * 0.55, 0.0, 0.55)
				img.set_pixel(x, y, Color(0.02, 0.03, 0.06, alpha))
			else:
				img.set_pixel(x, y, Color(0.02, 0.03, 0.06, 0.0))
	_contact_shadow_tex = ImageTexture.create_from_image(img)
	return _contact_shadow_tex


static func get_ring_texture() -> ImageTexture:
	if _ring_tex != null:
		return _ring_tex
	var size: int = 32
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c: float = float(size - 1) * 0.5
	var outer_r: float = 14.5
	var inner_r: float = 10.5
	for y: int in range(size):
		for x: int in range(size):
			var dist: float = Vector2(float(x) - c, float(y) - c).length()
			if dist >= inner_r and dist <= outer_r:
				var mid: float = (inner_r + outer_r) * 0.5
				var half_w: float = (outer_r - inner_r) * 0.5
				var edge_fade: float = clampf(1.0 - absf(dist - mid) / half_w, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(edge_fade * 1.35, 0.0, 1.0)))
			else:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
	_ring_tex = ImageTexture.create_from_image(img)
	return _ring_tex


static func get_note_texture(variant: int = 0) -> ImageTexture:
	if variant == 1 and _note_tex_1 != null:
		return _note_tex_1
	if variant != 1 and _note_tex_0 != null:
		return _note_tex_0

	var size: int = 12
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var pattern: PackedStringArray
	if variant == 1:
		pattern = PackedStringArray([
			"....1111111.",
			"....1111111.",
			"....1.....1.",
			"....1.....1.",
			"....1.....1.",
			"....1.....1.",
			"..111...111.",
			".1111..1111.",
			".1111..1111.",
			"..11....11..",
			"............",
			"............"
		])
	else:
		pattern = PackedStringArray([
			".....11.....",
			".....111....",
			".....1.11...",
			".....1..1...",
			".....1......",
			".....1......",
			"...111......",
			"..1111......",
			"..1111......",
			"...11.......",
			"............",
			"............"
		])

	for y: int in range(mini(size, pattern.size())):
		var row: String = pattern[y]
		for x: int in range(mini(size, row.length())):
			if row[x] == "1":
				img.set_pixel(x, y, Color.WHITE)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	if variant == 1:
		_note_tex_1 = tex
	else:
		_note_tex_0 = tex
	return tex


static func get_saw_texture() -> ImageTexture:
	if _saw_tex != null:
		return _saw_tex
	var size: int = 20
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c: float = float(size - 1) * 0.5
	for y: int in range(size):
		for x: int in range(size):
			var dx: float = float(x) - c
			var dy: float = float(y) - c
			var dist: float = sqrt(dx * dx + dy * dy)
			var ang: float = atan2(dy, dx)
			var tooth: float = sin(ang * 8.0) * 1.8
			if dist <= 2.3:
				img.set_pixel(x, y, Color(0.25, 0.28, 0.35, 1.0))
			elif dist <= 5.0:
				img.set_pixel(x, y, Color(0.75, 0.82, 0.9, 1.0))
			elif dist <= 7.6 + tooth:
				var rim: float = 0.95 if dist > 6.5 else 0.72
				img.set_pixel(x, y, Color(rim, rim * 0.96, 1.0, 1.0))
			else:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	_saw_tex = ImageTexture.create_from_image(img)
	return _saw_tex


static func get_grenade_texture() -> ImageTexture:
	if _grenade_tex != null:
		return _grenade_tex
	var size: int = 12
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var pattern: PackedStringArray = PackedStringArray([
		"....2222....",
		"....1111....",
		"...133331...",
		"..13322331..",
		"..13222231..",
		"..11111111..",
		"..14444441..",
		"..14422441..",
		"..14444441..",
		"...111111...",
		"............",
		"............"
	])
	for y: int in range(size):
		var row: String = pattern[y]
		for x: int in range(size):
			var ch: String = row[x]
			if ch == "1":
				img.set_pixel(x, y, Color(0.18, 0.24, 0.32, 1.0))
			elif ch == "2":
				img.set_pixel(x, y, Color(1.0, 0.92, 0.3, 1.0))
			elif ch == "3":
				img.set_pixel(x, y, Color(0.25, 0.92, 1.0, 1.0))
			elif ch == "4":
				img.set_pixel(x, y, Color(0.22, 0.78, 0.45, 1.0))
	_grenade_tex = ImageTexture.create_from_image(img)
	return _grenade_tex


static func get_acid_drop_texture() -> ImageTexture:
	if _acid_drop_tex != null:
		return _acid_drop_tex
	var size: int = 10
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var pattern: PackedStringArray = PackedStringArray([
		"....11....",
		"...1221...",
		"...1221...",
		"..123221..",
		"..123321..",
		".12232221.",
		".12222221.",
		"..122221..",
		"...1111...",
		".........."
	])
	for y: int in range(size):
		var row: String = pattern[y]
		for x: int in range(size):
			var ch: String = row[x]
			if ch == "1":
				img.set_pixel(x, y, Color(0.15, 0.55, 0.12, 1.0))
			elif ch == "2":
				img.set_pixel(x, y, Color(0.45, 0.98, 0.24, 1.0))
			elif ch == "3":
				img.set_pixel(x, y, Color(0.86, 1.0, 0.62, 1.0))
	_acid_drop_tex = ImageTexture.create_from_image(img)
	return _acid_drop_tex


static func get_debris_texture() -> ImageTexture:
	if _debris_tex != null:
		return _debris_tex
	var size: int = 6
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var pattern: PackedStringArray = PackedStringArray([
		".111..",
		"12211.",
		"121111",
		".1121.",
		"..11..",
		"......"
	])
	for y: int in range(size):
		var row: String = pattern[y]
		for x: int in range(size):
			var ch: String = row[x]
			if ch == "1":
				img.set_pixel(x, y, Color(0.75, 0.8, 0.88, 1.0))
			elif ch == "2":
				img.set_pixel(x, y, Color(1.0, 0.95, 0.82, 1.0))
	_debris_tex = ImageTexture.create_from_image(img)
	return _debris_tex


static func get_ground_ring_texture() -> ImageTexture:
	if _ground_ring_tex != null:
		return _ground_ring_tex
	var w: int = 56
	var h: int = 20
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var rx: float = float(w) * 0.46
	var ry: float = float(h) * 0.44
	for y: int in range(h):
		for x: int in range(w):
			var dx: float = (float(x) - cx) / rx
			var dy: float = (float(y) - cy) / ry
			var d: float = sqrt(dx * dx + dy * dy)
			var alpha: float = 0.0
			if d >= 0.80 and d <= 1.02:
				var outer_fade: float = clampf(1.0 - absf(d - 0.91) / 0.11, 0.0, 1.0)
				alpha = maxf(alpha, outer_fade * 0.95)
			if d >= 0.56 and d <= 0.70:
				var inner_fade: float = clampf(1.0 - absf(d - 0.63) / 0.07, 0.0, 1.0)
				alpha = maxf(alpha, inner_fade * 0.65)
			if d < 0.80:
				alpha = maxf(alpha, (1.0 - d / 0.80) * 0.14)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))
	_ground_ring_tex = ImageTexture.create_from_image(img)
	return _ground_ring_tex


static func get_reticle_bracket_texture() -> ImageTexture:
	if _reticle_bracket_tex != null:
		return _reticle_bracket_tex
	var size: int = 12
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for i: int in range(8):
		for t: int in range(2):
			img.set_pixel(i, t, Color(1.0, 1.0, 1.0, 0.95))
			img.set_pixel(t, i, Color(1.0, 1.0, 1.0, 0.95))
	img.set_pixel(0, 0, Color(1.0, 1.0, 1.0, 1.0))
	img.set_pixel(1, 1, Color(1.0, 1.0, 1.0, 1.0))
	_reticle_bracket_tex = ImageTexture.create_from_image(img)
	return _reticle_bracket_tex


static func get_boss_shield_texture() -> ImageTexture:
	if _boss_shield_tex != null:
		return _boss_shield_tex
	var size: int = 88
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c: float = float(size - 1) * 0.5
	var max_r: float = 41.0
	for y: int in range(size):
		for x: int in range(size):
			var dx: float = float(x) - c
			var dy: float = float(y) - c
			var dist: float = sqrt(dx * dx + dy * dy)
			if dist > max_r + 1.5:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
				continue
			var ang: float = atan2(dy, dx)
			var hex_wave: float = absf(cos(ang * 3.0)) * 1.4
			var effective_r: float = max_r - hex_wave
			var alpha: float = 0.0
			if dist >= effective_r - 3.2 and dist <= effective_r + 1.2:
				var rim: float = clampf(1.0 - absf(dist - (effective_r - 1.0)) / 2.2, 0.0, 1.0)
				alpha = maxf(alpha, rim * 0.92)
			elif dist < effective_r - 3.2:
				var norm_r: float = dist / effective_r
				var interior: float = 0.06 + pow(norm_r, 2.2) * 0.16
				var lattice_a: bool = ((x + y) % 10 == 0) or ((x - y + 100) % 10 == 0)
				var scan: bool = (y % 4 == 0)
				if lattice_a and norm_r > 0.35:
					interior += 0.14
				elif scan:
					interior += 0.04
				alpha = interior
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))
	_boss_shield_tex = ImageTexture.create_from_image(img)
	return _boss_shield_tex


static func create_contact_shadow(local_pos: Vector2, shadow_scale: Vector2, alpha: float = 0.65) -> Sprite2D:
	var spr: Sprite2D = Sprite2D.new()
	spr.name = "ContactShadow"
	spr.process_mode = Node.PROCESS_MODE_PAUSABLE
	spr.texture = get_contact_shadow_texture()
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.position = local_pos
	spr.scale = shadow_scale
	spr.modulate = Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0))
	spr.z_index = -2
	return spr


static func get_vfx_profile(skill_id: StringName) -> StringName:
	match skill_id:
		&"felix_laser_claws":
			return &"laser_claws"
		&"felix_battery_grenade":
			return &"battery_grenade"
		&"felix_overdrive":
			return &"overdrive"
		&"mule_bucket_bash":
			return &"bucket_bash"
		&"mule_heat_shield":
			return &"heat_shield"
		&"hound_saw_bite":
			return &"saw_bite"
		&"hound_vengeance":
			return &"pack_vengeance"
		&"cock_sonic_wave":
			return &"sonic_wave"
		&"cock_dawn_howl":
			return &"dawn_howl"
		&"titan_rail_shot":
			return &"rail_shot"
		&"scrap_flamer":
			return &"flamer"
		&"pyramid_acoustic_storm", &"pyramid_2_acoustic_storm", &"pyramid_3_acoustic_storm":
			return &"acoustic_storm"
		&"pyramid_cascade_overload", &"pyramid_2_cascade_overload", &"pyramid_3_cascade_overload":
			return &"cascade_overload"
		&"emergency_poke":
			return &"spark_poke"
		&"enemy_saw_slash":
			return &"enemy_saw"
		&"enemy_acid_spray":
			return &"enemy_acid"
		&"enemy_heavy_press":
			return &"enemy_press"
		&"enemy_laser_barrage", &"enemy_censor_laser":
			return &"enemy_laser"
		&"enemy_satellite_strike":
			return &"enemy_satellite"
		&"enemy_censor_interference":
			return &"enemy_interference"
		_:
			return &"generic_strike"


static func _make_bound_tween(fx_root: Node2D) -> Tween:
	var tw: Tween = fx_root.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	return tw


static func _attach_auto_free(fx_root: Node2D, lifetime: float) -> void:
	var life_tw: Tween = _make_bound_tween(fx_root)
	life_tw.tween_interval(maxf(0.1, lifetime))
	life_tw.finished.connect(fx_root.queue_free)


static func _make_burst_particles(
	pos: Vector2,
	col: Color,
	amount: int = 12,
	lifetime: float = 0.4,
	speed_min: float = 30.0,
	speed_max: float = 75.0,
	gravity_vec: Vector2 = Vector2(0, 60),
	spread_deg: float = 180.0,
	dir_vec: Vector2 = Vector2(0, -1),
	tex: Texture2D = null
) -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.position = pos
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = lifetime
	p.direction = dir_vec
	p.spread = spread_deg
	p.gravity = gravity_vec
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.6
	p.color = col
	if tex != null:
		p.texture = tex
	return p


static func _spawn_ring(
	fx_root: Node2D,
	pos: Vector2,
	col: Color,
	start_scale: float,
	end_scale: float,
	duration: float,
	delay: float = 0.0
) -> Sprite2D:
	var spr: Sprite2D = Sprite2D.new()
	spr.process_mode = Node.PROCESS_MODE_PAUSABLE
	spr.material = ShaderLibrary.get_additive_material()
	spr.texture = get_ring_texture()
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.position = pos
	spr.scale = Vector2.ONE * start_scale
	spr.modulate = Color(col.r, col.g, col.b, 0.0 if delay > 0.0 else col.a)
	fx_root.add_child(spr)

	var tw: Tween = _make_bound_tween(fx_root)
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_property(spr, "modulate:a", col.a, 0.02)
	tw.set_parallel(true)
	tw.tween_property(spr, "scale", Vector2.ONE * end_scale, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(spr, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return spr


static func _spawn_beam(
	fx_root: Node2D,
	from_pos: Vector2,
	to_pos: Vector2,
	beam_color: Color,
	width_scale: float = 1.0,
	duration: float = 0.24,
	delay: float = 0.0
) -> void:
	var delta_vec: Vector2 = to_pos - from_pos
	var dist: float = maxf(8.0, delta_vec.length())
	var ang: float = delta_vec.angle()

	var holder: Node2D = Node2D.new()
	holder.process_mode = Node.PROCESS_MODE_PAUSABLE
	holder.modulate = Color(1, 1, 1, 0.0 if delay > 0.0 else 1.0)
	fx_root.add_child(holder)

	var muzzle: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_ORB_TEX_PATH,
		beam_color,
		from_pos,
		Vector2.ONE * (0.75 * width_scale),
		"MuzzleFlare"
	)
	holder.add_child(muzzle)

	var beam: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEAM_TEX_PATH,
		beam_color,
		(from_pos + to_pos) * 0.5,
		Vector2(dist / 42.0, width_scale),
		"BeamGlow"
	)
	beam.rotation = ang
	holder.add_child(beam)

	var impact: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_ORB_TEX_PATH,
		beam_color,
		to_pos,
		Vector2.ONE * (0.95 * width_scale),
		"ImpactFlare"
	)
	holder.add_child(impact)

	var tw: Tween = _make_bound_tween(fx_root)
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_property(holder, "modulate:a", 1.0, 0.02)
	tw.set_parallel(true)
	tw.tween_property(holder, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(beam, "scale:y", 0.15, duration)


static func _compute_centroid(positions: Array[Vector2], fallback: Vector2) -> Vector2:
	if positions.is_empty():
		return fallback
	var acc: Vector2 = Vector2.ZERO
	for p: Vector2 in positions:
		acc += p
	return acc / float(positions.size())


static func spawn_skill_vfx(
	parent: Node,
	skill_id: StringName,
	from_pos: Vector2,
	target_positions: Array[Vector2],
	is_crit: bool = false,
	is_enemy: bool = false
) -> Node2D:
	if parent == null:
		return null
	var profile: StringName = get_vfx_profile(skill_id)
	var fx_root: Node2D = Node2D.new()
	fx_root.name = "SkillVFX_" + String(profile)
	fx_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	fx_root.z_index = 26
	parent.add_child(fx_root)

	var targets: Array[Vector2] = target_positions.duplicate()
	if targets.is_empty():
		targets.append(from_pos + (Vector2(-240, 0) if is_enemy else Vector2(240, 0)))

	var primary_target: Vector2 = targets[0]
	var center_target: Vector2 = _compute_centroid(targets, primary_target)
	var lifetime: float = 0.65

	match profile:
		&"laser_claws":
			lifetime = 0.5
			var slash_col: Color = Color(1.0, 0.92, 0.35, 1.0) if is_crit else Color(0.32, 0.96, 1.0, 1.0)
			for t_pos: Vector2 in targets:
				for idx: int in range(3):
					var offset_y: float = float(idx - 1) * 9.0
					var p0: Vector2 = t_pos + Vector2(-22.0, -16.0 + offset_y)
					var p1: Vector2 = t_pos + Vector2(22.0, 14.0 + offset_y)
					var slash_line: Line2D = Line2D.new()
					slash_line.process_mode = Node.PROCESS_MODE_PAUSABLE
					slash_line.material = ShaderLibrary.get_additive_material()
					slash_line.width = 3.2 if is_crit else 2.4
					slash_line.default_color = slash_col
					slash_line.points = PackedVector2Array([p0, p0])
					fx_root.add_child(slash_line)

					var s_tw: Tween = _make_bound_tween(fx_root)
					s_tw.tween_interval(float(idx) * 0.045)
					s_tw.tween_method(func(prog: float) -> void:
						if is_instance_valid(slash_line):
							var cur: Vector2 = p0.lerp(p1, prog)
							var tail: Vector2 = p0.lerp(p1, maxf(0.0, prog - 0.55))
							slash_line.points = PackedVector2Array([tail, cur])
					, 0.0, 1.0, 0.14)
					s_tw.tween_property(slash_line, "modulate:a", 0.0, 0.12)

				fx_root.add_child(_make_burst_particles(t_pos, slash_col, 14 if is_crit else 10, 0.35, 35.0, 85.0))
				var flash: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
					ShaderLibrary.GLOW_ORB_TEX_PATH, slash_col, t_pos, Vector2.ONE * (1.2 if is_crit else 0.9), "ClawFlash"
				)
				fx_root.add_child(flash)
				var f_tw: Tween = _make_bound_tween(fx_root)
				f_tw.tween_property(flash, "modulate:a", 0.0, 0.25)

		&"battery_grenade":
			lifetime = 0.85
			var g_col: Color = Color(1.0, 0.9, 0.35, 1.0) if is_crit else Color(0.35, 0.96, 1.0, 1.0)
			var grenade: Sprite2D = Sprite2D.new()
			grenade.name = "GrenadeProjectile"
			grenade.process_mode = Node.PROCESS_MODE_PAUSABLE
			grenade.texture = get_grenade_texture()
			grenade.position = from_pos
			fx_root.add_child(grenade)

			var g_glow: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
				ShaderLibrary.GLOW_SMALL_TEX_PATH, g_col, Vector2.ZERO, Vector2(0.85, 0.85), "GrenadeGlow"
			)
			grenade.add_child(g_glow)

			var flight_dur: float = 0.28
			var arc_tw: Tween = _make_bound_tween(fx_root)
			arc_tw.tween_method(func(t: float) -> void:
				if is_instance_valid(grenade):
					var base: Vector2 = from_pos.lerp(center_target, t)
					var arc_y: float = -sin(t * PI) * 62.0
					grenade.position = base + Vector2(0.0, arc_y)
					grenade.rotation = t * TAU * 1.8
			, 0.0, 1.0, flight_dur)
			arc_tw.tween_callback(func() -> void:
				if is_instance_valid(grenade):
					grenade.visible = false
				if is_instance_valid(fx_root):
					_spawn_ring(fx_root, center_target, g_col, 0.4, 3.6 if is_crit else 3.0, 0.32)
					_spawn_ring(fx_root, center_target, Color(1.0, 0.72, 0.22, 0.9), 0.3, 2.3, 0.25, 0.04)
					for tp: Vector2 in targets:
						fx_root.add_child(_make_burst_particles(tp, g_col, 14, 0.42, 40.0, 95.0))
						var boom: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
							ShaderLibrary.GLOW_ORB_TEX_PATH, g_col, tp, Vector2.ONE * 1.5, "BlastOrb"
						)
						fx_root.add_child(boom)
						var b_tw: Tween = _make_bound_tween(fx_root)
						b_tw.tween_property(boom, "scale", Vector2.ONE * 2.1, 0.24)
						b_tw.parallel().tween_property(boom, "modulate:a", 0.0, 0.26)
			)

		&"sonic_wave":
			lifetime = 0.75
			var s_col: Color = Color(1.0, 0.9, 0.35, 0.95) if is_crit else Color(0.32, 0.95, 1.0, 0.92)
			for r_idx: int in range(3):
				var wave_spr: Sprite2D = Sprite2D.new()
				wave_spr.process_mode = Node.PROCESS_MODE_PAUSABLE
				wave_spr.material = ShaderLibrary.get_additive_material()
				wave_spr.texture = get_ring_texture()
				wave_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				wave_spr.position = from_pos
				wave_spr.scale = Vector2(0.45, 0.65)
				wave_spr.modulate = Color(s_col.r, s_col.g, s_col.b, 0.0)
				fx_root.add_child(wave_spr)

				var w_tw: Tween = _make_bound_tween(fx_root)
				w_tw.tween_interval(float(r_idx) * 0.07)
				w_tw.tween_property(wave_spr, "modulate:a", s_col.a, 0.03)
				w_tw.set_parallel(true)
				w_tw.tween_property(wave_spr, "position", primary_target, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				w_tw.tween_property(wave_spr, "scale", Vector2(1.45, 1.7), 0.32)
				w_tw.tween_property(wave_spr, "modulate:a", 0.0, 0.32)

			for n_idx: int in range(5):
				var note: Sprite2D = Sprite2D.new()
				note.process_mode = Node.PROCESS_MODE_PAUSABLE
				note.texture = get_note_texture(n_idx % 2)
				note.position = from_pos + Vector2(0.0, float(n_idx - 2) * 5.0)
				note.modulate = s_col
				fx_root.add_child(note)
				var n_end: Vector2 = primary_target + Vector2(float(n_idx % 3 - 1) * 14.0, float(n_idx - 2) * 10.0)
				var n_tw: Tween = _make_bound_tween(fx_root)
				n_tw.tween_interval(float(n_idx) * 0.04)
				n_tw.set_parallel(true)
				n_tw.tween_property(note, "position", n_end, 0.38)
				n_tw.tween_property(note, "rotation", 0.35 if (n_idx % 2 == 0) else -0.35, 0.38)
				n_tw.tween_property(note, "modulate:a", 0.0, 0.42)

		&"dawn_howl":
			lifetime = 0.85
			var h_col: Color = Color(0.45, 1.0, 0.65, 0.95)
			var g_ring_col: Color = Color(1.0, 0.92, 0.4, 0.9)
			for i: int in range(3):
				_spawn_ring(fx_root, from_pos, g_ring_col if i == 0 else h_col, 0.35, 3.2 + float(i) * 0.6, 0.42, float(i) * 0.08)
			for a_idx: int in range(targets.size()):
				var ap: Vector2 = targets[a_idx]
				_spawn_ring(fx_root, ap, h_col, 0.3, 1.45, 0.38, 0.08)
				var note_a: Sprite2D = Sprite2D.new()
				note_a.process_mode = Node.PROCESS_MODE_PAUSABLE
				note_a.texture = get_note_texture(a_idx % 2)
				note_a.position = ap + Vector2(0.0, 6.0)
				note_a.modulate = g_ring_col
				fx_root.add_child(note_a)
				var na_tw: Tween = _make_bound_tween(fx_root)
				na_tw.set_parallel(true)
				na_tw.tween_property(note_a, "position", ap + Vector2(0.0, -26.0), 0.55)
				na_tw.tween_property(note_a, "modulate:a", 0.0, 0.58)

		&"acoustic_storm":
			lifetime = 0.9
			var storm_cols: Array[Color] = [
				Color(0.32, 0.95, 1.0, 0.95),
				Color(1.0, 0.86, 0.28, 0.95),
				Color(1.0, 0.35, 0.45, 0.92),
				Color(0.45, 1.0, 0.62, 0.95)
			]
			for s_i: int in range(4):
				var sc: Color = storm_cols[s_i % storm_cols.size()]
				_spawn_ring(fx_root, from_pos, sc, 0.5, 4.8 + float(s_i) * 0.7, 0.45, float(s_i) * 0.06)
			for t_pos: Vector2 in targets:
				_spawn_ring(fx_root, t_pos, Color(0.4, 0.96, 1.0, 0.95), 0.35, 2.2, 0.35, 0.12)
				fx_root.add_child(_make_burst_particles(t_pos, Color(1.0, 0.9, 0.35, 1.0), 14, 0.45, 35.0, 85.0))
			for n_i: int in range(8):
				var n_spr: Sprite2D = Sprite2D.new()
				n_spr.process_mode = Node.PROCESS_MODE_PAUSABLE
				n_spr.texture = get_note_texture(n_i % 2)
				n_spr.position = from_pos + Vector2(0.0, float(n_i - 4) * 7.0)
				n_spr.modulate = storm_cols[n_i % storm_cols.size()]
				fx_root.add_child(n_spr)
				var dst: Vector2 = center_target + Vector2(float((n_i % 3) - 1) * 24.0, float(n_i - 4) * 12.0)
				var nt: Tween = _make_bound_tween(fx_root)
				nt.tween_interval(float(n_i) * 0.03)
				nt.set_parallel(true)
				nt.tween_property(n_spr, "position", dst, 0.42)
				nt.tween_property(n_spr, "rotation", (1.0 if n_i % 2 == 0 else -1.0) * 0.65, 0.42)
				nt.tween_property(n_spr, "modulate:a", 0.0, 0.48)

		&"cascade_overload":
			lifetime = 0.75
			var beam_cols: Array[Color] = [
				Color(0.32, 0.96, 1.0, 0.95),
				Color(1.0, 0.86, 0.25, 0.95),
				Color(1.0, 0.36, 0.38, 0.95),
				Color(0.42, 1.0, 0.58, 0.95)
			]
			for b_i: int in range(4):
				var offset_start: Vector2 = from_pos + Vector2(0.0, float(b_i - 1) * 14.0 - 8.0)
				_spawn_beam(fx_root, offset_start, primary_target, beam_cols[b_i], 1.25 if is_crit else 0.95, 0.3, float(b_i) * 0.03)
			_spawn_ring(fx_root, primary_target, Color(1.0, 0.94, 0.45, 1.0), 0.35, 2.7, 0.32, 0.06)
			_spawn_ring(fx_root, primary_target, Color(0.35, 0.96, 1.0, 0.95), 0.25, 2.1, 0.28, 0.12)
			fx_root.add_child(_make_burst_particles(primary_target, Color(1.0, 0.9, 0.35, 1.0), 20, 0.48, 45.0, 100.0))

		&"rail_shot":
			lifetime = 0.7
			var rail_col: Color = Color(1.0, 0.96, 0.55, 1.0) if is_crit else Color(0.42, 0.98, 1.0, 1.0)
			_spawn_beam(fx_root, from_pos, primary_target, rail_col, 1.6 if is_crit else 1.3, 0.32, 0.0)
			var core_line: Line2D = Line2D.new()
			core_line.process_mode = Node.PROCESS_MODE_PAUSABLE
			core_line.material = ShaderLibrary.get_additive_material()
			core_line.width = 3.0 if is_crit else 2.2
			core_line.default_color = Color.WHITE
			core_line.points = PackedVector2Array([from_pos, primary_target])
			fx_root.add_child(core_line)
			var cl_tw: Tween = _make_bound_tween(fx_root)
			cl_tw.tween_property(core_line, "width", 0.2, 0.24)
			cl_tw.parallel().tween_property(core_line, "modulate:a", 0.0, 0.26)

			for r_k: int in range(1, 5):
				var frac: float = float(r_k) * 0.22
				var r_pos: Vector2 = from_pos.lerp(primary_target, frac)
				_spawn_ring(fx_root, r_pos, rail_col, 0.25, 1.15 + frac * 0.4, 0.25, float(r_k) * 0.025)
			fx_root.add_child(_make_burst_particles(primary_target, rail_col, 16, 0.4, 45.0, 95.0))

		&"flamer":
			lifetime = 0.85
			var dir: Vector2 = (center_target - from_pos).normalized()
			var dist_f: float = maxf(60.0, (center_target - from_pos).length())
			var flame: CPUParticles2D = _make_burst_particles(
				from_pos, Color(1.0, 0.52, 0.14, 0.95), 28, 0.52, dist_f * 1.4, dist_f * 2.1, Vector2(0, -18), 18.0, dir
			)
			flame.scale_amount_min = 3.0
			flame.scale_amount_max = 5.5
			fx_root.add_child(flame)
			for t_pos: Vector2 in targets:
				var fire_orb: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
					ShaderLibrary.GLOW_ORB_TEX_PATH, Color(1.0, 0.48, 0.12, 0.9), t_pos, Vector2(0.8, 0.8), "FireImpact"
				)
				fx_root.add_child(fire_orb)
				var f_tw: Tween = _make_bound_tween(fx_root)
				f_tw.tween_interval(0.1)
				f_tw.tween_property(fire_orb, "scale", Vector2(1.75, 1.75), 0.25)
				f_tw.parallel().tween_property(fire_orb, "modulate:a", 0.0, 0.35)

		&"saw_bite", &"enemy_saw":
			lifetime = 0.65
			var saw_col: Color = Color(1.0, 0.35, 0.32, 1.0) if is_enemy else Color(1.0, 0.78, 0.25, 1.0)
			var saw: Sprite2D = Sprite2D.new()
			saw.name = "SawProjectile"
			saw.process_mode = Node.PROCESS_MODE_PAUSABLE
			saw.texture = get_saw_texture()
			saw.position = from_pos
			fx_root.add_child(saw)
			var s_tw: Tween = _make_bound_tween(fx_root)
			s_tw.set_parallel(true)
			s_tw.tween_property(saw, "position", primary_target, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			s_tw.tween_property(saw, "rotation", TAU * 3.0, 0.38)
			var s_fade: Tween = _make_bound_tween(fx_root)
			s_fade.tween_interval(0.18)
			s_fade.tween_callback(func() -> void:
				if is_instance_valid(fx_root):
					fx_root.add_child(_make_burst_particles(primary_target, saw_col, 14, 0.35, 35.0, 85.0))
					if profile == &"saw_bite":
						fx_root.add_child(_make_burst_particles(primary_target, Color(0.75, 0.32, 0.95, 0.9), 8, 0.42, 20.0, 50.0, Vector2(0, 90)))
			)
			s_fade.tween_property(saw, "modulate:a", 0.0, 0.2)

		&"bucket_bash":
			lifetime = 0.6
			var bash_col: Color = Color(1.0, 0.85, 0.28, 1.0)
			_spawn_ring(fx_root, from_pos, Color(0.35, 0.88, 1.0, 0.85), 0.4, 1.5, 0.28)
			_spawn_ring(fx_root, primary_target, bash_col, 0.3, 2.2, 0.28, 0.05)
			var impact_b: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
				ShaderLibrary.GLOW_ORB_TEX_PATH, bash_col, primary_target, Vector2(1.3, 1.3), "BashFlash"
			)
			fx_root.add_child(impact_b)
			var ib_tw: Tween = _make_bound_tween(fx_root)
			ib_tw.tween_property(impact_b, "modulate:a", 0.0, 0.28)
			fx_root.add_child(_make_burst_particles(primary_target, bash_col, 16, 0.4, 40.0, 90.0))

		&"pack_vengeance":
			lifetime = 0.6
			var pv_col: Color = Color(1.0, 0.32, 0.28, 1.0) if not is_crit else Color(1.0, 0.88, 0.25, 1.0)
			for sign_v: float in [-1.0, 1.0]:
				var x_line: Line2D = Line2D.new()
				x_line.process_mode = Node.PROCESS_MODE_PAUSABLE
				x_line.material = ShaderLibrary.get_additive_material()
				x_line.width = 3.2
				x_line.default_color = pv_col
				x_line.points = PackedVector2Array([
					primary_target + Vector2(-20.0, -18.0 * sign_v),
					primary_target + Vector2(20.0, 18.0 * sign_v)
				])
				fx_root.add_child(x_line)
				var xt: Tween = _make_bound_tween(fx_root)
				xt.tween_property(x_line, "modulate:a", 0.0, 0.28)
			_spawn_ring(fx_root, primary_target, pv_col, 0.35, 2.1, 0.3, 0.04)
			fx_root.add_child(_make_burst_particles(primary_target, pv_col, 16, 0.38, 40.0, 90.0))

		&"heat_shield":
			lifetime = 0.65
			var sh_col: Color = Color(0.35, 0.88, 1.0, 0.92)
			for ap: Vector2 in targets:
				_spawn_ring(fx_root, ap, sh_col, 0.35, 1.55, 0.36)
				var sh_orb: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
					ShaderLibrary.GLOW_ORB_TEX_PATH, sh_col, ap, Vector2(0.95, 0.95), "ShieldOrb"
				)
				fx_root.add_child(sh_orb)
				var stw: Tween = _make_bound_tween(fx_root)
				stw.tween_property(sh_orb, "modulate:a", 0.0, 0.38)

		&"overdrive":
			lifetime = 0.6
			var od_col: Color = Color(0.35, 1.0, 0.72, 0.95)
			for ap: Vector2 in targets:
				_spawn_ring(fx_root, ap + Vector2(0, 10), od_col, 0.3, 1.35, 0.32)
				for s_k: int in range(-1, 2):
					var streak: Line2D = Line2D.new()
					streak.process_mode = Node.PROCESS_MODE_PAUSABLE
					streak.material = ShaderLibrary.get_additive_material()
					streak.width = 2.0
					streak.default_color = od_col
					var bx: float = ap.x + float(s_k) * 10.0
					streak.points = PackedVector2Array([Vector2(bx, ap.y + 16.0), Vector2(bx, ap.y - 18.0)])
					fx_root.add_child(streak)
					var st_tw: Tween = _make_bound_tween(fx_root)
					st_tw.set_parallel(true)
					st_tw.tween_property(streak, "position:y", -14.0, 0.32)
					st_tw.tween_property(streak, "modulate:a", 0.0, 0.34)

		&"enemy_laser":
			lifetime = 0.55
			var el_col: Color = Color(1.0, 0.28, 0.42, 0.95)
			for b_idx: int in range(2):
				var off_y: float = float(b_idx) * 8.0 - 4.0
				_spawn_beam(fx_root, from_pos + Vector2(0, off_y), primary_target + Vector2(0, off_y), el_col, 1.0, 0.24, float(b_idx) * 0.05)
			fx_root.add_child(_make_burst_particles(primary_target, el_col, 12, 0.35, 30.0, 75.0))

		&"enemy_acid":
			lifetime = 0.75
			var ac_col: Color = Color(0.48, 1.0, 0.25, 0.95)
			for d_i: int in range(6):
				var drop: Sprite2D = Sprite2D.new()
				drop.process_mode = Node.PROCESS_MODE_PAUSABLE
				drop.texture = get_acid_drop_texture()
				drop.position = from_pos
				fx_root.add_child(drop)
				var dst_d: Vector2 = primary_target + Vector2(float((d_i % 3) - 1) * 10.0, float((d_i / 3) - 1) * 6.0)
				var arc_h: float = 34.0 + float(d_i % 3) * 12.0
				var dt: Tween = _make_bound_tween(fx_root)
				dt.tween_interval(float(d_i) * 0.035)
				dt.tween_method(func(t: float) -> void:
					if is_instance_valid(drop):
						drop.position = from_pos.lerp(dst_d, t) + Vector2(0.0, -sin(t * PI) * arc_h)
				, 0.0, 1.0, 0.28)
				dt.tween_property(drop, "modulate:a", 0.0, 0.08)
			_spawn_ring(fx_root, primary_target, ac_col, 0.3, 1.65, 0.34, 0.22)
			fx_root.add_child(_make_burst_particles(primary_target, ac_col, 12, 0.42, 25.0, 65.0))

		&"enemy_press":
			lifetime = 0.7
			var press_col: Color = Color(1.0, 0.45, 0.2, 0.95)
			for tp: Vector2 in targets:
				var piston: Polygon2D = Polygon2D.new()
				piston.process_mode = Node.PROCESS_MODE_PAUSABLE
				piston.polygon = PackedVector2Array([
					Vector2(-22, -16), Vector2(22, -16), Vector2(22, 6), Vector2(-22, 6)
				])
				piston.color = Color(0.42, 0.46, 0.54, 0.95)
				piston.position = tp + Vector2(0.0, -76.0)
				fx_root.add_child(piston)

				var p_tw: Tween = _make_bound_tween(fx_root)
				p_tw.tween_property(piston, "position", tp + Vector2(0.0, 4.0), 0.15).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
				p_tw.tween_callback(func() -> void:
					if is_instance_valid(fx_root):
						_spawn_ring(fx_root, tp + Vector2(0, 10), press_col, 0.4, 2.1, 0.28)
						fx_root.add_child(_make_burst_particles(tp + Vector2(0, 8), press_col, 14, 0.36, 40.0, 85.0, Vector2(0, 40), 140.0))
				)
				p_tw.tween_property(piston, "position", tp + Vector2(0.0, -32.0), 0.18)
				p_tw.parallel().tween_property(piston, "modulate:a", 0.0, 0.18)

		&"enemy_satellite":
			lifetime = 0.75
			var sat_col: Color = Color(0.38, 0.96, 1.0, 0.96)
			for tp: Vector2 in targets:
				var sky_top: Vector2 = Vector2(tp.x, 20.0)
				_spawn_beam(fx_root, sky_top, tp, sat_col, 1.35, 0.32, 0.0)
				_spawn_ring(fx_root, tp, sat_col, 0.35, 2.2, 0.34, 0.05)
				fx_root.add_child(_make_burst_particles(tp, sat_col, 14, 0.4, 35.0, 80.0))

		&"enemy_interference":
			lifetime = 0.7
			var int_col: Color = Color(0.88, 0.32, 1.0, 0.95)
			for idx_i: int in range(3):
				_spawn_ring(fx_root, primary_target, int_col, 0.3, 1.8 + float(idx_i) * 0.4, 0.3, float(idx_i) * 0.06)
			_spawn_beam(fx_root, from_pos, primary_target, int_col, 0.95, 0.26, 0.0)

		_:
			lifetime = 0.5
			var gen_col: Color = Color(1.0, 0.35, 0.42, 0.95) if is_enemy else (Color(1.0, 0.9, 0.35, 0.98) if is_crit else Color(0.35, 0.96, 1.0, 0.95))
			for tp: Vector2 in targets:
				_spawn_beam(fx_root, from_pos, tp, gen_col, 1.2 if is_crit else 0.9, 0.22)
				fx_root.add_child(_make_burst_particles(tp, gen_col, 10, 0.32, 30.0, 70.0))

	_attach_auto_free(fx_root, lifetime)
	return fx_root


static func spawn_part_debris_burst(
	parent: Node,
	spawn_pos: Vector2,
	slot: PartData.PartSlot,
	is_enemy: bool = false
) -> Node2D:
	if parent == null:
		return null
	var holder: Node2D = Node2D.new()
	holder.name = "PartDebrisBurst"
	holder.process_mode = Node.PROCESS_MODE_PAUSABLE
	holder.z_index = 27
	parent.add_child(holder)

	var slot_col: Color = Color(1.0, 0.72, 0.24, 1.0)
	if slot == PartData.PartSlot.LEGS:
		slot_col = Color(0.45, 0.95, 0.52, 1.0)
	elif slot == PartData.PartSlot.BODY:
		slot_col = Color(1.0, 0.36, 0.32, 1.0)
	if is_enemy:
		slot_col = slot_col.lerp(Color(1.0, 0.42, 0.22, 1.0), 0.35)

	var chunks: CPUParticles2D = _make_burst_particles(
		spawn_pos, slot_col, 16, 0.65, 55.0, 125.0, Vector2(0, 175), 180.0, Vector2(0, -1), get_debris_texture()
	)
	chunks.scale_amount_min = 0.9
	chunks.scale_amount_max = 1.4
	chunks.angular_velocity_min = -360.0
	chunks.angular_velocity_max = 360.0
	holder.add_child(chunks)

	var sparks: CPUParticles2D = _make_burst_particles(
		spawn_pos, Color(1.0, 0.88, 0.3, 1.0), 18, 0.45, 45.0, 105.0, Vector2(0, 90), 180.0
	)
	holder.add_child(sparks)

	_spawn_ring(holder, spawn_pos, slot_col, 0.35, 2.35, 0.32, 0.0)
	var flash: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_ORB_TEX_PATH, Color(1.0, 0.82, 0.35, 0.95), spawn_pos, Vector2(1.4, 1.4), "BreakFlash"
	)
	holder.add_child(flash)
	var f_tw: Tween = _make_bound_tween(holder)
	f_tw.tween_property(flash, "modulate:a", 0.0, 0.25)

	_attach_auto_free(holder, 0.85)
	return holder


static func spawn_electric_arc(
	parent: Node,
	local_pos: Vector2,
	arc_color: Color = Color(0.45, 0.95, 1.0, 1.0),
	rng: RandomNumberGenerator = null
) -> Line2D:
	if parent == null:
		return null
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var arc: Line2D = Line2D.new()
	arc.name = "BrokenElectricArc"
	arc.process_mode = Node.PROCESS_MODE_PAUSABLE
	arc.material = ShaderLibrary.get_additive_material()
	arc.z_index = 12
	arc.width = 1.5
	arc.default_color = arc_color

	var pts: PackedVector2Array = PackedVector2Array()
	var angle: float = local_rng.randf_range(0.0, TAU)
	var dir: Vector2 = Vector2(cos(angle), sin(angle))
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var span: float = local_rng.randf_range(8.0, 12.0)
	var start_p: Vector2 = local_pos - dir * (span * 0.5)
	var end_p: Vector2 = local_pos + dir * (span * 0.5)
	for step: int in range(5):
		var t: float = float(step) / 4.0
		var p: Vector2 = start_p.lerp(end_p, t)
		if step > 0 and step < 4:
			p += perp * local_rng.randf_range(-4.5, 4.5)
		pts.append(p)
	arc.points = pts
	parent.add_child(arc)

	var tw: Tween = arc.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	tw.tween_property(arc, "modulate:a", 0.25, 0.05)
	tw.tween_property(arc, "modulate:a", 1.0, 0.04)
	tw.tween_property(arc, "modulate:a", 0.0, 0.06)
	tw.finished.connect(arc.queue_free)
	return arc


static func spawn_fusion_docking_burst(
	parent: Node,
	dock_pos: Vector2,
	tier: int,
	colors: Array[Color]
) -> Node2D:
	if parent == null:
		return null
	var fx_root: Node2D = Node2D.new()
	fx_root.name = "FusionDockingBurst"
	fx_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	fx_root.z_index = 28
	parent.add_child(fx_root)

	var palette: Array[Color] = colors.duplicate()
	if palette.is_empty():
		palette.append(Color(0.35, 0.96, 1.0, 1.0))
		palette.append(Color(1.0, 0.9, 0.3, 1.0))

	var top_y: float = 18.0
	var bot_y: float = dock_pos.y + 44.0
	var beam_len: float = maxf(48.0, bot_y - top_y)
	var beam_mid: Vector2 = Vector2(dock_pos.x, (top_y + bot_y) * 0.5)
	var beam_col: Color = palette[0]
	var beam_spr: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEAM_TEX_PATH,
		beam_col,
		beam_mid,
		Vector2(beam_len / 42.0, 1.5 + float(tier) * 0.35),
		"HarmonyBeamGlow"
	)
	beam_spr.process_mode = Node.PROCESS_MODE_PAUSABLE
	beam_spr.rotation = PI * 0.5
	fx_root.add_child(beam_spr)

	var core_line: Line2D = Line2D.new()
	core_line.name = "HarmonyBeamCore"
	core_line.process_mode = Node.PROCESS_MODE_PAUSABLE
	core_line.material = ShaderLibrary.get_additive_material()
	core_line.width = 8.0 + float(tier) * 1.2
	core_line.default_color = Color(1.0, 0.97, 0.78, 1.0)
	core_line.points = PackedVector2Array([Vector2(dock_pos.x, top_y), Vector2(dock_pos.x, bot_y)])
	fx_root.add_child(core_line)

	var beam_tw: Tween = _make_bound_tween(fx_root)
	beam_tw.set_parallel(true)
	beam_tw.tween_property(beam_spr, "scale:y", 0.15, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	beam_tw.tween_property(beam_spr, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	beam_tw.tween_property(core_line, "width", 0.5, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	beam_tw.tween_property(core_line, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var central_flash: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEACON_TEX_PATH,
		Color(1.0, 0.95, 0.6, 0.98),
		dock_pos,
		Vector2(0.8, 0.8),
		"HarmonyBeaconFlash"
	)
	central_flash.process_mode = Node.PROCESS_MODE_PAUSABLE
	fx_root.add_child(central_flash)
	var fl_tw: Tween = _make_bound_tween(fx_root)
	fl_tw.set_parallel(true)
	fl_tw.tween_property(central_flash, "scale", Vector2(2.2, 2.2), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fl_tw.tween_property(central_flash, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# Sound waves (3 staggered rings + 6 notes)
	for r_i: int in range(3):
		var ring_col: Color = palette[r_i % palette.size()]
		_spawn_ring(fx_root, dock_pos, ring_col, 0.45, 2.6 + float(r_i) * 0.65, 0.36, float(r_i) * 0.05)

	for n_i: int in range(6):
		var note: Sprite2D = Sprite2D.new()
		note.name = "HarmonyNote_" + str(n_i)
		note.process_mode = Node.PROCESS_MODE_PAUSABLE
		note.texture = get_note_texture(n_i % 2)
		note.position = dock_pos
		note.modulate = palette[n_i % palette.size()]
		fx_root.add_child(note)
		var ang: float = (TAU / 6.0) * float(n_i) - 0.35
		var dst: Vector2 = dock_pos + Vector2(cos(ang) * 48.0, sin(ang) * 34.0 - 12.0)
		var n_tw: Tween = _make_bound_tween(fx_root)
		n_tw.set_parallel(true)
		n_tw.tween_property(note, "position", dst, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		n_tw.tween_property(note, "rotation", 0.45 if (n_i % 2 == 0) else -0.45, 0.38)
		n_tw.tween_property(note, "modulate:a", 0.0, 0.38).set_ease(Tween.EASE_IN)

	# Constituent colored spark bursts
	for p_col: Color in palette:
		var burst: CPUParticles2D = _make_burst_particles(
			dock_pos, p_col, 10 + tier * 2, 0.45, 42.0, 105.0, Vector2(0, 70), 180.0
		)
		fx_root.add_child(burst)

	_attach_auto_free(fx_root, 0.65)
	return fx_root


static func spawn_boss_shield_shatter(
	parent: Node,
	boss_pos: Vector2,
	shatter_color: Color,
	next_phase_color: Color,
	shard_count: int = 18
) -> Node2D:
	if parent == null:
		return null
	var fx_root: Node2D = Node2D.new()
	fx_root.name = "BossShieldShatterVFX"
	fx_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	fx_root.z_index = 29
	parent.add_child(fx_root)

	var flash: Sprite2D = ShaderLibrary.create_additive_glow_sprite(
		ShaderLibrary.GLOW_BEACON_TEX_PATH,
		Color(1.0, 0.98, 0.9, 0.96),
		boss_pos,
		Vector2(0.85, 0.85),
		"ShatterFlash"
	)
	flash.process_mode = Node.PROCESS_MODE_PAUSABLE
	fx_root.add_child(flash)
	var f_tw: Tween = _make_bound_tween(fx_root)
	f_tw.set_parallel(true)
	f_tw.tween_property(flash, "scale", Vector2(2.3, 2.3), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	f_tw.tween_property(flash, "modulate:a", 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	var count: int = maxi(6, shard_count)
	for s_i: int in range(count):
		var ang: float = (TAU / float(count)) * float(s_i)
		var shard: Polygon2D = Polygon2D.new()
		shard.name = "ShieldShard_" + str(s_i)
		shard.process_mode = Node.PROCESS_MODE_PAUSABLE
		shard.material = ShaderLibrary.get_additive_material()
		var sz: float = 5.5 if (s_i % 2 == 0) else 4.0
		shard.polygon = PackedVector2Array([
			Vector2(0.0, -sz),
			Vector2(sz * 0.75, sz * 0.65),
			Vector2(-sz * 0.75, sz * 0.45)
		])
		shard.color = shatter_color.lerp(Color.WHITE, 0.35 if (s_i % 2 == 0) else 0.1)
		shard.position = boss_pos + Vector2(cos(ang), sin(ang)) * 22.0
		shard.rotation = ang
		fx_root.add_child(shard)

		var dist_out: float = 56.0 + float(s_i % 3) * 16.0
		var target_pos: Vector2 = boss_pos + Vector2(cos(ang), sin(ang)) * dist_out
		var s_tw: Tween = _make_bound_tween(fx_root)
		s_tw.set_parallel(true)
		s_tw.tween_property(shard, "position", target_pos, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		s_tw.tween_property(shard, "rotation", ang + (2.8 if (s_i % 2 == 0) else -2.8), 0.42)
		s_tw.tween_property(shard, "modulate:a", 0.0, 0.42).set_ease(Tween.EASE_IN)

	var sparks: CPUParticles2D = _make_burst_particles(
		boss_pos, shatter_color, 20, 0.48, 45.0, 115.0, Vector2(0, 80), 180.0
	)
	fx_root.add_child(sparks)

	_spawn_ring(fx_root, boss_pos, shatter_color, 0.5, 3.1, 0.34, 0.0)
	_spawn_ring(fx_root, boss_pos, next_phase_color, 0.4, 2.6, 0.36, 0.10)

	_attach_auto_free(fx_root, 0.7)
	return fx_root


static func spawn_radio_interference_wave(
	parent: Node,
	boss_pos: Vector2,
	phase_color: Color,
	interference_color: Color,
	wave_rings: int = 3,
	scanline_bars: int = 6
) -> Node2D:
	if parent == null:
		return null
	var fx_root: Node2D = Node2D.new()
	fx_root.name = "RadioInterferenceWaveVFX"
	fx_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	fx_root.z_index = 29
	parent.add_child(fx_root)

	var rings_n: int = maxi(1, wave_rings)
	for r_i: int in range(rings_n):
		var col: Color = interference_color if (r_i % 2 == 0) else phase_color
		var ring: Sprite2D = _spawn_ring(fx_root, boss_pos, col, 0.45, 2.5 + float(r_i) * 0.55, 0.34, float(r_i) * 0.05)
		ring.scale = Vector2(0.55, 0.35)

	# 3 jagged radio-waveform arcs sweeping outward toward the party
	for w_i: int in range(3):
		var wave: Line2D = Line2D.new()
		wave.name = "StaticWaveform_" + str(w_i)
		wave.process_mode = Node.PROCESS_MODE_PAUSABLE
		wave.material = ShaderLibrary.get_additive_material()
		wave.width = 2.0
		wave.default_color = interference_color if (w_i != 1) else phase_color
		var pts: PackedVector2Array = PackedVector2Array()
		for seg_k: int in range(9):
			var y_off: float = float(seg_k - 4) * 7.5
			var zig: float = (-6.0 if (seg_k % 2 == 0) else 6.0) + float(w_i - 1) * 3.0
			pts.append(Vector2(zig, y_off))
		wave.points = pts
		wave.position = boss_pos + Vector2(-14.0, 0.0)
		fx_root.add_child(wave)

		var w_tw: Tween = _make_bound_tween(fx_root)
		w_tw.tween_interval(float(w_i) * 0.04)
		w_tw.set_parallel(true)
		w_tw.tween_property(wave, "position:x", boss_pos.x - 105.0 - float(w_i) * 18.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		w_tw.tween_property(wave, "modulate:a", 0.0, 0.36).set_ease(Tween.EASE_IN)

	# Horizontal scanline glitch bars flickering around boss
	var bars_n: int = maxi(2, scanline_bars)
	for b_i: int in range(bars_n):
		var bar: Polygon2D = Polygon2D.new()
		bar.name = "GlitchScanBar_" + str(b_i)
		bar.process_mode = Node.PROCESS_MODE_PAUSABLE
		bar.material = ShaderLibrary.get_additive_material()
		var half_w: float = 24.0 + float((b_i * 7) % 18)
		bar.polygon = PackedVector2Array([
			Vector2(-half_w, -1.5),
			Vector2(half_w, -1.5),
			Vector2(half_w, 1.5),
			Vector2(-half_w, 1.5)
		])
		bar.color = interference_color if (b_i % 2 == 0) else Color(0.28, 0.94, 1.0, 0.9)
		var y_bar: float = float(b_i) * 11.0 - float(bars_n - 1) * 5.5
		var x_shift: float = -10.0 if (b_i % 2 == 0) else 10.0
		bar.position = boss_pos + Vector2(x_shift, y_bar)
		fx_root.add_child(bar)

		var b_tw: Tween = _make_bound_tween(fx_root)
		b_tw.tween_property(bar, "position:x", boss_pos.x - x_shift * 1.4, 0.14)
		b_tw.parallel().tween_property(bar, "modulate:a", 0.0, 0.38).set_ease(Tween.EASE_IN)

	var static_sparks: CPUParticles2D = _make_burst_particles(
		boss_pos, interference_color, 14, 0.38, 35.0, 90.0, Vector2(0, 25), 180.0
	)
	fx_root.add_child(static_sparks)

	_attach_auto_free(fx_root, 0.65)
	return fx_root
