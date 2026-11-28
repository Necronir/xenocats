shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(1.0, 0.92, 0.35, 1.0);
uniform float outline_width : hint_range(0.0, 4.0) = 1.0;
uniform float pulse_speed : hint_range(0.0, 12.0) = 4.5;
uniform float pulse_min : hint_range(0.0, 1.0) = 0.55;
uniform float enabled : hint_range(0.0, 1.0) = 1.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 base = COLOR;
	if (enabled <= 0.001 || outline_width <= 0.001) {
		COLOR = base;
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
		vec2 uv_l = UV + vec2(-px.x, 0.0);
		vec2 uv_r = UV + vec2(px.x, 0.0);
		vec2 uv_u = UV + vec2(0.0, -px.y);
		vec2 uv_d = UV + vec2(0.0, px.y);

		float a_left = (uv_l.x < 0.0 || uv_l.x > 1.0 || uv_l.y < 0.0 || uv_l.y > 1.0) ? 0.0 : texture(TEXTURE, uv_l).a;
		float a_right = (uv_r.x < 0.0 || uv_r.x > 1.0 || uv_r.y < 0.0 || uv_r.y > 1.0) ? 0.0 : texture(TEXTURE, uv_r).a;
		float a_up = (uv_u.x < 0.0 || uv_u.x > 1.0 || uv_u.y < 0.0 || uv_u.y > 1.0) ? 0.0 : texture(TEXTURE, uv_u).a;
		float a_down = (uv_d.x < 0.0 || uv_d.x > 1.0 || uv_d.y < 0.0 || uv_d.y > 1.0) ? 0.0 : texture(TEXTURE, uv_d).a;

		float max_neighbor = max(max(a_left, a_right), max(a_up, a_down));
		float min_neighbor = min(min(a_left, a_right), min(a_up, a_down));

		float t = mod(TIME, 1000.0);
		float pulse = mix(pulse_min, 1.0, 0.5 + 0.5 * sin(t * pulse_speed));

		if (base.a < 0.1 && max_neighbor > 0.1) {
			COLOR = vec4(outline_color.rgb, outline_color.a * pulse * enabled * v_modulate.a);
		} else if (base.a >= 0.1 && min_neighbor < 0.1 && (UV.x < px.x || UV.x > 1.0 - px.x || UV.y < px.y || UV.y > 1.0 - px.y)) {
			vec3 rim = mix(base.rgb, outline_color.rgb, 0.85 * pulse * enabled);
			COLOR = vec4(rim, base.a);
		} else {
			COLOR = base;
		}
	}
}
