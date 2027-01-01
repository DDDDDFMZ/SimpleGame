shader_type canvas_item;

// Lightweight scrolling double-layer mist + subtle vignette for GL Compatibility.
uniform float u_time = 0.0;
uniform vec4 u_fog_color : source_color = vec4(0.55, 0.68, 0.78, 1.0);
uniform vec4 u_tint_color : source_color = vec4(0.18, 0.24, 0.34, 0.08);
uniform float u_fog_density : hint_range(0.0, 0.5) = 0.14;
uniform float u_vignette_strength : hint_range(0.0, 0.8) = 0.28;
uniform vec2 u_wind_dir = vec2(0.025, 0.008);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	v += 0.62 * value_noise(p);
	v += 0.38 * value_noise(p * 2.03 + vec2(4.7, 9.2));
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 d1 = u_wind_dir * u_time;
	vec2 d2 = u_wind_dir * (-0.55 * u_time) + vec2(0.0, 0.012 * u_time);

	float n1 = fbm2(uv * vec2(4.2, 2.6) + d1);
	float n2 = fbm2(uv * vec2(7.0, 4.0) + d2 + vec2(11.3, 3.7));
	float mist = smoothstep(0.32, 0.88, n1 * 0.6 + n2 * 0.4);

	// Soft edge vignette so center combat lane stays crystal clear
	vec2 c = (uv - 0.5) * vec2(1.15, 1.25);
	float vig = clamp(dot(c, c) * 1.45, 0.0, 1.0);
	float edge_mist = mix(0.45, 1.25, vig);

	float fog_alpha = clamp(mist * u_fog_density * edge_mist, 0.0, 0.38);
	float vig_alpha = clamp(vig * u_vignette_strength, 0.0, 0.46);

	vec3 col = mix(u_tint_color.rgb, u_fog_color.rgb, smoothstep(0.0, 0.25, fog_alpha));
	col = mix(col, vec3(0.04, 0.04, 0.07), vig_alpha * 0.85);
	float out_alpha = clamp(u_tint_color.a + fog_alpha * 0.82 + vig_alpha * 0.55, 0.0, 0.58);
	COLOR = vec4(col, out_alpha);
}
