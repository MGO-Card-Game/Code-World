shader_type canvas_item;
render_mode unshaded;

uniform float unit = 2.0;
uniform vec4 earth : source_color;
uniform vec4 stone : source_color;
uniform vec4 verge : source_color;

// Static seeds keep the stones fixed while pieces and highlights move.
float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

void fragment() {
	// Sample the bend once per art pixel, including the irregular edges.
	vec2 delta = (0.5 - fract(FRAGCOORD.xy / unit)) * unit;
	vec2 p = UV + dFdx(UV) * delta.x + dFdy(UV) * delta.y;
	float grain = hash(floor(p));
	float patch = hash(floor(p / vec2(3.0, 2.0)));
	float edge = abs(p.y) + (patch - 0.5) * 1.6 + (grain - 0.5) * 0.8;
	vec3 ink = vec3(0.067, 0.052, 0.094);
	vec3 color = earth.rgb * (0.91 + 0.15 * patch);
	// Staggered flagstones, interspersed with patches of fine gravel.
	vec2 xy = floor(p + vec2(0.0, 1.5));
	float row = floor(xy.y / 3.0);
	vec2 brick = vec2(xy.x + mod(row, 2.0) * 3.0, xy.y);
	float wear = hash(floor(brick / vec2(6.0, 3.0)));
	vec2 local = mod(brick, vec2(6.0, 3.0));
	if (wear > 0.54 && local.x < 5.0 && local.y < 2.0) {
		color = mix(earth.rgb, stone.rgb, wear - 0.28 * local.y);
	} else if (grain > 0.84) {
		color = grain > 0.94 ? stone.rgb : earth.rgb * 0.7;
	}
	if (edge > 4.1) { color = mix(ink, earth.rgb, 0.45 + 0.26 * grain); }
	if (edge > 5.2) { color = patch > 0.5 ? verge.rgb * (0.6 + grain * 0.5) : ink * 1.4; }
	if (edge > 6.1) { color = grain > 0.78 ? verge.rgb : ink; }
	COLOR = vec4(color, edge > 7.15 ? 0.0 : 1.0);
}
