// Faint lines blowing outwards from the middle of the screen, strongest at the
// edges. One pass over a screen quad, no textures.
shader_type canvas_item;

uniform float amount : hint_range(0.0, 1.0) = 0.0;

const float LINES = 72.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0) * 2.0;
	float r = length(p);
	float turn = atan(p.y, p.x) / TAU * LINES;
	float id = floor(turn);
	float h = fract(sin(id * 12.9898) * 43758.5453);
	float width = 0.04 + 0.05 * h;
	float line = 1.0 - smoothstep(0.0, width, abs(fract(turn) - 0.5));
	float dash = smoothstep(0.3, 0.6, fract(r * 1.2 - TIME * (2.5 + 2.0 * h) + h * 7.0));
	float edge = smoothstep(0.85 - 0.3 * amount, 1.35, r);
	COLOR = vec4(1.0, 1.0, 1.0, line * dash * edge * amount * 0.3 * step(0.35, h));
}
