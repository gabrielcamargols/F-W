shader_type spatial;
// Grama modular (Drive · Assets Cenário Grama): degradê da base às pontas, textura de detalhe opcional,
// balanço do vento e as lâminas se afastam do explorador quando ele passa (capim que farfalha).
render_mode cull_disabled;

uniform vec4 cor_base : source_color = vec4(0.19, 0.37, 0.20, 1.0);
uniform vec4 cor_ponta : source_color = vec4(0.75, 0.84, 0.31, 1.0);
uniform sampler2D textura_detalhe : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float intensidade_textura : hint_range(0.0, 1.0) = 0.0;
uniform vec3 jogador = vec3(-9999.0);
uniform float vento = 0.06;
uniform vec3 clareira = vec3(-9999.0);   // luta: o capim baixa perto dos combatentes
uniform float raio_clareira = 0.0;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y / 0.83, 0.0, 1.0);   // 0 na base, 1 na ponta (malha com ~0,83 de altura)
	float s = sin(TIME * 1.7 + w.x * 1.3 + w.z * 0.9) * vento * h * h;
	vec2 empurra = w.xz - jogador.xz;
	float d = length(empurra);
	float f = (1.0 - smoothstep(0.25, 0.95, d)) * h * h;
	vec2 dir = d > 0.001 ? empurra / d : vec2(0.0);
	vec3 desl = vec3(s + dir.x * f * 0.45, -f * 0.2, s * 0.5 + dir.y * f * 0.45);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(desl, 0.0)).xyz;
	if (raio_clareira > 0.0) {
		float dc = length(w.xz - clareira.xz);
		float baixa = mix(0.18, 1.0, smoothstep(raio_clareira * 0.75, raio_clareira * 1.1, dc));
		VERTEX.y *= baixa;
	}
}

void fragment() {
	float altura_folha = 1.0 - UV.y;
	float transicao = smoothstep(0.04, 0.98, altura_folha);
	vec3 cor = mix(cor_base.rgb, cor_ponta.rgb, transicao);
	float detalhe = texture(textura_detalhe, UV).r;
	ALBEDO = cor * mix(1.0, detalhe, intensidade_textura);
	ROUGHNESS = 0.96;
}
