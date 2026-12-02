shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 smoke_dark : source_color = vec4(0.48, 0.45, 0.43, 1.0);
uniform vec4 smoke_light : source_color = vec4(0.77, 0.73, 0.68, 1.0);
instance uniform float fade = 1.0;

varying vec3 centre;
varying float radius;

void vertex() {
	centre = MODELVIEW_MATRIX[3].xyz;
	radius = length(MODELVIEW_MATRIX[0].xyz);
}

void fragment() {
	// Draw the back of the box so the cloud still fills the view from inside.
	vec3 ray = normalize(VERTEX);
	float middle = dot(centre, ray);
	float chord = radius * radius - dot(centre, centre) + middle * middle;
	if (chord <= 0.0) {
		discard;
	}
	float half_length = sqrt(chord);
	float start = max(0.0, middle - half_length);
	float finish = middle + half_length;

	// Stop the smoke at the first opaque surface along the ray.
	float depth = texture(scene_depth, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 surface = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	finish = min(finish, dot(surface.xyz / surface.w, ray));
	if (finish <= start) {
		discard;
	}

	vec3 sample_point = ray * ((start + finish) * 0.5) - centre;
	vec3 world = (INV_VIEW_MATRIX * vec4(sample_point, 0.0)).xyz;
	vec3 phase = world * 0.42 + vec3(TIME * -0.28, TIME * 0.19, 0.0);
	float swirl = 0.5 + 0.18 * sin(dot(phase, vec3(1.4, 0.6, -0.7)))
		+ 0.13 * sin(dot(phase, vec3(-0.7, 1.2, 1.6)) + sin(phase.x))
		+ 0.10 * sin(dot(phase, vec3(1.7, -2.0, 0.9)));
	float density = mix(0.38, 0.69, swirl) * smoothstep(0.0, radius * 0.52, half_length);
	ALBEDO = mix(smoke_dark.rgb, smoke_light.rgb, swirl);
	ALPHA = (1.0 - exp(-(finish - start) * density)) * fade;
}
