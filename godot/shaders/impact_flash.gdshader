shader_type canvas_item;

uniform vec2 impact_uv = vec2(-1.0);

void fragment() {
	if (impact_uv.x < 0.0) {
		COLOR.rgb = vec3(1.0);
	} else {
		// 峰顶近景只在剑尖附近闪亮，让角、翼和鳞甲保留细节。
		vec2 delta = (UV - impact_uv) / TEXTURE_PIXEL_SIZE;
		float light = 1.0 - smoothstep(10.0, 225.0, length(delta));
		COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.93, 0.74), light * 0.85);
	}
}
