// CRT signal tear used by the hidden side quest: row displacement, RGB split, brief inversions.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

float rnd(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float tt = floor(TIME * 18.0);
	float row = floor(uv.y * 60.0);
	if (rnd(row + tt) > 1.0 - amount * 0.45) {
		uv.x += (rnd(row * 3.7 + tt) - 0.5) * 0.09 * amount;
	}
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(0.005 * amount, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(0.005 * amount, 0.0)).b;
	if (rnd(tt * 1.3) > 0.9) {
		c = mix(c, vec3(1.0) - c, amount * 0.5);
	}
	float band = step(0.97, fract(uv.y * 3.0 - TIME * 0.7));
	c = mix(c, vec3(0.8), band * amount * 0.25);
	COLOR = vec4(c, 1.0);
}
