class_name Mundo3D
extends Node3D
## Visual 2,5D do mundo aberto. A lógica continua toda no mundo 2D (posições em pixels, colisão,
## portões, encontros); esta camada só desenha:
##  - chão: as camadas 2D de terreno (blocos, água, transições, névoa) são renderizadas num
##    SubViewport em volta do jogador e aplicadas num plano 3D deitado;
##  - paredões: blocos 3D com altura, topo e paredes com as texturas de cada bioma;
##  - cercas, cercas vivas e casas: volumes alinhados à grade do mapa;
##  - árvores, pedras, capim e outras decorações: imagens de pé viradas para a câmera (MultiMesh);
##  - personagens: Sprite3D sincronizados com os atores 2D a cada quadro.
## 1 unidade 3D = 1 bloco (64 px). x2D → X, y2D → Z.

const T := 64.0
const ALT_PLATO := 1.25
const VP := 2048
const CHAO_CAMADAS := ["FundoMar", "Blocos", "Agua", "Lava", "Platos", "Bordas", "DecalquesChao", "Nevoa"]
const TEX_CERCA_VIVA := "res://assets/cercas/cerca_viva_10.png"
const SHADER_ESTRUTURA := preload("res://shaders/estrutura_mapa.gdshader")

var w  # cena do mundo (world.gd)
var vp: SubViewport
var cam2d: Camera2D
var cam: Camera3D
var chao: MeshInstance3D
var _chunks := {}          # Vector2i -> Node3D
var _atores := {}          # Actor -> [Sprite3D, MeshInstance3D sombra]
var _mats_bloco := {}
var _mats_bb := {}
var _mats_estrutura := {}
var _quad: QuadMesh
var _plano_sombra: PlaneMesh
var _mat_sombra: ShaderMaterial
var _alvo_cam := Vector3.ZERO
var tremor := 0.0
var terreno: Terreno3DMundo   # relevo Terrain3D (quando existe)
var _arv_chunk := {}          # Vector2i chunk -> [árvores 3D]
var _arv_modelos := {}        # nome do GLB -> [{mesh, xform, mat}]
var _arv_mats: Array = []
var _arv_altura := {}         # nome -> altura do modelo (AABB)
var _grama_mesh: Mesh
var _mat_sombra_arv: ShaderMaterial
var _grama_mats := {}         # bioma -> ShaderMaterial


static func p3(p: Vector2, h: float = 0.0) -> Vector3:
	return Vector3(p.x / T, h, p.y / T)


func setup(p_w) -> void:
	w = p_w
	name = "Mundo3D"
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_plano_sombra = PlaneMesh.new()
	_plano_sombra.size = Vector2.ONE
	_mat_sombra = ShaderMaterial.new()
	_mat_sombra.shader = load("res://shaders/sombra_blob.gdshader")
	_chao_viewport()
	_ambiente()
	if w.g.relevo != null:
		terreno = Terreno3DMundo.new()
		add_child(terreno)
		terreno.setup(w, cam)
		chao.visible = false
		# no relevo, o SubViewport só guarda as marcas no chão (batalha, mira) e a névoa
		vp.transparent_bg = true
		for nome in ["FundoMar", "Blocos", "Agua", "Lava", "Platos", "Bordas"]:
			var n: CanvasItem = vp.get_node_or_null(nome)
			if n:
				n.visible = false
		terreno.definir_sobreposicao(vp.get_texture(), Vector2.ZERO, VP)
	# o desenho 2D do mundo (atores, objetos) fica escondido: só a lógica continua valendo
	w.mundo.visible = false
	var c2: Camera2D = w.jogador.get_node_or_null("Camera")
	if c2:
		c2.enabled = false
	_estaticos(w.mundo, "cidade")
	_indexar_arvores()
	for k in w.chunks:
		chunk_criado(k, w.chunks[k])
	w.projetar = projetar
	_alvo_cam = _foco()
	_posicionar_camera(1.0)


# ---------------- chão (SubViewport com as camadas 2D) ----------------
func _chao_viewport() -> void:
	vp = SubViewport.new()
	vp.name = "ChaoVP"
	vp.size = Vector2i(VP, VP)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	w.add_child(vp)
	for nome in CHAO_CAMADAS:
		var n: Node = w.get_node_or_null(nome)
		if n:
			w.remove_child(n)
			vp.add_child(n)
	cam2d = Camera2D.new()
	cam2d.anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	vp.add_child(cam2d)
	cam2d.make_current()
	chao = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(VP / T, VP / T)
	chao.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = vp.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	chao.material_override = m
	add_child(chao)


func _ambiente() -> void:
	cam = Camera3D.new()
	cam.fov = 42.0
	cam.near = 0.3
	cam.far = 90.0
	add_child(cam)
	cam.make_current()
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8fc6e8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color("a9cfe6")
	env.fog_density = 0.0035  # menos névoa: as cores dos biomas não lavam
	env.fog_sky_affect = 0.0
	we.environment = env
	add_child(we)
	# luz do sol: só os modelos 3D (Fauns) usam sombreamento; o resto é sem luz
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-55, -35, 0)
	sol.light_energy = 0.7
	add_child(sol)


func _foco() -> Vector3:
	var p: Vector2 = w.jogador.position
	if w.foco_camera != Vector2.INF:
		p = w.foco_camera
	# com relevo, a câmera acompanha a altura do chão (morros e montanhas)
	return p3(p, _altura_px(p) if terreno else 0.0)


func _posicionar_camera(peso: float) -> void:
	_alvo_cam = _alvo_cam.lerp(_foco(), peso)
	var alvo := _alvo_cam + Vector3(0, 0.9, 0)
	# com relevo a câmera recua um pouco para dar leitura de morros e vales
	var t := alvo + Vector3(0, 9.4, 10.2) * (float(GameData.cfg("camera_relevo_recuo", 1.3)) if terreno else 1.0)
	if terreno:
		# nunca fica dentro de um morro atrás do jogador
		var chao: float = terreno.altura(Vector2(t.x, t.z) * T) + 2.5
		if t.y < chao:
			t.y = chao
	if tremor > 0.0:
		t += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * tremor * 0.12
	cam.transform = Transform3D(Basis.looking_at(alvo - t, Vector3.UP), t)


## Ponto 2D do mundo → posição na tela (para rótulos e balões).
func projetar(p: Vector2, altura := 2.2) -> Vector2:
	return cam.unproject_position(p3(p, _altura_px(p) + altura))


## Posição na tela (mouse) → ponto 2D do mundo, cruzando o raio da câmera com o chão.
func tela_para_mundo(tela: Vector2, altura := 0.0) -> Vector2:
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	if absf(d.y) < 0.0001:
		return Vector2.INF
	var t := (altura - o.y) / d.y
	var q := o + d * t
	return Vector2(q.x * T, q.z * T)


func _altura_tile(x: int, y: int) -> float:
	return ALT_PLATO if w.ch(x, y) == "#" else 0.0


func _altura_px(p: Vector2) -> float:
	if terreno:
		return terreno.altura(p)
	return _altura_tile(floori(p.x / T), floori((p.y - 16.0) / T))


func _process(dt: float) -> void:
	if w.jogador == null:
		return
	var pj: Vector2 = w.jogador.position
	_atualizar_vazado()
	_arvores_seguem_jogador()
	cam2d.position = pj.round()
	chao.position = Vector3(cam2d.position.x / T, 0.0, cam2d.position.y / T)
	if terreno:
		terreno.definir_sobreposicao(vp.get_texture(), cam2d.position - Vector2(VP, VP) / 2.0, VP)
	_posicionar_camera(clampf(dt * 6.0, 0.0, 1.0))
	tremor = maxf(0.0, tremor - dt * 3.0)
	_sincronizar_atores()


# ---------------- paredões (blocos 3D) ----------------
func _mat_bloco(tex: Texture2D) -> StandardMaterial3D:
	if not _mats_bloco.has(tex):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats_bloco[tex] = m
	return _mats_bloco[tex]


func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv0: Vector2, uv1: Vector2, cor: Color) -> void:
	# a-b em cima, d-c embaixo (sentido horário visto de fora)
	var uvs := [Vector2(uv0.x, uv0.y), Vector2(uv1.x, uv0.y), Vector2(uv1.x, uv1.y), Vector2(uv0.x, uv1.y)]
	var vs := [a, b, c, d]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_color(cor)
		st.set_uv(uvs[i])
		st.add_vertex(vs[i])


func _bloco_chunk(k: Vector2i, pai: Node3D) -> void:
	var sts := {}
	var C: int = w.CHUNK
	var platos: TileMapLayer = w.get_node_or_null("ChaoVP/Platos")
	if platos == null:
		platos = vp.get_node_or_null("Platos")
	var h := ALT_PLATO
	for y in range(k.y * C, mini(w.H, (k.y + 1) * C)):
		for x in range(k.x * C, mini(w.W, (k.x + 1) * C)):
			if w.ch(x, y) != "#":
				continue
			# topo
			var sid := platos.get_cell_source_id(Vector2i(x, y)) if platos else -1
			if sid >= 0:
				var tex: Texture2D = (platos.tile_set.get_source(sid) as TileSetAtlasSource).texture
				var co := Vector2(platos.get_cell_atlas_coords(Vector2i(x, y))) * T
				var ts := tex.get_size()
				if not sts.has(tex):
					sts[tex] = _novo_st()
				_quad_uv(sts[tex], Vector3(x, h, y), Vector3(x + 1, h, y), Vector3(x + 1, h, y + 1), Vector3(x, h, y + 1),
					(co + Vector2(0.5, 0.5)) / ts, (co + Vector2(T - 0.5, T - 0.5)) / ts, Color.WHITE)
			# paredes onde o vizinho não é paredão
			var face: Array = w.celula_face(w.g.bi(x, y), x)
			var ft: Texture2D = face[0]
			var fc: Vector2 = Vector2(face[1]) * T
			var fs := ft.get_size()
			var u0 := (fc + Vector2(0.5, 0.5)) / fs
			var u1 := (fc + Vector2(T - 0.5, T - 0.5)) / fs
			if not sts.has(ft):
				sts[ft] = _novo_st()
			var st: SurfaceTool = sts[ft]
			if w.ch(x, y + 1) != "#":  # sul (de frente para a câmera)
				_quad_uv(st, Vector3(x, h, y + 1), Vector3(x + 1, h, y + 1), Vector3(x + 1, 0, y + 1), Vector3(x, 0, y + 1), u0, u1, Color(0.95, 0.95, 0.95))
			if w.ch(x - 1, y) != "#":
				_quad_uv(st, Vector3(x, h, y), Vector3(x, h, y + 1), Vector3(x, 0, y + 1), Vector3(x, 0, y), u0, u1, Color(0.72, 0.72, 0.78))
			if w.ch(x + 1, y) != "#":
				_quad_uv(st, Vector3(x + 1, h, y + 1), Vector3(x + 1, h, y), Vector3(x + 1, 0, y), Vector3(x + 1, 0, y + 1), u0, u1, Color(0.78, 0.76, 0.8))
			if w.ch(x, y - 1) != "#":
				_quad_uv(st, Vector3(x + 1, h, y), Vector3(x, h, y), Vector3(x, 0, y), Vector3(x + 1, 0, y), u0, u1, Color(0.65, 0.65, 0.72))
	if sts.is_empty():
		return
	var am := ArrayMesh.new()
	for tex in sts:
		var st: SurfaceTool = sts[tex]
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, _mat_bloco(tex))
	var mi := MeshInstance3D.new()
	mi.mesh = am
	pai.add_child(mi)


func _novo_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


# ---------------- objetos de pé (MultiMesh por textura) ----------------
var _foco_vazado := Vector4.ZERO


## Na batalha, árvores e objetos que tampam a arena ficam vazados para a luta ficar visível.
func _atualizar_vazado() -> void:
	var f := Vector4.ZERO
	var bt = w.get("batalha")
	if bt != null and is_instance_valid(bt) and bt.ativa:
		f = Vector4(bt.centro.x / T, bt.centro.y / T, bt.raio_zona() / T + 1.0, 1.0)
	if f == _foco_vazado:
		return
	_foco_vazado = f
	for m in _mats_bb.values():
		(m as ShaderMaterial).set_shader_parameter("foco", f)
	for m in _mats_estrutura.values():
		(m as ShaderMaterial).set_shader_parameter("foco", f)


func _st_estrutura(grupos: Dictionary, caminho := "") -> SurfaceTool:
	if not grupos.has(caminho):
		grupos[caminho] = _novo_st()
	return grupos[caminho]


func _mat_estrutura(caminho: String) -> ShaderMaterial:
	if not _mats_estrutura.has(caminho):
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_ESTRUTURA
		if caminho != "":
			mat.set_shader_parameter("tex", w._tex_png(caminho))
		mat.set_shader_parameter("foco", _foco_vazado)
		_mats_estrutura[caminho] = mat
	return _mats_estrutura[caminho]


func _estrutura(s: Sprite2D, base: Vector3, cor: Color, grupos: Dictionary) -> bool:
	if s.has_meta("cerca_3d"):
		var dados: Array = s.get_meta("cerca_3d")
		var caminho := TEX_CERCA_VIVA if dados[0] == "cerca_viva" else ""
		EstruturasMapa3D.cerca(_st_estrutura(grupos, caminho), base + Vector3.FORWARD * 0.5, dados[1], dados[0], cor)
		return true
	if s.has_meta("casa_3d"):
		var dados: Array = s.get_meta("casa_3d")
		var fachada := _st_estrutura(grupos, s.texture.resource_path)
		EstruturasMapa3D.casa(_st_estrutura(grupos), fachada, base + Vector3.FORWARD * (10.0 / T), dados[1], dados[0], cor)
		return true
	if s.has_meta("canteiro_3d"):
		EstruturasMapa3D.canteiro(_st_estrutura(grupos, TEX_CERCA_VIVA), base, cor)
		return true
	return false

func _mat_bb(tex: Texture2D, vento: bool) -> ShaderMaterial:
	var chave := [tex, vento]
	if not _mats_bb.has(chave):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/billboard.gdshader")
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("vento", 0.11 if vento else 0.0)
		m.set_shader_parameter("foco", _foco_vazado)
		_mats_bb[chave] = m
	return _mats_bb[chave]


func _estaticos(fonte: Node, _rotulo: String) -> Node3D:
	var grupos := {}   # [tex, vento] -> Array de dados
	var estruturas := {}  # caminho da textura -> SurfaceTool, uma malha por pedaço
	var sombras: Array = []
	for s in fonte.get_children():
		if not (s is Sprite2D) or s.texture == null or not s.visible:
			continue
		var tex: Texture2D = s.texture
		var p: Vector2 = s.position
		var sc: Vector2 = s.scale
		var ws := tex.get_width() * absf(sc.x)
		var hs := tex.get_height() * absf(sc.y)
		if String(tex.resource_path).contains("capim"):  # capim mais baixo: não esconde o explorador
			ws *= 0.62
			hs *= 0.62
		var tx := floori(p.x / T)
		var ty := floori((p.y - 16.0) / T)
		var h := _altura_px(p) if terreno else _altura_tile(tx, ty)
		var vento: bool = s.material != null and s.material == w._mat_vento
		var bloqueado := false
		var bi: int = w.g.bi(tx, ty)
		if bi != WorldGen.MAR and bi != 0 and not Game.liberado(WorldGen.BIOMAS[bi]):
			bloqueado = true
		var cor := Color(0.22, 0.2, 0.3) if bloqueado else Color.WHITE
		var base := p3(p, h)
		if _estrutura(s, base, cor, estruturas):
			continue
		var chave := [tex, vento]
		if not grupos.has(chave):
			grupos[chave] = []
		var flip: bool = s.flip_h != (sc.x < 0)
		grupos[chave].append({"pos": base, "w": ws / T, "h": hs / T, "cx": s.offset.x / tex.get_width(), "cy": -s.offset.y / tex.get_height(),
			"flip": -1.0 if flip else 1.0, "cor": cor})
		if ws > 50 and not String(tex.resource_path).contains("capim"):
			sombras.append([p3(p, h + 0.02), ws / T])
	var no := Node3D.new()
	add_child(no)
	if not estruturas.is_empty():
		var malha := ArrayMesh.new()
		for caminho in estruturas:
			var st: SurfaceTool = estruturas[caminho]
			st.set_material(_mat_estrutura(caminho))
			st.commit(malha)
		var instancia := MeshInstance3D.new()
		instancia.name = "EstruturasMapa"
		instancia.mesh = malha
		no.add_child(instancia)
	for chave in grupos:
		var lista: Array = grupos[chave]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _quad
		mm.instance_count = lista.size()
		for i in lista.size():
			var d: Dictionary = lista[i]
			var b := Basis.from_scale(Vector3(d["w"], d["h"], 1.0))
			mm.set_instance_transform(i, Transform3D(b, d["pos"]))
			mm.set_instance_custom_data(i, Color(d["flip"], 1.0, d["cx"], d["cy"]))
			mm.set_instance_color(i, d["cor"])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat_bb(chave[0], chave[1])
		no.add_child(mmi)
	if not sombras.is_empty():
		var mm2 := MultiMesh.new()
		mm2.transform_format = MultiMesh.TRANSFORM_3D
		mm2.mesh = _plano_sombra
		mm2.instance_count = sombras.size()
		for i in sombras.size():
			var larg: float = sombras[i][1] * 0.6
			mm2.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(larg, 1.0, larg * 0.5)), sombras[i][0] + Vector3(0.12, 0, 0.06)))
		var mmi2 := MultiMeshInstance3D.new()
		mmi2.multimesh = mm2
		mmi2.material_override = _mat_sombra
		no.add_child(mmi2)
	return no


func chunk_criado(k: Vector2i, n: Node2D) -> void:
	if _chunks.has(k):
		return
	var no := _estaticos(n, "chunk")
	if terreno == null:
		_bloco_chunk(k, no)
	_arvores_chunk(k, no)
	_grama_chunk(k, no)
	_chunks[k] = no


# ---------------- árvores 3D (GLB) ----------------
func _indexar_arvores() -> void:
	_arv_chunk.clear()
	for a in w.g.arvores3d:
		var t: Vector2i = a["tile"]
		var k := Vector2i(t.x / w.CHUNK, t.y / w.CHUNK)
		if not _arv_chunk.has(k):
			_arv_chunk[k] = []
		_arv_chunk[k].append(a)


## Peças do modelo (tronco, folhagem...) com o material trocado pelo da transparência perto do explorador.
func _modelo_arvore(nome: String) -> Array:
	if _arv_modelos.has(nome):
		return _arv_modelos[nome]
	var partes: Array = []
	var arq := "res://assets/arvores/%s.glb" % nome
	if ResourceLoader.exists(arq):
		var cena: Node = (load(arq) as PackedScene).instantiate()
		var topo := 0.0
		for mi in cena.find_children("*", "MeshInstance3D", true, false):
			var xf: Transform3D = mi.transform
			var pai: Node = mi.get_parent()
			while pai != cena and pai is Node3D:
				xf = (pai as Node3D).transform * xf
				pai = pai.get_parent()
			var m: Mesh = mi.mesh
			var ab: AABB = xf * m.get_aabb()
			topo = maxf(topo, ab.end.y)
			for s in m.get_surface_count():
				var base := mi.get_active_material(s) as BaseMaterial3D
				var sm := ShaderMaterial.new()
				sm.shader = preload("res://shaders/arvore_3d.gdshader")
				if base:
					sm.set_shader_parameter("tex", base.albedo_texture)
					sm.set_shader_parameter("usa_tex", base.albedo_texture != null)
					sm.set_shader_parameter("cor", base.albedo_color)
					sm.set_shader_parameter("folha", base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
					sm.set_shader_parameter("corte", base.alpha_scissor_threshold if base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.45)
				sm.set_shader_parameter("raio_fade", float(GameData.cfg("arvores_3d", {}).get("raio_transparencia", 2.4)))
				_arv_mats.append(sm)
				var so := m if m.get_surface_count() == 1 else _superficie(m, s)
				partes.append({"mesh": so, "xform": xf, "mat": sm})
		cena.free()
		_arv_altura[nome] = topo
	_arv_modelos[nome] = partes
	return partes


func _superficie(m: Mesh, s: int) -> Mesh:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(m.surface_get_primitive_type(s), m.surface_get_arrays(s))
	return am


func _arvores_chunk(k: Vector2i, pai: Node3D) -> void:
	if not _arv_chunk.has(k):
		return
	var cfg_a: Dictionary = GameData.cfg("arvores_3d", {})
	var por_modelo := {}
	for a in _arv_chunk[k]:
		if not por_modelo.has(a["modelo"]):
			por_modelo[a["modelo"]] = []
		por_modelo[a["modelo"]].append(a)
	for nome in por_modelo:
		var lista: Array = por_modelo[nome]
		var bases: Array = []
		_modelo_arvore(nome)
		var alt_m: float = float(cfg_a.get("alturas", {}).get(nome, cfg_a.get("altura_padrao", 3.8)))
		var esc_base: float = alt_m / maxf(0.1, float(_arv_altura.get(nome, 6.0)))
		for a in lista:
			var p := w._centro(a["tile"]) as Vector2
			var s: float = esc_base * float(a["escala"])
			var b := Basis(Vector3.UP, deg_to_rad(float(a["rot"]))).scaled(Vector3.ONE * s)
			bases.append(Transform3D(b, p3(p, _chao_tronco(p, 0.7 * s) - 0.12)))
		# sombra de contato no chão, do tamanho da copa
		var raio: float = alt_m * 0.32
		var mms := MultiMesh.new()
		mms.transform_format = MultiMesh.TRANSFORM_3D
		var pm := PlaneMesh.new()
		pm.size = Vector2(2, 2)
		mms.mesh = pm
		mms.instance_count = bases.size()
		for i in bases.size():
			var o: Vector3 = (bases[i] as Transform3D).origin
			var pp := Vector2(o.x, o.z) * T
			mms.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(raio, 1, raio * 0.85)), Vector3(o.x, _altura_px(pp) + 0.06, o.z)))
		var mis := MultiMeshInstance3D.new()
		mis.multimesh = mms
		if _mat_sombra_arv == null:
			_mat_sombra_arv = ShaderMaterial.new()
			_mat_sombra_arv.shader = preload("res://shaders/sombra_arvore.gdshader")
		mis.material_override = _mat_sombra_arv
		mis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mis)
		for parte in _modelo_arvore(nome):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = parte["mesh"]
			mm.instance_count = bases.size()
			for i in bases.size():
				mm.set_instance_transform(i, bases[i] * parte["xform"])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = parte["mat"]
			pai.add_child(mmi)


## Altura mais baixa do chão em volta do tronco: em encosta a raiz não fica no ar.
func _chao_tronco(p: Vector2, raio: float) -> float:
	var h := _altura_px(p)
	for i in 8:
		var a := TAU * i / 8.0
		h = minf(h, _altura_px(p + Vector2(cos(a), sin(a)) * raio * T))
	return h


func _arvores_seguem_jogador() -> void:
	if w.jogador == null:
		return
	var p: Vector2 = w.jogador.position
	var j := p3(p, _altura_px(p))
	for m in _arv_mats:
		m.set_shader_parameter("jogador", j)
	for b in _grama_mats:
		_grama_mats[b].set_shader_parameter("jogador", j)


# ---------------- grama 3D (tufos no lugar do capim) ----------------
func _mat_grama(bid: String, bc: Dictionary) -> ShaderMaterial:
	if _grama_mats.has(bid):
		return _grama_mats[bid]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/grama_3d.gdshader")
	m.set_shader_parameter("cor_base", Color(String(bc.get("base", "#315f32"))))
	m.set_shader_parameter("cor_ponta", Color(String(bc.get("ponta", "#bfd64e"))))
	if bc.has("detalhe"):
		m.set_shader_parameter("textura_detalhe", load("res://assets/vegetacao/grama/%s.png" % bc["detalhe"]))
		m.set_shader_parameter("intensidade_textura", float(bc.get("intensidade", 0.4)))
	_grama_mats[bid] = m
	return m


func _grama_chunk(k: Vector2i, pai: Node3D) -> void:
	var cfg: Dictionary = GameData.cfg("grama_3d", {})
	if not bool(cfg.get("ativo", true)):
		return
	if _grama_mesh == null:
		var cena: Node = (load("res://assets/vegetacao/grama/Grama_Base.glb") as PackedScene).instantiate()
		_grama_mesh = (cena.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		cena.free()
	var biomas: Dictionary = cfg.get("biomas", {})
	var n := int(cfg.get("tufos_por_bloco", 2))
	var por_bioma := {}
	for y in range(k.y * w.CHUNK, mini(w.H, (k.y + 1) * w.CHUNK)):
		for x in range(k.x * w.CHUNK, mini(w.W, (k.x + 1) * w.CHUNK)):
			if w.ch(x, y) != "\"":
				continue
			var bid: String = w._bid(x, y)
			if not biomas.has(bid):
				continue
			if not por_bioma.has(bid):
				por_bioma[bid] = []
			var bc: Dictionary = biomas[bid]
			var alt := float(bc.get("altura", cfg.get("altura", 0.7)))
			for i in n:
				var hsh: int = ((x * 73856093) ^ (y * 19349663) ^ (i * 83492791)) & 0xffffff
				var off := Vector2(float(hsh & 255) / 255.0 - 0.5, float((hsh >> 8) & 255) / 255.0 - 0.5) * 0.8
				var p: Vector2 = w._centro(Vector2i(x, y)) + off * T
				var e := alt * (0.8 + float((hsh >> 16) & 15) / 40.0)
				var b := Basis(Vector3.UP, float(hsh % 628) / 100.0).scaled(Vector3(e * 1.1, e, e * 1.1))
				por_bioma[bid].append(Transform3D(b, p3(p, _chao_tronco(p, 0.3 * e) - 0.04)))
	for bid in por_bioma:
		var lst: Array = por_bioma[bid]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _grama_larga() if bool(biomas[bid].get("folhas_largas", false)) else _grama_mesh
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat_grama(bid, biomas[bid])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pai.add_child(mmi)


## Tufo de folhas largas e pontas arredondadas (menos "espinhos"): 5 folhas curvas abertas em leque.
## Mesma altura de referência (~0,83) e UV (y=1 na base, 0 na ponta) da grama modular.
var _grama_larga_mesh: ArrayMesh
func _grama_larga() -> ArrayMesh:
	if _grama_larga_mesh:
		return _grama_larga_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_folhas := 5
	for f in n_folhas:
		var ang := TAU * f / n_folhas + 0.3
		var dir := Vector3(cos(ang), 0, sin(ang))
		var lado := Vector3(-dir.z, 0, dir.x)
		var alt := 0.83 * (0.75 + 0.25 * float((f * 7) % 5) / 4.0)
		var abre := 0.32 + 0.08 * float(f % 2)
		# perfil da folha: (altura relativa, meia-largura, deslocamento para fora)
		var perfil := [[0.0, 0.07, 0.0], [0.35, 0.13, 0.08], [0.7, 0.11, 0.22], [0.92, 0.06, 0.32], [1.0, 0.0, 0.36]]
		var pts: Array = []
		for pr in perfil:
			var cen: Vector3 = Vector3(0, pr[0] * alt, 0) + dir * pr[2] * abre / 0.32
			pts.append([cen - lado * pr[1], cen + lado * pr[1], 1.0 - pr[0]])
		for i in perfil.size() - 1:
			var a0: Array = pts[i]
			var a1: Array = pts[i + 1]
			var nrm := (dir * 0.6 + Vector3.UP * 0.8).normalized()
			for v in [[a0[0], 0.0, a0[2]], [a0[1], 1.0, a0[2]], [a1[1], 1.0, a1[2]], [a0[0], 0.0, a0[2]], [a1[1], 1.0, a1[2]], [a1[0], 0.0, a1[2]]]:
				st.set_normal(nrm)
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
	_grama_larga_mesh = st.commit()
	return _grama_larga_mesh


## Luta: abre uma clareira no capim (só nos biomas listados) e as árvores na frente dos
## combatentes somem em xadrez, como já fazem com o explorador.
func definir_luta(centro: Vector2, raio: float, pontos: Array, biomas: Array) -> void:
	var c3 := p3(centro, _altura_px(centro))
	for b in _grama_mats:
		var m: ShaderMaterial = _grama_mats[b]
		m.set_shader_parameter("clareira", c3 if b in biomas else Vector3(-9999, 0, -9999))
		m.set_shader_parameter("raio_clareira", raio / T)
	var ps: Array = []
	for p in pontos:
		ps.append(p3(p, _altura_px(p)))
	while ps.size() < 2:
		ps.append(Vector3(-9999, 0, -9999))
	var incl := clampf(absf(cam.rotation.x), 0.3, 1.5)
	for m in _arv_mats:
		m.set_shader_parameter("lutador_a", ps[0])
		m.set_shader_parameter("lutador_b", ps[1])
		m.set_shader_parameter("raio_camera", 1.0 / tan(incl))


func fim_luta() -> void:
	for b in _grama_mats:
		(_grama_mats[b] as ShaderMaterial).set_shader_parameter("clareira", Vector3(-9999, 0, -9999))
	for m in _arv_mats:
		m.set_shader_parameter("lutador_a", Vector3(-9999, 0, -9999))
		m.set_shader_parameter("lutador_b", Vector3(-9999, 0, -9999))


func chunk_removido(k: Vector2i) -> void:
	if _chunks.has(k):
		_chunks[k].queue_free()
		_chunks.erase(k)


# ---------------- personagens ----------------
func _sincronizar_atores() -> void:
	for a in w.mundo.get_children():
		if a is Actor and not _atores.has(a):
			_novo_ator(a)
	for a in _atores.keys():
		if not is_instance_valid(a) or not a.is_inside_tree():
			for i in mini(2, _atores[a].size()):
				(_atores[a][i] as Node).queue_free()
			_atores.erase(a)
			continue
		if _atores[a].size() > 2:
			_sincronizar_modelo(a)
			continue
		var s3: Sprite3D = _atores[a][0]
		var sb: MeshInstance3D = _atores[a][1]
		var sp: Sprite2D = a.sprite
		s3.texture = sp.texture
		s3.hframes = sp.hframes
		s3.vframes = sp.vframes
		s3.frame = sp.frame
		s3.flip_h = sp.flip_h != (sp.scale.x < 0)
		s3.pixel_size = absf(sp.scale.y) / T
		s3.scale = Vector3(absf(sp.scale.x) / maxf(0.0001, absf(sp.scale.y)) if a.folha or a.deform != Vector2.ONE else 1.0, 1.0, 1.0)
		s3.offset = Vector2(sp.offset.x, -sp.offset.y)
		s3.modulate = a.modulate * sp.modulate
		s3.visible = a.visible
		var base := p3(a.position, _altura_px(a.position))
		s3.position = base + Vector3(sp.position.x / T, -sp.position.y / T, 0.0)
		var larg := sp.texture.get_width() / float(maxi(1, sp.hframes)) * absf(sp.scale.x) / T * 0.55
		sb.position = base + Vector3(0.08, 0.025, 0.04)
		sb.scale = Vector3(larg, 1.0, larg * 0.5)
		sb.visible = a.visible


## Fauns (e o explorador) que já têm modelo 3D (assets/modelos3d/<id>.glb) aparecem em 3D.
## Altura e deslocamento de cada modelo ficam em config.json → "modelos3d".
const ALTURA_MODELO := 1.25  # padrão: altura do corpo no .glb (20 unidades do gerador ÷ 16)


static func _info_modelo(id: String) -> Dictionary:
	return GameData.cfg("modelos3d", {}).get(id, {})


func _sincronizar_modelo(a: Actor) -> void:
	var L: Array = _atores[a]
	var cena: Node3D = L[0]
	var sb: MeshInstance3D = L[1]
	var ap: AnimationPlayer = L[2]
	var alt_mundo := a.altura * a.escala_prof / T
	var esc := alt_mundo / float(L[5]) * 1.15
	cena.scale = Vector3.ONE * esc
	var base := p3(a.position, _altura_px(a.position))
	cena.position = base
	sb.position = base + Vector3(0.0, 0.025, 0.0)
	sb.scale = Vector3(alt_mundo * 0.9, 1.0, alt_mundo * 0.6)
	sb.visible = a.visible
	var mov: Vector2 = a.position - L[3]
	L[3] = a.position
	if a.has_meta("olhar_para"):
		var op: Vector2 = a.get_meta("olhar_para") - a.position
		if op.length() > 0.5:
			cena.rotation.y = lerp_angle(cena.rotation.y, atan2(op.x, op.y), 0.3)
	if a.has_meta("anim_unica") and ap:
		var nome_a: String = a.get_meta("anim_unica")
		a.remove_meta("anim_unica")
		if ap.has_animation(nome_a):
			ap.play(nome_a, 0.05)
			L[4] = -ap.get_animation(nome_a).length  # segura a animação até acabar
	if L[4] < 0.0:
		L[4] = minf(0.0, L[4] + get_process_delta_time())
		if L[4] < 0.0:
			cena.visible = a.visible
			return
	if mov.length() > 0.4:
		var alvo := atan2(mov.x, mov.y)  # frente do modelo = +Z
		cena.rotation.y = lerp_angle(cena.rotation.y, alvo, 0.25)
		L[4] = 0.15
	else:
		L[4] = maxf(0.0, L[4] - get_process_delta_time())
	if ap == null and cena.get_child_count() > 0:
		# modelo sem esqueleto/animação: pulinho ao andar
		var mod: Node3D = cena.get_child(0)
		var pes := float(_info_modelo(a.get_meta("modelo3d", a.get_meta("faun_id", a.get_meta("faun_id_selvagem", "")))).get("pes_y", 0.0))
		var t := Time.get_ticks_msec() / 1000.0
		mod.position.y = pes + (absf(sin(t * 11.0)) * 0.05 if L[4] > 0.0 else sin(t * 2.0) * 0.008)
	if ap:
		var anim := "walk" if L[4] > 0.0 else "idle"
		if ap.has_animation(anim):
			if ap.current_animation != anim or not ap.is_playing():
				ap.play(anim, 0.2)
		elif anim == "idle" and ap.has_animation("walk"):
			# sem animação parada: segura o primeiro quadro da caminhada
			if ap.is_playing():
				ap.play("walk", 0.0)
				ap.seek(float(_info_modelo(a.get_meta("modelo3d", a.get_meta("faun_id", ""))).get("quadro_parado", 0.0)), true)
				ap.pause()
	cena.visible = a.visible


func _novo_ator(a: Actor) -> void:
	var fid: String = a.get_meta("modelo3d", a.get_meta("faun_id", a.get_meta("faun_id_selvagem", "")))
	var caminho := "res://assets/modelos3d/%s.glb" % fid
	if fid != "" and ResourceLoader.exists(caminho):
		var info := _info_modelo(fid)
		var modelo: Node3D = (load(caminho) as PackedScene).instantiate()
		var cena := Node3D.new()  # pivô: pés no chão, escala uniforme
		cena.add_child(modelo)
		modelo.position.y = float(info.get("pes_y", 0.0))
		modelo.rotation_degrees.y = float(info.get("giro_y", 0.0))
		add_child(cena)
		var sb0 := MeshInstance3D.new()
		sb0.mesh = _plano_sombra
		sb0.material_override = _mat_sombra
		add_child(sb0)
		var ap: AnimationPlayer = cena.find_child("AnimationPlayer", true, false)
		for mi in cena.find_children("*", "MeshInstance3D", true, false):
			for i in (mi as MeshInstance3D).get_surface_override_material_count():
				var m := (mi as MeshInstance3D).mesh.surface_get_material(i)
				if m is BaseMaterial3D:
					m = m.duplicate()
					m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
					(mi as MeshInstance3D).set_surface_override_material(i, m)
		if ap:
			# nomes vindos do gerador (ex.: "walk.001") ganham apelido simples ("walk")
			var lib := ap.get_animation_library("")
			var apelidos: Dictionary = info.get("anims", {})
			var sufixo := RegEx.create_from_string("[._]\\d+$")
			for nome in ap.get_animation_list():
				var curto: String = apelidos.get(nome, sufixo.sub(String(nome), ""))
				if lib and curto != nome and not ap.has_animation(curto):
					lib.add_animation(curto, ap.get_animation(nome))
			for nome in ["idle", "walk", "run"]:
				if ap.has_animation(nome):
					ap.get_animation(nome).loop_mode = Animation.LOOP_LINEAR
		_atores[a] = [cena, sb0, ap, a.position, 0.0, float(info.get("altura", ALTURA_MODELO))]
		return
	var s3 := Sprite3D.new()
	s3.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s3.shaded = false
	s3.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	s3.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s3.centered = true
	add_child(s3)
	var sb := MeshInstance3D.new()
	sb.mesh = _plano_sombra
	sb.material_override = _mat_sombra
	add_child(sb)
	_atores[a] = [s3, sb]
