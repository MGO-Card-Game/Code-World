shader_type canvas_item;
render_mode unshaded;

// 放大后地标可能经过固定文字下方。只压暗文字所在的屏幕区域，不改变棋盘贴图。
uniform vec2 canvas_size = vec2(960.0, 540.0);
uniform bool center_text = false;
uniform bool show_corners = true;

void fragment() {
	vec2 p = floor(UV * canvas_size / 2.0) * 2.0;
	vec2 edge = min(p, canvas_size - p);
	float center_x = abs(p.x - canvas_size.x * 0.5);
	float header = (1.0 - smoothstep(46.0, 105.0, p.y)) * (1.0 - smoothstep(244.0, 315.0, center_x));
	float corner = (1.0 - smoothstep(162.0, 250.0, edge.x)) * (1.0 - smoothstep(54.0, 116.0, edge.y));
	vec2 relative = (p - canvas_size * vec2(0.5, 0.46)) / vec2(224.0, 90.0);
	float message = 1.0 - smoothstep(0.52, 1.0, length(relative));
	float shade = max(header * 0.82, show_corners ? corner * 0.84 : 0.0);
	COLOR.a *= max(shade, center_text ? message * 0.87 : 0.0);
}
