shader_type canvas_item;

uniform vec2 impact_uv = vec2(-1.0);
uniform vec2 ledge = vec2(0.0, 2.0);
uniform bool flashing = false;

void fragment() {
	if (impact_uv.x < 0.0) {
		COLOR.rgb = vec3(1.0);
	} else {
		// 石沿挡住胸甲下缘。按画布位置裁切，受击时躯干能在石沿后方移动。
		float step_y = floor(smoothstep(0.64, 1.0, SCREEN_UV.x) * 7.0);
		float height = (ledge.x - FRAGCOORD.y) / ledge.y + step_y;
		if (height < 0.0) {
			discard;
		}
		COLOR.rgb *= 0.62 + 0.38 * smoothstep(0.0, 22.0, height);
		if (flashing) {
			vec2 delta = (UV - impact_uv) / TEXTURE_PIXEL_SIZE;
			float light = 1.0 - smoothstep(10.0, 225.0, length(delta));
			COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.93, 0.74), light * 0.85);
		}
	}
}
