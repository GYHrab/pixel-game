shader_type canvas_item;

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float phase_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.36, 0.44, 1.0);
uniform vec4 phase_color : source_color = vec4(0.68, 0.42, 1.0, 0.52);

vec3 dead_cells_posterize(vec3 col) {
	// 1. Lift saturation & punch contrast so muddy 3D PBR becomes bold pixel color blocks
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 sat = mix(vec3(lum), col, 1.38);
	sat = clamp((sat - 0.06) * 1.18, 0.0, 1.0);

	// 2. Quantize into 4 crisp cel-shaded luminance bands (Dead Cells style!)
	float q_lum = floor(lum * 4.5 + 0.35) / 4.5;
	float scale = (lum > 0.02) ? (q_lum / lum) : 0.0;
	vec3 banded = clamp(sat * mix(1.0, scale, 0.72), 0.0, 1.0);

	// 3. Push deep shadows toward cool dark indigo instead of muddy grey
	float shadow_w = smoothstep(0.32, 0.05, lum);
	banded = mix(banded, banded * vec3(0.55, 0.65, 0.92), shadow_w * 0.55);
	return banded;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec4 c = texture(TEXTURE, UV);

	if (c.a >= 0.48) {
		vec3 rgb = dead_cells_posterize(c.rgb);
		if (flash_amount > 0.01) {
			rgb = mix(rgb, flash_color.rgb, flash_amount * 0.82);
		}
		float out_a = 1.0;
		if (phase_amount > 0.01) {
			rgb = mix(rgb, phase_color.rgb, phase_amount * 0.65);
			out_a = mix(1.0, phase_color.a, phase_amount);
		}
		COLOR = vec4(rgb, out_a);
	} else {
		// Crisp 1px dark indigo pixel outline
		vec4 n1 = texture(TEXTURE, UV + vec2(px.x, 0.0));
		vec4 n2 = texture(TEXTURE, UV + vec2(-px.x, 0.0));
		vec4 n3 = texture(TEXTURE, UV + vec2(0.0, px.y));
		vec4 n4 = texture(TEXTURE, UV + vec2(0.0, -px.y));

		float hit = step(0.48, n1.a) + step(0.48, n2.a) + step(0.48, n3.a) + step(0.48, n4.a);
		if (hit > 0.5) {
			float out_a = mix(1.0, phase_color.a, phase_amount);
			COLOR = vec4(0.05, 0.06, 0.11, out_a);
		} else {
			COLOR = vec4(0.0);
		}
	}
}
