shader_type canvas_item;

// GL Compatibility pixel-art water shader with shape-aware rendering:
// - u_water_meta (nearest, tile grid): R = 0 non-water / 0.5 pond / 1.0 river, GB = river flow dir
// - u_water_sdf  (linear, 4x subcell): R/G = normalized distance inside water to nearest true land
// - u_noise_tex  (linear, repeat): seamless tileable RGB noise (R=main wave, G=crest/glint, B=depth)
uniform sampler2D u_water_meta : filter_nearest, repeat_disable;
uniform sampler2D u_water_sdf : filter_linear, repeat_disable;
uniform sampler2D u_noise_tex : filter_linear, repeat_enable;
uniform float u_time = 0.0;
uniform vec2 u_world_size = vec2(1600.0, 900.0);
uniform float u_pixel_size = 2.0;

uniform vec4 u_deep_color : source_color = vec4(0.11, 0.21, 0.28, 1.0);
uniform vec4 u_shallow_color : source_color = vec4(0.20, 0.34, 0.42, 1.0);
uniform vec4 u_bank_shadow_color : source_color = vec4(0.05, 0.09, 0.13, 0.55);
uniform vec4 u_foam_color : source_color = vec4(0.76, 0.84, 0.88, 0.72);
uniform vec4 u_glint_color : source_color = vec4(0.92, 0.94, 0.90, 0.48);
uniform vec4 u_aether_tint : source_color = vec4(0.18, 0.58, 0.60, 0.0);

uniform float u_flow_speed = 0.16;
uniform float u_wave_strength = 0.42;
uniform float u_pond_activity = 0.40;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 meta = texture(u_water_meta, UV);
	if (meta.r < 0.25) {
		// Strictly transparent outside water tiles: zero land halo, zero bridge tint.
		COLOR = vec4(0.0);
	} else {
		float water_sdf = texture(u_water_sdf, UV).r;
		vec2 px_pos = floor((UV * u_world_size) / max(1.0, u_pixel_size)) * max(1.0, u_pixel_size);
		vec2 nuv = px_pos / 128.0;

		// Soft recessed bank shadow near shoreline so water reads as sunk below land.
		float bank_ao = smoothstep(0.28, 0.0, water_sdf);
		float depth_t = smoothstep(0.06, 0.78, water_sdf);
		vec3 col = mix(u_shallow_color.rgb, u_deep_color.rgb, depth_t);

		if (meta.r < 0.75) {
			// --- Small pond / puddle: calm water + occasional random bubble or faint ripple ---
			vec3 base_n = texture(u_noise_tex, nuv * 0.9 + vec2(0.17, 0.31)).rgb;
			col = mix(col, u_shallow_color.rgb * 1.08, (base_n.b - 0.5) * 0.22);

			// Very sparse random ripples (each 24x24 world cell wakes up rarely).
			vec2 r_cell = floor(px_pos / 24.0);
			vec2 r_local = (fract(px_pos / 24.0) - 0.5) * 2.0;
			float r_slot = floor(u_time * 0.22 + hash21(r_cell) * 19.0);
			float r_seed = hash21(r_cell + vec2(r_slot * 1.7, r_slot * 3.1));
			float r_phase = fract(u_time * 0.22 + hash21(r_cell) * 19.0);
			if (r_seed > 1.0 - 0.16 * u_pond_activity && water_sdf > 0.14) {
				float dist = length(r_local);
				float rad = 0.08 + r_phase * 0.62;
				float ring = smoothstep(0.08, 0.015, abs(dist - rad)) * (1.0 - r_phase) * smoothstep(0.0, 0.08, r_phase);
				col = mix(col, u_foam_color.rgb, ring * 0.32);
			}

			// Occasional tiny rising pixel bubble inside quiet ponds.
			vec2 b_cell = floor(px_pos / 16.0);
			vec2 b_local = fract(px_pos / 16.0);
			float b_slot = floor(u_time * 0.35 + hash21(b_cell + vec2(7.3, 2.9)) * 23.0);
			float b_seed = hash21(b_cell + vec2(b_slot * 2.3, b_slot * 4.7));
			float b_phase = fract(u_time * 0.35 + hash21(b_cell + vec2(7.3, 2.9)) * 23.0);
			if (b_seed > 1.0 - 0.14 * u_pond_activity && water_sdf > 0.16) {
				vec2 b_pos = vec2(0.28 + 0.44 * hash21(b_cell + vec2(11.1, b_slot)), 0.72 - b_phase * 0.45);
				float b_dist = length(b_local - b_pos);
				float bubble = step(b_dist, 0.09) * sin(b_phase * 3.14159);
				col = mix(col, u_glint_color.rgb, bubble * 0.42);
			}
		} else {
			// --- River (including segments linked by bridges): seamless scrolling noise waves ---
			vec2 flow_dir = (meta.gb - 0.5) * 2.0;
			float flen = length(flow_dir);
			flow_dir = flen > 0.1 ? flow_dir / flen : vec2(0.0, 1.0);
			vec2 cross_dir = vec2(-flow_dir.y, flow_dir.x);

			vec2 drift1 = flow_dir * (u_time * u_flow_speed);
			vec2 drift2 = flow_dir * (u_time * u_flow_speed * 0.68) + cross_dir * (sin(u_time * 0.45) * 0.03);
			vec2 drift3 = flow_dir * (u_time * u_flow_speed * 1.32) - cross_dir * (u_time * u_flow_speed * 0.12);

			// Sample stretched slightly along cross-axis so crests read as horizontal river ripples.
			vec2 wave_uv1 = nuv * 1.15 - drift1;
			vec2 wave_uv2 = nuv * 1.85 - drift2 + vec2(0.37, 0.61);
			vec2 glint_uv = nuv * 2.40 - drift3 + vec2(0.73, 0.19);

			vec3 n1 = texture(u_noise_tex, wave_uv1).rgb;
			vec3 n2 = texture(u_noise_tex, wave_uv2).rgb;
			vec3 ng = texture(u_noise_tex, glint_uv).rgb;

			float wave = n1.r * 0.58 + n2.r * 0.42;
			float shade = (wave - 0.5) * 2.0 * u_wave_strength;
			col += mix(vec3(-0.04, -0.05, -0.04), vec3(0.05, 0.08, 0.09), clamp(shade * 0.5 + 0.5, 0.0, 1.0)) * abs(shade) * 1.6;

			// Restrained broken wave crests (no continuous flat stripes or glowing borders).
			float crest_field = n1.g * 0.55 + n2.g * 0.45;
			float crest = smoothstep(0.68, 0.80, crest_field) * smoothstep(0.04, 0.22, water_sdf);
			col = mix(col, u_foam_color.rgb, crest * u_foam_color.a * 0.70);

			// Specular wave-spray glints twinkling on top of moving crests.
			float glint_field = ng.g * crest_field;
			float glint = smoothstep(0.54, 0.67, glint_field) * smoothstep(0.06, 0.24, water_sdf);
			col = mix(col, u_glint_color.rgb, glint * u_glint_color.a);

			// Sparse dynamic shoreline lap flecks only where a wave crest meets the bank.
			float shore_lap = smoothstep(0.14, 0.02, water_sdf) * smoothstep(0.62, 0.78, n1.g);
			col = mix(col, u_foam_color.rgb, shore_lap * 0.36);

			// Very restrained deep-marsh aether tint (only non-zero on altar_storm / night_mist).
			if (u_aether_tint.a > 0.01) {
				float pulse = 0.65 + 0.35 * sin(u_time * 1.3 + n1.b * 4.2);
				float vein = smoothstep(0.64, 0.86, n2.b) * pulse;
				col = mix(col, u_aether_tint.rgb, vein * u_aether_tint.a);
			}
		}

		// Apply recessed bank shadow last so shoreline grounds cleanly without white halo.
		col = mix(col, u_bank_shadow_color.rgb, bank_ao * u_bank_shadow_color.a);
		COLOR = vec4(col, 1.0);
	}
}
