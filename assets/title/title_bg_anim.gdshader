shader_type canvas_item;

uniform float time_sec = 0.0;
uniform float flesh_pulse = 0.0;

void fragment() {
	vec2 uv = UV;

	// 1. Subtle organic pulse on left biomechanical spine's crimson flesh roots
	float flesh_zone = smoothstep(0.46, 0.16, uv.x) * smoothstep(0.28, 0.56, uv.y);
	if (flesh_zone > 0.01) {
		float ripple = sin(uv.y * 34.0 - time_sec * 2.2) * 0.0012 * flesh_zone;
		uv.x += ripple * (0.4 + 0.6 * flesh_pulse);
	}

	// 2. Subtle horizon heat-shimmer around the synthwave sun on the right
	vec2 d_sun = vec2((uv.x - 0.905) * 1.777, uv.y - 0.505);
	float sun_zone = smoothstep(0.18, 0.03, length(d_sun));
	if (sun_zone > 0.01) {
		uv.x += sin(uv.y * 90.0 + time_sec * 2.6) * 0.0008 * sun_zone;
	}

	vec4 col = texture(TEXTURE, uv);

	// 3. Gentle crimson heartbeat warmth on the flesh roots
	col.rgb += vec3(0.14, 0.01, 0.025) * flesh_pulse * flesh_zone * smoothstep(0.35, 0.65, col.r - col.g);

	// 4. Ultra-subtle crisp scanline
	float scan = 0.975 + 0.025 * sin(UV.y * 360.0 * 3.14159);
	col.rgb *= scan;

	COLOR = col;
}
