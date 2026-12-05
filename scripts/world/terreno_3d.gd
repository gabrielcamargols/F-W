class_name Terreno3DMundo
extends Node3D
## Camada visual do relevo 2,5D (usa o addon Terrain3D):
##  - terreno esculpido e pintado (res://terreno3d/dados + assets.res; edite no editor do Godot);
##  - "sobreposição" do chão: marcas de batalha, mira e névoa dos biomas bloqueados são desenhadas
##    num SubViewport e misturadas na cor do terreno (o shader do Terrain3D ganha 2 uniforms);
##  - mar com espuma na costa, lagos, rios, lava, cachoeiras com respingos e pontes.

const T := 64.0
const DIR := "res://terreno3d/"

var w
var rel: Relevo
var terrain: Node3D
var _mats := {}


func setup(p_w, cam: Camera3D) -> void:
	w = p_w
	rel = w.g.relevo
	name = "Terreno3D"
	terrain = ClassDB.instantiate("Terrain3D")
	terrain.name = "Terrain3D"
	terrain.vertex_spacing = 0.5
	terrain.assets = load(DIR + "assets.res")
	terrain.data_directory = DIR + "dados"
	terrain.collision_mode = 0  # a colisão do jogo é 2D (blocos)
	add_child(terrain)
	terrain.set_camera(cam)
	var m = terrain.material
	m.world_background = 0
	# transição macia entre as texturas (a mistura segue a "altura" de cada textura, sem corte seco)
	m.set_shader_param("blend_sharpness", float(GameData.cfg("relevo_mistura_nitidez", 0.25)))
	m.auto_shader_enabled = false
	_sobreposicao_no_shader()
	_mar()
	_aguas()
	_cachoeiras()
	_pontes()


## Altura do terreno num ponto 2D do mundo (px).
func altura(p: Vector2) -> float:
	var h: float = terrain.data.get_height(Vector3(p.x / T, 0.0, p.y / T))
	if is_nan(h) or h > 1000.0:
		h = rel.altura(p.x / T, p.y / T)
	if not rel.tabuleiro.is_empty():
		var t := Vector2i(floori(p.x / T + 0.5), floori(p.y / T + 0.5))
		for q in [t, t - Vector2i(1, 0), t - Vector2i(0, 1), t - Vector2i(1, 1)]:
			if rel.tabuleiro.has(q) and absf(p.x / T - (q.x + 0.5)) < 0.65 and absf(p.y / T - (q.y + 0.5)) < 0.65:
				h = maxf(h, rel.tabuleiro[q])
	return h


# ---------------- sobreposição (marcas no chão) ----------------
func _sobreposicao_no_shader() -> void:
	var m = terrain.material
	var codigo := RenderingServer.shader_get_code(m.get_shader_rid())
	if codigo == "":
		return
	var i := codigo.find("void fragment()")
	var fim := codigo.rfind("}")
	if i < 0 or fim < i:
		return
	codigo = codigo.substr(0, i) + "uniform sampler2D fw_sobre : source_color, filter_linear, repeat_disable;\nuniform vec4 fw_ret = vec4(0.0);\n" \
		+ codigo.substr(i, fim - i) \
		+ "\tvec3 fw_m = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;\n\tvec2 fw_uv = (fw_m.xz - fw_ret.xy) / fw_ret.z;\n" \
		+ "\tif (fw_ret.w > 0.5 && fw_uv.x > 0.0 && fw_uv.y > 0.0 && fw_uv.x < 1.0 && fw_uv.y < 1.0) {\n" \
		+ "\t\tvec4 fw_c = texture(fw_sobre, fw_uv);\n\t\tALBEDO = mix(ALBEDO, fw_c.rgb, fw_c.a);\n\t}\n}\n"
	var sh := Shader.new()
	sh.code = codigo
	m.shader_override = sh
	m.shader_override_enabled = true


func definir_sobreposicao(tex: Texture2D, origem: Vector2, tam: float) -> void:
	terrain.material.set_shader_param("fw_sobre", tex)
	terrain.material.set_shader_param("fw_ret", Vector4(origem.x / T, origem.y / T, tam / T, 1.0))


# ---------------- água ----------------
static var _paleta := {}


## Cor da paleta dos biomas (data/paleta_biomas.json → agua).
func _cor_paleta(chave: String, padrao: Color, alfa := 1.0) -> Color:
	if _paleta.is_empty() and FileAccess.file_exists("res://data/paleta_biomas.json"):
		_paleta = JSON.parse_string(FileAccess.get_file_as_string("res://data/paleta_biomas.json"))
	var h: String = _paleta.get("agua", {}).get(chave, "")
	var c := Color(h) if h != "" else padrao
	c.a = alfa
	return c


func _mat_agua(tipo: int) -> ShaderMaterial:
	if _mats.has(tipo):
		return _mats[tipo]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/agua_relevo.gdshader")
	match tipo:
		2:  # lava
			m.set_shader_parameter("tex", load(DIR + "texturas/caldeira_5.png"))
			m.set_shader_parameter("fluxo", Vector2(0.03, 0.01))
			m.set_shader_parameter("opacidade", 1.0)
			m.set_shader_parameter("espuma", _cor_paleta("borda_lava", Color(1.0, 0.71, 0.31), 0.85))
			m.set_shader_parameter("brilho", 1.15)
		3:  # rio
			m.set_shader_parameter("tex", load(DIR + "texturas/lagoa_5.png"))
			m.set_shader_parameter("fluxo", Vector2(0.18, 0.12))
		4:  # cachoeira
			m.set_shader_parameter("tex", load(DIR + "texturas/lagoa_5.png"))
			m.set_shader_parameter("queda", true)
			m.set_shader_parameter("fluxo", Vector2(0.0, -1.6))
		5:  # mar
			m.set_shader_parameter("tex", load(DIR + "texturas/lagoa_5.png"))
			m.set_shader_parameter("escala", 0.12)
			m.set_shader_parameter("fluxo", Vector2(0.015, 0.01))
			m.set_shader_parameter("opacidade", 0.92)
			m.set_shader_parameter("brilho", 1.0)
			# mar fundo: a textura é a água rasa; a tinta leva à cor funda da paleta
			var rasa := _cor_paleta("rasa", Color("40E1D6"))
			var funda := _cor_paleta("funda", Color("169DBF"))
			m.set_shader_parameter("tinta", Color(funda.r / maxf(rasa.r, 0.01), funda.g / maxf(rasa.g, 0.01), funda.b / maxf(rasa.b, 0.01)))
		_:
			m.set_shader_parameter("tex", load(DIR + "texturas/lagoa_5.png"))
	_mats[tipo] = m
	return m


func _mar() -> void:
	# plano grande no nível 0; a espuma vem de uma máscara "perto da costa" (1 pixel por bloco)
	var N: int = w.g.W
	var img := Image.create(N, N, false, Image.FORMAT_L8)
	for y in N:
		for x in N:
			if w.g.bi(x, y) != WorldGen.MAR:
				continue
			var perto := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				if w.g.bi(x + d.x, y + d.y) != WorldGen.MAR:
					perto = true
					break
			if perto:
				img.set_pixel(x, y, Color.WHITE)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# malha em grade (a espuma por vértice segue a costa); fora do mapa, um anel grande sem espuma
	var passo := 2
	for y in range(-passo, N + passo, passo):
		for x in range(-passo, N + passo, passo):
			var cs := []
			for c in [Vector2i(x, y), Vector2i(x + passo, y), Vector2i(x + passo, y + passo), Vector2i(x, y + passo)]:
				var a := 0.0
				if c.x >= 0 and c.y >= 0 and c.x < N and c.y < N:
					a = img.get_pixel(c.x, c.y).r
					for d in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
						var q: Vector2i = c + d
						if q.x >= 0 and q.y >= 0:
							a = maxf(a, img.get_pixel(q.x, q.y).r)
				cs.append([Vector3(c.x, 0.0, c.y), a])
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(1, 1, 1, cs[k][1]))
				st.add_vertex(cs[k][0])
	var mi := MeshInstance3D.new()
	mi.name = "Mar"
	mi.mesh = st.commit()
	mi.material_override = _mat_agua(5)
	add_child(mi)
	var longe := MeshInstance3D.new()  # oceano até o horizonte
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	longe.mesh = pm
	longe.position = Vector3(N / 2.0, -0.02, N / 2.0)
	longe.material_override = _mat_agua(5)
	add_child(longe)


func _aguas() -> void:
	# A malha de cada água avança 1 bloco por baixo da margem: o relevo recorta a borda
	# e a linha d'água fica curva, seguindo o terreno (em vez de quadradinhos).
	var ag := {}
	for t in rel.agua:
		ag[t] = [rel.agua[t][0], rel.agua[t][1], false]
	for t in rel.agua:
		var lv: float = rel.agua[t][0]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var q: Vector2i = t + d
			if rel.agua.has(q):
				continue
			if rel.altura_bloco(q.x, q.y) < lv - 0.05:
				continue  # margem mais baixa que a água (estrada, rio descendo): não alaga
			if ag.has(q):
				ag[q][0] = minf(ag[q][0], lv)
			else:
				ag[q] = [lv, rel.agua[t][1], true]
	var sts := {}
	for t in ag:
		var tp: int = ag[t][1]
		if not sts.has(tp):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			sts[tp] = s
		var st: SurfaceTool = sts[tp]
		var vs := []
		for c in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			# altura do canto = média dos níveis que tocam o canto (rio desce suave);
			# espuma (alfa) nos cantos que encostam na margem
			var soma := 0.0
			var n := 0
			var espuma := false
			for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
				var q: Vector2i = t + c + d
				if ag.has(q):
					soma += float(ag[q][0])
					n += 1
					if ag[q][2]:
						espuma = true
				else:
					espuma = true
			var y: float = soma / n if n > 0 else float(ag[t][0])
			vs.append([Vector3(t.x + c.x, y, t.y + c.y), 1.0 if espuma else 0.0])
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1, 1, 1, vs[k][1]))
			st.add_vertex(vs[k][0])
	for tp in sts:
		var mi := MeshInstance3D.new()
		mi.name = "Agua_%d" % tp
		mi.mesh = (sts[tp] as SurfaceTool).commit()
		mi.material_override = _mat_agua(tp)
		add_child(mi)


func _cachoeiras() -> void:
	for c in rel.cachoeiras:
		var de := Vector2(c["de"][0], c["de"][1]) + Vector2(1.0, 1.0)
		var para := Vector2(c["para"][0], c["para"][1]) + Vector2(1.0, 1.0)
		var dirv := (para - de).normalized()
		var lado := Vector2(-dirv.y, dirv.x) * 1.15
		var topo := float(c["topo"])
		var base := float(c["base"])
		var a := Vector3(de.x, topo, de.y) + Vector3(dirv.x, 0, dirv.y) * 0.45
		var b := Vector3(para.x, base, para.y) - Vector3(dirv.x, 0, dirv.y) * 0.2
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var L := Vector3(lado.x, 0, lado.y)
		var pts := [a - L, a + L, b + L, b - L]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[k])
			st.set_color(Color.WHITE)
			st.add_vertex(pts[k])
		var mi := MeshInstance3D.new()
		mi.name = "Cachoeira"
		mi.mesh = st.commit()
		mi.material_override = _mat_agua(4)
		add_child(mi)
		_respingos(b + Vector3(0, 0.05, 0), (topo - base))


func _respingos(p: Vector3, altura_queda: float) -> void:
	var pt := CPUParticles3D.new()
	pt.position = p
	pt.amount = 40
	pt.lifetime = 1.1
	pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pt.emission_box_extents = Vector3(1.0, 0.05, 0.4)
	pt.direction = Vector3(0, 1, 0)
	pt.spread = 55.0
	pt.initial_velocity_min = 0.8
	pt.initial_velocity_max = 1.6 + altura_queda * 0.15
	pt.gravity = Vector3(0, -3.0, 0)
	pt.scale_amount_min = 0.25
	pt.scale_amount_max = 0.55
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = load("res://assets/mundo/particula_neve.png")
	m.vertex_color_use_as_albedo = true
	q.material = m
	pt.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	pt.color_ramp = g
	add_child(pt)


func _pontes() -> void:
	# tábuas de madeira atravessando a água + corrimão dos dois lados
	if rel.pontes.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var claro := Color("a8743f")
	var escuro := Color("7a4f2a")
	var corr := Color("5e3a1d")
	for pp in rel.pontes:
		var x := int(pp[0])
		var z := int(pp[1])
		var y: float = float(pp[3]) if pp.size() > 3 else rel.altura(x + 0.5, z + 0.5) + 0.05
		y += 0.04
		# a água corre ao longo de x? então a ponte atravessa em z (e vice-versa)
		var agua_x := rel.agua.has(Vector2i(x - 1, z)) or rel.agua.has(Vector2i(x + 1, z))
		var agua_z := rel.agua.has(Vector2i(x, z - 1)) or rel.agua.has(Vector2i(x, z + 1))
		var ao_longo_z := agua_x and not agua_z or (agua_x == agua_z)
		var c := Vector3(x + 0.5, y, z + 0.5)
		var u := Vector3(0, 0, 1) if ao_longo_z else Vector3(1, 0, 0)  # sentido de andar
		var v := Vector3(1, 0, 0) if ao_longo_z else Vector3(0, 0, 1)  # largura
		var n := 6
		for i in n:
			var a0 := -0.62 + 1.24 * i / n + 0.015
			var a1 := -0.62 + 1.24 * (i + 1) / n - 0.015
			_quad(st, c + u * a0 - v * 0.55, c + u * a1 - v * 0.55, c + u * a1 + v * 0.55, c + u * a0 + v * 0.55, claro if i % 2 == 0 else escuro)
		for lado in [-1.0, 1.0]:
			var b: Vector3 = c + v * 0.55 * lado
			_caixa(st, b - u * 0.62, b + u * 0.62, 0.05, 0.32, corr)
			for k in [-0.55, 0.0, 0.55]:
				_caixa(st, b + u * (k - 0.03), b + u * (k + 0.03), 0.05, 0.32, corr)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "Pontes"
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, cor: Color) -> void:
	for p in [a, b, c, a, c, d]:
		st.set_color(cor)
		st.add_vertex(p)


## Viga fina de a até b (no chão), com espessura e altura dadas.
func _caixa(st: SurfaceTool, a: Vector3, b: Vector3, esp: float, alt: float, cor: Color) -> void:
	var dirv := (b - a)
	var lado := Vector3(-dirv.z, 0, dirv.x).normalized() * esp * 0.5
	var up := Vector3(0, alt, 0)
	var topo_cor := cor.lightened(0.15)
	_quad(st, a - lado + up, b - lado + up, b + lado + up, a + lado + up, topo_cor)
	_quad(st, a - lado, b - lado, b - lado + up, a - lado + up, cor)
	_quad(st, a + lado, b + lado, b + lado + up, a + lado + up, cor.darkened(0.15))
	_quad(st, a - lado, a + lado, a + lado + up, a - lado + up, cor)
	_quad(st, b - lado, b + lado, b + lado + up, b - lado + up, cor)
