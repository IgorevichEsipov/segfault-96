// Post pass for the 320x240 world buffer: 15-bit colour (5 bits per channel) with an
// ordered 4x4 Bayer dither, like the PS1's GPU dithering. Also handles fades.
shader_type canvas_item;

uniform bool dither_on = true;
uniform vec2 src_res = vec2(320.0, 240.0);
uniform float color_depth = 31.0;
uniform float fade : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fade_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float glitch : hint_range(0.0, 1.0) = 0.0;   // hidden side quest: brief signal tear
uniform vec4 vignette : source_color = vec4(0.0);    // rgb + strength (manager patience warnings)

float rnd(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 uv = UV;
	if (glitch > 0.0) {
		float row = floor(uv.y * 48.0);
		float tt = floor(TIME * 24.0);
		if (rnd(row + tt) > 1.0 - glitch * 0.6) {
			uv.x += (rnd(row * 3.1 + tt) - 0.5) * 0.12 * glitch;
		}
	}
	vec4 c = texture(TEXTURE, uv);
	if (glitch > 0.0) {
		c.r = texture(TEXTURE, uv + vec2(0.006 * glitch, 0.0)).r;
		c.b = texture(TEXTURE, uv - vec2(0.006 * glitch, 0.0)).b;
	}
	c.rgb *= tint.rgb;
	float g = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	c.rgb = mix(c.rgb, vec3(g), desaturate);
	if (dither_on) {
		ivec2 p = ivec2(floor(UV * src_res));
		float t = BAYER[(p.x % 4) + (p.y % 4) * 4] / 16.0 - 0.5;
		c.rgb += t / color_depth;
	}
	c.rgb = floor(clamp(c.rgb, 0.0, 1.0) * color_depth + 0.5) / color_depth;
	float edge = smoothstep(0.35, 0.75, length(UV - vec2(0.5)));
	c.rgb = mix(c.rgb, vignette.rgb, edge * vignette.a);
	c.rgb = mix(c.rgb, fade_color.rgb, fade);
	COLOR = vec4(c.rgb, 1.0);
}
