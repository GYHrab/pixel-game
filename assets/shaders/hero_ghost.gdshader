shader_type canvas_item;

uniform vec4 ghost_color : source_color = vec4(0.22, 0.95, 1.0, 0.72);
uniform float rim_boost : hint_range(0.0, 1.0) = 0.28;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.1) {
		discard;
	}
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(ghost_color.rgb, vec3(1.0), clamp(lum * rim_boost, 0.0, 0.45));
	COLOR = vec4(col, tex.a * ghost_color.a);
}
