// Optional CRT scanline overlay (every other line of the 640x480 output darkened).
shader_type canvas_item;

uniform float strength : hint_range(0.0, 1.0) = 0.16;

void fragment() {
	float line = mod(floor(FRAGCOORD.y), 2.0);
	COLOR = vec4(0.0, 0.0, 0.0, line * strength);
}
