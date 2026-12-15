shader_type canvas_item;
render_mode unshaded;

uniform vec2 canvas_size = vec2(960.0, 540.0);
uniform float art_pixel = 2.0;
// Portrait frames place the same landscape under a centered, native-size sprite.
uniform float platform_y = -1.0;
// The giant encounters share a ledge at row 102 of their native 480x270 plates.
uniform float cliff_y = -1.0;
uniform sampler2D silhouette : filter_nearest, repeat_disable;
uniform float shadow_depth = 0.0;
uniform float shadow_shift = 0.0;
uniform bool overhead = false;
uniform sampler2D dragon_body : filter_nearest, repeat_disable;

// Reflect whole texels at a boundary, including the two outermost texels.
float mirror_index(float index, float width) {
	float wrapped = mod(index, 2.0 * width);
	return min(wrapped, 2.0 * width - 1.0 - wrapped);
}

// 只覆盖祭坛石沿后面的天空。石沿用背景原图坐标，肩颈跟随龙头的像素比例。
vec3 dragon_back(vec3 sky, vec2 p, vec2 local) {
	float x = p.x - 240.0;
	float rim = 100.0 + floor(x * x * (0.00024 + 2.35e-9 * x * x));
	if (p.y >= rim) {
		return sky;
	}
	// 颈部随头部俯冲少量前移，胸部下缘始终藏在石台后面。
	float bottom = 23.0 + round(shadow_shift * 0.22 / art_pixel);
	vec2 uv = vec2(local.x / 534.0 + 0.5, 1.0 + (local.y - bottom) / 177.0);
	vec4 scales = texture(dragon_body, uv);
	float light = 1.11 * (1.0 - 0.16 * smoothstep(-16.0, 5.0, local.y));
	light *= mix(0.74, 1.0, smoothstep(14.0, 113.0, abs(local.x)));
	vec3 armor = scales.rgb * vec3(0.99, 0.95, 1.075) * light + vec3(0.018, 0.006, 0.044);
	float haze = 0.39 * smoothstep(129.0, 223.0, abs(local.x));
	armor = mix(armor, vec3(0.139, 0.082, 0.229), haze);
	return mix(sky, armor, scales.a);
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
		// 超宽画布沿水平方向展开地面，避免把冰崖和祭坛边缘镜像到战场内。
		p.x = floor((floor(UV.x * art_size.x) + 0.5) * native_size.x / art_size.x);
	}
	if (cliff_y >= 0.0 && p.y > 102.0) {
		// A tall window needs more floor below the lip. Never mirror the sky under the hero.
		float rows = max(1.0, art_size.y - round(cliff_y / art_pixel));
		p.y = 102.0 + floor((p.y - 102.0) * min(1.0, (native_size.y - 102.0) / rows));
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
		if (overhead) {
			vec2 origin_px = vec2(floor(art_size.x * 0.5), round(cliff_y / art_pixel));
			COLOR.rgb = dragon_back(COLOR.rgb, p, floor(UV * art_size) - origin_px);
		}
		// 从崖沿向近处展开投影。巨兽的阴影贴住爪尖，龙头投影一直盖过旅者。
		vec2 ground = floor(UV * art_size) * art_pixel - vec2(canvas_size.x * 0.5, cliff_y);
		float depth = ground.y / max(1.0, shadow_depth + shadow_shift);
		if (depth >= 0.0 && depth < 1.0) {
			float width = float(textureSize(silhouette, 0).x) * art_pixel;
			float spread = overhead ? mix(1.05, 1.46, depth) : 1.06;
			vec2 uv = vec2(0.5 + ground.x / (width * spread), mix(overhead ? 0.20 : 0.74, 1.0, depth));
			float mask = texture(silhouette, uv).a;
			float strength = overhead ? 0.52 : 0.46 * (1.0 - depth);
			float contact = smoothstep(0.0, overhead ? 0.11 : 0.02, depth);
			COLOR.rgb = mix(COLOR.rgb, vec3(0.032, 0.018, 0.082), mask * strength * contact);
		}
	}
	// Continue below the silhouetted front bank into shadow on large viewports.
	COLOR.rgb = mix(COLOR.rgb, vec3(0.055, 0.047, 0.094), foreground);
}
