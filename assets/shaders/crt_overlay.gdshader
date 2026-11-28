shader_type canvas_item;

uniform float scanline_opacity : hint_range(0.0, 0.5) = 0.12;
uniform float scanline_count : hint_range(60.0, 720.0) = 360.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.34;
uniform float vignette_softness : hint_range(0.1, 1.0) = 0.52;
uniform float phosphor_tint : hint_range(0.0, 0.25) = 0.035;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.12, 1.0));
	float vignette = smoothstep(vignette_softness, 0.92, dist) * vignette_strength;

	float scan_phase = 0.5 - 0.5 * cos(UV.y * scanline_count * 6.2831853);
	float scan_alpha = scan_phase * scanline_opacity;

	float subpixel = mod(floor(UV.x * 640.0), 3.0);
	vec3 tint_rgb = vec3(
		subpixel < 0.5 ? phosphor_tint : 0.0,
		(subpixel >= 0.5 && subpixel < 1.5) ? phosphor_tint * 0.85 : 0.0,
		subpixel >= 1.5 ? phosphor_tint : 0.0
	);

	float total_alpha = clamp(vignette + scan_alpha - vignette * scan_alpha * 0.4, 0.0, 0.72);
	vec3 overlay_rgb = mix(tint_rgb * 0.4, vec3(0.01, 0.02, 0.05), clamp(vignette * 1.4 + scan_alpha, 0.0, 1.0));

	COLOR = vec4(overlay_rgb, total_alpha);
}
