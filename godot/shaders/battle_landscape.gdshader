shader_type canvas_item;
render_mode unshaded;

uniform vec2 canvas_size = vec2(960.0, 540.0);
uniform float art_pixel = 2.0;
// Portrait frames place the same landscape under a centered, native-size sprite.
uniform float platform_y = -1.0;
// Frost Fang rests at row 102. The dragon grips the altar at row 163.
uniform float cliff_y = -1.0;
uniform sampler2D silhouette : filter_nearest, repeat_disable;
uniform float shadow_depth = 0.0;
uniform float shadow_shift = 0.0;
uniform float ledge_y = -1.0;

// Reflect whole texels at a boundary, including the two outermost texels.
float mirror_index(float index, float width) {
	float wrapped = mod(index, 2.0 * width);
	return min(wrapped, 2.0 * width - 1.0 - wrapped);
}

void fragment() {
	vec2 native_size = round(1.0 / TEXTURE_PIXEL_SIZE);
	vec2 art_size = canvas_size / art_pixel;
	// Keep the platform at 60% and the same texel size as the fighters on wide canvases.
	vec2 origin = floor((art_size - native_size) * vec2(0.5, 0.6));
	if (platform_y >= 0.0) {
		origin.y = floor(platform_y / art_pixel - native_size.y * 0.6);
	}
	if (cliff_y >= 0.0) {
		origin.y = round(cliff_y / art_pixel) - 102.0;
	}
	vec2 p = floor(UV * art_size) - origin;
	if (cliff_y >= 0.0 && art_size.x > native_size.x + 2.0) {
		// 超宽画布沿水平方向展开地面，避免把冰崖边缘镜像到战场内。
		p.x = floor((floor(UV.x * art_size.x) + 0.5) * native_size.x / art_size.x);
	}
	if (cliff_y >= 0.0 && p.y > 102.0) {
		// A tall window needs more floor below the lip. Never mirror the sky under the hero.
		float rows = max(1.0, art_size.y - round(cliff_y / art_pixel));
		p.y = 102.0 + floor((p.y - 102.0) * min(1.0, (native_size.y - 102.0) / rows));
	}
	if (ledge_y >= 0.0) {
		// 石沿在屏幕上的位置与前爪共用。山景随窗口展开，地面铺至手牌后方。
		// 对齐石台的外缘，让最后一块岩石延伸到巨龙胸口前方。
		p.x = floor((floor(UV.x * art_size.x) + 0.5) * 430.0 / art_size.x);
		float y = floor(UV.y * art_size.y) * art_pixel;
		// 岩壁保留原高，较高窗口在岩壁下展开石面，不能重复底部的最后一行。
		float floor_y = ledge_y + 18.0 * art_pixel;
		float row = y < ledge_y ? 163.0 * y / ledge_y : 163.0 + (y - ledge_y) / art_pixel;
		if (y > floor_y) {
			float pitch = max(art_pixel, (canvas_size.y - floor_y) / (native_size.y - 181.0));
			row = 181.0 + (y - floor_y) / pitch;
		}
		p.y = min(floor(row), native_size.y - 1.0);
	}
	if (p.x < 0.0) {
		p.x = mirror_index(-p.x - 1.0, 128.0);
	} else if (p.x >= native_size.x) {
		p.x = native_size.x - 1.0 - mirror_index(p.x - native_size.x, 128.0);
	}
	float foreground = clamp((p.y - native_size.y + 1.0) / 12.0, 0.0, 1.0);
	if (p.y < 0.0) {
		p.y = mirror_index(-p.y - 1.0, 8.0);
	} else if (p.y >= native_size.y) {
		p.y = native_size.y - 1.0 - mirror_index(p.y - native_size.y, 16.0);
	}
	COLOR = texture(TEXTURE, (p + 0.5) * TEXTURE_PIXEL_SIZE);
	if (cliff_y >= 0.0) {
		// 从冰崖向近处展开巨兽的短投影。
		vec2 ground = floor(UV * art_size) * art_pixel - vec2(canvas_size.x * 0.5, cliff_y);
		float depth = ground.y / max(1.0, shadow_depth + shadow_shift);
		if (depth >= 0.0 && depth < 1.0) {
			float width = float(textureSize(silhouette, 0).x) * art_pixel;
			float spread = 1.06;
			vec2 uv = vec2(0.5 + ground.x / (width * spread), mix(0.74, 1.0, depth));
			float mask = texture(silhouette, uv).a;
			float strength = 0.46 * (1.0 - depth);
			float contact = smoothstep(0.0, 0.02, depth);
			COLOR.rgb = mix(COLOR.rgb, vec3(0.032, 0.018, 0.082), mask * strength * contact);
		}
	}
	// Continue below the silhouetted front bank into shadow on large viewports.
	COLOR.rgb = mix(COLOR.rgb, vec3(0.055, 0.047, 0.094), foreground);
}
