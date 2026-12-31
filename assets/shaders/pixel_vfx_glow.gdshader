shader_type canvas_item;
// 《脊城》像素 VFX 发光着色器：保持 1:1 像素硬边，仅在相邻 1px 处叠加像素级发光。
uniform float glow_strength : hint_range(0.0, 2.0) = 0.65;
uniform float glow_breath : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec4 n = texture(TEXTURE, UV + vec2(px.x, 0.0))
		+ texture(TEXTURE, UV - vec2(px.x, 0.0))
		+ texture(TEXTURE, UV + vec2(0.0, px.y))
		+ texture(TEXTURE, UV - vec2(0.0, px.y));
	n *= 0.25;
	float pulse = 1.0 + glow_breath * 0.35 * sin(TIME * 18.0);
	float ga = n.a * glow_strength * pulse;
	vec3 glow_rgb = n.rgb * tint.rgb;
	vec3 core_rgb = c.rgb * tint.rgb;
	vec3 rgb = mix(glow_rgb, core_rgb, step(0.01, c.a));
	float alpha = max(c.a, ga * 0.72) * tint.a;
	COLOR = vec4(rgb, alpha);
}
