shader_type canvas_item;

uniform float time_sec = 0.0;
uniform float brain_pulse = 0.0;
uniform vec2 brain_uv = vec2(0.872, 0.505);
uniform vec2 core_uv = vec2(0.885, 0.875);

void fragment() {
	vec2 uv = UV;

	// 1. Floating bio-brain organic heartbeat expansion/contraction (right portal)
	vec2 d_brain = uv - brain_uv;
	vec2 d_brain_aspect = vec2(d_brain.x * 1.777, d_brain.y);
	float r_brain = length(d_brain_aspect);
	if (r_brain < 0.16) {
		float w = smoothstep(0.16, 0.02, r_brain);
		// Radial breathing + tiny organic ripple
		float wave = sin(r_brain * 48.0 - time_sec * 4.5) * 0.0018;
		uv -= d_brain * (brain_pulse * 0.055 * w + wave * w);
	}

	// 2. Subtle atmospheric mist shimmer along the walkway horizon
	float mist_band = smoothstep(0.58, 0.72, uv.y) * smoothstep(0.86, 0.74, uv.y);
	uv.x += sin(uv.y * 55.0 + time_sec * 1.8) * 0.0009 * mist_band;

	vec4 col = texture(TEXTURE, uv);

	// 3. Subtle bio-core & brain warm pulse tint
	float core_w = smoothstep(0.09, 0.01, length(vec2((uv.x - core_uv.x) * 1.777, uv.y - core_uv.y)));
	col.rgb += vec3(0.22, 0.02, 0.03) * brain_pulse * (core_w + smoothstep(0.13, 0.02, r_brain) * 0.55);

	// 4. Ultra-subtle cyber scanline for crisp pixel-art cohesion
	float scan = 0.97 + 0.03 * sin(UV.y * 360.0 * 3.14159);
	col.rgb *= scan;

	COLOR = col;
}
