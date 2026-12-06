shader_type spatial;
// Sombra de contato das árvores 3D: mancha escura macia no chão (sem ela a árvore parece flutuar).
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform float forca = 0.42;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = (1.0 - smoothstep(0.35, 1.0, d)) * forca;
	ALBEDO = vec3(0.05, 0.07, 0.06);
	ALPHA = a;
}
