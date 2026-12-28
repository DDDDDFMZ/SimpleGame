shader_type canvas_item;

// GL Compatibility safe 4-tone faction key swap, outline tint, hit flash, and concealment shader.
uniform int faction_mode = 0; // 0 = player blue/native, 1 = enemy crimson, 2 = mist teal, -1 = native bespoke palette
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float concealed_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 outline_tint : source_color = vec4(0.07843, 0.06275, 0.10980, 1.0);

const float KEY_TOL = 0.04;
const float OUTLINE_TOL = 0.032;

const vec3 OUTLINE_KEY = vec3(0.07843, 0.06275, 0.10980); // #14101C

const vec3 P_KEY_0 = vec3(0.07451, 0.14902, 0.25882); // #132642
const vec3 P_KEY_1 = vec3(0.12157, 0.24706, 0.40000); // #1F3F66
const vec3 P_KEY_2 = vec3(0.23137, 0.45882, 0.72157); // #3B75B8
const vec3 P_KEY_3 = vec3(0.47843, 0.71373, 0.92157); // #7AB6EB

const vec3 E_KEY_0 = vec3(0.21176, 0.05490, 0.07843); // #360E14
const vec3 E_KEY_1 = vec3(0.36863, 0.10196, 0.12549); // #5E1A20
const vec3 E_KEY_2 = vec3(0.72157, 0.23137, 0.23137); // #B83B3B
const vec3 E_KEY_3 = vec3(0.90980, 0.43529, 0.39216); // #E86F64

const vec3 M_KEY_0 = vec3(0.06667, 0.11765, 0.12941); // #111E21
const vec3 M_KEY_1 = vec3(0.11765, 0.20000, 0.21176); // #1E3336
const vec3 M_KEY_2 = vec3(0.30588, 0.56078, 0.52157); // #4E8F85
const vec3 M_KEY_3 = vec3(0.61176, 0.89020, 0.83137); // #9CE3D4

vec3 remap_faction(vec3 rgb, int mode) {
	if (mode == 1) {
		if (distance(rgb, P_KEY_0) <= KEY_TOL) { return E_KEY_0; }
		if (distance(rgb, P_KEY_1) <= KEY_TOL) { return E_KEY_1; }
		if (distance(rgb, P_KEY_2) <= KEY_TOL) { return E_KEY_2; }
		if (distance(rgb, P_KEY_3) <= KEY_TOL) { return E_KEY_3; }
	} else if (mode == 2) {
		if (distance(rgb, P_KEY_0) <= KEY_TOL) { return M_KEY_0; }
		if (distance(rgb, P_KEY_1) <= KEY_TOL) { return M_KEY_1; }
		if (distance(rgb, P_KEY_2) <= KEY_TOL) { return M_KEY_2; }
		if (distance(rgb, P_KEY_3) <= KEY_TOL) { return M_KEY_3; }
	}
	return rgb;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float alpha = tex.a * COLOR.a;
	if (alpha <= 0.004) {
		discard;
	}
	vec3 rgb = tex.rgb;
	if (distance(rgb, OUTLINE_KEY) <= OUTLINE_TOL) {
		rgb = outline_tint.rgb;
	} else if (faction_mode > 0) {
		rgb = remap_faction(rgb, faction_mode);
	}
	if (concealed_amount > 0.001) {
		float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
		vec3 misty = mix(vec3(luma * 0.72), vec3(0.32, 0.58, 0.56), 0.48);
		rgb = mix(rgb, misty, concealed_amount * 0.72);
		alpha *= mix(1.0, 0.44, concealed_amount);
	}
	if (hit_flash > 0.001) {
		rgb = mix(rgb, vec3(1.0, 0.95, 0.80), clamp(hit_flash, 0.0, 1.0));
	}
	COLOR = vec4(rgb, alpha);
}
