global uniform float crayon_amount;
uniform float strength = 1.0;
uniform float grain_scale = 1.0;
uniform bool world_space = false;
uniform float pigment_wear = 0.0;
varying vec2 paper_position;

float paper_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float paper_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(paper_hash(cell), paper_hash(cell + vec2(1, 0)), f.x),
		mix(paper_hash(cell + vec2(0, 1)), paper_hash(cell + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	paper_position = (world_space ? (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy : VERTEX) * grain_scale;
}
void fragment() {
	// COLOR already includes texture, vertex tint and modulate. Preserve alpha and lighting.
	vec4 base = COLOR;
	vec2 p = paper_position;
	float amount = crayon_amount * strength;
	float grain = paper_noise(p * 1.7);
	float broad = paper_noise(p * 0.075);
	vec2 stroke_uv = vec2(p.x + p.y * 0.42, p.y - p.x * 0.21);
	float strokes = paper_noise(stroke_uv * vec2(0.10, 1.25));
	float gaps = smoothstep(0.55, 0.86, grain * 0.65 + strokes * 0.35);
	float lightness = dot(base.rgb, vec3(0.299, 0.587, 0.114));
	vec3 paper = vec3(0.96, 0.90, 0.78);
	vec3 pigment = base.rgb * (1.0 + amount * ((broad - 0.5) * 0.16 + (strokes - 0.5) * 0.12));
	// Keep dark outlines dense; exposed paper lives inside colored pigment.
	pigment = mix(pigment, paper, gaps * amount * 0.46 * smoothstep(0.04, 0.32, lightness));
	pigment *= 1.0 - amount * (1.0 - grain) * 0.10;
	// Sparse pigment gaps soften writing without changing glyph geometry or advance.
	float coverage = 1.0 - clamp(amount * pigment_wear, 0.0, 0.65) * smoothstep(0.48, 0.78, grain);
	COLOR = vec4(clamp(pigment, 0.0, 1.0), base.a * coverage);
}
