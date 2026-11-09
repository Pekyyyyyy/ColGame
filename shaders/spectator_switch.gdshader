shader_type canvas_item;
render_mode unshaded;

uniform sampler2D camera_feed : hint_screen_texture, repeat_disable, filter_nearest;
uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	float frame = floor(progress * 7.0);
	float pickup = 1.0 - smoothstep(0.15, 0.93, progress);
	float row = floor(uv.y * 15.0);
	float noise = fract(sin(row * 37.719 + frame * 11.73) * 1754.31);
	float tear = step(0.60, noise) * (noise - 0.75) * 0.16 * pickup;
	vec3 feed = texture(camera_feed, uv + vec2(tear, 0.0)).rgb;
	float hold = 1.0 - smoothstep(0.08, 0.33, progress);
	float scanline = step(0.67, fract(FRAGCOORD.y / 4.0)) * pickup;
	vec3 dark = mix(feed, vec3(0.11, 0.049, 0.032), hold * 0.70);
	vec3 signal = dark * (1.0 - scanline * 0.37);
	signal += vec3(0.14, 0.055, 0.018) * scanline * step(0.60, noise);
	COLOR = vec4(signal, 1.0);
}
