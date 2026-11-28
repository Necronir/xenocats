shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float chromatic_offset : hint_range(0.0, 0.08) = 0.018;
uniform float scanline_density : hint_range(16.0, 360.0) = 90.0;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.28;
uniform float jitter_speed : hint_range(0.0, 40.0) = 18.0;
uniform float band_displacement : hint_range(0.0, 0.12) = 0.035;
uniform float time_override = -1.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	float strength = clamp(intensity, 0.0, 1.0);
	if (strength <= 0.001) {
		COLOR = COLOR;
	} else {
		float raw_t = time_override >= 0.0 ? time_override : TIME;
		float t = mod(raw_t, 1000.0);
		float step_t = floor(t * jitter_speed);
		float band = floor(UV.y * 28.0);
		float band_noise = hash12(vec2(band, step_t));
		float burst = step(0.68, band_noise) * (band_noise - 0.68) * 3.125;
		float shift_x = (hash12(vec2(band + 13.0, step_t)) * 2.0 - 1.0) * band_displacement * strength * (0.25 + burst * 1.4);

		vec2 uv_mid = vec2(clamp(UV.x + shift_x, 0.0, 1.0), UV.y);
		float chroma = chromatic_offset * strength * (0.65 + burst);
		vec2 uv_r = vec2(clamp(uv_mid.x + chroma, 0.0, 1.0), uv_mid.y);
		vec2 uv_b = vec2(clamp(uv_mid.x - chroma, 0.0, 1.0), uv_mid.y);

		vec4 tex_mid = texture(TEXTURE, uv_mid);
		vec4 tex_r = texture(TEXTURE, uv_r);
		vec4 tex_b = texture(TEXTURE, uv_b);

		vec3 rgb_mid = tex_mid.rgb;
		vec3 rgb_r = tex_r.a > 0.05 ? tex_r.rgb : rgb_mid;
		vec3 rgb_b = tex_b.a > 0.05 ? tex_b.rgb : rgb_mid;

		vec3 chroma_rgb = vec3(rgb_r.r, rgb_mid.g, rgb_b.b);
		float out_alpha = max(tex_mid.a, max(tex_r.a, tex_b.a) * 0.45 * strength);

		float scan_wave = 0.5 + 0.5 * sin(UV.y * scanline_density * 6.2831853);
		float scan_mask = 1.0 - scanline_strength * strength * scan_wave;
		vec3 final_rgb = chroma_rgb * scan_mask;

		// Subtle cyan emergency frequency flash on high-noise bands
		float cyan_pulse = step(0.86, band_noise) * 0.35 * strength;
		final_rgb = mix(final_rgb, vec3(0.28, 0.94, 1.0), cyan_pulse * tex_mid.a);

		COLOR = vec4(final_rgb, out_alpha) * v_modulate;
	}
}
