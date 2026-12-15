shader_type canvas_item;
render_mode unshaded;

uniform vec2 canvas_size = vec2(960.0, 540.0);
uniform float unit = 2.0;
uniform vec2 gate_center = vec2(-100.0);

void fragment() {
	vec2 native = round(1.0 / TEXTURE_PIXEL_SIZE);
	vec2 extent = canvas_size / unit;
	vec2 pixel = floor(UV * extent);
	// Preserve the trees, cliffs and cascades at native density. Only extend the clearing.
	vec2 border = floor(native * vec2(0.21, 0.22));
	vec2 middle = border + floor((pixel - border) * (native - 2.0 * border) / (extent - 2.0 * border));
	vec2 source = clamp(middle, pixel - (extent - native), pixel);
	vec3 terrain = texture(TEXTURE, (source + 0.5) * TEXTURE_PIXEL_SIZE).rgb;
	vec2 pos = pixel * unit;
	float x = abs(pos.x - 0.5 * canvas_size.x);
	float top = 1.0 - smoothstep(42.0, 90.0, pos.y);
	float bottom = 1.0 - smoothstep(30.0, 132.0, canvas_size.y - pos.y);
	float corners = 1.0 - smoothstep(148.0, 285.0, 0.5 * canvas_size.x - x);
	float edge = max(top, bottom) * (0.55 + 0.22 * corners);
	float gate = 0.48 * (1.0 - smoothstep(0.34, 1.0, length((pos - gate_center) / vec2(78.0, 56.0))));
	vec2 offset = (pos - vec2(0.5, 0.46) * canvas_size) / vec2(302.0, 132.0);
	float center = 0.36 * (1.0 - smoothstep(0.42, 1.13, length(offset)));
	COLOR = vec4(mix(terrain, vec3(0.040, 0.032, 0.085), max(gate, max(edge, center))), 1.0);
}
