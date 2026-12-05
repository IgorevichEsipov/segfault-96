// SEGFAULT '96 - the one material every 3D surface uses.
// * vertex snapping to the 320x240 pixel grid ("wobble")
// * affine (non perspective-correct) texture mapping
// * per-vertex (Gouraud) lighting: ambient + hemisphere + one key light, times vertex colour
// * per-vertex linear fog (as on the original hardware)
// * nearest-neighbour textures, alpha scissor, no normal maps
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, skip_vertex_transform;

global uniform vec4 ps1_fog_color;
global uniform float ps1_fog_near;
global uniform float ps1_fog_far;
global uniform vec2 ps1_snap_res;
global uniform vec3 ps1_light_dir;
global uniform vec4 ps1_light_color;
global uniform vec4 ps1_ambient;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float emission : hint_range(0.0, 1.0) = 0.0;   // 1 = self-lit (CRT screens, lamps)
uniform bool affine = true;
uniform float flash : hint_range(0.0, 1.0) = 0.0;      // pickup highlight / hit flash
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 0.6, 1.0);
uniform float fog_amount : hint_range(0.0, 1.0) = 1.0;

varying vec3 aff_uv;
varying vec4 vcol;
varying float fogf;

void vertex() {
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * view;
	// snap to the low-res pixel grid -> the classic jittery "wobble"
	vec2 grid = ps1_snap_res * 0.5;
	clip.xy = round(clip.xy / clip.w * grid) / grid * clip.w;
	POSITION = clip;
	VERTEX = view.xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);

	float ndl = max(dot(wn, -normalize(ps1_light_dir)), 0.0);
	float hemi = wn.y * 0.5 + 0.5;
	vec3 light = ps1_ambient.rgb * (0.78 + 0.32 * hemi) + ps1_light_color.rgb * ndl;
	light = mix(light, vec3(1.0), emission);
	vcol = vec4(COLOR.rgb * light, COLOR.a);

	float d = length(view.xyz);
	fogf = clamp((d - ps1_fog_near) / max(ps1_fog_far - ps1_fog_near, 0.001), 0.0, 1.0) * fog_amount;
	aff_uv = vec3(UV * clip.w, clip.w);
}

void fragment() {
	vec2 uv = affine ? aff_uv.xy / aff_uv.z : UV;
	vec4 tex = use_texture ? texture(albedo_tex, uv) : vec4(1.0);
	vec4 c = tex * vcol * tint;
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	// Early scissor (cheaper than a late discard on weak GL Compatibility GPUs).
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = mix(c.rgb, ps1_fog_color.rgb, fogf);
}
