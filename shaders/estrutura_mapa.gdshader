shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D tex : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec4 foco = vec4(0.0);
varying vec2 pos_chao;
varying vec4 cor;

void vertex() {
	pos_chao = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	cor = COLOR;
}

void fragment() {
	vec4 amostra = texture(tex, UV);
	if (amostra.a < 0.45) discard;
	ALBEDO = amostra.rgb * cor.rgb;
	if (foco.w > 0.5) {
		vec2 d = pos_chao - foco.xy;
		bool dentro = length(d) < foco.z;
		bool frente = d.y > 0.0 && d.y < foco.z * 1.6 && abs(d.x) < foco.z * 0.9;
		if (dentro || frente) {
			ivec2 pixel = ivec2(FRAGCOORD.xy);
			if ((pixel.x + pixel.y) % 3 != 0) discard;
			ALBEDO *= 0.85;
		}
	}
}
