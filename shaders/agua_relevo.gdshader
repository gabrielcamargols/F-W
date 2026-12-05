shader_type spatial;
// Água do relevo 2,5D (mar, lagos, rios, lava, cachoeiras): textura da grade do bioma rolando,
// espuma nas margens (alfa da cor do vértice) e brilho suave. Sem luz de cena (estilo cartoon).
render_mode unshaded, cull_disabled, depth_draw_opaque, blend_mix;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 fluxo = vec2(0.02, 0.012);   // rolagem da textura (blocos/s)
uniform float escala = 0.25;              // repetições por bloco
uniform float opacidade = 0.86;
uniform vec4 espuma : source_color = vec4(1.0, 1.0, 1.0, 0.8);
uniform float brilho = 1.0;
uniform bool queda = false;
uniform vec4 tinta : source_color = vec4(1.0);   // multiplica a cor (mar fundo)               // cachoeira: listras verticais rápidas

varying vec3 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!queda) {
		VERTEX.y += sin(mundo.x * 1.7 + TIME * 1.3) * 0.02 + cos(mundo.z * 1.3 + TIME) * 0.02;
	}
}

void fragment() {
	vec2 uv = (queda ? UV * vec2(1.0, 3.0) : mundo.xz * escala) + fluxo * TIME;
	vec3 c = texture(tex, uv).rgb;
	vec3 c2 = texture(tex, uv * 1.7 - fluxo * TIME * 0.6 + vec2(0.37, 0.11)).rgb;
	c = mix(c, c2, 0.35) * brilho * tinta.rgb;
	float f = COLOR.a;
	if (queda) {
		float s = fract(UV.y * 6.0 - TIME * 2.4 + sin(UV.x * 18.0) * 0.15);
		c = mix(c * 1.25, vec3(1.0), smoothstep(0.75, 1.0, s) * 0.6 + 0.15);
		f = smoothstep(0.82, 1.0, UV.y) * 0.9;
	} else {
		float ond = sin(mundo.x * 3.0 + TIME * 2.0) * sin(mundo.z * 2.6 - TIME * 1.6);
		f *= 0.65 + 0.35 * ond;
	}
	ALBEDO = mix(c, espuma.rgb, clamp(f, 0.0, 1.0) * espuma.a);
	ALPHA = queda ? 0.93 : opacidade;
}
