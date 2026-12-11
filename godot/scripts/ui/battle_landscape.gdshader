shader_type canvas_item;
render_mode unshaded;

uniform vec2 canvas_size = vec2(960.0, 540.0);
uniform float art_pixel = 2.0;
// Portrait frames place the same landscape under a centered, native-size sprite.
uniform float platform_y = -1.0;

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
	vec2 p = floor(UV * art_size) - origin;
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
	// Continue below the silhouetted front bank into shadow on large viewports.
	COLOR.rgb = mix(COLOR.rgb, vec3(0.055, 0.047, 0.094), foreground);
}
