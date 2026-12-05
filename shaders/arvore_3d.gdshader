shader_type spatial;
// Árvores 3D (GLB do Drive): textura do modelo, recorte da folhagem, balanço leve das folhas e
// transparência em xadrez quando a copa fica entre a câmera e o explorador (dá para ver quem está atrás).
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 cor : source_color = vec4(1.0);
uniform bool usa_tex = true;
uniform bool folha = false;
uniform float corte = 0.45;
uniform vec3 jogador = vec3(-9999.0);
uniform float raio_fade = 2.4;

varying vec3 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (folha) {
		float b = sin(TIME * 1.3 + mundo.x * 0.7 + mundo.z * 0.5) * 0.035 * max(VERTEX.y, 0.0);
		VERTEX.x += b;
		VERTEX.z += b * 0.6;
		mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	vec4 t = usa_tex ? texture(tex, UV) : vec4(1.0);
	t *= cor;
	if (folha && t.a < corte) {
		discard;
	}
	// copa/tronco na frente do explorador (lado da câmera) e acima dele: some em xadrez
	vec2 d = (mundo.xz - jogador.xz) * vec2(1.0, 0.7);
	float perto = 1.0 - smoothstep(raio_fade * 0.55, raio_fade, length(d));
	float frente = smoothstep(jogador.z - 0.8, jogador.z + 0.4, mundo.z);
	float acima = smoothstep(jogador.y + 0.4, jogador.y + 1.2, mundo.y);
	if (perto * frente * acima * 0.8 > bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = t.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}
